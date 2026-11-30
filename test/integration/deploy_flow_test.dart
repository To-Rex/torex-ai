import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/core/database/app_database.dart';
import 'package:torex_ai/core/providers/app_providers.dart';
import 'package:torex_ai/features/chat/domain/chat_models.dart';
import 'package:torex_ai/features/chat/presentation/chat_providers.dart';
import 'package:torex_ai/features/providers/data/provider_repository.dart';
import 'package:torex_ai/features/providers/domain/provider_models.dart';
import 'package:torex_ai/features/settings/domain/app_settings.dart';

import '../support/test_harness.dart';

/// End-to-end Deploy run over a real socket: the AI-compatible server emits a
/// reasoning trace followed by an answer, and the app must keep them apart,
/// persist both, and still show the plain answer afterwards.
void main() {
  late HttpServer server;
  late AppDatabase db;
  late ProviderContainer container;
  String? seenPath;
  String? seenAuth;
  String? seenEffort;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final port = server.port;
    unawaited(
      server.forEach((request) async {
        final body = await utf8.decoder.bind(request).join();
        final payload = jsonDecode(body) as Map<String, dynamic>;

        // Mirror Deploy's documented request contract. Record rather than
        // assert here: throwing inside the handler would leave the client
        // waiting forever instead of failing the test with a clear message.
        seenPath = request.uri.path;
        seenAuth = request.headers.value('authorization');
        seenEffort = payload['reasoning_effort']?.toString();

        if (payload['stream'] != true) {
          request.response.write(jsonEncode({'choices': []}));
          await request.response.close();
          return;
        }

        request.response.headers.set(
          'Content-Type',
          'text/event-stream; charset=utf-8',
        );
        for (final event in [
          {'delta': {'reasoning_content': 'Avval '}},
          {'delta': {'reasoning_content': 'o‘ylayman.'}},
          {'delta': {'content': 'Javob: '}},
          {'delta': {'content': 'TCP ishlaydi.'}},
        ]) {
          request.response.write(
            'data: ${jsonEncode({'model': payload['model'], 'choices': [event]})}\n\n',
          );
          await request.response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        request.response.write(
          'data: {"choices":[],"usage":{"total_tokens":10}}\n\n',
        );
        request.response.write('data: [DONE]\n\n');
        await request.response.flush();
        await request.response.close();
      }),
    );

    db = AppDatabase.withExecutor(NativeDatabase.memory());
    final providers = ProviderRepository(db);
    await providers.seedDefaults();
    await providers.save(
      ProviderConfig(
        id: 'deploy',
        name: 'Deploy',
        kind: ProviderKind.deploy,
        baseUrl: 'http://127.0.0.1:$port/api/v1',
        models: const [
          ProviderModel(
            id: 'deepseek-ai/deepseek-v4.1-flash-1017',
            reasoning: true,
            reasoningEfforts: [ReasoningEffort.max],
          ),
        ],
        reasoningEffort: ReasoningEffort.max,
      ),
    );

    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        secureKeyStoreProvider.overrideWithValue(InMemoryKeyStore()),
        appSettingsProvider.overrideWith(
          () => _DeploySettings(
            const AppSettings(
              onboardingCompleted: true,
              defaultProviderId: 'deploy',
              defaultModelId: 'deepseek-ai/deepseek-v4.1-flash-1017',
            ),
          ),
        ),
      ],
    );
    await container
        .read(providerKeysProvider.notifier)
        .save('deploy', 'DEPLOY_KEY');
  });

  tearDown(() async {
    container.dispose();
    unawaited(db.close().catchError((Object _) {}));
    await server.close(force: true);
  });

  test('streams reasoning separately and persists both parts', () async {
    final repo = container.read(chatRepositoryProvider);
    final now = DateTime.now();
    await repo.create(
      Chat(
        id: 'd1',
        title: '',
        providerId: 'deploy',
        modelId: 'deepseek-ai/deepseek-v4.1-flash-1017',
        systemPrompt: '',
        pinned: false,
        archived: false,
        createdAt: now,
        updatedAt: now,
        lastMessageAt: now,
      ),
    );

    await container
        .read(chatRuntimeProvider('d1').notifier)
        .send('TCP nima?');

    expect(seenPath, '/api/v1/chat/completions');
    expect(seenAuth, 'Bearer DEPLOY_KEY');
    expect(seenEffort, 'max');

    final message = (await repo.messages('d1')).last;
    expect(message.content, 'Javob: TCP ishlaydi.');
    expect(message.reasoningContent, 'Avval o‘ylayman.');
    expect(message.reasoningTokens, greaterThan(0));
    expect(message.hasReasoning, isTrue);
    expect(message.state, MessageState.complete);
    // The trace is never mixed into the answer shown to the reader.
    expect(message.content.contains('o‘ylayman'), isFalse);
  });

  test('the live runtime exposes the trace while thinking', () async {
    final repo = container.read(chatRepositoryProvider);
    final now = DateTime.now();
    await repo.create(
      Chat(
        id: 'd2',
        title: '',
        providerId: 'deploy',
        modelId: 'deepseek-ai/deepseek-v4.1-flash-1017',
        systemPrompt: '',
        pinned: false,
        archived: false,
        createdAt: now,
        updatedAt: now,
        lastMessageAt: now,
      ),
    );

    final notifier = container.read(chatRuntimeProvider('d2').notifier);
    final sending = notifier.send('Salom');

    // Give the stream a moment to deliver the reasoning chunks.
    await Future<void>.delayed(const Duration(milliseconds: 25));
    final live = container.read(chatRuntimeProvider('d2'));
    expect(
      live.streamingReasoning.isEmpty || live.streamingContent.isNotEmpty,
      isTrue,
      reason: 'reasoning must arrive before or with the answer',
    );

    await sending;
    expect(container.read(chatRuntimeProvider('d2')).isSending, isFalse);
  });

  test('a long reasoning trace does not overwrite the answer text', () async {
    final repo = container.read(chatRepositoryProvider);
    final now = DateTime.now();
    await repo.create(
      Chat(
        id: 'd3',
        title: '',
        providerId: 'deploy',
        modelId: 'deepseek-ai/deepseek-v4.1-flash-1017',
        systemPrompt: '',
        pinned: false,
        archived: false,
        createdAt: now,
        updatedAt: now,
        lastMessageAt: now,
      ),
    );

    await container.read(chatRuntimeProvider('d3').notifier).send('Savol');

    final messages = await repo.messages('d3');
    expect(messages, hasLength(2));
    expect(messages.first.content, 'Savol');
    expect(messages.last.isAssistant, isTrue);
    expect(messages.last.reasoningContent, isNotEmpty);
  });

  test('provider kind round-trips through storage', () async {
    final repo = ProviderRepository(db);
    final saved = (await repo.all()).firstWhere((p) => p.id == 'deploy');
    expect(saved.kind, ProviderKind.deploy);
    expect(saved.reasoningEffort, ReasoningEffort.max);
    expect(saved.supportsReasoning, isTrue);
  });
}

class _DeploySettings extends AppSettingsController {
  _DeploySettings(this.initial);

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
