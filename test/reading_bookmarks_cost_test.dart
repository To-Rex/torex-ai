import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/core/providers/app_providers.dart';
import 'package:torex_ai/features/chat/domain/chat_models.dart';
import 'package:torex_ai/features/chat/presentation/widgets/chat_search_bar.dart';
import 'package:torex_ai/features/cost/domain/cost_models.dart';
import 'package:torex_ai/features/providers/domain/provider_models.dart';
import 'package:torex_ai/features/speech/presentation/speech_providers.dart';

import 'support/test_harness.dart';

/// A fake engine: records what it was asked to say and reports completion when
/// the test decides the "audio" is done.
class FakeSpeechService implements SpeechService {
  final spoken = <String>[];
  int stops = 0;
  bool initialised = false;
  bool failInit = false;

  @override
  void Function()? onChunkDone;
  @override
  void Function(Object error)? onError;

  @override
  Future<bool> initialise() async {
    initialised = true;
    return !failInit;
  }

  @override
  Future<void> speak(String chunk) async {
    spoken.add(chunk);
  }

  @override
  Future<void> stop() async {
    stops++;
  }

  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}

  /// Simulates the platform finishing the utterance it is on.
  void finishChunk() => onChunkDone?.call();

  @override
  Future<void> dispose() async {}

  @override
  Future<void> setLanguage(String code) async {}
  @override
  Future<void> setRate(double rate) async {}
}

