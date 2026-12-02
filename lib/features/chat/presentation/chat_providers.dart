import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/errors/failure.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/utils/text_utils.dart';
import '../../attachments/data/attachment_repository.dart';
import '../../attachments/domain/attachment_models.dart';
import '../../documents/domain/document_index.dart';
import '../../personalization/presentation/style_providers.dart';
import '../../projects/data/project_repository.dart';
import '../../providers/data/provider_clients.dart';
import '../../providers/domain/provider_contract.dart';
import '../../providers/domain/provider_models.dart';
import '../../search/domain/search_models.dart';
import '../../web_search/presentation/search_providers.dart';
import '../data/chat_repository.dart';
import '../domain/chat_models.dart';

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepository(ref.watch(databaseProvider));
});

final attachmentRepositoryProvider = Provider<AttachmentRepository>((ref) {
  return AttachmentRepository(ref.watch(databaseProvider));
});

/// Files attached to one stored message, kept live from the database.
final messageAttachmentsProvider =
    StreamProvider.family<List<Attachment>, String>((ref, messageId) {
      final repo = ref.watch(attachmentRepositoryProvider);
      return repo.watchForMessage(messageId);
    });

/// Resolves an attachment id to a readable file, re-running after a restore.
final attachmentFileProvider = FutureProvider.family<File?, String>((
  ref,
  attachmentId,
) async {
  final repo = ref.watch(attachmentRepositoryProvider);
  final attachment = await repo.findById(attachmentId);
  if (attachment == null) return null;
  final file = await repo.resolveFile(attachment);
  return file.existsSync() ? file : null;
});

/// Attachments selected for the next message, keyed by chat.
final draftAttachmentsProvider =
    NotifierProvider.family<
      DraftAttachmentsController,
      List<Attachment>,
      String
    >(DraftAttachmentsController.new);

class DraftAttachmentsController extends Notifier<List<Attachment>> {
  DraftAttachmentsController(this.chatId);

  final String chatId;

  @override
  List<Attachment> build() => const [];

  AttachmentRepository get _repo => ref.read(attachmentRepositoryProvider);

  bool get isFull => state.length >= AttachmentLimits.maxPerMessage;

  Future<Attachment?> add({
    required String fileName,
    required List<int> bytes,
    String? mimeType,
  }) async {
    if (isFull) return null;
    final attachment = await _repo.store(
      chatId: chatId,
      fileName: fileName,
      bytes: Uint8List.fromList(bytes),
      mimeType: mimeType,
    );
    state = [...state, attachment];
    return attachment;
  }

  Future<void> remove(Attachment attachment) async {
    state = state.where((a) => a.id != attachment.id).toList();
    await _repo.delete(attachment);
  }

  void clear() => state = const [];

  /// Links the current draft to the message that was just created.
  Future<void> commitTo(String messageId) async {
    if (state.isEmpty) return;
    await _repo.attachToMessage(state.map((a) => a.id).toList(), messageId);
    state = const [];
  }
}

/// Injectable so tests can swap the transport without touching the network.
final providerClientFactoryProvider = Provider<ProviderClientFactory>((ref) {
  return ProviderClientFactory();
});

final chatSummariesProvider = StreamProvider<List<ChatSummary>>((ref) {
  return ref.watch(chatRepositoryProvider).watchSummaries();
});

final archivedChatsProvider = StreamProvider<List<ChatSummary>>((ref) {
  return ref
      .watch(chatRepositoryProvider)
      .watchSummaries(includeArchived: true)
      .map((all) => all.where((c) => c.archived).toList());
});

final chatProvider = StreamProvider.family<Chat?, String>((ref, chatId) {
  return ref.watch(chatRepositoryProvider).watchChat(chatId);
});

final messagesProvider = StreamProvider.family<List<ChatMessageEntity>, String>(
  (ref, chatId) {
    return ref.watch(chatRepositoryProvider).watchMessages(chatId);
  },
);

final projectRepositoryProvider = Provider<ProjectRepository>((ref) {
  return ProjectRepository(ref.watch(databaseProvider));
});

final projectProvider = StreamProvider.family<Project?, String>((ref, id) {
  return ref
      .watch(projectRepositoryProvider)
      .watchProjects()
      .map((projects) => projects.where((p) => p.id == id).firstOrNull);
});

