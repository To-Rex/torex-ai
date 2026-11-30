import '../../../core/database/app_database.dart';
import '../domain/app_settings.dart';

class SettingsRepository {
  SettingsRepository(this._db);

  final AppDatabase _db;

  Future<AppSettings> load() async {
    final map = await _db.getAllSettings();
    return AppSettings.fromMap(map);
  }

  Future<void> save(AppSettings settings) async {
    final entries = settings.toMap();
    for (final entry in entries.entries) {
      await _db.putSetting(entry.key, entry.value);
    }
    // Keys that disappeared (e.g. a cleared default model) must be removed so
    // a restart does not resurrect stale values.
    final existing = await _db.getAllSettings();
    for (final key in existing.keys) {
      if (!entries.containsKey(key)) {
        await _db.deleteSetting(key);
      }
    }
  }

  Future<void> reset() => _db.clearSettings();
}
