import 'package:flutter/material.dart';
import 'palette.dart';

/// Typographic scale for Torex AI.
///
/// Uses a bundled variable Inter for UI text (full Latin Extended support for
/// Uzbek characters such as oʻ, gʻ and ʻ), an Instrument Serif display face for
/// headlines, and JetBrains Mono for code.
class AppTypography {
  const AppTypography._();

  static const String ui = 'Inter';
  static const String display = 'InstrumentSerif';
  static const String mono = 'JetBrainsMono';

  /// Instrument Serif'da kirill harflari yo'q. Bu ro'yxat bo'lmasa, ruscha
  /// sarlavhalar tasodifiy tizim shriftida (testda esa to'rtburchak) chiqadi.
  static const List<String> displayFallback = [ui];

  static TextTheme textTheme(Palette p, double scale) {
    TextStyle t(
      double size,
      FontWeight weight, {
      double height = 1.35,
      double? letter,
      Color? color,
      String? family,
    }) {
      return TextStyle(
        fontFamily: family ?? ui,
        fontSize: size * scale,
        fontWeight: weight,
        height: height,
        letterSpacing: letter,
        color: color ?? p.ink,
        fontFeatures: const [FontFeature.enable('ss01')],
      );
    }

    final display1 = TextStyle(
      fontFamily: display,
      fontFamilyFallback: displayFallback,
      fontSize: 34 * scale,
      height: 1.12,
      letterSpacing: -0.4,
      color: p.ink,
    );

    return TextTheme(
      displayLarge: display1.copyWith(fontSize: 44 * scale),
      displayMedium: display1.copyWith(fontSize: 38 * scale),
      displaySmall: display1.copyWith(fontSize: 32 * scale),
      headlineLarge: t(28, FontWeight.w600, height: 1.2, letter: -0.5),
      headlineMedium: t(24, FontWeight.w600, height: 1.22, letter: -0.4),
      headlineSmall: t(20, FontWeight.w600, height: 1.25, letter: -0.3),
      titleLarge: t(18, FontWeight.w600, height: 1.3, letter: -0.2),
      titleMedium: t(16, FontWeight.w600, height: 1.3, letter: -0.1),
      titleSmall: t(14, FontWeight.w600, height: 1.3),
      bodyLarge: t(16.5, FontWeight.w400, height: 1.55),
      bodyMedium: t(15, FontWeight.w400, height: 1.52),
      bodySmall: t(13, FontWeight.w400, height: 1.45, color: p.inkSecondary),
      labelLarge: t(15, FontWeight.w600, height: 1.2),
      labelMedium: t(13, FontWeight.w500, height: 1.2),
      labelSmall: t(11.5, FontWeight.w600, height: 1.2, letter: 0.3),
    );
  }

  /// Styles for the markdown renderer, tuned per palette.
  static MarkdownTheme markdown(Palette p, double scale) {
    final body = TextStyle(
      fontFamily: ui,
      fontSize: 16.5 * scale,
      height: 1.62,
      color: p.ink,
      fontFeatures: const [FontFeature.enable('ss01')],
    );
    return MarkdownTheme(palette: p, body: body, scale: scale);
  }
}

class MarkdownTheme {
  const MarkdownTheme({
    required this.palette,
    required this.body,
    required this.scale,
  });

  final Palette palette;
  final TextStyle body;
  final double scale;

  TextStyle get h1 => body.copyWith(
    fontFamily: AppTypography.display,
    fontFamilyFallback: AppTypography.displayFallback,
    fontSize: 30 * scale,
    height: 1.25,
    fontWeight: FontWeight.w400,
  );

  TextStyle get h2 => body.copyWith(
    fontFamily: AppTypography.display,
    fontFamilyFallback: AppTypography.displayFallback,
    fontSize: 26 * scale,
    height: 1.28,
    fontWeight: FontWeight.w400,
  );

  TextStyle get h3 => body.copyWith(
    fontSize: 20 * scale,
    height: 1.3,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
  );

  TextStyle get h4 => body.copyWith(
    fontSize: 17.5 * scale,
    fontWeight: FontWeight.w600,
  );

  TextStyle get code => TextStyle(
    fontFamily: AppTypography.mono,
    fontSize: 13.5 * scale,
    height: 1.6,
    color: palette.ink,
  );

  TextStyle get subtle => body.copyWith(color: palette.inkSecondary);
}
