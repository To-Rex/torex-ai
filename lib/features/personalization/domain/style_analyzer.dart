import 'dart:math' as math;

import '../../chat/domain/chat_models.dart';
import 'style_profile.dart';

/// The reader's own turns, which is what a style profile is built from.
class StyleInput {
  const StyleInput({
    required this.text,
    required this.createdAt,
    this.role = MessageRole.user,
    this.languageHint = '',
  });

  final String text;
  final DateTime createdAt;
  final MessageRole role;

  /// The app's UI language, used only when the text itself is ambiguous.
  final String languageHint;
}

/// Derives a style profile from the reader's messages, locally.
///
/// Everything here is counting and arithmetic: no model runs, nothing leaves
/// the device, and the result is reproducible. That is the point -- a profile
/// built by asking a provider to "analyse the user" would mean shipping the
/// entire history somewhere, which is exactly what this app promises not to do.
///
/// The output describes *form*: length, structure, tone, language, topics. It
/// never claims to know what the reader believes, and each trait carries the
/// measurement behind it so the reader can disagree with the machine.
abstract final class StyleAnalyzer {
  /// Below this many messages there is not enough signal to say anything.
  static const minSamples = 8;

  /// Above this, older messages add little and the computation gets slow.
  static const maxSamples = 400;

  static StyleProfile analyse(
    List<StyleInput> input, {
    DateTime? now,
    String fallbackLanguage = 'uz',
  }) {
    final messages = input
        .where((m) => m.role == MessageRole.user)
        .where((m) => _meaningful(m.text))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final sample = messages.take(maxSamples).toList();
    if (sample.length < minSamples) {
      return StyleProfile(
        traits: const [],
        guide: '',
        sampleSize: sample.length,
        computedAt: now ?? DateTime.now(),
      );
    }

    final traits = <StyleTrait>[];
    final lengths = sample.map((m) => m.text.trim().length).toList()..sort();
    final median = _percentile(lengths, 0.5);
    final mean = lengths.reduce((a, b) => a + b) / lengths.length;

    // ---- language
    final language = _dominantLanguage(sample, fallbackLanguage);
    if (language.isNotEmpty) {
      traits.add(
        StyleTrait(
          id: 'language',
          label: _languageLabel(language),
          confidence: _languageConfidence(sample, language),
          evidence: '${sample.length} xabar ichida',
        ),
      );
    }

    // ---- answer length preference
    if (median <= 45) {
      traits.add(
        StyleTrait(
          id: 'brief',
          label: 'Qisqa savollar beradi — qisqa javob kutadi',
          confidence: _confidenceFor(sample.length),
          evidence: 'o‘rtacha ${median.round()} belgi',
        ),
      );
    } else if (median >= 180) {
      traits.add(
        StyleTrait(
          id: 'detailed',
          label: 'Batafsil savollar beradi — chuqur javobni afzal ko‘radi',
          confidence: _confidenceFor(sample.length),
          evidence: 'o‘rtacha ${median.round()} belgi',
        ),
      );
    } else {
      traits.add(
        StyleTrait(
          id: 'balanced',
          label: 'O‘rtacha uzunlikdagi savollar',
          confidence: _confidenceFor(sample.length),
          evidence: 'o‘rtacha ${median.round()} belgi',
        ),
      );
    }

    // ---- structure: lists and steps
    final structured = sample
        .where((m) => _wantsStructure(m.text))
        .length;
    final structureShare = structured / sample.length;
    if (structureShare >= 0.3) {
      traits.add(
        StyleTrait(
          id: 'structured',
          label: 'Ro‘yxat va bosqichma-bosqich javoblarni so‘raydi',
          confidence: _confidenceFor(structured),
          evidence: '${(structureShare * 100).round()}% savolda',
        ),
      );
    }

    // ---- technical register
    final technical = sample.where((m) => _looksTechnical(m.text)).length;
    final technicalShare = technical / sample.length;
    if (technicalShare >= 0.25) {
      traits.add(
        StyleTrait(
          id: 'technical',
          label: 'Texnik mavzularda ko‘p so‘raydi',
          confidence: _confidenceFor(technical),
          evidence: '${(technicalShare * 100).round()}% savolda',
        ),
      );
    }

    // ---- formality
    final formal = sample.where((m) => _isFormal(m.text)).length;
    final formalShare = formal / sample.length;
    if (formalShare >= 0.6) {
      traits.add(
        StyleTrait(
          id: 'formal',
          label: 'Rasmiy ohangda yozadi',
          confidence: _confidenceFor(formal),
          evidence: '${(formalShare * 100).round()}% savolda',
        ),
      );
    } else if (formalShare <= 0.2) {
      traits.add(
        StyleTrait(
          id: 'casual',
          label: 'Chatga o‘xshash, erkin ohangda yozadi',
          confidence: _confidenceFor(sample.length - formal),
          evidence: '${((1 - formalShare) * 100).round()}% savolda',
        ),
      );
    }

    // ---- code
    final withCode = sample.where((m) => m.text.contains('```')).length;
    if (withCode / sample.length >= 0.15) {
      traits.add(
        StyleTrait(
          id: 'code',
          label: 'Kod bilan ishlaydi — kod misoli bilan javob berilsin',
          confidence: _confidenceFor(withCode),
          evidence: '$withCode savolda kod',
        ),
      );
    }

    // ---- time of day
    final hour = _modeHour(sample);
    if (hour != null) {
      traits.add(
        StyleTrait(
          id: 'rhythm',
          label: _rhythmLabel(hour),
          confidence: 0.4,
          evidence: 'ko‘proq soat ${hour.toString().padLeft(2, '0')}:00 atrofida',
        ),
      );
    }

    // ---- topics
    final topics = _topics(sample);

    return StyleProfile(
      traits: traits,
      guide: _guide(traits, topics: topics, meanLength: mean),
      sampleSize: sample.length,
      computedAt: now ?? DateTime.now(),
      languageCode: language,
      topics: topics,
    );
  }

