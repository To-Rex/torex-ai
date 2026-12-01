@Tags(['live'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:torex_ai/features/search/domain/search_models.dart';
import 'package:torex_ai/features/web_search/data/search_engines.dart';
import 'package:torex_ai/features/web_search/data/search_service.dart';

/// Hits the real Tavily API with the key from .env.demo.
///
/// Tagged `live` so it never runs in CI: it costs a request and depends on the
/// network. Run it deliberately:
///   flutter test test/integration/live_tavily_test.dart
void main() {
  String? readKey() {
    final file = File('.env.demo');
    if (!file.existsSync()) return null;
    for (final line in file.readAsLinesSync()) {
      final trimmed = line.trim();
      if (trimmed.startsWith('#')) continue;
      for (final prefix in const ['TAVILY_API_KEY=', 'TAVILY_DEMO_KEY=']) {
        if (trimmed.startsWith(prefix)) {
          final value = trimmed.substring(prefix.length).trim();
          if (value.isNotEmpty) return value;
        }
      }
    }
    return null;
  }

  test('Tavily returns pages through the real engine', () async {
    final key = readKey();
    if (key == null) {
      markTestSkipped('no Tavily key in .env.demo');
      return;
    }

    final service = ClientSearchService(client: http.Client());
    addTearDown(service.dispose);

    final outcome = await service.search(
      query: 'Tavily Search API',
      engines: const [SearchEngines.tavily],
      keys: {'tavily': key},
      maxResults: 3,
    );

    expect(outcome.mode, SearchMode.client);
    expect(outcome.bundle!.engine, 'tavily');
    expect(outcome.results, isNotEmpty);

    final first = outcome.results.first;
    expect(first.url, startsWith('http'));
    expect(first.title, isNotEmpty);
    expect(first.domain, isNotEmpty);

    // The context handed to the model must be bounded and numbered.
    final context = outcome.bundle!.toContext();
    expect(context, contains('[1]'));
    expect(context.length, lessThan(6000));
  });

  test('a bad key fails cleanly instead of hanging', () async {
    final service = ClientSearchService(client: http.Client());
    addTearDown(service.dispose);

    final outcome = await service.search(
      query: 'test',
      engines: const [SearchEngines.tavily],
      keys: const {'tavily': 'tvly-invalid-for-test'},
      maxResults: 1,
    );

    expect(outcome.mode, SearchMode.none);
    expect(outcome.failure, contains('tavily'));
  });
}
