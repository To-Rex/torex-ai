import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:url_launcher/url_launcher.dart';

import '../localization/l10n_ext.dart';
import '../theme/dimensions.dart';
import '../theme/palette.dart';
import '../theme/typography.dart';
import 'code_block.dart';

/// Renders assistant markdown with premium typography, syntax-highlighted code
/// blocks and tappable links.
class MarkdownView extends StatelessWidget {
  const MarkdownView({
    super.key,
    required this.data,
    this.isStreaming = false,
  });

  final String data;
  final bool isStreaming;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = AppTypography.markdown(p, 1);
    final body = theme.body;

    return MarkdownBody(
      data: data,
      selectable: true,
      softLineBreak: true,
      extensionSet: md.ExtensionSet.gitHubFlavored,
      builders: {
        'pre': _CodeBlockBuilder(palette: p),
      },
      onTapLink: (text, href, title) async {
        if (href == null) return;
        final uri = Uri.tryParse(href);
        if (uri == null) return;
        if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          if (context.mounted) {
            context.showNotice(href, isError: true);
          }
        }
      },
      styleSheet: MarkdownStyleSheet(
        p: body,
        pPadding: const EdgeInsets.only(bottom: 2),
        a: body.copyWith(
          color: p.accent,
          decoration: TextDecoration.underline,
          decorationColor: p.accent.withValues(alpha: 0.4),
        ),
        em: body.copyWith(fontStyle: FontStyle.italic),
        strong: body.copyWith(fontWeight: FontWeight.w600),
        del: body.copyWith(decoration: TextDecoration.lineThrough),
        h1: theme.h1.copyWith(height: 1.3),
        h1Padding: const EdgeInsets.only(top: 14, bottom: 6),
        h2: theme.h2.copyWith(height: 1.3),
        h2Padding: const EdgeInsets.only(top: 14, bottom: 6),
        h3: theme.h3.copyWith(height: 1.32),
        h3Padding: const EdgeInsets.only(top: 12, bottom: 4),
        h4: theme.h4,
        h4Padding: const EdgeInsets.only(top: 10, bottom: 2),
        h5: theme.h4.copyWith(fontSize: 16),
        h6: theme.subtle.copyWith(fontWeight: FontWeight.w600),
        blockSpacing: 12,
        listIndent: 26,
        listBullet: body.copyWith(color: p.inkSecondary),
        listBulletPadding: const EdgeInsets.only(right: 8),
        blockquote: theme.subtle.copyWith(height: 1.55),
        blockquotePadding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
        blockquoteDecoration: BoxDecoration(
          color: p.surfaceSunken,
          borderRadius: BorderRadius.circular(Radii.sm),
          border: Border(left: BorderSide(color: p.accent, width: 2.5)),
        ),
        code: TextStyle(
          fontFamily: AppTypography.mono,
          fontSize: 13.5,
          height: 1.55,
          color: p.ink,
          backgroundColor: Colors.transparent,
        ),
        codeblockPadding: EdgeInsets.zero,
        codeblockDecoration: const BoxDecoration(color: Colors.transparent),
        horizontalRuleDecoration: BoxDecoration(
          border: Border(top: BorderSide(color: p.hairline, width: 0.8)),
        ),
        tableHead: body.copyWith(fontWeight: FontWeight.w600),
        tableBody: body.copyWith(fontSize: 14.5),
        tableBorder: TableBorder.all(color: p.hairline, width: 0.8),
        tableCellsPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 8,
        ),
        tableColumnWidth: const IntrinsicColumnWidth(),
        checkbox: body,
        textAlign: WrapAlignment.start,
      ),
    );
  }
}

class _CodeBlockBuilder extends MarkdownElementBuilder {
  _CodeBlockBuilder({required this.palette});

  final Palette palette;

  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final codeElement = element.children?.whereType<md.Element>().firstOrNull;
    final raw = codeElement?.textContent ?? element.textContent;
    var language = '';
    final className = codeElement?.attributes['class'];
    if (className != null && className.startsWith('language-')) {
      language = className.substring('language-'.length);
    }
    final trimmed = raw.endsWith('\n') ? raw.substring(0, raw.length - 1) : raw;
    return CodeBlock(code: trimmed, language: language);
  }
}
