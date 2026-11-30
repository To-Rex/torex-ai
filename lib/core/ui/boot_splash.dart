import 'package:flutter/material.dart';

import '../localization/l10n_ext.dart';
import '../theme/palette.dart';
import '../theme/typography.dart';
import 'surfaces.dart';

/// Shown while local storage hydrates. Rendered inside the real MaterialApp so
/// the palette extension and localization are available.
class BootSplash extends StatelessWidget {
  const BootSplash({super.key, this.slow = false});

  /// When bootstrap takes unusually long, show a reassuring hint.
  final bool slow;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      backgroundColor: p.background,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandMark(size: 54),
            const SizedBox(height: 18),
            Text(
              'Torex AI',
              style: TextStyle(
                fontFamily: AppTypography.display,
                fontSize: 28,
                letterSpacing: -0.4,
                color: p.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              context.l10n.appTagline,
              style: TextStyle(fontSize: 12.5, color: p.inkTertiary),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: 72,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  minHeight: 2,
                  backgroundColor: p.hairline,
                  color: p.accent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Recovery screen if storage cannot be opened at all.
class BootError extends StatelessWidget {
  const BootError({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: p.background,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.warning_amber_rounded, size: 32, color: p.warning),
              const SizedBox(height: 14),
              Text(
                l10n.somethingWentWrong,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 18),
              FilledButton(onPressed: onRetry, child: Text(l10n.retry)),
            ],
          ),
        ),
      ),
    );
  }
}
