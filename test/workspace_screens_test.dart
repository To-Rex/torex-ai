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
import 'package:torex_ai/features/chat/presentation/archive_screen.dart';
import 'package:torex_ai/features/chat/presentation/chat_providers.dart';
import 'package:torex_ai/features/prompts/presentation/prompt_library.dart';
import 'package:torex_ai/features/settings/presentation/stats_screen.dart';

import 'support/golden_harness.dart';
import 'support/test_harness.dart';

/// Design references for the 1.3 surface: prompt library, archive and stats.
void main() {
  setUpAll(() async => loadAppFonts());

  Widget host(TestHarness harness, Widget child, {Locale locale = const Locale('uz')}) {
    final palette = Palette.light(AppAccent.saffron);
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
        home: child,
      ),
    );
  }

  testWidgets('screenshot: prompt library', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: false);
    addTearDown(harness.dispose);
    await harness.container
        .read(promptRepositoryProvider)
        .seedBuiltIns();

    await tester.pumpWidget(
      host(
        harness,
        const Scaffold(
          backgroundColor: Color(0xFF000000),
          body: PromptLibrarySheet(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Promptlar kutubxonasi'), findsOneWidget);
    expect(find.text('Code review'), findsOneWidget);
    await expectLater(
      find.byType(PromptLibrarySheet),
      matchesGoldenFile('screenshots/prompt_library.png'),
    );
  });

  testWidgets('screenshot: archive with a conversation', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: false);
    addTearDown(harness.dispose);

    final now = DateTime.now();
    final repo = harness.container.read(chatRepositoryProvider);
    await repo.create(
      Chat(
        id: 'archived-1',
        title: 'Eski loyiha muhokamasi',
        providerId: 'openai',
        modelId: 'gpt-4o',
        systemPrompt: '',
        pinned: false,
        archived: true,
        createdAt: now,
        updatedAt: now,
        lastMessageAt: now,
      ),
    );

    await tester.pumpWidget(host(harness, const ArchiveScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Eski loyiha muhokamasi'), findsOneWidget);
    await expectLater(
      find.byType(ArchiveScreen),
      matchesGoldenFile('screenshots/archive.png'),
    );
  });

  testWidgets('screenshot: statistics', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: true);
    addTearDown(harness.dispose);

    // Give the counters something real to show.
    final repo = harness.container.read(chatRepositoryProvider);
    final messages = await repo.messages('chat-1');
    for (final message in messages.where((m) => m.isAssistant)) {
      await repo.setMessageContent(
        message.id,
        message.content,
        state: MessageState.complete,
        tokenCount: 420,
        reasoningTokens: 88,
      );
    }

    await tester.pumpWidget(host(harness, const StatsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Statistika'), findsOneWidget);
    await expectLater(
      find.byType(StatsScreen),
      matchesGoldenFile('screenshots/stats.png'),
    );
  });

}
