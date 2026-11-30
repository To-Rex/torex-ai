import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/localization/l10n/app_localizations.dart';
import '../core/providers/app_providers.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/dimensions.dart';
import '../core/theme/palette.dart';
import '../core/theme/typography.dart';
import '../core/ui/boot_splash.dart';
import '../features/chat/presentation/home_screen.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/settings/domain/app_settings.dart';

/// Root widget: wires localization, theming, the boot gate and onboarding.
class TorexApp extends ConsumerStatefulWidget {
  const TorexApp({super.key, this.bootstrap});

  /// Completes once settings and keys have been restored from storage.
  final Future<void>? bootstrap;

  @override
  ConsumerState<TorexApp> createState() => _TorexAppState();
}

class _TorexAppState extends ConsumerState<TorexApp>
    with WidgetsBindingObserver {
  late final Future<void> _ready =
      widget.bootstrap ?? Future<void>.value();
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ready.whenComplete(() {
      if (!mounted) return;
      setState(() => _showSplash = false);
      _applyChrome();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    // Only matters while the user follows the system theme.
    if (ref.read(appSettingsProvider).themeMode == AppThemeMode.system) {
      setState(() {});
      _applyChrome();
    }
  }

  void _applyChrome() {
    final settings = ref.read(appSettingsProvider);
    applySystemChrome(resolvePalette(settings));
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final palette = resolvePalette(settings);

    final theme = AppTheme.build(
      palette: palette,
      text: AppTypography.textTheme(palette, settings.textSize.scale),
    );

    return MaterialApp(
      theme: theme,
      debugShowCheckedModeBanner: false,
      title: 'Torex AI',
      locale: settings.locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: AnimatedTheme(
        duration: Motion.theme,
        curve: Motion.standard,
        data: theme,
        child: AnimatedSwitcher(
          duration: Motion.slow,
          child: _buildRoot(settings),
        ),
      ),
    );
  }

  Widget _buildRoot(AppSettings settings) {
    if (_showSplash) {
      return const BootSplash(key: ValueKey('splash'));
    }
    if (!settings.onboardingCompleted) {
      return const OnboardingScreen(key: ValueKey('onboarding'));
    }
    return const HomeScreen(key: ValueKey('home'));
  }
}

Palette resolvePalette(AppSettings settings) {
  switch (settings.themeMode) {
    case AppThemeMode.light:
      return Palette.light(settings.accent);
    case AppThemeMode.dark:
      return Palette.dark(settings.accent);
    case AppThemeMode.night:
      return Palette.night(settings.accent);
    case AppThemeMode.system:
      final platform =
          WidgetsBinding.instance.platformDispatcher.platformBrightness;
      return platform == Brightness.dark
          ? Palette.dark(settings.accent)
          : Palette.light(settings.accent);
  }
}

/// Keeps the system bars in sync with the active palette.
void applySystemChrome(Palette palette) {
  SystemChrome.setSystemUIOverlayStyle(
    SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: palette.isLight
          ? Brightness.dark
          : Brightness.light,
      statusBarBrightness: palette.isLight ? Brightness.light : Brightness.dark,
      systemNavigationBarColor: palette.background,
      systemNavigationBarIconBrightness: palette.isLight
          ? Brightness.dark
          : Brightness.light,
      systemNavigationBarDividerColor: palette.background,
    ),
  );
}
