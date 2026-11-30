@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:torex_ai/core/providers/app_providers.dart';
import 'package:torex_ai/features/chat/presentation/chat_screen.dart';
import 'package:torex_ai/features/chat/presentation/home_screen.dart';
import 'package:torex_ai/features/projects/presentation/projects_screen.dart';
import 'package:torex_ai/features/providers/presentation/providers_screen.dart';
import 'package:torex_ai/features/search/presentation/search_screen.dart';
import 'package:torex_ai/features/settings/domain/app_settings.dart';
import 'package:torex_ai/features/settings/presentation/settings_screen.dart';
import 'support/golden_harness.dart';
import 'support/test_harness.dart';



/// Design-review screenshots. Run with:
///   flutter test test/screenshots_test.dart --update-goldens
void main() {
  setUpAll(() async {
    await loadAppFonts();
  });

  Future<TestHarness> harness({bool seed = true, Locale? locale}) async {
    return TestHarness.create(
      seedChats: seed,
      locale: locale,
    );
  }

  testWidgets('screenshot: home', (tester) async {
    usePhoneSurface(tester);
    final h = await harness();
    addTearDown(h.dispose);
    await tester.pumpWidget(h.app(const HomeScreen()));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    await expectLater(
      find.byType(HomeScreen),
      matchesGoldenFile('screenshots/home.png'),
    );
  });

  testWidgets('screenshot: chat thread', (tester) async {
    usePhoneSurface(tester);
    final h = await harness();
    addTearDown(h.dispose);
    await tester.pumpWidget(
      h.app(
        ChatScreen(
          chatId: 'chat-1',
          onBack: () {},
          onOpenDrawer: () {},
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    await expectLater(
      find.byType(ChatScreen),
      matchesGoldenFile('screenshots/chat.png'),
    );
  });

  testWidgets('screenshot: settings', (tester) async {
    usePhoneSurface(tester);
    final h = await harness(seed: false);
    addTearDown(h.dispose);
    await tester.pumpWidget(h.app(const SettingsScreen()));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(SettingsScreen),
      matchesGoldenFile('screenshots/settings.png'),
    );
  });

  testWidgets('screenshot: providers', (tester) async {
    usePhoneSurface(tester);
    final h = await harness(seed: false);
    addTearDown(h.dispose);
    await tester.pumpWidget(h.app(const ProvidersScreen()));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(ProvidersScreen),
      matchesGoldenFile('screenshots/providers.png'),
    );
  });

  testWidgets('screenshot: projects', (tester) async {
    usePhoneSurface(tester);
    final h = await harness();
    addTearDown(h.dispose);
    await tester.pumpWidget(h.app(const ProjectsScreen()));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(ProjectsScreen),
      matchesGoldenFile('screenshots/projects.png'),
    );
  });

  testWidgets('screenshot: search', (tester) async {
    usePhoneSurface(tester);
    final h = await harness();
    addTearDown(h.dispose);
    await tester.pumpWidget(h.app(const SearchScreen()));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(SearchScreen),
      matchesGoldenFile('screenshots/search.png'),
    );
  });

  testWidgets('screenshot: home in dark palette', (tester) async {
    usePhoneSurface(tester);
    final h = await harness();
    addTearDown(h.dispose);
    // Switch theme through the controller before pumping.
    final container = h.container;
    await container
        .read(appSettingsProvider.notifier)
        .update((s) => s.copyWith(themeMode: AppThemeMode.dark));
    await tester.pumpWidget(h.app(const HomeScreen()));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    await expectLater(
      find.byType(HomeScreen),
      matchesGoldenFile('screenshots/home_dark.png'),
    );
  });
}
