import 'package:flutter/material.dart';

import '../localization/l10n_ext.dart';
import '../theme/dimensions.dart';
import '../theme/palette.dart';
import '../theme/typography.dart';
import 'pressable.dart';

/// Collapsible chain-of-thought block for reasoning models.
///
/// The trace streams in live, stays collapsed while the answer is being written
/// so it never competes with the final text, and can be inspected afterwards.
class ReasoningBlock extends StatefulWidget {
  const ReasoningBlock({
    super.key,
    required this.text,
    this.isStreaming = false,
    this.tokenCount,
    this.initiallyExpanded = false,
  });

  final String text;
  final bool isStreaming;
  final int? tokenCount;
  final bool initiallyExpanded;

  @override
  State<ReasoningBlock> createState() => _ReasoningBlockState();
}

class _ReasoningBlockState extends State<ReasoningBlock> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    if (widget.text.trim().isEmpty && !widget.isStreaming) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.surfaceSunken,
          borderRadius: BorderRadius.circular(Radii.sm),
          border: Border.all(color: p.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Pressable(
              onTap: () => setState(() => _expanded = !_expanded),
              scale: 0.995,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                child: Row(
                  children: [
                    _ThinkingGlyph(active: widget.isStreaming),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        widget.isStreaming
                            ? l10n.reasoningThinking
                            : l10n.reasoningLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.1,
                          color: p.inkSecondary,
                        ),
                      ),
                    ),
                    if (widget.tokenCount != null && widget.tokenCount! > 0)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Text(
                          l10n.reasoningTokens(widget.tokenCount!),
                          style: TextStyle(
                            fontFamily: AppTypography.mono,
                            fontSize: 10,
                            color: p.inkTertiary,
                          ),
                        ),
                      ),
                    AnimatedRotation(
                      turns: _expanded ? 0.5 : 0,
                      duration: Motion.base,
                      child: Icon(
                        Icons.expand_more_rounded,
                        size: 18,
                        color: p.inkTertiary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Built only when open: a collapsed trace must not be reachable by
            // screen readers, text selection or widget finders.
            AnimatedSize(
              duration: Motion.base,
              curve: Motion.standard,
              alignment: Alignment.topCenter,
              child: _expanded
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(13, 0, 13, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(height: 0.8, color: p.hairline),
                          const SizedBox(height: 10),
                          SelectableText(
                            widget.text.trim(),
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.55,
                              color: p.inkSecondary,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}

/// A small pulsing dot that communicates "the model is thinking".
class _ThinkingGlyph extends StatefulWidget {
  const _ThinkingGlyph({required this.active});

  final bool active;

  @override
  State<_ThinkingGlyph> createState() => _ThinkingGlyphState();
}

class _ThinkingGlyphState extends State<_ThinkingGlyph>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _ThinkingGlyph old) {
    super.didUpdateWidget(old);
    if (widget.active && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.active && _controller.isAnimating) {
      _controller
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      width: 14,
      height: 14,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = widget.active ? 0.55 + 0.45 * _controller.value : 1.0;
          return Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: p.accent.withValues(alpha: 0.18 * t),
                ),
              ),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: p.accent.withValues(alpha: 0.85 * t),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
