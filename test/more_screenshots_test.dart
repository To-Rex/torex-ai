@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:torex_ai/core/localization/l10n/app_localizations.dart';
import 'package:torex_ai/core/theme/app_theme.dart';
import 'package:torex_ai/core/theme/palette.dart';
import 'package:torex_ai/core/theme/typography.dart';
import 'package:torex_ai/features/chat/presentation/home_screen.dart';
import 'package:torex_ai/features/chat/presentation/widgets/app_drawer.dart';
import 'package:torex_ai/features/onboarding/presentation/onboarding_screen.dart';
import 'package:torex_ai/features/projects/presentation/folders_screen.dart';
import 'package:torex_ai/features/settings/domain/app_settings.dart';
import 'package:torex_ai/features/settings/presentation/appearance_sheet.dart';
import 'support/golden_harness.dart';
import 'support/test_harness.dart';



/// Visual review of the surfaces that the main screenshot suite does not cover.
void main() {
  setUpAll(() async => loadAppFonts());

  Widget themed(TestHarness harness, Widget child, {AppThemeMode mode = AppThemeMode.light}) {
    final palette = switch (mode) {
      AppThemeMode.light => Palette.light(AppAccent.saffron),
      AppThemeMode.dark => Palette.dark(AppAccent.saffron),
      AppThemeMode.night => Palette.night(AppAccent.saffron),
      AppThemeMode.system => Palette.light(AppAccent.saffron),
    };
    return UncontrolledProviderScope(
      container: harness.container,
      child: MaterialApp(
        locale: const Locale('uz'),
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

  testWidgets('screenshot: onboarding language step', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: false);
    addTearDown(harness.dispose);
    await tester.pumpWidget(
      themed(harness, const OnboardingScreen()),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    await expectLater(
      find.byType(OnboardingScreen),
      matchesGoldenFile('screenshots/onboarding.png'),
    );
  });

  testWidgets('screenshot: drawer', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: true);
    addTearDown(harness.dispose);
    await tester.pumpWidget(
      themed(
        harness,
        Scaffold(
          body: AppDrawer(
            activeChatId: 'chat-1',
            onNewChat: () {},
            onOpenChat: (_) {},
            onOpenSearch: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AppDrawer),
      matchesGoldenFile('screenshots/drawer.png'),
    );
  });

  testWidgets('screenshot: folders', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: false);
    addTearDown(harness.dispose);
    await tester.pumpWidget(themed(harness, const FoldersScreen()));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(FoldersScreen),
      matchesGoldenFile('screenshots/folders.png'),
    );
  });

  testWidgets('screenshot: appearance sheet', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: false);
    addTearDown(harness.dispose);
    await tester.pumpWidget(
      themed(
        harness,
        const Scaffold(
          backgroundColor: Color(0xFF000000),
          body: AppearanceSheet(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AppearanceSheet),
      matchesGoldenFile('screenshots/appearance.png'),
    );
  });

  testWidgets('screenshot: home in night palette', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: true);
    addTearDown(harness.dispose);
    await tester.pumpWidget(
      themed(harness, const HomeScreen(), mode: AppThemeMode.night),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    await expectLater(
      find.byType(HomeScreen),
      matchesGoldenFile('screenshots/home_night.png'),
    );
  });

  testWidgets('screenshot: home with history in English', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(
      seedChats: true,
      locale: const Locale('en'),
    );
    addTearDown(harness.dispose);
    final palette = Palette.light(AppAccent.emerald);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: harness.container,
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: AppTheme.build(
            palette: palette,
            text: AppTypography.textTheme(palette, 1),
          ),
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    await expectLater(
      find.byType(HomeScreen),
      matchesGoldenFile('screenshots/home_en_emerald.png'),
    );
  });
}
