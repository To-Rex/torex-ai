import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'palette.dart';

/// Builds the complete Material theme for one palette.
class AppTheme {
  const AppTheme._();

  static ThemeData build({required Palette palette, required TextTheme text}) {
    final scheme = ColorScheme(
      brightness: palette.brightness,
      primary: palette.accent,
      onPrimary: palette.accentContrast,
      primaryContainer: palette.accentSoft,
      onPrimaryContainer: palette.ink,
      secondary: palette.inkSecondary,
      onSecondary: palette.surface,
      secondaryContainer: palette.surfaceSunken,
      onSecondaryContainer: palette.ink,
      tertiary: palette.accent,
      onTertiary: palette.accentContrast,
      error: palette.danger,
      onError: palette.isLight ? Colors.white : const Color(0xFF1A0B08),
      surface: palette.surface,
      onSurface: palette.ink,
      surfaceContainerHighest: palette.surfaceSunken,
      onSurfaceVariant: palette.inkSecondary,
      outline: palette.hairlineStrong,
      outlineVariant: palette.hairline,
      shadow: Colors.black,
      scrim: palette.scrim,
      inverseSurface: palette.ink,
      onInverseSurface: palette.surface,
      inversePrimary: palette.accentSoft,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: palette.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: palette.background,
      canvasColor: palette.background,
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
    );

    return base.copyWith(
      textTheme: text,
      primaryTextTheme: text,
      extensions: [palette],
      dividerColor: palette.hairline,
      dividerTheme: DividerThemeData(
        color: palette.hairline,
        thickness: 0.7,
        space: 0.7,
      ),
      iconTheme: IconThemeData(color: palette.inkSecondary, size: 22),
      appBarTheme: AppBarTheme(
        backgroundColor: palette.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(color: palette.ink),
        iconTheme: IconThemeData(color: palette.ink, size: 22),
        systemOverlayStyle: palette.isLight
            ? SystemUiOverlayStyle.dark
            : SystemUiOverlayStyle.light,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: palette.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: palette.surfaceElevated,
        modalBarrierColor: palette.scrim,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        showDragHandle: false,
        elevation: 0,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: palette.hairline),
        ),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium?.copyWith(color: palette.inkSecondary),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: palette.isLight
            ? const Color(0xFF1C1915)
            : palette.surfaceElevated,
        contentTextStyle: text.bodyMedium?.copyWith(
          color: palette.isLight ? Colors.white : palette.ink,
        ),
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: palette.isLight
              ? BorderSide.none
              : BorderSide(color: palette.hairline),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.ink,
          foregroundColor: palette.background,
          minimumSize: const Size(0, 52),
          elevation: 0,
          textStyle: text.labelLarge,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: palette.ink,
          textStyle: text.labelLarge,
          minimumSize: const Size(0, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.ink,
          minimumSize: const Size(0, 50),
          side: BorderSide(color: palette.hairlineStrong),
          textStyle: text.labelLarge,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: palette.inkSecondary,
        textColor: palette.ink,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? palette.accentContrast
              : palette.surface,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? palette.accent
              : palette.surfaceSunken,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.transparent
              : palette.hairlineStrong,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: palette.accent,
        inactiveTrackColor: palette.hairline,
        thumbColor: palette.accent,
        overlayColor: palette.accentSoft,
        trackHeight: 3,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.isLight ? palette.surface : palette.surfaceSunken,
        hintStyle: text.bodyMedium?.copyWith(color: palette.inkTertiary),
        labelStyle: text.bodyMedium?.copyWith(color: palette.inkSecondary),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: palette.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: palette.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: palette.accent, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: palette.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: palette.danger, width: 1.4),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: palette.surfaceSunken,
        selectedColor: palette.accentSoft,
        side: BorderSide(color: palette.hairline),
        labelStyle: text.labelMedium!.copyWith(color: palette.ink),
        secondaryLabelStyle: text.labelMedium!.copyWith(color: palette.ink),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        showCheckmark: false,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: palette.isLight
              ? const Color(0xFF23201B)
              : palette.surfaceElevated,
          borderRadius: BorderRadius.circular(8),
          border: palette.isLight
              ? null
              : Border.all(color: palette.hairlineStrong),
        ),
        textStyle: text.bodySmall?.copyWith(
          color: palette.isLight ? Colors.white : palette.ink,
        ),
        waitDuration: const Duration(milliseconds: 400),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: palette.accent,
        linearTrackColor: palette.hairline,
        circularTrackColor: palette.hairline,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: palette.accent,
        selectionColor: palette.accentSoft,
        selectionHandleColor: palette.accent,
      ),
    );
  }
}

/// Small helper to derive a soft shadow that works in both light and dark.
List<BoxShadow> softShadow(Palette p, {double blur = 24, double y = 8}) {
  return [
    BoxShadow(
      color: p.isLight
          ? const Color(0xFF2A2114).withValues(alpha: 0.06)
          : Colors.black.withValues(alpha: 0.35),
      blurRadius: blur,
      offset: Offset(0, y),
      spreadRadius: 0,
    ),
  ];
}
