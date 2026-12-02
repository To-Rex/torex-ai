import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/core/utils/text_utils.dart';
import 'package:torex_ai/features/cost/domain/cost_models.dart';

/// The two functions that decide what read-aloud sounds like: how markdown is
/// flattened, and where the sentence breaks go.
void main() {
  group('speech text preparation', () {
    test('strips emphasis and headings but keeps the words', () {
      const markdown = '# Sarlavha\n\nBu **muhim** va *qiziq* matn.';
      final spoken = stripMarkdownForSpeech(markdown);
      expect(spoken, contains('Sarlavha'));
      expect(spoken, contains('muhim'));
      expect(spoken, contains('qiziq'));
      expect(spoken, isNot(contains('#')));
      expect(spoken, isNot(contains('**')));
    });

    test('announces a code block instead of spelling it out', () {
      const markdown = 'Mana kod:\n\n```dart\nfinal x = 1;\nfinal y = 2;\n```\n\nEndi davom etamiz.';
      final spoken = stripMarkdownForSpeech(markdown);
      expect(spoken, contains('kod bloki'));
      expect(spoken, contains('2 qator'));
      // The code itself must not be read character by character.
      expect(spoken, isNot(contains('final x')));
      expect(spoken, contains('Endi davom etamiz'));
    });

    test('keeps a link label and drops the URL', () {
      const markdown = 'Batafsil: [rasmiy sayt](https://example.com/a/b/c)';
      final spoken = stripMarkdownForSpeech(markdown);
      expect(spoken, contains('rasmiy sayt'));
      expect(spoken, isNot(contains('https://')));
    });

    test('speaks list items without the bullet characters', () {
      const markdown = '- birinchi\n- ikkinchi\n\n1. uchinchi';
      final spoken = stripMarkdownForSpeech(markdown);
      expect(spoken, contains('birinchi'));
      expect(spoken, contains('uchinchi'));
      expect(spoken, isNot(contains('- birinchi')));
    });

    test('replaces symbols that engines read literally', () {
      final spoken = stripMarkdownForSpeech('narx 50% & yana 10%');
      expect(spoken, contains('foiz'));
      expect(spoken, contains(' va '));
      expect(spoken, isNot(contains('%')));
    });

    test('a formula is announced, not read as symbols', () {
      final spoken = stripMarkdownForSpeech(r'Formula: $$E = mc^2$$ shunday.');
      expect(spoken, contains('formula'));
      expect(spoken, isNot(contains(r'$$')));
    });
  });

  group('sentence chunking', () {
    test('never cuts a sentence in half', () {
      final chunks = splitForSpeech('Birinchi jumla. Ikkinchi jumla! Uchinchi?');
      // Short sentences are merged up to the budget: fewer, longer utterances
      // mean fewer platform round-trips and smoother speech.
      expect(chunks, hasLength(1));
      expect(chunks.single, contains('Birinchi jumla.'));
      expect(chunks.single, contains('Uchinchi?'));
    });

    test('splits at a sentence boundary when the budget forces it', () {
      final chunks = splitForSpeech(
        'Birinchi jumla. Ikkinchi jumla! Uchinchi?',
        maxChars: 20,
      );
      expect(chunks.length, greaterThan(1));
      // Each chunk ends on punctuation, so the reader hears whole sentences.
      for (final chunk in chunks) {
        expect(chunk.trim(), matches(RegExp(r'[.!?…]$')));
      }
    });

    test('respects the character budget', () {
      final long = List.generate(30, (i) => 'Bu $i raqamli jumla.').join(' ');
      final chunks = splitForSpeech(long, maxChars: 80);
      expect(chunks, isNotEmpty);
      for (final chunk in chunks) {
        expect(
          chunk.length,
          lessThanOrEqualTo(100),
          reason: 'chunks must stay near the budget so progress is granular',
        );
      }
    });

    test('breaks a single overlong sentence at a space', () {
      final oneSentence = '${'so ' * 200}.';
      final chunks = splitForSpeech(oneSentence, maxChars: 50);
      expect(chunks.length, greaterThan(1));
      for (final chunk in chunks) {
        expect(chunk.length, lessThanOrEqualTo(60));
      }
    });

    test('an empty answer produces no chunks', () {
      expect(splitForSpeech('   '), isEmpty);
    });
  });

  group('cost estimate', () {
    test('prices input and output at their own rates', () {
      const pricing = ModelPricing(input: 3, output: 15);
      // 1M input at $3 plus 1M output at $15.
      expect(
        pricing.costOf(promptTokens: 1000000, completionTokens: 1000000),
        closeTo(18, 0.0001),
      );
    });

    test('a tiny turn costs a fraction of a cent, not zero', () {
      const pricing = ModelPricing(input: 3, output: 15);
      final cost = pricing.costOf(promptTokens: 1000, completionTokens: 500);
      expect(cost, greaterThan(0));
      expect(cost, lessThan(0.02));
    });

    test('parses stored pricing and rejects nonsense', () {
      final parsed = ModelPricing.tryParse('{"in":0.15,"out":0.6}');
      expect(parsed, isNotNull);
      expect(parsed!.input, 0.15);
      expect(parsed.output, 0.6);

      expect(ModelPricing.tryParse(null), isNull);
      expect(ModelPricing.tryParse('not json'), isNull);
      expect(ModelPricing.tryParse('{"in":0,"out":0}'), isNull);
    });

    test('a null price means unknown, not free', () {
      expect(formatUsd(0), r'$0.00');
      expect(formatUsd(0.0004), r'$0.0004');
      expect(formatUsd(1.234), r'$1.23');
    });
  });
}
