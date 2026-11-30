import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:highlight/highlight.dart' show highlight, Node;
// Importing a language file registers its grammar with the shared instance.
// ignore: unused_import
import 'package:highlight/languages/dart.dart';
// ignore: unused_import
import 'package:highlight/languages/javascript.dart';
import '../localization/l10n_ext.dart';
import '../theme/dimensions.dart';
import '../theme/palette.dart';
import '../theme/typography.dart';
import 'pressable.dart';

/// Maps highlight.js class names onto a restrained syntax palette that fits
/// both light and dark surfaces.
Color _tokenColor(Palette p, String? className) {
  if (className == null) return p.ink;
  final key = className.replaceAll('hljs-', '');
  return switch (key) {
    'keyword' || 'selector-tag' || 'built_in' => p.accent,
    'string' || 'attr' || 'template-tag' => p.isLight
        ? const Color(0xFF2A7F5F)
        : const Color(0xFF7FD1A9),
    'number' || 'literal' => p.isLight
        ? const Color(0xFFA7591C)
        : const Color(0xFFE9A96B),
    'comment' || 'quote' => p.inkTertiary,
    'function' || 'title' || 'section' => p.isLight
        ? const Color(0xFF3D5AAF)
        : const Color(0xFF9FB4F0),
    'type' || 'class' || 'title.class' => p.isLight
        ? const Color(0xFF7A4A9E)
        : const Color(0xFFCBA6E8),
    'variable' || 'params' => p.ink,
    'meta' || 'doctag' => p.inkSecondary,
    _ => p.ink,
  };
}

List<TextSpan> _spans(Palette p, List<Node> nodes, TextStyle base) {
  final spans = <TextSpan>[];
  void walk(Node node) {
    if (node.value != null && node.value!.isNotEmpty) {
      spans.add(
        TextSpan(
          text: node.value,
          style: base.copyWith(color: _tokenColor(p, node.className)),
        ),
      );
    }
    for (final child in node.children ?? const <Node>[]) {
      walk(child);
    }
  }

  for (final node in nodes) {
    walk(node);
  }
  return spans;
}

/// Rich, copyable code block with a language chip and a copy action.
class CodeBlock extends StatelessWidget {
  const CodeBlock({
    super.key,
    required this.code,
    this.language,
    this.dense = false,
  });

  final String code;
  final String? language;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    final label = (language ?? '').trim();
    final base = TextStyle(
      fontFamily: AppTypography.mono,
      fontSize: (dense ? 12.0 : 13.0),
      height: 1.62,
      color: p.ink,
      fontFeatures: const [FontFeature.enable('liga')],
    );

    List<TextSpan> spans;
    try {
      final result = highlight.parse(
        code,
        language: _normalizeLanguage(label),
        autoDetection: label.isEmpty,
      );
      spans = _spans(p, result.nodes ?? const [], base);
    } on Object {
      spans = [TextSpan(text: code, style: base)];
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: p.codeBackground,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: p.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
            decoration: BoxDecoration(
              color: p.codeHeader,
              border: Border(bottom: BorderSide(color: p.hairline)),
            ),
            child: Row(
              children: [
                Text(
                  label.isEmpty ? 'code' : label,
                  style: TextStyle(
                    fontFamily: AppTypography.mono,
                    fontSize: 11,
                    letterSpacing: 0.4,
                    color: p.inkTertiary,
                  ),
                ),
                const Spacer(),
                _CopyCodeButton(code: code, label: l10n.copyCode, message: l10n.codeCopied),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: MediaQuery.sizeOf(context).width * 0.55,
              ),
              child: SelectableText.rich(
                TextSpan(children: spans),
                style: base,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _normalizeLanguage(String raw) {
    final l = raw.toLowerCase().split(RegExp(r'[\s{]')).first;
    const aliases = {
      'js': 'javascript',
      'ts': 'typescript',
      'py': 'python',
      'sh': 'bash',
      'shell': 'bash',
      'yml': 'yaml',
      'c++': 'cpp',
      'cs': 'csharp',
      'rb': 'ruby',
      'rs': 'rust',
      'kt': 'kotlin',
      'objc': 'objectivec',
    };
    return aliases[l] ?? l;
  }
}

class _CopyCodeButton extends StatelessWidget {
  const _CopyCodeButton({
    required this.code,
    required this.label,
    required this.message,
  });

  final String code;
  final String label;
  final String message;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: () {
        Clipboard.setData(ClipboardData(text: code));
        context.showNotice(message);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.copy_rounded, size: 13, color: p.inkTertiary),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                color: p.inkTertiary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
