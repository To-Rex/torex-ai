import '../../../core/database/app_database.dart';
import '../../providers/domain/provider_contract.dart';

enum MessageRole {
  user('user', ChatRole.user),
  assistant('assistant', ChatRole.assistant),
  system('system', ChatRole.system);

  const MessageRole(this.wire, this.chatRole);

  final String wire;
  final ChatRole chatRole;

  static MessageRole fromWire(String wire) => switch (wire) {
    'assistant' => MessageRole.assistant,
    'system' => MessageRole.system,
    _ => MessageRole.user,
  };
}

/// Persisted lifecycle of a message.
enum MessageState {
  complete,
  streaming,
  failed,
  stopped;

  static MessageState fromIndex(int index) =>
      index >= 0 && index < MessageState.values.length
      ? MessageState.values[index]
      : MessageState.complete;
}

/// A message as shown in the conversation timeline.
class ChatMessageEntity {
  const ChatMessageEntity({
    required this.id,
    required this.chatId,
    required this.role,
    required this.content,
    required this.state,
    required this.sortIndex,
    required this.createdAt,
    this.modelId,
    this.providerId,
    this.errorKind,
    this.tokenCount,
    this.reasoningContent,
    this.reasoningTokens,
    this.variantGroupId,
    this.variantActive = true,
    this.variantIndex = 0,
    this.variantTotal = 1,
    this.bookmarked = false,
    this.promptTokens,
    this.completionTokens,
  });

  final String id;
  final String chatId;
  final MessageRole role;
  final String content;
  final MessageState state;
  final int sortIndex;
  final DateTime createdAt;
  final String? modelId;
  final String? providerId;
  final String? errorKind;
  final int? tokenCount;

  /// The model's private chain of thought, when the provider streams one.
  final String? reasoningContent;
  final int? reasoningTokens;

  /// Alternatives of the same answer share [variantGroupId]. Only the one with
  /// [variantActive] true is rendered; [variantIndex] is its position for the
  /// "2 / 3" counter.
  final String? variantGroupId;
  final bool variantActive;
  final int variantIndex;

  /// How many alternatives exist for this answer.
  final int variantTotal;

  /// Saved by the reader. Independent of variants: an answer can be both the
  /// active alternative and a bookmark.
  final bool bookmarked;

  /// Exact split reported by the provider, when it reported one. Used to price
  /// the turn, because input and output tokens are billed differently.
  final int? promptTokens;
  final int? completionTokens;

  bool get hasReasoning =>
      reasoningContent != null && reasoningContent!.trim().isNotEmpty;

  bool get isUser => role == MessageRole.user;
  bool get isAssistant => role == MessageRole.assistant;
  bool get isStreaming => state == MessageState.streaming;
  bool get isFailed => state == MessageState.failed;

  ChatMessageEntity copyWith({
    String? content,
    MessageState? state,
    String? errorKind,
    int? tokenCount,
    String? reasoningContent,
    int? reasoningTokens,
    String? variantGroupId,
    bool? variantActive,
    int? variantIndex,
    int? variantTotal,
    bool? bookmarked,
    int? promptTokens,
    int? completionTokens,
  }) {
    return ChatMessageEntity(
      id: id,
      chatId: chatId,
      role: role,
      content: content ?? this.content,
      state: state ?? this.state,
      sortIndex: sortIndex,
      createdAt: createdAt,
      modelId: modelId,
      providerId: providerId,
      errorKind: errorKind ?? this.errorKind,
      tokenCount: tokenCount ?? this.tokenCount,
      reasoningContent: reasoningContent ?? this.reasoningContent,
      reasoningTokens: reasoningTokens ?? this.reasoningTokens,
      variantGroupId: variantGroupId ?? this.variantGroupId,
      variantActive: variantActive ?? this.variantActive,
      variantIndex: variantIndex ?? this.variantIndex,
      variantTotal: variantTotal ?? this.variantTotal,
      bookmarked: bookmarked ?? this.bookmarked,
      promptTokens: promptTokens ?? this.promptTokens,
      completionTokens: completionTokens ?? this.completionTokens,
    );
  }

