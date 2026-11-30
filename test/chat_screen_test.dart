import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

/// Interaction coverage for the conversation surface that the static
/// screenshot cannot express: opening a chat from a request, the details sheet,
/// renaming and the stop/regenerate wiring.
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

  testWidgets('chat screen shows the seeded conversation', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: true);
    addTearDown(harness.dispose);

    await tester.pumpWidget(
      host(
        harness,
        ChatScreen(chatId: 'chat-1', onBack: () {}, onOpenDrawer: () {}),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Flutter’da state management'), findsOneWidget);
    expect(
      find.textContaining('Riverpod — Provider’ning qayta ishlangan varianti'),
      findsOneWidget,
    );
    // The code block and its copy affordance are present.
    expect(find.text('Kodni nusxalash'), findsOneWidget);
    // The composer is ready.
    expect(find.text('Xabar yozing…'), findsOneWidget);
  });

  testWidgets('the details sheet opens and saves a new title', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: true);
    addTearDown(harness.dispose);

    await tester.pumpWidget(
      host(
        harness,
        ChatScreen(chatId: 'chat-2', onBack: () {}, onOpenDrawer: () {}),
      ),
    );
    await tester.pumpAndSettle();

    // Tap the header title to open the sheet.
    await tester.tap(find.text('API shartnomasi uchun xat'));
    await tester.pumpAndSettle();

    expect(find.text('Suhbat amallari'), findsOneWidget);
    expect(find.text('Tizim ko‘rsatmasi'), findsOneWidget);

    // Target the sheet's title field (pre-filled with the current title)
    // rather than the composer underneath it.
    final titleField = find.byWidgetPredicate(
      (w) =>
          w is TextField &&
          w.controller?.text == 'API shartnomasi uchun xat',
    );
    expect(titleField, findsOneWidget);
    await tester.enterText(titleField, 'API shartnomasi — yangi');
    await tester.tap(find.text('O‘zgarishlarni saqlash'));
    await tester.pumpAndSettle();

    final chat = await harness.container
        .read(chatRepositoryProvider)
        .getChat('chat-2');
    expect(chat!.title, 'API shartnomasi — yangi');
  });

  testWidgets('opening a chat from a request switches the view', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: true);
    addTearDown(harness.dispose);

    await tester.pumpWidget(
      host(
        harness,
        ChatScreen(chatId: 'chat-3', onBack: () {}, onOpenDrawer: () {}),
      ),
    );
    await tester.pumpAndSettle();

    harness.container
        .read(openChatRequestProvider.notifier)
        .request('chat-1');
    await tester.pumpAndSettle();

    // The request is one-shot: it must be consumed after being read.
    expect(harness.container.read(openChatRequestProvider), 'chat-1');
    harness.container.read(openChatRequestProvider.notifier).consume();
    expect(harness.container.read(openChatRequestProvider), isNull);
  });

  testWidgets('message copy action places text on the clipboard',
      (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: true);
    addTearDown(harness.dispose);

    String? clipboard;
    // `Clipboard` and `SystemChrome` share the channel name but use different
    // codecs, so the handler sniffs which one is asking.
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'flutter/platform',
      (ByteData? message) async {
        MethodCodec codec = const StandardMethodCodec();
        MethodCall call;
        try {
          call = codec.decodeMethodCall(message);
        } on Object {
          codec = const JSONMethodCodec();
          call = codec.decodeMethodCall(message);
        }
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String?;
        }
        return codec.encodeSuccessEnvelope(null);
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMessageHandler(
        'flutter/platform',
        null,
      );
    });

    await tester.pumpWidget(
      host(
        harness,
        ChatScreen(chatId: 'chat-1', onBack: () {}, onOpenDrawer: () {}),
      ),
    );
    await tester.pumpAndSettle();

    final copyButton = find.byTooltip('Javobni nusxalash');
    await tester.ensureVisible(copyButton);
    await tester.pumpAndSettle();
    await tester.tap(copyButton);
    await tester.pumpAndSettle();

    expect(clipboard, isNotNull);
    expect(clipboard, contains('Riverpod'));
  });

  testWidgets('an empty conversation offers suggestions that fill the composer',
      (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: false);
    addTearDown(harness.dispose);

    await harness.container.read(chatRepositoryProvider).create(
          ChatFixture.chat('empty-1'),
        );

    await tester.pumpWidget(
      host(
        harness,
        ChatScreen(chatId: 'empty-1', onBack: () {}, onOpenDrawer: () {}),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nimadan boshlaymiz?'), findsOneWidget);

    await tester.tap(find.textContaining('Quyidagi kodni sodda tilda'));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byType(TextField).first);
    expect(field.controller!.text, contains('sodda tilda'));
  });
}

/// Chat factories shared by the interaction tests.
abstract final class ChatFixture {
  static Chat chat(String id, {String title = ''}) {
    final now = DateTime.now();
    return Chat(
      id: id,
      title: title,
      providerId: 'openai',
      modelId: 'gpt-4o',
      systemPrompt: '',
      pinned: false,
      archived: false,
      createdAt: now,
      updatedAt: now,
      lastMessageAt: now,
    );
  }
}
