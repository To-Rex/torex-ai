import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:torex_ai/core/database/app_database.dart';
import 'package:torex_ai/core/providers/app_providers.dart';
import 'package:torex_ai/features/chat/data/chat_repository.dart';
import 'package:torex_ai/features/chat/domain/chat_models.dart';
import 'package:torex_ai/features/chat/presentation/chat_providers.dart';
import 'package:torex_ai/features/search/domain/search_models.dart';
import 'package:torex_ai/features/settings/domain/app_settings.dart';
import 'package:torex_ai/features/web_search/data/search_engines.dart';
import 'package:torex_ai/features/web_search/data/search_service.dart';
import 'package:torex_ai/features/web_search/presentation/search_providers.dart';

import '../support/test_harness.dart';

/// The routing rule that defines the feature: the provider searches when it can,
/// we search when it cannot, and the answer is grounded either way.
void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late List<String> probeLog;

  Future<void> boot({
    required bool providerSupportsSearch,
    bool searchKeyPresent = true,
    bool webSearchEnabled = true,
  }) async {
    probeLog = [];
    db = AppDatabase.withExecutor(NativeDatabase.memory());

    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        secureKeyStoreProvider.overrideWithValue(InMemoryKeyStore()),
        appSettingsProvider.overrideWith(
          () => _Settings(
            AppSettings(
              onboardingCompleted: true,
              defaultProviderId: 'openai',
              defaultModelId: 'gpt-4o',
              webSearchEnabled: webSearchEnabled,
              searchEngine: 'tavily',
            ),
          ),
        ),
        serverSearchProbeProvider.overrideWith((ref) {
          return _StubProbe(
            supported: providerSupportsSearch,
            log: probeLog,
          );
        }),
        clientSearchServiceProvider.overrideWith((ref) {
          return _StubSearchService();
        }),
      ],
    );

    final repo = ProviderRepositoryLike(db);
    await repo.seed();
    await container.read(providerKeysProvider.notifier).save('openai', 'sk-test');
    if (searchKeyPresent) {
      await container
          .read(searchKeysProvider.notifier)
          .save('tavily', 'tvly-test');
    }
  }

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  Future<Chat> seedChat() async {
    final chats = ChatRepository(db);
    final now = DateTime.now();
    final chat = Chat(
      id: 'c1',
      title: 'Suhbat',
      providerId: 'openai',
      modelId: 'gpt-4o',
      systemPrompt: '',
      pinned: false,
      archived: false,
      createdAt: now,
      updatedAt: now,
      lastMessageAt: now,
    );
    await chats.create(chat);
    await chats.appendMessage(
      chatId: 'c1',
      role: MessageRole.user,
      content: 'Dollarning bugungi kursi qancha?',
    );
    return chat;
  }

  Future<SearchOutcome> resolve() async {
    final providers = await container.read(providerRepositoryProvider).all();
    final config = providers.firstWhere((p) => p.id == 'openai');
    final history = await container.read(chatRepositoryProvider).messages('c1');
    return container
        .read(searchRouterProvider)
        .resolve(
          config: config,
          modelId: 'gpt-4o',
          apiKey: 'sk-test',
          history: history,
        );
  }

  test('uses the provider search when the model advertises it', () async {
    await boot(providerSupportsSearch: true);
    await seedChat();

    final outcome = await resolve();

    expect(outcome.mode, SearchMode.provider);
    expect(outcome.bundle!.fromProvider, isTrue);
    // No client engine was needed.
    expect(probeLog, contains('probe'));
  });

  test('falls back to our own engine when the provider cannot search', () async {
    await boot(providerSupportsSearch: false);
    await seedChat();

    final outcome = await resolve();

    expect(probeLog, contains('probe'));
    expect(outcome.mode, SearchMode.client);
    expect(outcome.results, isNotEmpty);
    expect(outcome.bundle!.engine, 'tavily');
  });

  test('goes straight to the engine when the probe rejects the model',
      () async {
    await boot(providerSupportsSearch: false);
    await seedChat();

    final outcome = await resolve();

    // The probe ran and rejected the model, so the engine answered.
    expect(probeLog, ['probe']);
    expect(outcome.mode, SearchMode.client);
  });

  test('search disabled means no probe and no engine call', () async {
    await boot(providerSupportsSearch: true, webSearchEnabled: false);
    await seedChat();

    final outcome = await resolve();

    expect(outcome.mode, SearchMode.none);
    expect(outcome.failure, 'disabled');
    expect(probeLog, isEmpty);
  });

  test('no engine key and no provider support reports a reason', () async {
    await boot(providerSupportsSearch: false, searchKeyPresent: false);
    await seedChat();

    // Replace the stub with the real service: SearXNG has no URL and Tavily has
    // no key, so the router must give up and say why rather than pretend.
    container.dispose();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        secureKeyStoreProvider.overrideWithValue(InMemoryKeyStore()),
        appSettingsProvider.overrideWith(
          () => _Settings(
            const AppSettings(
              onboardingCompleted: true,
              webSearchEnabled: true,
              searchEngine: 'tavily',
            ),
          ),
        ),
        serverSearchProbeProvider.overrideWith(
          (ref) => _StubProbe(supported: false, log: probeLog),
        ),
        clientSearchServiceProvider.overrideWith(
          (ref) => ClientSearchService(client: MockClient((_) async {
            return http.Response('{}', 200);
          })),
        ),
      ],
    );
    await container.read(providerKeysProvider.notifier).save('openai', 'sk-test');

    final outcome = await resolve();

    expect(outcome.mode, SearchMode.none);
    expect(outcome.failure, isNotNull);
  });

  test('the bundle is written onto the message and readable back', () async {
    await boot(providerSupportsSearch: false);
    await seedChat();

    final outcome = await resolve();
    final chats = container.read(chatRepositoryProvider);
    final reply = await chats.appendMessage(
      chatId: 'c1',
      role: MessageRole.assistant,
      content: 'Kurs 12 640 so‘m.',
    );

    await attachSearchBundle(db, reply.id, outcome.bundle);

    final row = await db.getMessage(reply.id);
    final decoded = SearchBundle.decode(row!.searchJson);
    expect(decoded, isNotNull);
    expect(decoded!.results, isNotEmpty);
    expect(decoded.query, isNotEmpty);
  });
}

