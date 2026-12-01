import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/database/app_database.dart';
import '../../../core/localization/l10n_ext.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/security/secure_key_store.dart';
import '../../../core/utils/text_utils.dart';
import '../../chat/domain/chat_models.dart';
import '../../providers/domain/provider_models.dart';
import '../../search/domain/search_models.dart';
import '../data/search_engines.dart';
import '../data/search_service.dart';

/// Another keychain-backed credential: the search engine's key.
///
/// It lives beside the provider keys so the Settings screen can reuse the same
/// editor component and the same security guarantees.
class SearchKeysController extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() => const {};

  SecureKeyStore get _store => ref.read(secureKeyStoreProvider);

  static String storageId(String engineId) => 'search.$engineId';

  /// Keys baked into this build, by engine id. Kept separate from what the user
  /// typed so their own key always wins.
  Map<String, String> _bundled = const {};

  Future<void> load(Iterable<String> engineIds) async {
    final assetKeys = await AppConfig.loadAssetKeys();
    _bundled = {
      if (AppConfig.tavilyDemoKey.isNotEmpty) 'tavily': AppConfig.tavilyDemoKey,
      for (final id in engineIds)
        if (AppConfig.bundledSearchKey(id, assetKeys).isNotEmpty)
          id: AppConfig.bundledSearchKey(id, assetKeys),
    };

    final out = <String, String>{};
    for (final id in engineIds) {
      final value = await _store.read(storageId(id));
      if (value != null && value.isNotEmpty) out[id] = value;
    }
    state = out;
  }

  /// The user's own key, or the one this build ships.
  String? keyFor(String engineId) {
    final own = state[engineId];
    if (own != null && own.isNotEmpty) return own;
    final bundled = _bundled[engineId];
    return (bundled == null || bundled.isEmpty) ? null : bundled;
  }

  bool hasKey(String engineId) => keyFor(engineId) != null;

  /// Test seam: install bundled keys without reading the asset bundle.
  @visibleForTesting
  void debugSeedBundled(Map<String, String> keys) => _bundled = Map.of(keys);

  /// True when the key in use came from the build rather than the user.
  bool isUsingBundledKey(String engineId) {
    final own = state[engineId];
    return (own == null || own.isEmpty) && (_bundled[engineId] ?? '').isNotEmpty;
  }

  Future<void> save(String engineId, String key) async {
    await _store.write(storageId(engineId), key);
    final next = Map<String, String>.from(state);
    if (key.trim().isEmpty) {
      next.remove(engineId);
    } else {
      next[engineId] = key.trim();
    }
    state = next;
  }

  Future<void> remove(String engineId) async {
    await _store.delete(storageId(engineId));
    state = {...state}..remove(engineId);
  }

  /// Engines that are actually usable, in the user's preferred order.
  ///
  /// A keyed engine needs a key; SearXNG needs an address instead. Counting an
  /// address-less SearXNG as available would make the toggle look like it
  /// worked and then fail at request time with nothing to show the user.
  List<SearchEngine> availableEngines(String preferred, {String? baseUrl}) {
    final ordered = <SearchEngine>[];
    final first = SearchEngines.byId(preferred);
    ordered.add(first);
    for (final engine in SearchEngines.all) {
      if (engine.id != first.id) ordered.add(engine);
    }
    final hasBaseUrl = (baseUrl ?? '').trim().isNotEmpty;
    return ordered
        .where((e) => e is SearxngEngine ? hasBaseUrl : hasKey(e.id))
        .toList();
  }
}

/// Flips the web-search preference and explains when it cannot work.
///
/// Both the home composer and the in-chat composer need this, and the notice
/// matters: turning search on with no credential would otherwise look like it
/// worked and silently answer ungrounded.
Future<bool> toggleWebSearch(BuildContext context, WidgetRef ref) async {
  final wasEnabled = ref.read(appSettingsProvider).webSearchEnabled;
  await ref
      .read(appSettingsProvider.notifier)
      .update((s) => s.copyWith(webSearchEnabled: !wasEnabled));
  if (!context.mounted) return !wasEnabled;

  if (!wasEnabled) {
    final keys = ref.read(searchKeysProvider.notifier);
    final settings = ref.read(appSettingsProvider);
    final engines = keys.availableEngines(
      settings.searchEngine,
      baseUrl: settings.searchBaseUrl,
    );
    if (engines.isEmpty) {
      context.showNotice(context.l10n.searchNoEngine, isError: true);
    }
  }
  return !wasEnabled;
}

