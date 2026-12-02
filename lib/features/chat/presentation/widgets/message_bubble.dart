import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/localization/l10n_ext.dart';
import '../../../../core/theme/dimensions.dart';
import '../../../../core/theme/palette.dart';
import '../../../../core/theme/typography.dart';
import '../../../../core/ui/markdown_view.dart';
import '../../../../core/ui/pressable.dart';
import '../../../../core/ui/reasoning_block.dart';
import '../../../attachments/presentation/message_attachments.dart';
import '../../../cost/domain/cost_models.dart';
import '../../../speech/presentation/speech_widgets.dart';
import '../../../web_search/presentation/message_sources.dart';
import '../../domain/chat_models.dart';
import '../chat_providers.dart';

/// A single message in the timeline. User turns are compact tinted bubbles;
/// assistant turns are typographic blocks with hover actions.
class MessageBubble extends ConsumerWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.isLast,
    this.showTimestamp = false,
    this.onEdit,
    this.onRegenerate,
    this.onRetry,
    this.onNextVariant,
    this.onNewVariant,
    this.onReport,
  });

  final ChatMessageEntity message;
  final bool isLast;
  final bool showTimestamp;
  final VoidCallback? onEdit;
  final VoidCallback? onRegenerate;
  final VoidCallback? onRetry;
  final VoidCallback? onNextVariant;
  final VoidCallback? onNewVariant;
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final l10n = context.l10n;
    if (message.isUser) {
      return _UserBubble(
        message: message,
        showTimestamp: showTimestamp,
        onEdit: onEdit,
      );
    }

    final isStreaming = message.isStreaming;
    final runtime = isStreaming
        ? ref.watch(chatRuntimeProvider(message.chatId))
        : null;
    final streamingContent = runtime?.streamingContent;
    final content = (streamingContent?.isNotEmpty ?? false)
        ? streamingContent!
        : message.content;

    // Reasoning streams before the answer; once the turn is stored the trace
    // comes from the database so it survives a restart.
    final liveReasoning = runtime?.streamingReasoning ?? '';
    final reasoning = liveReasoning.isNotEmpty
        ? liveReasoning
        : (message.reasoningContent ?? '');
    final showReasoning = reasoning.trim().isNotEmpty;
    final isThinking = isStreaming && content.isEmpty && showReasoning;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _AssistantAvatar(),
              const SizedBox(width: 9),
              Text(
                l10n.assistantLabel,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: p.ink,
                  letterSpacing: -0.1,
                ),
              ),
              if (message.modelId != null) ...[
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    message.modelId!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.mono,
                      fontSize: 10.5,
                      color: p.inkTertiary,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          if (showReasoning)
            ReasoningBlock(
              text: reasoning,
              isStreaming: isStreaming && content.isEmpty,
              tokenCount: message.reasoningTokens,
              // Collapse as soon as the answer starts arriving so the two
              // streams do not fight for attention.
              initiallyExpanded: false,
            ),
          if (content.isEmpty && isStreaming && !isThinking)
            const _ThinkingIndicator()
          else if (content.isNotEmpty)
            MarkdownView(data: content, isStreaming: isStreaming),
          if (isStreaming && content.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: _Caret(color: p.accent),
            ),
          if (message.isFailed) _FailureNotice(message: message, onRetry: onRetry),
          if (message.state == MessageState.stopped && !isStreaming)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.stop_circle_outlined,
                    size: 13,
                    color: p.inkTertiary,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    l10n.responseStopped,
                    style: TextStyle(fontSize: 12, color: p.inkTertiary),
                  ),
                ],
              ),
            ),
          if (!isStreaming) MessageSources(messageId: message.id),
          if (!isStreaming && content.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _AssistantActions(
                messageId: message.id,
                content: content,
                bookmarked: message.bookmarked,
                showRegenerate: isLast && onRegenerate != null,
                onRegenerate: onRegenerate,
                timestamp: showTimestamp ? message.createdAt : null,
                tokenCount: message.tokenCount,
                providerId: message.providerId,
                modelId: message.modelId,
                promptTokens: message.promptTokens,
                completionTokens: message.completionTokens,
                variantIndex: message.variantIndex,
                variantTotal: message.variantTotal,
                hasVariants: message.variantGroupId != null,
                onNextVariant: onNextVariant,
                onNewVariant: isLast ? onNewVariant : null,
                onReport: onReport,
              ),
            ),
        ],
      ),
    );
  }
}

