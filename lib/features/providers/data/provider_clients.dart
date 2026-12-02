import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/errors/failure.dart';
import '../../search/domain/search_models.dart';
import '../domain/provider_contract.dart';
import '../domain/provider_models.dart';

/// Shared HTTP plumbing: request building, error mapping and cancellation.
abstract class BaseHttpProvider implements AiProviderClient {
  BaseHttpProvider({http.Client? client}) : client = client ?? http.Client();

  final http.Client client;

  Uri buildUri(ProviderConnection c, String path, [Map<String, String>? q]);

  Map<String, String> buildHeaders(ProviderConnection c);

  Object bodyFor(CompletionRequest r, ProviderConnection c);

  /// Translates one provider event into a [StreamDelta].
  StreamDelta? decodeEvent(Map<String, dynamic> json);

  /// Path used for the non-streaming generate request.
  String get completionPath;

  /// SSE endpoint for [request].
  String completionStreamPath(ProviderConnection c, CompletionRequest r) =>
      completionPath;

  /// Optional query parameters for the streaming request.
  Map<String, String> streamQuery(ProviderConnection c) => const {};

  /// Builds the request that proves the credentials work.
  Future<http.Request> buildPingRequest(ProviderConnection c);

  @override
  Future<void> ping({
    required ProviderConnection connection,
    required CancellationToken token,
  }) async {
    try {
      final request = await buildPingRequest(connection);
      request.headers.addAll(buildHeaders(connection));
      final sendFuture = client.send(request).timeout(connection.timeout);
      final response = await Future.any([
        sendFuture,
        token.future.then<http.StreamedResponse>(
          (_) => throw const GenerationCancelled(),
        ),
      ]);
      final body = await response.stream.bytesToString();
      if (response.statusCode >= 400) {
        throw failureForStatus(response.statusCode, body: body);
      }
    } on GenerationCancelled {
      throw const AppFailure(FailureKind.cancelled);
    } on Object catch (e) {
      if (token.isCancelled) throw const AppFailure(FailureKind.cancelled);
      throw e.toFailure();
    }
  }

  @override
  Stream<StreamDelta> stream({
    required CompletionRequest request,
    required ProviderConnection connection,
    required CancellationToken token,
  }) async* {
    final http.Request req;
    try {
      req = http.Request(
        'POST',
        buildUri(
          connection,
          completionStreamPath(connection, request),
          streamQuery(connection),
        ),
      )
        ..headers.addAll(buildHeaders(connection))
        ..body = jsonEncode(bodyFor(request, connection));
    } on Object catch (e) {
      throw e.toFailure();
    }

    http.StreamedResponse response;
    StreamSubscription<void>? cancelSub;
    final abort = Completer<http.StreamedResponse>();
    cancelSub = token.onCancel.listen((_) {
      if (!abort.isCompleted) {
        abort.completeError(const GenerationCancelled());
      }
    });

    try {
      response = await Future.any([
        client.send(req).timeout(connection.timeout),
        abort.future,
      ]);
    } on GenerationCancelled {
      await cancelSub.cancel();
      throw const AppFailure(FailureKind.cancelled);
    } on Object catch (e) {
      await cancelSub.cancel();
      throw e.toFailure();
    }

    if (response.statusCode >= 400) {
      final body = await response.stream.bytesToString();
      await cancelSub.cancel();
      throw failureForStatus(response.statusCode, body: body);
    }

    final parser = SseParser();
    var sawEvent = false;
    final decoded = response.stream
        .transform(utf8.decoder)
        .timeout(connection.timeout);
    final iterator = StreamIterator<String>(decoded);

    // Races the next chunk against cancellation so a stopped generation
    // releases the socket immediately instead of waiting for more bytes.
    Future<bool> nextChunk() => Future.any<bool>([
      iterator.moveNext(),
      token.future.then<bool>((_) => false),
    ]);

    try {
      while (!token.isCancelled) {
        final hasNext = await nextChunk();
        if (!hasNext || token.isCancelled) break;

        parser.addChunk(iterator.current);
        for (final json in parser.drain()) {
          sawEvent = true;
          final delta = decodeEvent(json);
          if (delta != null) yield delta;
        }
      }

      if (!token.isCancelled && !sawEvent) {
        // Fallback for gateways that buffer and return a single JSON document.
        final whole = parser.tryWholeJson();
        if (whole != null) {
          for (final json in <Map<String, dynamic>>[
            if (!whole.containsKey('__drained__')) whole,
            ...parser.drain(),
          ]) {
            final delta = decodeEvent(json);
            if (delta != null) yield delta;
          }
        }
      }
      yield const StreamDelta(done: true);
    } on Object catch (e) {
      if (token.isCancelled) {
        yield const StreamDelta(done: true);
        return;
      }
      throw e.toFailure();
    } finally {
      await iterator.cancel();
      await cancelSub.cancel();
    }
  }

