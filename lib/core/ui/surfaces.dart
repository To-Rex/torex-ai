import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/dimensions.dart';
import '../theme/palette.dart';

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

/// The small "leaf" brand mark used in the app bar and onboarding.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 28, this.monochrome = false});

  final double size;
  final bool monochrome;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: monochrome ? p.ink : p.accent,
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      alignment: Alignment.center,
      child: CustomPaint(
        size: Size(size * 0.52, size * 0.52),
        painter: _MarkPainter(
          color: monochrome ? p.background : p.accentContrast,
        ),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.11
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(size.width * 0.5, size.height * 0.08)
      ..cubicTo(
        size.width * 0.92,
        size.height * 0.3,
        size.width * 0.9,
        size.height * 0.72,
        size.width * 0.5,
        size.height * 0.94,
      )
      ..cubicTo(
        size.width * 0.1,
        size.height * 0.72,
        size.width * 0.08,
        size.height * 0.3,
        size.width * 0.5,
        size.height * 0.08,
      );
    canvas.drawPath(path, paint);
    canvas.drawLine(
      Offset(size.width * 0.5, size.height * 0.26),
      Offset(size.width * 0.5, size.height * 0.78),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _MarkPainter old) => old.color != color;
}
