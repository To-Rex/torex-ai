import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../domain/chat_models.dart';

class ChatRepository {
  ChatRepository(this._db);

  final AppDatabase _db;

  Stream<List<ChatSummary>> watchSummaries({bool includeArchived = false}) {
    return _db.watchChats(includeArchived: includeArchived).map(
      (rows) => rows.map(ChatSummary.fromRow).toList(),
    );
  }

  Stream<List<ChatSummary>> watchProjectChats(String projectId) {
    return _db.watchChatsInProject(projectId).map(
      (rows) => rows.map(ChatSummary.fromRow).toList(),
    );
  }

  Future<List<ChatSummary>> recent({int limit = 6}) async {
    final rows = await _db.watchChats().first;
    return rows.take(limit).map(ChatSummary.fromRow).toList();
  }

  Stream<Chat?> watchChat(String id) =>
      _db.watchChat(id).map((row) => row == null ? null : Chat.fromRow(row));

  Future<Chat?> getChat(String id) async {
    final row = await _db.getChat(id);
    return row == null ? null : Chat.fromRow(row);
  }

  Stream<List<ChatMessageEntity>> watchMessages(String chatId) {
    return _db.watchMessages(chatId).map(
      (rows) => rows.map(ChatMessageEntity.fromRow).toList(),
    );
  }

  Future<List<ChatMessageEntity>> messages(String chatId) async {
    final rows = await _db.getMessages(chatId);
    return rows.map(ChatMessageEntity.fromRow).toList();
  }

  Future<void> create(Chat chat) async {
    await _db.upsertChat(
      ChatsCompanion(
        id: Value(chat.id),
        title: Value(chat.title),
        projectId: Value(chat.projectId),
        folderId: Value(chat.folderId),
        providerId: Value(chat.providerId),
        modelId: Value(chat.modelId),
        systemPrompt: Value(chat.systemPrompt),
        pinned: Value(chat.pinned),
        archived: Value(chat.archived),
        createdAt: Value(chat.createdAt),
        updatedAt: Value(chat.updatedAt),
        lastMessageAt: Value(chat.lastMessageAt),
      ),
    );
  }

  Future<void> updateMeta(
    String id, {
    String? title,
    String? projectId,
    String? folderId,
    String? providerId,
    String? modelId,
    String? systemPrompt,
    bool? pinned,
    bool? archived,
    bool clearProject = false,
    bool clearFolder = false,
  }) async {
    await (_db.update(_db.chats)..where((c) => c.id.equals(id))).write(
      ChatsCompanion(
        title: title == null ? const Value.absent() : Value(title),
        projectId: clearProject
            ? const Value(null)
            : (projectId == null ? const Value.absent() : Value(projectId)),
        folderId: clearFolder
            ? const Value(null)
            : (folderId == null ? const Value.absent() : Value(folderId)),
        providerId: providerId == null
            ? const Value.absent()
            : Value(providerId),
        modelId: modelId == null ? const Value.absent() : Value(modelId),
        systemPrompt: systemPrompt == null
            ? const Value.absent()
            : Value(systemPrompt),
        pinned: pinned == null ? const Value.absent() : Value(pinned),
        archived: archived == null ? const Value.absent() : Value(archived),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> touch(String id, {String? title}) {
    return _db.touchChat(id, title: title);
  }

  Future<void> delete(String id) => _db.deleteChat(id);

  Future<void> deleteAll() => _db.deleteAllChats();

  Future<ChatMessageEntity> appendMessage({
    required String chatId,
    required MessageRole role,
    required String content,
    String? modelId,
    String? providerId,
    MessageState state = MessageState.complete,
    String? errorKind,
    String? reasoningContent,
  }) async {
    final index = await _db.nextSortIndex(chatId);
    final id = DbIds.next('msg');
    final now = DateTime.now();
    await _db.insertMessage(
      MessagesCompanion(
        id: Value(id),
        chatId: Value(chatId),
        role: Value(role.wire),
        content: Value(content),
        modelId: Value(modelId),
        providerId: Value(providerId),
        status: Value(state.index),
        errorKind: Value(errorKind),
        reasoningContent: Value(reasoningContent),
        sortIndex: Value(index),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    await _db.touchChat(chatId);
    return ChatMessageEntity(
      id: id,
      chatId: chatId,
      role: role,
      content: content,
      modelId: modelId,
      providerId: providerId,
      state: state,
      errorKind: errorKind,
      sortIndex: index,
      createdAt: now,
      reasoningContent: reasoningContent,
    );
  }

  Future<void> setMessageContent(
    String id,
    String content, {
    MessageState? state,
    String? errorKind,
    int? tokenCount,
    String? reasoningContent,
    int? reasoningTokens,
  }) {
    return _db.updateMessageContent(
      id,
      content,
      status: state?.index,
      errorKind: errorKind,
      tokenCount: tokenCount,
      reasoningContent: reasoningContent,
      reasoningTokens: reasoningTokens,
    );
  }

  Future<void> deleteMessage(String id) => _db.deleteMessage(id);

  Future<void> truncateFrom(String chatId, int sortIndex) {
    return _db.deleteMessagesFrom(chatId, sortIndex);
  }

  Future<List<ChatSummary>> search(String query) async {
    final rows = await _db.searchChats(query);
    return rows.map(ChatSummary.fromRow).toList();
  }

  Future<List<ChatMessageEntity>> searchMessages(String query) async {
    final rows = await _db.searchMessages(query);
    return rows.map(ChatMessageEntity.fromRow).toList();
  }
}

abstract final class DbIds {
  static int _counter = 0;

  static String next(String prefix) {
    _counter++;
    return '$prefix-${DateTime.now().microsecondsSinceEpoch}-$_counter';
  }
}