  void dispose() => client.close();
}

// ---------------------------------------------------------------------------
// OpenAI-compatible
// ---------------------------------------------------------------------------

/// Speaks the OpenAI chat-completions dialect. Covers OpenAI, DeepSeek, xAI,
/// Mistral, OpenRouter, Azure-style gateways and any self-hosted server.
class OpenAiCompatibleClient extends BaseHttpProvider {
  OpenAiCompatibleClient({super.client});

  @override
  String get kind => 'openai';

  @override
  String get completionPath => '/chat/completions';

  @override
  Uri buildUri(ProviderConnection c, String path, [Map<String, String>? q]) {
    final uri = Uri.parse(joinUrl(c.baseUrl, path));
    return q == null || q.isEmpty ? uri : uri.replace(queryParameters: q);
  }

  @override
  Map<String, String> buildHeaders(ProviderConnection c) => {
    'Content-Type': 'application/json',
    'Accept': 'text/event-stream',
    if ((c.apiKey ?? '').isNotEmpty) 'Authorization': 'Bearer ${c.apiKey}',
    ...c.headers,
  };

  @override
  Object bodyFor(CompletionRequest r, ProviderConnection c) => r.toJson();

  @override
  Future<http.Request> buildPingRequest(ProviderConnection c) async {
    return http.Request('POST', buildUri(c, completionPath))
      ..body = jsonEncode(
        bodyFor(
          CompletionRequest(
            model: c.headers['X-Ping-Model'] ?? '',
            messages: const [
              ChatMessage(role: ChatRole.user, content: 'ping'),
            ],
            maxTokens: 8,
            stream: false,
          ),
          c,
        ),
      );
  }

  @override
  StreamDelta? decodeEvent(Map<String, dynamic> json) {
    final error = json['error'];
    if (error is Map) {
      throw AppFailure(
        FailureKind.server,
        message: describeFailureBody(json),
      );
    }

    // Usage can arrive on any chunk -- on the first, the last, or on a chunk
    // with no choices at all -- so it is collected first and attached to
    // whatever delta this event produces.
    final usage = usageFrom(json);
    final promptTokens = usage.prompt;
    final completionTokens = usage.completion;
    StreamDelta? deltaOf({
      String? content,
      String? reasoning,
      String? model,
      List<SearchResult>? citations,
    }) {
      return StreamDelta(
        content: content,
        reasoning: reasoning,
        model: model,
        citations: citations,
        promptTokens: promptTokens,
        completionTokens: completionTokens,
      );
    }

    final choices = json['choices'];
    if (choices is List && choices.isNotEmpty) {
      final choice = choices.first;
      if (choice is Map) {
        final delta = choice['delta'];
        final message = choice['message'];
        final model = json['model']?.toString();
        final content =
            (delta is Map ? delta['content'] : null) ??
            (message is Map ? message['content'] : null);
        // A chunk can carry text and citations together; dropping the
        // citations because text came first would lose the sources entirely.
        final citations = _citationsIn(target: delta ?? message);
        if (content != null && content.toString().isNotEmpty) {
          return deltaOf(
            content: content.toString(),
            model: model,
            citations: citations.isEmpty ? null : citations,
          );
        }
        // Deploy (and other gateways) stream the model's thinking separately.
        final reasoning =
            (delta is Map ? delta['reasoning_content'] : null) ??
            (delta is Map ? delta['reasoning'] : null) ??
            (message is Map ? message['reasoning_content'] : null);
        if (reasoning != null && reasoning.toString().isNotEmpty) {
          return deltaOf(reasoning: reasoning.toString(), model: model);
        }
        if (citations.isNotEmpty) {
          return deltaOf(citations: citations, model: model);
        }
        if (model != null) return deltaOf(model: model);
      }
    }
    if (promptTokens != null || completionTokens != null) {
      return deltaOf();
    }
    return null;
  }
}