  // ---- prompt ------------------------------------------------------------

  /// The block appended to the system prompt.
  ///
  /// Written as instructions to the assistant, not as a description of the
  /// person: the goal is a better-formatted answer, not mimicry.
  static String _guide(
    List<StyleTrait> traits, {
    required List<String> topics,
    required double meanLength,
  }) {
    final lines = <String>[];

    for (final trait in traits) {
      switch (trait.id) {
        case 'brief':
          lines.add('Answer concisely. Lead with the answer; no preamble.');
        case 'detailed':
          lines.add('Go into depth; explain the reasoning, not just the result.');
        case 'balanced':
          lines.add('Answer in a few short paragraphs, not an essay.');
        case 'structured':
          lines.add('Prefer short lists and numbered steps over prose.');
        case 'technical':
          lines.add('Assume technical fluency; keep terminology precise.');
        case 'formal':
          lines.add('Keep a measured, professional tone.');
        case 'casual':
          lines.add('Keep the tone natural and conversational.');
        case 'code':
          lines.add('Show runnable code examples where they help.');
        case 'language':
          // Handled below so it stays a single, explicit line.
          break;
        default:
          break;
      }
    }

    if (topics.isNotEmpty) {
      lines.add(
        'Recurring subjects: ${topics.take(4).join(', ')}. '
        'Assume familiarity with them instead of explaining the basics.',
      );
    }

    // The reply language follows the reader's, which is the strongest signal.
    final language = traits.where((t) => t.id == 'language').firstOrNull;
    if (language != null) {
      final code = switch (language.evidence) {
        _ => _languageCodeOf(language.label),
      };
      if (code.isNotEmpty) {
        lines.add('Reply in ${_languageName(code)}.');
      }
    }

    return lines.join('\n');
  }

  // ---- measurement helpers ----------------------------------------------

  static bool _meaningful(String text) {
    final trimmed = text.trim();
    if (trimmed.length < 3) return false;
    // Placeholder turns the app writes itself are not the reader's words.
    if (trimmed.startsWith('[') && trimmed.endsWith(']')) return false;
    return true;
  }

  static double _confidenceFor(int support) {
    // Confidence rises with evidence but saturates: after a few dozen examples
    // more data does not make the inference much more certain.
    return (0.35 + math.log(support + 1) / math.log(60) * 0.5).clamp(0.0, 0.92);
  }

  static double _percentile(List<int> sorted, double p) {
    if (sorted.isEmpty) return 0;
    final index = ((sorted.length - 1) * p).round();
    return sorted[index].toDouble();
  }

