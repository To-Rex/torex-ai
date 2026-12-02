import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/l10n_ext.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/dimensions.dart';
import '../../../core/theme/palette.dart';
import '../../../core/theme/typography.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/pressable.dart';
import '../../../core/ui/responsive.dart';
import '../domain/style_profile.dart';
import 'style_providers.dart';

/// Everything the app has inferred, shown so it can be judged and erased.
///
/// The screen exists because an inference the reader cannot see is an inference
/// they cannot correct. Each trait shows the measurement behind it, the guide is
/// editable, and the switch deletes rather than merely pausing.
class StyleProfileScreen extends ConsumerStatefulWidget {
  const StyleProfileScreen({super.key});

  @override
  ConsumerState<StyleProfileScreen> createState() => _StyleProfileScreenState();
}

class _StyleProfileScreenState extends ConsumerState<StyleProfileScreen> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final settings = ref.watch(appSettingsProvider);
    final profile = ref.watch(styleControllerProvider);
    final learning = settings.styleLearning;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(l10n.styleTitle),
      ),
      body: ResponsiveBody(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            _Hero(enabled: learning, profile: profile),
            const SizedBox(height: 16),
            _SwitchCard(
              enabled: learning,
              busy: _busy,
              onChanged: _toggle,
            ),
            if (learning) ...[
              if (profile.isEmpty) ...[
                const SizedBox(height: 14),
                _Empty(profile: profile),
              ] else ...[
                const SizedBox(height: 20),
                _SectionLabel(text: l10n.styleLearned),
                const SizedBox(height: 10),
                for (final trait in profile.traits)
                  _TraitCard(trait: trait),
                if (profile.topics.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _SectionLabel(text: l10n.styleTopics),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final topic in profile.topics)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: p.surfaceSunken,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: p.hairline),
                          ),
                          child: Text(
                            topic,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: p.inkSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 20),
                _SectionLabel(text: l10n.styleGuide),
                const SizedBox(height: 8),
                _GuideCard(
                  guide: profile.guide,
                  onEdit: () => _editGuide(profile.guide),
                ),
                const SizedBox(height: 20),
                _Actions(
                  busy: _busy,
                  onRefresh: _refresh,
                  onErase: _erase,
                ),
              ],
            ],
            const SizedBox(height: 20),
            _PrivacyNote(),
          ],
        ),
      ),
    );
  }

  Future<void> _toggle(bool value) async {
    final l10n = context.l10n;
    if (!value) {
      // Turning it off deletes: a switch that only pauses would leave the
      // inference on disk after the reader asked it to stop.
      final ok = await confirmAction(
        context,
        title: l10n.styleTurnOffTitle,
        message: l10n.styleTurnOffBody,
        confirmLabel: l10n.styleTurnOff,
        cancelLabel: l10n.cancel,
      );
      if (!ok) return;
    }

    setState(() => _busy = true);
    try {
      if (value) {
        await ref.read(styleControllerProvider.notifier).enable();
      } else {
        await ref.read(styleControllerProvider.notifier).disableAndErase();
      }
      if (mounted) {
        context.showNotice(value ? l10n.styleEnabled : l10n.styleErased);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refresh() async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      final profile = await ref
          .read(styleControllerProvider.notifier)
          .refresh(force: true);
      if (!mounted) return;
      context.showNotice(
        profile == null ? l10n.styleNotEnough : l10n.styleUpdated,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _erase() async {
    final l10n = context.l10n;
    final ok = await confirmAction(
      context,
      title: l10n.styleEraseTitle,
      message: l10n.styleEraseBody,
      confirmLabel: l10n.styleErase,
      cancelLabel: l10n.cancel,
    );
    if (!ok) return;

    setState(() => _busy = true);
    try {
      await ref.read(styleControllerProvider.notifier).disableAndErase();
      if (mounted) context.showNotice(l10n.styleErased);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editGuide(String current) async {
    final l10n = context.l10n;
    final controller = TextEditingController(text: current);
    final saved = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.styleGuide),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 5,
          maxLines: 12,
          style: const TextStyle(fontSize: 13, height: 1.5),
          decoration: InputDecoration(hintText: l10n.styleGuideHint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    controller.dispose();
    if (saved == null) return;
    await ref.read(styleControllerProvider.notifier).saveGuide(saved);
    if (mounted) context.showNotice(l10n.saved);
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.enabled, required this.profile});

  final bool enabled;
  final StyleProfile profile;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        color: p.ink,
        borderRadius: BorderRadius.circular(Radii.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_awesome_rounded,
                size: 15,
                color: p.background.withValues(alpha: 0.7),
              ),
              const SizedBox(width: 7),
              Text(
                l10n.styleTitle,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: p.background.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            !enabled
                ? l10n.styleOffHeadline
                : profile.isEmpty
                ? l10n.styleWaitingHeadline
                : l10n.styleActiveHeadline,
            style: TextStyle(
              fontFamily: AppTypography.display,
              fontSize: 26,
              height: 1.15,
              color: p.background,
            ),
          ),
          if (enabled && profile.sampleSize > 0) ...[
            const SizedBox(height: 8),
            Text(
              profile.isProvisional
                  ? l10n.styleSampleProvisional(profile.sampleSize)
                  : l10n.styleSample(profile.sampleSize),
              style: TextStyle(
                fontSize: 11.5,
                color: p.background.withValues(alpha: 0.55),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SwitchCard extends StatelessWidget {
  const _SwitchCard({
    required this.enabled,
    required this.busy,
    required this.onChanged,
  });

  final bool enabled;
  final bool busy;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: p.hairline),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.styleLearning,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.styleLearningHint,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.45,
                    color: p.inkTertiary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (busy)
            const Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            Switch(value: enabled, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _TraitCard extends StatelessWidget {
  const _TraitCard({required this.trait});

  final StyleTrait trait;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(Radii.sm),
        border: Border.all(color: p.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            trait.label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              height: 1.35,
              color: p.ink,
            ),
          ),
          if (trait.evidence.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              trait.evidence,
              style: TextStyle(
                fontFamily: AppTypography.mono,
                fontSize: 10.5,
                color: p.inkTertiary,
              ),
            ),
          ],
          const SizedBox(height: 8),
          // Confidence is shown as a bar, not a percentage: a number would imply
          // a precision this measurement does not have.
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: trait.confidence.clamp(0.0, 1.0),
              minHeight: 3,
              backgroundColor: p.hairline,
              valueColor: AlwaysStoppedAnimation(
                p.accent.withValues(alpha: 0.55),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GuideCard extends StatelessWidget {
  const _GuideCard({required this.guide, required this.onEdit});

  final String guide;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
      decoration: BoxDecoration(
        color: p.surfaceSunken,
        borderRadius: BorderRadius.circular(Radii.sm),
        border: Border.all(color: p.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            guide,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.6,
              color: p.inkSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Pressable(
            onTap: onEdit,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.edit_outlined, size: 13, color: p.accent),
                  const SizedBox(width: 5),
                  Text(
                    l10n.styleGuideEdit,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: p.accent,
                    ),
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

class _Actions extends StatelessWidget {
  const _Actions({
    required this.busy,
    required this.onRefresh,
    required this.onErase,
  });

  final bool busy;
  final VoidCallback onRefresh;
  final VoidCallback onErase;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        Expanded(
          child: _OutlineButton(
            icon: Icons.refresh_rounded,
            label: l10n.styleRefresh,
            onTap: busy ? null : onRefresh,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _OutlineButton(
            icon: Icons.delete_outline_rounded,
            label: l10n.styleErase,
            danger: true,
            onTap: busy ? null : onErase,
          ),
        ),
      ],
    );
  }
}

class _OutlineButton extends StatelessWidget {
  const _OutlineButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = danger ? p.danger : p.inkSecondary;
    return Pressable(
      onTap: onTap,
      scale: 0.98,
      child: Opacity(
        opacity: onTap == null ? 0.5 : 1,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.sm),
            border: Border.all(color: p.hairline),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.profile});

  final StyleProfile profile;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: p.hairline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.hourglass_empty_rounded, size: 16, color: p.inkTertiary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              profile.sampleSize == 0
                  ? l10n.styleNoData
                  : l10n.styleNotEnoughHint(profile.sampleSize),
              style: TextStyle(
                fontSize: 12.5,
                height: 1.55,
                color: p.inkSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.7,
        color: p.inkTertiary,
      ),
    );
  }
}

class _PrivacyNote extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.lock_outline_rounded, size: 13, color: p.inkTertiary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            l10n.stylePrivacyNote,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.55,
              color: p.inkTertiary,
            ),
          ),
        ),
      ],
    );
  }
}
