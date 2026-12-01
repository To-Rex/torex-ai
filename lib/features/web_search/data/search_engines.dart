import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../providers/domain/provider_models.dart';
import '../../search/domain/search_models.dart';

/// A search engine we call ourselves, used when the provider cannot search.
abstract class SearchEngine {
  String get id;

  /// Human label shown next to the results.
  String get label;

  /// True when the engine needs an API key before it can be used.
  bool get requiresKey;

  Future<List<SearchResult>> search({
    required String query,
    required String apiKey,
    required http.Client client,
    String? baseUrl,
    int maxResults,
    Duration timeout,
  });
}

/// Tavily — built for language models, returns an extracted answer plus pages.
class TavilyEngine implements SearchEngine {
  const TavilyEngine();

  @override
  String get id => 'tavily';
  @override
  String get label => 'Tavily';
  @override
  bool get requiresKey => true;

  @override
  Future<List<SearchResult>> search({
    required String query,
    required String apiKey,
    required http.Client client,
    String? baseUrl,
    int maxResults = 5,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final root = (baseUrl?.trim().isNotEmpty ?? false)
        ? baseUrl!.trim().replaceAll(RegExp(r'/+$'), '')
        : 'https://api.tavily.com';
    final response = await client
        .post(
          Uri.parse('$root/search'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $apiKey',
          },
          body: jsonEncode({
            'query': query,
            'max_results': maxResults,
            'include_answer': false,
            'search_depth': 'basic',
          }),
        )
        .timeout(timeout);

    if (response.statusCode >= 400) {
      throw failureForStatus(response.statusCode, body: response.body);
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map) return const [];
    final results = decoded['results'];
    if (results is! List) return const [];

    return results.whereType<Map>().map((raw) {
      final title = (raw['title'] ?? '').toString();
      final url = (raw['url'] ?? '').toString();
      final content =
          (raw['content'] ?? raw['raw_content'] ?? raw['snippet'] ?? '')
              .toString();
      return SearchResult(
        title: title.isEmpty ? url : title,
        url: url,
        snippet: content,
        source: 'Tavily',
        publishedAt: DateTime.tryParse(raw['published_date']?.toString() ?? ''),
      );
    }).where((r) => r.url.isNotEmpty).toList();
  }
}

/// Brave Search — independent index, generous free tier.
class BraveSearchEngine implements SearchEngine {
  const BraveSearchEngine();

  @override
  String get id => 'brave';
  @override
  String get label => 'Brave Search';
  @override
  bool get requiresKey => true;

  @override
  Future<List<SearchResult>> search({
    required String query,
    required String apiKey,
    required http.Client client,
    String? baseUrl,
    int maxResults = 5,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final root = (baseUrl?.trim().isNotEmpty ?? false)
        ? baseUrl!.trim().replaceAll(RegExp(r'/+$'), '')
        : 'https://api.search.brave.com/res/v1';
    final uri = Uri.parse('$root/web/search').replace(
      queryParameters: {'q': query, 'count': '$maxResults'},
    );

    final response = await client
        .get(
          uri,
          headers: {
            'Accept': 'application/json',
            'X-Subscription-Token': apiKey,
          },
        )
        .timeout(timeout);

    if (response.statusCode >= 400) {
      throw failureForStatus(response.statusCode, body: response.body);
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map) return const [];
    final web = decoded['web'];
    if (web is! Map) return const [];
    final results = web['results'];
    if (results is! List) return const [];

    return results.whereType<Map>().map((raw) {
      return SearchResult(
        title: (raw['title'] ?? '').toString(),
        url: (raw['url'] ?? '').toString(),
        snippet: (raw['description'] ?? '').toString(),
        source: 'Brave',
        publishedAt: DateTime.tryParse(raw['age']?.toString() ?? ''),
      );
    }).where((r) => r.url.isNotEmpty).toList();
  }
}

/// SearXNG — a self-hosted metasearch instance; no key, user supplies the URL.
class SearxngEngine implements SearchEngine {
  const SearxngEngine();

  @override
  String get id => 'searxng';
  @override
  String get label => 'SearXNG';
  @override
  bool get requiresKey => false;

  @override
  Future<List<SearchResult>> search({
    required String query,
    required String apiKey,
    required http.Client client,
    String? baseUrl,
    int maxResults = 5,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final root = baseUrl?.trim() ?? '';
    if (root.isEmpty) {
      throw const FailureMarker(
        'SearXNG needs a base URL (your own instance).',
      );
    }
    final uri = Uri.parse('${root.replaceAll(RegExp(r'/+$'), '')}/search')
        .replace(
          queryParameters: {
            'q': query,
            'format': 'json',
            'language': 'all',
          },
        );

    final response = await client
        .get(
          uri,
          headers: apiKey.isEmpty ? const {} : {'Authorization': apiKey},
        )
        .timeout(timeout);

    if (response.statusCode >= 400) {
      throw failureForStatus(response.statusCode, body: response.body);
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map) return const [];
    final results = decoded['results'];
    if (results is! List) return const [];

    return results.take(maxResults).whereType<Map>().map((raw) {
      return SearchResult(
        title: (raw['title'] ?? '').toString(),
        url: (raw['url'] ?? '').toString(),
        snippet: (raw['content'] ?? '').toString(),
        source: (raw['engine'] ?? 'SearXNG').toString(),
      );
    }).where((r) => r.url.isNotEmpty).toList();
  }
}

/// Rethrown by an engine when it is misconfigured rather than broken.
class FailureMarker implements Exception {
  const FailureMarker(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Resolves engine ids from configuration.
abstract final class SearchEngines {
  static const tavily = TavilyEngine();
  static const brave = BraveSearchEngine();
  static const searxng = SearxngEngine();

  static const all = <SearchEngine>[tavily, brave, searxng];

  static SearchEngine byId(String? id) {
    for (final engine in all) {
      if (engine.id == id) return engine;
    }
    return tavily;
  }
}
