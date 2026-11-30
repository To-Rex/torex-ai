import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/l10n/app_localizations.dart';
import '../../../core/localization/l10n_ext.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/dimensions.dart';
import '../../../core/theme/palette.dart';
import '../../../core/ui/pressable.dart';
import '../domain/app_settings.dart';

/// Quick theme switcher, reachable from the drawer and settings.
class AppearanceSheet extends ConsumerWidget {
  const AppearanceSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => const AppearanceSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final p = context.palette;
    final settings = ref.watch(appSettingsProvider);

    return Container(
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
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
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
                l10n.appearance,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  for (final mode in AppThemeMode.values)
                    Expanded(
                      child: _ThemeTile(
                        mode: mode,
                        selected: settings.themeMode == mode,
                        onTap: () => ref
                            .read(appSettingsProvider.notifier)
                            .setThemeMode(mode),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 22),
              Text(
                l10n.accentColor,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: p.inkSecondary,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (final accent in AppAccent.values)
                    Pressable(
                      onTap: () => ref
                          .read(appSettingsProvider.notifier)
                          .setAccent(accent),
                      scale: 0.9,
                      child: Container(
                        width: 38,
                        height: 38,
                        margin: const EdgeInsets.only(right: 12),
                        decoration: BoxDecoration(
                          color: p.isLight ? accent.seed : accent.bright,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: settings.accent == accent
                                ? p.ink
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                        child: settings.accent == accent
                            ? Icon(
                                Icons.check_rounded,
                                size: 17,
                                color: p.isLight
                                    ? Colors.white
                                    : Colors.black87,
                              )
                            : null,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemeTile extends StatelessWidget {
  const _ThemeTile({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final AppThemeMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final preview = switch (mode) {
      AppThemeMode.light => Palette.light(AppAccent.saffron),
      AppThemeMode.dark => Palette.dark(AppAccent.saffron),
      AppThemeMode.night => Palette.night(AppAccent.saffron),
      AppThemeMode.system => p,
    };

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Pressable(
        onTap: onTap,
        scale: 0.95,
        child: Column(
          children: [
            AnimatedContainer(
              duration: Motion.base,
              height: 66,
              decoration: BoxDecoration(
                color: preview.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: selected ? p.accent : p.hairline,
                  width: selected ? 1.6 : 0.8,
                ),
              ),
              padding: const EdgeInsets.all(9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 26,
                    height: 4,
                    decoration: BoxDecoration(
                      color: preview.ink.withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Container(
                    width: 40,
                    height: 3,
                    decoration: BoxDecoration(
                      color: preview.ink.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    height: 12,
                    decoration: BoxDecoration(
                      color: preview.accent.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _label(l10n, mode),
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? p.ink : p.inkTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _label(AppLocalizations l10n, AppThemeMode mode) => switch (mode) {
    AppThemeMode.light => l10n.themeLight,
    AppThemeMode.dark => l10n.themeDark,
    AppThemeMode.night => l10n.themeNight,
    AppThemeMode.system => l10n.themeSystem,
  };
}