class _AssistantAvatar extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: p.accent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(
        Icons.auto_awesome_rounded,
        size: 13,
        color: p.accentContrast,
      ),
    );
  }
}

class _UserBubble extends StatelessWidget {
  const _UserBubble({
    required this.message,
    required this.showTimestamp,
    this.onEdit,
  });

  final ChatMessageEntity message;
  final bool showTimestamp;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(48, 14, 20, 4),
        child: Pressable(
          onLongPress: onEdit,
          onTap: null,
          haptic: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              MessageAttachments(
                messageId: message.id,
                alignEnd: true,
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 11, 16, 12),
                decoration: BoxDecoration(
                  color: p.userBubble,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(20),
                    topRight: Radius.circular(20),
                    bottomLeft: Radius.circular(20),
                    bottomRight: Radius.circular(6),
                  ),
                  border: Border.all(
                    color: p.accent.withValues(alpha: p.isLight ? 0.12 : 0.18),
                  ),
                ),
                child: Text(
                  message.content.trim().isEmpty
                      ? context.l10n.attachmentOnlyPrompt
                      : message.content,
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.5,
                    color: message.content.trim().isEmpty
                        ? p.inkTertiary
                        : p.userBubbleInk,
                    fontStyle: message.content.trim().isEmpty
                        ? FontStyle.italic
                        : null,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
              if (showTimestamp)
                Padding(
                  padding: const EdgeInsets.only(top: 5, right: 4),
                  child: Text(
                    _formatTime(context, message.createdAt),
                    style: TextStyle(fontSize: 10.5, color: p.inkTertiary),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AssistantActions extends ConsumerWidget {
  const _AssistantActions({
    required this.messageId,
    required this.content,
    required this.bookmarked,
    required this.showRegenerate,
    this.onRegenerate,
    this.timestamp,
    this.tokenCount,
    this.providerId,
    this.modelId,
    this.promptTokens,
    this.completionTokens,
    this.variantIndex = 0,
    this.variantTotal = 1,
    this.hasVariants = false,
    this.onNextVariant,
    this.onNewVariant,
    this.onReport,
  });

  final String messageId;
  final String content;
  final bool bookmarked;
  final bool showRegenerate;
  final VoidCallback? onRegenerate;
  final DateTime? timestamp;
  final int? tokenCount;
  final String? providerId;
  final String? modelId;
  final int? promptTokens;
  final int? completionTokens;
  final int variantIndex;
  final int variantTotal;
  final bool hasVariants;
  final VoidCallback? onNextVariant;
  final VoidCallback? onNewVariant;
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final l10n = context.l10n;
    return Row(
      children: [
        _ActionIcon(
          icon: Icons.copy_rounded,
          tooltip: l10n.copyResponse,
          onTap: () {
            Clipboard.setData(ClipboardData(text: content));
            context.showNotice(l10n.responseCopied);
          },
        ),
        SpeakButton(messageId: messageId, text: content, compact: true),
        _ActionIcon(
          icon: bookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
          tooltip: bookmarked ? l10n.bookmarkRemove : l10n.bookmarkAdd,
          onTap: () async {
            await ref.read(chatRepositoryProvider).setBookmarked(
              messageId,
              !bookmarked,
            );
            if (context.mounted) {
              context.showNotice(
                bookmarked ? l10n.bookmarkRemoved : l10n.bookmarkAdded,
              );
            }
          },
        ),
        if (showRegenerate)
          _ActionIcon(
            icon: Icons.refresh_rounded,
            tooltip: l10n.regenerateResponse,
            onTap: onRegenerate,
          ),
        if (onNewVariant != null)
          _ActionIcon(
            icon: Icons.call_split_rounded,
            tooltip: l10n.variantGenerate,
            onTap: onNewVariant,
          ),
        if (onReport != null)
          _ActionIcon(
            icon: Icons.flag_outlined,
            tooltip: l10n.reportAnswer,
            onTap: onReport,
          ),
        if (hasVariants)
          Padding(
            padding: const EdgeInsets.only(left: 2, right: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Pressable(
                  onTap: onNextVariant,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 3,
                    ),
                    child: Icon(
                      Icons.chevron_left_rounded,
                      size: 16,
                      color: p.inkTertiary,
                    ),
                  ),
                ),
                Text(
                  l10n.variantOf(variantIndex + 1, variantTotal),
                  style: TextStyle(
                    fontFamily: AppTypography.mono,
                    fontSize: 10,
                    color: p.inkTertiary,
                  ),
                ),
                Pressable(
                  onTap: onNextVariant,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 3,
                    ),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: p.inkTertiary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const Spacer(),
        if (timestamp != null)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Text(
              _formatTime(context, timestamp!),
              style: TextStyle(fontSize: 10.5, color: p.inkTertiary),
            ),
          ),
        if (tokenCount != null && tokenCount! > 0)
          _TurnCost(
            providerId: providerId,
            modelId: modelId,
            promptTokens: promptTokens,
            completionTokens: completionTokens ?? tokenCount,
          ),
      ],
    );
  }
}

class _ActionIcon extends StatelessWidget {
  const _ActionIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: tooltip,
      child: Pressable(
        onTap: onTap,
        scale: 0.88,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 4, 10, 4),
          child: Icon(icon, size: 15.5, color: p.inkTertiary),
        ),
      ),
    );
  }
}

