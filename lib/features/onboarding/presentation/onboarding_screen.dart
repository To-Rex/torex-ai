import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/l10n_ext.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/dimensions.dart';
import '../../../core/theme/palette.dart';
import '../../../core/theme/typography.dart';
import '../../../core/ui/app_button.dart';
import '../../../core/ui/pressable.dart';
import '../../../core/ui/surfaces.dart';

/// First-run experience: language, value propositions, ready.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;
  static const _total = 4;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await ref
        .read(appSettingsProvider.notifier)
        .update((s) => s.copyWith(onboardingCompleted: true));
  }

  void _next() {
    HapticFeedback.lightImpact();
    if (_page == _total - 1) {
      _finish();
      return;
    }
    _controller.nextPage(duration: Motion.slow, curve: Motion.enter);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final isLast = _page == _total - 1;

    return Scaffold(
      backgroundColor: p.background,
      body: AuroraBackground(
        intensity: 1.15,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 16, 0),
                child: Row(
                  children: [
                    const BrandMark(size: 30),
                    const SizedBox(width: 10),
                    Text(
                      'Torex AI',
                      style: TextStyle(
                        fontFamily: AppTypography.ui,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                        color: p.ink,
                      ),
                    ),
                    const Spacer(),
                    if (_page > 0 && !isLast)
                      Pressable(
                        onTap: _finish,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          child: Text(
                            l10n.skip,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: p.inkSecondary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _controller,
                  onPageChanged: (i) => setState(() => _page = i),
                  physics: const BouncingScrollPhysics(),
                  children: const [
                    _LanguagePage(),
                    _ValuePage(
                      index: 1,
                      icon: Icons.auto_awesome_rounded,
                    ),
                    _ValuePage(
                      index: 2,
                      icon: Icons.bolt_rounded,
                    ),
                    _ValuePage(
                      index: 3,
                      icon: Icons.lock_outline_rounded,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(_total, (i) {
                        final active = i == _page;
                        return AnimatedContainer(
                          duration: Motion.base,
                          curve: Motion.standard,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: active ? 22 : 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: active ? p.accent : p.hairlineStrong,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 22),
                    AppButton(
                      label: isLast ? l10n.onboardingStart : l10n.continueLabel,
                      onPressed: _next,
                      icon: isLast ? Icons.check_rounded : null,
                      trailing: isLast
                          ? null
                          : Icon(
                              Icons.arrow_forward_rounded,
                              size: 17,
                              color: p.background,
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LanguagePage extends ConsumerWidget {
  const _LanguagePage();

  static const _languages = [
    ('uz', 'O‘zbekcha', 'O‘zbek tili'),
    ('ru', 'Русский', 'Русский язык'),
    ('en', 'English', 'English'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final p = context.palette;
    final current = ref.watch(appSettingsProvider).languageCode;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.onboardingLanguageTitle,
            style: TextStyle(
              fontFamily: AppTypography.display,
              fontSize: 36,
              height: 1.12,
              letterSpacing: -0.6,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            l10n.onboardingLanguageBody,
            style: TextStyle(
              fontSize: 15,
              height: 1.55,
              color: p.inkSecondary,
            ),
          ),
          const SizedBox(height: 30),
          for (final lang in _languages) ...[
            _LanguageTile(
              code: lang.$1,
              title: lang.$2,
              native: lang.$3,
              selected: current == lang.$1,
              onTap: () {
                HapticFeedback.selectionClick();
                ref
                    .read(appSettingsProvider.notifier)
                    .setLanguage(lang.$1);
              },
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Icon(Icons.info_outline_rounded, size: 15, color: p.inkTertiary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.languageNote,
                  style: TextStyle(fontSize: 12.5, color: p.inkTertiary),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LanguageTile extends StatelessWidget {
  const _LanguageTile({
    required this.code,
    required this.title,
    required this.native,
    required this.selected,
    required this.onTap,
  });

  final String code;
  final String title;
  final String native;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      scale: 0.985,
      child: AnimatedContainer(
        duration: Motion.base,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
        decoration: BoxDecoration(
          color: selected ? p.accentSoft : p.surface,
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(
            color: selected ? p.accent : p.hairline,
            width: selected ? 1.4 : 0.8,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? p.accent
                    : p.surfaceSunken,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Text(
                code.toUpperCase(),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: selected ? p.accentContrast : p.inkSecondary,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.2,
                      color: p.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    native,
                    style: TextStyle(fontSize: 12.5, color: p.inkTertiary),
                  ),
                ],
              ),
            ),
            AnimatedSwitcher(
              duration: Motion.base,
              child: selected
                  ? Icon(
                      Icons.check_circle_rounded,
                      key: const ValueKey('on'),
                      color: p.accent,
                      size: 22,
                    )
                  : Icon(
                      Icons.circle_outlined,
                      key: const ValueKey('off'),
                      color: p.hairlineStrong,
                      size: 22,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ValuePage extends StatelessWidget {
  const _ValuePage({required this.index, required this.icon});

  final int index;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;

    final title = switch (index) {
      1 => l10n.onboardingTitle1,
      2 => l10n.onboardingTitle2,
      _ => l10n.onboardingTitle3,
    };
    final body = switch (index) {
      1 => l10n.onboardingBody1,
      2 => l10n.onboardingBody2,
      _ => l10n.onboardingBody3,
    };

    final providers = switch (index) {
      1 => const ['OpenAI', 'Claude', 'Gemini', 'DeepSeek', 'Grok'],
      2 => const ['Streaming', 'Markdown', 'Code'],
      _ => const ['Keychain', 'Keystore', 'Local-first'],
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Spacer(),
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: p.accentSoft,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: p.accent.withValues(alpha: 0.22)),
            ),
            child: Icon(icon, size: 28, color: p.accent),
          ),
          const SizedBox(height: 26),
          Text(
            title,
            style: TextStyle(
              fontFamily: AppTypography.display,
              fontSize: 36,
              height: 1.12,
              letterSpacing: -0.6,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            body,
            style: TextStyle(
              fontSize: 15.5,
              height: 1.6,
              color: p.inkSecondary,
            ),
          ),
          const SizedBox(height: 26),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tag in providers)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: p.hairline),
                  ),
                  child: Text(
                    tag,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: p.inkSecondary,
                    ),
                  ),
                ),
            ],
          ),
          const Spacer(flex: 2),
        ],
      ),
    );
  }
}