/// Runtime state for one open conversation.
class ChatRuntime {
  const ChatRuntime({
    this.streamingMessageId,
    this.streamingContent = '',
    this.streamingReasoning = '',
    this.isSending = false,
    this.searching = false,
    this.lastFailure,
    this.lastSentAt,
  });

  final String? streamingMessageId;
  final String streamingContent;

  /// Chain-of-thought received so far for the in-flight answer.
  final String streamingReasoning;
  final bool isSending;

  /// A web search is running before the answer can start.
  final bool searching;
  final AppFailure? lastFailure;
  final DateTime? lastSentAt;

  bool get isStreaming => streamingMessageId != null;

  /// True while the model is still thinking and has produced no answer yet.
  bool get isThinking =>
      isStreaming && streamingContent.isEmpty && streamingReasoning.isNotEmpty;

  ChatRuntime copyWith({
    String? streamingMessageId,
    String? streamingContent,
    String? streamingReasoning,
    bool? isSending,
    bool? searching,
    AppFailure? lastFailure,
    DateTime? lastSentAt,
    bool clearStreaming = false,
    bool clearFailure = false,
  }) {
    return ChatRuntime(
      streamingMessageId: clearStreaming
          ? null
          : (streamingMessageId ?? this.streamingMessageId),
      streamingContent: clearStreaming
          ? ''
          : (streamingContent ?? this.streamingContent),
      streamingReasoning: clearStreaming
          ? ''
          : (streamingReasoning ?? this.streamingReasoning),
      isSending: isSending ?? this.isSending,
      searching: searching ?? this.searching,
      lastFailure: clearFailure ? null : (lastFailure ?? this.lastFailure),
      lastSentAt: lastSentAt ?? this.lastSentAt,
    );
  }
}

final chatRuntimeProvider =
    NotifierProvider.family<ChatRuntimeController, ChatRuntime, String>(
      ChatRuntimeController.new,
    );

class ChatRuntimeController extends Notifier<ChatRuntime> {
  ChatRuntimeController(this.chatId);

  final String chatId;
  CancellationToken? _token;

  ChatRepository get _repo => ref.read(chatRepositoryProvider);

  @override
  ChatRuntime build() {
    ref.onDispose(() {
      _token?.cancel();
      _token?.dispose();
    });
    return const ChatRuntime();
  }

  Future<void> send(
    String text, {
    ModelRefLite? model,
    List<Attachment> attachments = const [],
  }) async {
    final content = text.trim();
    if ((content.isEmpty && attachments.isEmpty) || state.isSending) return;

    final chat = await _repo.getChat(chatId);
    if (chat == null) return;

    // Precedence: an explicit override, then the chat's pinned model, then the
    // global selection. Choosing a model for one chat must not leak into others.
    final selection =
        model ??
        (chat.modelId.isEmpty || chat.providerId.isEmpty
            ? ref.read(activeModelProvider)
            : ModelRefLite(
                providerId: chat.providerId,
                providerName: '',
                modelId: chat.modelId,
              ));

    final existing = await _repo.messages(chatId);
    final isFirst = existing.where((m) => m.isUser).isEmpty;

    final userMessage = await _repo.appendMessage(
      chatId: chatId,
      role: MessageRole.user,
      content: content,
    );
    if (attachments.isNotEmpty) {
      await ref
          .read(attachmentRepositoryProvider)
          .attachToMessage(
            attachments.map((a) => a.id).toList(),
            userMessage.id,
          );
    }

    if (isFirst && chat.title.trim().isEmpty) {
      final title = deriveChatTitle(content);
      if (title.isNotEmpty) {
        await _repo.updateMeta(chatId, title: title);
      }
    }

    await _generate(chat: chat, selection: selection);
  }

  /// Regenerates the last assistant turn.
  Future<void> regenerate() async {
    if (state.isSending) return;
    final messages = await _repo.messages(chatId);
    if (messages.isEmpty) return;
    final lastUserIndex = messages.lastIndexWhere((m) => m.isUser);
    if (lastUserIndex < 0) return;

    for (final message in messages.skip(lastUserIndex + 1)) {
      await _repo.deleteMessage(message.id);
    }

    final chat = await _repo.getChat(chatId);
    if (chat == null) return;
    final selection = ref.read(activeModelProvider);
    await _generate(chat: chat, selection: selection);
  }

