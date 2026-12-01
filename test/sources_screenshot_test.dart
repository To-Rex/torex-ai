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
import 'package:torex_ai/features/search/domain/search_models.dart';
import 'package:torex_ai/features/web_search/presentation/search_providers.dart';

import 'support/golden_harness.dart';
import 'support/test_harness.dart';

/// A grounded answer must look grounded: the sources row is the proof.
void main() {
  setUpAll(() async => loadAppFonts());

  const bundle = SearchBundle(
    query: 'dollarning bugungi kursi',
    engine: 'tavily',
    results: [
      SearchResult(
        title: 'Rasmiy kurs — Markaziy bank',
        url: 'https://cbu.uz/uz/arkhiv-kursov-valyut/',
        snippet: '1 AQSH dollari = 12 640,00 so‘m',
      ),
      SearchResult(
        title: 'Valyuta kurslari bugun',
        url: 'https://bank.uz/kurs',
        snippet: 'Banklardagi naqd sotish kursi 12 655 so‘m',
      ),
      SearchResult(
        title: 'Dollar kursi prognozi',
        url: 'https://example.com/forecast',
        snippet: 'Hafta oxiriga qadar barqaror',
      ),
      SearchResult(
        title: 'Markaziy bank sayti',
        url: 'https://cbu.uz',
        snippet: 'Rasmiy ma’lumotlar',
      ),
    ],
  );

  Future<TestHarness> seed() async {
    final harness = await TestHarness.create(seedChats: false);
    final now = DateTime.now();
    final chats = harness.container.read(chatRepositoryProvider);

    await chats.create(
      Chat(
        id: 'grounded',
        title: 'Dollar kursi',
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
      chatId: 'grounded',
      role: MessageRole.user,
      content: 'Dollarning bugungi kursi qancha?',
    );
    final reply = await chats.appendMessage(
      chatId: 'grounded',
      role: MessageRole.assistant,
      content:
          'Bugun 1 AQSH dollari **12 640 so‘m** (Markaziy bank kursi) [1].\n\n'
          'Banklarda naqd sotish kursi biroz yuqori — 12 655 so‘m [2].',
      modelId: 'deepseek-ai/deepseek-v4.1-flash-1017',
      providerId: 'deploy',
    );
    await attachSearchBundle(harness.db, reply.id, bundle);
    return harness;
  }

  Widget host(TestHarness harness, Palette palette) {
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
          chatId: 'grounded',
          onBack: () {},
          onOpenDrawer: () {},
        ),
      ),
    );
  }

  testWidgets('screenshot: answer with sources', (tester) async {
    usePhoneSurface(tester);
    final harness = await seed();
    addTearDown(harness.dispose);

    await tester.pumpWidget(host(harness, Palette.light(AppAccent.saffron)));
    await tester.pumpAndSettle();

    expect(find.textContaining('Manbalar'), findsOneWidget);
    expect(find.text('cbu.uz'), findsWidgets);
    await expectLater(
      find.byType(ChatScreen),
      matchesGoldenFile('screenshots/chat_with_sources.png'),
    );
  });

  testWidgets('screenshot: sources sheet', (tester) async {
    usePhoneSurface(tester);
    final harness = await seed();
    addTearDown(harness.dispose);

    await tester.pumpWidget(host(harness, Palette.dark(AppAccent.emerald)));
    await tester.pumpAndSettle();

    // Open the full list through the "+N" chip.
    await tester.tap(find.textContaining('+1'));
    await tester.pumpAndSettle();

    expect(find.text('Manbalar'), findsWidgets);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('screenshots/sources_sheet.png'),
    );
  });
}
