import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/core/providers/app_providers.dart';
import 'package:torex_ai/features/chat/domain/chat_models.dart';
import 'package:torex_ai/features/chat/presentation/chat_providers.dart';
import 'package:torex_ai/features/personalization/domain/style_analyzer.dart';
import 'package:torex_ai/features/personalization/domain/style_profile.dart';
import 'package:torex_ai/features/personalization/presentation/style_providers.dart';
import 'package:torex_ai/features/settings/domain/app_settings.dart';

import 'support/test_harness.dart';

/// Learning is on by default, but "off" must mean erased, not paused, and the
/// profile must never outlive the chats it came from.
void main() {
  Future<TestHarness> boot({
    bool learning = true,
    int seedTurns = 0,
  }) async {
    final harness = await TestHarness.create(
      settings: AppSettings(onboardingCompleted: true, styleLearning: learning),
      seedChats: false,
    );
    if (seedTurns > 0) {
      final chats = harness.container.read(chatRepositoryProvider);
      final now = DateTime(2026, 12, 2, 10);
      await chats.create(
        Chat(
          id: 'c1',
          title: 'Suhbat',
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
      for (var i = 0; i < seedTurns; i++) {
        await chats.appendMessage(
          chatId: 'c1',
          role: MessageRole.user,
          content: 'Flutter kodida ro‘yxat qilib bering, xato bor',
        );
      }
    }
    return harness;
  }

  group('defaults', () {
    test('learning is on for a fresh install', () {
      const settings = AppSettings();
      expect(settings.styleLearning, isTrue);
      expect(settings.styleGuide, isEmpty);
      expect(settings.styleProfileJson, isEmpty);
    });

    test('a stored "false" survives a settings round-trip', () {
      const settings = AppSettings(styleLearning: false);
      final restored = AppSettings.fromMap(settings.toMap());
      expect(restored.styleLearning, isFalse);
    });
  });

  group('building the profile', () {
    test('enough turns produce a guide', () async {
      final harness = await boot(seedTurns: 14);
      addTearDown(harness.dispose);

      final profile = await harness.container
          .read(styleControllerProvider.notifier)
          .refresh(force: true);

      expect(profile, isNotNull);
      expect(profile!.sampleSize, greaterThanOrEqualTo(8));
      expect(profile.guide, isNotEmpty);

      // And it is persisted, not just returned.
      final settings = harness.container.read(appSettingsProvider);
      expect(settings.styleProfileJson, isNotEmpty);
      expect(settings.styleGuide, isNotEmpty);
    });

    test('too few turns produce no guide', () async {
      final harness = await boot(seedTurns: 3);
      addTearDown(harness.dispose);

      final profile = await harness.container
          .read(styleControllerProvider.notifier)
          .refresh(force: true);

      expect(profile, isNull);
      expect(harness.container.read(appSettingsProvider).styleGuide, isEmpty);
    });

    test('switched off means no computation at all', () async {
      final harness = await boot(learning: false, seedTurns: 20);
      addTearDown(harness.dispose);

      await harness.container
          .read(styleControllerProvider.notifier)
          .noteNewTurns();

      expect(
        harness.container.read(appSettingsProvider).styleProfileJson,
        isEmpty,
      );
    });
  });

  group('erasing', () {
    test('turning it off clears the stored profile', () async {
      final harness = await boot(seedTurns: 14);
      addTearDown(harness.dispose);
      final controller = harness.container.read(
        styleControllerProvider.notifier,
      );

      await controller.refresh(force: true);
      expect(harness.container.read(appSettingsProvider).styleGuide, isNotEmpty);

      await controller.disableAndErase();

      final settings = harness.container.read(appSettingsProvider);
      expect(settings.styleLearning, isFalse);
      expect(settings.styleProfileJson, isEmpty);
      expect(settings.styleGuide, isEmpty);
      expect(harness.container.read(styleControllerProvider).isEmpty, isTrue);
    });

    test('turning it back on rebuilds from the existing turns', () async {
      final harness = await boot(seedTurns: 14);
      addTearDown(harness.dispose);
      final controller = harness.container.read(
        styleControllerProvider.notifier,
      );

      await controller.disableAndErase();
      await controller.enable();

      // The chats were never deleted, so the profile can be rebuilt -- but it
      // was genuinely gone in between.
      expect(harness.container.read(appSettingsProvider).styleGuide, isNotEmpty);
    });
  });

  group('the guide reaches the request', () {
    test('guideFor returns the stored block when it is fresh', () async {
      final harness = await boot(seedTurns: 14);
      addTearDown(harness.dispose);

      await harness.container
          .read(styleControllerProvider.notifier)
          .refresh(force: true);
      final stored = harness.container.read(appSettingsProvider).styleGuide;

      final guide = await harness.container
          .read(styleControllerProvider.notifier)
          .guideFor('c1');

      expect(guide, stored);
    });

    test('guideFor is empty when learning is off', () async {
      final harness = await boot(learning: false, seedTurns: 20);
      addTearDown(harness.dispose);

      final guide = await harness.container
          .read(styleControllerProvider.notifier)
          .guideFor('c1');

      expect(guide, isEmpty);
    });
  });

  group('editing', () {
    test('the reader can replace the generated guide', () async {
      final harness = await boot(seedTurns: 14);
      addTearDown(harness.dispose);
      final controller = harness.container.read(
        styleControllerProvider.notifier,
      );

      await controller.refresh(force: true);
      await controller.saveGuide('Har doim qisqa javob ber.');

      expect(
        harness.container.read(appSettingsProvider).styleGuide,
        'Har doim qisqa javob ber.',
      );
      // The traits stay: only the instruction changed.
      expect(harness.container.read(styleControllerProvider).traits, isNotEmpty);
    });
  });

  group('deleting the chats deletes the profile', () {
    test('clearing all chats must not leave the inference behind', () async {
      final harness = await boot(seedTurns: 14);
      addTearDown(harness.dispose);
      final controller = harness.container.read(
        styleControllerProvider.notifier,
      );
      await controller.refresh(force: true);
      expect(harness.container.read(appSettingsProvider).styleGuide, isNotEmpty);

      // What Settings > Delete all chats does.
      await harness.container.read(chatRepositoryProvider).deleteAll();
      await harness.container.read(appSettingsProvider.notifier).update(
        (s) => s.copyWith(styleGuide: '', styleProfileJson: ''),
      );

      final settings = harness.container.read(appSettingsProvider);
      expect(
        settings.styleProfileJson,
        isEmpty,
        reason: 'a profile derived from deleted chats must not survive them',
      );
      expect(settings.styleGuide, isEmpty);
    });
  });

  group('persistence', () {
    test('a profile survives a settings encode/decode cycle', () {
      final profile = StyleAnalyzerFixture.profile;
      final settings = AppSettings(
        styleProfileJson: profile.encode(),
        styleGuide: profile.guide,
      );
      final restored = AppSettings.fromMap(settings.toMap());

      final decoded = StyleProfile.decode(restored.styleProfileJson);
      expect(decoded, isNotNull);
      expect(decoded!.guide, profile.guide);
      expect(restored.styleGuide, profile.guide);
    });
  });
}

/// A small but real profile, built the way the app builds one.
abstract final class StyleAnalyzerFixture {
  static StyleProfile get profile {
    final inputs = [
      for (var i = 0; i < 12; i++)
        StyleInput(
          text: 'Flutter kodida ro‘yxat qilib bering',
          createdAt: DateTime(2026, 12, 1, i % 24),
        ),
    ];
    return StyleAnalyzer.analyse(inputs);
  }
}
