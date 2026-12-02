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
import 'package:torex_ai/features/cost/domain/cost_models.dart';
import 'package:torex_ai/features/cost/presentation/cost_screen.dart';
import 'package:torex_ai/features/providers/domain/provider_models.dart';
import 'package:torex_ai/features/speech/presentation/speech_providers.dart';

import 'support/golden_harness.dart';
import 'support/test_harness.dart';

/// Every price the shipping presets carry, keyed as the cost view keys them.
Map<String, ModelPricing> shippingPrices() {
  final out = <String, ModelPricing>{};
  for (final provider in ProviderPresets.all) {
    for (final model in provider.models) {
      final price = ModelPricing.tryParse(model.pricingJson);
      if (price != null) out['${provider.id}::${model.id}'] = price;
    }
  }
  return out;
}

/// A silent engine: the screenshot needs the *state*, not the audio.
class _SilentSpeech implements SpeechService {
  @override
  void Function()? onChunkDone;
  @override
  void Function(Object error)? onError;
  @override
  Future<bool> initialise() async => true;
  @override
  Future<void> speak(String chunk) async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}
  @override
  Future<void> setLanguage(String code) async {}
  @override
  Future<void> setRate(double rate) async {}
  @override
  Future<void> dispose() async {}
}

/// The reader's tools: speak an answer, save it, find inside the chat, and see
/// what it cost.
void main() {
  setUpAll(() async => loadAppFonts());

  /// flutter_tts and the share plugin have no platform channel under
  /// flutter_test, so every screenshot swaps in a silent engine.
  Future<TestHarness> seed({SpeechService? speech}) async {
    final harness = await TestHarness.create(
      seedChats: false,
      extraOverrides: [
        if (speech != null) speechServiceProvider.overrideWithValue(speech),
      ],
    );
    final now = DateTime(2026, 12, 1, 18, 30);
    final chats = harness.container.read(chatRepositoryProvider);

    await chats.create(
      Chat(
        id: 'reading',
        title: 'Dollar kursi prognozi',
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
      chatId: 'reading',
      role: MessageRole.user,
      content: 'Dollarning kelasi haftadagi kursi qanday bo‘ladi?',
    );
    final reply = await chats.appendMessage(
      chatId: 'reading',
      role: MessageRole.assistant,
      content:
          'Kelasi haftada kurs barqaror qolishi kutilmoqda. Markaziy bank '
          'intervensiyalari ta’sir o‘tkazmaydi, deb hisoblayman.\n\n'
          'Asosiy omillar:\n'
          '- eksport tushumi oshgan;\n'
          '- inflyatsiya sekinlashgan.',
      modelId: 'deepseek-ai/deepseek-v4.1-flash-1017',
      providerId: 'deploy',
    );
    await chats.setMessageContent(
      reply.id,
      'Kelasi haftada kurs barqaror qolishi kutilmoqda.',
      tokenCount: 640,
      promptTokens: 1840,
      completionTokens: 640,
    );
    return harness;
  }

  Widget host(TestHarness harness, Widget child, {Palette? palette}) {
    final p = palette ?? Palette.light(AppAccent.saffron);
    return UncontrolledProviderScope(
      container: harness.container,
      child: MaterialApp(
        locale: const Locale('uz'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: AppTheme.build(palette: p, text: AppTypography.textTheme(p, 1)),
        home: child,
      ),
    );
  }

  testWidgets('screenshot: chat with the reading bar', (tester) async {
    usePhoneSurface(tester);
    final harness = await seed(speech: _SilentSpeech());
    addTearDown(harness.dispose);

    await tester.pumpWidget(
      host(
        harness,
        ChatScreen(chatId: 'reading', onBack: () {}, onOpenDrawer: () {}),
      ),
    );
    await tester.pumpAndSettle();

    // Start reading the answer so the bar and the progress ring are visible.
    final messages = harness.container.read(messagesProvider('reading')).value!;
    final reply = messages.last;
    await harness.container
        .read(speechControllerProvider.notifier)
        .toggle(messageId: reply.id, text: reply.content, languageCode: 'uz');
    // The ring breathes while speaking, so pumpAndSettle would never return.
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('O‘qilmoqda…'), findsOneWidget);
    await expectLater(
      find.byType(ChatScreen),
      matchesGoldenFile('screenshots/chat_reading_bar.png'),
    );
  });

  testWidgets('screenshot: chat search bar with matches', (tester) async {
    usePhoneSurface(tester);
    final harness = await seed();
    addTearDown(harness.dispose);

    await tester.pumpWidget(
      host(
        harness,
        ChatScreen(chatId: 'reading', onBack: () {}, onOpenDrawer: () {}),
      ),
    );
    await tester.pumpAndSettle();

    // Open find from the header, then type a word that appears in the answer.
    await tester.tap(find.byIcon(Icons.search_rounded).first);
    await tester.pumpAndSettle();
    // The find field is the autofocused one; the composer below it is not.
    final field = find.byWidgetPredicate((w) => w is TextField && w.autofocus);
    expect(field, findsOneWidget);

    await tester.enterText(field, 'kurs');
    await tester.pumpAndSettle();

    expect(find.textContaining('moslik'), findsOneWidget);
    await expectLater(
      find.byType(ChatScreen),
      matchesGoldenFile('screenshots/chat_search_in_chat.png'),
    );
  });

  testWidgets('screenshot: cost screen', (tester) async {
    usePhoneSurface(tester);
    final harness = await seed();
    addTearDown(harness.dispose);

    // Give the model a price so the money column is populated.
    // No price is injected: the screenshot must show what ships. If the preset
    // prices were missing, this shot would read "no pricing set".
    expect(
      shippingPrices(),
      isNotEmpty,
      reason: 'preset prices must exist for a fresh install',
    );

    await tester.pumpWidget(
      host(
        harness,
        const CostScreen(),
        palette: Palette.dark(AppAccent.emerald),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Xarajat'), findsWidgets);
    await expectLater(
      find.byType(CostScreen),
      matchesGoldenFile('screenshots/cost_screen.png'),
    );
  });
}
