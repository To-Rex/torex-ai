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
/// Output: `store/<device>/<slug>.png`
void main() {
  setUpAll(() async => loadAppFonts());

  /// Logical size plus pixel ratio that produces exactly [pixels] wide output.
  const devices = <String, ({Size logical, double ratio})>{
    // App Store 6.7" (iPhone 15/16 Pro Max class).
    'ios_6.7': (logical: Size(430, 932), ratio: 3),
    // App Store 6.5" — second required size for older listings.
    'ios_6.5': (logical: Size(414, 896), ratio: 3),
    // Play Store phone, 9:19.5, within its 320–3840 px range.
    'android_phone': (logical: Size(412, 892), ratio: 3.5),
  };

  /// Pins the surface and returns the directory for this device.
  Future<Directory> useDevice(WidgetTester tester, String name) async {
    final device = devices[name]!;
    // Logical size stays the phone size so the layout is the real one; the
    // pixel ratio makes the captured image land on the store's exact spec.
    tester.view.physicalSize = Size(
      device.logical.width * device.ratio,
      device.logical.height * device.ratio,
    );
    tester.view.devicePixelRatio = device.ratio;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final dir = Directory('store/$name');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  Widget host(TestHarness harness, Widget child, {Locale locale = const Locale('uz')}) {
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
          text: AppTypography.textTheme(palette, 1),
        ),
        home: child,
      ),
    );
  }

  /// Seeds a believable workspace: projects, chats and a rich answer.
  Future<void> seedShowcase(TestHarness harness) async {
    final chats = harness.container.read(chatRepositoryProvider);
    final projects = harness.container.read(projectRepositoryProvider);
    final now = DateTime(2026, 11, 30, 9, 15);

    await projects.save(
      Project(
        id: 'p-design',
        name: 'Mahsulot dizayni',
        description: 'Interfeys va brend bo‘yicha ishlar',
        instructions: '',
        emoji: '🎨',
        color: 0,
        createdAt: now,
        updatedAt: now,
      ),
    );

    Future<void> chat(
      String id,
      String title,
      List<(MessageRole, String)> turns, {
      String? projectId,
      bool pinned = false,
      Duration ago = Duration.zero,
    }) async {
      final at = now.subtract(ago);
      await chats.create(
        Chat(
          id: id,
          title: title,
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
      for (final (role, content) in turns) {
        await chats.appendMessage(
          chatId: id,
          role: role,
          content: content,
          modelId: role == MessageRole.assistant
              ? 'deepseek-ai/deepseek-v4.1-flash-1017'
              : null,
          providerId: role == MessageRole.assistant ? 'deploy' : null,
        );
      }
    }

    await chat(
      'showcase',
      'Flutter’da state boshqaruvi',
      [
        (
          MessageRole.user,
          'Riverpod va Provider o‘rtasidagi farqni qisqa tushuntirib ber.',
        ),
        (
          MessageRole.assistant,
          'Riverpod — Provider’ning qayta ishlangan varianti.\n\n'
              '**Asosiy farqlar**\n\n'
              '1. Provider’lar global o‘zgaruvchi sifatida e’lon qilinadi — '
              '`BuildContext` shart emas.\n'
              '2. `watch` va `read` aniq ajratilgan, shuning uchun xatolar '
              'kompilyatsiya vaqtida ko‘rinadi.\n'
              '3. Test qilish oson: `ProviderContainer` bilan alohida izolyatsiya.\n\n'
              '```dart\n'
              'final counterProvider =\n'
              '    NotifierProvider<Counter, int>(Counter.new);\n\n'
              'class Counter extends Notifier<int> {\n'
              '  @override\n'
              '  int build() => 0;\n\n'
              '  void increment() => state = state + 1;\n'
              '}\n'
              '```\n\n'
              'Xulosa: yangi loyihalarda Riverpod tanlash kodni soddaroq qiladi.',
        ),
      ],
      pinned: true,
      ago: const Duration(minutes: 8),
    );

    await chat(
      'showcase-2',
      'API shartnomasi uchun xat',
      [
        (MessageRole.user, 'Mijozga API integratsiyasi bo‘yicha xat yozib ber.'),
        (
          MessageRole.assistant,
          'Assalomu alaykum, Aziz!\n\n'
              'Loyihamiz uchun API shartnomasini yakunladik. Hujjatni ilova '
              'qildik — 3 ish kuni ichida ko‘rib chiqing.\n\n'
              'Hurmat bilan,\nTorex jamoasi',
        ),
      ],
      projectId: 'p-design',
      ago: const Duration(hours: 3),
    );

    await chat(
      'showcase-3',
      'SQL so‘rovini tezlashtirish',
      [
        (MessageRole.user, 'Sekin JOIN so‘rovini qanday tezlashtiraman?'),
        (
          MessageRole.assistant,
          'Avval `EXPLAIN ANALYZE` bilan rejani ko‘ring. Eng ko‘p uchraydigan '
              'sabab — indeks yo‘q ustun bo‘yicha filtr.',
        ),
      ],
      ago: const Duration(days: 1, hours: 2),
    );
  }

  Future<TestHarness> showcaseHarness({
    Locale locale = const Locale('uz'),
    bool seed = true,
  }) async {
    final harness = await TestHarness.create(seedChats: false, locale: locale);
    // Deploy must look configured so no "key missing" badge is visible.
    await harness.container
        .read(providerKeysProvider.notifier)
        .save('deploy', 'sk-showcase');
    if (seed) await seedShowcase(harness);
    return harness;
  }

  /// One test per screenshot keeps every harness scoped to a single widget
  /// tree, which is what avoids leaking timers between captures.
  for (final device in devices.keys) {
    testWidgets('store · $device · home', (tester) async {
      final dir = await useDevice(tester, device);
      final harness = await showcaseHarness();
      addTearDown(harness.dispose);
      await tester.pumpWidget(host(harness, const HomeScreen()));
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      await capturePng(tester, '${dir.path}/01_home.png');
    });

    testWidgets('store · $device · chat', (tester) async {
      final dir = await useDevice(tester, device);
      final harness = await showcaseHarness();
      addTearDown(harness.dispose);
      await tester.pumpWidget(
        host(
          harness,
          ChatScreen(chatId: 'showcase', onBack: () {}, onOpenDrawer: () {}),
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, 1200));
      await tester.pumpAndSettle();
      await capturePng(tester, '${dir.path}/02_chat.png');
    });

    testWidgets('store · $device · projects', (tester) async {
      final dir = await useDevice(tester, device);
      final harness = await showcaseHarness();
      addTearDown(harness.dispose);
      await tester.pumpWidget(host(harness, const ProjectsScreen()));
      await tester.pumpAndSettle();
      await capturePng(tester, '${dir.path}/03_projects.png');
    });

    testWidgets('store · $device · privacy', (tester) async {
      final dir = await useDevice(tester, device);
      final harness = await showcaseHarness(seed: false);
      addTearDown(harness.dispose);
      await tester.pumpWidget(host(harness, const PrivacyPolicyScreen()));
      await tester.pumpAndSettle();
      await capturePng(tester, '${dir.path}/04_privacy.png');
    });

    testWidgets('store · $device · home english', (tester) async {
      final dir = await useDevice(tester, device);
      final harness = await showcaseHarness(locale: const Locale('en'));
      addTearDown(harness.dispose);
      await tester.pumpWidget(
        host(harness, const HomeScreen(), locale: const Locale('en')),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      await capturePng(tester, '${dir.path}/05_home_en.png');
    });
  }
}