  factory ChatMessageEntity.fromRow(MessageRow row) => ChatMessageEntity(
    id: row.id,
    chatId: row.chatId,
    role: MessageRole.fromWire(row.role),
    content: row.content,
    state: MessageState.fromIndex(row.status),
    sortIndex: row.sortIndex,
    createdAt: row.createdAt,
    modelId: row.modelId,
    providerId: row.providerId,
    errorKind: row.errorKind,
    tokenCount: row.tokenCount,
    reasoningContent: row.reasoningContent,
    reasoningTokens: row.reasoningTokens,
    variantGroupId: row.variantGroupId,
    variantActive: row.variantActive,
    variantIndex: row.variantIndex,
    bookmarked: row.bookmarked,
    promptTokens: row.promptTokens,
    completionTokens: row.completionTokens,
  );

  ChatMessage toCompletionMessage() =>
      ChatMessage(role: role.chatRole, content: content);
}

/// Lightweight conversation record used by lists.
class ChatSummary {
  const ChatSummary({
    required this.id,
    required this.title,
    required this.providerId,
    required this.modelId,
    required this.pinned,
    required this.archived,
    required this.updatedAt,
    required this.lastMessageAt,
    this.projectId,
    this.folderId,
  });

  final String id;
  final String title;
  final String providerId;
  final String modelId;
  final bool pinned;
  final bool archived;
  final DateTime updatedAt;
  final DateTime lastMessageAt;
  final String? projectId;
  final String? folderId;

  factory ChatSummary.fromRow(ChatRow row) => ChatSummary(
    id: row.id,
    title: row.title,
    providerId: row.providerId,
    modelId: row.modelId,
    pinned: row.pinned,
    archived: row.archived,
    updatedAt: row.updatedAt,
    lastMessageAt: row.lastMessageAt,
    projectId: row.projectId,
    folderId: row.folderId,
  );
}

/// Full conversation record.
class Chat {
  const Chat({
    required this.id,
    required this.title,
    required this.providerId,
    required this.modelId,
    required this.systemPrompt,
    required this.pinned,
    required this.archived,
    required this.createdAt,
    required this.updatedAt,
    required this.lastMessageAt,
    this.projectId,
    this.folderId,
  });

  final String id;
  final String title;
  final String providerId;
  final String modelId;
  final String systemPrompt;
  final bool pinned;
  final bool archived;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime lastMessageAt;
  final String? projectId;
  final String? folderId;

  factory Chat.fromRow(ChatRow row) => Chat(
    id: row.id,
    title: row.title,
    providerId: row.providerId,
    modelId: row.modelId,
    systemPrompt: row.systemPrompt,
    pinned: row.pinned,
    archived: row.archived,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
    lastMessageAt: row.lastMessageAt,
    projectId: row.projectId,
    folderId: row.folderId,
  );

  ChatSummary get summary => ChatSummary(
    id: id,
    title: title,
    providerId: providerId,
    modelId: modelId,
    pinned: pinned,
    archived: archived,
    updatedAt: updatedAt,
    lastMessageAt: lastMessageAt,
    projectId: projectId,
    folderId: folderId,
  );
}

/// A selectable model together with its provider, used across the UI.
class ModelRef {
  const ModelRef({
    required this.providerId,
    required this.providerName,
    required this.modelId,
    this.modelLabel,
    this.providerEnabled = true,
    this.hasKey = false,
    this.reasoning = false,
  });

  final String providerId;
  final String providerName;
  final String modelId;
  final String? modelLabel;
  final bool providerEnabled;
  final bool hasKey;

  /// Whether this model can stream a reasoning trace.
  final bool reasoning;

  String get displayLabel =>
      (modelLabel?.isNotEmpty ?? false) ? modelLabel! : modelId;

  bool get isReady => providerEnabled && hasKey;

  String get key => '$providerId::$modelId';
}
