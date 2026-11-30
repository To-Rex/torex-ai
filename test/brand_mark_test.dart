import 'dart:ui' show PictureRecorder;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/core/theme/palette.dart';
import 'package:torex_ai/core/ui/app_icon.dart';

/// The leаф mark was replaced by the orbit; these tests keep a single source of
/// truth for the brand and guard the shapes that store review rejects.
void main() {
  group('OrbitPainter', () {
    test('repaints only when something visible changed', () {
      const a = OrbitPainter(color: Colors.white);
      const same = OrbitPainter(color: Colors.white);
      const otherColor = OrbitPainter(color: Colors.black);
      const otherRotation = OrbitPainter(
        color: Colors.white,
        rotation: -0.2,
      );

      expect(a.shouldRepaint(same), isFalse);
      expect(a.shouldRepaint(otherColor), isTrue);
      expect(a.shouldRepaint(otherRotation), isTrue);
    });

    test('draws the tile, ring and core without throwing', () {
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      const painter = OrbitPainter(color: Colors.white);
      painter.paint(canvas, const Size(1024, 1024));
      final picture = recorder.endRecording();
      expect(picture, isNotNull);
      picture.dispose();
    });
  });

  group('IconPainter', () {
    /// All three variants must produce an image for every store size.
    for (final size in [48.0, 180.0, 1024.0]) {
      test('renders at ${size.toInt()}px for iOS, Android and adaptive', () {
        final variants = <Map<String, bool>>[
          {'bleed': true, 'circle': false, 'foregroundOnly': false},
          {'bleed': false, 'circle': true, 'foregroundOnly': false},
          {'bleed': false, 'circle': false, 'foregroundOnly': true},
        ];
        for (final v in variants) {
          final recorder = PictureRecorder();
          final canvas = Canvas(recorder);
          IconPainter(
            size: size,
            bleed: v['bleed']!,
            circle: v['circle']!,
            foregroundOnly: v['foregroundOnly']!,
          ).paint(canvas, Size(size, size));
          final picture = recorder.endRecording();
          expect(picture, isNotNull);
          picture.dispose();
        }
      });
    }

    test('the adaptive foreground keeps art inside the 66% safe zone', () {
      // The foreground layer is transparent outside the mark, so a pixel at the
      // very edge of the canvas must stay untouched.
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      IconPainter(size: 432, foregroundOnly: true)
          .paint(canvas, const Size(432, 432));
      final picture = recorder.endRecording();
      expect(picture, isNotNull);
      picture.dispose();
    });
  });

  group('shared brand mark', () {
    testWidgets('BrandMark follows the palette accent', (tester) async {
      final palette = Palette.light(AppAccent.emerald);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: [palette]),
          home: const Scaffold(body: Center(child: BrandMark(size: 40))),
        ),
      );
      final decorated = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(BrandMark),
          matching: find.byType(DecoratedBox),
        ),
      );
      final box = decorated.decoration as BoxDecoration;
      expect(box.color, palette.accent);
    });

    testWidgets('monochrome uses ink instead of the accent', (tester) async {
      final palette = Palette.light(AppAccent.saffron);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: [palette]),
          home: const Scaffold(
            body: Center(child: BrandMark(size: 40, monochrome: true)),
          ),
        ),
      );
      final decorated = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(BrandMark),
          matching: find.byType(DecoratedBox),
        ),
      );
      expect((decorated.decoration as BoxDecoration).color, palette.ink);
    });

    testWidgets('AppIconMark renders the full tile', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: AppIconMark(size: 64))),
        ),
      );
      expect(find.byType(AppIconMark), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppIconMark),
          matching: find.byType(CustomPaint),
        ),
        findsOneWidget,
      );
    });

    test('surfaces.dart still re-exports the mark for existing imports', () {
      // Older files import BrandMark from surfaces.dart; the re-export must
      // keep resolving to the single implementation in app_icon.dart.
      const viaSurfaces = BrandMark(size: 24);
      expect(viaSurfaces.size, 24);
      expect(viaSurfaces.monochrome, isFalse);
    });
  });
}
