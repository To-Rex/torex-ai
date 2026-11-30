import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loads the bundled variable fonts into the test environment so golden
/// screenshots render real typography instead of fallback boxes.
Future<void> loadAppFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> load(String family, List<String> paths) async {
    final loader = FontLoader(family);
    for (final path in paths) {
      final file = File(path);
      if (!file.existsSync()) continue;
      final bytes = file.readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }

  await load('Inter', ['assets/fonts/InterVariable.ttf']);
  await load('InstrumentSerif', ['assets/fonts/InstrumentSerif-Regular.ttf']);
  await load('JetBrainsMono', ['assets/fonts/JetBrainsMono-Variable.ttf']);

  // Material icons ship with the SDK, not the app, so locate them relative to
  // the running `flutter` binary instead of hard-coding a developer path.
  final icons = _materialIconsPath();
  if (icons != null) await load('MaterialIcons', [icons]);
}

/// Finds `MaterialIcons-Regular.otf` inside the active Flutter SDK.
String? _materialIconsPath() {
  // `flutter test` runs the Dart VM from the SDK's bin/cache/dart-sdk/bin.
  final candidates = <String>[];

  final sdkFromPlatform = Platform.environment['FLUTTER_ROOT'];
  if (sdkFromPlatform != null) candidates.add(sdkFromPlatform);

  final resolved = Platform.resolvedExecutable;
  final idx = resolved.indexOf('${Platform.pathSeparator}bin');
  if (idx > 0) candidates.add(resolved.substring(0, idx));

  // bin/cache/dart-sdk/bin/dart -> walk up to the SDK root.
  final parts = resolved.split(Platform.pathSeparator);
  final cacheIdx = parts.lastIndexOf('cache');
  if (cacheIdx > 1) {
    candidates.add(parts.sublist(0, cacheIdx).join(Platform.pathSeparator));
  }

  for (final root in candidates) {
    final path = [
      root,
      'bin',
      'cache',
      'artifacts',
      'material_fonts',
      'MaterialIcons-Regular.otf',
    ].join(Platform.pathSeparator);
    if (File(path).existsSync()) return path;
  }
  return null;
}

/// Phone-sized surface used for design review screenshots.
const phoneSize = Size(402, 874);

/// Pins the test window to a phone-shaped surface so goldens stay stable.
void usePhoneSurface(WidgetTester tester) {
  tester.view.physicalSize = phoneSize * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}
