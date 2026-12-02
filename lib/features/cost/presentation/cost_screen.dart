import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/l10n_ext.dart';
import '../../../core/theme/dimensions.dart';
import '../../../core/theme/palette.dart';
import '../../../core/theme/typography.dart';
import '../../../core/ui/pressable.dart';
import '../../../core/ui/responsive.dart';
import '../../chat/domain/chat_models.dart';
import '../../chat/presentation/chat_providers.dart';
import '../domain/cost_models.dart';

/// Token usage and an estimated bill, computed from the local database.
///
/// The point is not an exact invoice -- only the provider can produce that --
/// but a sense of scale: which model is eating the budget, and whether a long
/// conversation costs cents or dollars. Every number says where it came from.
enum CostRange {
  today('today'),
  week('week'),
  all('all');

  const CostRange(this.wire);
  final String wire;
}

/// Every message in every conversation, newest first.
final allMessagesForCostProvider = FutureProvider<List<ChatMessageEntity>>((
  ref,
) async {
  // Any conversation changing can change the totals, so listen to the list
  // and re-read when it moves.
  ref.watch(chatSummariesProvider);
  return ref.read(chatRepositoryProvider).allMessages();
});

class CostScreen extends ConsumerStatefulWidget {
  const CostScreen({super.key});

  @override
  ConsumerState<CostScreen> createState() => _CostScreenState();
}

