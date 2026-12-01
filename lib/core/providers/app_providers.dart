import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/attachments/data/attachment_repository.dart';
import '../../features/prompts/data/prompt_repository.dart';
import '../../features/providers/data/provider_repository.dart';
import '../../features/providers/domain/provider_models.dart';
import '../../features/settings/data/settings_repository.dart';
import '../../features/settings/domain/app_settings.dart';
import '../../features/web_search/data/search_engines.dart';
import '../../features/web_search/presentation/search_providers.dart';
import '../config/app_config.dart';
import '../database/app_database.dart';
import '../database/database_epoch.dart';
import '../security/secure_key_store.dart';
import '../theme/palette.dart';

/// Long-lived infrastructure handles. Kept in their own file so features can
/// depend on the providers without importing the app shell.
/// The live database for the current epoch.
///
/// A successful restore replaces the SQLite file, so this provider watches
/// [databaseEpochProvider] and hands out a fresh connection afterwards. Every
/// repository, stream and screen downstream rebuilds automatically.
final databaseProvider = Provider<AppDatabase>((ref) {
  return createDatabase(ref);
});

final secureKeyStoreProvider = Provider<SecureKeyStore>((ref) {
  return SecureKeyStore();
});

final providerRepositoryProvider = Provider<ProviderRepository>((ref) {
  return ProviderRepository(ref.watch(databaseProvider));
});

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return SettingsRepository(ref.watch(databaseProvider));
});

/// Synchronously available settings, bootstrapped before the app starts.
/// [AppSettingsController] keeps this in sync with storage.
final appSettingsProvider = NotifierProvider<AppSettingsController, AppSettings>(
  AppSettingsController.new,
);

class AppSettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() => AppSettingsController.seed;

  static AppSettings seed = const AppSettings();

  SettingsRepository get _repo => ref.read(settingsRepositoryProvider);

  Future<void> load() async {
    final loaded = await _repo.load();
    seed = loaded;
    state = loaded;
  }

  Future<void> _persist(AppSettings next) async {
    state = next;
    seed = next;
    await _repo.save(next);
  }

  Future<void> setThemeMode(AppThemeMode mode) =>
      _persist(state.copyWith(themeMode: mode));

  Future<void> setAccent(AppAccent accent) =>
      _persist(state.copyWith(accent: accent));

  Future<void> setLanguage(String code) =>
      _persist(state.copyWith(languageCode: code));

  Future<void> update(AppSettings Function(AppSettings) mutate) =>
      _persist(mutate(state));

  Future<void> reset() async {
    await _repo.reset();
    state = const AppSettings();
    seed = state;
  }
}

/// Stream of API keys, injected at boot from secure storage into memory so the
/// UI can show whether a provider is configured without touching the keychain
/// on every frame.
final providerKeysProvider =
    NotifierProvider<ProviderKeysController, Map<String, String>>(
      ProviderKeysController.new,
    );

/// Id of the provider the bundled demo key belongs to.
const deployProviderId = 'deploy';

class ProviderKeysController extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() => const {};

  SecureKeyStore get _store => ref.read(secureKeyStoreProvider);

  Future<void> load(Iterable<String> providerIds) async {
    final keys = await _store.readAll(providerIds);
    final demo = await _loadDemoKey();
    state = demo.isEmpty ? keys : {...keys, SecureKeyStore.demoKeyId: demo};
  }

  /// A key baked into this build, if any. Priority:
  ///   1. what the user typed for the provider,
  ///   2. `--dart-define=DEPLOY_DEMO_KEY`,
  ///   3. `assets/demo_keys.json` produced by `tool/prepare_demo_key.sh`.
  Future<String> _loadDemoKey() async {
    if (AppConfig.hasDeployDemoKey) return AppConfig.deployDemoKey;
    final assetKeys = await AppConfig.loadAssetKeys();
    return assetKeys[deployProviderId] ?? '';
  }

  /// The key the user themselves entered, if any.
  String? userKeyFor(String providerId) {
    final value = state[providerId];
    return (value == null || value.isEmpty) ? null : value;
  }

  /// The demo key this build ships, if any.
  String get demoKey => state[SecureKeyStore.demoKeyId] ?? '';

  bool get hasDemoKey => demoKey.isNotEmpty;

  /// True when the provider can be used, either through the user's own key or
  /// through the bundled demo key.
  bool hasKey(String providerId) {
    if ((state[providerId] ?? '').isNotEmpty) return true;
    return providerId == deployProviderId && hasDemoKey;
  }

  /// The key to send: the user's own key always wins over the demo one.
  String? keyFor(String providerId) {
    final own = state[providerId];
    if (own != null && own.isNotEmpty) return own;
    if (providerId == deployProviderId && hasDemoKey) return demoKey;
    return null;
  }

  /// Whether the active key came from the bundled demo rather than the user.
  bool isUsingDemoKey(String providerId) {
    final own = state[providerId];
    final ownEmpty = own == null || own.isEmpty;
    return ownEmpty && providerId == deployProviderId && hasDemoKey;
  }

  Future<void> save(String providerId, String apiKey) async {
    await _store.write(providerId, apiKey);
    final next = Map<String, String>.from(state);
    if (apiKey.trim().isEmpty) {
      next.remove(providerId);
    } else {
      next[providerId] = apiKey.trim();
    }
    state = next;
  }

  Future<void> remove(String providerId) async {
    await _store.delete(providerId);
    state = {...state}..remove(providerId);
  }

  /// Opens the provider editor prefilled for the demo-key upgrade path.
  bool get canUpgradeFromDemo => hasDemoKey;

  /// Test seam: install a known key map without touching secure storage.
  @visibleForTesting
  void debugSeed(Map<String, String> keys) => state = Map.of(keys);
}

