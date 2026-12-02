@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/features/bookmarks/presentation/bookmarks_screen.dart';
import 'package:torex_ai/features/chat/presentation/home_screen.dart';
import 'package:torex_ai/features/settings/presentation/settings_screen.dart';

import 'support/golden_harness.dart';
import 'support/test_harness.dart';

/// The new reader tools have to be findable, not just implemented. These pin
/// where they live: the drawer, and the Settings section that tunes them.
void main() {
  setUpAll(() async => loadAppFonts());

  testWidgets('screenshot: drawer with the reader tools', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: true);
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.app(const HomeScreen()));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));

    // Open the drawer from the header.
    await tester.tap(find.byIcon(Icons.menu_rounded).first);
    await tester.pumpAndSettle();

    expect(find.text('Saqlanganlar'), findsOneWidget);
    expect(find.text('Xarajat'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('screenshots/drawer_reader_tools.png'),
    );
  });

  testWidgets('screenshot: speech settings', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: false);
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.app(const SettingsScreen()));
    await tester.pumpAndSettle();

    // The speech group sits below the fold.
    final target = find.text('O‘qish tezligi').hitTestable();
    for (var i = 0; i < 40 && target.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -280));
      await tester.pumpAndSettle();
    }

    expect(target, findsOneWidget);
    await expectLater(
      find.byType(SettingsScreen),
      matchesGoldenFile('screenshots/settings_speech.png'),
    );
  });

  testWidgets('screenshot: empty bookmarks', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: false);
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.app(const BookmarksScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Hozircha saqlangan javob yo‘q'), findsOneWidget);
    await expectLater(
      find.byType(BookmarksScreen),
      matchesGoldenFile('screenshots/bookmarks_empty.png'),
    );
  });
}
