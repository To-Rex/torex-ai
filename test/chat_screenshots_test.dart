@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/core/localization/l10n/app_localizations.dart';
import 'package:torex_ai/core/theme/app_theme.dart';
import 'package:torex_ai/core/theme/palette.dart';
import 'package:torex_ai/core/theme/typography.dart';
import 'package:torex_ai/features/chat/presentation/chat_screen.dart';

import 'support/golden_harness.dart';
import 'support/test_harness.dart';

/// Review screenshots of the conversation surface, in both palettes and in
/// each language, so the chat bubble, code block and composer chrome can be
/// inspected side by side.
void main() {
  setUpAll(() async => loadAppFonts());

  Widget chatHost(
    TestHarness harness, {
    required Palette palette,
    required Locale locale,
    String chatId = 'chat-1',
  }) {
    return UncontrolledProviderScope(
      container: harness.container,
      child: MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: AppTheme.build(
          palette: palette,
          text: AppTypography.textTheme(palette, 1),
        ),
        home: ChatScreen(chatId: chatId, onBack: () {}, onOpenDrawer: () {}),
      ),
    );
  }

  testWidgets('screenshot: chat thread from the top', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: true);
    addTearDown(harness.dispose);
    await tester.pumpWidget(
      chatHost(
        harness,
        palette: Palette.light(AppAccent.saffron),
        locale: const Locale('uz'),
      ),
    );
    await tester.pumpAndSettle();
    // The screen jumps to the newest message; scroll back up to review the
    // user bubble and the assistant header together.
    await tester.drag(find.byType(ListView), const Offset(0, 900));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(ChatScreen),
      matchesGoldenFile('screenshots/chat_light_top.png'),
    );
  });

  testWidgets('screenshot: chat light uz', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: true);
    addTearDown(harness.dispose);
    await tester.pumpWidget(
      chatHost(
        harness,
        palette: Palette.light(AppAccent.saffron),
        locale: const Locale('uz'),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(ChatScreen),
      matchesGoldenFile('screenshots/chat_light_uz.png'),
    );
  });

  testWidgets('screenshot: chat dark en', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(
      seedChats: true,
      locale: const Locale('en'),
    );
    addTearDown(harness.dispose);
    await tester.pumpWidget(
      chatHost(
        harness,
        palette: Palette.dark(AppAccent.indigo),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(ChatScreen),
      matchesGoldenFile('screenshots/chat_dark_en.png'),
    );
  });

  testWidgets('screenshot: chat night ru', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(
      seedChats: true,
      locale: const Locale('ru'),
    );
    addTearDown(harness.dispose);
    await tester.pumpWidget(
      chatHost(
        harness,
        palette: Palette.night(AppAccent.emerald),
        locale: const Locale('ru'),
        chatId: 'chat-2',
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(ChatScreen),
      matchesGoldenFile('screenshots/chat_night_ru.png'),
    );
  });
}
