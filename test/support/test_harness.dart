import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:torex_ai/core/database/app_database.dart';
import 'package:torex_ai/core/localization/l10n/app_localizations.dart';
import 'package:torex_ai/core/providers/app_providers.dart';
import 'package:torex_ai/core/security/secure_key_store.dart';
import 'package:torex_ai/core/theme/app_theme.dart';
import 'package:torex_ai/core/theme/palette.dart';
import 'package:torex_ai/core/theme/typography.dart';
import 'package:torex_ai/core/time/clock.dart';
import 'package:torex_ai/features/chat/domain/chat_models.dart';
import 'package:torex_ai/features/chat/presentation/chat_providers.dart';
import 'package:torex_ai/features/projects/data/project_repository.dart';
import 'package:torex_ai/features/settings/domain/app_settings.dart';
import 'package:torex_ai/features/settings/presentation/stats_screen.dart';
import 'package:torex_ai/features/sharing/data/share_receiver.dart';


/// Fixed "now" shared by every harness instance. Seed data is created relative
/// to it, so grouping and relative timestamps are deterministic.
final frozenNow = DateTime(2026, 5, 12, 15, 30);

/// A test-only container with an in-memory database and optional seed data.
/// A receiver that never delivers anything, for tests and golden screenshots.
class _NoShareReceiver implements ShareReceiver {
  const _NoShareReceiver();

  @override
  Future<SharedContent?> initialShare() async => null;

  @override
  Stream<SharedContent> get stream => const Stream.empty();

  @override
  Future<void> dispose() async {}
}

class TestHarness {
  TestHarness._(this.db, this.container);

  final AppDatabase db;
  final ProviderContainer container;

  static Future<TestHarness> create({
    AppSettings settings = const AppSettings(onboardingCompleted: true),
    Locale? locale,
    bool seedChats = false,
    /// Extra overrides for the harness container, applied after the defaults.
    /// Lets a test swap a platform-backed service (text-to-speech, sharing)
    /// without reaching into the container after it is built.
    List<Object> extraOverrides = const [],
  }) async {
    final db = AppDatabase.withExecutor(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [
        ...extraOverrides.cast(),
        databaseProvider.overrideWithValue(db),
        appSettingsProvider.overrideWith(
          () => _HarnessSettings(settings.copyWith(
            languageCode: (locale ?? const Locale('uz')).languageCode,
          )),
        ),
        // The keychain has no implementation under flutter_test.
        secureKeyStoreProvider.overrideWithValue(InMemoryKeyStore()),
        // Freeze time so "12 minutes ago" never changes a golden screenshot.
        clockProvider.overrideWithValue(() => frozenNow),
        // No platform channels under flutter_test.
        statsDatabasePathProvider.overrideWithValue(() async => null),
        // The share plugin's event channel does not exist here, and its
        // failure surfaces as an uncaught async error rather than from
        // listen(); a null receiver is the honest stub.
        shareReceiverProvider.overrideWithValue(const _NoShareReceiver()),
      ],
    );

    // Materialize providers so the UI has real rows.
    await container.read(providerRepositoryProvider).seedDefaults();
    final providers = await container.read(providerRepositoryProvider).all();
    for (final provider in providers.take(3)) {
      await container
          .read(providerKeysProvider.notifier)
          .save(provider.id, 'sk-test-key');
    }
    if (seedChats) {
      await _seed(container);
    }
    return TestHarness._(db, container);
  }

