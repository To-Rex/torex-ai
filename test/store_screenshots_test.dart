@Tags(['store'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/core/localization/l10n/app_localizations.dart';
import 'package:torex_ai/core/providers/app_providers.dart';
import 'package:torex_ai/core/theme/app_theme.dart';
import 'package:torex_ai/core/theme/palette.dart';
import 'package:torex_ai/core/theme/typography.dart';
import 'package:torex_ai/features/chat/domain/chat_models.dart';
import 'package:torex_ai/features/chat/presentation/chat_providers.dart';
import 'package:torex_ai/features/chat/presentation/chat_screen.dart';
import 'package:torex_ai/features/chat/presentation/home_screen.dart';
import 'package:torex_ai/features/legal/presentation/legal_screens.dart';
import 'package:torex_ai/features/projects/data/project_repository.dart';
import 'package:torex_ai/features/projects/presentation/projects_screen.dart';

import 'support/golden_harness.dart';
import 'support/test_harness.dart';

/// Renders the marketing screenshots at the exact pixel sizes each store
/// requires, so they can be uploaded without any post-processing.
///
///   flutter test test/store_screenshots_test.dart
///
/// Output:
/// - `store/<ios device>/<slug>.png` — App Store kadrlari, to'g'ridan-to'g'ri;
/// - `store/raw/android/<til>/<slug>.png` — Google Play uchun xom ekranlar.
///   Play 2:1 dan uzun rasmni qabul qilmaydi, shuning uchun ular Kadr Studio
///   (`store/kadr.json`) orqali 1080×1920 do'kon kadriga aylantiriladi.
void main() {
  setUpAll(() async => loadAppFonts());

  /// Logical size plus pixel ratio that produces exactly [pixels] wide output.
  /// [top]/[bottom] — status bar va navigatsiya paneli uchun joy (logik pt/dp).
  const devices =
      <String, ({Size logical, double ratio, double top, double bottom})>{
        // App Store 6.7" (iPhone 15/16 Pro Max class).
        'ios_6.7': (logical: Size(430, 932), ratio: 3, top: 0, bottom: 0),
        // App Store 6.5" — second required size for older listings.
        'ios_6.5': (logical: Size(414, 896), ratio: 3, top: 0, bottom: 0),
        // Kadr Studio'ning ramkasiz Android ekrani: 1080×2268 px (~2.1:1).
        // Status bar'ni Kadr chizadi ("statusBar": "auto"), bu yerda faqat joyi.
        'android': (
          logical: Size(1080 / 2.625, 2268 / 2.625),
          ratio: 2.625,
          top: 32,
          bottom: 24,
        ),
      };

  /// Pins the surface and returns the directory for this device.
  Future<Directory> useDevice(
    WidgetTester tester,
    String name, {
    String? locale,
  }) async {
    final device = devices[name]!;
    // Logical size stays the phone size so the layout is the real one; the
    // pixel ratio makes the captured image land on the store's exact spec.
    tester.view.physicalSize = Size(
      (device.logical.width * device.ratio).roundToDouble(),
      (device.logical.height * device.ratio).roundToDouble(),
    );
    tester.view.devicePixelRatio = device.ratio;
    final inset = FakeViewPadding(
      top: device.top * device.ratio,
      bottom: device.bottom * device.ratio,
    );
    tester.view.padding = inset;
    tester.view.viewPadding = inset;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);

    final dir = Directory(
      locale == null ? 'store/$name' : 'store/raw/$name/$locale',
    );
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  Widget host(
    TestHarness harness,
    Widget child, {
    Locale locale = const Locale('uz'),
  }) {
    final palette = Palette.light(AppAccent.saffron);
    return UncontrolledProviderScope(
      container: harness.container,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: AppTheme.build(
          palette: palette,
          // Testda tizim shrifti yo'q: emoji'lar uchun Noto Color Emoji,
          // display (serif) uchun avvalgidek Inter.
          text: AppTypography.textTheme(palette, 1).apply(
            fontFamilyFallback: [...AppTypography.displayFallback, emojiFamily],
          ),
        ),
        home: child,
      ),
    );
  }

  /// Seeds a believable workspace: projects, chats and a rich answer.
  /// Matnlar [locale] tilida, shunda har til kadrida ilova o'z tilida ko'rinadi.
  Future<void> seedShowcase(TestHarness harness, String locale) async {
    final copy = _showcaseCopy[locale]!;
    final chats = harness.container.read(chatRepositoryProvider);
    final projects = harness.container.read(projectRepositoryProvider);
    final now = DateTime(2026, 11, 30, 9, 15);

    await projects.save(
      Project(
        id: 'p-design',
        name: copy.projectName,
        description: copy.projectDescription,
        instructions: '',
        emoji: '🎨',
        color: 0,
        createdAt: now,
        updatedAt: now,
      ),
    );
    for (final (i, (emoji, name, description)) in copy.extraProjects.indexed) {
      await projects.save(
        Project(
          id: 'p-extra-$i',
          name: name,
          description: description,
          instructions: '',
          emoji: emoji,
          color: i + 1,
          createdAt: now.subtract(Duration(days: i + 1)),
          updatedAt: now.subtract(Duration(days: i + 1)),
        ),
      );
    }

    Future<void> chat(
      String id,
      _ShowcaseChat content, {
      String? projectId,
      bool pinned = false,
      Duration ago = Duration.zero,
    }) async {
      final at = now.subtract(ago);
      await chats.create(
        Chat(
          id: id,
          title: content.title,
          providerId: 'deploy',
          modelId: 'deepseek-ai/deepseek-v4.1-flash-1017',
          systemPrompt: '',
          pinned: pinned,
          archived: false,
          createdAt: at,
          updatedAt: at,
          lastMessageAt: at,
          projectId: projectId,
        ),
      );
      for (final (role, text) in [
        (MessageRole.user, content.question),
        (MessageRole.assistant, content.answer),
      ]) {
        await chats.appendMessage(
          chatId: id,
          role: role,
          content: text,
          modelId: role == MessageRole.assistant
              ? 'deepseek-ai/deepseek-v4.1-flash-1017'
              : null,
          providerId: role == MessageRole.assistant ? 'deploy' : null,
        );
      }
    }

    await chat(
      'showcase',
      copy.state,
      pinned: true,
      ago: const Duration(minutes: 8),
    );
    await chat(
      'showcase-2',
      copy.letter,
      projectId: 'p-design',
      ago: const Duration(hours: 3),
    );
    await chat(
      'showcase-3',
      copy.sql,
      projectId: 'p-extra-0',
      ago: const Duration(days: 1, hours: 2),
    );
  }

  Future<TestHarness> showcaseHarness({
    String locale = 'uz',
    bool seed = true,
  }) async {
    final harness = await TestHarness.create(
      seedChats: false,
      locale: Locale(locale),
    );
    // Deploy must look configured so no "key missing" badge is visible.
    await harness.container
        .read(providerKeysProvider.notifier)
        .save('deploy', 'sk-showcase');
    if (seed) await seedShowcase(harness, locale);
    return harness;
  }

  /// Bitta qurilma va til uchun to'rt asosiy ekran. [locale] berilsa, ekranlar
  /// `store/raw/<device>/<locale>/` ga yoziladi (Kadr Studio manbasi).
  void scenes(String device, {String? locale}) {
    final lang = locale ?? 'uz';
    final label = locale == null ? device : '$device · $locale';
    Widget app(TestHarness h, Widget child) =>
        host(h, child, locale: Locale(lang));

    testWidgets('store · $label · home', (tester) async {
      final dir = await useDevice(tester, device, locale: locale);
      final harness = await showcaseHarness(locale: lang);
      addTearDown(harness.dispose);
      await tester.pumpWidget(app(harness, const HomeScreen()));
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      await capturePng(tester, '${dir.path}/01_home.png');
    });

    testWidgets('store · $label · chat', (tester) async {
      final dir = await useDevice(tester, device, locale: locale);
      final harness = await showcaseHarness(locale: lang);
      addTearDown(harness.dispose);
      await tester.pumpWidget(
        app(
          harness,
          ChatScreen(chatId: 'showcase', onBack: () {}, onOpenDrawer: () {}),
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, 1200));
      await tester.pumpAndSettle();
      await capturePng(tester, '${dir.path}/02_chat.png');
    });

    testWidgets('store · $label · projects', (tester) async {
      final dir = await useDevice(tester, device, locale: locale);
      final harness = await showcaseHarness(locale: lang);
      addTearDown(harness.dispose);
      await tester.pumpWidget(app(harness, const ProjectsScreen()));
      await tester.pumpAndSettle();
      await capturePng(tester, '${dir.path}/03_projects.png');
    });

    testWidgets('store · $label · privacy', (tester) async {
      final dir = await useDevice(tester, device, locale: locale);
      final harness = await showcaseHarness(locale: lang, seed: false);
      addTearDown(harness.dispose);
      await tester.pumpWidget(app(harness, const PrivacyPolicyScreen()));
      await tester.pumpAndSettle();
      await capturePng(tester, '${dir.path}/04_privacy.png');
    });
  }

  /// One test per screenshot keeps every harness scoped to a single widget
  /// tree, which is what avoids leaking timers between captures.
  for (final device in ['ios_6.7', 'ios_6.5']) {
    scenes(device);

    testWidgets('store · $device · home english', (tester) async {
      final dir = await useDevice(tester, device);
      final harness = await showcaseHarness(locale: 'en');
      addTearDown(harness.dispose);
      await tester.pumpWidget(
        host(harness, const HomeScreen(), locale: const Locale('en')),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      await capturePng(tester, '${dir.path}/05_home_en.png');
    });
  }

  for (final locale in _showcaseCopy.keys) {
    scenes('android', locale: locale);
  }
}

class _ShowcaseChat {
  const _ShowcaseChat(this.title, this.question, this.answer);

  final String title;
  final String question;
  final String answer;
}

class _ShowcaseCopy {
  const _ShowcaseCopy({
    required this.projectName,
    required this.projectDescription,
    required this.state,
    required this.letter,
    required this.sql,
    required this.extraProjects,
  });

  final String projectName;
  final String projectDescription;
  final _ShowcaseChat state;
  final _ShowcaseChat letter;
  final _ShowcaseChat sql;

  /// Loyihalar ekrani bo'sh ko'rinmasligi uchun: (emoji, nom, tavsif).
  final List<(String, String, String)> extraProjects;
}

const _riverpodCode =
    '```dart\n'
    'final counterProvider =\n'
    '    NotifierProvider<Counter, int>(Counter.new);\n\n'
    'class Counter extends Notifier<int> {\n'
    '  @override\n'
    '  int build() => 0;\n\n'
    '  void increment() => state = state + 1;\n'
    '}\n'
    '```';

const _showcaseCopy = <String, _ShowcaseCopy>{
  'uz': _ShowcaseCopy(
    projectName: 'Mahsulot dizayni',
    projectDescription: 'Interfeys va brend bo‘yicha ishlar',
    state: _ShowcaseChat(
      'Flutter’da state boshqaruvi',
      'Riverpod va Provider o‘rtasidagi farqni qisqa tushuntirib ber.',
      'Riverpod — Provider’ning qayta ishlangan varianti.\n\n'
          '**Asosiy farqlar**\n\n'
          '1. Provider’lar global o‘zgaruvchi sifatida e’lon qilinadi — '
          '`BuildContext` shart emas.\n'
          '2. `watch` va `read` aniq ajratilgan, shuning uchun xatolar '
          'kompilyatsiya vaqtida ko‘rinadi.\n'
          '3. Test qilish oson: `ProviderContainer` bilan alohida izolyatsiya.\n\n'
          '$_riverpodCode\n\n'
          'Xulosa: yangi loyihalarda Riverpod tanlash kodni soddaroq qiladi.',
    ),
    letter: _ShowcaseChat(
      'API shartnomasi uchun xat',
      'Mijozga API integratsiyasi bo‘yicha xat yozib ber.',
      'Assalomu alaykum, Aziz!\n\n'
          'Loyihamiz uchun API shartnomasini yakunladik. Hujjatni ilova '
          'qildik — 3 ish kuni ichida ko‘rib chiqing.\n\n'
          'Hurmat bilan,\nTorex jamoasi',
    ),
    sql: _ShowcaseChat(
      'SQL so‘rovini tezlashtirish',
      'Sekin JOIN so‘rovini qanday tezlashtiraman?',
      'Avval `EXPLAIN ANALYZE` bilan rejani ko‘ring. Eng ko‘p uchraydigan '
          'sabab — indeks yo‘q ustun bo‘yicha filtr.',
    ),
    extraProjects: [
      ('🛠️', 'Backend API', 'Server, baza va integratsiyalar'),
      ('📚', 'O‘qish rejasi', 'Kitoblar va kurslar bo‘yicha qaydlar'),
    ],
  ),
  'ru': _ShowcaseCopy(
    projectName: 'Дизайн продукта',
    projectDescription: 'Работа над интерфейсом и брендом',
    state: _ShowcaseChat(
      'Управление состоянием во Flutter',
      'Коротко объясни разницу между Riverpod и Provider.',
      'Riverpod — переработанная версия Provider.\n\n'
          '**Основные отличия**\n\n'
          '1. Провайдеры объявляются как глобальные переменные — '
          '`BuildContext` не нужен.\n'
          '2. `watch` и `read` чётко разделены, поэтому ошибки '
          'видны ещё при компиляции.\n'
          '3. Легко тестировать: изоляция через `ProviderContainer`.\n\n'
          '$_riverpodCode\n\n'
          'Итог: в новых проектах Riverpod делает код проще.',
    ),
    letter: _ShowcaseChat(
      'Письмо по API-договору',
      'Напиши клиенту письмо об интеграции API.',
      'Здравствуйте, Азиз!\n\n'
          'Мы завершили API-договор для нашего проекта. Документ во '
          'вложении — просим ознакомиться в течение 3 рабочих дней.\n\n'
          'С уважением,\nкоманда Torex',
    ),
    sql: _ShowcaseChat(
      'Ускорение SQL-запроса',
      'Как ускорить медленный JOIN-запрос?',
      'Сначала посмотрите план через `EXPLAIN ANALYZE`. Самая частая '
          'причина — фильтр по столбцу без индекса.',
    ),
    extraProjects: [
      ('🛠️', 'Backend API', 'Сервер, база данных и интеграции'),
      ('📚', 'План обучения', 'Заметки по книгам и курсам'),
    ],
  ),
  'en': _ShowcaseCopy(
    projectName: 'Product design',
    projectDescription: 'Interface and brand work',
    state: _ShowcaseChat(
      'State management in Flutter',
      'Briefly explain the difference between Riverpod and Provider.',
      'Riverpod is a reworked take on Provider.\n\n'
          '**Key differences**\n\n'
          '1. Providers are declared as global variables — no '
          '`BuildContext` needed.\n'
          '2. `watch` and `read` are clearly separated, so mistakes '
          'show up at compile time.\n'
          '3. Easy to test: isolate everything with a `ProviderContainer`.\n\n'
          '$_riverpodCode\n\n'
          'Bottom line: on new projects Riverpod keeps the code simpler.',
    ),
    letter: _ShowcaseChat(
      'Email about the API contract',
      'Write the client an email about the API integration.',
      'Hello Aziz,\n\n'
          'We have finalised the API contract for the project. The document '
          'is attached — please review it within 3 business days.\n\n'
          'Best regards,\nThe Torex team',
    ),
    sql: _ShowcaseChat(
      'Speeding up a SQL query',
      'How do I speed up a slow JOIN query?',
      'Start by checking the plan with `EXPLAIN ANALYZE`. The most common '
          'cause is filtering on a column without an index.',
    ),
    extraProjects: [
      ('🛠️', 'Backend API', 'Server, database and integrations'),
      ('📚', 'Reading plan', 'Notes on books and courses'),
    ],
  ),
};
