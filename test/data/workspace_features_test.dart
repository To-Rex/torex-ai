import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/core/database/app_database.dart';
import 'package:torex_ai/features/attachments/data/attachment_repository.dart';
import 'package:torex_ai/features/attachments/domain/attachment_models.dart';
import 'package:torex_ai/features/chat/data/chat_repository.dart';
import 'package:torex_ai/features/chat/domain/chat_models.dart';
import 'package:torex_ai/features/prompts/data/prompt_repository.dart';
import 'package:torex_ai/features/settings/data/workspace_transfer.dart';

/// Covers the new surface: attachments, prompt library, answer variants and
/// workspace import.
void main() {
  late AppDatabase db;
  late ChatRepository chats;
  late Directory tempDir;

  setUp(() async {
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    chats = ChatRepository(db);
    tempDir = Directory.systemTemp.createTempSync('torex_att_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final now = DateTime.now();
    await chats.create(
      Chat(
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
      ),
    );
  });

  tearDown(() async {
    await db.close();
  });

  group('attachment classification', () {
    test('detects images, text and unknown files', () {
      expect(AttachmentLimits.isImage('photo.PNG'), isTrue);
      expect(AttachmentLimits.isImage('notes.md'), isFalse);
      expect(AttachmentLimits.isText('main.dart'), isTrue);
      expect(AttachmentLimits.isText('archive.zip'), isFalse);
      expect(AttachmentLimits.extensionOf('no-extension'), '');
      expect(AttachmentLimits.extensionOf('a.b.c'), 'c');
    });

    test('maps extensions to mime types', () {
      expect(AttachmentLimits.mimeFor('a.png'), 'image/png');
      expect(AttachmentLimits.mimeFor('a.JPG'), 'image/jpeg');
      expect(AttachmentLimits.mimeFor('a.pdf'), 'application/pdf');
      expect(AttachmentLimits.mimeFor('a.json'), 'application/json');
      expect(AttachmentLimits.mimeFor('a.unknownext'), 'application/octet-stream');
    });
  });

  group('attachments', () {
    test('stores text files and extracts their content', () async {
      final repo = AttachmentRepository(db, dirProvider: () async => tempDir);
      final bytes = Uint8List.fromList(utf8.encode('void main() {}\n'));
      final stored = await repo.store(
        chatId: 'c1',
        fileName: 'main.dart',
        bytes: bytes,
      );

      expect(stored.kind, AttachmentKind.text);
      expect(stored.byteSize, bytes.length);
      expect(stored.extractedText, contains('void main'));
      final rows = await db.attachmentsForChat('c1');
      expect(rows, hasLength(1));
    });

    test('rejects files above the size limit', () async {
      final repo = AttachmentRepository(db, dirProvider: () async => tempDir);
      final big = Uint8List(AttachmentLimits.maxBytes + 1);
      await expectLater(
        repo.store(chatId: 'c1', fileName: 'big.bin', bytes: big),
        throwsA(isA<AttachmentTooLarge>()),
      );
    });

    test('links an attachment to the message that sent it', () async {
      final repo = AttachmentRepository(db, dirProvider: () async => tempDir);
      final stored = await repo.store(
        chatId: 'c1',
        fileName: 'notes.txt',
        bytes: Uint8List.fromList(utf8.encode('salom')),
      );
      final message = await chats.appendMessage(
        chatId: 'c1',
        role: MessageRole.user,
        content: 'faylni ko‘r',
      );
      await repo.attachToMessage([stored.id], message.id);

      final linked = await repo.forMessage(message.id);
      expect(linked, hasLength(1));
      expect(linked.single.fileName, 'notes.txt');
    });

    test('prune removes attachments that were never sent', () async {
      final repo = AttachmentRepository(db, dirProvider: () async => tempDir);
      await repo.store(
        chatId: 'c1',
        fileName: 'draft.txt',
        bytes: Uint8List.fromList(utf8.encode('x')),
      );
      expect(await db.attachmentsForChat('c1'), hasLength(1));
      await db.pruneOrphanAttachments();
      expect(await db.attachmentsForChat('c1'), isEmpty);
    });
  });

  group('prompt library', () {
    test('seeds built-ins once and keeps user edits', () async {
      final repo = PromptRepository(db);
      await repo.seedBuiltIns();
      final first = await repo.watch().first;
      expect(first.length, BuiltInPrompts.all.length);

      await repo.seedBuiltIns();
      expect((await repo.watch().first).length, first.length);

      const custom = PromptTemplate(
        id: 'mine',
        title: 'Mening promptim',
        body: 'Salom',
        category: 'general',
        useCount: 0,
        builtIn: false,
      );
      await repo.save(custom);
      await repo.seedBuiltIns();
      final after = await repo.watch().first;
      expect(after.map((p) => p.id), contains('mine'));
      expect(after.length, first.length + 1);
    });

    test('tracks usage and sorts by it', () async {
      final repo = PromptRepository(db);
      await repo.seedBuiltIns();
      final prompts = await repo.watch().first;
      final target = prompts.last;
      await repo.recordUse(target.id);
      await repo.recordUse(target.id);
      final sorted = await repo.watch().first;
      expect(sorted.first.id, target.id);
      expect(sorted.first.useCount, 2);
    });

    test('every built-in is seeded with a category', () async {
      final repo = PromptRepository(db);
      await repo.seedBuiltIns();
      final stored = await repo.watch().first;
      expect(stored.length, BuiltInPrompts.all.length);
      expect(stored.map((p) => p.category).toSet(), contains('code'));
      expect(stored.every((p) => p.builtIn), isTrue);
    });

    test('deletes a prompt', () async {
      final repo = PromptRepository(db);
      await repo.seedBuiltIns();
      final prompts = await repo.watch().first;
      await repo.delete(prompts.first.id);
      expect(
        (await repo.watch().first).where((p) => p.id == prompts.first.id),
        isEmpty,
      );
    });
  });

  group('answer variants', () {
    Future<ChatMessageEntity> seedAssistant() async {
      await chats.appendMessage(
        chatId: 'c1',
        role: MessageRole.user,
        content: 'Savol',
      );
      return chats.appendMessage(
        chatId: 'c1',
        role: MessageRole.assistant,
        content: 'Birinchi javob',
        modelId: 'gpt-4o',
        providerId: 'openai',
      );
    }

    test('a new variant is stored inactive until activated', () async {
      final anchor = await seedAssistant();
      final variant = await chats.addVariant(
        chatId: 'c1',
        anchorId: anchor.id,
        afterSortIndex: anchor.sortIndex,
        content: 'Ikkinchi javob',
        modelId: 'gpt-4o',
        providerId: 'openai',
      );

      expect(variant.variantActive, isFalse);
      final group = await chats.variantGroup('c1', anchor.id);
      expect(group.length, 2);
      expect(group.map((m) => m.content), containsAll(['Birinchi javob', 'Ikkinchi javob']));
    });

    test('exactly one variant is active after switching', () async {
      final anchor = await seedAssistant();
      final variant = await chats.addVariant(
        chatId: 'c1',
        anchorId: anchor.id,
        afterSortIndex: anchor.sortIndex,
        content: 'Ikkinchi javob',
      );

      final group = await chats.variantGroup('c1', anchor.id);
      await chats.activateVariant(
        variant.id,
        groupIds: group.map((m) => m.id).toList(),
      );

      final messages = await chats.messages('c1');
      final active = messages.where((m) => m.variantActive && m.isAssistant);
      expect(active, hasLength(1));
      expect(active.single.content, 'Ikkinchi javob');
    });

    test('the timeline shows only the active alternative', () async {
      final anchor = await seedAssistant();
      await chats.addVariant(
        chatId: 'c1',
        anchorId: anchor.id,
        afterSortIndex: anchor.sortIndex,
        content: 'Yashirin javob',
      );
      final all = await chats.messages('c1');
      final visible = all.where((m) => m.variantActive);
      expect(visible.where((m) => m.isAssistant), hasLength(1));
    });

    test('inserting a variant keeps the order of later messages', () async {
      final anchor = await seedAssistant();
      await chats.appendMessage(
        chatId: 'c1',
        role: MessageRole.user,
        content: 'Keyingi savol',
      );
      await chats.addVariant(
        chatId: 'c1',
        anchorId: anchor.id,
        afterSortIndex: anchor.sortIndex,
        content: 'Variant',
      );

      final messages = await chats.messages('c1');
      final indexes = messages.map((m) => m.sortIndex).toList();
      expect(indexes, equals(List.generate(indexes.length, (i) => indexes.first + i)));
      expect(messages.last.content, 'Keyingi savol');
    });
  });

  group('workspace import', () {
    test('restores an exported conversation', () async {
      await chats.appendMessage(
        chatId: 'c1',
        role: MessageRole.user,
        content: 'Salom',
      );
      await chats.appendMessage(
        chatId: 'c1',
        role: MessageRole.assistant,
        content: 'Salom!',
      );

      final transfer = WorkspaceTransfer(db);
      final raw = await transfer.exportJson();
      expect(raw, isNotNull);

      await chats.deleteAll();
      expect(await chats.watchSummaries().first, isEmpty);

      final result = await transfer.importJson(raw!);
      expect(result.chats, 1);
      expect(result.messages, 2);

      final restored = await chats.watchSummaries().first;
      expect(restored, hasLength(1));
      final messages = await chats.messages(restored.single.id);
      expect(messages.map((m) => m.content), ['Salom', 'Salom!']);
    });

    test('rejects malformed json', () async {
      final transfer = WorkspaceTransfer(db);
      await expectLater(
        transfer.importJson('{not json'),
        throwsA(isA<ImportFailure>()),
      );
    });

    test('importing twice creates a copy instead of overwriting', () async {
      await chats.appendMessage(
        chatId: 'c1',
        role: MessageRole.user,
        content: 'Salom',
      );
      final transfer = WorkspaceTransfer(db);
      final raw = await transfer.exportJson();

      await transfer.importJson(raw!);
      final afterFirst = await chats.watchSummaries().first;
      expect(afterFirst, hasLength(2));

      await transfer.importJson(raw);
      final afterSecond = await chats.watchSummaries().first;
      expect(afterSecond, hasLength(3));
    });

    test('an empty export returns null', () async {
      await chats.deleteAll();
      expect(await WorkspaceTransfer(db).exportJson(), isNull);
    });
  });

  group('chat model pinning', () {
    test('a chat can carry its own provider and model', () async {
      await chats.updateMeta(
        'c1',
        providerId: 'deploy',
        modelId: 'deepseek-ai/deepseek-v4.1-flash-1017',
      );
      final chat = await chats.getChat('c1');
      expect(chat!.providerId, 'deploy');
      expect(chat.modelId, 'deepseek-ai/deepseek-v4.1-flash-1017');
    });
  });
}
