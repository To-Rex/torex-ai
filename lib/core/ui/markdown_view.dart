import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart';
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
        'math': _MathBlockBuilder(palette: p),
        'math-inline': _InlineMathBuilder(palette: p),
      },
      blockSyntaxes: const [_BlockMathSyntax()],
      inlineSyntaxes: [_InlineMathSyntax()],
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

/// `$...$` inline formula.
class _InlineMathSyntax extends md.InlineSyntax {
  _InlineMathSyntax() : super(r'\$(?!\$)([^$\n]+?)\$(?!\$)');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final tex = match.group(1)?.trim() ?? '';
    if (tex.isEmpty) return false;
    parser.addNode(md.Element.text('math-inline', tex));
    return true;
  }
}

/// `$$...$$` fenced formula on its own line.
class _BlockMathSyntax extends md.BlockSyntax {
  const _BlockMathSyntax();

  @override
  RegExp get pattern => RegExp(r'^\$\$');

  @override
  md.Node? parse(md.BlockParser parser) {
    final buffer = StringBuffer(parser.current.content.substring(2));
    parser.advance();
    while (!parser.isDone) {
      final line = parser.current.content;
      if (line.trimRight().endsWith('\$\$')) {
        buffer.write('\n');
        buffer.write(line.trimRight().substring(0, line.trimRight().length - 2));
        parser.advance();
        break;
      }
      buffer.write('\n');
      buffer.write(line);
      parser.advance();
    }
    return md.Element('math', [md.Text(buffer.toString().trim())]);
  }
}

class _MathBlockBuilder extends MarkdownElementBuilder {
  _MathBlockBuilder({required this.palette});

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
    final tex = element.textContent.trim();
    if (tex.isEmpty) return null;
    return _MathFormula(tex: tex, palette: palette, block: true);
  }
}

/// Inline formulas go through the inline builder on the same `math` tag.
class _InlineMathBuilder extends MarkdownElementBuilder {
  _InlineMathBuilder({required this.palette});

  final Palette palette;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final tex = element.textContent.trim();
    if (tex.isEmpty) return null;
    return _MathFormula(tex: tex, palette: palette, block: false);
  }
}

class _MathFormula extends StatelessWidget {
  const _MathFormula({
    required this.tex,
    required this.palette,
    required this.block,
  });

  final String tex;
  final Palette palette;
  final bool block;

  @override
  Widget build(BuildContext context) {
    final formula = Math.tex(
      tex,
      mathStyle: block ? MathStyle.display : MathStyle.text,
      textStyle: TextStyle(
        fontSize: block ? 17 : 15.5,
        color: palette.ink,
      ),
      onErrorFallback: (error) => Text(
        tex,
        style: TextStyle(
          fontFamily: AppTypography.mono,
          fontSize: 13,
          color: palette.inkSecondary,
        ),
      ),
    );
    return block
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: formula,
            ),
          )
        : formula;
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
