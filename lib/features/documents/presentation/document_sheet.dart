import 'package:flutter/material.dart';

import '../../../../core/localization/l10n_ext.dart';
import '../../../../core/theme/dimensions.dart';
import '../../../../core/theme/palette.dart';
import '../../../../core/theme/typography.dart';
import '../../../../core/ui/pressable.dart';
import '../../attachments/domain/attachment_models.dart';
import '../../documents/domain/document_index.dart';

/// What the app understood of an attached document.
///
/// An attachment chip that says only "report.pdf" hides the thing that matters:
/// whether the model can actually read it. This sheet answers that, page by
/// page, and lets the reader look inside before trusting an answer.
class DocumentSheet extends StatelessWidget {
  const DocumentSheet({
    super.key,
    required this.attachment,
    required this.pages,
    required this.onAskAboutPage,
  });

  final Attachment attachment;
  final List<({int number, String text})> pages;
  final ValueChanged<int> onAskAboutPage;

  /// Parses the stored text back into pages.
  static List<({int number, String text})> pagesOf(Attachment attachment) {
    final text = attachment.extractedText?.trim() ?? '';
    if (text.isEmpty) return const [];

    final out = <({int number, String text})>[];
    final pattern = RegExp(r'\[(\d+)\]\s*([\s\S]*?)(?=\[\d+\]\s|$)');
    for (final match in pattern.allMatches(text)) {
      out.add((
        number: int.tryParse(match.group(1) ?? '') ?? out.length + 1,
        text: match.group(2)?.trim() ?? '',
      ));
    }
    if (out.isEmpty) {
      return [(number: 1, text: text)];
    }
    return out;
  }

  static Future<void> show(
    BuildContext context, {
    required Attachment attachment,
    required ValueChanged<int> onAskAboutPage,
  }) {
    final pages = pagesOf(attachment);
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DocumentSheet(
        attachment: attachment,
        pages: pages,
        onAskAboutPage: onAskAboutPage,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    final chunkCount = DocumentIndex.chunk(pages).length;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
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
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: p.accentSoft,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.picture_as_pdf_outlined,
                      size: 17,
                      color: p.accent,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          attachment.fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: p.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          pages.isEmpty
                              ? l10n.documentUnreadable
                              : l10n.documentSummary(
                                  pages.length,
                                  chunkCount,
                                ),
                          style: TextStyle(
                            fontSize: 11,
                            color: pages.isEmpty
                                ? p.danger
                                : p.inkTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (pages.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: p.surfaceSunken,
                    borderRadius: BorderRadius.circular(Radii.sm),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 15,
                        color: p.inkTertiary,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          l10n.documentScanHint,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.5,
                            color: p.inkSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              Flexible(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
                  itemCount: pages.length,
                  itemBuilder: (context, index) {
                    final page = pages[index];
                    return _PageCard(
                      number: page.number,
                      text: page.text,
                      onAsk: () {
                        Navigator.pop(context);
                        onAskAboutPage(page.number);
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PageCard extends StatefulWidget {
  const _PageCard({
    required this.number,
    required this.text,
    required this.onAsk,
  });

  final int number;
  final String text;
  final VoidCallback onAsk;

  @override
  State<_PageCard> createState() => _PageCardState();
}

class _PageCardState extends State<_PageCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    final preview = widget.text.replaceAll(RegExp(r'\s+'), ' ').trim();

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(13, 11, 10, 10),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(Radii.sm),
        border: Border.all(color: p.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: p.surfaceSunken,
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  l10n.documentPage(widget.number),
                  style: TextStyle(
                    fontFamily: AppTypography.mono,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: p.inkSecondary,
                  ),
                ),
              ),
              const Spacer(),
              Pressable(
                onTap: widget.onAsk,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Text(
                    l10n.documentAskPage,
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
          const SizedBox(height: 7),
          Text(
            preview,
            maxLines: _expanded ? null : 4,
            overflow: _expanded ? null : TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.55,
              color: p.inkSecondary,
            ),
          ),
          if (preview.length > 220) ...[
            const SizedBox(height: 4),
            Pressable(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  _expanded ? l10n.documentCollapse : l10n.documentExpand,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: p.accent,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
