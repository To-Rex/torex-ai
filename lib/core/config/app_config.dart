import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// Static configuration that ships with the binary.
///
/// The demo Deploy key deliberately does **not** live in source control. It is
/// supplied at build time through `--dart-define` and materialised into
/// `assets/demo_keys.json` by `tool/prepare_demo_key.sh`, and that asset is
/// git-ignored. Committing a shared API key would publish it to everyone who
/// clones the repo and is exactly the kind of secret store review and secret
/// scanners flag.
class AppConfig {
  const AppConfig._();

  /// Build-time override, e.g.
  /// `flutter build ipa --dart-define=DEPLOY_DEMO_KEY=...`
  static const _deployKeyFromEnvironment = String.fromEnvironment(
    'DEPLOY_DEMO_KEY',
  );

  /// Key accepted for the bundled Deploy provider.
  static String get deployDemoKey => _deployKeyFromEnvironment;

  /// Whether a demo key was baked into this build.
  static bool get hasDeployDemoKey => _deployKeyFromEnvironment.isNotEmpty;

  /// Loads keys from the asset bundle when they were not passed by
  /// `--dart-define`. Returns an empty map when the asset is absent, which is
  /// the normal case for an open clone.
  static Future<Map<String, String>> loadAssetKeys() async {
    try {
      final raw = await rootBundle.loadString('assets/demo_keys.json');
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map(
          (key, value) => MapEntry(key.toString(), value.toString()),
        );
      }
    } on Object {
      // Missing asset or malformed file: no demo keys in this build.
    }
    return const {};
  }
}