  /// Produces an additional alternative for [messageId] and stores it next to
  /// the original. The UI lets the reader switch between them.
  Future<String?> generateVariant(String messageId) async {
    if (state.isSending) return null;
    final messages = await _repo.messages(chatId);
    final target = messages.where((m) => m.id == messageId).firstOrNull;
    if (target == null || !target.isAssistant) return null;

    final before = messages
        .where((m) => m.sortIndex < target.sortIndex)
        .toList();
    final lastUser = before.lastWhere((m) => m.isUser, orElse: () => target);
    if (!lastUser.isUser) return null;

    final chat = await _repo.getChat(chatId);
    if (chat == null) return null;
    final selection = ref.read(activeModelProvider);
    final providers = await ref.read(providerRepositoryProvider).all();
    final resolved = _resolveSelection(selection, providers, chat);
    if (resolved == null) return null;

    final config = resolved.config;
    final key = ref.read(providerKeysProvider.notifier).keyFor(config.id) ?? '';
    if (!config.enabled) return null;
    if (key.isEmpty && !config.allowsKeylessRequests) return null;

    final settings = ref.read(appSettingsProvider);
    final systemPrompt = await _systemPromptFor(chat, settings.systemPrompt);
    final requestMessages = await _buildRequestMessages(
      chatId: chatId,
      history: before,
      systemPrompt: systemPrompt,
    );

    final token = CancellationToken();
    _token = token;
    state = ChatRuntime(
      streamingMessageId: target.id,
      streamingContent: '',
      isSending: true,
      lastSentAt: DateTime.now(),
    );

    final buffer = StringBuffer();
    final reasoning = StringBuffer();
    final client = ref.read(providerClientFactoryProvider).create(config.kind);
    final connection = config.connection(apiKey: key, hasKey: key.isNotEmpty);

    try {
      await for (final delta in client.stream(
        request: CompletionRequest(
          model: resolved.modelId,
          messages: requestMessages,
          temperature: settings.temperature,
          maxTokens: settings.maxTokens,
          reasoningEffort: config.supportsReasoning
              ? config.reasoningEffort?.wire
              : null,
        ),
        connection: connection,
        token: token,
      )) {
        if (token.isCancelled) break;
        if (delta.reasoning != null && delta.reasoning!.isNotEmpty) {
          reasoning.write(delta.reasoning);
          state = state.copyWith(streamingReasoning: reasoning.toString());
        }
        if (delta.content != null && delta.content!.isNotEmpty) {
          buffer.write(delta.content);
          state = state.copyWith(streamingContent: buffer.toString());
        }
      }

      final content = buffer.toString().trim();
      if (content.isEmpty) {
        state = const ChatRuntime();
        return null;
      }

      final anchor = target.variantGroupId ?? target.id;
      final variant = await _repo.addVariant(
        chatId: chatId,
        anchorId: anchor,
        content: content,
        afterSortIndex: target.sortIndex,
        modelId: resolved.modelId,
        providerId: config.id,
        reasoningContent: reasoning.toString().trim().isEmpty
            ? null
            : reasoning.toString().trim(),
      );

      // The new answer becomes the visible one; previous ones stay stored.
      final family = await _repo.variantGroup(chatId, anchor);
      final ids = family.map((m) => m.id).toList();
      await _repo.activateVariant(variant.id, groupIds: ids);

      state = const ChatRuntime();
      return variant.id;
    } on Object catch (error) {
      final failure = error is AppFailure ? error : error.toFailure();
      state = ChatRuntime(isSending: false, lastFailure: failure);
      return null;
    } finally {
      if (client is BaseHttpProvider) client.dispose();
      token.dispose();
      if (identical(_token, token)) _token = null;
    }
  }

  /// Keeps only the active alternative visible in the timeline.
  ///
  /// [messageId] must be a member of the group; every row of the group is
  /// renumbered so the counter reads "2 / 3" correctly.
  Future<void> selectVariant(String messageId) async {
    final messages = await _repo.messages(chatId);
    final target = messages.where((m) => m.id == messageId).firstOrNull;
    if (target == null) return;
    final anchor = target.variantGroupId ?? target.id;
    final family = await _repo.variantGroup(chatId, anchor);
    if (family.length < 2) return;

    final ids = family.map((m) => m.id).toList();
    await _repo.activateVariant(messageId, groupIds: ids);
  }