final searchKeysProvider =
    NotifierProvider<SearchKeysController, Map<String, String>>(
      SearchKeysController.new,
    );

final clientSearchServiceProvider = Provider<ClientSearchService>((ref) {
  final service = ClientSearchService();
  ref.onDispose(service.dispose);
  return service;
});

final serverSearchProbeProvider = Provider<ServerSearchProbe>((ref) {
  final probe = ServerSearchProbe();
  ref.onDispose(probe.dispose);
  return probe;
});

/// Decides between the provider's own search and a dedicated engine.
///
/// The order is deliberate and matches the product promise:
///   1. If the provider can browse, let it — one request, best quality.
///   2. Otherwise search ourselves and inject the pages as context.
///   3. If neither works, answer without search and say so.
class SearchRouter {
  SearchRouter(this._ref);

  final Ref _ref;

  Future<SearchOutcome> resolve({
    required ProviderConfig config,
    required String modelId,
    required String apiKey,
    required List<ChatMessageEntity> history,
  }) async {
    final settings = _ref.read(appSettingsProvider);
    if (!settings.webSearchEnabled) {
      return SearchOutcome.none('', failure: 'disabled');
    }

    final latest = history.where((m) => m.isUser).lastOrNull;
    if (latest == null) return SearchOutcome.none('', failure: 'no-prompt');

    final previous = history.where((m) => m.isUser).toList();
    final query = buildSearchQuery(
      latest.content,
      previous: previous.length >= 2
          ? previous[previous.length - 2].content
          : null,
    );
    if (query.isEmpty) return SearchOutcome.none('', failure: 'empty');

    // ---- A: the provider browses on its side
    final model = config.models.where((m) => m.id == modelId).firstOrNull;
    final declared = model?.serverSearch ?? false;
    if (declared && config.kind.isOpenAiCompatible) {
      final supported = await _ref
          .read(serverSearchProbeProvider)
          .supports(
            providerId: config.id,
            baseUrl: config.baseUrl,
            apiKey: apiKey,
            model: modelId,
            kind: config.kind.wire,
            headers: config.headers,
          );
      if (supported) {
        return SearchOutcome(
          mode: SearchMode.provider,
          query: query,
          bundle: SearchBundle(
            query: query,
            results: const [],
            engine: config.name,
            fromProvider: true,
          ),
        );
      }
    }

    // ---- B: search through an engine we control
    final keys = _ref.read(searchKeysProvider.notifier);
    final engines = keys.availableEngines(
      settings.searchEngine,
      baseUrl: settings.searchBaseUrl,
    );
    if (engines.isEmpty) {
      return SearchOutcome.none(query, failure: 'no-engine-key');
    }

    final outcome = await _ref
        .read(clientSearchServiceProvider)
        .search(
          query: query,
          engines: engines,
          keys: {
            for (final engine in engines)
              engine.id: keys.keyFor(engine.id) ?? '',
          },
          baseUrl: settings.searchBaseUrl,
          maxResults: settings.searchMaxResults,
        );

    if (!outcome.searched) {
      return SearchOutcome.none(query, failure: outcome.failure);
    }
    return outcome;
  }
}

final searchRouterProvider = Provider<SearchRouter>(SearchRouter.new);

/// Per-message search record, so the transcript can show its sources and the
/// reader can tell a searched answer from an unaided one.
final messageSearchProvider = FutureProvider.family<SearchBundle?, String>((
  ref,
  messageId,
) async {
  final db = ref.watch(databaseProvider);
  final row = await (db.select(
    db.messages,
  )..where((m) => m.id.equals(messageId))).getSingleOrNull();
  final raw = row?.searchJson;
  return SearchBundle.decode(raw);
});

/// Writes the search record onto a message once the answer is stored.
Future<void> attachSearchBundle(
  AppDatabase db,
  String messageId,
  SearchBundle? bundle,
) async {
  await (db.update(db.messages)..where((m) => m.id.equals(messageId))).write(
    MessagesCompanion(searchJson: Value(bundle?.encode())),
  );
}

/// Extracts provider citations from an accumulated streaming payload.
///
/// Providers deliver annotations either as a final JSON document or inside the
/// last chunk; callers pass whatever they captured.
List<SearchResult> citationsFromRaw(String raw) {
  if (raw.trim().isEmpty) return const [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) {
      return ServerSearchProbe.citationsFrom(decoded);
    }
  } on FormatException {
    // Not a JSON document: no citations available.
  }
  return const [];
}