/// All providers, with runtime merge of key availability.
final providersProvider = StreamProvider<List<ProviderConfig>>((ref) {
  return ref.watch(providerRepositoryProvider).watch();
});

/// Flattened list of selectable models across enabled providers.
final availableModelsProvider = Provider<List<ModelRefLite>>((ref) {
  final providers = ref.watch(providersProvider).value ?? const [];
  final keys = ref.watch(providerKeysProvider.notifier);
  final out = <ModelRefLite>[];
  for (final p in providers) {
    for (final m in p.models) {
      final usingDemo = keys.isUsingDemoKey(p.id);
      out.add(
        ModelRefLite(
          providerId: p.id,
          providerName: p.name,
          modelId: m.id,
          modelLabel: m.label,
          providerEnabled: p.enabled,
          // hasKey() already accounts for the bundled demo key.
          hasKey: keys.hasKey(p.id),
          allowsKeyless: p.allowsKeylessRequests,
          reasoning: m.reasoning,
          usingDemoKey: usingDemo,
        ),
      );
    }
  }
  return out;
});

class ModelRefLite {
  const ModelRefLite({
    required this.providerId,
    required this.providerName,
    required this.modelId,
    this.modelLabel,
    this.providerEnabled = true,
    this.hasKey = false,
    this.allowsKeyless = false,
    this.reasoning = false,
    this.usingDemoKey = false,
  });

  final String providerId;
  final String providerName;
  final String modelId;
  final String? modelLabel;
  final bool providerEnabled;
  final bool hasKey;

  /// True for loopback / LAN servers that do not require credentials.
  final bool allowsKeyless;

  /// Whether the model can stream a chain of thought.
  final bool reasoning;

  /// The key in use is the one bundled with the app, not the user's own.
  final bool usingDemoKey;

  String get displayLabel =>
      (modelLabel?.isNotEmpty ?? false) ? modelLabel! : modelId;
  bool get isReady => providerEnabled && (hasKey || allowsKeyless);
  String get key => '$providerId::$modelId';
}

/// Data-export helper used by settings.
final dataExporterProvider = Provider<DataExporter>((ref) {
  return DataExporter(ref.watch(databaseProvider));
});

class DataExporter {
  DataExporter(this._db);

  final AppDatabase _db;

  Future<String?> exportJson() async {
    final chats = await _db.watchChats(includeArchived: true).first;
    if (chats.isEmpty) return null;
    final payload = <Map<String, dynamic>>[];
    for (final chat in chats) {
      final messages = await _db.getMessages(chat.id);
      payload.add({
        'id': chat.id,
        'title': chat.title,
        'providerId': chat.providerId,
        'modelId': chat.modelId,
        'createdAt': chat.createdAt.toIso8601String(),
        'updatedAt': chat.updatedAt.toIso8601String(),
        'messages': [
          for (final m in messages)
            {
              'role': m.role,
              'content': m.content,
              'createdAt': m.createdAt.toIso8601String(),
            },
        ],
      });
    }
    return const JsonEncoder.withIndent('  ').convert({
      'app': 'Torex AI',
      'exportedAt': DateTime.now().toIso8601String(),
      'chats': payload,
    });
  }
}

/// Marks the app ready once settings and keys have been restored.
final bootstrapProvider = FutureProvider<void>((ref) async {
  final providerRepo = ref.watch(providerRepositoryProvider);
  final db = ref.watch(databaseProvider);

  // Settings decide the theme and language of the very first frame, so they
  // must finish before anything is drawn.
  await ref.read(appSettingsProvider.notifier).load();

  // The rest is invisible to the first frame: run it concurrently and let the
  // UI appear while it settles.
  await Future.wait([
    providerRepo.seedDefaults(),
    PromptRepository(db).seedBuiltIns(),
    // Files picked but never sent are useless after a restart.
    AttachmentRepository(db).pruneOrphans(),
  ]);

  final providers = await providerRepo.all();
  await ref
      .read(providerKeysProvider.notifier)
      .load(providers.map((p) => p.id));
  await ref
      .read(searchKeysProvider.notifier)
      .load(SearchEngines.all.map((e) => e.id));
});
