import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:torex_ai/core/ui/app_icon.dart';



/// Renders the launcher icon at every density required by iOS and Android.
///
///   flutter test tool/generate_icons_test.dart
///
/// Painting goes straight through a [ui.PictureRecorder] (no widget tree) so
/// large sizes such as 1024×1024 stay fast.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> paint(
    double size,
    String path, {
    bool circle = false,
    bool bleed = false,
    bool foregroundOnly = false,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final painter = IconPainter(
      size: size,
      circle: circle,
      bleed: bleed,
      foregroundOnly: foregroundOnly,
    );
    painter.paint(canvas, Size(size, size));
    final picture = recorder.endRecording();
    final image = await picture.toImage(size.round(), size.round());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File(path);
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
    picture.dispose();
  }

  test('generate launcher icons', () async {
    const ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
    const iosSizes = <String, double>{
      'Icon-App-20x20@1x.png': 20,
      'Icon-App-20x20@2x.png': 40,
      'Icon-App-20x20@3x.png': 60,
      'Icon-App-29x29@1x.png': 29,
      'Icon-App-29x29@2x.png': 58,
      'Icon-App-29x29@3x.png': 87,
      'Icon-App-40x40@1x.png': 40,
      'Icon-App-40x40@2x.png': 80,
      'Icon-App-40x40@3x.png': 120,
      'Icon-App-60x60@2x.png': 120,
      'Icon-App-60x60@3x.png': 180,
      'Icon-App-76x76@1x.png': 76,
      'Icon-App-76x76@2x.png': 152,
      'Icon-App-83.5x83.5@2x.png': 167,
      'Icon-App-1024x1024@1x.png': 1024,
    };
    for (final entry in iosSizes.entries) {
      // iOS applies its own mask, so the source art is a full square.
      await paint(entry.value, '$ios/${entry.key}', bleed: true);
    }

    const android = <String, double>{
      'mdpi': 48,
      'hdpi': 72,
      'xhdpi': 96,
      'xxhdpi': 144,
      'xxxhdpi': 192,
    };
    for (final entry in android.entries) {
      final dir = 'android/app/src/main/res/mipmap-${entry.key}';
      await paint(entry.value, '$dir/ic_launcher.png');
      await paint(entry.value, '$dir/ic_launcher_round.png', circle: true);
    }

    // Adaptive icon foreground (Android 8+): transparent, mark inside the
    // 66% safe zone, composited over the solid saffron background layer.
    const adaptive = <String, double>{
      'mdpi': 108,
      'hdpi': 162,
      'xhdpi': 216,
      'xxhdpi': 324,
      'xxxhdpi': 432,
    };
    for (final entry in adaptive.entries) {
      await paint(
        entry.value,
        'android/app/src/main/res/mipmap-${entry.key}/ic_launcher_foreground.png',
        foregroundOnly: true,
      );
    }

    expect(File('$ios/Icon-App-1024x1024@1x.png').existsSync(), isTrue);
  });
}
