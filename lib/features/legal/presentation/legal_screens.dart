import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/l10n_ext.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/dimensions.dart';
import '../../../core/theme/palette.dart';
import '../../../core/ui/app_button.dart';
import '../../../core/ui/app_icon.dart';
import '../../../core/ui/pressable.dart';
import '../../reports/data/report_repository.dart';

/// First-run AI disclaimer.
///
/// Store policy expects a user to know they are talking to a model that can be
/// wrong before they rely on it. Shown once, on the first conversation.
class AiNoticeSheet extends ConsumerWidget {
  const AiNoticeSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => const AiNoticeSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final p = context.palette;

    return Container(
      decoration: BoxDecoration(
        color: p.surfaceElevated,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(Radii.xxl),
        ),
        border: Border.all(color: p.hairline, width: 0.8),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: p.accent.withValues(alpha: 0.25)),
                ),
                child: Icon(
                  Icons.info_outline_rounded,
                  size: 22,
                  color: p.accent,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                l10n.aiNoticeTitle,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 10),
              Text(
                l10n.aiNoticeBody,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.6,
                  color: p.inkSecondary,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(
                    Icons.flag_outlined,
                    size: 14,
                    color: p.inkTertiary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.reportBody,
                      style: TextStyle(fontSize: 11.5, color: p.inkTertiary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              AppButton(
                label: l10n.aiNoticeAccept,
                icon: Icons.check_rounded,
                onPressed: () async {
                  await ref
                      .read(appSettingsProvider.notifier)
                      .update((s) => s.copyWith(aiNoticeSeen: true));
                  if (context.mounted) Navigator.pop(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// In-app privacy policy.
///
/// Apple and Google both require the policy to be reachable inside the app, not
/// only from the store listing. The content follows what the code actually
/// does: everything local, keys in the keychain, requests straight to the
/// provider you pick.
class PrivacyPolicyScreen extends ConsumerWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final p = context.palette;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(l10n.privacyPolicy),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          const BrandLockup(markSize: 40, subtitle: null),
          const SizedBox(height: 20),
          _Section(
            title: l10n.privacyLocalTitle,
            body: l10n.privacyLocalBody,
          ),
          _Section(
            title: l10n.privacyKeysTitle,
            body: l10n.privacyKeysBody,
          ),
          _Section(
            title: l10n.privacyNetworkTitle,
            body: l10n.privacyNetworkBody,
          ),
          _Section(
            title: l10n.privacyCollectionTitle,
            body: l10n.privacyCollectionBody,
          ),
          _Section(
            title: l10n.privacyChildrenTitle,
            body: l10n.privacyChildrenBody,
          ),
          _Section(
            title: l10n.privacyRightsTitle,
            body: l10n.privacyRightsBody,
          ),
          _Section(
            title: l10n.privacyContactTitle,
            body: '${ReportRepository.supportEmail}\n'
                '${ReportRepository.androidSupportEmail}',
            mono: true,
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.surfaceSunken,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.hairline),
            ),
            child: Text(
              l10n.disclaimer,
              style: TextStyle(
                fontSize: 12,
                height: 1.55,
                color: p.inkTertiary,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Pressable(
              onTap: () => showLicensePage(
                context: context,
                applicationName: l10n.appName,
                applicationVersion: '1.0.0',
              ),
              child: Text(
                l10n.aboutLicenses,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: p.accent,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.body,
    this.mono = false,
  });

  final String title;
  final String body;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          Text(
            body,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.6,
              color: p.inkSecondary,
              fontFamily: mono ? 'JetBrainsMono' : null,
            ),
          ),
        ],
      ),
    );
  }
}
