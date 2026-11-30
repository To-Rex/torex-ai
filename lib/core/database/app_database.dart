import 'dart:async';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [Providers, Projects, Folders, Chats, Messages, Settings],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_open());

  /// Used by tests to inject an in-memory or ffi executor.
  AppDatabase.withExecutor(super.executor);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await customStatement('PRAGMA foreign_keys = ON');
      await _createIndexes();
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        // Reasoning support: keep the private chain of thought next to the
        // answer so it survives a restart and can be collapsed by the UI, and
        // remember which effort level each provider should ask for.
        await m.addColumn(messages, messages.reasoningContent);
        await m.addColumn(messages, messages.reasoningTokens);
        await m.addColumn(providers, providers.reasoningEffort);
      }
      await _createIndexes();
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      if (details.wasCreated) {
        await _createIndexes();
      }
    },
  );

  Future<void> _createIndexes() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_messages_chat ON messages(chat_id, sort_index)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_chats_updated ON chats(last_message_at DESC)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_chats_project ON chats(project_id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_messages_content ON messages(content)',
    );
  }

  // ---------------------------------------------------------------------
  // Providers
  // ---------------------------------------------------------------------

  Stream<List<ProviderRow>> watchProviders() {
    return (select(providers)
          ..orderBy([
            (p) => OrderingTerm(expression: p.sortOrder),
            (p) => OrderingTerm(expression: p.name),
          ]))
        .watch();
  }

  Future<List<ProviderRow>> getProviders() => select(providers).get();

  Future<ProviderRow?> getProvider(String id) {
    return (select(providers)..where((p) => p.id.equals(id)))
        .getSingleOrNull();
  }

  Future<void> upsertProvider(ProvidersCompanion row) {
    return into(providers).insertOnConflictUpdate(row);
  }

  Future<void> deleteProvider(String id) async {
    await (delete(providers)..where((p) => p.id.equals(id))).go();
  }

  // ---------------------------------------------------------------------
  // Projects
  // ---------------------------------------------------------------------

  Stream<List<ProjectRow>> watchProjects({bool includeArchived = false}) {
    final query = select(projects);
    if (!includeArchived) {
      query.where((p) => p.archived.equals(false));
    }
    query.orderBy([(p) => OrderingTerm(expression: p.updatedAt, mode: OrderingMode.desc)]);
    return query.watch();
  }

  Future<List<ProjectRow>> getProjects() => select(projects).get();

  Future<ProjectRow?> getProject(String id) {
    return (select(projects)..where((p) => p.id.equals(id))).getSingleOrNull();
  }

  Future<void> upsertProject(ProjectsCompanion row) {
    return into(projects).insertOnConflictUpdate(row);
  }

  Future<void> deleteProject(String id) async {
    await (update(chats)..where((c) => c.projectId.equals(id)))
        .write(const ChatsCompanion(projectId: Value(null)));
    await (delete(projects)..where((p) => p.id.equals(id))).go();
  }

  // ---------------------------------------------------------------------
  // Folders
  // ---------------------------------------------------------------------

  Stream<List<FolderRow>> watchFolders() {
    return (select(folders)..orderBy([(f) => OrderingTerm(expression: f.sortOrder)]))
        .watch();
  }

  Future<void> upsertFolder(FoldersCompanion row) {
    return into(folders).insertOnConflictUpdate(row);
  }

  Future<void> deleteFolder(String id) async {
    await (update(chats)..where((c) => c.folderId.equals(id)))
        .write(const ChatsCompanion(folderId: Value(null)));
    await (delete(folders)..where((f) => f.id.equals(id))).go();
  }

  // ---------------------------------------------------------------------
  // Chats
  // ---------------------------------------------------------------------

  Stream<List<ChatRow>> watchChats({bool includeArchived = false}) {
    final query = select(chats);
    if (!includeArchived) {
      query.where((c) => c.archived.equals(false));
    }
    query.orderBy([
      (c) => OrderingTerm(expression: c.pinned, mode: OrderingMode.desc),
      (c) => OrderingTerm(
        expression: c.lastMessageAt,
        mode: OrderingMode.desc,
      ),
    ]);
    return query.watch();
  }

  Stream<List<ChatRow>> watchChatsInProject(String projectId) {
    return (select(chats)
          ..where((c) => c.projectId.equals(projectId))
          ..orderBy([
            (c) => OrderingTerm(
              expression: c.lastMessageAt,
              mode: OrderingMode.desc,
            ),
          ]))
        .watch();
  }

  Future<ChatRow?> getChat(String id) {
    return (select(chats)..where((c) => c.id.equals(id))).getSingleOrNull();
  }

  Stream<ChatRow?> watchChat(String id) {
    return (select(chats)..where((c) => c.id.equals(id))).watchSingleOrNull();
  }

  Future<void> upsertChat(ChatsCompanion row) {
    return into(chats).insertOnConflictUpdate(row);
  }

  Future<void> touchChat(String id, {String? title}) async {
    await (update(chats)..where((c) => c.id.equals(id))).write(
      ChatsCompanion(
        updatedAt: Value(DateTime.now()),
        lastMessageAt: Value(DateTime.now()),
        title: title == null ? const Value.absent() : Value(title),
      ),
    );
  }

  Future<void> deleteChat(String id) async {
    await (delete(chats)..where((c) => c.id.equals(id))).go();
  }

  Future<void> deleteAllChats() async {
    await delete(messages).go();
    await delete(chats).go();
  }

  // ---------------------------------------------------------------------
  // Messages
  // ---------------------------------------------------------------------

  Stream<List<MessageRow>> watchMessages(String chatId) {
    return (select(messages)
          ..where((m) => m.chatId.equals(chatId))
          ..orderBy([
            (m) => OrderingTerm(expression: m.sortIndex),
            (m) => OrderingTerm(expression: m.createdAt),
          ]))
        .watch();
  }

  Future<List<MessageRow>> getMessages(String chatId) {
    return (select(messages)
          ..where((m) => m.chatId.equals(chatId))
          ..orderBy([(m) => OrderingTerm(expression: m.sortIndex)]))
        .get();
  }

  Future<MessageRow?> getMessage(String id) {
    return (select(messages)..where((m) => m.id.equals(id)))
        .getSingleOrNull();
  }

  Future<int> nextSortIndex(String chatId) async {
    final max = messages.sortIndex.max();
    final row = await (selectOnly(messages)
          ..addColumns([max])
          ..where(messages.chatId.equals(chatId)))
        .getSingle();
    final value = row.read(max);
    return (value ?? -1) + 1;
  }

  Future<void> insertMessage(MessagesCompanion row) {
    return into(messages).insert(row);
  }

  Future<void> updateMessageContent(
    String id,
    String content, {
    int? status,
    String? errorKind,
    int? tokenCount,
    String? reasoningContent,
    int? reasoningTokens,
  }) {
    return (update(messages)..where((m) => m.id.equals(id))).write(
      MessagesCompanion(
        content: Value(content),
        updatedAt: Value(DateTime.now()),
        status: status == null ? const Value.absent() : Value(status),
        errorKind: errorKind == null
            ? const Value.absent()
            : Value(errorKind),
        tokenCount: tokenCount == null
            ? const Value.absent()
            : Value(tokenCount),
        reasoningContent: reasoningContent == null
            ? const Value.absent()
            : Value(reasoningContent),
        reasoningTokens: reasoningTokens == null
            ? const Value.absent()
            : Value(reasoningTokens),
      ),
    );
  }

  Future<void> deleteMessage(String id) {
    return (delete(messages)..where((m) => m.id.equals(id))).go();
  }

  Future<void> deleteMessagesFrom(String chatId, int sortIndex) {
    return (delete(messages)..where(
          (m) => m.chatId.equals(chatId) & m.sortIndex.isBiggerOrEqualValue(sortIndex),
        ))
        .go();
  }

  // ---------------------------------------------------------------------
  // Search
  // ---------------------------------------------------------------------

  Future<List<ChatRow>> searchChats(String query, {int limit = 30}) {
    final pattern = '%${query.replaceAll('%', '\\%')}%';
    return (select(chats)
          ..where(
            (c) =>
                c.title.like(pattern) |
                c.id.isInQuery(
                  selectOnly(messages)
                    ..addColumns([messages.chatId])
                    ..where(messages.content.like(pattern)),
                ),
          )
          ..orderBy([
            (c) => OrderingTerm(
              expression: c.lastMessageAt,
              mode: OrderingMode.desc,
            ),
          ])
          ..limit(limit))
        .get();
  }

  Future<List<MessageRow>> searchMessages(String query, {int limit = 50}) {
    final pattern = '%${query.replaceAll('%', '\\%')}%';
    return (select(messages)
          ..where((m) => m.content.like(pattern))
          ..orderBy([
            (m) => OrderingTerm(expression: m.createdAt, mode: OrderingMode.desc),
          ])
          ..limit(limit))
        .get();
  }

  // ---------------------------------------------------------------------
  // Settings
  // ---------------------------------------------------------------------

  Future<Map<String, String>> getAllSettings() async {
    final rows = await select(settings).get();
    return {for (final row in rows) row.key: row.value};
  }

  Stream<Map<String, String>> watchSettings() {
    return select(settings).watch().map(
      (rows) => {for (final row in rows) row.key: row.value},
    );
  }

  Future<void> putSetting(String key, String value) {
    return into(settings).insertOnConflictUpdate(
      SettingsCompanion.insert(key: key, value: value),
    );
  }

  Future<void> deleteSetting(String key) {
    return (delete(settings)..where((s) => s.key.equals(key))).go();
  }

  Future<void> clearSettings() => delete(settings).go();

  // ---------------------------------------------------------------------
  // Stats
  // ---------------------------------------------------------------------

  Future<int> countChats() async {
    final count = chats.id.count();
    final row = await (selectOnly(chats)..addColumns([count])).getSingle();
    return row.read(count) ?? 0;
  }

  Future<int> countMessages() async {
    final count = messages.id.count();
    final row = await (selectOnly(messages)..addColumns([count])).getSingle();
    return row.read(count) ?? 0;
  }
}

QueryExecutor _open() {
  return driftDatabase(
    name: 'torex_ai',
    native: const DriftNativeOptions(shareAcrossIsolates: true),
  );
}
