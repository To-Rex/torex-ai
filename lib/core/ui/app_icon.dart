import 'package:flutter/material.dart';

/// The Torex AI launcher icon: a warm saffron tile with a single leaf mark.
///
/// The painter is shared by in-app marks and the icon generator so the store
/// icon and the UI can never drift apart.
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

class IconPainter extends CustomPainter {
  IconPainter({
    required this.size,
    this.circle = false,
    this.bleed = false,
    this.foregroundOnly = false,
  });

  final double size;
  final bool circle;

  /// iOS masks icons itself, so the artwork must be a full square.
  final bool bleed;

  /// Android adaptive icons use a separate transparent foreground layer.
  final bool foregroundOnly;

  @override
  void paint(Canvas canvas, Size canvasSize) {
    final rect = Offset.zero & canvasSize;
    final w = canvasSize.width;
    final h = canvasSize.height;

    if (!foregroundOnly) {
      final Path shape;
      if (bleed) {
        shape = Path()..addRect(rect);
      } else if (circle) {
        shape = Path()..addOval(rect);
      } else {
        shape = Path()
          ..addRRect(
            RRect.fromRectAndRadius(
              rect,
              Radius.circular(w * 0.235),
            ),
          );
      }

      final background = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE7A24A), Color(0xFFC46F16)],
        ).createShader(rect);
      canvas.drawPath(shape, background);

      // A soft highlight keeps the tile from looking flat.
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

    // Adaptive icons keep art inside the safe zone (66% of the canvas).
    final scale = foregroundOnly ? 0.66 : 1.0;
    final cx = w / 2;
    final cy = h / 2;
    final ax = w * scale;
    final ay = h * scale;
    double X(double t) => cx + (t - 0.5) * ax;
    double Y(double t) => cy + (t - 0.5) * ay;

    final stroke = Paint()
      ..color = const Color(0xFFFDF8EF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.056 * scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final leaf = Path()
      ..moveTo(X(0.5), Y(0.185))
      ..cubicTo(X(0.805), Y(0.355), X(0.782), Y(0.685), X(0.5), Y(0.835))
      ..cubicTo(X(0.218), Y(0.685), X(0.195), Y(0.355), X(0.5), Y(0.185));
    canvas.drawPath(leaf, stroke);

    canvas.drawLine(
      Offset(X(0.5), Y(0.335)),
      Offset(X(0.5), Y(0.715)),
      stroke,
    );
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
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(
            subtitle!,
            style: TextStyle(
              fontSize: 12.5,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}