// ---------------------------------------------------------------------------
// Anthropic
// ---------------------------------------------------------------------------

class AnthropicClient extends BaseHttpProvider {
  AnthropicClient({super.client});

  static const _version = '2023-06-01';

  @override
  String get kind => 'anthropic';

  @override
  String get completionPath => '/messages';

  @override
  Uri buildUri(ProviderConnection c, String path, [Map<String, String>? q]) {
    final uri = Uri.parse(joinUrl(c.baseUrl, path));
    return q == null || q.isEmpty ? uri : uri.replace(queryParameters: q);
  }

  @override
  Map<String, String> buildHeaders(ProviderConnection c) => {
    'Content-Type': 'application/json',
    'Accept': 'text/event-stream',
    'anthropic-version': _version,
    if ((c.apiKey ?? '').isNotEmpty) 'x-api-key': c.apiKey!,
    ...c.headers,
  };

  @override
  Object bodyFor(CompletionRequest r, ProviderConnection c) {
    final system = r.messages
        .where((m) => m.role == ChatRole.system)
        .map((m) => m.content)
        .join('\n\n');
    final turns = r.messages
        .where((m) => m.role != ChatRole.system)
        .map((m) => _anthropicTurn(m))
        .toList();
    return {
      'model': r.model,
      'messages': turns,
      'max_tokens': r.maxTokens ?? 4096,
      if (system.isNotEmpty) 'system': system,
      if (r.temperature != null) 'temperature': r.temperature,
      'stream': r.stream,
    };
  }

  @override
  Future<http.Request> buildPingRequest(ProviderConnection c) async {
    return http.Request('POST', buildUri(c, completionPath))
      ..body = jsonEncode(
        bodyFor(
          CompletionRequest(
            model: c.headers['X-Ping-Model'] ?? '',
            messages: const [
              ChatMessage(role: ChatRole.user, content: 'ping'),
            ],
            maxTokens: 8,
            stream: false,
          ),
          c,
        ),
      );
  }

  /// Anthropic puts media in typed content blocks and accepts base64 sources.
  Map<String, dynamic> _anthropicTurn(ChatMessage m) {
    final role = m.role == ChatRole.assistant ? 'assistant' : 'user';
    if (m.imageDataUrls.isEmpty) {
      return {'role': role, 'content': m.content};
    }
    final blocks = <Map<String, dynamic>>[];
    for (final url in m.imageDataUrls) {
      final parsed = _splitDataUrl(url);
      if (parsed == null) continue;
      blocks.add({
        'type': 'image',
        'source': {
          'type': 'base64',
          'media_type': parsed.$1,
          'data': parsed.$2,
        },
      });
    }
    if (m.content.isNotEmpty) {
      blocks.add({'type': 'text', 'text': m.content});
    }
    return {'role': role, 'content': blocks};
  }

  @override
  StreamDelta? decodeEvent(Map<String, dynamic> json) {
    switch (json['type']) {
      case 'content_block_delta':
        final delta = json['delta'];
        if (delta is Map && delta['text'] != null) {
          return StreamDelta(content: delta['text'].toString());
        }
        return null;
      case 'message_start':
        final message = json['message'];
        if (message is Map) {
          final (prompt: prompt, completion: _) = usageFrom(json);
          return StreamDelta(
            model: message['model']?.toString(),
            promptTokens: prompt,
          );
        }
        return null;
      case 'message_delta':
        // Anthropic reports the running output count here.
        final (prompt: _, completion: completion) = usageFrom(json);
        if (completion != null) {
          return StreamDelta(completionTokens: completion);
        }
        return null;
      case 'error':
        throw AppFailure(
          FailureKind.server,
          message: describeFailureBody(json),
        );
      default:
        return null;
    }
  }
}

