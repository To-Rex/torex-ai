import 'dart:async';

import '../../search/domain/search_models.dart';

/// A single incremental chunk emitted while a reply streams in.
///
/// [reasoning] carries a model's private chain of thought (Deploy and other
/// OpenAI-compatible gateways stream it as `reasoning_content`). It is shown in
/// a separate, collapsed block and never merged into the answer body.
class StreamDelta {
  const StreamDelta({
    this.content,
    this.reasoning,
    this.model,
    this.done = false,
    this.citations,
    this.promptTokens,
    this.completionTokens,
  });

  final String? content;
  final String? reasoning;
  final String? model;
  final bool done;

  /// Pages the provider says it used, when it browsed on its own.
  final List<SearchResult>? citations;

  /// Exact counts the provider reported. Null when it did not, in which case
  /// the caller estimates instead of showing nothing.
  final int? promptTokens;
  final int? completionTokens;
}

/// Reads a `usage` object out of an OpenAI-compatible payload.
///
/// Providers disagree on names (`prompt_tokens` vs `input_tokens`) and send the
/// block on a different chunk (usually the last, sometimes the first), so both
/// spellings are accepted wherever it appears.
({int? prompt, int? completion}) usageFrom(Object? json) {
  if (json is! Map) return (prompt: null, completion: null);
  final usage = json['usage'] ?? json['usageMetadata'];
  if (usage is! Map) return (prompt: null, completion: null);

  int? pick(List<String> keys) {
    for (final key in keys) {
      final value = usage[key];
      if (value is int) return value;
      if (value is num) return value.round();
    }
    return null;
  }

  return (
    prompt: pick(const ['prompt_tokens', 'input_tokens', 'promptTokenCount']),
    completion: pick(const [
      'completion_tokens',
      'output_tokens',
      'candidatesTokenCount',
    ]),
  );
}

/// Raised when the user (or the app) aborts an in-flight generation.
class GenerationCancelled implements Exception {
  const GenerationCancelled();
  @override
  String toString() => 'GenerationCancelled';
}

class ChatMessage {
  const ChatMessage({
    required this.role,
    required this.content,
    this.name,
    this.imageDataUrls = const [],
  });

  final ChatRole role;
  final String content;
  final String? name;

  /// `data:image/...;base64,...` payloads sent alongside the text.
  final List<String> imageDataUrls;

  bool get hasImages => imageDataUrls.isNotEmpty;

  /// OpenAI/Gemini "content parts" form. Collapses back to a plain string when
  /// there are no images so text-only requests stay identical to before.
  Object get contentPayload {
    if (imageDataUrls.isEmpty) return content;
    return [
      if (content.isNotEmpty) {'type': 'text', 'text': content},
      for (final url in imageDataUrls)
        {
          'type': 'image_url',
          'image_url': {'url': url},
        },
    ];
  }

  Map<String, dynamic> toJson() {
    final payload = <String, dynamic>{'role': role.wire};
    if (imageDataUrls.isEmpty) {
      if (content.isNotEmpty) payload['content'] = content;
    } else {
      payload['content'] = contentPayload;
    }
    if (name != null) payload['name'] = name;
    return payload;
  }
}

enum ChatRole {
  system('system'),
  user('user'),
  assistant('assistant');

  const ChatRole(this.wire);
  final String wire;

  static ChatRole fromWire(String? wire) => switch (wire) {
    'system' => ChatRole.system,
    'assistant' => ChatRole.assistant,
    _ => ChatRole.user,
  };
}

/// Everything a provider needs to produce a reply.
class CompletionRequest {
  const CompletionRequest({
    required this.model,
    required this.messages,
    this.temperature,
    this.maxTokens,
    this.stream = true,
    this.reasoningEffort,
    this.webSearch = false,
  });

  final String model;
  final List<ChatMessage> messages;
  final double? temperature;
  final int? maxTokens;
  final bool stream;

  /// Forwarded as `reasoning_effort` when the provider supports it.
  final String? reasoningEffort;

  /// Ask the provider to browse on its side (`web_search_options`).
  final bool webSearch;

  Map<String, dynamic> toJson({String? system}) {
    return {
      'model': model,
      'messages': [
        if (system != null && system.trim().isNotEmpty)
          {'role': 'system', 'content': system.trim()},
        ...messages.map((m) => m.toJson()),
      ],
      if (temperature != null) 'temperature': temperature,
      if (maxTokens != null) 'max_tokens': maxTokens,
      if (reasoningEffort != null) 'reasoning_effort': reasoningEffort,
      // Only sent when the user asked for search; the field is omitted
      // entirely otherwise so plain requests stay byte-identical.
      if (webSearch) 'web_search_options': const {},
      'stream': stream,
    };
  }
}

/// Abstract transport every AI provider implements.
///
/// Implementations must be stateless apart from their resolved config and must
/// surface localized-agnostic [AppFailure]s instead of raw exceptions.
abstract class AiProviderClient {
  String get kind;

  Stream<StreamDelta> stream({
    required CompletionRequest request,
    required ProviderConnection connection,
    required CancellationToken token,
  });

  /// Lightweight request used by "test connection".
  Future<void> ping({
    required ProviderConnection connection,
    required CancellationToken token,
  });
}

/// Immutable resolved credentials/config handed to a client per request.
class ProviderConnection {
  const ProviderConnection({
    required this.id,
    required this.kind,
    required this.baseUrl,
    required this.apiKey,
    this.headers = const {},
    this.timeout = const Duration(seconds: 90),
  });

  final String id;
  final String kind;
  final String baseUrl;
  final String? apiKey;
  final Map<String, String> headers;
  final Duration timeout;
}

/// Cooperative cancellation for streams and HTTP requests.
class CancellationToken {
  bool _cancelled = false;
  final _controller = StreamController<void>.broadcast();
  Completer<void>? _abort;

  bool get isCancelled => _cancelled;
  Stream<void> get onCancel => _controller.stream;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _controller.add(null);
    _abort?.complete();
  }

  /// Completes when the token is cancelled; used by HTTP clients.
  Future<void> get future {
    if (_cancelled) return Future.value();
    return (_abort ??= Completer<void>()).future;
  }

  void dispose() {
    _controller.close();
  }
}
