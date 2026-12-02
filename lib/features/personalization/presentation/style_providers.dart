import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../chat/domain/chat_models.dart';
import '../domain/style_analyzer.dart';
import '../domain/style_profile.dart';

/// How the profile is kept up to date.
///
/// Recomputing on every message would be wasteful and would make the profile
/// twitchy; instead it is refreshed when new turns have accumulated, and the
/// reader can force it from the profile screen.
class StyleController extends Notifier<StyleProfile> {
  @override
  StyleProfile build() {
    final settings = ref.watch(appSettingsProvider);
    return StyleProfile.decode(settings.styleProfileJson) ??
        StyleProfile.empty;
  }

  /// Recomputes from the local database and stores the result.
  ///
  /// Returns null when learning is switched off or there is not enough data,
  /// so the caller can explain why rather than showing a stale profile.
  Future<StyleProfile?> refresh({bool force = false}) async {
    final settings = ref.read(appSettingsProvider);
    if (!settings.styleLearning && !force) return null;

    final turns = await _collectTurns();
    final profile = StyleAnalyzer.analyse(
      turns,
      fallbackLanguage: settings.languageCode,
    );

    if (profile.isEmpty) {
      await _store(StyleProfile.empty, guide: '');
      state = StyleProfile.empty;
      return null;
    }

    await _store(profile, guide: profile.guide);
    state = profile;
    return profile;
  }

  /// Recomputes only when the stored profile is missing or has gone stale.
  ///
  /// Called before a reply is built, so the guide is present without the user
  /// having to visit the settings screen first.
  Future<String> guideFor(String chatId) async {
    final settings = ref.read(appSettingsProvider);
    if (!settings.styleLearning) return '';

    // Recomputed at most once an hour, or when there is no profile yet.
    final current = StyleProfile.decode(settings.styleProfileJson);
    final stale =
        current == null ||
        DateTime.now().difference(current.computedAt).inHours >= 6;

    if (!stale) return settings.styleGuide;

    final profile = await refresh(force: true);
    return profile?.guide ?? settings.styleGuide;
  }

  /// Recomputes in the background after new material has arrived.
  ///
  /// The threshold keeps a long conversation from triggering a full pass on
  /// every message.
  Future<void> noteNewTurns() async {
    if (!ref.read(appSettingsProvider).styleLearning) return;
    final current = StyleProfile.decode(
      ref.read(appSettingsProvider).styleProfileJson,
    );

    final count = await _countUserTurns();
    if (current == null) {
      // Enough material at all? The analyser decides; this just avoids running
      // it for the first couple of messages.
      if (count >= StyleAnalyzer.minSamples) await refresh(force: true);
      return;
    }
    if (count >= current.sampleSize + 15) await refresh(force: true);
  }

  /// Turns learning off and erases what was learned.
  Future<void> disableAndErase() async {
    await ref
        .read(appSettingsProvider.notifier)
        .update(
          (s) => s.copyWith(
            styleLearning: false,
            styleGuide: '',
            styleProfileJson: '',
          ),
        );
    state = StyleProfile.empty;
  }

  Future<void> enable() async {
    await ref
        .read(appSettingsProvider.notifier)
        .update((s) => s.copyWith(styleLearning: true));
    await refresh(force: true);
  }

  /// Lets the reader replace the generated guide with their own wording.
  Future<void> saveGuide(String guide) async {
    final trimmed = guide.trim();
    await ref
        .read(appSettingsProvider.notifier)
        .update((s) => s.copyWith(styleGuide: trimmed));
    final current = StyleProfile.decode(
      ref.read(appSettingsProvider).styleProfileJson,
    );
    if (current != null) {
      state = StyleProfile(
        traits: current.traits,
        guide: trimmed,
        sampleSize: current.sampleSize,
        computedAt: current.computedAt,
        languageCode: current.languageCode,
        topics: current.topics,
      );
    }
  }

  Future<void> _store(StyleProfile profile, {required String guide}) {
    return ref
        .read(appSettingsProvider.notifier)
        .update(
          (s) => s.copyWith(
            styleProfileJson: profile.isEmpty ? '' : profile.encode(),
            styleGuide: guide,
          ),
        );
  }

  Future<List<StyleInput>> _collectTurns() async {
    final db = ref.read(databaseProvider);
    final rows = await db.allMessageRows(limit: 2000);
    final settings = ref.read(appSettingsProvider);
    return [
      for (final row in rows)
        if (row.role == MessageRole.user.wire)
          StyleInput(
            text: row.content,
            createdAt: row.createdAt,
            languageHint: settings.languageCode,
          ),
    ];
  }

  Future<int> _countUserTurns() async {
    final db = ref.read(databaseProvider);
    final rows = await db.customSelect(
      "SELECT COUNT(*) AS c FROM messages WHERE role = 'user'",
    ).get();
    return rows.first.read<int>('c');
  }
}

final styleControllerProvider =
    NotifierProvider<StyleController, StyleProfile>(StyleController.new);

/// The guide in its current form, for the settings row preview.
final styleGuideProvider = Provider<String>((ref) {
  return ref.watch(appSettingsProvider).styleGuide;
});
