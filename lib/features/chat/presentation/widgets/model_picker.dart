import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/localization/l10n_ext.dart';
import '../../../../core/providers/app_providers.dart';
import '../../../../core/theme/dimensions.dart';
import '../../../../core/theme/palette.dart';
import '../../../../core/ui/pressable.dart';
import '../../../providers/presentation/providers_screen.dart';
import '../chat_providers.dart';
import 'chat_composer.dart';

/// Bottom sheet listing every configured model grouped by provider.
class ModelPickerSheet extends ConsumerWidget {
  const ModelPickerSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.palette.scrim,
      builder: (_) => const ModelPickerSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final p = context.palette;
    final providers = ref.watch(providersProvider).value ?? const [];
    final keys = ref.watch(providerKeysProvider);
    final active = ref.watch(activeModelProvider);

    final grouped = [
      for (final provider in providers)
        if (provider.models.isNotEmpty) provider,
    ];

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.78,
      ),
      decoration: BoxDecoration(
        color: p.surfaceElevated,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(Radii.xxl),
        ),
        border: Border.all(color: p.hairline, width: 0.8),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: p.hairlineStrong,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.selectModelTitle,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          l10n.selectModelBody,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Pressable(
                    onTap: () {
                      Navigator.of(context).pop();
                      openProviders(context);
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(
                        Icons.settings_outlined,
                        size: 20,
                        color: p.inkSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                shrinkWrap: true,
                children: [
                  for (final provider in grouped) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
                      child: Row(
                        children: [
                          Icon(
                            providerIcon(provider.kind),
                            size: 14,
                            color: p.inkTertiary,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            provider.name,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.4,
                              color: p.inkTertiary,
                            ),
                          ),
                          if ((keys[provider.id] ?? '').isEmpty) ...[
                            const SizedBox(width: 6),
                            Icon(
                              Icons.key_off_rounded,
                              size: 12,
                              color: p.danger,
                            ),
                          ],
                        ],
                      ),
                    ),
                    for (final model in provider.models)
                      _ModelRow(
                        model: ModelRefLite(
                          providerId: provider.id,
                          providerName: provider.name,
                          modelId: model.id,
                          modelLabel: model.label,
                          providerEnabled: provider.enabled,
                          hasKey: (keys[provider.id] ?? '').isNotEmpty,
                          allowsKeyless: provider.allowsKeylessRequests,
                        ),
                        selected:
                            active?.providerId == provider.id &&
                            active?.modelId == model.id,
                      ),
                  ],
                  if (grouped.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        children: [
                          Icon(
                            Icons.tune_rounded,
                            size: 30,
                            color: p.inkTertiary,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            l10n.noProvidersTitle,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            l10n.noProvidersBody,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 16),
                          TextButton(
                            onPressed: () {
                              Navigator.of(context).pop();
                              openProviders(context);
                            },
                            child: Text(l10n.configureProviders),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModelRow extends ConsumerWidget {
  const _ModelRow({required this.model, required this.selected});

  final ModelRefLite model;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final l10n = context.l10n;
    return Pressable(
      scale: 0.99,
      onTap: () async {
        if (!model.isReady) {
          Navigator.of(context).pop();
          final provider = ref
              .read(providersProvider)
              .value
              ?.where((x) => x.id == model.providerId)
              .firstOrNull;
          context.showNotice(
            l10n.apiKeyNeededBody(provider?.name ?? model.providerName),
          );
          return;
        }
        await ref.read(activeModelProvider.notifier).select(model);
        if (context.mounted) Navigator.of(context).pop();
      },
      child: AnimatedContainer(
        duration: Motion.fast,
        margin: const EdgeInsets.symmetric(vertical: 1),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: selected ? p.accentSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(Radii.sm),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    model.displayLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: model.isReady ? p.ink : p.inkTertiary,
                    ),
                  ),
                  if (!model.isReady) ...[
                    const SizedBox(height: 2),
                    Text(
                      l10n.apiKeyNeededTitle,
                      style: TextStyle(fontSize: 11.5, color: p.danger),
                    ),
                  ],
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_rounded, size: 18, color: p.accent),
          ],
        ),
      ),
    );
  }
}

void openProviders(BuildContext context) {
  Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => const ProvidersScreen()),
  );
}