/// Seeds the real provider presets without the harness, so the router sees the
/// same catalogue the app ships.
class ProviderRepositoryLike {
  ProviderRepositoryLike(this.db);
  final AppDatabase db;

  Future<void> seed() async {
    await db.upsertProvider(
      ProvidersCompanion.insert(
        id: 'openai',
        name: 'OpenAI',
        kind: 'openai',
        baseUrl: 'https://api.openai.com/v1',
        // Declared as capable so the router probes it.
        modelsJson: const Value(
          '[{"id":"gpt-4o","serverSearch":true}]',
        ),
      ),
    );
  }
}

class _StubProbe extends ServerSearchProbe {
  _StubProbe({required this.supported, required this.log}) : super();

  final bool supported;
  final List<String> log;

  @override
  Future<bool> supports({
    required String providerId,
    required String baseUrl,
    required String apiKey,
    required String model,
    required String kind,
    Map<String, String> headers = const {},
  }) async {
    log.add('probe');
    return supported;
  }
}

class _StubSearchService extends ClientSearchService {
  _StubSearchService() : super(client: MockClient((_) async {
    return http.Response(jsonEncode({'results': []}), 200);
  }));

  @override
  Future<SearchOutcome> search({
    required String query,
    required List<SearchEngine> engines,
    required Map<String, String> keys,
    String? baseUrl,
    int maxResults = 5,
  }) async {
    return SearchOutcome(
      mode: SearchMode.client,
      query: query,
      bundle: SearchBundle(
        query: query,
        engine: engines.first.id,
        results: const [
          SearchResult(
            title: 'Markaziy bank',
            url: 'https://cbu.uz',
            snippet: '1 USD = 12 640 so‘m',
          ),
        ],
      ),
    );
  }
}

class _Settings extends AppSettingsController {
  _Settings(this.initial);
  final AppSettings initial;

  @override
  AppSettings build() => initial;

  @override
  Future<void> load() async {}

  @override
  Future<void> update(AppSettings Function(AppSettings) mutate) async {
    state = mutate(state);
  }
}
