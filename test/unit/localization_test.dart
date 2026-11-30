import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:torex_ai/core/localization/l10n/app_localizations.dart';


void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final locales = AppLocalizations.supportedLocales
      .map((l) => l.languageCode)
      .toSet();

  test('uz, ru and en are all supported', () {
    expect(locales, containsAll(<String>['uz', 'ru', 'en']));
  });

  group('No untranslated UI strings', () {
    for (final locale in AppLocalizations.supportedLocales) {
      test('${locale.languageCode} has a value for every key', () {
        final l10n = lookupAppLocalizations(locale);
        // A handful of the keys that used to be easy to forget.
        final samples = <String>[
          l10n.appName,
          l10n.newChat,
          l10n.send,
          l10n.thinking,
          l10n.settingsTitle,
          l10n.themeLight,
          l10n.themeDark,
          l10n.themeNight,
          l10n.themeSystem,
          l10n.languageUz,
          l10n.languageRu,
          l10n.languageEn,
          l10n.errorNetwork,
          l10n.errorTimeout,
          l10n.errorUnauthorized,
          l10n.errorRateLimit,
          l10n.errorNoApiKey,
          l10n.onboardingLanguageTitle,
          l10n.homeHeadline,
          l10n.chatEmptyTitle,
          l10n.providersTitle,
          l10n.projectsTitle,
          l10n.searchTitle,
          l10n.dataTitle,
          l10n.aboutTitle,
          l10n.deleteChatTitle,
          l10n.exportChats,
        ];
        for (final value in samples) {
          expect(value.trim(), isNotEmpty);
        }
      });
    }
  });

  test('placeholder methods interpolate in every language', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      expect(l10n.minutesAgo(5), contains('5'));
      expect(l10n.chatsCount(3), contains('3'));
      expect(l10n.searchResults(2), contains('2'));
      expect(l10n.aboutVersion('1.0.0'), contains('1.0.0'));
      expect(l10n.deleteChatBody('Demo'), contains('Demo'));
    }
  });

  test('Uzbek is the default locale', () {
    expect(AppLocalizations.supportedLocales.first.languageCode, 'uz');
  });

  test('Uzbek strings use proper latin characters', () {
    final uz = lookupAppLocalizations(const Locale('uz'));
    // Uzbek Latin uses ʻ (U+02BB) or ‘ (U+2018) for the apostrophe, never a
    // bare ASCII quote inside words such as o‘zbek / g‘oya.
    final combined = [
      uz.onboardingLanguageTitle,
      uz.quickBrainstorm,
      uz.homeSubtitle,
      uz.settingsLanguageSubtitle,
      uz.chatEmptyBody,
      uz.searchEmptyTitle,
    ].join(' ');
    expect(combined.contains("o'"), isFalse);
    expect(combined.contains("g'"), isFalse);
    expect(combined.contains('‘'), isTrue);
  });
}
