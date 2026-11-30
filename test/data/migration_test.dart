import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:torex_ai/core/database/app_database.dart';

/// Upgrading an existing install must keep every conversation and add the new
/// reasoning columns without losing data.
void main() {
  test('v1 database upgrades to v2 preserving messages', () async {
    final file = File(
      '${Directory.systemTemp.path}/torex_migration_'
      '${DateTime.now().microsecondsSinceEpoch}.sqlite',
    );
    addTearDown(() {
      if (file.existsSync()) file.deleteSync();
    });

    // --- Create a v1 database exactly as the previous release shipped it.
    final legacy = sqlite3.open(file.path);
    legacy.execute('PRAGMA foreign_keys = ON');
    legacy.execute('''
      CREATE TABLE providers (
        id TEXT NOT NULL PRIMARY KEY, name TEXT NOT NULL, kind TEXT NOT NULL,
        base_url TEXT NOT NULL, models_json TEXT NOT NULL DEFAULT '[]',
        headers_json TEXT NOT NULL DEFAULT '{}',
        enabled INTEGER NOT NULL DEFAULT 1,
        built_in INTEGER NOT NULL DEFAULT 0,
        timeout_seconds INTEGER NOT NULL DEFAULT 90,
        sort_order INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL
      )
    ''');
    legacy.execute('''
      CREATE TABLE projects (
        id TEXT NOT NULL PRIMARY KEY, name TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        instructions TEXT NOT NULL DEFAULT '',
        emoji TEXT NOT NULL DEFAULT '✦',
        color INTEGER NOT NULL DEFAULT 0,
        archived INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL
      )
    ''');
    legacy.execute('''
      CREATE TABLE folders (
        id TEXT NOT NULL PRIMARY KEY, name TEXT NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL
      )
    ''');
    legacy.execute('''
      CREATE TABLE chats (
        id TEXT NOT NULL PRIMARY KEY, title TEXT NOT NULL DEFAULT '',
        project_id TEXT, folder_id TEXT, provider_id TEXT NOT NULL,
        model_id TEXT NOT NULL, system_prompt TEXT NOT NULL DEFAULT '',
        pinned INTEGER NOT NULL DEFAULT 0,
        archived INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL,
        last_message_at INTEGER NOT NULL
      )
    ''');
    legacy.execute('''
      CREATE TABLE messages (
        id TEXT NOT NULL PRIMARY KEY,
        chat_id TEXT NOT NULL REFERENCES chats (id) ON DELETE CASCADE,
        role TEXT NOT NULL, content TEXT NOT NULL DEFAULT '',
        model_id TEXT, provider_id TEXT,
        status INTEGER NOT NULL DEFAULT 0,
        error_kind TEXT, token_count INTEGER,
        sort_index INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL
      )
    ''');
    legacy.execute('''
      CREATE TABLE settings (
        key TEXT NOT NULL PRIMARY KEY, value TEXT NOT NULL
      )
    ''');
    legacy.execute('PRAGMA user_version = 1');

    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    legacy.execute(
      'INSERT INTO chats '
      '(id, title, provider_id, model_id, created_at, updated_at, last_message_at) '
      "VALUES ('old', 'Eski suhbat', 'openai', 'gpt-4o', $now, $now, $now)",
    );
    legacy.execute(
      'INSERT INTO messages '
      '(id, chat_id, role, content, sort_index, created_at, updated_at) '
      "VALUES ('m1', 'old', 'user', 'Salom', 0, $now, $now)",
    );
    legacy.execute(
      'INSERT INTO messages '
      '(id, chat_id, role, content, sort_index, created_at, updated_at) '
      "VALUES ('m2', 'old', 'assistant', 'Salom!', 1, $now, $now)",
    );
    legacy.execute("INSERT INTO settings (key, value) VALUES ('language', 'ru')");
    legacy.close();

    // --- Open with the real AppDatabase, which must migrate 1 → 2.
    final db = AppDatabase.withExecutor(NativeDatabase(file));
    addTearDown(db.close);

    final messages = await db.getMessages('old');
    expect(messages, hasLength(2), reason: 'history must survive the upgrade');
    expect(messages.first.content, 'Salom');
    expect(messages.last.content, 'Salom!');

    // The new columns exist and are null on legacy rows.
    expect(messages.last.reasoningContent, isNull);
    expect(messages.last.reasoningTokens, isNull);

    // And they are writable after the migration.
    await db.updateMessageContent(
      'm2',
      'Salom!',
      reasoningContent: 'Salomlashdim.',
      reasoningTokens: 3,
    );
    final updated = await db.getMessage('m2');
    expect(updated!.reasoningContent, 'Salomlashdim.');
    expect(updated.reasoningTokens, 3);

    // Providers gained a reasoning preference column.
    await db.upsertProvider(
      ProvidersCompanion.insert(
        id: 'deploy',
        name: 'Deploy',
        kind: 'deploy',
        baseUrl: 'https://api-cdn.deploy.com/api/v1',
        reasoningEffort: const Value('high'),
        createdAt: Value(DateTime.now()),
        updatedAt: Value(DateTime.now()),
      ),
    );
    expect((await db.getProvider('deploy'))!.reasoningEffort, 'high');

    // Existing settings survive too.
    expect((await db.getAllSettings())['language'], 'ru');

    final chats = await db.watchChats(includeArchived: true).first;
    expect(chats.map((c) => c.id), contains('old'));
  });
}
