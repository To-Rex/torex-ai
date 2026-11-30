import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/core/localization/l10n/app_localizations.dart';
import 'package:torex_ai/core/theme/app_theme.dart';
import 'package:torex_ai/core/theme/palette.dart';
import 'package:torex_ai/core/theme/typography.dart';
import 'package:torex_ai/features/chat/presentation/chat_providers.dart';
import 'package:torex_ai/features/chat/presentation/home_screen.dart';
import 'package:torex_ai/features/search/presentation/search_screen.dart';

import 'support/golden_harness.dart';
import 'support/test_harness.dart';

/// Covers the navigation contract: search and project lists hand a chat id to
/// home through a one-shot request, and home opens it exactly once.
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

  testWidgets('searching finds a message and highlights the match',
      (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: true);
    addTearDown(harness.dispose);

    await tester.pumpWidget(host(harness, const SearchScreen()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'generics');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Hech narsa topilmadi'), findsOneWidget);

    // A word that really exists in the seed data is found and highlighted.
    await tester.enterText(find.byType(TextField), 'optimallashtirish');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Hech narsa topilmadi'), findsNothing);
    expect(find.textContaining('SQL so‘rovlarini'), findsWidgets);
  });

  testWidgets('a search result requests the chat and pops the screen',
      (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: true);
    addTearDown(harness.dispose);

    await tester.pumpWidget(host(harness, const SearchScreen()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Riverpod');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Flutter’da state management'));
    await tester.pumpAndSettle();

    expect(harness.container.read(openChatRequestProvider), 'chat-1');
  });

  testWidgets('home consumes a pending open request and shows the chat',
      (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: true);
    addTearDown(harness.dispose);

    // Simulate a request issued before home was built.
    harness.container.read(openChatRequestProvider.notifier).request('chat-2');

    await tester.pumpWidget(host(harness, const HomeScreen()));
    await tester.pumpAndSettle();

    expect(find.text('API shartnomasi uchun xat'), findsWidgets);
    // The request is consumed so it cannot re-trigger on the next rebuild.
    expect(harness.container.read(openChatRequestProvider), isNull);
  });

}
