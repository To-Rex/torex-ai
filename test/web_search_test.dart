import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:torex_ai/core/errors/failure.dart';
import 'package:torex_ai/core/utils/text_utils.dart';
import 'package:torex_ai/features/providers/data/provider_clients.dart';
import 'package:torex_ai/features/providers/domain/provider_contract.dart';
import 'package:torex_ai/features/search/domain/search_models.dart';
import 'package:torex_ai/features/web_search/data/search_engines.dart';
import 'package:torex_ai/features/web_search/data/search_service.dart';

/// Web search: the two paths, their fallback order, and what reaches the model.
void main() {
  group('search context sent to the model', () {
    SearchBundle bundle(List<SearchResult> results) => SearchBundle(
      query: 'dollar kursi',
      results: results,
      engine: 'tavily',
    );

    test('numbers each source so the answer can cite it', () {
      final text = bundle([
        const SearchResult(
          title: 'Markaziy bank',
          url: 'https://cbu.uz/kurs',
          snippet: '1 USD = 12 640 so‘m',
        ),
        const SearchResult(
          title: 'Banklar',
          url: 'https://bank.uz',
          snippet: 'Kurs bugun',
        ),
      ]).toContext();

      expect(text, contains('[1] Markaziy bank'));
      expect(text, contains('[2] Banklar'));
      expect(text, contains('12 640'));
      expect(text, contains('https://cbu.uz/kurs'));
    });

    test('bounds the context so tokens stay predictable', () {
      final long = SearchResult(
        title: 'Long',
        url: 'https://example.com',
        snippet: 'x' * 5000,
      );
      final text = bundle([long]).toContext(maxCharsPerResult: 100);
      expect(text.length, lessThan(300));
      expect(text, contains('…'));
    });

    test('limits how many results are injected', () {
      final many = List.generate(
        9,
        (i) => SearchResult(
          title: 'R$i',
          url: 'https://e$i.com',
          snippet: 's',
        ),
      );
      final text = bundle(many).toContext(maxResults: 3);
      expect(text, contains('[3]'));
      expect(text, isNot(contains('[4]')));
    });

    test('an empty bundle produces no context', () {
      expect(bundle(const []).toContext(), isEmpty);
    });

    test('domain strips the www prefix', () {
      const result = SearchResult(
        title: 't',
        url: 'https://www.example.com/a/b',
        snippet: '',
      );
      expect(result.domain, 'example.com');
    });
  });

  group('bundle persistence', () {
    test('round-trips through JSON', () {
      const original = SearchBundle(
        query: 'flutter riverpod',
        engine: 'brave',
        fromProvider: false,
        results: [
          SearchResult(
            title: 'Riverpod docs',
            url: 'https://riverpod.dev',
            snippet: 'A reactive caching framework',
            source: 'Brave',
          ),
        ],
      );

      final decoded = SearchBundle.decode(original.encode());
      expect(decoded, isNotNull);
      expect(decoded!.query, 'flutter riverpod');
      expect(decoded.engine, 'brave');
      expect(decoded.results, hasLength(1));
      expect(decoded.results.single.title, 'Riverpod docs');
      expect(decoded.results.single.url, 'https://riverpod.dev');
    });

    test('malformed input decodes to null instead of throwing', () {
      expect(SearchBundle.decode('{not json'), isNull);
      expect(SearchBundle.decode(''), isNull);
      expect(SearchBundle.decode(null), isNull);
    });
  });

  group('search query building', () {
    test('keeps a standalone question as-is', () {
      final query = buildSearchQuery(
        'Flutter 3.47 nima yangiliklar bilan keldi?',
      );
      expect(query, contains('Flutter 3.47'));
    });

    test('adds the previous turn for a short follow-up', () {
      final query = buildSearchQuery(
        'va narxi qancha?',
        previous: 'iPhone 16 Pro haqida ma’lumot ber',
      );
      expect(query, contains('iPhone 16 Pro'));
      expect(query, contains('narxi'));
    });

    test('adds context for pronoun openings', () {
      final query = buildSearchQuery(
        'unda qanday ishlaydi',
        previous: 'Riverpod provayderlari',
      );
      expect(query, contains('Riverpod provayderlari'));
    });

    test('strips markdown and code fences', () {
      final query = buildSearchQuery(
        'buni tushuntir\n\n```dart\nfinal x = 1;\n```\n**muhim**',
      );
      expect(query, isNot(contains('```')));
      expect(query, isNot(contains('**')));
    });

    test('caps extremely long prompts', () {
      final query = buildSearchQuery('so' * 400);
      expect(query.length, lessThanOrEqualTo(240));
    });
  });

  group('client-side engines', () {
    test('Tavily parses pages into results', () async {
      const engine = TavilyEngine();
      final client = MockClient((request) async {
        expect(request.url.toString(), 'https://api.tavily.com/search');
        expect(request.headers['Authorization'], 'Bearer tvly-test');
        return http.Response(
          jsonEncode({
            'results': [
              {
                'title': 'Markaziy bank',
                'url': 'https://cbu.uz',
                'content': 'Kurs 12 640',
              },
            ],
          }),
          200,
        );
      });

      final results = await engine.search(
        query: 'dollar',
        apiKey: 'tvly-test',
        client: client,
      );
      expect(results, hasLength(1));
      expect(results.single.title, 'Markaziy bank');
      expect(results.single.snippet, contains('12 640'));
    });

    test('Brave sends its subscription token', () async {
      const engine = BraveSearchEngine();
      final client = MockClient((request) async {
        expect(request.headers['X-Subscription-Token'], 'brave-key');
        expect(request.url.queryParameters['q'], 'riverpod');
        return http.Response(
          jsonEncode({
            'web': {
              'results': [
                {
                  'title': 'Riverpod',
                  'url': 'https://riverpod.dev',
                  'description': 'Docs',
                },
              ],
            },
          }),
          200,
        );
      });

      final results = await engine.search(
        query: 'riverpod',
        apiKey: 'brave-key',
        client: client,
      );
      expect(results.single.url, 'https://riverpod.dev');
    });

    test('SearXNG needs a base URL and says so', () async {
      const engine = SearxngEngine();
      await expectLater(
        engine.search(query: 'x', apiKey: '', client: MockClient((_) async {
          return http.Response('{}', 200);
        })),
        throwsA(isA<FailureMarker>()),
      );
    });

    test('an HTTP error surfaces as an AppFailure', () async {
      const engine = TavilyEngine();
      final client = MockClient((_) async => http.Response('nope', 401));
      await expectLater(
        engine.search(query: 'x', apiKey: 'k', client: client),
        throwsA(isA<AppFailure>()),
      );
    });
  });

  group('engine fallback order', () {
    test('uses the first engine that has a key', () async {
      final service = ClientSearchService(
        client: MockClient((request) async {
          expect(request.url.host, contains('brave'));
          return http.Response(
            jsonEncode({
              'web': {
                'results': [
                  {'title': 'B', 'url': 'https://b.com', 'description': 'd'},
                ],
              },
            }),
            200,
          );
        }),
      );

      final outcome = await service.search(
        query: 'test',
        engines: const [SearchEngines.tavily, SearchEngines.brave],
        // Tavily has no key, Brave does.
        keys: const {'brave': 'k'},
      );

      expect(outcome.mode, SearchMode.client);
      expect(outcome.bundle!.engine, 'brave');
      expect(outcome.results, hasLength(1));
    });

    test('falls through an engine that returns nothing', () async {
      var calls = 0;
      final service = ClientSearchService(
        client: MockClient((request) async {
          calls++;
          if (request.url.host.contains('tavily')) {
            return http.Response(jsonEncode({'results': []}), 200);
          }
          return http.Response(
            jsonEncode({
              'web': {
                'results': [
                  {'title': 'B', 'url': 'https://b.com', 'description': 'd'},
                ],
              },
            }),
            200,
          );
        }),
      );

      final outcome = await service.search(
        query: 'test',
        engines: const [SearchEngines.tavily, SearchEngines.brave],
        keys: const {'tavily': 'k', 'brave': 'k'},
      );

      expect(calls, 2);
      expect(outcome.bundle!.engine, 'brave');
    });

    test('reports why nothing worked', () async {
      final service = ClientSearchService(client: MockClient((_) async {
        return http.Response('{}', 200);
      }));

      final outcome = await service.search(
        query: 'test',
        engines: const [SearchEngines.tavily],
        keys: const {},
      );

      expect(outcome.mode, SearchMode.none);
      expect(outcome.searched, isFalse);
      expect(outcome.failure, contains('no-key'));
    });

    test('an empty query never hits the network', () async {
      var called = false;
      final service = ClientSearchService(client: MockClient((_) async {
        called = true;
        return http.Response('{}', 200);
      }));
      final outcome = await service.search(
        query: '   ',
        engines: const [SearchEngines.tavily],
        keys: const {'tavily': 'k'},
      );
      expect(called, isFalse);
      expect(outcome.mode, SearchMode.none);
    });
  });

  group('provider-side search', () {
    test('the request carries web_search_options only when asked', () {
      const plain = CompletionRequest(
        model: 'gpt-4o',
        messages: [ChatMessage(role: ChatRole.user, content: 'hi')],
      );
      expect(plain.toJson().containsKey('web_search_options'), isFalse);

      const searching = CompletionRequest(
        model: 'gpt-4o',
        messages: [ChatMessage(role: ChatRole.user, content: 'hi')],
        webSearch: true,
      );
      expect(searching.toJson()['web_search_options'], isNotNull);
    });

    test('Gemini asks for grounding as a tool', () {
      final client = GeminiClient();
      final body = client.bodyFor(
        const CompletionRequest(
          model: 'gemini-2.5-flash',
          messages: [ChatMessage(role: ChatRole.user, content: 'hi')],
          webSearch: true,
        ),
        const ProviderConnection(
          id: 'g',
          kind: 'gemini',
          baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
          apiKey: 'k',
        ),
      ) as Map<String, dynamic>;

      expect(body['tools'], isA<List>());
      expect((body['tools'] as List).first, contains('google_search'));
    });

    test('OpenAI annotations become citations', () {
      final client = OpenAiCompatibleClient();
      final delta = client.decodeEvent({
        'choices': [
          {
            'delta': {
              'content': 'Javob',
              'annotations': [
                {
                  'type': 'url_citation',
                  'url_citation': {
                    'url': 'https://cbu.uz',
                    'title': 'Markaziy bank',
                  },
                },
              ],
            },
          },
        ],
      });
      expect(delta?.citations, hasLength(1));
      expect(delta?.citations!.single.title, 'Markaziy bank');
    });

    test('Gemini grounding chunks become citations', () {
      final client = GeminiClient();
      final delta = client.decodeEvent({
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': 'Javob'},
              ],
            },
            'groundingMetadata': {
              'groundingChunks': [
                {
                  'web': {
                    'uri': 'https://example.com/a',
                    'title': 'Example',
                  },
                },
              ],
            },
          },
        ],
      });
      expect(delta?.citations, hasLength(1));
      expect(delta?.content, 'Javob');
    });

    test('duplicate citations are collapsed', () {
      final citations = ServerSearchProbe.citationsFrom({
        'candidates': [
          {
            'groundingMetadata': {
              'groundingChunks': [
                {
                  'web': {'uri': 'https://a.com', 'title': 'A'},
                },
                {
                  'web': {'uri': 'https://a.com', 'title': 'A again'},
                },
              ],
            },
          },
        ],
      });
      expect(citations, hasLength(1));
    });
  });
}
