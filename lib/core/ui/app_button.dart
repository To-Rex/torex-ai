import 'package:flutter/material.dart';

import '../theme/dimensions.dart';
import '../theme/palette.dart';

enum ButtonVariant { primary, secondary, ghost, danger }

enum ButtonSize { small, medium, large }

/// A single button component covering every variant used in the app, so focus
/// states, radii and typography stay consistent.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = ButtonVariant.primary,
    this.size = ButtonSize.medium,
    this.icon,
    this.trailing,
    this.expand = true,
    this.loading = false,
    this.enabled = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final ButtonVariant variant;
  final ButtonSize size;
  final IconData? icon;
  final Widget? trailing;
  final bool expand;
  final bool loading;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final height = switch (size) {
      ButtonSize.small => 40.0,
      ButtonSize.medium => 50.0,
      ButtonSize.large => 56.0,
    };
    final fontSize = switch (size) {
      ButtonSize.small => 13.5,
      ButtonSize.medium => 15.0,
      ButtonSize.large => 16.0,
    };

    final (bg, fg, border) = switch (variant) {
      ButtonVariant.primary => (p.ink, p.background, null),
      ButtonVariant.secondary => (p.surface, p.ink, p.hairlineStrong),
      ButtonVariant.ghost => (Colors.transparent, p.inkSecondary, null),
      ButtonVariant.danger => (
        p.danger.withValues(alpha: 0.10),
        p.danger,
        p.danger.withValues(alpha: 0.28),
      ),
    };

    final active = enabled && onPressed != null && !loading;

    return Opacity(
      opacity: active ? 1 : 0.45,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(Radii.md),
        child: InkWell(
          onTap: active ? onPressed : null,
          borderRadius: BorderRadius.circular(Radii.md),
          child: Container(
            height: height,
            width: expand ? double.infinity : null,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Radii.md),
              border: border == null ? null : Border.all(color: border),
            ),
            child: Row(
              mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (loading)
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                  )
                else if (icon != null)
                  Icon(icon, size: 18, color: fg),
                if (loading || icon != null) const SizedBox(width: 9),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: fontSize,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.1,
                      color: fg,
                    ),
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  trailing!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
