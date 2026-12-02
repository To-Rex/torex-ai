import 'dart:convert';
import 'package:drift/drift.dart';
import '../../../core/database/app_database.dart';
import '../domain/provider_models.dart';

/// Maps between Drift rows and domain models for providers.
class ProviderRepository {
  ProviderRepository(this._db);

  final AppDatabase _db;

  Stream<List<ProviderConfig>> watch() {
    return _db.watchProviders().map((rows) => rows.map(_toDomain).toList());
  }

  Future<List<ProviderConfig>> all() async {
    final rows = await _db.getProviders();
    return rows.map(_toDomain).toList();
  }

  Future<void> save(ProviderConfig config) async {
    final existing = await _db.getProvider(config.id);
    await _db.upsertProvider(
      ProvidersCompanion(
        id: Value(config.id),
        name: Value(config.name),
        kind: Value(config.kind.wire),
        baseUrl: Value(config.baseUrl),
        modelsJson: Value(jsonEncode(config.models.map((m) => m.toJson()).toList())),
        headersJson: Value(jsonEncode(config.headers)),
        enabled: Value(config.enabled),
        builtIn: Value(config.builtIn),
        timeoutSeconds: Value(config.timeoutSeconds),
        reasoningEffort: Value(config.reasoningEffort?.wire),
        pricingJson: Value(config.pricingJson),
        sortOrder: Value(
          existing?.sortOrder ?? ProviderPresets.all.indexWhere((p) => p.id == config.id),
        ),
        createdAt: existing == null
            ? Value(DateTime.now())
            : Value(existing.createdAt),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> setEnabled(String id, bool enabled) {
    return (_db.update(_db.providers)..where((p) => p.id.equals(id))).write(
      ProvidersCompanion(
        enabled: Value(enabled),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> delete(String id) => _db.deleteProvider(id);

  /// Inserts any built-in provider that is not present yet. Existing rows are
  /// left untouched so user edits survive upgrades.
  Future<void> seedDefaults() async {
    final existing = await _db.getProviders();
    final known = existing.map((p) => p.id).toSet();
    for (var i = 0; i < ProviderPresets.all.length; i++) {
      final preset = ProviderPresets.all[i];
      if (known.contains(preset.id)) continue;
      await _db.upsertProvider(
        ProvidersCompanion(
          id: Value(preset.id),
          name: Value(preset.name),
          kind: Value(preset.kind.wire),
          baseUrl: Value(preset.baseUrl),
          modelsJson: Value(
            jsonEncode(preset.models.map((m) => m.toJson()).toList()),
          ),
          headersJson: Value(jsonEncode(preset.headers)),
          enabled: const Value(true),
          builtIn: const Value(true),
          reasoningEffort: Value(preset.reasoningEffort?.wire),
          sortOrder: Value(i),
          createdAt: Value(DateTime.now()),
          updatedAt: Value(DateTime.now()),
        ),
      );
    }
  }

  ProviderConfig _toDomain(ProviderRow row) {
    return ProviderConfig(
      id: row.id,
      name: row.name,
      kind: ProviderKind.fromWire(row.kind),
      baseUrl: row.baseUrl,
      models: (jsonDecode(row.modelsJson) as List)
          .map(ProviderModel.fromJson)
          .where((m) => m.id.isNotEmpty)
          .toList(),
      headers: (jsonDecode(row.headersJson) as Map)
          .map((k, v) => MapEntry(k.toString(), v.toString())),
      enabled: row.enabled,
      builtIn: row.builtIn,
      timeoutSeconds: row.timeoutSeconds,
      reasoningEffort: ReasoningEffort.fromWire(row.reasoningEffort),
      pricingJson: row.pricingJson,
      createdAt: row.createdAt,
    );
  }
}
