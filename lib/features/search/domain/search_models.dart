import 'dart:convert';

/// One page returned by a search service.
class SearchResult {
  const SearchResult({
    required this.title,
    required this.url,
    required this.snippet,
    this.source,
    this.publishedAt,
  });

  final String title;
  final String url;
  final String snippet;
  final String? source;
  final DateTime? publishedAt;

  String get domain {
    final uri = Uri.tryParse(url);
    final host = uri?.host ?? '';
    return host.startsWith('www.') ? host.substring(4) : host;
  }

  Map<String, dynamic> toJson() => {
    'title': title,
    'url': url,
    'snippet': snippet,
    if (source != null) 'source': source,
    if (publishedAt != null) 'publishedAt': publishedAt!.toIso8601String(),
  };

  static SearchResult fromJson(Map<String, dynamic> json) => SearchResult(
    title: (json['title'] ?? '').toString(),
    url: (json['url'] ?? '').toString(),
    snippet: (json['snippet'] ?? '').toString(),
    source: json['source']?.toString(),
    publishedAt: DateTime.tryParse(json['publishedAt']?.toString() ?? ''),
  );
}

/// A completed search: the pages plus the query that produced them.
class SearchBundle {
  const SearchBundle({
    required this.query,
    required this.results,
    required this.engine,
    this.fromProvider = false,
  });

  final String query;
  final List<SearchResult> results;

  /// `openai`, `tavily`, `brave`, `searxng`, or the provider's own name.
  final String engine;

  /// True when the provider performed the search itself and only returned
  /// citations, so the pages were not fetched by us.
  final bool fromProvider;

  bool get isEmpty => results.isEmpty;

  /// Plain text handed to the model as context.
  ///
  /// Bounded on purpose: a model does not need the whole page, and we pay for
  /// every token. Each entry carries its number so the answer can cite `[1]`.
  String toContext({int maxResults = 5, int maxCharsPerResult = 700}) {
    if (results.isEmpty) return '';
    final buffer = StringBuffer();
    final limited = results.take(maxResults).toList();
    for (var i = 0; i < limited.length; i++) {
      final r = limited[i];
      final snippet = r.snippet.length > maxCharsPerResult
          ? '${r.snippet.substring(0, maxCharsPerResult)}…'
          : r.snippet;
      buffer
        ..writeln('[${i + 1}] ${r.title}')
        ..writeln(r.url);
      if (snippet.trim().isNotEmpty) buffer.writeln(snippet.trim());
      buffer.writeln();
    }
    return buffer.toString().trim();
  }

  Map<String, dynamic> toJson() => {
    'query': query,
    'engine': engine,
    'fromProvider': fromProvider,
    'results': results.map((r) => r.toJson()).toList(),
  };

  static SearchBundle fromJson(Map<String, dynamic> json) => SearchBundle(
    query: (json['query'] ?? '').toString(),
    engine: (json['engine'] ?? '').toString(),
    fromProvider: json['fromProvider'] == true,
    results: (json['results'] as List? ?? [])
        .whereType<Map>()
        .map((m) => SearchResult.fromJson(m.cast<String, dynamic>()))
        .toList(),
  );

  String encode() => jsonEncode(toJson());

  static SearchBundle? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return SearchBundle.fromJson(decoded.cast<String, dynamic>());
    } on FormatException {
      return null;
    }
  }
}

/// How a search got performed, which decides what the UI tells the user.
enum SearchMode {
  /// The provider searched and returned citations itself.
  provider('provider'),

  /// We searched through a dedicated engine and injected the context.
  client('client'),

  /// The key produced no results; the model answered from its own knowledge.
  none('none');

  const SearchMode(this.wire);
  final String wire;
}

/// What a search attempt produced, including why it fell back.
class SearchOutcome {
  const SearchOutcome({
    required this.mode,
    required this.query,
    this.bundle,
    this.failure,
  });

  final SearchMode mode;
  final String query;
  final SearchBundle? bundle;

  /// Human-readable reason the search did not happen, when it did not.
  final String? failure;

  bool get searched => mode != SearchMode.none;
  List<SearchResult> get results => bundle?.results ?? const [];

  static SearchOutcome none(String query, {String? failure}) =>
      SearchOutcome(mode: SearchMode.none, query: query, failure: failure);
}
