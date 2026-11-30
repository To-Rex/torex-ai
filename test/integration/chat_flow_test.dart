import 'dart:async';
import 'dart:convert';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:torex_ai/core/database/app_database.dart';
import 'package:torex_ai/core/errors/failure.dart';
import 'package:torex_ai/core/providers/app_providers.dart';
import 'package:torex_ai/features/chat/domain/chat_models.dart';
import 'package:torex_ai/features/chat/presentation/chat_providers.dart';
import 'package:torex_ai/features/providers/data/provider_clients.dart';
import 'package:torex_ai/features/providers/data/provider_repository.dart';
import 'package:torex_ai/features/providers/domain/provider_contract.dart';
import 'package:torex_ai/features/providers/domain/provider_models.dart';
import 'package:torex_ai/features/settings/domain/app_settings.dart';
import '../support/test_harness.dart';




/// A factory that always returns a client wired to a scripted HTTP transport.
class ScriptedFactory implements ProviderClientFactory {
  ScriptedFactory({this.chunks = const [], this.status = 200});

  final List<String> chunks;
  final int status;

  /// Number of chunks emitted before the body closes; use [gate] to hold it.
  Completer<void>? gate;

  @override
  AiProviderClient create(ProviderKind kind) {
    return OpenAiCompatibleClient(
      client: MockClient.streaming((request, bodyStream) async {
        await bodyStream.bytesToString();
        final controller = StreamController<List<int>>();
        for (final chunk in chunks) {
          controller.add(
            utf8.encode(
              'data: {"choices":[{"delta":{"content":${jsonEncode(chunk)}}}]}\n\n',
            ),
          );
        }
        if (gate != null) {
          // Hold the body open so tests can cancel mid-flight.
          controller.add(
            utf8.encode('data: {"choices":[{"delta":{"content":""}}]}\n\n'),
          );
          unawaited(
            gate!.future.then((_) {
              for (var i = 0; i < 6; i++) {
                controller.add(
                  utf8.encode(
                    'data: {"choices":[{"delta":{"content":"…"}}]}\n\n',
                  ),
                );
              }
              controller.add(utf8.encode('data: [DONE]\n\n'));
              unawaited(controller.close());
            }),
          );
        } else {
          controller.add(utf8.encode('data: [DONE]\n\n'));
          unawaited(controller.close());
        }
        return http.StreamedResponse(controller.stream, status);
      }),
    );
  }
}

