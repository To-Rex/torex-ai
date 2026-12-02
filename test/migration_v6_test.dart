import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:torex_ai/core/database/app_database.dart';

/// Upgrading an existing install must not lose a single conversation.
///
/// v6 adds bookmarks and the input/output token split. A user who already has
/// chats is the common case, so the migration is exercised directly rather than
/// assumed: the database is built at v5, filled, then opened by the current
/// code.
void main() {
  test('a v5 database keeps its data and gains the new columns', () async {
    final dir = await Directory.systemTemp.createTemp('torex_migration');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/old.sqlite');

    // --- Build a v5-shaped database by hand, exactly as the old app left it.
    final old = sqlite3.open(file.path);
    old.execute('''
      CREATE TABLE providers (
        id TEXT NOT NULL PRIMARY KEY,
        name TEXT NOT NULL,
        kind TEXT NOT NULL,
        base_url TEXT NOT NULL,
        models_json TEXT NOT NULL DEFAULT '[]',
        headers_json TEXT NOT NULL DEFAULT '{}',
        enabled INTEGER NOT NULL DEFAULT 1,
        built_in INTEGER NOT NULL DEFAULT 0,
        timeout_seconds INTEGER NOT NULL DEFAULT 90,
        reasoning_effort TEXT,
        sort_order INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL DEFAULT 0
      );
    ''');
    old.execute('''
      CREATE TABLE chats (
        id TEXT NOT NULL PRIMARY KEY,
        title TEXT NOT NULL DEFAULT '',
        project_id TEXT,
        folder_id TEXT,
        provider_id TEXT NOT NULL,
        model_id TEXT NOT NULL,
        system_prompt TEXT NOT NULL DEFAULT '',
        pinned INTEGER NOT NULL DEFAULT 0,
        archived INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL DEFAULT 0,
        last_message_at INTEGER NOT NULL DEFAULT 0
      );
    ''');
    old.execute('''
      CREATE TABLE messages (
        id TEXT NOT NULL PRIMARY KEY,
        chat_id TEXT NOT NULL REFERENCES chats (id) ON DELETE CASCADE,
        role TEXT NOT NULL,
        content TEXT NOT NULL DEFAULT '',
        model_id TEXT,
        provider_id TEXT,
        reasoning_content TEXT,
        reasoning_tokens INTEGER,
        variant_group_id TEXT,
        variant_active INTEGER NOT NULL DEFAULT 1,
        variant_index INTEGER NOT NULL DEFAULT 0,
        search_json TEXT,
        status INTEGER NOT NULL DEFAULT 0,
        error_kind TEXT,
        token_count INTEGER,
        sort_index INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL DEFAULT 0
      );
    ''');
    old.execute(
      'INSERT INTO providers (id, name, kind, base_url) '
      "VALUES ('deploy', 'Deploy', 'deploy', 'https://api.example/v1')",
    );
    old.execute(
      'INSERT INTO chats (id, title, provider_id, model_id) '
      "VALUES ('c1', 'Eski suhbat', 'deploy', 'm1')",
    );
    old.execute(
      'INSERT INTO messages (id, chat_id, role, content, sort_index) VALUES '
      "('u1', 'c1', 'user', 'Salom', 0), "
      "('a1', 'c1', 'assistant', 'Assalomu alaykum', 1)",
    );
    // The tables that predate the change but are touched by the index pass.
    old.execute('''
      CREATE TABLE attachments (
        id TEXT NOT NULL PRIMARY KEY,
        chat_id TEXT NOT NULL,
        message_id TEXT,
        kind TEXT NOT NULL DEFAULT 'document',
        file_name TEXT NOT NULL,
        mime_type TEXT NOT NULL DEFAULT '',
        byte_size INTEGER NOT NULL DEFAULT 0,
        storage_path TEXT NOT NULL,
        extracted_text TEXT,
        width INTEGER,
        height INTEGER,
        thumbnail_base64 TEXT,
        sort_order INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL DEFAULT 0
      );
    ''');
    old.execute('''
      CREATE TABLE prompts (
        id TEXT NOT NULL PRIMARY KEY,
        title TEXT NOT NULL DEFAULT '',
        body TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL DEFAULT 0
      );
    ''');
    old.execute('''
      CREATE TABLE projects (
        id TEXT NOT NULL PRIMARY KEY,
        name TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        instructions TEXT NOT NULL DEFAULT '',
        emoji TEXT NOT NULL DEFAULT '\\u2726',
        color INTEGER NOT NULL DEFAULT 0,
        archived INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL DEFAULT 0
      );
    ''');
    old.execute('''
      CREATE TABLE folders (
        id TEXT NOT NULL PRIMARY KEY,
        name TEXT NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL DEFAULT 0
      );
    ''');
    old.execute('''
      CREATE TABLE reports (
        id TEXT NOT NULL PRIMARY KEY,
        chat_id TEXT NOT NULL,
        message_id TEXT,
        kind TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL DEFAULT 0
      );
    ''');
    old.execute('PRAGMA user_version = 5');
    old.close();

    // --- Open it with the shipping schema.
    final db = AppDatabase.withExecutor(NativeDatabase(file));
    addTearDown(db.close);

    final messages = await db.getMessages('c1');
    expect(messages, hasLength(2));
    expect(messages.first.content, 'Salom');
    expect(messages.last.content, 'Assalomu alaykum');

    // The new columns exist and default to "not bookmarked, no split".
    expect(messages.first.bookmarked, isFalse);
    expect(messages.first.promptTokens, isNull);
    expect(messages.first.completionTokens, isNull);

    // And the new features work on the migrated rows.
    await db.setBookmarked('a1', true);
    await db.updateMessageContent(
      'a1',
      'Assalomu alaykum',
      tokenCount: 12,
      promptTokens: 40,
      completionTokens: 12,
    );

    final saved = await db.bookmarkedMessages();
    expect(saved, hasLength(1));
    expect(saved.first.$1.id, 'a1');
    expect(saved.first.$1.promptTokens, 40);
    expect(saved.first.$2, 'Eski suhbat');

    // Pricing is a provider-level column that arrives with the same schema.
    await db.upsertProvider(
      const ProvidersCompanion(
        id: Value('deploy'),
        name: Value('Deploy'),
        kind: Value('deploy'),
        baseUrl: Value('https://api.example/v1'),
        pricingJson: Value('{"in":0.15,"out":0.6}'),
      ),
    );
    final provider = await db.getProvider('deploy');
    expect(provider!.pricingJson, contains('0.15'));
  });
}