  /// Replaces a user message and regenerates everything after it.
  Future<void> editAndResend(String messageId, String newText) async {
    if (state.isSending) return;
    final content = newText.trim();
    if (content.isEmpty) return;
    final messages = await _repo.messages(chatId);
    final target = messages.where((m) => m.id == messageId).firstOrNull;
    if (target == null) return;

    await _repo.truncateFrom(chatId, target.sortIndex);
    await _repo.appendMessage(
      chatId: chatId,
      role: MessageRole.user,
      content: content,
    );
    final chat = await _repo.getChat(chatId);
    if (chat == null) return;
    await _generate(chat: chat, selection: ref.read(activeModelProvider));
  }

  Future<void> retry() async {
    if (state.isSending) return;
    final messages = await _repo.messages(chatId);
    if (messages.isEmpty) return;
    final last = messages.last;
    if (last.isAssistant && last.isFailed) {
      await _repo.deleteMessage(last.id);
    }
    final chat = await _repo.getChat(chatId);
    if (chat == null) return;
    await _generate(chat: chat, selection: ref.read(activeModelProvider));
  }

  void stop() {
    _token?.cancel();
    state = state.copyWith(isSending: false);
  }

  void clearFailure() => state = state.copyWith(clearFailure: true);

  Future<void> _generate({
    required Chat chat,
    required ModelRefLite? selection,
  }) async {
    final settings = ref.read(appSettingsProvider);
    // Read straight from storage: a chat can be sent from a screen that does
    // not render the provider list, in which case the stream has no value yet.
    final providers = await ref.read(providerRepositoryProvider).all();
    final keys = ref.read(providerKeysProvider.notifier);

    final resolved = _resolveSelection(selection, providers, chat);
    if (resolved == null) {
      state = state.copyWith(
        isSending: false,
        lastFailure: const AppFailure(FailureKind.noModels),
      );
      return;
    }

    final config = resolved.config;
    final modelId = resolved.modelId;

    // The user's own key always wins; the bundled demo key is a fallback.
    final key = keys.keyFor(config.id) ?? '';
    if (!config.enabled) {
      state = state.copyWith(
        isSending: false,
        lastFailure: const AppFailure(FailureKind.providerDisabled),
      );
      return;
    }
    if (key.isEmpty && !config.allowsKeylessRequests) {
      state = state.copyWith(
        isSending: false,
        lastFailure: const AppFailure(FailureKind.noApiKey),
      );
      return;
    }

    final history = await _repo.messages(chatId);
    final systemPrompt = await _systemPromptFor(chat, settings.systemPrompt);
    final requestMessages = await _buildRequestMessages(
      chatId: chatId,
      history: history,
      systemPrompt: systemPrompt,
    );

    final placeholder = await _repo.appendMessage(
      chatId: chatId,
      role: MessageRole.assistant,
      content: '',
      modelId: modelId,
      providerId: config.id,
      state: MessageState.streaming,
    );

    // Keep the conversation record pointing at the model actually used.
    if (chat.modelId != modelId || chat.providerId != config.id) {
      await _repo.updateMeta(chatId, modelId: modelId, providerId: config.id);
    }

    final token = CancellationToken();
    _token = token;
    state = ChatRuntime(
      streamingMessageId: placeholder.id,
      streamingContent: '',
      isSending: true,
      lastSentAt: DateTime.now(),
    );

    final buffer = StringBuffer();
    final client = ref.read(providerClientFactoryProvider).create(config.kind);
    final connection = config.connection(apiKey: key, hasKey: key.isNotEmpty);

    // ---- Web search, decided before the answer is requested.
    //
    // A provider that browses itself gets a flag and returns citations; one
    // that cannot gets the pages injected as context. Either way the answer
    // that follows is grounded in fresh information.
    var search = SearchOutcome.none('');
    if (settings.webSearchEnabled) {
      state = state.copyWith(searching: true);
      try {
        search = await ref
            .read(searchRouterProvider)
            .resolve(
              config: config,
              modelId: modelId,
              apiKey: key,
              history: history,
            );
      } on Object {
        search = SearchOutcome.none('', failure: 'error');
      } finally {
        state = state.copyWith(searching: false);
      }
    }

    final groundedMessages = search.mode == SearchMode.client
        ? [
            ...requestMessages,
            ChatMessage(
              role: ChatRole.system,
              content:
                  'Web search results for "${search.query}". Use them when '
                  'they are relevant, cite sources as [1], [2] and say so when '
                  'the results do not answer the question.\n\n'
                  '${search.bundle?.toContext() ?? ''}',
            ),
          ]
        : requestMessages;

    final request = CompletionRequest(
      model: modelId,
      messages: groundedMessages,
      temperature: settings.temperature,
      maxTokens: settings.maxTokens,
      webSearch: search.mode == SearchMode.provider,
      reasoningEffort: config.supportsReasoning
          ? config.reasoningEffort?.wire
          : null,
    );

    final reasoningBuffer = StringBuffer();
    final providerCitations = <SearchResult>[];
    // The provider's own counts when it reports them; an estimate otherwise,
    // so the cost view always has something to show.
    int? reportedPrompt;
    int? reportedCompletion;
    var lastFlush = DateTime.now();
    try {
      await for (final delta in client.stream(
        request: request,
        connection: connection,
        token: token,
      )) {
        if (token.isCancelled) break;
        if (delta.reasoning != null && delta.reasoning!.isNotEmpty) {
          reasoningBuffer.write(delta.reasoning);
          state = state.copyWith(
            streamingReasoning: reasoningBuffer.toString(),
          );
        }
        if (delta.citations != null && delta.citations!.isNotEmpty) {
          providerCitations.addAll(delta.citations!);
        }
        if (delta.promptTokens != null) reportedPrompt = delta.promptTokens;
        if (delta.completionTokens != null) {
          reportedCompletion = delta.completionTokens;
        }
        if (delta.content != null && delta.content!.isNotEmpty) {
          buffer.write(delta.content);
          state = state.copyWith(streamingContent: buffer.toString());
          // Persist periodically so a crash does not lose the whole answer.
          final now = DateTime.now();
          if (now.difference(lastFlush) > const Duration(milliseconds: 700)) {
            lastFlush = now;
            unawaited(
              _repo.setMessageContent(
                placeholder.id,
                buffer.toString(),
                state: MessageState.streaming,
                reasoningContent: reasoningBuffer.isEmpty
                    ? null
                    : reasoningBuffer.toString(),
              ),
            );
          }
        }
      }

      final content = buffer.toString().trim();
      final reasoning = reasoningBuffer.toString().trim();
      final stopped = token.isCancelled;
      final outputTokens = reportedCompletion ?? estimateTokens(content);
      await _repo.setMessageContent(
        placeholder.id,
        content,
        state: stopped ? MessageState.stopped : MessageState.complete,
        tokenCount: outputTokens,
        promptTokens: reportedPrompt ?? estimatedPromptTokens(request),
        completionTokens: outputTokens,
        reasoningContent: reasoning.isEmpty ? null : reasoning,
        reasoningTokens: reasoning.isEmpty ? null : estimateTokens(reasoning),
      );
      if (stopped && content.isEmpty) {
        await _repo.deleteMessage(placeholder.id);
      } else {
        await _persistSearch(search, placeholder.id, providerCitations);
      }
      state = const ChatRuntime();
      // Refreshing the style profile is a local database read; it must never
      // delay or fail the reply that was just delivered.
      unawaited(
        ref.read(styleControllerProvider.notifier).noteNewTurns().catchError(
          (_) {},
        ),
      );
    } on Object catch (error) {
      final failure = error is AppFailure ? error : error.toFailure();
      final partial = buffer.toString().trim();
      if (failure.kind == FailureKind.cancelled) {
        final partialReasoning = reasoningBuffer.toString().trim();
        final partialTokens = reportedCompletion ?? estimateTokens(partial);
        await _repo.setMessageContent(
          placeholder.id,
          partial,
          state: MessageState.stopped,
          tokenCount: partialTokens,
          promptTokens: reportedPrompt ?? estimatedPromptTokens(request),
          completionTokens: partialTokens,
          reasoningContent: partialReasoning.isEmpty ? null : partialReasoning,
          reasoningTokens: partialReasoning.isEmpty
              ? null
              : estimateTokens(partialReasoning),
        );
        if (partial.isEmpty) {
          await _repo.deleteMessage(placeholder.id);
        }
        state = const ChatRuntime();
      } else {
        final partialReasoning = reasoningBuffer.toString().trim();
        await _repo.setMessageContent(
          placeholder.id,
          partial,
          state: MessageState.failed,
          errorKind: failure.kind.name,
          reasoningContent: partialReasoning.isEmpty ? null : partialReasoning,
        );
        state = ChatRuntime(isSending: false, lastFailure: failure);
      }
    } finally {
      if (client is BaseHttpProvider) client.dispose();
      token.dispose();
      if (identical(_token, token)) _token = null;
    }
  }

