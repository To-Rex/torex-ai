import 'package:flutter/material.dart';

import '../theme/palette.dart';

/// The Torex AI mark: a warm tile with a single tilted orbit and a solid core.
///
/// One painter drives every appearance — the launcher icon on both stores, the
/// splash screen, the drawer header and the About page — so the brand can never
/// drift between surfaces.
class AppIconMark extends StatelessWidget {
  const AppIconMark({super.key, required this.size, this.circle = false});

  final double size;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: IconPainter(size: size, circle: circle)),
    );
  }
}

/// The same orbit, drawn in one flat colour and without the tile.
///
/// Used wherever the mark sits inside the interface (toolbar, list header) and
/// must follow the active theme instead of forcing saffron.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 28, this.monochrome = false});

  final double size;

  /// When true the mark uses the surrounding ink colour instead of the accent.
  final bool monochrome;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: monochrome ? p.ink : p.accent,
          borderRadius: BorderRadius.circular(size * 0.32),
        ),
        child: CustomPaint(
          painter: OrbitPainter(
            color: monochrome ? p.background : p.accentContrast,
            tileFraction: 0.52,
          ),
        ),
      ),
    );
  }
}

/// Draws the orbit + core inside a square, centred and sized by [tileFraction].
class OrbitPainter extends CustomPainter {
  const OrbitPainter({
    required this.color,
    this.tileFraction = 0.74,
    this.rotation = -0.48,
    this.ringStroke = 0.070,
    this.coreRadius = 0.098,
    this.ringWidth = 0.60,
    this.ringHeight = 0.375,
  });

  final Color color;

  /// Fraction of the canvas the mark occupies.
  final double tileFraction;

  /// Tilt of the orbit, in radians.
  final double rotation;

  /// Ring thickness as a fraction of the full canvas.
  final double ringStroke;

  /// Core radius as a fraction of the full canvas.
  final double coreRadius;

  /// Orbit width and height as fractions of the full canvas.
  final double ringWidth;
  final double ringHeight;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final center = Offset(w / 2, size.height / 2);
    final scale = tileFraction;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotation);

    final ring = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * ringStroke * scale;

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: w * ringWidth * scale,
        height: w * ringHeight * scale,
      ),
      ring,
    );
    canvas.restore();

    canvas.drawCircle(
      center,
      w * coreRadius * scale,
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant OrbitPainter old) =>
      old.color != color ||
      old.tileFraction != tileFraction ||
      old.rotation != rotation ||
      old.ringStroke != ringStroke ||
      old.coreRadius != coreRadius ||
      old.ringWidth != ringWidth ||
      old.ringHeight != ringHeight;
}

/// Renders the full launcher icon: tile, gradient, highlight and mark.
///
/// `bleed` paints a full square because iOS applies its own mask, `circle`
/// paints an Android round icon, and `foregroundOnly` emits the transparent
/// layer that Android 8+ adaptive icons composite over a separate background.
class IconPainter extends CustomPainter {
  IconPainter({
    required this.size,
    this.circle = false,
    this.bleed = false,
    this.foregroundOnly = false,
  });

  final double size;
  final bool circle;
  final bool bleed;
  final bool foregroundOnly;

  /// The saffron tile gradient, shared with the palette's default accent.
  static const tileColors = [Color(0xFFE7A24A), Color(0xFFC46F16)];

  @override
  void paint(Canvas canvas, Size canvasSize) {
    final rect = Offset.zero & canvasSize;
    final w = canvasSize.width;

    if (!foregroundOnly) {
      final Path shape;
      if (bleed) {
        shape = Path()..addRect(rect);
      } else if (circle) {
        shape = Path()..addOval(rect);
      } else {
        shape = Path()
          ..addRRect(
            RRect.fromRectAndRadius(rect, Radius.circular(w * 0.235)),
          );
      }

      canvas.drawPath(
        shape,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: tileColors,
          ).createShader(rect),
      );

      // A soft highlight keeps the tile from looking flat on large surfaces.
      final highlight = Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.45, -0.65),
          radius: 0.85,
          colors: [
            Colors.white.withValues(alpha: 0.22),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(rect);
      canvas.save();
      canvas.clipPath(shape);
      canvas.drawPath(shape, highlight);
      canvas.restore();
    }

    // Adaptive icons must keep their art inside the 66% safe zone, so the mark
    // is drawn once at the appropriate scale rather than cropped afterwards.
    final markScale = foregroundOnly ? 0.66 : 1.0;
    OrbitPainter(
      color: const Color(0xFFFDF8EF),
      tileFraction: 0.74 * markScale,
    ).paint(canvas, Size(w, canvasSize.height));
  }

  @override
  bool shouldRepaint(covariant IconPainter old) =>
      old.circle != circle ||
      old.bleed != bleed ||
      old.foregroundOnly != foregroundOnly ||
      old.size != size;
}

/// Larger brand lockup used on the splash and About page.
class BrandLockup extends StatelessWidget {
  const BrandLockup({super.key, this.markSize = 56, this.subtitle});

  final double markSize;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIconMark(size: markSize),
        const SizedBox(height: 16),
        Text(
          'Torex AI',
          style: TextStyle(
            fontFamily: 'InstrumentSerif',
            fontSize: markSize * 0.5,
            letterSpacing: -0.4,
            color: p.ink,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(
            subtitle!,
            style: TextStyle(fontSize: 12.5, color: p.inkTertiary),
          ),
        ],
      ],
    );
  }
}
