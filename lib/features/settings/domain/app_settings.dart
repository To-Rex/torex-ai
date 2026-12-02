import 'package:flutter/material.dart';
import '../../../core/theme/palette.dart';

/// Theme choices offered in settings.
enum AppThemeMode {
  light('light'),
  dark('dark'),
  night('night'),
  system('system');

  const AppThemeMode(this.wire);
  final String wire;

  static AppThemeMode fromWire(String? value) =>
      AppThemeMode.values.firstWhere(
        (m) => m.wire == value,
        orElse: () => AppThemeMode.system,
      );
}

enum TextSizePreference {
  small('small', 0.92),
  normal('normal', 1.0),
  large('large', 1.12);

  const TextSizePreference(this.wire, this.scale);
  final String wire;
  final double scale;

  static TextSizePreference fromWire(String? value) =>
      TextSizePreference.values.firstWhere(
        (s) => s.wire == value,
        orElse: () => TextSizePreference.normal,
      );
}

/// All user preferences, immutable. Persisted as key/value pairs in Drift so
/// that reads and writes stay on the same local store as the rest of the data.
@immutable
class AppSettings {
  const AppSettings({
    this.themeMode = AppThemeMode.system,
    this.accent = AppAccent.saffron,
    this.languageCode = 'uz',
    this.textSize = TextSizePreference.normal,
    this.haptics = true,
    this.showTimestamps = false,
    this.sendOnEnter = false,
    this.streaming = true,
    this.temperature = 0.7,
    this.maxTokens = 2048,
    this.imageHistoryTurns = 2,
    this.webSearchEnabled = false,
    this.searchEngine = 'tavily',
    this.searchBaseUrl = '',
    this.searchMaxResults = 5,
    this.speechRate = 0.5,
    this.styleLearning = true,
    this.styleGuide = '',
    this.styleProfileJson = '',
    this.systemPrompt = '',
    this.defaultProviderId,
    this.defaultModelId,
    this.onboardingCompleted = false,
    this.aiNoticeSeen = false,
    this.recentSearches = const [],
  });

  final AppThemeMode themeMode;
  final AppAccent accent;
  final String languageCode;
  final TextSizePreference textSize;
  final bool haptics;
  final bool showTimestamps;
  final bool sendOnEnter;
  final bool streaming;
  final double temperature;
  final int maxTokens;

  /// How many recent user turns keep their images when a request is built.
  final int imageHistoryTurns;

  /// Master switch: may the app reach the web for an answer?
  final bool webSearchEnabled;

  /// Preferred engine id; the others are tried in order if it has no key.
  final String searchEngine;

  /// Needed by SearXNG, ignored by hosted engines.
  final String searchBaseUrl;

  /// How many pages are injected as context.
  final int searchMaxResults;

  /// Speech speed for read-aloud, in the engines' 0..1 scale where 0.5 is
  /// normal. Kept separate from text size: someone who needs large type does
  /// not necessarily read slowly.
  final double speechRate;

  /// Whether the app may learn how this person writes.
  ///
  /// On by default: it is computed and stored on the device, and the first
  /// answer after a few messages is noticeably better shaped. Turning it off
  /// deletes the profile -- a switch that only stops future updates would leave
  /// the old inference on disk, which is not what "off" means.
  final bool styleLearning;

  /// The style block injected into the system prompt, or empty.
  ///
  /// Stored next to the profile itself so the request builder does not have to
  /// decode JSON on every send.
  final String styleGuide;

  /// The full profile as JSON, for the profile screen and for backup.
  final String styleProfileJson;

  final String systemPrompt;
  final String? defaultProviderId;
  final String? defaultModelId;
  final bool onboardingCompleted;

  /// True once the user has seen the AI disclaimer.
  final bool aiNoticeSeen;
  final List<String> recentSearches;

  Locale get locale => Locale(languageCode);

  AppSettings copyWith({
    AppThemeMode? themeMode,
    AppAccent? accent,
    String? languageCode,
    TextSizePreference? textSize,
    bool? haptics,
    bool? showTimestamps,
    bool? sendOnEnter,
    bool? streaming,
    double? temperature,
    int? maxTokens,
    int? imageHistoryTurns,
    bool? webSearchEnabled,
    String? searchEngine,
    String? searchBaseUrl,
    int? searchMaxResults,
    double? speechRate,
    bool? styleLearning,
    String? styleGuide,
    String? styleProfileJson,
    String? systemPrompt,
    String? defaultProviderId,
    String? defaultModelId,
    bool? onboardingCompleted,
    bool? aiNoticeSeen,
    List<String>? recentSearches,
    bool clearDefaultModel = false,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      accent: accent ?? this.accent,
      languageCode: languageCode ?? this.languageCode,
      textSize: textSize ?? this.textSize,
      haptics: haptics ?? this.haptics,
      showTimestamps: showTimestamps ?? this.showTimestamps,
      sendOnEnter: sendOnEnter ?? this.sendOnEnter,
      streaming: streaming ?? this.streaming,
      temperature: temperature ?? this.temperature,
      maxTokens: maxTokens ?? this.maxTokens,
      imageHistoryTurns: imageHistoryTurns ?? this.imageHistoryTurns,
      webSearchEnabled: webSearchEnabled ?? this.webSearchEnabled,
      searchEngine: searchEngine ?? this.searchEngine,
      searchBaseUrl: searchBaseUrl ?? this.searchBaseUrl,
      searchMaxResults: searchMaxResults ?? this.searchMaxResults,
      speechRate: speechRate ?? this.speechRate,
      styleLearning: styleLearning ?? this.styleLearning,
      styleGuide: styleGuide ?? this.styleGuide,
      styleProfileJson: styleProfileJson ?? this.styleProfileJson,
      systemPrompt: systemPrompt ?? this.systemPrompt,
      defaultProviderId: defaultProviderId ?? this.defaultProviderId,
      defaultModelId: clearDefaultModel
          ? null
          : (defaultModelId ?? this.defaultModelId),
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      aiNoticeSeen: aiNoticeSeen ?? this.aiNoticeSeen,
      recentSearches: recentSearches ?? this.recentSearches,
    );
  }