  /// Cyrillic implies Russian; Latin script needs the Uzbek-specific letters to
  /// separate it from English.
  static String _dominantLanguage(List<StyleInput> sample, String fallback) {
    var cyrillic = 0;
    var uzbek = 0;
    var latin = 0;

    for (final message in sample) {
      final text = message.text;
      final cyr = RegExp(r'[\u0400-\u04FF]').allMatches(text).length;
      final latinLetters = RegExp(r'[A-Za-z]').allMatches(text).length;

      if (cyr > latinLetters) {
        cyrillic++;
        continue;
      }

      // Uzbek Latin is identified by its own vocabulary and morphology, not by
      // punctuation alone: technical sentences mix in English nouns ("Flutter
      // kodida"), so counting English-looking words would misclassify them.
      final words = text
          .toLowerCase()
          .split(RegExp(r'[^\p{L}]+', unicode: true))
          .where((w) => w.length > 1)
          .toList();
      if (words.isEmpty) continue;

      var uzbekHits = 0;
      var englishHits = 0;
      for (final word in words) {
        if (_uzbekWords.contains(word) || _uzbekSuffix.hasMatch(word)) {
          uzbekHits++;
        } else if (_englishWords.contains(word)) {
          englishHits++;
        }
      }

      if (uzbekHits > englishHits) {
        uzbek++;
      } else if (englishHits > 0) {
        latin++;
      } else {
        // Ambiguous word list (e.g. a bare model name); do not vote.
        continue;
      }
    }

    if (cyrillic >= uzbek && cyrillic >= latin) return 'ru';
    if (uzbek >= latin && uzbek > 0) return 'uz';
    return latin > 0 ? 'en' : fallback;
  }

  /// High-frequency Uzbek function words. A sentence with several of these is
  /// Uzbek regardless of any English terms inside it.
  static const _uzbekWords = {
    'va', 'bu', 'shu', 'uchun', 'bilan', 'ham', 'lekin', 'yoki', 'qanday',
    'nima', 'nega', 'qaysi', 'qancha', 'kerak', 'bo‘ladi', 'boladi', 'haqida',
    'ayting', 'bering', 'mumkin', 'juda', 'yana', 'endi', 'keyin', 'oldin',
    'men', 'sen', 'biz', 'siz', 'ular', 'bor', 'yo‘q', 'yoq', 'kabi', 'hamda',
    'qilib', 'qiling', 'bo‘lsin', 'kerakmi', 'tushuntirib',
  };

  /// Agglutinative suffixes that English does not share.
  static final _uzbekSuffix = RegExp(
    r'(da|dan|ning|lar|larga|larni|dagi|ga|ni|mi|chi|lik|siz)$',
  );

  static const _englishWords = {
    'the', 'and', 'for', 'with', 'what', 'how', 'why', 'when', 'where', 'this',
    'that', 'from', 'about', 'does', 'can', 'you', 'are', 'was', 'were', 'is',
    'please', 'could', 'would', 'should', 'explain', 'tell', 'show', 'give',
    'need', 'want', 'know', 'make', 'use', 'using', 'works', 'work',
  };

  static double _languageConfidence(List<StyleInput> sample, String code) {
    var matches = 0;
    for (final message in sample) {
      final hasCyrillic = RegExp(r'[\u0400-\u04FF]').hasMatch(message.text);
      if (code == 'ru' ? hasCyrillic : !hasCyrillic) matches++;
    }
    return _confidenceFor(matches);
  }

  static String _languageLabel(String code) => switch (code) {
    'ru' => 'Rus tilida yozadi',
    'en' => 'Ingliz tilida yozadi',
    _ => 'O‘zbek tilida yozadi',
  };

  static String _languageCodeOf(String label) => switch (label) {
    'Rus tilida yozadi' => 'ru',
    'Ingliz tilida yozadi' => 'en',
    'O‘zbek tilida yozadi' => 'uz',
    _ => '',
  };

  static String _languageName(String code) => switch (code) {
    'ru' => 'Russian',
    'en' => 'English',
    _ => 'Uzbek',
  };

  static bool _wantsStructure(String text) {
    final lower = text.toLowerCase();
    const markers = [
      'ro‘yxat', 'royxat', 'list', 'step', 'bosqich', 'band', 'punkt',
      'solishtir', 'compare', 'jadval', 'table', '1.', '2.',
    ];
    return markers.any(lower.contains) ||
        // A message that is itself a list implies a list-shaped answer.
        RegExp(r'(^|\n)\s*[-*•]\s', multiLine: true).hasMatch(text) ||
        RegExp(r'(^|\n)\s*\d+[.)]\s', multiLine: true).hasMatch(text);
  }

