import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:torex_ai/core/database/app_database.dart';
import 'package:torex_ai/core/localization/l10n/app_localizations.dart';
import 'package:torex_ai/core/providers/app_providers.dart';
import 'package:torex_ai/core/theme/app_theme.dart';
import 'package:torex_ai/core/theme/palette.dart';
import 'package:torex_ai/core/theme/typography.dart';
import 'package:torex_ai/features/settings/domain/app_settings.dart';
import 'package:torex_ai/features/settings/presentation/settings_screen.dart';

/// Builds a widget under test with the real theme and a localized MaterialApp
/// backed by an in-memory database container.
Future<ProviderContainer> pumpApp(
  WidgetTester tester,
  Widget child, {
  Locale locale = const Locale('uz'),
}) async {
  final db = AppDatabase.withExecutor(NativeDatabase.memory());
  final container = ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(db),
      appSettingsProvider.overrideWith(() => _TestSettings(locale.languageCode)),
    ],
  );
  addTearDown(() async {
    container.dispose();
    await db.close();
  });

  final palette = Palette.light(AppAccent.saffron);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.build(
          palette: palette,
          text: AppTypography.textTheme(palette, 1),
        ),
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

class _TestSettings extends AppSettingsController {
  _TestSettings(this.languageCode);

  final String languageCode;

  @override
  @override
  AppSettings build() => AppSettingsController.seed.copyWith(languageCode: languageCode);

  @override
  Future<void> load() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('settings screen renders in Uzbek', (tester) async {
    await pumpApp(tester, const SettingsScreen());

    expect(find.text('Sozlamalar'), findsOneWidget);
    expect(find.text('KO‘RINISH'), findsOneWidget);
    expect(find.text('Til'), findsOneWidget);
    expect(find.text('O‘zbekcha'), findsOneWidget);
  });

  testWidgets('settings screen renders in Russian', (tester) async {
    await pumpApp(tester, const SettingsScreen(), locale: const Locale('ru'));

    expect(find.text('Настройки'), findsOneWidget);
    expect(find.text('ОФОРМЛЕНИЕ'), findsOneWidget);
    expect(find.text('Язык'), findsOneWidget);
    expect(find.text('Русский'), findsOneWidget);
  });

  testWidgets('settings screen renders in English', (tester) async {
    await pumpApp(tester, const SettingsScreen(), locale: const Locale('en'));

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('APPEARANCE'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
  });
}