void main() {
  late AppDatabase db;
  late ProviderContainer container;

  Future<void> boot(ScriptedFactory factory) async {
    db = AppDatabase.withExecutor(NativeDatabase.memory());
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

    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        secureKeyStoreProvider.overrideWithValue(InMemoryKeyStore()),
        providerClientFactoryProvider.overrideWithValue(factory),
        appSettingsProvider.overrideWith(
          () => _TestSettings(
            const AppSettings(
              onboardingCompleted: true,
              defaultProviderId: 'test',
              defaultModelId: 'test-model',
            ),
          ),
        ),
      ],
    );
    await container.read(providerKeysProvider.notifier).save('test', 'sk-test');

  }

  Future<Chat> seedChat(String id) async {
    final repo = container.read(chatRepositoryProvider);
    final now = DateTime.now();
    final chat = Chat(
      id: id,
      title: '',
      providerId: 'test',
      modelId: 'test-model',
      systemPrompt: '',
      pinned: false,
      archived: false,
      createdAt: now,
      updatedAt: now,
      lastMessageAt: now,
    );
    await repo.create(chat);
    return chat;
  }

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  test('send streams an answer, persists it and derives a title', () async {
    await boot(ScriptedFactory(chunks: ['Salom', ', dunyo']));
    await seedChat('c1');

    await container
        .read(chatRuntimeProvider('c1').notifier)
        .send('Dart tilida generics nima?');

    final repo = container.read(chatRepositoryProvider);
    final messages = await repo.messages('c1');
    expect(messages, hasLength(2));
    expect(messages.first.role, MessageRole.user);
    expect(messages.first.content, 'Dart tilida generics nima?');
    expect(messages.last.role, MessageRole.assistant);
    expect(messages.last.content, 'Salom, dunyo');
    expect(messages.last.state, MessageState.complete);
    expect(messages.last.tokenCount, greaterThan(0));

    final saved = await repo.getChat('c1');
    expect(saved!.title, startsWith('Dart tilida generics'));
    expect(container.read(chatRuntimeProvider('c1')).isSending, isFalse);
  });

  test('an HTTP failure records a failed turn with its error kind', () async {
    await boot(ScriptedFactory(chunks: ['x'], status: 500));
    await seedChat('c2');

    await container.read(chatRuntimeProvider('c2').notifier).send('Salom');

    final messages =
        await container.read(chatRepositoryProvider).messages('c2');
    expect(messages.last.state, MessageState.failed);
    expect(messages.last.errorKind, FailureKind.server.name);
    final runtime = container.read(chatRuntimeProvider('c2'));
    expect(runtime.lastFailure?.kind, FailureKind.server);
  });

  test('stop() finalizes the partial answer as stopped', () async {
    final factory = ScriptedFactory(chunks: ['birinchi '])
      ..gate = Completer<void>();
    await boot(factory);
    await seedChat('c3');

    final notifier = container.read(chatRuntimeProvider('c3').notifier);
    final sending = notifier.send('Salom');
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(container.read(chatRuntimeProvider('c3')).isSending, isTrue);

    notifier.stop();
    await sending;

    final messages =
        await container.read(chatRepositoryProvider).messages('c3');
    expect(messages.last.state, MessageState.stopped);
    expect(messages.last.content, 'birinchi');
    factory.gate!.complete();
  });

  test('regenerate keeps one user turn and replaces the answer', () async {
    await boot(ScriptedFactory(chunks: ['javob']));
    await seedChat('c4');

    final notifier = container.read(chatRuntimeProvider('c4').notifier);
    await notifier.send('Birinchi savol');
    await notifier.regenerate();

    final messages =
        await container.read(chatRepositoryProvider).messages('c4');
    expect(messages.where((m) => m.role == MessageRole.user), hasLength(1));
    expect(
      messages.where((m) => m.role == MessageRole.assistant),
      hasLength(1),
    );
  });

  test('editAndResend truncates later turns and regenerates', () async {
    await boot(ScriptedFactory(chunks: ['javob']));
    await seedChat('c5');

    final notifier = container.read(chatRuntimeProvider('c5').notifier);
    await notifier.send('Eski savol');
    final before =
        await container.read(chatRepositoryProvider).messages('c5');
    final userMessage = before.firstWhere((m) => m.isUser);

    await notifier.editAndResend(userMessage.id, 'Yangi savol');

    final after =
        await container.read(chatRepositoryProvider).messages('c5');
    expect(after.where((m) => m.isUser), hasLength(1));
    expect(after.first.content, 'Yangi savol');
    expect(after.where((m) => m.isAssistant), hasLength(1));
  });

  test('a missing key surfaces noApiKey without creating a turn', () async {
    await boot(ScriptedFactory(chunks: ['javob']));
    await seedChat('c6');
    await container.read(providerKeysProvider.notifier).remove('test');

    await container.read(chatRuntimeProvider('c6').notifier).send('Salom');

    final messages =
        await container.read(chatRepositoryProvider).messages('c6');
    expect(messages.where((m) => m.isAssistant), isEmpty);
    expect(
      container.read(chatRuntimeProvider('c6')).lastFailure?.kind,
      FailureKind.noApiKey,
    );
  });

  test('an empty message is ignored', () async {
    await boot(ScriptedFactory(chunks: ['javob']));
    await seedChat('c7');

    await container.read(chatRuntimeProvider('c7').notifier).send('   ');

    final messages =
        await container.read(chatRepositoryProvider).messages('c7');
    expect(messages, isEmpty);
  });

  test('streaming state exposes partial content while it arrives', () async {
    final factory = ScriptedFactory(chunks: ['birinchi ', 'ikkinchi'])
      ..gate = Completer<void>();
    await boot(factory);
    await seedChat('c8');

    final notifier = container.read(chatRuntimeProvider('c8').notifier);
    final sending = notifier.send('Salom');
    await Future<void>.delayed(const Duration(milliseconds: 120));

    final live = container.read(chatRuntimeProvider('c8'));
    expect(live.isStreaming, isTrue);
    expect(live.streamingContent, contains('birinchi'));

    notifier.stop();
    await sending;
    factory.gate!.complete();
  });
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