void main() {
  group('read aloud', () {
    late FakeSpeechService fake;
    late ProviderContainer container;

    setUp(() {
      fake = FakeSpeechService();
      container = ProviderContainer(
        overrides: [speechServiceProvider.overrideWithValue(fake)],
      );
    });

    tearDown(() => container.dispose());

    SpeechController controller() =>
        container.read(speechControllerProvider.notifier);
    SpeechSession session() => container.read(speechControllerProvider);

    test('speaks the answer chunk by chunk and finishes cleanly', () async {
      await controller().toggle(
        messageId: 'm1',
        text: 'Birinchi jumla. Ikkinchi jumla.',
        languageCode: 'uz',
      );

      expect(fake.initialised, isTrue);
      expect(fake.spoken, hasLength(1));
      expect(session().messageId, 'm1');
      expect(session().isPlaying, isTrue);

      fake.finishChunk();
      await Future<void>.delayed(Duration.zero);

      expect(session().state, SpeechState.idle);
    });

    test('a second tap pauses, a third resumes', () async {
      await controller().toggle(
        messageId: 'm1',
        text: 'Matn.',
        languageCode: 'uz',
      );
      expect(session().isPlaying, isTrue);

      await controller().toggle(
        messageId: 'm1',
        text: 'Matn.',
        languageCode: 'uz',
      );
      expect(session().isPaused, isTrue);

      await controller().toggle(
        messageId: 'm1',
        text: 'Matn.',
        languageCode: 'uz',
      );
      expect(session().isPlaying, isTrue);
    });

    test('starting another answer replaces the first', () async {
      await controller().toggle(
        messageId: 'm1',
        text: 'Birinchi.',
        languageCode: 'uz',
      );
      await controller().toggle(
        messageId: 'm2',
        text: 'Ikkinchi.',
        languageCode: 'uz',
      );

      expect(session().messageId, 'm2');
      expect(fake.stops, greaterThan(0));
    });

    test('an empty answer never reaches the engine', () async {
      await controller().toggle(
        messageId: 'm1',
        text: '   \n\n  ',
        languageCode: 'uz',
      );
      expect(fake.spoken, isEmpty);
      expect(session().isActive, isFalse);
    });

    test('a failing engine leaves the UI idle instead of stuck', () async {
      fake.failInit = true;
      await controller().toggle(
        messageId: 'm1',
        text: 'Matn.',
        languageCode: 'uz',
      );
      expect(session().isActive, isFalse);
    });

    test('stop clears the session', () async {
      await controller().toggle(
        messageId: 'm1',
        text: 'Matn.',
        languageCode: 'uz',
      );
      await controller().stop();
      expect(session().isActive, isFalse);
      expect(session().messageId, isNull);
    });
  });

  group('in-chat search', () {
    ChatMessageEntity message(String id, String content, {int index = 0}) {
      return ChatMessageEntity(
        id: id,
        chatId: 'c1',
        role: MessageRole.assistant,
        content: content,
        state: MessageState.complete,
        sortIndex: index,
        createdAt: DateTime(2026, 12, 1),
      );
    }

    test('finds messages containing the query, in order', () {
      final messages = [
        message('a', 'Dollar kursi 12 640', index: 0),
        message('b', 'Euro kursi 13 700', index: 1),
        message('c', 'Dollar prognozi', index: 2),
      ];
      expect(matchMessageIds(messages, 'dollar'), ['a', 'c']);
    });

    test('is case-insensitive', () {
      final messages = [message('a', 'Dollar KURSI', index: 0)];
      expect(matchMessageIds(messages, 'kursi'), ['a']);
    });

    test('an empty or blank query matches nothing', () {
      final messages = [message('a', 'matn', index: 0)];
      expect(matchMessageIds(messages, ''), isEmpty);
      expect(matchMessageIds(messages, '   '), isEmpty);
    });
  });

  group('shipped pricing', () {
    test('presets carry prices and they survive storage', () async {
      final harness = await TestHarness.create(seedChats: false);
      addTearDown(harness.dispose);

      final providers = await harness.container
          .read(providerRepositoryProvider)
          .all();

      final priced = <String>[];
      for (final provider in providers) {
        for (final model in provider.models) {
          if (model.pricingJson != null) {
            priced.add('${provider.id}::${model.id}');
          }
        }
      }

      // A fresh install must be useful without typing anything: the cost view
      // is only worth having if the shipping models know their rates.
      expect(priced, isNotEmpty);
      expect(priced, contains('openai::gpt-4o'));
      expect(priced, contains('deploy::deepseek-ai/deepseek-v4.1-flash-1017'));
    });

    test('different models in one provider keep their own price', () async {
      final providers = ProviderPresets.all
          .firstWhere((p) => p.id == 'openai');
      final big = providers.models.firstWhere((m) => m.id == 'gpt-4o');
      final small = providers.models.firstWhere((m) => m.id == 'gpt-4o-mini');

      final bigPrice = ModelPricing.tryParse(big.pricingJson)!;
      final smallPrice = ModelPricing.tryParse(small.pricingJson)!;

      expect(
        bigPrice.output,
        greaterThan(smallPrice.output * 5),
        reason: 'a flagship model costs far more than its mini sibling',
      );
    });
  });

  group('cost aggregation', () {
    ChatMessageEntity turn({
      required String model,
      required String provider,
      int? prompt,
      int? completion,
      int? total,
    }) {
      return ChatMessageEntity(
        id: 'm-$model-$prompt-$completion',
        chatId: 'c1',
        role: MessageRole.assistant,
        content: 'x',
        state: MessageState.complete,
        sortIndex: 0,
        createdAt: DateTime(2026, 12, 1),
        modelId: model,
        providerId: provider,
        tokenCount: total,
        promptTokens: prompt,
        completionTokens: completion,
      );
    }

    // Prices are keyed by provider *and* model, because one provider sells
    // models at very different rates.
    const pricing = {
      'p1::a': ModelPricing(input: 3, output: 15),
      'p1::b': ModelPricing(input: 3, output: 15),
    };

    test('sums prompt and completion separately', () {
      final summary = summariseCost(
        messages: [
          turn(model: 'a', provider: 'p1', prompt: 1000, completion: 500),
          turn(model: 'a', provider: 'p1', prompt: 2000, completion: 1000),
        ],
        pricingByProvider: pricing,
      );

      expect(summary.promptTokens, 3000);
      expect(summary.completionTokens, 1500);
      expect(summary.totalTokens, 4500);
      expect(summary.total, isNotNull);
    });

    test('a model without a price leaves the money unknown', () {
      final summary = summariseCost(
        messages: [
          turn(model: 'b', provider: 'unknown', prompt: 1000, completion: 500),
        ],
        pricingByProvider: pricing,
      );

      expect(summary.totalTokens, 1500);
      expect(summary.total, isNull);
    });

    test('a turn with only a total counts as estimated', () {
      final summary = summariseCost(
        messages: [turn(model: 'a', provider: 'p1', total: 900)],
        pricingByProvider: pricing,
      );

      expect(summary.estimatedTurns, 1);
      expect(summary.isEstimated, isTrue);
      // No split was reported, so everything is treated as output.
      expect(summary.completionTokens, 900);
    });

    test('the exact total matches a hand calculation', () {
      // 1M input at $3 and 1M output at $15.
      final summary = summariseCost(
        messages: [
          turn(
            model: 'a',
            provider: 'p1',
            prompt: 1000000,
            completion: 1000000,
          ),
        ],
        pricingByProvider: pricing,
      );
      expect(summary.total, closeTo(18, 0.0001));
    });
  });
}
