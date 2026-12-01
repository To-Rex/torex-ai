@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/features/settings/domain/app_settings.dart';
import 'package:torex_ai/features/settings/presentation/settings_screen.dart';
import 'package:torex_ai/features/web_search/presentation/search_providers.dart';

import 'support/golden_harness.dart';
import 'support/test_harness.dart';

/// The Web search settings section, which lives below the fold on a phone.
///
/// It is worth a screenshot of its own: the section has four rows whose labels
/// change with state (on/off, saved/missing/demo key), and the "demo key"
/// wording is the only thing telling a user that their search is running on a
/// credential they did not enter.
void main() {
  setUpAll(() async => loadAppFonts());

  Future<TestHarness> boot({
    required bool enabled,
    Map<String, String>? bundled,
    bool userKey = false,
  }) async {
    final harness = await TestHarness.create(
      settings: AppSettings(
        onboardingCompleted: true,
        webSearchEnabled: enabled,
        searchEngine: 'tavily',
      ),
      seedChats: false,
    );
    if (bundled != null) {
      harness.container
          .read(searchKeysProvider.notifier)
          .debugSeedBundled(bundled);
    }
    if (userKey) {
      await harness.container
          .read(searchKeysProvider.notifier)
          .save('tavily', 'tvly-typed-by-the-user');
    }
    return harness;
  }

  Future<void> scrollToSearch(WidgetTester tester) async {
    // Scroll by hand until the *last* row of the section is actually on screen.
    // A plain finder is not enough: ListView builds all its children, so text
    // far below the fold still matches. hitTestable() means "visible".
    final lastRow = find
        .textContaining('Provayder o‘zi qidira olmasa')
        .hitTestable();
    for (var i = 0; i < 40 && lastRow.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -300));
      await tester.pumpAndSettle();
    }
    expect(
      find.text('Qidiruv xizmati'),
      findsOneWidget,
      reason: 'the Web search section must be reachable by scrolling',
    );
  }

  testWidgets('settings: web search, running on a demo key', (tester) async {
    usePhoneSurface(tester);
    final harness = await boot(
      enabled: true,
      bundled: const {'tavily': 'tvly-bundled'},
    );
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.app(const SettingsScreen()));
    await tester.pumpAndSettle();
    await scrollToSearch(tester);

    expect(find.text('Demo kalit'), findsOneWidget);
    await expectLater(
      find.byType(SettingsScreen),
      matchesGoldenFile('screenshots/settings_web_search_demo_key.png'),
    );
  });

  testWidgets('settings: web search off and no key', (tester) async {
    usePhoneSurface(tester);
    final harness = await boot(enabled: false);
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.app(const SettingsScreen()));
    await tester.pumpAndSettle();
    await scrollToSearch(tester);

    expect(find.text('Kalit kiritilmagan'), findsWidgets);
    expect(find.text('Demo kalit'), findsNothing);
    await expectLater(
      find.byType(SettingsScreen),
      matchesGoldenFile('screenshots/settings_web_search_missing_key.png'),
    );
  });

  testWidgets('settings: the user key is labelled saved, not demo', (
    tester,
  ) async {
    usePhoneSurface(tester);
    final harness = await boot(
      enabled: true,
      bundled: const {'tavily': 'tvly-bundled'},
      userKey: true,
    );
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.app(const SettingsScreen()));
    await tester.pumpAndSettle();
    await scrollToSearch(tester);

    expect(find.text('Demo kalit'), findsNothing);
    expect(find.text('API kalit saqlandi'), findsWidgets);
  });
}