// ---------------------------------------------------------------------------
// Gemini
// ---------------------------------------------------------------------------

class GeminiClient extends BaseHttpProvider {
  GeminiClient({super.client});

  @override
  String get kind => 'gemini';

  @override
  String get completionPath => '/models';

  @override
  String completionStreamPath(ProviderConnection c, CompletionRequest r) {
    final action = r.stream ? 'streamGenerateContent' : 'generateContent';
    return '/models/${r.model}:$action';
  }

  @override
  Map<String, String> streamQuery(ProviderConnection c) => const {'alt': 'sse'};

  @override
  Uri buildUri(ProviderConnection c, String path, [Map<String, String>? q]) {
    final query = <String, String>{
      if ((c.apiKey ?? '').isNotEmpty) 'key': c.apiKey!,
      ...?q,
    };
    return Uri.parse(joinUrl(c.baseUrl, path))
        .replace(queryParameters: query);
  }

  @override
  Map<String, String> buildHeaders(ProviderConnection c) => {
    'Content-Type': 'application/json',
    ...c.headers,
  };

  @override
  Object bodyFor(CompletionRequest r, ProviderConnection c) {
    final system = r.messages
        .where((m) => m.role == ChatRole.system)
        .map((m) => m.content)
        .join('\n\n');
    final contents = r.messages
        .where((m) => m.role != ChatRole.system)
        .map((m) => _geminiTurn(m))
        .toList();
    return {
      'contents': contents,
      if (system.isNotEmpty)
        'systemInstruction': {
          'parts': [
            {'text': system},
          ],
        },
      'generationConfig': {
        if (r.temperature != null) 'temperature': r.temperature,
        if (r.maxTokens != null) 'maxOutputTokens': r.maxTokens,
      },
      // Google's own browsing, requested as a tool rather than a flag.
      if (r.webSearch) 'tools': [
        {'google_search': const {}},
      ],
    };
  }

  @override
  Future<http.Request> buildPingRequest(ProviderConnection c) async =>
      http.Request('GET', buildUri(c, '/models'));

  /// Gemini receives images as `inline_data` parts.
  Map<String, dynamic> _geminiTurn(ChatMessage m) {
    final parts = <Map<String, dynamic>>[];
    for (final url in m.imageDataUrls) {
      final parsed = _splitDataUrl(url);
      if (parsed == null) continue;
      parts.add({
        'inline_data': {'mime_type': parsed.$1, 'data': parsed.$2},
      });
    }
    if (m.content.isNotEmpty) parts.add({'text': m.content});
    return {'role': m.role == ChatRole.assistant ? 'model' : 'user', 'parts': parts};
  }

  @override
  StreamDelta? decodeEvent(Map<String, dynamic> json) {
    final error = json['error'];
    if (error is Map) {
      throw AppFailure(
        FailureKind.server,
        message: describeFailureBody(json),
      );
    }
    final grounded = _geminiCitations(json);
    final usage = usageFrom(json);
    final candidates = json['candidates'];
    if (candidates is List && candidates.isNotEmpty) {
      final candidate = candidates.first;
      if (candidate is Map) {
        final content = candidate['content'];
        if (content is Map) {
          final parts = content['parts'];
          if (parts is List) {
            final buffer = StringBuffer();
            for (final part in parts) {
              if (part is Map && part['text'] != null) {
                buffer.write(part['text'].toString());
              }
            }
            if (buffer.isNotEmpty) {
              return StreamDelta(
                content: buffer.toString(),
                citations: grounded,
                promptTokens: usage.prompt,
                completionTokens: usage.completion,
              );
            }
          }
        }
      }
    }
    if (grounded.isNotEmpty) {
      return StreamDelta(
        citations: grounded,
        promptTokens: usage.prompt,
        completionTokens: usage.completion,
      );
    }
    if (usage.prompt != null || usage.completion != null) {
      return StreamDelta(
        promptTokens: usage.prompt,
        completionTokens: usage.completion,
      );
    }
    return null;
  }
}

