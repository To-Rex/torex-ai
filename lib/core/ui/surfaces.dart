import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/dimensions.dart';
import '../theme/palette.dart';

export 'app_icon.dart' show BrandMark, AppIconMark, IconPainter;

/// A very restrained radial "aurora" wash used behind top-level screens.
/// Brightness stays low so text contrast is never affected.
class AuroraBackground extends StatelessWidget {
  const AuroraBackground({
    super.key,
    required this.child,
    this.intensity = 1,
    this.alignment = Alignment.topCenter,
  });

  final Widget child;
  final double intensity;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(color: p.background),
          ),
        ),
        Positioned(
          top: -180,
          left: 0,
          right: 0,
          height: 520,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: alignment,
                  radius: 0.9,
                  colors: [
                    p.glow.withValues(alpha: p.glow.a * intensity),
                    p.glow.withValues(alpha: 0),
                  ],
                  stops: const [0, 1],
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(child: child),
      ],
    );
  }
}

/// Frosted glass container used by floating chrome (nav bar, sheets, headers).
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(Radii.xxl)),
    this.blur = 24,
    this.padding,
    this.border = true,
    this.color,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final double blur;
  final EdgeInsetsGeometry? padding;
  final bool border;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final base = color ?? p.surface.withValues(alpha: p.isLight ? 0.82 : 0.72);
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: base,
            borderRadius: borderRadius,
            border: border ? Border.all(color: p.hairline, width: 0.8) : null,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// 1px hairline that adapts to the palette.
class Hairline extends StatelessWidget {
  const Hairline({super.key, this.indent = 0, this.color});

  final double indent;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      height: 0.8,
      margin: EdgeInsets.only(left: indent),
      color: color ?? p.hairline,
    );
  }
}