  /// Turns stored messages into provider messages, attaching any images that
  /// were sent with a previous user turn so vision models keep their context.
  /// Hard ceiling for the images sent with one request, in bytes.
  static const _maxImageBytesPerRequest = 6 * 1024 * 1024;

  /// Stores the search that backed an answer: provider citations when the
  /// provider browsed, the injected pages otherwise.
  Future<void> _persistSearch(
    SearchOutcome search,
    String messageId,
    List<SearchResult> providerCitations,
  ) async {
    SearchBundle? bundle;
    if (providerCitations.isNotEmpty) {
      bundle = SearchBundle(
        query: search.query,
        results: providerCitations,
        engine: search.bundle?.engine ?? 'provider',
        fromProvider: true,
      );
    } else if (search.mode == SearchMode.client) {
      bundle = search.bundle;
    }
    if (bundle == null) return;
    await attachSearchBundle(ref.read(databaseProvider), messageId, bundle);
  }

  /// Test seam: builds the exact payload a send would use.
  @visibleForTesting
  Future<List<ChatMessage>> debugBuildRequest(
    List<ChatMessageEntity> history,
    String systemPrompt,
  ) {
    return _buildRequestMessages(
      chatId: chatId,
      history: history,
      systemPrompt: systemPrompt,
    );
  }