/// What this answer cost, when the model has a price; token count otherwise.
///
/// A reader choosing between a cheap and an expensive model should see the
/// difference at the place they are reading, not only in a settings screen.
class _TurnCost extends ConsumerWidget {
  const _TurnCost({
    required this.providerId,
    required this.modelId,
    required this.promptTokens,
    required this.completionTokens,
  });

  final String? providerId;
  final String? modelId;
  final int? promptTokens;
  final int? completionTokens;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final l10n = context.l10n;

    final pricing = providerId == null || modelId == null
        ? null
        : ref
              .watch(providerPricingProvider)
              .value?[pricingKey(providerId!, modelId!)];

    if (pricing == null) {
      final tokens = completionTokens ?? 0;
      if (tokens <= 0) return const SizedBox.shrink();
      return Text(
        l10n.tokensUsed(tokens),
        style: TextStyle(fontSize: 10.5, color: p.inkTertiary),
      );
    }

    final cost = pricing.costOf(
      promptTokens: promptTokens ?? 0,
      completionTokens: completionTokens ?? 0,
    );

    return Tooltip(
      message: l10n.costTurn,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: p.surfaceSunken,
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(
          formatUsd(cost),
          style: TextStyle(
            fontFamily: AppTypography.mono,
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: p.inkSecondary,
          ),
        ),
      ),
    );
  }
}

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    return Row(
      children: [
        AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            return Row(
              children: List.generate(3, (i) {
                final phase = (_controller.value + i * 0.16) % 1;
                final scale = 0.7 + 0.5 * (1 - (phase * 2 - 1).abs());
                return Container(
                  margin: const EdgeInsets.only(right: 4),
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: p.inkTertiary.withValues(alpha: scale),
                    shape: BoxShape.circle,
                  ),
                );
              }),
            );
          },
        ),
        const SizedBox(width: 6),
        Text(
          l10n.thinking,
          style: TextStyle(fontSize: 13, color: p.inkTertiary),
        ),
      ],
    );
  }
}

class _Caret extends StatefulWidget {
  const _Caret({required this.color});
  final Color color;

  @override
  State<_Caret> createState() => _CaretState();
}

class _CaretState extends State<_Caret> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _controller,
      child: Container(width: 2.5, height: 15, color: widget.color),
    );
  }
}

class _FailureNotice extends StatelessWidget {
  const _FailureNotice({required this.message, this.onRetry});

  final ChatMessageEntity message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    final label = switch (message.errorKind) {
      'network' => l10n.errorNetwork,
      'timeout' => l10n.errorTimeout,
      'unauthorized' => l10n.errorUnauthorized,
      'forbidden' => l10n.errorForbidden,
      'rateLimited' => l10n.errorRateLimit,
      'noApiKey' => l10n.errorNoApiKey,
      'providerDisabled' => l10n.errorProviderDisabled,
      'noModels' => l10n.errorNoModels,
      'modelNotFound' => l10n.errorModelNotFound,
      'cancelled' => l10n.responseStopped,
      _ => l10n.somethingWentWrong,
    };
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: p.danger.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(Radii.sm),
        border: Border.all(color: p.danger.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 16, color: p.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: p.danger, height: 1.4),
            ),
          ),
          if (onRetry != null)
            Pressable(
              onTap: onRetry ?? () {},
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                child: Text(
                  l10n.retry,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: p.danger,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

String _formatTime(BuildContext context, DateTime time) {
  final local = time.toLocal();
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}
