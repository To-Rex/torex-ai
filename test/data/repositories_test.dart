import 'dart:convert';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:torex_ai/core/database/app_database.dart';
import 'package:torex_ai/features/chat/data/chat_repository.dart';
import 'package:torex_ai/features/chat/domain/chat_models.dart';
import 'package:torex_ai/features/projects/data/project_repository.dart';
import 'package:torex_ai/features/providers/data/provider_repository.dart';
import 'package:torex_ai/features/providers/domain/provider_models.dart';
import 'package:torex_ai/features/settings/data/settings_repository.dart';
import 'package:torex_ai/features/settings/domain/app_settings.dart';



void main() {
  late AppDatabase db;
  late ChatRepository chats;
  late ProjectRepository projects;

  setUp(() {
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    chats = ChatRepository(db);
    projects = ProjectRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  Future<Chat> makeChat({String id = 'c1', String? projectId}) async {
    final now = DateTime.now();
    final chat = Chat(
      id: id,
      title: '',
      providerId: 'openai',
      modelId: 'gpt-4o',
      systemPrompt: '',
      pinned: false,
      archived: false,
      createdAt: now,
      updatedAt: now,
      lastMessageAt: now,
      projectId: projectId,
    );
    await chats.create(chat);
    return chat;
  }

  group('ChatRepository', () {
    test('appends messages in order with increasing indices', () async {
      await makeChat();
      await chats.appendMessage(
        chatId: 'c1',
        role: MessageRole.user,
        content: 'Salom',
      );
      await chats.appendMessage(
        chatId: 'c1',
        role: MessageRole.assistant,
        content: 'Salom! Qanday yordam bera olaman?',
        modelId: 'gpt-4o',
      );

      final messages = await chats.messages('c1');
      expect(messages, hasLength(2));
      expect(messages.first.role, MessageRole.user);
      expect(messages.last.role, MessageRole.assistant);
      expect(messages.last.sortIndex, greaterThan(messages.first.sortIndex));
    });

    test('truncates everything from a given index', () async {
      await makeChat();
      for (final text in ['bir', 'ikki', 'uch']) {
        await chats.appendMessage(
          chatId: 'c1',
          role: MessageRole.user,
          content: text,
        );
      }
      final all = await chats.messages('c1');
      await chats.truncateFrom('c1', all[1].sortIndex);

      final remaining = await chats.messages('c1');
      expect(remaining, hasLength(1));
      expect(remaining.single.content, 'bir');
    });

    test('updates message state and content', () async {
      await makeChat();
      final message = await chats.appendMessage(
        chatId: 'c1',
        role: MessageRole.assistant,
        content: '',
        state: MessageState.streaming,
      );
      await chats.setMessageContent(
        message.id,
        'Yakuniy javob',
        state: MessageState.complete,
        tokenCount: 12,
      );

      final updated = (await chats.messages('c1')).single;
      expect(updated.content, 'Yakuniy javob');
      expect(updated.state, MessageState.complete);
      expect(updated.tokenCount, 12);
    });

    test('deleting a chat cascades to its messages', () async {
      await makeChat();
      await chats.appendMessage(
        chatId: 'c1',
        role: MessageRole.user,
        content: 'Salom',
      );
      await chats.delete('c1');

      expect(await chats.getChat('c1'), isNull);
      final rows = await db.select(db.messages).get();
      expect(rows, isEmpty);
    });

    test('pins float to the top of the list', () async {
      await makeChat(id: 'a');
      await makeChat(id: 'b');
      await chats.updateMeta('a', pinned: true);

      final summaries = await chats.watchSummaries().first;
      expect(summaries.first.id, 'a');
    });

    test('search matches titles and message bodies', () async {
      await makeChat(id: 'a');
      await chats.updateMeta('a', title: 'Flutter maslahatlari');
      await makeChat(id: 'b');
      await chats.appendMessage(
        chatId: 'b',
        role: MessageRole.user,
        content: 'Dart tilida generics qanday ishlaydi?',
      );

      final byTitle = await chats.search('Flutter');
      expect(byTitle.map((c) => c.id), contains('a'));

      final byMessage = await chats.search('generics');
      expect(byMessage.map((c) => c.id), contains('b'));

      final messages = await chats.searchMessages('generics');
      expect(messages, hasLength(1));
    });

    test('deleteAll clears chats but keeps other tables', () async {
      await makeChat();
      await chats.appendMessage(
        chatId: 'c1',
        role: MessageRole.user,
        content: 'x',
      );
      await chats.deleteAll();

      expect(await chats.watchSummaries().first, isEmpty);
      expect(await db.countMessages(), 0);
    });
  });

  group('ProjectRepository', () {
    test('deleting a project detaches its chats instead of deleting them',
        () async {
      final project = Project(
        id: 'p1',
        name: 'Loyiha',
        description: '',
        instructions: '',
        emoji: '✦',
        color: 0,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await projects.save(project);
      await makeChat(projectId: 'p1');

      await projects.delete('p1');

      final chat = await chats.getChat('c1');
      expect(chat, isNotNull);
      expect(chat!.projectId, isNull);
    });

    test('emits chats for one project only', () async {
      final project = Project(
        id: 'p1',
        name: 'Loyiha',
        description: '',
        instructions: '',
        emoji: '✦',
        color: 0,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await projects.save(project);
      await makeChat(id: 'in', projectId: 'p1');
      await makeChat(id: 'out');

      final inProject = await chats.watchProjectChats('p1').first;
      expect(inProject.map((c) => c.id), ['in']);
    });
  });

  group('ProviderRepository', () {
    test('seeds built-in providers once', () async {
      final repo = ProviderRepository(db);
      await repo.seedDefaults();
      final first = await repo.all();
      expect(first.length, ProviderPresets.all.length);

      await repo.seedDefaults();
      final second = await repo.all();
      expect(second.length, first.length);
    });

    test('round-trips models and headers', () async {
      final repo = ProviderRepository(db);
      const config = ProviderConfig(
        id: 'mine',
        name: 'Mine',
        kind: ProviderKind.custom,
        baseUrl: 'https://example.com/v1',
        models: [
          ProviderModel(id: 'model-a', label: 'Model A'),
          ProviderModel(id: 'model-b'),
        ],
        headers: {'X-Org': 'torex'},
      );
      await repo.save(config);
      final loaded = (await repo.all()).single;

      expect(loaded.name, 'Mine');
      expect(loaded.models.map((m) => m.id), ['model-a', 'model-b']);
      expect(loaded.models.first.displayName, 'Model A');
      expect(loaded.headers['X-Org'], 'torex');
      expect(loaded.kind, ProviderKind.custom);
    });
  });

  group('SettingsRepository', () {
    test('persists and reloads settings', () async {
      final repo = SettingsRepository(db);
      const settings = AppSettings(
        themeMode: AppThemeMode.night,
        languageCode: 'en',
        maxTokens: 1024,
      );
      await repo.save(settings);

      final loaded = await repo.load();
      expect(loaded.themeMode, AppThemeMode.night);
      expect(loaded.languageCode, 'en');
      expect(loaded.maxTokens, 1024);
    });

    test('drops removed keys on save', () async {
      final repo = SettingsRepository(db);
      await repo.save(const AppSettings(defaultModelId: 'gpt-4o'));
      await repo.save(const AppSettings().copyWith(clearDefaultModel: true));

      final loaded = await repo.load();
      expect(loaded.defaultModelId, isNull);
    });

    test('reset restores defaults', () async {
      final repo = SettingsRepository(db);
      await repo.save(const AppSettings(languageCode: 'ru', maxTokens: 99));
      await repo.reset();

      final loaded = await repo.load();
      expect(loaded.languageCode, 'uz');
      expect(loaded.maxTokens, 2048);
    });
  });

  group('JSON export', () {
    test('includes chats and messages', () async {
      await makeChat(id: 'a');
      await chats.updateMeta('a', title: 'Eksport');
      await chats.appendMessage(
        chatId: 'a',
        role: MessageRole.user,
        content: 'Salom',
      );

      final rows = await db.watchChats(includeArchived: true).first;
      final payload = {
        'chats': [
          for (final chat in rows)
            {
              'id': chat.id,
              'messages': (await db.getMessages(chat.id)).length,
            },
        ],
      };
      final encoded = jsonEncode(payload);
      expect(encoded, contains('"a"'));
      expect(encoded, contains('"messages":1'));
    });
  });
}