  /// Turns stored history into provider messages.
  ///
  /// Documents are inlined as text (cheap, bounded); images are attached only
  /// for the most recent user turns and only until a size budget is reached.
  Future<List<ChatMessage>> _buildRequestMessages({
    required String chatId,
    required List<ChatMessageEntity> history,
    required String systemPrompt,
  }) async {
    final attachments = ref.read(attachmentRepositoryProvider);

    // One query per message regardless of how many lookups follow.
    final byMessage = <String, List<Attachment>>{};
    for (final message in history) {
      final files = await attachments.forMessage(message.id);
      if (files.isNotEmpty) byMessage[message.id] = files;
    }

    // Older pictures stop being resent: they dominate both the bill and the
    // context window, and the answer that followed already describes them.
    final maxTurns = ref.read(appSettingsProvider).imageHistoryTurns;
    final imageTurns = history
        .where(
          (m) =>
              m.isUser && (byMessage[m.id] ?? const []).any((f) => f.isImage),
        )
        .toList();
    final withImages = maxTurns <= 0
        ? <String>{}
        : imageTurns
              .skip(
                imageTurns.length > maxTurns ? imageTurns.length - maxTurns : 0,
              )
              .map((m) => m.id)
              .toSet();

    final out = <ChatMessage>[];
    if (systemPrompt.trim().isNotEmpty) {
      out.add(ChatMessage(role: ChatRole.system, content: systemPrompt));
    }

    var imageBudget = _maxImageBytesPerRequest;

    for (final message in history) {
      final files = byMessage[message.id] ?? const <Attachment>[];

      // ---- images (recent turns only, within the byte budget)
      final images = <String>[];
      if (message.isUser && withImages.contains(message.id)) {
        for (final file in files.where((f) => f.isImage)) {
          if (file.byteSize > imageBudget) continue;
          final url = await attachments.dataUrl(file);
          if (url == null) continue;
          imageBudget -= file.byteSize;
          images.add(url);
          if (imageBudget <= 0) break;
        }
      }

      // ---- documents
      //
      // A twenty-page PDF dumped whole costs thousands of tokens per turn and
      // crowds out the conversation. The document is chunked and only the parts
      // that match this question are sent -- unless nothing matches, in which
      // case the opening pages go instead so the model can see what the
      // document is about and say so.
      var content = message.content;
      final documents = files.where((f) => !f.isImage && f.hasText).toList();
      if (documents.isNotEmpty) {
        final buffer = StringBuffer(content);
        for (final doc in documents) {
          final excerpt = _documentExcerpt(
            doc,
            question: message.content,
            isLatest: message.id == history.last.id,
          );
          if (excerpt.isEmpty) continue;
          buffer.write('\n\n=== ${doc.fileName} ===\n');
          buffer.write(excerpt);
        }
        content = buffer.toString();
      }

      // A turn whose files were dropped still needs its question in context.
      if (content.trim().isEmpty && images.isEmpty) {
        if (files.any((f) => f.isImage)) {
          content = '[\u2060photo omitted to save context\u2060]';
        } else {
          continue;
        }
      }

      out.add(
        ChatMessage(
          role: message.role.chatRole,
          content: content,
          imageDataUrls: images,
        ),
      );
    }
    return out;
  }

