@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/core/localization/l10n/app_localizations.dart';
import 'package:torex_ai/core/theme/app_theme.dart';
import 'package:torex_ai/core/theme/palette.dart';
import 'package:torex_ai/core/theme/typography.dart';
import 'package:torex_ai/features/chat/domain/chat_models.dart';
import 'package:torex_ai/features/chat/presentation/chat_providers.dart';
import 'package:torex_ai/features/chat/presentation/chat_screen.dart';

import 'support/golden_harness.dart';
import 'support/test_harness.dart';

/// Visual review of a Deploy turn: the collapsed reasoning trace above the
/// answer, in both palettes and expanded.
void main() {
  setUpAll(() async => loadAppFonts());

  const reasoning =
      'Foydalanuvchi TCP va UDP o‘rtasidagi farqni so‘ramoqda. Avval '
      'ulanishga yo‘naltirilgan va datagramma protokollarini ajrataman, '
      'keyin ishonchlilik, tartib va tezlik bo‘yicha qisqa xulosa beraman.';

  Future<TestHarness> seedDeployChat() async {
    final harness = await TestHarness.create(seedChats: false);
    final now = DateTime.now();
    final chats = harness.container.read(chatRepositoryProvider);
    await chats.create(
      Chat(
        id: 'deploy-chat',
        title: 'TCP va UDP',
        providerId: 'deploy',
        modelId: 'deepseek-ai/deepseek-v4.1-flash-1017',
        systemPrompt: '',
        pinned: false,
        archived: false,
        createdAt: now,
        updatedAt: now,
        lastMessageAt: now,
      ),
    );
    await chats.appendMessage(
      chatId: 'deploy-chat',
      role: MessageRole.user,
      content: 'TCP va UDP o‘rtasidagi farqni tushuntir.',
    );
    await chats.appendMessage(
      chatId: 'deploy-chat',
      role: MessageRole.assistant,
      content:
          'TCP — **ulanishga yo‘naltirilgan** protokol: paketlar tartibi va '
          'yetkazilishi kafolatlanadi.\n\n'
          'UDP — **datagramma** protokoli: tezroq, lekin yetkazilishini '
          'kafolatlamaydi. Video va o‘yinlar uchun mos.',
      modelId: 'deepseek-ai/deepseek-v4.1-flash-1017',
      providerId: 'deploy',
      reasoningContent: reasoning,
    );
    return harness;
  }

  Widget wrap(TestHarness harness, Palette palette) {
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
        home: ChatScreen(
          chatId: 'deploy-chat',
          onBack: () {},
          onOpenDrawer: () {},
        ),
      ),
    );
  }

  testWidgets('screenshot: reasoning collapsed (light)', (tester) async {
    usePhoneSurface(tester);
    final harness = await seedDeployChat();
    addTearDown(harness.dispose);
    await tester.pumpWidget(wrap(harness, Palette.light(AppAccent.saffron)));
    await tester.pumpAndSettle();
    expect(find.text('Fikrlash jarayoni'), findsOneWidget);
    // The trace is hidden by default.
    expect(find.textContaining('datagramma protokollari'), findsNothing);
    await expectLater(
      find.byType(ChatScreen),
      matchesGoldenFile('screenshots/reasoning_collapsed.png'),
    );
  });

  testWidgets('screenshot: reasoning expanded (dark)', (tester) async {
    usePhoneSurface(tester);
    final harness = await seedDeployChat();
    addTearDown(harness.dispose);
    await tester.pumpWidget(wrap(harness, Palette.dark(AppAccent.emerald)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Fikrlash jarayoni'));
    await tester.pumpAndSettle();

    expect(find.textContaining('datagramma protokollari'), findsOneWidget);
    await expectLater(
      find.byType(ChatScreen),
      matchesGoldenFile('screenshots/reasoning_expanded.png'),
    );
  });

  testWidgets('reasoning collapses again on a second tap', (tester) async {
    usePhoneSurface(tester);
    final harness = await seedDeployChat();
    addTearDown(harness.dispose);
    await tester.pumpWidget(wrap(harness, Palette.light(AppAccent.saffron)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Fikrlash jarayoni'));
    await tester.pumpAndSettle();
    expect(find.textContaining('datagramma protokollari'), findsOneWidget);

    await tester.tap(find.text('Fikrlash jarayoni'));
    await tester.pumpAndSettle();
    expect(find.textContaining('datagramma protokollari'), findsNothing);
  });
}
