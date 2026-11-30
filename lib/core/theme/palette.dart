import 'package:flutter/material.dart';

/// Accent palettes available in the app.
enum AppAccent {
  saffron(Color(0xFFD98324), Color(0xFFF2A94C), 'accentSaffron'),
  emerald(Color(0xFF14795C), Color(0xFF2FA98A), 'accentEmerald'),
  indigo(Color(0xFF5056C9), Color(0xFF7C82EE), 'accentIndigo'),
  rose(Color(0xFFBD3D5C), Color(0xFFE06A85), 'accentRose');

  const AppAccent(this.seed, this.bright, this.labelKey);

  final Color seed;
  final Color bright;
  final String labelKey;

  static AppAccent fromName(String? name) => AppAccent.values.firstWhere(
    (a) => a.name == name,
    orElse: () => AppAccent.saffron,
  );
}

/// A fully resolved color palette for one theme brightness.
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.brightness,
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceSunken,
    required this.ink,
    required this.inkSecondary,
    required this.inkTertiary,
    required this.hairline,
    required this.hairlineStrong,
    required this.accent,
    required this.accentSoft,
    required this.accentContrast,
    required this.userBubble,
    required this.userBubbleInk,
    required this.codeBackground,
    required this.codeHeader,
    required this.danger,
    required this.success,
    required this.warning,
    required this.glow,
    required this.scrim,
  });

  final Brightness brightness;
  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color surfaceSunken;
  final Color ink;
  final Color inkSecondary;
  final Color inkTertiary;
  final Color hairline;
  final Color hairlineStrong;
  final Color accent;
  final Color accentSoft;
  final Color accentContrast;
  final Color userBubble;
  final Color userBubbleInk;
  final Color codeBackground;
  final Color codeHeader;
  final Color danger;
  final Color success;
  final Color warning;
  final Color glow;
  final Color scrim;

  bool get isLight => brightness == Brightness.light;

  static Palette light(AppAccent accent) => Palette(
    brightness: Brightness.light,
    background: const Color(0xFFFBFAF7),
    surface: const Color(0xFFFFFFFF),
    surfaceElevated: const Color(0xFFFFFFFF),
    surfaceSunken: const Color(0xFFF4F1EA),
    ink: const Color(0xFF16130F),
    inkSecondary: const Color(0xFF6A635B),
    inkTertiary: const Color(0xFF9A938A),
    hairline: const Color(0xFFE9E4DA),
    hairlineStrong: const Color(0xFFD9D2C4),
    accent: accent.seed,
    accentSoft: accent.seed.withValues(alpha: 0.10),
    accentContrast: Colors.white,
    userBubble: accent.seed.withValues(alpha: 0.085),
    userBubbleInk: const Color(0xFF1F1A13),
    codeBackground: const Color(0xFFF6F3EC),
    codeHeader: const Color(0xFFEDE8DD),
    danger: const Color(0xFFC0392B),
    success: const Color(0xFF1D7A53),
    warning: const Color(0xFFB4791F),
    glow: accent.seed.withValues(alpha: 0.14),
    scrim: const Color(0x33141008),
  );

  static Palette dark(AppAccent accent) => Palette(
    brightness: Brightness.dark,
    background: const Color(0xFF101113),
    surface: const Color(0xFF17191C),
    surfaceElevated: const Color(0xFF1E2125),
    surfaceSunken: const Color(0xFF0B0C0E),
    ink: const Color(0xFFF3F1ED),
    inkSecondary: const Color(0xFFA2A29F),
    inkTertiary: const Color(0xFF6E6F6D),
    hairline: const Color(0xFF26292E),
    hairlineStrong: const Color(0xFF34383E),
    accent: accent.bright,
    accentSoft: accent.bright.withValues(alpha: 0.14),
    accentContrast: const Color(0xFF0C0D0F),
    userBubble: accent.bright.withValues(alpha: 0.13),
    userBubbleInk: const Color(0xFFF6F2EA),
    codeBackground: const Color(0xFF141619),
    codeHeader: const Color(0xFF1D2024),
    danger: const Color(0xFFF07A6C),
    success: const Color(0xFF5FD3A0),
    warning: const Color(0xFFE6B264),
    glow: accent.bright.withValues(alpha: 0.16),
    scrim: const Color(0xAA000000),
  );

  static Palette night(AppAccent accent) => Palette(
    brightness: Brightness.dark,
    background: const Color(0xFF000000),
    surface: const Color(0xFF08090A),
    surfaceElevated: const Color(0xFF0F1012),
    surfaceSunken: const Color(0xFF000000),
    ink: const Color(0xFFEDEDEA),
    inkSecondary: const Color(0xFF9B9B97),
    inkTertiary: const Color(0xFF64645F),
    hairline: const Color(0xFF1A1B1D),
    hairlineStrong: const Color(0xFFAFB3B8),
    accent: accent.bright,
    accentSoft: accent.bright.withValues(alpha: 0.16),
    accentContrast: const Color(0xFF000000),
    userBubble: const Color(0xFF15171A),
    userBubbleInk: const Color(0xFFEFEEEA),
    codeBackground: const Color(0xFF08090A),
    codeHeader: const Color(0xFF111214),
    danger: const Color(0xFFFF8A7A),
    success: const Color(0xFF63D9A4),
    warning: const Color(0xFFEBB86B),
    glow: accent.bright.withValues(alpha: 0.18),
    scrim: const Color(0xCC000000),
  );

  @override
  Palette copyWith({
    Color? accent,
    Color? accentSoft,
    Color? background,
    Color? surface,
  }) {
    return Palette(
      brightness: brightness,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated,
      surfaceSunken: surfaceSunken,
      ink: ink,
      inkSecondary: inkSecondary,
      inkTertiary: inkTertiary,
      hairline: hairline,
      hairlineStrong: hairlineStrong,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      accentContrast: accentContrast,
      userBubble: userBubble,
      userBubbleInk: userBubbleInk,
      codeBackground: codeBackground,
      codeHeader: codeHeader,
      danger: danger,
      success: success,
      warning: warning,
      glow: glow,
      scrim: scrim,
    );
  }

  @override
  Palette lerp(covariant Palette? other, double t) {
    if (other == null) return this;
    return Palette(
      brightness: t < 0.5 ? brightness : other.brightness,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      surfaceSunken: Color.lerp(surfaceSunken, other.surfaceSunken, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      inkSecondary: Color.lerp(inkSecondary, other.inkSecondary, t)!,
      inkTertiary: Color.lerp(inkTertiary, other.inkTertiary, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      hairlineStrong: Color.lerp(hairlineStrong, other.hairlineStrong, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      accentContrast: Color.lerp(accentContrast, other.accentContrast, t)!,
      userBubble: Color.lerp(userBubble, other.userBubble, t)!,
      userBubbleInk: Color.lerp(userBubbleInk, other.userBubbleInk, t)!,
      codeBackground: Color.lerp(codeBackground, other.codeBackground, t)!,
      codeHeader: Color.lerp(codeHeader, other.codeHeader, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      glow: Color.lerp(glow, other.glow, t)!,
      scrim: Color.lerp(scrim, other.scrim, t)!,
    );
  }
}

/// Convenience accessor for the active palette.
extension PaletteContext on BuildContext {
  Palette get palette => Theme.of(this).extension<Palette>()!;
}
