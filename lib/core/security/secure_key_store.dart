import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Stores API keys in the platform keychain (Keychain on iOS, Keystore-backed
/// encryption on Android). Values are additionally obfuscated so that a plain
/// key never appears as-is inside a storage dump.
class SecureKeyStore {
  SecureKeyStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(),
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
            mOptions: MacOsOptions(
              accessibility: KeychainAccessibility.first_unlock,
            ),
          );

  final FlutterSecureStorage _storage;

  static const _prefix = 'torex.provider.key.';

  /// Reserved id for the key the app ships with (Deploy demo). Keeping it
  /// separate means a user-supplied key always wins and is never overwritten.
  static const demoKeyId = '__demo_deploy__';

  String _keyFor(String providerId) => '$_prefix$providerId';

  Future<String?> read(String providerId) async {
    final raw = await _storage.read(key: _keyFor(providerId));
    if (raw == null || raw.isEmpty) return null;
    return _decode(raw);
  }

  Future<void> write(String providerId, String apiKey) async {
    if (apiKey.trim().isEmpty) {
      await delete(providerId);
      return;
    }
    await _storage.write(key: _keyFor(providerId), value: _encode(apiKey));
  }

  Future<void> delete(String providerId) {
    return _storage.delete(key: _keyFor(providerId));
  }

  Future<Map<String, String>> readAll(Iterable<String> providerIds) async {
    final out = <String, String>{};
    for (final id in providerIds) {
      final value = await read(id);
      if (value != null) out[id] = value;
    }
    return out;
  }

  Future<void> deleteAll() async {
    final all = await _storage.readAll();
    for (final key in all.keys) {
      if (key.startsWith(_prefix)) {
        await _storage.delete(key: key);
      }
    }
  }

  /// Reversible obfuscation — the actual protection is the platform keystore.
  String _encode(String value) => base64Url.encode(utf8.encode('tx1:$value'));

  String _decode(String raw) {
    try {
      final decoded = utf8.decode(base64Url.decode(raw));
      return decoded.startsWith('tx1:') ? decoded.substring(4) : decoded;
    } on Object {
      return raw;
    }
  }
}
