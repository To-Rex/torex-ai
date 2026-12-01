import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/localization/l10n_ext.dart';
import '../../../core/theme/dimensions.dart';
import '../../../core/theme/palette.dart';
import '../../../core/ui/pressable.dart';
import '../../search/domain/search_models.dart';
import 'search_providers.dart';

/// Sources behind one answer, rendered under the assistant bubble.
///
/// The row is what makes a searched answer trustworthy: the reader can see
/// where it came from and open the page. It also covers the case where the
/// provider searched itself and only returned citations.
class MessageSources extends ConsumerWidget {
  const MessageSources({
    super.key,
    required this.messageId,
    this.maxVisible = 3,
  });

  final String messageId;
  final int maxVisible;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bundle = ref.watch(messageSearchProvider(messageId)).value;
    if (bundle == null || bundle.results.isEmpty) {
      return const SizedBox.shrink();
    }

    final p = context.palette;
    final l10n = context.l10n;
    final results = bundle.results;
    final visible = results.take(maxVisible).toList();

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.public_rounded, size: 13, color: p.inkTertiary),
              const SizedBox(width: 6),
              Text(
                l10n.sourcesTitle(results.length),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                  color: p.inkTertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < visible.length; i++)
                _SourceChip(index: i + 1, result: visible[i]),
              if (results.length > maxVisible)
                Pressable(
                  onTap: () => _showAll(context, bundle),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: p.surfaceSunken,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: p.hairline),
                    ),
                    child: Text(
                      l10n.sourcesMore(results.length - maxVisible),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: p.accent,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _showAll(BuildContext context, SearchBundle bundle) {
    final p = context.palette;
    final l10n = context.l10n;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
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
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.sourcesSheetTitle,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    Text(
                      bundle.engine,
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 10,
                        color: p.inkTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                  children: [
                    for (var i = 0; i < bundle.results.length; i++)
                      _SourceTile(index: i + 1, result: bundle.results[i]),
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

class _SourceChip extends StatelessWidget {
  const _SourceChip({required this.index, required this.result});

  final int index;
  final SearchResult result;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: () => _open(result.url),
      scale: 0.97,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 220),
        padding: const EdgeInsets.fromLTRB(8, 6, 10, 6),
        decoration: BoxDecoration(
          color: p.surfaceSunken,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: p.hairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 14,
              height: 14,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: p.accentSoft,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '$index',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: p.accent,
                ),
              ),
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                result.domain.isEmpty ? result.title : result.domain,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: p.inkSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile({required this.index, required this.result});

  final int index;
  final SearchResult result;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: () => _open(result.url),
      scale: 0.99,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '[$index]',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: p.accent,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    result.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: p.ink,
                    ),
                  ),
                ),
              ],
            ),
            if (result.snippet.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                result.snippet,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.45,
                  color: p.inkSecondary,
                ),
              ),
            ],
            const SizedBox(height: 5),
            Text(
              result.domain,
              style: TextStyle(fontSize: 10.5, color: p.inkTertiary),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _open(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return;
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Shown while the search runs, before any token arrives.
class SearchingBanner extends StatelessWidget {
  const SearchingBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
      child: Row(
        children: [
          SizedBox(
            width: 13,
            height: 13,
            child: CircularProgressIndicator(strokeWidth: 1.6, color: p.accent),
          ),
          const SizedBox(width: 9),
          Text(
            l10n.searchingWeb,
            style: TextStyle(fontSize: 12.5, color: p.inkSecondary),
          ),
        ],
      ),
    );
  }
}
