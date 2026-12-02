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
    int? promptTokens,
    int? completionTokens,
    String? reasoningContent,
    int? reasoningTokens,
  }) {
    return _db.updateMessageContent(
      id,
      content,
      status: state?.index,
      errorKind: errorKind,
      tokenCount: tokenCount,
      promptTokens: promptTokens,
      completionTokens: completionTokens,
      reasoningContent: reasoningContent,
      reasoningTokens: reasoningTokens,
    );
  }

  Future<void> setBookmarked(String id, bool bookmarked) =>
      _db.setBookmarked(id, bookmarked);

  /// Every message in the workspace, newest first. Used by the cost view,
  /// which aggregates over any time range and therefore cannot start from a
  /// single conversation.
  Future<List<ChatMessageEntity>> allMessages({int limit = 20000}) async {
    final rows = await _db.allMessageRows(limit: limit);
    return rows.map(ChatMessageEntity.fromRow).toList();
  }

  /// Saved answers with the title of the conversation they came from.
  Future<List<(ChatMessageEntity, String)>> bookmarks() async {
    final rows = await _db.bookmarkedMessages();
    return [
      for (final (row, chatTitle) in rows)
        (ChatMessageEntity.fromRow(row), chatTitle),
    ];
  }

  Future<void> deleteMessage(String id) => _db.deleteMessage(id);

  /// Rewrites the variant group of [messageId] so that exactly one member is
  /// active and each carries its position (used for the "2 / 3" counter).
  Future<void> activateVariant(
    String messageId, {
    required List<String> groupIds,
  }) async {
    if (groupIds.isEmpty) return;
    // Deactivate the whole family first so no intermediate state has two
    // active rows.
    for (final id in groupIds) {
      await _db.setVariantState(
        id,
        groupId: messageId,
        active: false,
        index: groupIds.indexOf(id),
      );
    }
    await _db.setVariantState(
      messageId,
      groupId: messageId,
      active: true,
      index: groupIds.indexOf(messageId),
    );
  }

  /// Inserts an alternative for the group anchored at [anchorId].
  Future<ChatMessageEntity> addVariant({
    required String chatId,
    required String anchorId,
    required int afterSortIndex,
    required String content,
    String? modelId,
    String? providerId,
    String? reasoningContent,
  }) async {
    final id = DbIds.next('msg');
    final now = DateTime.now();
    await _db.shiftSortIndexesFrom(chatId, afterSortIndex + 1, by: 1);
    await _db.insertMessage(
      MessagesCompanion(
        id: Value(id),
        chatId: Value(chatId),
        role: const Value('assistant'),
        content: Value(content),
        modelId: Value(modelId),
        providerId: Value(providerId),
        status: Value(MessageState.complete.index),
        reasoningContent: Value(reasoningContent),
        variantGroupId: Value(anchorId),
        variantActive: const Value(false),
        sortIndex: Value(afterSortIndex + 1),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    return ChatMessageEntity(
      id: id,
      chatId: chatId,
      role: MessageRole.assistant,
      content: content,
      state: MessageState.complete,
      sortIndex: afterSortIndex + 1,
      createdAt: now,
      modelId: modelId,
      providerId: providerId,
      reasoningContent: reasoningContent,
      variantGroupId: anchorId,
      variantActive: false,
    );
  }

  /// Every stored alternative of [messageId], including the message itself.
  Future<List<ChatMessageEntity>> variantGroup(
    String chatId,
    String messageId,
  ) async {
    final rows = await _db.messagesInVariantGroup(chatId, messageId);
    return rows.map(ChatMessageEntity.fromRow).toList();
  }

  Future<void> setVariantActive(String id, bool active) {
    return _db.setVariantActive(id, active);
  }

  /// Hides the alternatives of the last answer so the timeline shows one row.
  Future<void> collapseVariants(List<String> ids) async {
    for (final id in ids) {
      await _db.setVariantActive(id, false);
    }
  }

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
