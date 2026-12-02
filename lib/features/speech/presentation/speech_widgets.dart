import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/l10n_ext.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/dimensions.dart';
import '../../../core/theme/palette.dart';
import '../../../core/ui/pressable.dart';
import 'speech_providers.dart';

/// The play/stop control that sits beside a saved answer.
///
/// It is deliberately quiet when idle -- an outline glyph among the other
/// message actions -- and unmistakable when speaking: filled, accent-tinted, and
/// with a progress ring so the reader can see how much is left.
class SpeakButton extends ConsumerWidget {
  const SpeakButton({
    super.key,
    required this.messageId,
    required this.text,
    this.compact = false,
  });

  final String messageId;
  final String text;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(speechControllerProvider);
    final active = session.belongsTo(messageId);
    final p = context.palette;
    final l10n = context.l10n;

    final tooltip = switch (session.state) {
      _ when active && session.isPaused => l10n.speechResume,
      _ when active => l10n.speechPause,
      _ => l10n.speechPlay,
    };

    return Tooltip(
      message: tooltip,
      child: Pressable(
        scale: 0.88,
        onTap: () async {
          final settings = ref.read(appSettingsProvider);
          await ref
              .read(speechControllerProvider.notifier)
              .toggle(
                messageId: messageId,
                text: text,
                languageCode: settings.languageCode,
                rate: settings.speechRate,
              );
        },
        child: Padding(
          padding: EdgeInsets.fromLTRB(0, compact ? 2 : 4, 10, compact ? 2 : 4),
          child: SizedBox(
            width: 18,
            height: 18,
            child: active
                ? _ActiveGlyph(session: session, palette: p)
                : Icon(
                    Icons.volume_up_outlined,
                    size: 15.5,
                    color: p.inkTertiary,
                  ),
          ),
        ),
      ),
    );
  }
}

/// Filled circle with a progress arc around it while speech is active.
class _ActiveGlyph extends StatefulWidget {
  const _ActiveGlyph({required this.session, required this.palette});

  final SpeechSession session;
  final Palette palette;

  @override
  State<_ActiveGlyph> createState() => _ActiveGlyphState();
}

class _ActiveGlyphState extends State<_ActiveGlyph>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void initState() {
    super.initState();
    if (widget.session.isPlaying) _pulse.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(_ActiveGlyph old) {
    super.didUpdateWidget(old);
    // Only breathe while actually speaking; a paused answer stays still.
    if (widget.session.isPlaying && !_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    } else if (!widget.session.isPlaying && _pulse.isAnimating) {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final session = widget.session;
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final glow = 0.25 + 0.2 * _pulse.value;
        return Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                value: session.progress,
                strokeWidth: 1.8,
                backgroundColor: p.hairline,
                valueColor: AlwaysStoppedAnimation(p.accent),
              ),
            ),
            Icon(
              session.isPaused
                  ? Icons.play_arrow_rounded
                  : Icons.stop_rounded,
              size: 10,
              color: p.accent,
            ),
            IgnorePointer(
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: p.accent.withValues(alpha: glow * 0.35),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The floating bar shown while an answer is being read.
///
/// It carries the controls a reader needs mid-sentence -- pause, seek, skip,
/// speed -- without covering the text they are following.
class ReadingBar extends ConsumerWidget {
  const ReadingBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(speechControllerProvider);
    final p = context.palette;
    final l10n = context.l10n;
    if (!session.isActive) return const SizedBox.shrink();

    final controller = ref.read(speechControllerProvider.notifier);

    return AnimatedSlide(
      offset: Offset.zero,
      duration: Motion.base,
      curve: Motion.enter,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        decoration: BoxDecoration(
          color: p.surfaceElevated,
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(color: p.hairline, width: 0.8),
          boxShadow: [
            BoxShadow(
              color: p.glow,
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            _IconTap(
              icon: Icons.skip_previous_rounded,
              tooltip: l10n.speechPrevious,
              onTap: () => controller.skipChunk(forward: false),
            ),
            const SizedBox(width: 2),
            _PrimaryTap(
              playing: session.isPlaying,
              onTap: () {
                if (session.isPlaying) {
                  controller.pause();
                } else {
                  controller.resume();
                }
              },
            ),
            const SizedBox(width: 2),
            _IconTap(
              icon: Icons.skip_next_rounded,
              tooltip: l10n.speechNext,
              onTap: () => controller.skipChunk(forward: true),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    session.isPaused ? l10n.speechPaused : l10n.speechReading,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: p.ink,
                    ),
                  ),
                  const SizedBox(height: 5),
                  _SeekBar(session: session, onSeek: controller.seek),
                ],
              ),
            ),
            const SizedBox(width: 6),
            _RateMenu(rate: controller.rate, onPick: controller.setRate),
            _IconTap(
              icon: Icons.close_rounded,
              tooltip: l10n.speechStop,
              onTap: controller.stop,
            ),
          ],
        ),
      ),
    );
  }
}

class _SeekBar extends StatelessWidget {
  const _SeekBar({required this.session, required this.onSeek});

  final SpeechSession session;
  final Future<void> Function(double) onSeek;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, constraints) {
        void seekTo(Offset position) {
          final width = constraints.maxWidth;
          if (width <= 0) return;
          onSeek((position.dx / width).clamp(0.0, 1.0));
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => seekTo(d.localPosition),
          onHorizontalDragUpdate: (d) => seekTo(d.localPosition),
          child: SizedBox(
            height: 14,
            child: Center(
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Container(
                    height: 3,
                    decoration: BoxDecoration(
                      color: p.hairline,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  FractionallySizedBox(
                    widthFactor: session.progress.clamp(0.0, 1.0),
                    child: Container(
                      height: 3,
                      decoration: BoxDecoration(
                        color: p.accent,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PrimaryTap extends StatelessWidget {
  const _PrimaryTap({required this.playing, required this.onTap});

  final bool playing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      scale: 0.9,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: p.accent,
          shape: BoxShape.circle,
        ),
        child: Icon(
          playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
          size: 19,
          color: p.accentContrast,
        ),
      ),
    );
  }
}

class _IconTap extends StatelessWidget {
  const _IconTap({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: tooltip,
      child: Pressable(
        onTap: onTap,
        scale: 0.88,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icon, size: 17, color: p.inkSecondary),
        ),
      ),
    );
  }
}

/// Speed control, cycling through the values people actually use.
class _RateMenu extends StatelessWidget {
  const _RateMenu({required this.rate, required this.onPick});

  final double rate;
  final Future<void> Function(double) onPick;

  static const _options = [0.35, 0.5, 0.65, 0.8];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return PopupMenuButton<double>(
      tooltip: context.l10n.speechSpeed,
      initialValue: rate,
      onSelected: onPick,
      color: p.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.sm),
        side: BorderSide(color: p.hairline),
      ),
      itemBuilder: (context) => [
        for (final option in _options)
          PopupMenuItem<double>(
            value: option,
            height: 40,
            child: Row(
              children: [
                Text(
                  '${(option * 2).toStringAsFixed(1)}×',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: option == rate
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: option == rate ? p.accent : p.ink,
                  ),
                ),
              ],
            ),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Text(
          '${(rate * 2).toStringAsFixed(1)}×',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: p.inkSecondary,
          ),
        ),
      ),
    );
  }
}
