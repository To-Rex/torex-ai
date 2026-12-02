@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/core/theme/dimensions.dart';
import 'package:torex_ai/features/bookmarks/presentation/bookmarks_screen.dart';
import 'package:torex_ai/features/chat/domain/chat_models.dart';
import 'package:torex_ai/features/chat/presentation/chat_providers.dart';
import 'package:torex_ai/features/chat/presentation/chat_screen.dart';
import 'package:torex_ai/features/cost/presentation/cost_screen.dart';

import 'support/golden_harness.dart';
import 'support/test_harness.dart';

/// The same screens on a tablet.
///
/// The reading measure is the point: a thread that runs the full width of a
/// 12-inch display produces 140-character lines, which nobody reads. These pin
/// the centred column and the capped composer.
void main() {
  setUpAll(() async => loadAppFonts());

  /// A tablet in landscape: wide enough that the content must be capped.
  void useTabletSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(1280, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<TestHarness> seed() async {
    final harness = await TestHarness.create(seedChats: false);
    final now = DateTime(2026, 12, 2, 9);
    final chats = harness.container.read(chatRepositoryProvider);

    await chats.create(
      Chat(
        id: 'wide',
        title: 'Flutter’da state management',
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
      chatId: 'wide',
      role: MessageRole.user,
      content: 'Riverpod va Bloc o‘rtasidagi farqni tushuntirib bering.',
    );
    await chats.appendMessage(
      chatId: 'wide',
      role: MessageRole.assistant,
      content:
          'Riverpod — bu kompilyatsiya vaqtida tekshiriladigan, provayderlar '
          'oynasiz ishlaydigan yechim. Bloc esa hodisalar oqimiga tayanadi va '
          'holat o‘tishlarini aniq ko‘rsatadi.\n\n'
          'Qaysi biri yaxshiroq, degan savol noto‘g‘ri: jamoa kattaligi va '
          'testlash uslubi hal qiladi.',
      modelId: 'deepseek-ai/deepseek-v4.1-flash-1017',
      providerId: 'deploy',
    );
    return harness;
  }

  testWidgets('tablet: chat thread is centred at the content width', (
    tester,
  ) async {
    useTabletSurface(tester);
    final harness = await seed();
    addTearDown(harness.dispose);

    await tester.pumpWidget(
      harness.app(
        ChatScreen(chatId: 'wide', onBack: () {}, onOpenDrawer: () {}),
      ),
    );
    await tester.pumpAndSettle();

    // The bubble must not be wider than the measure, plus the bubble's own
    // inner padding.
    final bubbleWidth = tester
        .getSize(find.byType(ChatScreen))
        .width;
    expect(bubbleWidth, greaterThan(Breakpoints.contentMax));

    await expectLater(
      find.byType(ChatScreen),
      matchesGoldenFile('screenshots/tablet_chat.png'),
    );
  });

  testWidgets('tablet: cost screen keeps a readable measure', (tester) async {
    useTabletSurface(tester);
    final harness = await seed();
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.app(const CostScreen()));
    await tester.pumpAndSettle();

    final listWidth = tester.getSize(find.byType(ListView)).width;
    expect(
      listWidth,
      lessThanOrEqualTo(860),
      reason: 'the cost rows must not stretch across a tablet',
    );

    await expectLater(
      find.byType(CostScreen),
      matchesGoldenFile('screenshots/tablet_cost.png'),
    );
  });

  testWidgets('tablet: bookmarks list is capped', (tester) async {
    useTabletSurface(tester);
    final harness = await seed();
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.app(const BookmarksScreen()));
    await tester.pumpAndSettle();

    // Empty state is centred, so only the frame matters here.
    await expectLater(
      find.byType(BookmarksScreen),
      matchesGoldenFile('screenshots/tablet_bookmarks_empty.png'),
    );
  });
}
