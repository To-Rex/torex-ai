import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/features/chat/domain/chat_models.dart';
import 'package:torex_ai/features/personalization/domain/style_analyzer.dart';
import 'package:torex_ai/features/personalization/domain/style_profile.dart';

/// The analyser is the whole feature's judgement. These pin what it is allowed
/// to infer, what it must refuse to infer, and how honest the output is.
void main() {
  StyleInput turn(String text, {int hour = 10, int day = 1}) => StyleInput(
    text: text,
    createdAt: DateTime(2026, 12, day, hour),
  );

  List<StyleInput> repeats(String text, int count, {int hour = 10}) => [
    for (var i = 0; i < count; i++) turn(text, hour: hour, day: (i % 28) + 1),
  ];

  group('insufficient data', () {
    test('a handful of messages produces no profile', () {
      final profile = StyleAnalyzer.analyse([
        turn('Salom'),
        turn('Qanday ishlaysiz?'),
      ]);
      expect(profile.isEmpty, isTrue);
      expect(profile.guide, isEmpty);
      expect(profile.sampleSize, 2);
    });

    test('assistant messages are ignored entirely', () {
      final profile = StyleAnalyzer.analyse([
        for (var i = 0; i < 20; i++)
          StyleInput(
            text: 'Bu juda uzun sun’iy javob matni shu yerda takrorlanadi. ' * 4,
            createdAt: DateTime(2026, 12, 1),
            role: MessageRole.assistant,
          ),
      ]);
      expect(profile.sampleSize, 0);
      expect(profile.isEmpty, isTrue);
    });

    test('placeholder turns written by the app are not the reader', () {
      final profile = StyleAnalyzer.analyse([
        for (var i = 0; i < 12; i++) turn('[photo omitted to save context]'),
      ]);
      expect(profile.sampleSize, 0);
    });
  });

  group('form, never beliefs', () {
    test('short questions yield a brevity preference', () {
      final profile = StyleAnalyzer.analyse(
        repeats('Narxi qancha?', 12),
      );
      expect(
        profile.traits.map((t) => t.id),
        contains('brief'),
      );
      expect(profile.guide, contains('concisely'));
    });

    test('long questions yield a depth preference', () {
      final profile = StyleAnalyzer.analyse(
        repeats(
          'Bu masalani chuqur tahlil qilib bering, chunki men turli '
          'yondashuvlarni solishtirmoqchiman va qaysi biri menga '
          'mos kelishini tushunishim kerak. Shuningdek tarixi va '
          'kelajakdagi istiqbollari haqida ham aytib o‘tsangiz.',
          12,
        ),
      );
      expect(profile.traits.map((t) => t.id), contains('detailed'));
      expect(profile.guide, contains('depth'));
    });

    test('list-shaped questions ask for structure', () {
      final profile = StyleAnalyzer.analyse(
        repeats('Ro‘yxat qilib bering: 1. afzalliklar 2. kamchiliklar', 12),
      );
      expect(profile.traits.map((t) => t.id), contains('structured'));
      expect(profile.guide, contains('lists'));
    });

    test('technical vocabulary is noticed', () {
      final profile = StyleAnalyzer.analyse(
        repeats('Flutter kodida bu function xato beradi, API test qildim', 12),
      );
      expect(profile.traits.map((t) => t.id), contains('technical'));
    });

    test('code fences imply a code-preferring reader', () {
      final profile = StyleAnalyzer.analyse(
        repeats('Mana kod:\n```dart\nfinal x = 1;\n```\nNega ishlamaydi?', 14),
      );
      expect(profile.traits.map((t) => t.id), contains('code'));
      expect(profile.guide, contains('code examples'));
    });

    test('the profile never claims to know opinions or character', () {
      final profile = StyleAnalyzer.analyse(
        repeats('Men konservativ fikrdaman, soliqlar past bo‘lishi kerak', 12),
      );
      // Only form-related trait ids may appear.
      final allowed = {
        'language',
        'brief',
        'detailed',
        'balanced',
        'structured',
        'technical',
        'formal',
        'casual',
        'code',
        'rhythm',
      };
      expect(profile.traits.map((t) => t.id).toSet().difference(allowed), isEmpty);
      // And the guide is instructions to the assistant, not a personality claim.
      expect(profile.guide.toLowerCase(), isNot(contains('conservative')));
      expect(profile.guide.toLowerCase(), isNot(contains('believes')));
    });
  });

  group('language', () {
    test('Cyrillic writing is recognised as Russian', () {
      final profile = StyleAnalyzer.analyse(
        repeats('Подскажите пожалуйста как это работает', 12),
      );
      expect(profile.languageCode, 'ru');
      expect(profile.guide, contains('Russian'));
    });

    test('Uzbek Latin with its apostrophes is recognised', () {
      final profile = StyleAnalyzer.analyse(
        repeats('O‘zbek tilida yozaman, so‘zlaringizni tushunaman', 12),
      );
      expect(profile.languageCode, 'uz');
      expect(profile.guide, contains('Uzbek'));
    });

    test('plain English is recognised', () {
      final profile = StyleAnalyzer.analyse(
        repeats('Can you explain how this feature works please', 12),
      );
      expect(profile.languageCode, 'en');
      expect(profile.guide, contains('English'));
    });
  });

  group('honesty', () {
    test('a small sample is marked provisional', () {
      final profile = StyleAnalyzer.analyse(repeats('Qisqa savol', 10));
      expect(profile.isProvisional, isTrue);
    });

    test('a large sample is not provisional', () {
      final profile = StyleAnalyzer.analyse(repeats('Qisqa savol', 60));
      expect(profile.isProvisional, isFalse);
    });

    test('every trait carries the measurement behind it', () {
      final profile = StyleAnalyzer.analyse(repeats('Qisqa savol', 20));
      for (final trait in profile.traits) {
        expect(
          trait.evidence,
          isNotEmpty,
          reason: 'trait ${trait.id} gives no reason to be believed',
        );
      }
    });

    test('confidence grows with evidence but stays below certainty', () {
      final few = StyleAnalyzer.analyse(repeats('Qisqa savol', 10));
      final many = StyleAnalyzer.analyse(repeats('Qisqa savol', 200));

      final fewBrief = few.traits.firstWhere((t) => t.id == 'brief');
      final manyBrief = many.traits.firstWhere((t) => t.id == 'brief');

      expect(manyBrief.confidence, greaterThan(fewBrief.confidence));
      expect(manyBrief.confidence, lessThan(1.0));
    });
  });

  group('persistence', () {
    test('a profile round-trips through JSON', () {
      final original = StyleAnalyzer.analyse(
        repeats('Flutter kodida xato, ro‘yxat qilib bering', 20),
      );
      final decoded = StyleProfile.decode(original.encode());

      expect(decoded, isNotNull);
      expect(decoded!.sampleSize, original.sampleSize);
      expect(decoded.guide, original.guide);
      expect(decoded.traits.length, original.traits.length);
      expect(decoded.languageCode, original.languageCode);
    });

    test('a corrupt profile decodes to null instead of throwing', () {
      expect(StyleProfile.decode('{not json'), isNull);
      expect(StyleProfile.decode(''), isNull);
      expect(StyleProfile.decode(null), isNull);
      expect(StyleProfile.decode('{"traits":[]}'), isNull);
    });
  });

  group('topics', () {
    test('recurring subjects surface, one-off words do not', () {
      final profile = StyleAnalyzer.analyse([
        ...repeats('Flutter bilan ishlayman, Flutterda xato bor', 6),
        ...repeats('Python haqida aytib bering', 6),
        turn('Bir marta aytilgan tasodifiy soz'),
      ]);
      expect(profile.topics, contains('flutter'));
      expect(profile.topics, contains('python'));
      expect(profile.topics, isNot(contains('tasodifiy')));
    });
  });

  group('guide', () {
    test('the guide stays short enough to pay for on every request', () {
      final profile = StyleAnalyzer.analyse([
        ...repeats('Flutter kodida ro‘yxat qilib bering, juda batafsil', 40),
      ]);
      expect(
        profile.guide.length,
        lessThan(600),
        reason: 'this block is sent with every single message',
      );
    });

    test('an empty profile has no guide at all', () {
      final profile = StyleAnalyzer.analyse([turn('a'), turn('b')]);
      expect(profile.guide, isEmpty);
    });
  });
}
