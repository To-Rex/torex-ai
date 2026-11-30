import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/core/database/app_database.dart';
import 'package:torex_ai/core/providers/app_providers.dart';
import 'package:torex_ai/features/attachments/data/attachment_repository.dart';
import 'package:torex_ai/features/chat/domain/chat_models.dart';
import 'package:torex_ai/features/chat/presentation/chat_providers.dart';
import 'package:torex_ai/features/providers/domain/provider_contract.dart';
import 'package:torex_ai/features/settings/domain/app_settings.dart';

import '../support/test_harness.dart';

/// Guards the rule that keeps image conversations affordable: only the most
/// recent turns carry pictures, documents stay text, and nothing silently
/// disappears from the transcript.
void main() {
  late AppDatabase db;
  late Directory dir;
  late ProviderContainer container;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('torex_ctx_');
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        secureKeyStoreProvider.overrideWithValue(InMemoryKeyStore()),
        attachmentRepositoryProvider.overrideWith(
          (ref) => AttachmentRepository(
            db,
            dirProvider: () async => dir,
          ),
        ),
        appSettingsProvider.overrideWith(
          () => _Settings(
            const AppSettings(
              onboardingCompleted: true,
              imageHistoryTurns: 2,
            ),
          ),
        ),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    await db.close();
  });

  Future<Chat> seedChat() async {
    final repo = container.read(chatRepositoryProvider);
    final now = DateTime.now();
    final chat = Chat(
      id: 'ctx',
      title: 'Rasmli suhbat',
      providerId: 'openai',
      modelId: 'gpt-4o',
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

  /// Adds a turn with an attached image and returns the message id.
  Future<String> addImageTurn(String label) async {
    final chats = container.read(chatRepositoryProvider);
    final attachments = container.read(attachmentRepositoryProvider);

    final message = await chats.appendMessage(
      chatId: 'ctx',
      role: MessageRole.user,
      content: label,
    );
    final stored = await attachments.store(
      chatId: 'ctx',
      fileName: '$label.png',
      // A real 1x1 PNG so dataUrl() produces a valid payload.
      bytes: Uint8List.fromList(base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      )),
      mimeType: 'image/png',
    );
    await attachments.attachToMessage([stored.id], message.id);
    await chats.appendMessage(
      chatId: 'ctx',
      role: MessageRole.assistant,
      content: 'Javob: $label',
    );
    return message.id;
  }

  Future<List<ChatMessage>> buildRequest() async {
    final chats = container.read(chatRepositoryProvider);
    final history = await chats.messages('ctx');
    // _buildRequestMessages is private; exercise the same rule through the
    // public send path by inspecting what the provider produced.
    return container
        .read(chatRuntimeProvider('ctx').notifier)
        .debugBuildRequest(history, '');
  }

  test('only the newest image turns are sent', () async {
    await seedChat();
    await addImageTurn('birinchi');
    await addImageTurn('ikkinchi');
    await addImageTurn('uchinchi');

    final messages = await buildRequest();
    final withImages = messages.where((m) => m.hasImages).toList();

    expect(withImages, hasLength(2));
    expect(
      withImages.map((m) => m.content),
      containsAll(['ikkinchi', 'uchinchi']),
    );
    expect(
      withImages.map((m) => m.content),
      isNot(contains('birinchi')),
    );
  });

  test('a dropped image turn still keeps its question in context', () async {
    await seedChat();
    await addImageTurn('eski rasm');
    await addImageTurn('ortadagi');
    await addImageTurn('yangi');

    final messages = await buildRequest();
    final old = messages.firstWhere((m) => m.content.contains('eski rasm'));
    expect(old.hasImages, isFalse);
    // The text survives so the conversation still reads correctly.
    expect(old.content, contains('eski rasm'));
  });

  test('zero history turns sends no images at all', () async {
    container.dispose();
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        secureKeyStoreProvider.overrideWithValue(InMemoryKeyStore()),
        attachmentRepositoryProvider.overrideWith(
          (ref) => AttachmentRepository(db, dirProvider: () async => dir),
        ),
        appSettingsProvider.overrideWith(
          () => _Settings(
            const AppSettings(
              onboardingCompleted: true,
              imageHistoryTurns: 0,
            ),
          ),
        ),
      ],
    );

    await seedChat();
    await addImageTurn('yagona');

    final messages = await buildRequest();
    expect(messages.any((m) => m.hasImages), isFalse);
  });

  test('text documents are always inlined as text', () async {
    await seedChat();
    final chats = container.read(chatRepositoryProvider);
    final attachments = container.read(attachmentRepositoryProvider);

    final message = await chats.appendMessage(
      chatId: 'ctx',
      role: MessageRole.user,
      content: 'faylni o‘qi',
    );
    final stored = await attachments.store(
      chatId: 'ctx',
      fileName: 'notes.txt',
      bytes: Uint8List.fromList(utf8.encode('muhim ma’lumot')),
    );
    await attachments.attachToMessage([stored.id], message.id);

    final messages = await buildRequest();
    final turn = messages.firstWhere((m) => m.content.contains('faylni'));
    expect(turn.content, contains('muhim ma’lumot'));
    expect(turn.content, contains('notes.txt'));
    expect(turn.hasImages, isFalse);
  });

  test('attachments are visible to the transcript', () async {
    await seedChat();
    final messageId = await addImageTurn('ko‘rinadigan');

    // Read the stream directly: a StreamProvider only emits while listened to.
    final repo = container.read(attachmentRepositoryProvider);
    final live = await repo
        .watchForMessage(messageId)
        .first
        .timeout(const Duration(seconds: 3));

    expect(live, hasLength(1));
    expect(live.single.fileName, 'ko‘rinadigan.png');
    expect(live.single.isImage, isTrue);
    expect(live.single.byteSize, greaterThan(0));
  });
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