  static bool _looksTechnical(String text) {
    final lower = text.toLowerCase();
    const markers = [
      'kod', 'code', 'function', 'funksiya', 'api', 'bug', 'xato', 'error',
      'flutter', 'dart', 'python', 'sql', 'database', 'baza', 'server',
      'deploy', 'git', 'test', 'dizayn', 'ui', 'ux', 'class', 'variable',
    ];
    if (markers.any(lower.contains)) return true;
    return text.contains('```') || RegExp(r'[{}();=]').allMatches(text).length > 3;
  }

  static bool _isFormal(String text) {
    final lower = text.toLowerCase();
    // Russian formal plural is the reliable signal in Cyrillic.
    if (RegExp(r'\b(вы|вам|вас|пожалуйста)\b').hasMatch(lower)) return true;
    // Uzbek polite address.
    if (lower.contains('iltimos') || lower.contains('marhamat')) return true;
    if (lower.contains('please') || lower.contains('could you')) return true;
    // Capitalised, punctuated sentence with no chat slang.
    final startsUpper = text.isNotEmpty && text[0] == text[0].toUpperCase();
    final hasSlang = RegExp(r'\b(salom|привет|hey|yeah|lol)\b').hasMatch(lower);
    final endsPunct = RegExp(r'[.!?]$').hasMatch(text.trim());
    return startsUpper && endsPunct && !hasSlang;
  }

  static int? _modeHour(List<StyleInput> sample) {
    final counts = <int, int>{};
    for (final message in sample) {
      counts.update(message.createdAt.hour, (v) => v + 1, ifAbsent: () => 1);
    }
    if (counts.isEmpty) return null;
    final best = counts.entries.reduce((a, b) => a.value >= b.value ? a : b);
    // A single outlier hour is not a rhythm.
    if (best.value < 3) return null;
    return best.key;
  }

  static String _rhythmLabel(int hour) {
    if (hour >= 5 && hour < 11) return 'Ertalab ishlaydi';
    if (hour >= 11 && hour < 17) return 'Kunduzi ishlaydi';
    if (hour >= 17 && hour < 23) return 'Kechqurun ishlaydi';
    return 'Kechasi ishlaydi';
  }

  /// Frequent meaningful words in the reader's messages.
  ///
  /// Cheap frequency counting, not topic modelling: it surfaces words the
  /// reader keeps returning to, which is enough to say "you work on Flutter".
  static List<String> _topics(List<StyleInput> sample) {
    final counts = <String, int>{};
    for (final message in sample) {
      final words = message.text
          .toLowerCase()
          // Keep the tutuq belgisi: splitting on it turns "ro'yxat" into two
          // meaningless fragments.
          .replaceAll(RegExp(r'[ʻʼ‘’]'), r"'")
          .replaceAll(RegExp(r"[^\p{L}\p{N}'\s]", unicode: true), ' ')
          .replaceAll(RegExp(r"(^|\s)'|'(\s|$)"), ' ')
          .split(RegExp(r'\s+'))
          .where((w) => w.length >= 4)
          .where((w) => !_stopWords.contains(w))
          // A verb form is not a subject. Uzbek is agglutinative, so these
          // surface often and mean nothing as topics.
          .where((w) => !_verbLike.hasMatch(w));
      // Each message contributes a word once, so one long message cannot
      // dominate the topic list.
      for (final word in words.toSet()) {
        counts.update(word, (v) => v + 1, ifAbsent: () => 1);
      }
    }
    final ranked = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return ranked
        .where((e) => e.value >= 2)
        .take(6)
        .map((e) => e.key)
        .toList();
  }

  /// Common Uzbek/Russian verb endings. Cheap and effective: a word ending in
  /// these is describing an action, not naming a subject.
  static final _verbLike = RegExp(
    r'(ish|moq|gan|kan|di|ti|ib|ing|aydi|ydi|adi|edi)$',
  );

  static const _stopWords = {
    'qanday', 'nima', 'uchun', 'bilan', 'haqida', 'kerak', 'boladi', 'bo‘ladi',
    'mumkin', 'bering', 'ayting', 'yordam', 'iltimos', 'salom',
    'что', 'как', 'это', 'для', 'или', 'если', 'можно', 'нужно', 'пожалуйста',
    'the', 'and', 'for', 'with', 'what', 'how', 'this', 'that', 'from',
    'please', 'could', 'would', 'should', 'about', 'there', 'their',
  };
}
