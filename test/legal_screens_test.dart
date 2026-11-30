@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/core/localization/l10n/app_localizations.dart';
import 'package:torex_ai/core/providers/app_providers.dart';
import 'package:torex_ai/core/theme/app_theme.dart';
import 'package:torex_ai/core/theme/palette.dart';
import 'package:torex_ai/core/theme/typography.dart';
import 'package:torex_ai/features/chat/presentation/home_screen.dart';
import 'package:torex_ai/features/legal/presentation/legal_screens.dart';
import 'package:torex_ai/features/reports/data/report_repository.dart';
import 'package:torex_ai/features/reports/presentation/report_sheet.dart';

import 'support/golden_harness.dart';
import 'support/test_harness.dart';

/// Design references for the store-compliance surfaces.
void main() {
  setUpAll(() async => loadAppFonts());

  Widget host(TestHarness harness, Widget child) {
    final palette = Palette.light(AppAccent.saffron);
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

  testWidgets('screenshot: AI notice', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: false);
    addTearDown(harness.dispose);

    await tester.pumpWidget(
      host(
        harness,
        const Scaffold(
          backgroundColor: Color(0xFF000000),
          body: Align(
            alignment: Alignment.bottomCenter,
            child: MediaQuery(
              data: MediaQueryData(size: Size(402, 874)),
              child: AiNoticeSheet(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('AI javoblari xato bo‘lishi mumkin'), findsOneWidget);
    await expectLater(
      find.byType(AiNoticeSheet),
      matchesGoldenFile('screenshots/ai_notice.png'),
    );
  });

  testWidgets('screenshot: privacy policy', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: false);
    addTearDown(harness.dispose);

    await tester.pumpWidget(host(harness, const PrivacyPolicyScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Maxfiylik siyosati'), findsOneWidget);
    expect(find.text('Suhbatlar faqat qurilmada'), findsOneWidget);
    await expectLater(
      find.byType(PrivacyPolicyScreen),
      matchesGoldenFile('screenshots/privacy_policy.png'),
    );
  });

  testWidgets('screenshot: report sheet', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: false);
    addTearDown(harness.dispose);

    await tester.pumpWidget(
      host(
        harness,
        const Scaffold(
          backgroundColor: Color(0xFF000000),
          body: Align(
            alignment: Alignment.bottomCenter,
            child: ReportAnswerSheet(
              chatId: 'c1',
              messageId: 'm1',
              answer: 'Shubhali javob matni',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Shikoyat qilish'), findsOneWidget);
    await expectLater(
      find.byType(ReportAnswerSheet),
      matchesGoldenFile('screenshots/report_sheet.png'),
    );
  });

  testWidgets('screenshot: report history', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: false);
    addTearDown(harness.dispose);

    await harness.container.read(reportRepositoryProvider).save(
      chatId: 'c1',
      messageId: 'm1',
      reason: ReportReason.harmful,
      answer: 'Bu javob xavfli maslahat berdi.',
      note: 'tekshirib ko‘ring',
      // Pinned so the date in the tile never drifts between runs.
      createdAt: frozenNow,
    );

    await tester.pumpWidget(host(harness, const ReportsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Shikoyatlar tarixi'), findsOneWidget);
    await expectLater(
      find.byType(ReportsScreen),
      matchesGoldenFile('screenshots/report_history.png'),
    );
  });

  testWidgets('the AI notice appears before the first chat', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: false);
    addTearDown(harness.dispose);

    expect(
      harness.container.read(appSettingsProvider).aiNoticeSeen,
      isFalse,
    );

    await tester.pumpWidget(host(harness, const HomeScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Birinchi suhbatni boshlash'));
    await tester.pumpAndSettle();

    expect(find.text('AI javoblari xato bo‘lishi mumkin'), findsOneWidget);

    await tester.tap(find.text('Tushundim'));
    await tester.pumpAndSettle();

    expect(
      harness.container.read(appSettingsProvider).aiNoticeSeen,
      isTrue,
    );
  });
}