  Future<String> _systemPromptFor(Chat chat, String fallback) async {
    final parts = <String>[];
    if (chat.systemPrompt.trim().isNotEmpty) {
      parts.add(chat.systemPrompt.trim());
    }
    final projectId = chat.projectId;
    if (projectId != null) {
      final project = await ref.read(projectRepositoryProvider).get(projectId);
      if (project != null && project.instructions.trim().isNotEmpty) {
        parts.add(project.instructions.trim());
      }
    }
    if (parts.isEmpty) parts.add(fallback);

    // What the app has learned about how this person writes, computed on the
    // device. Placed last so an explicit instruction above always wins.
    final style = await ref
        .read(styleControllerProvider.notifier)
        .guideFor(chat.id);
    if (style.trim().isNotEmpty) {
      parts.add(
        'How this person prefers to be answered:\n${style.trim()}',
      );
    }

    return parts.join('\n\n');
  }

  _Resolved? _resolveSelection(
    ModelRefLite? selection,
    List<ProviderConfig> providers,
    Chat chat,
  ) {
    ProviderConfig? find(String? id) =>
        providers.where((p) => p.id == id).firstOrNull;

    if (selection != null) {
      final p = find(selection.providerId);
      if (p != null) return _Resolved(p, selection.modelId);
    }
    final fromChat = find(chat.providerId);
    if (fromChat != null && fromChat.models.any((m) => m.id == chat.modelId)) {
      return _Resolved(fromChat, chat.modelId);
    }
    for (final p in providers) {
      if (p.enabled && p.models.isNotEmpty) {
        return _Resolved(p, p.models.first.id);
      }
    }
    if (providers.isNotEmpty && providers.first.models.isNotEmpty) {
      return _Resolved(providers.first, providers.first.models.first.id);
    }
    return null;
  }
}

class _Resolved {
  const _Resolved(this.config, this.modelId);
  final ProviderConfig config;
  final String modelId;
}

/// Picks the parts of an attached document worth sending for this question.
///
/// Chunked on page boundaries so a citation can name a page. The most relevant
/// chunks are chosen by term overlap; when nothing matches, the document's
/// opening is used so the model can still describe what it received.
String _documentExcerpt(
  Attachment doc, {
  required String question,
  required bool isLatest,
}) {
  final text = doc.extractedText?.trim() ?? '';
  if (text.isEmpty) return '';

  // Small documents are cheap enough to send whole, and a whole document keeps
  // page markers contiguous.
  if (text.length <= 2500) return text;

  // The stored text is `[n] page text` blocks written by the extractor.
  final pages = <({int number, String text})>[];
  final pattern = RegExp(r'\[(\d+)\]\s*([\s\S]*?)(?=\[\d+\]\s|$)');
  for (final match in pattern.allMatches(text)) {
    final number = int.tryParse(match.group(1) ?? '') ?? pages.length + 1;
    pages.add((number: number, text: match.group(2)?.trim() ?? ''));
  }
  if (pages.isEmpty) {
    pages.add((number: 1, text: text));
  }

  final chunks = DocumentIndex.chunk(pages);
  if (chunks.isEmpty) return '';

  final selected = DocumentIndex.select(
    chunks,
    question,
    budget: isLatest
        ? const RetrievalBudget()
        : const RetrievalBudget(maxChunks: 2, maxTotalChars: 1800),
  );

  // Nothing matched: send the opening so the model can say what the file is.
  if (selected.isEmpty) {
    return chunks.take(2).map((c) => '[${c.page}-bet] ${c.text}').join('\n\n');
  }
  return DocumentIndex.contextOf(selected);
}

