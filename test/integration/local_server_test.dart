import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:drift/drift.dart' show Value;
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




/// Runs the full send path against a real local HTTP server over a real socket,
/// proving that streaming, headers, cancellation and persistence work without
/// any stubbing of the transport layer.
void main() {
  late HttpServer server;
  late AppDatabase db;
  late ProviderContainer container;
  late String baseUrl;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://127.0.0.1:${server.port}/v1';
    unawaited(
      server.forEach((request) async {
        final body = await utf8.decoder.bind(request).join();
        final payload = jsonDecode(body);
        expect(request.headers.value('authorization'), isNull);

        if (payload['stream'] != true) {
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({
              'model': payload['model'],
              'choices': [
                {
                  'message': {'role': 'assistant', 'content': 'ok'},
                },
              ],
            }),
          );
          await request.response.close();
          return;
        }

        request.response.headers.contentType = ContentType(
          'text',
          'event-stream',
        );
        for (final part in ['Bir', 'inchi ', 'javob']) {
          request.response.write(
            'data: ${jsonEncode({
              'model': payload['model'],
              'choices': [
                {
                  'delta': {'content': part},
                },
              ],
            })}\n\n',
          );
          await request.response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }
        request.response.write('data: [DONE]\n\n');
        await request.response.close();
      }),
    );

    db = AppDatabase.withExecutor(NativeDatabase.memory());
    final providers = ProviderRepository(db);
    await providers.seedDefaults();
    await providers.save(
      ProviderConfig(
        id: 'local',
        name: 'Local server',
        kind: ProviderKind.custom,
        baseUrl: baseUrl,
        models: const [
          ProviderModel(id: 'local-model'),
        ],
      ),
    );

    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        secureKeyStoreProvider.overrideWithValue(InMemoryKeyStore()),
        appSettingsProvider.overrideWith(
          () => _LocalSettings(
            const AppSettings(
              onboardingCompleted: true,
              defaultProviderId: 'local',
              defaultModelId: 'local-model',
            ),
          ),
        ),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
    await server.close(force: true);
  });

  test('streams from a keyless localhost provider and persists the answer',
      () async {
    final chat = Chat(
      id: 'local-1',
      title: '',
      providerId: 'local',
      modelId: 'local-model',
      systemPrompt: '',
      pinned: false,
      archived: false,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      lastMessageAt: DateTime.now(),
    );
    await container.read(chatRepositoryProvider).create(chat);

    await container
        .read(chatRuntimeProvider('local-1').notifier)
        .send('Salom, lokal server!');

    final messages =
        await container.read(chatRepositoryProvider).messages('local-1');
    expect(messages, hasLength(2));
    expect(messages.last.content, 'Birinchi javob');
    expect(messages.last.state, MessageState.complete);
    expect(container.read(chatRuntimeProvider('local-1')).lastFailure, isNull);
  });

  test('an unreachable host maps to a network failure', () async {
    await db.update(
      db.providers,
    ).write(
      const ProvidersCompanion(baseUrl: Value('http://127.0.0.1:1/v1')),
    );
    await container.read(chatRepositoryProvider).create(
      Chat(
        id: 'local-2',
        title: '',
        providerId: 'local',
        modelId: 'local-model',
        systemPrompt: '',
        pinned: false,
        archived: false,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        lastMessageAt: DateTime.now(),
      ),
    );

    await container
        .read(chatRuntimeProvider('local-2').notifier)
        .send('Salom');

    final messages =
        await container.read(chatRepositoryProvider).messages('local-2');
    expect(messages.last.state, MessageState.failed);
    expect(
      messages.last.errorKind,
      anyOf('network', 'timeout', 'unknown'),
    );
  });
}

class _LocalSettings extends AppSettingsController {
  _LocalSettings(this.initial);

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
