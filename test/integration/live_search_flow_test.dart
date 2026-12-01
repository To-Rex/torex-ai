@Tags(['live'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:torex_ai/core/database/app_database.dart';
import 'package:torex_ai/core/providers/app_providers.dart';
import 'package:torex_ai/features/chat/domain/chat_models.dart';
import 'package:torex_ai/features/chat/presentation/chat_providers.dart';
import 'package:torex_ai/features/providers/data/provider_clients.dart';
import 'package:torex_ai/features/providers/data/provider_repository.dart';
import 'package:torex_ai/features/providers/domain/provider_contract.dart';
import 'package:torex_ai/features/providers/domain/provider_models.dart';
import 'package:torex_ai/features/search/domain/search_models.dart';
import 'package:torex_ai/features/settings/domain/app_settings.dart';
import 'package:torex_ai/features/web_search/data/search_service.dart';
import 'package:torex_ai/features/web_search/presentation/search_providers.dart';

import '../support/test_harness.dart';

/// The whole feature, end to end, with a real Tavily request.
///
/// The other search tests stub each part. This one takes the app's actual
/// `send()` path: the router decides, Tavily answers over the network, the
/// pages are injected into the model request, and the provenance is stored on
/// the reply. Tagged `live`, so CI never runs it.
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

  test('a grounded answer carries live sources and stores them', () async {
    final key = readKey();
    if (key == null) {
      markTestSkipped('no Tavily key in .env.demo');
      return;
    }

    final db = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(db.close);

    // What the model was actually asked, so the injection can be inspected.
    final sentBodies = <Map<String, dynamic>>[];

    final repo = ProviderRepository(db);
    await repo.seedDefaults();
    await repo.save(
      const ProviderConfig(
        id: 'test',
        name: 'Test provider',
        kind: ProviderKind.openai,
        baseUrl: 'https://example.com/v1',
        models: [ProviderModel(id: 'test-model')],
      ),
    );

    final factory = _RecordingFactory(sentBodies);
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        secureKeyStoreProvider.overrideWithValue(InMemoryKeyStore()),
        providerClientFactoryProvider.overrideWithValue(factory),
        // The real search service, over the real network.
        clientSearchServiceProvider.overrideWith(
          (ref) => ClientSearchService(client: http.Client()),
        ),
        appSettingsProvider.overrideWith(
          () => _TestSettings(
            const AppSettings(
              onboardingCompleted: true,
              defaultProviderId: 'test',
              defaultModelId: 'test-model',
              webSearchEnabled: true,
              searchEngine: 'tavily',
              searchMaxResults: 3,
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    await container.read(providerKeysProvider.notifier).save('test', 'sk-test');
    await container
        .read(searchKeysProvider.notifier)
        .save('tavily', key);

    final now = DateTime.now();
    await container.read(chatRepositoryProvider).create(
      Chat(
        id: 'c1',
        title: '',
        providerId: 'test',
        modelId: 'test-model',
        systemPrompt: '',
        pinned: false,
        archived: false,
        createdAt: now,
        updatedAt: now,
        lastMessageAt: now,
      ),
    );

    await container
        .read(chatRuntimeProvider('c1').notifier)
        .send('Tavily Search API nima va u nima uchun kerak?');

    // 1. The provider was asked with the pages already in the prompt.
    expect(sentBodies, isNotEmpty);
    final body = sentBodies.last;
    final system = (body['messages'] as List)
        .whereType<Map>()
        .where((m) => m['role'] == 'system')
        .map((m) => (m['content'] ?? '').toString())
        .join('\n');
    expect(system, contains('[1]'), reason: 'sources must be numbered');
    expect(system, contains('https://'), reason: 'the URLs must be there');
    expect(
      system.toLowerCase(),
      contains('cite'),
      reason: 'the model must be told to reference its sources',
    );

    // 2. The answer is persisted with its provenance.
    final messages = await container
        .read(chatRepositoryProvider)
        .messages('c1');
    expect(messages, hasLength(2));
    expect(messages.last.role, MessageRole.assistant);
    expect(messages.last.content.trim(), isNotEmpty);

    final row = await db.getMessage(messages.last.id);
    final bundle = SearchBundle.decode(row!.searchJson);
    expect(bundle, isNotNull, reason: 'search provenance must be stored');
    expect(bundle!.engine, 'tavily');
    expect(bundle.results, isNotEmpty);
    expect(bundle.results.first.url, startsWith('http'));
    expect(bundle.query, isNotEmpty);

    // 3. And the transcript can render it again after a restart.
    final reread = await container
        .read(messageSearchProvider(messages.last.id).future);
    expect(reread, isNotNull);
    expect(reread!.results, isNotEmpty);
  });
}

/// Captures the request bodies and streams a plausible answer back.
class _RecordingFactory implements ProviderClientFactory {
  _RecordingFactory(this.bodies);

  final List<Map<String, dynamic>> bodies;

  @override
  AiProviderClient create(ProviderKind kind) {
    return OpenAiCompatibleClient(
      client: MockClient.streaming((request, bodyStream) async {
        final raw = await bodyStream.bytesToString();
        bodies.add(jsonDecode(raw) as Map<String, dynamic>);

        final controller = StreamController<List<int>>();
        for (final chunk in const ['Natijalar ', 'topildi ', '[1].']) {
          controller.add(
            utf8.encode(
              'data: {"choices":[{"delta":{"content":${jsonEncode(chunk)}}}]}\n\n',
            ),
          );
        }
        controller.add(utf8.encode('data: [DONE]\n\n'));
        unawaited(controller.close());
        return http.StreamedResponse(controller.stream, 200);
      }),
    );
  }
}

class _TestSettings extends AppSettingsController {
  _TestSettings(this.initial);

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