class _CostScreenState extends ConsumerState<CostScreen> {
  CostRange _range = CostRange.all;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final pricing = ref.watch(providerPricingProvider).value ?? const {};
    final messages = ref.watch(allMessagesForCostProvider);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(l10n.costTitle),
        centerTitle: isWideLayout(context),
      ),
      body: messages.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(child: Text(l10n.somethingWentWrong)),
        data: (all) {
          final filtered = _filter(all, _range);
          final summary = summariseCost(
            messages: filtered,
            pricingByProvider: pricing,
          );
          final byModel = _groupByModel(filtered, pricing);

          return ResponsiveBody(
            maxWidth: 860,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                _RangeTabs(
                  range: _range,
                  onPick: (range) => setState(() => _range = range),
                ),
                const SizedBox(height: 18),
                _TotalCard(summary: summary),
                const SizedBox(height: 12),
                _TokenCard(summary: summary),
                if (byModel.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(
                    l10n.costByModel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: p.inkTertiary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final entry in byModel)
                    _ModelRow(
                      modelId: entry.modelId,
                      summary: entry.summary,
                      total: summary.total,
                    ),
                ],
                const SizedBox(height: 20),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 13,
                      color: p.inkTertiary,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        l10n.costLocal,
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.5,
                          color: p.inkTertiary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  List<ChatMessageEntity> _filter(
    List<ChatMessageEntity> all,
    CostRange range,
  ) {
    final now = DateTime.now();
    return switch (range) {
      CostRange.all => all,
      CostRange.today =>
        all
            .where(
              (m) =>
                  m.createdAt.year == now.year &&
                  m.createdAt.month == now.month &&
                  m.createdAt.day == now.day,
            )
            .toList(),
      CostRange.week =>
        all.where((m) => now.difference(m.createdAt).inDays < 7).toList(),
    };
  }

  List<_ModelTotal> _groupByModel(
    List<ChatMessageEntity> messages,
    Map<String, ModelPricing> pricing,
  ) {
    final buckets = <String, List<ChatMessageEntity>>{};
    for (final message in messages) {
      if (!message.isAssistant) continue;
      final key = message.modelId ?? '—';
      (buckets[key] ??= []).add(message);
    }
    final totals = [
      for (final entry in buckets.entries)
        _ModelTotal(
          modelId: entry.key,
          summary: summariseCost(
            messages: entry.value,
            pricingByProvider: pricing,
          ),
        ),
    ]..sort((a, b) => b.summary.totalTokens.compareTo(a.summary.totalTokens));
    return totals;
  }
}

class _ModelTotal {
  const _ModelTotal({required this.modelId, required this.summary});
  final String modelId;
  final CostSummary summary;
}

class _RangeTabs extends StatelessWidget {
  const _RangeTabs({required this.range, required this.onPick});

  final CostRange range;
  final ValueChanged<CostRange> onPick;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    final labels = {
      CostRange.today: l10n.costToday,
      CostRange.week: l10n.costLast7,
      CostRange.all: l10n.costAllTime,
    };
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: p.surfaceSunken,
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Row(
        children: [
          for (final option in CostRange.values)
            Expanded(
              child: Pressable(
                onTap: () => onPick(option),
                scale: 0.98,
                child: AnimatedContainer(
                  duration: Motion.fast,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: range == option ? p.surface : Colors.transparent,
                    borderRadius: BorderRadius.circular(Radii.pill),
                    boxShadow: range == option
                        ? [
                            BoxShadow(
                              color: p.ink.withValues(alpha: 0.06),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    labels[option]!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: range == option
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: range == option ? p.ink : p.inkSecondary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.summary});

  final CostSummary summary;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    final total = summary.total;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        color: p.ink,
        borderRadius: BorderRadius.circular(Radii.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.costTotal,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.8,
              color: p.background.withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            total == null ? '—' : formatUsd(total),
            style: TextStyle(
              fontFamily: AppTypography.display,
              fontSize: 40,
              height: 1,
              color: p.background,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            total == null
                ? l10n.costNoPricing
                : (summary.tokensAreExact
                      ? l10n.costExact
                      : l10n.costEstimated),
            style: TextStyle(
              fontSize: 11,
              color: p.background.withValues(alpha: 0.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _TokenCard extends StatelessWidget {
  const _TokenCard({required this.summary});

  final CostSummary summary;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    final total = summary.totalTokens;
    final promptShare = total == 0 ? 0.5 : summary.promptTokens / total;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: p.hairline),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _TokenStat(
                  label: l10n.costPromptTokens,
                  value: summary.promptTokens,
                  color: p.inkSecondary,
                ),
              ),
              Expanded(
                child: _TokenStat(
                  label: l10n.costCompletionTokens,
                  value: summary.completionTokens,
                  color: p.accent,
                ),
              ),
            ],
          ),
          if (total > 0) ...[
            const SizedBox(height: 14),
            // The bar makes the ratio legible at a glance: a chatty assistant
            // is mostly output, a long context is mostly input. With no tokens
            // yet it is hidden, because a half-filled bar would imply data.
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: Row(
                children: [
                  Expanded(
                    flex: (promptShare * 1000).round().clamp(1, 999),
                    child: Container(height: 5, color: p.hairlineStrong),
                  ),
                  Expanded(
                    flex: ((1 - promptShare) * 1000).round().clamp(1, 999),
                    child: Container(height: 5, color: p.accent),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TokenStat extends StatelessWidget {
  const _TokenStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _compact(value),
          style: TextStyle(
            fontFamily: AppTypography.mono,
            fontSize: 19,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 11, color: p.inkTertiary)),
      ],
    );
  }

  static String _compact(int value) {
    if (value < 1000) return '$value';
    if (value < 1000000) return '${(value / 1000).toStringAsFixed(1)}k';
    return '${(value / 1000000).toStringAsFixed(1)}M';
  }
}

class _ModelRow extends StatelessWidget {
  const _ModelRow({
    required this.modelId,
    required this.summary,
    required this.total,
  });

  final String modelId;
  final CostSummary summary;
  final double? total;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final share = (total != null && total! > 0 && summary.total != null)
        ? (summary.total! / total!).clamp(0.0, 1.0)
        : 0.0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  modelId,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.mono,
                    fontSize: 11.5,
                    color: p.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                summary.total == null ? '—' : formatUsd(summary.total!),
                style: TextStyle(
                  fontFamily: AppTypography.mono,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: p.inkSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Stack(
            children: [
              Container(
                height: 3,
                decoration: BoxDecoration(
                  color: p.hairline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              FractionallySizedBox(
                widthFactor: share,
                child: Container(
                  height: 3,
                  decoration: BoxDecoration(
                    color: p.accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
