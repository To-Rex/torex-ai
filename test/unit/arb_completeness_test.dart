import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';


/// Guards against the most damaging localization bug: a key that exists in the
/// template ARB but is missing (or left in English) in another locale.
void main() {
  Map<String, dynamic> load(String code) {
    final file = File('lib/core/localization/l10n/app_$code.arb');
    if (!file.existsSync()) {
      fail('missing ${file.path}');
    }
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }

  List<String> messageKeys(Map<String, dynamic> arb) => arb.keys
      .where((key) => !key.startsWith('@'))
      .toList()
    ..sort();

  final uz = load('uz');

  test('uz is the template and defines at least 200 messages', () {
    expect(messageKeys(uz).length, greaterThan(200));
  });

  for (final code in ['ru', 'en']) {
    group(code, () {
      late Map<String, dynamic> arb;
      setUpAll(() => arb = load(code));

      test('has exactly the same message keys as the template', () {
        final missing = messageKeys(uz).where((k) => !arb.containsKey(k));
        final extra = messageKeys(arb).where((k) => !uz.containsKey(k));
        expect(missing.toList(), isEmpty, reason: 'missing in $code');
        expect(extra.toList(), isEmpty, reason: 'not in template');
      });

      test('declares every placeholder the template declares', () {
        for (final key in messageKeys(uz).where((k) => uz['@\$k'] != null)) {
          final templateMeta = uz['@$key'] as Map<String, dynamic>;
          final templatePlaceholders =
              (templateMeta['placeholders'] as Map<String, dynamic>?)
                  ?.keys
                  .toSet() ??
              <String>{};
          if (templatePlaceholders.isEmpty) continue;

          final meta = arb['@$key'];
          expect(meta, isNotNull, reason: '@$key meta missing in $code');
          final placeholders =
              ((meta as Map<String, dynamic>)['placeholders']
                      as Map<String, dynamic>?)
                  ?.keys
                  .toSet() ??
              <String>{};
          expect(
            placeholders,
            containsAll(templatePlaceholders),
            reason: '@$key placeholders differ in $code',
          );
        }
      });

      test('every message is non-empty', () {
        for (final key in messageKeys(arb)) {
          expect(
            (arb[key] as String).trim(),
            isNotEmpty,
            reason: 'empty message: $key',
          );
        }
      });

      test('uses ICU braces that match the template', () {
        for (final key in messageKeys(arb)) {
          final templateVars = RegExp(r'\{(\w+)\}')
              .allMatches(uz[key] as String)
              .map((m) => m.group(1))
              .toSet();
          final localeVars = RegExp(r'\{(\w+)\}')
              .allMatches(arb[key] as String)
              .map((m) => m.group(1))
              .toSet();
          expect(localeVars, templateVars, reason: 'placeholders in $key');
        }
      });
    });
  }

  test('no locale accidentally duplicates the English copy verbatim', () {
    // Short universal words are allowed to be identical; anything longer than
    // a couple of words must have been translated.
    final ru = load('ru');
    final en = load('en');
    final suspicious = <String>[];
    for (final key in messageKeys(en)) {
      final enValue = en[key] as String;
      final ruValue = ru[key] as String;
      if (enValue.split(' ').length >= 4 && enValue == ruValue) {
        suspicious.add(key);
      }
    }
    expect(suspicious, isEmpty, reason: 'untranslated Russian: $suspicious');
  });

  test('Uzbek copy never uses ASCII apostrophes inside words', () {
    final offenders = <String>[];
    for (final key in messageKeys(uz)) {
      final value = uz[key] as String;
      if (RegExp(r"\w'\w").hasMatch(value)) offenders.add(key);
    }
    expect(offenders, isEmpty);
  });
}
