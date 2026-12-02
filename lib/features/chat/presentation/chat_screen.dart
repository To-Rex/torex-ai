import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/localization/l10n/app_localizations.dart';
import '../../../core/localization/l10n_ext.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/dimensions.dart';
import '../../../core/theme/palette.dart';
import '../../../core/theme/typography.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/pressable.dart';
import '../../attachments/presentation/attachment_picker.dart';
import '../../prompts/presentation/prompt_library.dart';
import '../../reports/presentation/report_sheet.dart';
import '../../speech/presentation/speech_widgets.dart';
import '../../web_search/presentation/message_sources.dart';
import '../../web_search/presentation/search_providers.dart';
import '../domain/chat_models.dart';
import 'chat_providers.dart';
import 'widgets/chat_actions_sheet.dart';
import 'widgets/chat_composer.dart';
import 'widgets/chat_search_bar.dart';
import 'widgets/message_bubble.dart';
import 'widgets/model_picker.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({
    super.key,
    required this.chatId,
    required this.onBack,
    required this.onOpenDrawer,
    this.showBack = true,
  });

  final String chatId;
  final VoidCallback onBack;
  final VoidCallback onOpenDrawer;
  final bool showBack;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _scrollController = ScrollController();
  final _composerKey = GlobalKey<ChatComposerState>();

  /// One key per rendered message, so a search hit can be scrolled to exactly.
  final _messageKeys = <String, GlobalKey>{};

  GlobalKey _keyFor(String messageId) =>
      _messageKeys.putIfAbsent(messageId, () => GlobalKey());
  bool _showJumpToBottom = false;
  int _lastCount = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    final position = _scrollController.position;
    final distance = position.maxScrollExtent - position.pixels;
    final shouldShow = distance > 220;
    if (shouldShow != _showJumpToBottom) {
      setState(() => _showJumpToBottom = shouldShow);
    }
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  /// Brings a search hit into view, then leaves the highlight on it.
  void _jumpToMessage(String messageId) {
    final key = _messageKeys[messageId];
    final context = key?.currentContext;
    if (context == null) {
      // The message is outside the builder's window; scroll near the end and
      // try again once the list has laid out.
      _scrollToBottom(animate: false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final retry = _messageKeys[messageId]?.currentContext;
        if (retry != null) {
          Scrollable.ensureVisible(
            retry,
            duration: const Duration(milliseconds: 260),
            curve: Motion.standard,
            alignment: 0.15,
          );
        }
      });
      return;
    }
    Scrollable.ensureVisible(
      context,
      duration: const Duration(milliseconds: 260),
      curve: Motion.standard,
      alignment: 0.15,
    );
  }

  void _scrollToBottom({bool animate = true}) {
    if (!_scrollController.hasClients) return;
    final target = _scrollController.position.maxScrollExtent;
    if (animate) {
      _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 280),
        curve: Motion.standard,
      );
    } else {
      _scrollController.jumpTo(target);
    }
  }

  Future<void> _send(String text) async {
    final runtime = ref.read(chatRuntimeProvider(widget.chatId).notifier);
    final draft = ref.read(draftAttachmentsProvider(widget.chatId));
    unawaited(HapticFeedback.lightImpact());
    await runtime.send(text, attachments: draft);
    if (draft.isNotEmpty) {
      ref.read(draftAttachmentsProvider(widget.chatId).notifier).clear();
    }
  }

  Future<void> _createVariant(ChatMessageEntity message) async {
    final l10n = context.l10n;
    final variantId = await ref
        .read(chatRuntimeProvider(widget.chatId).notifier)
        .generateVariant(message.id);
    if (!mounted) return;
    if (variantId == null) {
      context.showNotice(l10n.variantFailed, isError: true);
      return;
    }
    context.showNotice(l10n.variantNew);
  }

  /// Moves to the next stored alternative of the same prompt.
  Future<void> _cycleVariant(ChatMessageEntity message) async {
    final all = ref.read(messagesProvider(widget.chatId)).value ?? const [];
    final family =
        all
            .where(
              (m) =>
                  m.id == message.variantGroupId ||
                  m.variantGroupId == message.variantGroupId,
            )
            .toList()
          ..sort((a, b) => a.variantIndex.compareTo(b.variantIndex));
    if (family.length < 2) return;

    final current = family.indexWhere((m) => m.id == message.id);
    final next = family[(current + 1) % family.length];
    await ref
        .read(chatRuntimeProvider(widget.chatId).notifier)
        .selectVariant(next.id);
  }

  Future<void> _toggleSearch() => toggleWebSearch(context, ref);

  Future<void> _prompts() async {
    final prompt = await PromptLibrarySheet.show(context);
    if (prompt == null || !mounted) return;
    _composerKey.currentState?.setText(prompt.body);
  }

  Future<void> _attach() async {
    await AttachmentPickerSheet.show(context, chatId: widget.chatId);
  }

  Future<void> _voice() async {
    final l10n = context.l10n;
    final speech = SpeechToText();
    if (!await speech.initialize(onError: (_) {})) {
      if (mounted) context.showNotice(l10n.voiceUnavailable, isError: true);
      return;
    }
    await speech.listen(
      onResult: (result) {
        if (result.finalResult) return;
        _composerKey.currentState?.setText(result.recognizedWords);
      },
      listenOptions: SpeechListenOptions(partialResults: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    // Desktop keyboards get native-feeling shortcuts; mobile ignores them.
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyR, meta: true): () =>
            ref.read(chatRuntimeProvider(widget.chatId).notifier).regenerate(),
        const SingleActivator(LogicalKeyboardKey.keyR, control: true): () =>
            ref.read(chatRuntimeProvider(widget.chatId).notifier).regenerate(),
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            ref.read(chatRuntimeProvider(widget.chatId).notifier).stop(),
      },
      child: Focus(autofocus: true, child: _buildBody(context, l10n, p)),
    );
  }

  Widget _buildBody(BuildContext context, AppLocalizations l10n, Palette p) {
    final chatAsync = ref.watch(chatProvider(widget.chatId));
    final messagesAsync = ref.watch(messagesProvider(widget.chatId));
    final runtime = ref.watch(chatRuntimeProvider(widget.chatId));
    final settings = ref.watch(appSettingsProvider);

    // Follow the growing answer unless the reader scrolled away.
    ref.listen<String>(
      chatRuntimeProvider(widget.chatId).select((s) => s.streamingContent),
      (_, next) {
        if (_showJumpToBottom) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_showJumpToBottom) {
            _scrollToBottom(animate: false);
          }
        });
      },
    );
    final chat = chatAsync.value;
    final allMessages = messagesAsync.value ?? const <ChatMessageEntity>[];
    // Only the active alternative of an answer is rendered; the rest stay
    // available through the variant switcher.
    final messages = allMessages.where((m) => m.variantActive).toList();

    /// Number of stored alternatives behind an active message.
    int variantTotalOf(ChatMessageEntity message) {
      final group = message.variantGroupId;
      if (group == null) return 1;
      return allMessages
          .where((m) => m.id == group || m.variantGroupId == group)
          .length;
    }

    if (messages.length != _lastCount) {
      _lastCount = messages.length;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_showJumpToBottom) _scrollToBottom(animate: true);
      });
    }

    if (chat == null && chatAsync.hasValue) {
      return Scaffold(body: Center(child: Text(l10n.chatDeleted)));
    }

    return Scaffold(
      backgroundColor: p.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _ChatHeader(
              chat: chat,
              onBack: widget.onBack,
              onOpenDrawer: widget.onOpenDrawer,
              showBack: widget.showBack,
              chatId: widget.chatId,
              onSearch: () => ref.read(chatSearchProvider.notifier).open(),
            ),
            ChatSearchBar(messages: messages, onJumpTo: _jumpToMessage),
            Expanded(
              child: Stack(
                children: [
                  if (runtime.searching)
                    const Align(
                      alignment: Alignment.topLeft,
                      child: SearchingBanner(),
                    ),
                  if (messages.isEmpty)
                    _EmptyConversation(
                      chat: chat,
                      onPick: (prompt) {
                        _composerKey.currentState?.setText(prompt);
                      },
                    )
                  else
                    LayoutBuilder(
                      builder: (context, constraints) {
                        // Above the content width the thread is centred instead
                        // of stretched: long lines are unreadable on a tablet.
                        final inset =
                            constraints.maxWidth > Breakpoints.contentMax
                            ? (constraints.maxWidth - Breakpoints.contentMax) /
                                  2
                            : 0.0;
                        return ListView.builder(
                          controller: _scrollController,
                          padding: EdgeInsets.only(
                            bottom: 16,
                            top: 4,
                            left: inset,
                            right: inset,
                          ),
                          itemCount: messages.length + 1,
                          itemBuilder: (context, index) {
                            if (index == messages.length) {
                              return _ThreadFooter(chatId: widget.chatId);
                            }
                            final message = messages[index];
                            final isLast = index == messages.length - 1;
                            final findState = ref.watch(chatSearchProvider);
                            final matches = findState.query.trim().isEmpty
                                ? const <String>[]
                                : matchMessageIds(messages, findState.query);
                            final matchIndex = matches.indexOf(message.id);
                            final isCurrent =
                                matchIndex >= 0 &&
                                matchIndex == findState.activeMatch;
                            return KeyedSubtree(
                              key: _keyFor(message.id),
                              child: SearchMatchHighlight(
                                active: isCurrent,
                                child: MessageBubble(
                                  message: message.copyWith(
                                    variantTotal: variantTotalOf(message),
                                  ),
                                  isLast: isLast,
                                  showTimestamp: settings.showTimestamps,
                                  onRegenerate: message.isAssistant && isLast
                                      ? () => ref
                                            .read(
                                              chatRuntimeProvider(widget.chatId)
                                                  .notifier,
                                            )
                                            .regenerate()
                                      : null,
                                  onRetry: message.isFailed
                                      ? () => ref
                                            .read(
                                              chatRuntimeProvider(widget.chatId)
                                                  .notifier,
                                            )
                                            .retry()
                                      : null,
                                  onReport: message.isAssistant
                                      ? () => ReportAnswerSheet.show(
                                          context,
                                          chatId: widget.chatId,
                                          messageId: message.id,
                                          answer: message.content,
                                          modelId: message.modelId,
                                          providerId: message.providerId,
                                        )
                                      : null,
                                  onNewVariant: () => _createVariant(message),
                                  onNextVariant: message.variantGroupId == null
                                      ? null
                                      : () => _cycleVariant(message),
                                  onEdit: message.isUser
                                      ? () => _editMessage(message)
                                      : null,
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  Positioned(
                    right: 16,
                    bottom: 12,
                    child: AnimatedSlide(
                      offset: _showJumpToBottom
                          ? Offset.zero
                          : const Offset(0, 0.4),
                      duration: Motion.base,
                      child: AnimatedOpacity(
                        opacity: _showJumpToBottom ? 1 : 0,
                        duration: Motion.base,
                        child: IgnorePointer(
                          ignoring: !_showJumpToBottom,
                          child: _JumpToBottomButton(
                            onTap: () => _scrollToBottom(),
                            label: l10n.scrollToBottom,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // The reading bar sits just above the composer so the controls are
            // within thumb reach while the text is still visible.
            const ReadingBar(),
            Container(
              decoration: BoxDecoration(
                color: p.background,
                border: Border(top: BorderSide(color: p.hairline, width: 0.6)),
              ),
              padding: EdgeInsets.fromLTRB(
                16,
                10,
                16,
                MediaQuery.viewInsetsOf(context).bottom > 0
                    ? 10
                    : 10 + MediaQuery.paddingOf(context).bottom,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: Breakpoints.contentMax,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (runtime.lastFailure != null)
                        _InlineError(
                          failure: runtime.lastFailure!,
                          onDismiss: () => ref
                              .read(chatRuntimeProvider(widget.chatId).notifier)
                              .clearFailure(),
                        ),
                      _ComposerWithDrafts(
                        chatId: widget.chatId,
                        composer: ChatComposer(
                          key: _composerKey,
                          chatId: widget.chatId,
                          onSend: _send,
                          onAttach: _attach,
                          onVoice: _voice,
                          onPrompts: _prompts,
                          onToggleSearch: _toggleSearch,
                          onStop: () => ref
                              .read(chatRuntimeProvider(widget.chatId).notifier)
                              .stop(),
                          isStreaming: runtime.isSending,
                          compact: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editMessage(ChatMessageEntity message) async {
    final l10n = context.l10n;
    final controller = TextEditingController(text: message.content);
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final p = context.palette;
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            decoration: BoxDecoration(
              color: p.surfaceElevated,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(Radii.xxl),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.editMessage,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: controller,
                  autofocus: true,
                  minLines: 2,
                  maxLines: 8,
                  decoration: const InputDecoration(),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: message.content),
                          );
                          Navigator.pop(context);
                          context.showNotice(l10n.copied);
                        },
                        child: Text(l10n.copy),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: () =>
                            Navigator.pop(context, controller.text.trim()),
                        child: Text(l10n.saveAndResend),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    controller.dispose();
    if (result == null || result.isEmpty || !mounted) return;
    await ref
        .read(chatRuntimeProvider(widget.chatId).notifier)
        .editAndResend(message.id, result);
  }
}

class _ChatHeader extends ConsumerWidget {
  const _ChatHeader({
    required this.chat,
    required this.onBack,
    required this.onOpenDrawer,
    required this.showBack,
    required this.chatId,
    required this.onSearch,
  });

  final Chat? chat;
  final VoidCallback onBack;
  final VoidCallback onOpenDrawer;
  final bool showBack;
  final String chatId;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final l10n = context.l10n;
    final title = (chat?.title.trim().isEmpty ?? true)
        ? l10n.newChatTitle
        : chat!.title;

    return Container(
      padding: const EdgeInsets.fromLTRB(6, 4, 8, 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.hairline, width: 0.6)),
      ),
      child: Row(
        children: [
          if (showBack)
            _HeaderIcon(icon: Icons.arrow_back_ios_new_rounded, onTap: onBack),
          _HeaderIcon(
            icon: showBack ? Icons.menu_rounded : Icons.view_sidebar_outlined,
            onTap: onOpenDrawer,
          ),
          const SizedBox(width: 2),
          Expanded(
            child: Pressable(
              onTap: () => _showChatDetails(context, ref, chatId),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.2,
                      color: p.ink,
                    ),
                  ),
                  if (chat != null)
                    Text(
                      chat!.modelId,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTypography.mono,
                        fontSize: 10.5,
                        color: p.inkTertiary,
                      ),
                    ),
                ],
              ),
            ),
          ),
          _HeaderIcon(icon: Icons.search_rounded, onTap: onSearch),
          _HeaderIcon(
            icon: Icons.share_outlined,
            onTap: () => _shareChat(context, ref, chatId),
          ),
          _HeaderIcon(
            icon: Icons.more_horiz_rounded,
            onTap: () => _showChatMenu(context, ref),
          ),
        ],
      ),
    );
  }

  Future<void> _shareChat(
    BuildContext context,
    WidgetRef ref,
    String chatId,
  ) async {
    final l10n = context.l10n;
    final messages = await ref.read(chatRepositoryProvider).messages(chatId);
    if (!context.mounted) return;
    if (messages.isEmpty) {
      context.showNotice(l10n.exportEmpty);
      return;
    }
    final chat = await ref.read(chatRepositoryProvider).getChat(chatId);
    if (chat == null || !context.mounted) return;

    final choice = await AppSheet.show<String>(
      context,
      title: l10n.shareChat,
      builder: (context) => [
        SheetTile(
          icon: Icons.text_snippet_outlined,
          label: l10n.shareAsText,
          onTap: () => Navigator.pop(context, 'text'),
        ),
        SheetTile(
          icon: Icons.code_rounded,
          label: l10n.shareAsMarkdown,
          onTap: () => Navigator.pop(context, 'markdown'),
        ),
        SheetTile(
          icon: Icons.copy_rounded,
          label: l10n.copy,
          onTap: () => Navigator.pop(context, 'copy'),
        ),
      ],
    );
    if (choice == null || !context.mounted) return;

    final buffer = StringBuffer();
    final title = chat.title.trim().isEmpty ? l10n.untitled : chat.title;
    if (choice == 'markdown') {
      buffer.writeln('# $title\n');
      for (final m in messages) {
        if (m.isUser) {
          buffer.writeln('**${l10n.you}:** ${m.content}\n');
        } else {
          buffer.writeln('**${l10n.assistantLabel}:**\n\n${m.content}\n');
        }
        buffer.writeln('---\n');
      }
    } else {
      buffer.writeln('$title\n');
      for (final m in messages) {
        final who = m.isUser ? l10n.you : l10n.assistantLabel;
        buffer.writeln('$who:\n${m.content}\n');
      }
    }

    if (choice == 'copy') {
      await Clipboard.setData(ClipboardData(text: buffer.toString()));
      if (context.mounted) context.showNotice(l10n.copied);
      return;
    }

    try {
      await SharePlus.instance.share(ShareParams(text: buffer.toString()));
    } on Object {
      if (context.mounted) context.showNotice(l10n.shareFailed, isError: true);
    }
  }

  void _showChatDetails(BuildContext context, WidgetRef ref, String chatId) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _ChatDetailsSheet(chatId: chatId),
    );
  }

  void _showChatMenu(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final p = context.palette;
    final chat = ref.read(chatProvider(chatId)).value;
    if (chat == null) return;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: p.surfaceElevated,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(Radii.xxl),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 18),
              SheetTile(
                icon: Icons.push_pin_outlined,
                label: chat.pinned ? l10n.unpin : l10n.pin,
                onTap: () async {
                  Navigator.pop(context);
                  await ref
                      .read(chatRepositoryProvider)
                      .updateMeta(chatId, pinned: !chat.pinned);
                  if (context.mounted) {
                    context.showNotice(
                      chat.pinned ? l10n.chatUnpinned : l10n.chatPinned,
                    );
                  }
                },
              ),
              SheetTile(
                icon: Icons.archive_outlined,
                label: chat.archived ? l10n.unarchive : l10n.archive,
                onTap: () async {
                  Navigator.pop(context);
                  await ref
                      .read(chatRepositoryProvider)
                      .updateMeta(chatId, archived: !chat.archived);
                  if (context.mounted) {
                    context.showNotice(
                      chat.archived ? l10n.chatUnarchived : l10n.chatArchived,
                    );
                  }
                },
              ),
              SheetTile(
                icon: Icons.delete_outline_rounded,
                label: l10n.delete,
                destructive: true,
                onTap: () async {
                  Navigator.pop(context);
                  final ok = await confirmAction(
                    context,
                    title: l10n.deleteChatTitle,
                    message: l10n.deleteChatBody(
                      chat.title.isEmpty ? l10n.untitled : chat.title,
                    ),
                    confirmLabel: l10n.delete,
                    cancelLabel: l10n.cancel,
                  );
                  if (ok) {
                    await ref.read(chatRepositoryProvider).delete(chatId);
                    if (context.mounted) {
                      context.showNotice(l10n.chatDeleted);
                      onBack();
                    }
                  }
                },
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

/// Chat-level settings: which model answers, and the system instruction.
class _ChatDetailsSheet extends ConsumerStatefulWidget {
  const _ChatDetailsSheet({required this.chatId});

  final String chatId;

  @override
  ConsumerState<_ChatDetailsSheet> createState() => _ChatDetailsSheetState();
}

class _ChatDetailsSheetState extends ConsumerState<_ChatDetailsSheet> {
  late final TextEditingController _systemPrompt;
  late final TextEditingController _title;
  String? _initialisedFor;

  @override
  void initState() {
    super.initState();
    final chat = ref.read(chatProvider(widget.chatId)).value;
    _systemPrompt = TextEditingController(text: chat?.systemPrompt ?? '');
    _title = TextEditingController(text: chat?.title ?? '');
    _initialisedFor = chat?.id;
  }

  @override
  void dispose() {
    _systemPrompt.dispose();
    _title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final repo = ref.read(chatRepositoryProvider);
    final title = _title.text.trim();
    await repo.updateMeta(
      widget.chatId,
      systemPrompt: _systemPrompt.text.trim(),
      title: title.isEmpty ? null : title,
    );
    if (mounted) {
      context.showNotice(context.l10n.settingsSaved);
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final chat = ref.watch(chatProvider(widget.chatId)).value;
    final providers = ref.watch(providersProvider).value ?? const [];
    final messageCount =
        ref.watch(messagesProvider(widget.chatId)).value?.length ?? 0;

    // Keep the controllers in sync the first time the chat row arrives.
    if (chat != null && _initialisedFor != chat.id) {
      _initialisedFor = chat.id;
      _systemPrompt.text = chat.systemPrompt;
      _title.text = chat.title;
    }

    final provider = chat == null
        ? null
        : providers.where((x) => x.id == chat.providerId).firstOrNull;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: BoxDecoration(
          color: p.surfaceElevated,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(Radii.xxl),
          ),
          border: Border.all(color: p.hairline, width: 0.8),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 18),
                    decoration: BoxDecoration(
                      color: p.hairlineStrong,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                Text(
                  l10n.chatOptions,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 18),
                _DetailRow(label: l10n.provider, value: provider?.name ?? '—'),
                _DetailRow(
                  label: l10n.model,
                  value: chat?.modelId ?? '—',
                  mono: true,
                ),
                _DetailRow(
                  label: l10n.contextInfo,
                  value: l10n.messageCount(messageCount),
                ),
                const SizedBox(height: 10),
                Text(
                  l10n.chatModelHint,
                  style: TextStyle(fontSize: 11.5, color: p.inkTertiary),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    await ModelPickerSheet.show(context);
                    if (context.mounted) {
                      final active = ref.read(activeModelProvider);
                      if (active != null) {
                        await ref
                            .read(chatRepositoryProvider)
                            .updateMeta(
                              widget.chatId,
                              providerId: active.providerId,
                              modelId: active.modelId,
                            );
                      }
                    }
                  },
                  icon: const Icon(Icons.memory_rounded, size: 17),
                  label: Text(
                    chat?.modelId.isNotEmpty == true
                        ? chat!.modelId
                        : l10n.chatModelInherit,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _title,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: l10n.renameChatTitle,
                    hintText: l10n.untitled,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _systemPrompt,
                  minLines: 3,
                  maxLines: 6,
                  decoration: InputDecoration(
                    labelText: l10n.defaultSystemPrompt,
                    hintText: l10n.systemPromptHint,
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.pop(context);
                          _ChatActionsTrigger.open(context, widget.chatId);
                        },
                        child: Text(l10n.messageOptions),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: _save,
                        child: Text(l10n.saveChanges),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Small bridge so the details sheet can hand off to the actions sheet without
/// importing the chat screen from itself.
abstract final class _ChatActionsTrigger {
  static void open(BuildContext context, String chatId) {
    final chat = ProviderScope.containerOf(context)
        .read(chatProvider(chatId))
        .value;
    if (chat == null) return;
    ChatActionsSheet.show(context, chat.summary);
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.mono = false,
  });

  final String label;
  final String value;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: p.inkTertiary),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontFamily: mono ? AppTypography.mono : null,
                fontSize: mono ? 12 : 13.5,
                color: p.inkSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderIcon extends StatelessWidget {
  const _HeaderIcon({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      scale: 0.9,
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: Icon(icon, size: 20, color: p.inkSecondary),
      ),
    );
  }
}

class _JumpToBottomButton extends StatelessWidget {
  const _JumpToBottomButton({required this.onTap, required this.label});

  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: label,
      child: Pressable(
        onTap: onTap,
        scale: 0.9,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: p.surfaceElevated,
            shape: BoxShape.circle,
            border: Border.all(color: p.hairline),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: p.isLight ? 0.07 : 0.3),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(
            Icons.arrow_downward_rounded,
            size: 17,
            color: p.inkSecondary,
          ),
        ),
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.failure, required this.onDismiss});

  final Object failure;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final message = localizeError(context.l10n, failure);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: p.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.danger.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 15, color: p.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12.5, color: p.danger),
            ),
          ),
          Pressable(
            onTap: onDismiss,
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: Icon(Icons.close_rounded, size: 15, color: p.danger),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyConversation extends StatelessWidget {
  const _EmptyConversation({required this.chat, required this.onPick});

  final Chat? chat;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final suggestions = [
      l10n.quickExplainCodePrompt,
      l10n.quickTranslatePrompt,
      l10n.quickBrainstormPrompt,
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.chatEmptyTitle,
            style: TextStyle(
              fontFamily: AppTypography.display,
              fontSize: 30,
              height: 1.15,
              letterSpacing: -0.5,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.chatEmptyBody,
            style: TextStyle(fontSize: 14.5, color: p.inkSecondary),
          ),
          const SizedBox(height: 22),
          for (final suggestion in suggestions)
            Pressable(
              onTap: () => onPick(suggestion),
              scale: 0.99,
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(Radii.md),
                  border: Border.all(color: p.hairline),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        suggestion.trim().split('\n').first,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13.5, color: p.inkSecondary),
                      ),
                    ),
                    Icon(
                      Icons.north_east_rounded,
                      size: 14,
                      color: p.inkTertiary,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ThreadFooter extends StatelessWidget {
  const _ThreadFooter({required this.chatId});
  final String chatId;

  @override
  Widget build(BuildContext context) {
    return const SizedBox(height: 8);
  }
}

/// Shows the files waiting to be sent above the composer.
class _ComposerWithDrafts extends ConsumerWidget {
  const _ComposerWithDrafts({required this.chatId, required this.composer});

  final String chatId;
  final Widget composer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(draftAttachmentsProvider(chatId));
    final p = context.palette;
    if (draft.isEmpty) return composer;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final file in draft)
                Container(
                  padding: const EdgeInsets.fromLTRB(8, 5, 4, 5),
                  decoration: BoxDecoration(
                    color: p.surfaceSunken,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: p.hairline),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        file.isImage
                            ? Icons.image_outlined
                            : Icons.description_outlined,
                        size: 13,
                        color: p.inkSecondary,
                      ),
                      const SizedBox(width: 5),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 120),
                        child: Text(
                          file.fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: p.ink),
                        ),
                      ),
                      Pressable(
                        onTap: () => ref
                            .read(draftAttachmentsProvider(chatId).notifier)
                            .remove(file),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            Icons.close_rounded,
                            size: 13,
                            color: p.inkTertiary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        composer,
      ],
    );
  }
}