  static Future<void> _seed(ProviderContainer container) async {
    final chats = container.read(chatRepositoryProvider);
    final projects = container.read(projectRepositoryProvider);

    final project = Project(
      id: 'proj-1',
      name: 'Mahsulot dizayni',
      description: 'Interfeys va brend bo‘yicha ishlar',
      instructions: 'Javoblarni qisqa va amaliy yozing.',
      emoji: '🎨',
      color: 0,
      createdAt: frozenNow,
      updatedAt: frozenNow,
    );
    await projects.save(project);

    Future<void> makeChat(
      String id,
      String title,
      List<(MessageRole, String)> messages, {
      String? projectId,
      bool pinned = false,
      Duration ago = Duration.zero,
    }) async {
      final at = frozenNow.subtract(ago);
      await chats.create(
        Chat(
          id: id,
          title: title,
          providerId: 'openai',
          modelId: 'gpt-4o',
          systemPrompt: '',
          pinned: pinned,
          archived: false,
          createdAt: at,
          updatedAt: at,
          lastMessageAt: at,
          projectId: projectId,
        ),
      );
      for (final (role, content) in messages) {
        await chats.appendMessage(
          chatId: id,
          role: role,
          content: content,
          modelId: role == MessageRole.assistant ? 'gpt-4o' : null,
          providerId: role == MessageRole.assistant ? 'openai' : null,
        );
      }
    }

    await makeChat(
      'chat-1',
      'Flutter’da state management',
      [
        (
          MessageRole.user,
          'Riverpod va Provider o‘rtasidagi farqni qisqa tushuntirib ber.',
        ),
        (
          MessageRole.assistant,
          'Riverpod — Provider’ning qayta ishlangan varianti.\n\n'
              '**Asosiy farqlar:**\n\n'
              '1. Provider’lar global o‘zgaruvchi sifatida e’lon qilinadi, `BuildContext` shart emas.\n'
              '2. Kompilyatsiya vaqtida xavfsiz — `watch`/`read` aniq ajratilgan.\n'
              '3. Test qilish oson: `ProviderContainer` bilan alohida izolyatsiya.\n\n'
              '```dart\n'
              'final counterProvider = NotifierProvider<Counter, int>(Counter.new);\n\n'
              'class Counter extends Notifier<int> {\n'
              '  @override\n'
              '  int build() => 0;\n\n'
              '  void increment() => state = state + 1;\n'
              '}\n'
              '```\n\n'
              'Xulosa: yangi loyihalarda Riverpod tanlash tavsiya etiladi — '
              'kod soddaroq va xatolar kamroq bo‘ladi.',
        ),
      ],
      pinned: true,
      ago: const Duration(minutes: 12),
    );

    await makeChat(
      'chat-2',
      'API shartnomasi uchun xat',
      [
        (MessageRole.user, 'Mijozga API integratsiyasi bo‘yicha xat yozib ber.'),
        (
          MessageRole.assistant,
          'Assalomu alaykum, Aziz!\n\n'
              'Loyihamiz uchun API shartnomasini yakunladik va quyidagi '
              'hujjatni ilova qildik. Iltimos, 3 ish kuni ichida ko‘rib chiqing.\n\n'
              'Hurmat bilan,\nTorex jamoasi',
        ),
      ],
      projectId: 'proj-1',
      ago: const Duration(hours: 5),
    );

    await makeChat(
      'chat-3',
      'SQL so‘rovlarini optimallashtirish',
      [
        (MessageRole.user, 'Sekin ishlayotgan JOIN so‘rovini qanday tezlashtiraman?'),
        (
          MessageRole.assistant,
          'Avval `EXPLAIN ANALYZE` bilan rejani ko‘ring. Ko‘p uchraydigan sabablar:\n\n'
              '- Indeks yo‘q ustunlar bo‘yicha filtr\n'
              '- `SELECT *` ortiqcha ustunlarni tortishi\n'
              '- Katta jadvallarda ketma-ket skanerlash',
        ),
      ],
      ago: const Duration(days: 1, hours: 3),
    );

    await makeChat(
      'chat-4',
      'Yangi boshlovchilar uchun Dart',
      [
        (MessageRole.user, 'Dart’da `late` qachon ishlatiladi?'),
        (
          MessageRole.assistant,
          '`late` ikki holatda kerak: qiymat keyinroq berilganda va '
              'initsializatsiya tartibiga bog‘liq bo‘lganda.',
        ),
      ],
      ago: const Duration(days: 4),
    );
  }

  Widget app(Widget home, {Locale locale = const Locale('uz')}) {
    final settings = container.read(appSettingsProvider);
    final palette = switch (settings.themeMode) {
      AppThemeMode.light => Palette.light(settings.accent),
      AppThemeMode.dark => Palette.dark(settings.accent),
      AppThemeMode.night => Palette.night(settings.accent),
      AppThemeMode.system => Palette.light(settings.accent),
    };
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: AppTheme.build(
          palette: palette,
          text: AppTypography.textTheme(palette, settings.textSize.scale),
        ),
        home: home,
      ),
    );
  }

  Future<void> dispose() async {
    container.dispose();
    // A widget may still be listening when the test body ends, and Drift's
    // `close()` waits for its streams to finish. The database is in-memory and
    // dies with the process, so fire and forget instead of hanging the suite.
    unawaited(db.close().catchError((Object _) {}));
  }
}

/// Stand-in for the platform keychain inside tests.
class InMemoryKeyStore extends SecureKeyStore {
  InMemoryKeyStore() : super();

  final Map<String, String> _values = {};

  @override
  Future<String?> read(String providerId) async => _values[providerId];

  @override
  Future<void> write(String providerId, String apiKey) async {
    if (apiKey.trim().isEmpty) {
      _values.remove(providerId);
    } else {
      _values[providerId] = apiKey;
    }
  }

  @override
  Future<void> delete(String providerId) async {
    _values.remove(providerId);
  }

  @override
  Future<Map<String, String>> readAll(Iterable<String> providerIds) async {
    return {
      for (final id in providerIds)
        if (_values.containsKey(id)) id: _values[id]!,
    };
  }

  @override
  Future<void> deleteAll() async => _values.clear();
}

class _HarnessSettings extends AppSettingsController {
  _HarnessSettings(this.initial);

  final AppSettings initial;

  @override
  AppSettings build() => initial;

  @override
  Future<void> load() async {}

  @override
  Future<void> update(AppSettings Function(AppSettings) mutate) async {
    state = mutate(state);
  }
}
