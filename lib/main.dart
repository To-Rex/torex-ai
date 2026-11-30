import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'core/providers/app_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  // Hydrate storage in the background while the first frame renders, so the
  // user never stares at a blank window.
  final container = ProviderContainer();
  final ready = container.read(bootstrapProvider.future);

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: TorexApp(bootstrap: ready),
    ),
  );
}