// ---------------------------------------------------------------------------
// Factory
// ---------------------------------------------------------------------------

class ProviderClientFactory {
  ProviderClientFactory({http.Client? httpClient}) : _client = httpClient;

  final http.Client? _client;

  AiProviderClient create(ProviderKind kind) => switch (kind) {
    ProviderKind.openai ||
    ProviderKind.deploy ||
    ProviderKind.custom => OpenAiCompatibleClient(client: _client),
    ProviderKind.anthropic => AnthropicClient(client: _client),
    ProviderKind.gemini => GeminiClient(client: _client),
  };
}

/// Normalizes a user-supplied base URL into an absolute https URL without a
/// trailing slash.
///
/// The full path is preserved: Deploy lives at `/api/v1`, OpenAI at `/v1`, and
/// a self-hosted gateway may sit under `/llm/v2`. Stripping the version segment
/// would silently send requests to the wrong endpoint.
String normalizeBase(String base) {
  var value = base.trim();
  if (value.isEmpty) {
    throw const AppFailure(FailureKind.invalidUrl);
  }
  if (!value.startsWith('http://') && !value.startsWith('https://')) {
    value = 'https://$value';
  }
  while (value.endsWith('/')) {
    value = value.substring(0, value.length - 1);
  }
  return value;
}

/// Pulls `url_citation` annotations out of an OpenAI-compatible chunk.
List<SearchResult> _citationsIn({Object? target}) {
  if (target is! Map) return const [];
  final annotations = target['annotations'];
  if (annotations is! List) return const [];

  final out = <SearchResult>[];
  for (final raw in annotations.whereType<Map>()) {
    if (raw['type'] != 'url_citation') continue;
    final citation = raw['url_citation'];
    final url = (citation is Map ? citation['url'] : raw['url'])?.toString();
    final title = (citation is Map ? citation['title'] : raw['title'])?.toString();
    if (url == null || !url.startsWith('http')) continue;
    out.add(
      SearchResult(
        title: (title ?? '').trim().isEmpty ? url : title!.trim(),
        url: url,
        snippet: (citation is Map ? citation['content']?.toString() : null) ?? '',
      ),
    );
  }
  return out;
}

/// Gemini reports grounding per candidate.
List<SearchResult> _geminiCitations(Map<String, dynamic> json) {
  final candidates = json['candidates'];
  if (candidates is! List) return const [];
  final out = <SearchResult>[];
  final seen = <String>{};
  for (final candidate in candidates.whereType<Map>()) {
    final meta = candidate['groundingMetadata'];
    if (meta is! Map) continue;
    final chunks = meta['groundingChunks'];
    if (chunks is! List) continue;
    for (final chunk in chunks.whereType<Map>()) {
      final web = chunk['web'];
      if (web is! Map) continue;
      final url = web['uri']?.toString();
      if (url == null || !url.startsWith('http') || !seen.add(url)) continue;
      out.add(
        SearchResult(
          title: web['title']?.toString() ?? url,
          url: url,
          snippet: '',
        ),
      );
    }
  }
  return out;
}

/// Splits `data:image/png;base64,AAAA` into its media type and payload.
(String, String)? _splitDataUrl(String url) {
  if (!url.startsWith('data:')) return null;
  final comma = url.indexOf(',');
  if (comma < 0) return null;
  final meta = url.substring(5, comma);
  final data = url.substring(comma + 1);
  final mime = meta.split(';').first;
  if (mime.isEmpty || data.isEmpty) return null;
  return (mime, data);
}

/// Appends [path] to a provider base URL, tolerating a base that already ends
/// with the same segment (for example `/v1` + `/chat/completions`).
String joinUrl(String base, String path) {
  final normalizedBase = normalizeBase(base);
  final normalizedPath = path.startsWith('/') ? path : '/$path';
  return '$normalizedBase$normalizedPath';
}