int estimateTokens(String text) {
  if (text.isEmpty) return 0;
  return (text.length / 3.8).ceil();
}

/// Rough input size of a request, counted over everything that is sent.
///
/// It is an estimate on purpose: only the provider knows the real tokenizer,
/// and most only bill input silently. Good enough to notice that a long chat
/// costs more than a short one.
int estimatedPromptTokens(CompletionRequest request) {
  var total = 0;
  for (final message in request.messages) {
    total += estimateTokens(message.content);
    // Chat framing (role markers, separators) is a handful of tokens each.
    total += 4;
  }
  return total;
}

/// The model used for the next message. Falls back to the app default, then to
/// the first configured provider/model.
final activeModelProvider =
    NotifierProvider<ActiveModelController, ModelRefLite?>(
      ActiveModelController.new,
    );

class ActiveModelController extends Notifier<ModelRefLite?> {
  @override
  ModelRefLite? build() {
    final settings = ref.watch(appSettingsProvider);
    final models = ref.watch(availableModelsProvider);

    final preferred = models.where(
      (m) =>
          m.providerId == settings.defaultProviderId &&
          m.modelId == settings.defaultModelId,
    );
    if (preferred.isNotEmpty) return preferred.first;

    final ready = models.where((m) => m.isReady);
    if (ready.isNotEmpty) return ready.first;
    if (models.isNotEmpty) return models.first;
    return null;
  }

  Future<void> select(ModelRefLite model) async {
    await ref
        .read(appSettingsProvider.notifier)
        .update(
          (s) => s.copyWith(
            defaultProviderId: model.providerId,
            defaultModelId: model.modelId,
          ),
        );
  }
}

/// Chat list grouped by recency for the home sidebar.
class ChatGroups {
  const ChatGroups({
    required this.pinned,
    required this.today,
    required this.yesterday,
    required this.previous,
  });

  final List<ChatSummary> pinned;
  final List<ChatSummary> today;
  final List<ChatSummary> yesterday;
  final List<ChatSummary> previous;

  bool get isEmpty =>
      pinned.isEmpty && today.isEmpty && yesterday.isEmpty && previous.isEmpty;
}

ChatGroups groupChats(List<ChatSummary> chats, DateTime now) {
  final pinned = <ChatSummary>[];
  final today = <ChatSummary>[];
  final yesterday = <ChatSummary>[];
  final previous = <ChatSummary>[];
  final startOfToday = DateTime(now.year, now.month, now.day);
  final startOfYesterday = startOfToday.subtract(const Duration(days: 1));

  for (final chat in chats) {
    if (chat.pinned && !chat.archived) {
      pinned.add(chat);
      continue;
    }
    final at = chat.lastMessageAt;
    if (!at.isBefore(startOfToday)) {
      today.add(chat);
    } else if (!at.isBefore(startOfYesterday)) {
      yesterday.add(chat);
    } else {
      previous.add(chat);
    }
  }
  return ChatGroups(
    pinned: pinned,
    today: today,
    yesterday: yesterday,
    previous: previous,
  );
}

/// A one-shot request to open a conversation from anywhere in the app
/// (search results, project lists, notifications).
final openChatRequestProvider = NotifierProvider<OpenChatRequest, String?>(
  OpenChatRequest.new,
);

class OpenChatRequest extends Notifier<String?> {
  @override
  String? build() => null;

  void request(String chatId) => state = chatId;

  void consume() => state = null;
}

final uuidProvider = Provider<Uuid>((ref) => const Uuid());

String newChatId() => 'chat-${DateTime.now().microsecondsSinceEpoch}';
