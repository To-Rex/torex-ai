@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/features/chat/domain/chat_models.dart';
import 'package:torex_ai/features/chat/presentation/chat_providers.dart';
import 'package:torex_ai/features/personalization/presentation/style_profile_screen.dart';
import 'package:torex_ai/features/personalization/presentation/style_providers.dart';
import 'package:torex_ai/features/settings/domain/app_settings.dart';

import 'support/golden_harness.dart';
import 'support/test_harness.dart';

/// The learning screen is where an inference becomes something the reader can
/// inspect and delete. Its three states -- off, learning, enough data -- are
/// the whole consent story, so each is captured.
void main() {
  setUpAll(() async => loadAppFonts());

  Future<TestHarness> seed({
    bool learning = true,
    int turns = 0,
  }) async {
    final harness = await TestHarness.create(
      settings: AppSettings(onboardingCompleted: true, styleLearning: learning),
      seedChats: false,
    );
    if (turns > 0) {
      final chats = harness.container.read(chatRepositoryProvider);
      final now = DateTime(2026, 12, 2, 9);
      await chats.create(
        Chat(
          id: 'c1',
          title: 'Flutter ishlari',
          providerId: 'deploy',
          modelId: 'm1',
          systemPrompt: '',
          pinned: false,
          archived: false,
          createdAt: now,
          updatedAt: now,
          lastMessageAt: now,
        ),
      );
      const samples = [
        'Flutter kodida ro‘yxat qilib bering, xato bor',
        'Bu API xato beradi, nega?',
        'Ro‘yxat qilib bering: afzallik va kamchilik',
        'Kod misoli bilan tushuntiring',
      ];
      for (var i = 0; i < turns; i++) {
        await chats.appendMessage(
          chatId: 'c1',
          role: MessageRole.user,
          content: samples[i % samples.length],
        );
      }
    }
    return harness;
  }

  testWidgets('screenshot: learning with a profile', (tester) async {
    usePhoneSurface(tester);
    final harness = await seed(turns: 20);
    addTearDown(harness.dispose);

    await harness.container
        .read(styleControllerProvider.notifier)
        .refresh(force: true);

    await tester.pumpWidget(harness.app(const StyleProfileScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Javoblar sizga moslashadi'), findsOneWidget);
    await expectLater(
      find.byType(StyleProfileScreen),
      matchesGoldenFile('screenshots/style_profile.png'),
    );
  });

  testWidgets('screenshot: learning with nothing yet', (tester) async {
    usePhoneSurface(tester);
    final harness = await seed(turns: 3);
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.app(const StyleProfileScreen()));
    await tester.pumpAndSettle();

    expect(find.textContaining('Hali o‘rganish uchun'), findsOneWidget);
    await expectLater(
      find.byType(StyleProfileScreen),
      matchesGoldenFile('screenshots/style_profile_empty.png'),
    );
  });

  testWidgets('screenshot: learning switched off', (tester) async {
    usePhoneSurface(tester);
    final harness = await seed(learning: false);
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.app(const StyleProfileScreen()));
    await tester.pumpAndSettle();

    expect(find.text('O‘rganish o‘chirilgan'), findsOneWidget);
    await expectLater(
      find.byType(StyleProfileScreen),
      matchesGoldenFile('screenshots/style_profile_off.png'),
    );
  });
}
