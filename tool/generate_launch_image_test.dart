import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:torex_ai/core/ui/app_icon.dart';



/// Regenerates the iOS launch image from the same painter as the app icon, so
/// the splash and the icon can never drift apart.
///
///   flutter test tool/generate_launch_image_test.dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> paint(double size, String path) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    IconPainter(size: size).paint(canvas, Size(size, size));
    final picture = recorder.endRecording();
    final image = await picture.toImage(size.round(), size.round());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File(path);
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
    picture.dispose();
  }

  test('generate launch images', () async {
    const dir = 'ios/Runner/Assets.xcassets/LaunchImage.imageset';
    await paint(96, '$dir/LaunchImage.png');
    await paint(192, '$dir/LaunchImage@2x.png');
    await paint(288, '$dir/LaunchImage@3x.png');
    expect(File('$dir/LaunchImage@3x.png').existsSync(), isTrue);
  });
}
