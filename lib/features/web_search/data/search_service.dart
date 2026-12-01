import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/errors/failure.dart';
import '../../search/domain/search_models.dart';
import 'search_engines.dart';

/// Runs a search through a dedicated engine, with the engines tried in order.
///
/// The order matters: the first engine that has a key is the one that runs, so
/// a user with only a Brave key still gets results even though Tavily is listed
/// first.
class ClientSearchService {
  ClientSearchService({
    http.Client? client,
    this.timeout = const Duration(seconds: 20),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final Duration timeout;

  /// [keys] is keyed by engine id; [engines] preserves the user's preference.
  Future<SearchOutcome> search({
    required String query,
    required List<SearchEngine> engines,
    required Map<String, String> keys,
    String? baseUrl,
    int maxResults = 5,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return SearchOutcome.none(trimmed, failure: 'empty');

    final tried = <String>[];
    for (final engine in engines) {
      final key = keys[engine.id] ?? '';
      if (engine.requiresKey && key.isEmpty) {
        tried.add('${engine.id}:no-key');
        continue;
      }
      if (engine is SearxngEngine && (baseUrl ?? '').trim().isEmpty) {
        tried.add('${engine.id}:no-url');
        continue;
      }

      try {
        final results = await engine.search(
          query: trimmed,
          apiKey: key,
          client: _client,
          baseUrl: baseUrl,
          maxResults: maxResults,
          timeout: timeout,
        );
        if (results.isEmpty) {
          tried.add('${engine.id}:empty');
          continue;
        }
        return SearchOutcome(
          mode: SearchMode.client,
          query: trimmed,
          bundle: SearchBundle(
            query: trimmed,
            results: results,
            engine: engine.id,
          ),
        );
      } on FailureMarker catch (error) {
        tried.add('${engine.id}:${error.message}');
      } on AppFailure catch (error) {
        tried.add('${engine.id}:${error.kind.name}');
      } on Object catch (error) {
        tried.add('${engine.id}:${error.runtimeType}');
      }
    }

    return SearchOutcome.none(trimmed, failure: tried.join(', '));
  }

  void dispose() => _client.close();
}

/// Performs the provider's own search and turns its citations into results.
///
/// OpenAI, Grok and Gemini can browse on their side. Rather than duplicating
/// three dialects, this service probes once per provider/model pair with a tiny
/// request and remembers the answer, so the main request stays untouched.
class ServerSearchProbe {
  ServerSearchProbe({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;
  final _cache = <String, bool>{};

  /// Cheap unsupported-parameter check.
  ///
  /// Providers validate the whole body before generating, so an unsupported
  /// field is rejected immediately with 400/422 and no tokens are billed.
  Future<bool> supports({
    required String providerId,
    required String baseUrl,
    required String apiKey,
    required String model,
    required String kind,
    Map<String, String> headers = const {},
  }) async {
    final cacheKey = '$providerId::$model';
    final cached = _cache[cacheKey];
    if (cached != null) return cached;

    final uri = Uri.tryParse(
      '${baseUrl.replaceAll(RegExp(r'/+$'), '')}/chat/completions',
    );
    if (uri == null) return false;

    try {
      final response = await _client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $apiKey',
              ...headers,
            },
            body: jsonEncode({
              'model': model,
              'messages': [
                {'role': 'user', 'content': 'ping'},
              ],
              // The field under test. Providers that do not know it reject the
              // body before doing any work.
              'web_search_options': const {},
              'max_tokens': 1,
              'stream': false,
            }),
          )
          .timeout(const Duration(seconds: 12));

      // 400/422 means the field was rejected; anything else means it is
      // understood (or the key is the only problem, which the real request
      // will report properly).
      final accepted = response.statusCode != 400 &&
          response.statusCode != 422 &&
          response.statusCode != 404;
      _cache[cacheKey] = accepted;
      return accepted;
    } on Object {
      // A network failure says nothing about support; do not cache it.
      return false;
    }
  }

  /// Pulls citations out of a provider payload.
  ///
  /// OpenAI and xAI attach `annotations`/`citations`; Gemini uses
  /// `groundingMetadata`. All of them carry a title and a uri.
  static List<SearchResult> citationsFrom(Map<String, dynamic> json) {
    final out = <SearchResult>[];
    final seen = <String>{};

    void add(String? title, String? url, [String? snippet]) {
      final uri = (url ?? '').trim();
      if (uri.isEmpty || !uri.startsWith('http')) return;
      if (!seen.add(uri)) return;
      out.add(
        SearchResult(
          title: (title ?? '').trim().isEmpty ? uri : title!.trim(),
          url: uri,
          snippet: (snippet ?? '').trim(),
        ),
      );
    }

    void walkCandidates(Object? candidates) {
      if (candidates is! List) return;
      for (final candidate in candidates.whereType<Map>()) {
        final meta = candidate['groundingMetadata'];
        if (meta is Map) {
          final chunks = meta['groundingChunks'];
          if (chunks is List) {
            for (final chunk in chunks.whereType<Map>()) {
              final web = chunk['web'];
              if (web is Map) {
                add(web['title']?.toString(), web['uri']?.toString());
              }
            }
          }
        }
      }
    }

    void walkChoices(Object? choices) {
      if (choices is! List) return;
      for (final choice in choices.whereType<Map>()) {
        final message = choice['message'];
        final target = message is Map ? message : choice['delta'];
        if (target is! Map) continue;

        final annotations = target['annotations'];
        if (annotations is List) {
          for (final a in annotations.whereType<Map>()) {
            if (a['type'] == 'url_citation') {
              final citation = a['url_citation'];
              if (citation is Map) {
                add(
                  citation['title']?.toString(),
                  citation['url']?.toString(),
                  citation['content']?.toString(),
                );
              } else {
                add(a['title']?.toString(), a['url']?.toString());
              }
            }
          }
        }

        final citations = target['citations'];
        if (citations is List) {
          for (final c in citations) {
            if (c is String) {
              add(null, c);
            } else if (c is Map) {
              add(c['title']?.toString(), c['url']?.toString());
            }
          }
        }
      }
      walkCandidates(choices);
    }

    walkChoices(json['choices']);
    walkCandidates(json['candidates']);
    // Gemini can also surface a redirect list at the top level.
    walkCandidates(json);
    return out;
  }

  void dispose() => _client.close();
}