  Map<String, String> toMap() => {
    'themeMode': themeMode.wire,
    'accent': accent.name,
    'language': languageCode,
    'textSize': textSize.wire,
    'haptics': haptics.toString(),
    'showTimestamps': showTimestamps.toString(),
    'sendOnEnter': sendOnEnter.toString(),
    'streaming': streaming.toString(),
    'temperature': temperature.toString(),
    'maxTokens': maxTokens.toString(),
    'imageHistoryTurns': imageHistoryTurns.toString(),
    'webSearchEnabled': webSearchEnabled.toString(),
    'searchEngine': searchEngine,
    'searchBaseUrl': searchBaseUrl,
    'searchMaxResults': searchMaxResults.toString(),
    'speechRate': speechRate.toString(),
    'styleLearning': styleLearning.toString(),
    'styleGuide': styleGuide,
    'styleProfileJson': styleProfileJson,
    'systemPrompt': systemPrompt,
    'defaultProviderId': ?defaultProviderId,
    'defaultModelId': ?defaultModelId,
    'onboarding': onboardingCompleted.toString(),
    'aiNoticeSeen': aiNoticeSeen.toString(),
    'recentSearches': recentSearches.join('\u0001'),
  };

  static AppSettings fromMap(Map<String, String> map) {
    double parseDouble(String? v, double fallback) =>
        double.tryParse(v ?? '') ?? fallback;
    int parseInt(String? v, int fallback) => int.tryParse(v ?? '') ?? fallback;

    return AppSettings(
      themeMode: AppThemeMode.fromWire(map['themeMode']),
      accent: AppAccent.fromName(map['accent']),
      languageCode: const {'uz', 'ru', 'en'}.contains(map['language'])
          ? map['language']!
          : 'uz',
      textSize: TextSizePreference.fromWire(map['textSize']),
      haptics: map['haptics'] != 'false',
      showTimestamps: map['showTimestamps'] == 'true',
      sendOnEnter: map['sendOnEnter'] == 'true',
      streaming: map['streaming'] != 'false',
      temperature: parseDouble(map['temperature'], 0.7).clamp(0, 2),
      maxTokens: parseInt(map['maxTokens'], 2048),
      imageHistoryTurns: parseInt(map['imageHistoryTurns'], 2).clamp(0, 6),
      webSearchEnabled: map['webSearchEnabled'] == 'true',
      searchEngine: (map['searchEngine'] ?? 'tavily'),
      searchBaseUrl: map['searchBaseUrl'] ?? '',
      searchMaxResults: parseInt(map['searchMaxResults'], 5).clamp(1, 10),
      speechRate: parseDouble(map['speechRate'], 0.5).clamp(0.2, 1.0),
      // On unless the user turned it off.
      styleLearning: map['styleLearning'] != 'false',
      styleGuide: map['styleGuide'] ?? '',
      styleProfileJson: map['styleProfileJson'] ?? '',
      systemPrompt: map['systemPrompt'] ?? '',
      defaultProviderId: map['defaultProviderId'],
      defaultModelId: map['defaultModelId'],
      onboardingCompleted: map['onboarding'] == 'true',
      aiNoticeSeen: map['aiNoticeSeen'] == 'true',
      recentSearches: (map['recentSearches'] ?? '')
          .split('\u0001')
          .where((s) => s.trim().isNotEmpty)
          .toList(),
    );
  }
}

/// Helpers shared by theme and language pickers.
extension AppThemeModeX on AppThemeMode {
  String get labelKey => switch (this) {
    AppThemeMode.light => 'themeLight',
    AppThemeMode.dark => 'themeDark',
    AppThemeMode.night => 'themeNight',
    AppThemeMode.system => 'themeSystem',
  };

  String get descriptionKey => switch (this) {
    AppThemeMode.light => 'themeLightDesc',
    AppThemeMode.dark => 'themeDarkDesc',
    AppThemeMode.night => 'themeNightDesc',
    AppThemeMode.system => 'themeSystemDesc',
  };

  Brightness effectiveBrightness(BuildContext context) => switch (this) {
    AppThemeMode.light => Brightness.light,
    AppThemeMode.dark || AppThemeMode.night => Brightness.dark,
    AppThemeMode.system =>
      MediaQuery.platformBrightnessOf(context) == Brightness.dark
          ? Brightness.dark
          : Brightness.light,
  };
}
