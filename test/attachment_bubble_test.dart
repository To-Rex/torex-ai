@Tags(['golden'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/core/database/app_database.dart';
import 'package:torex_ai/core/localization/l10n/app_localizations.dart';
import 'package:torex_ai/core/providers/app_providers.dart';
import 'package:torex_ai/core/theme/app_theme.dart';
import 'package:torex_ai/core/theme/palette.dart';
import 'package:torex_ai/core/theme/typography.dart';
import 'package:torex_ai/features/attachments/data/attachment_repository.dart';
import 'package:torex_ai/features/chat/domain/chat_models.dart';
import 'package:torex_ai/features/chat/presentation/chat_providers.dart';
import 'package:torex_ai/features/chat/presentation/chat_screen.dart';
import 'package:torex_ai/features/settings/domain/app_settings.dart';

import 'support/golden_harness.dart';
import 'support/test_harness.dart';

/// A user turn that carried a picture must look like it: the attachment is
/// rendered inside the bubble and survives a reload.
void main() {
  setUpAll(() async => loadAppFonts());

  const onePixelPng =
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

  late Directory dir;
  late AppDatabase db;
  late ProviderContainer container;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('torex_bubble_');
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        secureKeyStoreProvider.overrideWithValue(InMemoryKeyStore()),
        attachmentRepositoryProvider.overrideWith(
          (ref) => AttachmentRepository(db, dirProvider: () async => dir),
        ),
        appSettingsProvider.overrideWith(
          () => _Settings(const AppSettings(onboardingCompleted: true)),
        ),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    await db.close();
  });

  Future<void> seedConversation({bool withImage = true}) async {
    final chats = container.read(chatRepositoryProvider);
    final attachments = container.read(attachmentRepositoryProvider);
    final now = DateTime.now();

    await chats.create(
      Chat(
        id: 'bubble',
        title: 'Rasmli savol',
        providerId: 'openai',
        modelId: 'gpt-4o',
        systemPrompt: '',
        pinned: false,
        archived: false,
        createdAt: now,
        updatedAt: now,
        lastMessageAt: now,
      ),
    );

    final prompt = await chats.appendMessage(
      chatId: 'bubble',
      role: MessageRole.user,
      content: 'Bu rasmda nima bor?',
    );
    if (withImage) {
      final stored = await attachments.store(
        chatId: 'bubble',
        fileName: 'diagram.png',
        bytes: Uint8List.fromList(base64Decode(onePixelPng)),
        mimeType: 'image/png',
      );
      await attachments.attachToMessage([stored.id], prompt.id);
    }

    await chats.appendMessage(
      chatId: 'bubble',
      role: MessageRole.assistant,
      content: 'Rasmda oddiy diagramma ko‘rinadi.',
      modelId: 'gpt-4o',
      providerId: 'openai',
    );
  }

  Widget host() {
    final palette = Palette.light(AppAccent.saffron);
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: const Locale('uz'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: AppTheme.build(
          palette: palette,
          text: AppTypography.textTheme(palette, 1),
        ),
        home: ChatScreen(
          chatId: 'bubble',
          onBack: () {},
          onOpenDrawer: () {},
        ),
      ),
    );
  }

  testWidgets('the attached file appears in the transcript', (tester) async {
    usePhoneSurface(tester);
    await seedConversation();
    await tester.pumpWidget(host());
    await tester.pumpAndSettle();

    expect(find.text('diagram.png'), findsOneWidget);
    expect(find.text('Bu rasmda nima bor?'), findsOneWidget);
    await expectLater(
      find.byType(ChatScreen),
      matchesGoldenFile('screenshots/chat_with_attachment.png'),
    );
  });

  testWidgets('a prompt with only a file still renders a bubble',
      (tester) async {
    usePhoneSurface(tester);
    final chats = container.read(chatRepositoryProvider);
    final attachments = container.read(attachmentRepositoryProvider);
    final now = DateTime.now();
    await chats.create(
      Chat(
        id: 'bubble',
        title: 'Fayl',
        providerId: 'openai',
        modelId: 'gpt-4o',
        systemPrompt: '',
        pinned: false,
        archived: false,
        createdAt: now,
        updatedAt: now,
        lastMessageAt: now,
      ),
    );
    final message = await chats.appendMessage(
      chatId: 'bubble',
      role: MessageRole.user,
      content: '',
    );
    final stored = await attachments.store(
      chatId: 'bubble',
      fileName: 'hisobot.pdf',
      bytes: Uint8List.fromList(utf8.encode('%PDF-1.4 hisobot')),
      mimeType: 'application/pdf',
    );
    await attachments.attachToMessage([stored.id], message.id);

    await tester.pumpWidget(host());
    await tester.pumpAndSettle();

    expect(find.text('hisobot.pdf'), findsOneWidget);
    expect(find.text('Fayl yuborildi'), findsOneWidget);
  });

  testWidgets('tapping an image opens a preview', (tester) async {
    usePhoneSurface(tester);
    await seedConversation();
    await tester.pumpWidget(host());
    await tester.pumpAndSettle();

    await tester.tap(find.text('diagram.png'));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
  });
}

class _Settings extends AppSettingsController {
  _Settings(this.initial);

  final AppSettings initial;

  @override
  AppSettings build() => initial;

  @override
  Future<void> load() async {}

  @override
  Future<void> update(AppSettings Function(AppSettings) mutate) async {
    state = mutate(state);
  }
}
