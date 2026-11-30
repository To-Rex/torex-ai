import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/l10n_ext.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/dimensions.dart';
import '../../../core/theme/palette.dart';
import '../../../core/ui/app_button.dart';
import '../../../core/ui/pressable.dart';
import '../../chat/presentation/widgets/chat_composer.dart';
import '../domain/provider_models.dart';
import 'provider_editor_screen.dart';

/// List of every provider with its key state and model count.
class ProvidersScreen extends ConsumerWidget {
  const ProvidersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final p = context.palette;
    final providersAsync = ref.watch(providersProvider);
    final keys = ref.watch(providerKeysProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(l10n.providersTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            onPressed: () => _createCustom(context, ref),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: providersAsync.when(
        loading: () => Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2, color: p.accent),
          ),
        ),
        error: (e, _) => Center(child: Text(l10n.somethingWentWrong)),
        data: (providers) {
          if (providers.isEmpty) {
            return _EmptyProviders(
              onCreate: () => _createCustom(context, ref),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
                child: Text(
                  l10n.providersSubtitle,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              for (final provider in providers)
                _ProviderCard(
                  provider: provider,
                  hasKey: keys.hasKey(provider.id),
                  usingDemoKey: keys.isUsingDemoKey(provider.id),
                ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: () => _createCustom(context, ref),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(l10n.addProvider),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _createCustom(BuildContext context, WidgetRef ref) async {
    final id = 'custom-${DateTime.now().microsecondsSinceEpoch}';
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProviderEditorScreen(
          provider: ProviderConfig(
            id: id,
            name: '',
            kind: ProviderKind.custom,
            baseUrl: '',
            models: const [],
          ),
          isNew: true,
        ),
      ),
    );
  }
}

class _ProviderCard extends ConsumerWidget {
  const _ProviderCard({
    required this.provider,
    required this.hasKey,
    this.usingDemoKey = false,
  });

  final ProviderConfig provider;
  final bool hasKey;
  final bool usingDemoKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final l10n = context.l10n;
    final active = provider.enabled && hasKey;

    return Pressable(
      scale: 0.99,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ProviderEditorScreen(provider: provider),
        ),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 9),
        padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(color: p.hairline),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: hasKey
                    ? p.accentSoft
                    : p.surfaceSunken,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                providerIcon(provider.kind),
                size: 20,
                color: hasKey ? p.accent : p.inkTertiary,
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          provider.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                            color: p.ink,
                          ),
                        ),
                      ),
                      if (provider.builtIn) ...[
                        const SizedBox(width: 7),
                        _Tag(label: l10n.builtIn),
                      ],
                      if (usingDemoKey) ...[
                        const SizedBox(width: 6),
                        _Tag(label: l10n.demoKeyBadge, accent: true),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Icon(
                        hasKey ? Icons.check_circle_rounded : Icons.key_off_rounded,
                        size: 12,
                        color: hasKey ? p.success : p.inkTertiary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        hasKey ? l10n.modelsAvailable(provider.models.length) : l10n.keyMissing,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: hasKey ? p.inkTertiary : p.warning,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (!active && provider.enabled && !hasKey)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text(
                  l10n.addKey,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: p.accent,
                  ),
                ),
              )
            else
              IgnorePointer(
                child: Transform.scale(
                  scale: 0.8,
                  child: Switch(
                    value: provider.enabled,
                    onChanged: (_) {},
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label, this.accent = false});
  final String label;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: accent ? p.accentSoft : p.surfaceSunken,
        borderRadius: BorderRadius.circular(5),
        border: accent ? Border.all(color: p.accent.withValues(alpha: 0.3)) : null,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
          color: accent ? p.accent : p.inkTertiary,
        ),
      ),
    );
  }
}

class _EmptyProviders extends StatelessWidget {
  const _EmptyProviders({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.hub_outlined, size: 34, color: p.inkTertiary),
            const SizedBox(height: 14),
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
            const SizedBox(height: 18),
            AppButton(
              label: l10n.addProvider,
              onPressed: onCreate,
              expand: false,
              icon: Icons.add_rounded,
            ),
          ],
        ),
      ),
    );
  }
}
