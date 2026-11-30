import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:torex_ai/core/localization/l10n/app_localizations.dart';
import 'package:torex_ai/core/providers/app_providers.dart';
import 'package:torex_ai/core/theme/app_theme.dart';
import 'package:torex_ai/core/theme/palette.dart';
import 'package:torex_ai/core/theme/typography.dart';
import 'package:torex_ai/features/settings/domain/app_settings.dart';
import 'package:torex_ai/features/settings/presentation/settings_screen.dart';
import '../support/golden_harness.dart';
import '../support/test_harness.dart';



/// Proves the two mandatory behaviours: language and theme switch instantly,
/// with no restart, and both are driven purely by state.
void main() {
  setUpAll(() async => loadAppFonts());

  /// A shell that rebuilds the MaterialApp from the live settings state, just
  /// like the real app does.
  Widget live(TestHarness harness) {
    return UncontrolledProviderScope(
      container: harness.container,
      child: Consumer(
        builder: (context, ref, _) {
          final settings = ref.watch(appSettingsProvider);
          final palette = switch (settings.themeMode) {
            AppThemeMode.light => Palette.light(settings.accent),
            AppThemeMode.dark => Palette.dark(settings.accent),
            AppThemeMode.night => Palette.night(settings.accent),
            AppThemeMode.system => Palette.light(settings.accent),
          };
          return MaterialApp(
            locale: settings.locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: AppTheme.build(
              palette: palette,
              text: AppTypography.textTheme(palette, settings.textSize.scale),
            ),
            home: const SettingsScreen(),
          );
        },
      ),
    );
  }

  testWidgets('language switches live: uz → ru → en → uz', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: false);
    addTearDown(harness.dispose);

    await tester.pumpWidget(live(harness));
    await tester.pumpAndSettle();
    expect(find.text('Sozlamalar'), findsOneWidget);

    Future<void> switchTo(String code, String expectedTitle) async {
      await harness.container
          .read(appSettingsProvider.notifier)
          .setLanguage(code);
      await tester.pumpAndSettle();
      expect(
        find.text(expectedTitle),
        findsOneWidget,
        reason: 'after switching to $code',
      );
    }

    await switchTo('ru', 'Настройки');
    await switchTo('en', 'Settings');
    await switchTo('uz', 'Sozlamalar');
  });

  testWidgets('theme switches live and repaints with the new palette',
      (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: false);
    addTearDown(harness.dispose);

    await tester.pumpWidget(live(harness));
    await tester.pumpAndSettle();

    Palette current() {
      final context = tester.element(find.byType(SettingsScreen));
      return Theme.of(context).extension<Palette>()!;
    }

    expect(current().isLight, isTrue);

    await harness.container
        .read(appSettingsProvider.notifier)
        .setThemeMode(AppThemeMode.dark);
    await tester.pumpAndSettle();
    expect(current().isLight, isFalse);
    expect(current().background, Palette.dark(AppAccent.saffron).background);

    await harness.container
        .read(appSettingsProvider.notifier)
        .setThemeMode(AppThemeMode.night);
    await tester.pumpAndSettle();
    expect(current().background, const Color(0xFF000000));

    await harness.container
        .read(appSettingsProvider.notifier)
        .setThemeMode(AppThemeMode.light);
    await tester.pumpAndSettle();
    expect(current().isLight, isTrue);
  });

  testWidgets('accent switch changes the palette colour', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: false);
    addTearDown(harness.dispose);

    await tester.pumpWidget(live(harness));
    await tester.pumpAndSettle();

    await harness.container
        .read(appSettingsProvider.notifier)
        .setAccent(AppAccent.emerald);
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(SettingsScreen));
    expect(
      Theme.of(context).extension<Palette>()!.accent,
      AppAccent.emerald.seed,
    );
  });

  testWidgets('text size preference scales the type ramp', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: false);
    addTearDown(harness.dispose);

    await tester.pumpWidget(live(harness));
    await tester.pumpAndSettle();

    final before = Theme.of(
      tester.element(find.byType(SettingsScreen)),
    ).textTheme.bodyMedium!.fontSize!;

    await harness.container
        .read(appSettingsProvider.notifier)
        .update((s) => s.copyWith(textSize: TextSizePreference.large));
    await tester.pumpAndSettle();

    final after = Theme.of(
      tester.element(find.byType(SettingsScreen)),
    ).textTheme.bodyMedium!.fontSize!;
    expect(after, greaterThan(before));
  });
}
