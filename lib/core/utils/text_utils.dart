/// Small helpers shared across features.
abstract final class Debouncer {
  Debouncer(this.duration);

  final Duration duration;
  int _token = 0;

  /// Returns a token; the caller compares it after awaiting to know whether it
  /// is still the latest call.
  int next() => ++_token;

  bool isCurrent(int token) => token == _token;
}

String initialsOf(String text) {
  final parts = text.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
  return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
      .toUpperCase();
}

/// Truncates to a maximum length on a grapheme boundary where possible.
String truncate(String text, int max) {
  if (text.length <= max) return text;
  return '${text.substring(0, max).trimRight()}…';
}

/// A conversation title derived from the first user message.
String deriveChatTitle(String content) {
  final cleaned = content
      .replaceAll(RegExp(r'[`*_#>\[\]]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (cleaned.isEmpty) return '';
  final firstLine = cleaned.split(' ').take(12).join(' ');
  return truncate(firstLine, 64);
}


/// Builds the text used to search the web for an answer.
///
/// A bare "how much does it cost?" is meaningless out of context, so the
/// previous user turn is prepended when the new one looks like a follow-up
/// (short, or opening with a pronoun or a conjunction).
String buildSearchQuery(String latest, {String? previous}) {
  final current = latest
      .replaceAll(RegExp(r'```[\s\S]*?```'), ' ')
      .replaceAll(RegExp(r'[#>*_`]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (current.isEmpty) return '';

  final prev = (previous ?? '')
      .replaceAll(RegExp(r'```[\s\S]*?```'), ' ')
      .replaceAll(RegExp(r'[#>*_`]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  final looksLikeFollowUp =
      current.split(' ').length <= 6 ||
      RegExp(
        r'^(va|u|bu|shu|unda|keyin|yana|and|but|so|then|it|this|that|what about|а если|и что)',
        caseSensitive: false,
      ).hasMatch(current);

  final query = looksLikeFollowUp && prev.isNotEmpty
      ? '$prev $current'
      : current;

  // Search engines work best under ~200 characters.
  return query.length > 240 ? query.substring(0, 240) : query;
}

/// Turns an answer into something worth hearing.
///
/// Speech engines read punctuation literally and stumble over markup, so
/// markdown is reduced to prose first: code blocks are announced rather than
/// spelled out, tables become lines, and symbols that have a natural spoken
/// form are replaced.
String stripMarkdownForSpeech(String markdown) {
  var text = markdown;

  // Code blocks: never read them aloud, but do not pretend they are absent.
  final codeBlock = RegExp(r'```[^\n]*\n([\s\S]*?)```');
  text = text.replaceAllMapped(codeBlock, (match) {
    final lines = match.group(1)!.trim().split('\n').length;
    return ' ... kod bloki, $lines qator ... ';
  });

  // Inline code keeps its text; the backticks are noise.
  text = text.replaceAllMapped(
    RegExp(r'`([^`]*)`'),
    (match) => match.group(1) ?? '',
  );

  // Links: keep the label, drop the URL that would be spelled out letter by
  // letter by most engines.
  text = text.replaceAllMapped(
    RegExp(r'\[([^\]]+)\]\(([^)]+)\)'),
    (match) => match.group(1)!,
  );

  // Images and horizontal rules carry no spoken content.
  text = text.replaceAll(RegExp(r'!\[[^\]]*\]\([^)]*\)'), '');
  text = text.replaceAll(RegExp(r'^\s*([-*_])\1{2,}\s*$', multiLine: true), '');

  // Headings and emphasis markers.
  text = text.replaceAll(RegExp(r'^#{1,6}\s*', multiLine: true), '');
  for (final pattern in [
    RegExp(r'\*\*([^*]+)\*\*'),
    RegExp(r'__([^_]+)__'),
    RegExp(r'(?<!\*)\*([^*\n]+)\*(?!\*)'),
    RegExp(r'(?<!_)_([^_\n]+)_(?!_)'),
  ]) {
    text = text.replaceAllMapped(pattern, (match) => match.group(1) ?? '');
  }

  // List markers become pauses; engines read "dash" otherwise.
  text = text.replaceAll(RegExp(r'^\s*[-*+]\s+', multiLine: true), ' ');
  text = text.replaceAll(RegExp(r'^\s*\d+[.)]\s+', multiLine: true), ' ');

  // Mathematics: read the words, not the TeX.
  text = text.replaceAll(RegExp(r'\$\$([\s\S]*?)\$\$'), ' ... formula ... ');
  text = text.replaceAllMapped(
    RegExp(r'\$([^$\n]+)\$'),
    (match) => match.group(1) ?? '',
  );

  // Symbols with an unambiguous spoken form.
  const spoken = {
    '&': ' va ',
    '%': ' foiz ',
    '—': ', ',
    '–': ', ',
    '→': ' dan ',
    '≈': ' taxminan ',
    '≥': ' katta yoki teng ',
    '≤': ' kichik yoki teng ',
  };
  spoken.forEach((symbol, words) => text = text.replaceAll(symbol, words));

  // Collapse the whitespace left behind, without merging sentences.
  text = text.replaceAll(RegExp(r'[ \t]+'), ' ');
  text = text.replaceAll(RegExp(r'\n{2,}'), '\n');
  return text.trim();
}

/// Splits on the whitespace that follows a sentence ender, keeping the ender
/// with its sentence.
///
/// `String.split` with a lookbehind that includes the separator cannot work:
/// the separator is consumed by the split, and the lookbehind then has nothing
/// to anchor on. Walking the matches keeps the punctuation attached.
List<String> _sentenceParts(String text) {
  final ender = RegExp(r'[.!?…:](\s+)');
  final parts = <String>[];
  var start = 0;
  for (final match in ender.allMatches(text)) {
    final end = match.start + 1;
    final piece = text.substring(start, end).trim();
    if (piece.isNotEmpty) parts.add(piece);
    start = match.end;
  }
  final rest = text.substring(start).trim();
  if (rest.isNotEmpty) parts.add(rest);
  return parts;
}

/// Splits prose into spoken chunks at sentence boundaries.
///
/// Kept small on purpose: each chunk is one platform utterance, so a shorter
/// chunk means finer progress and a lower chance of Android truncating it.
List<String> splitForSpeech(String text, {int maxChars = 240}) {
  final chunks = <String>[];
  final buffer = StringBuffer();

  void flush() {
    final value = buffer.toString().trim();
    if (value.isNotEmpty) chunks.add(value);
    buffer.clear();
  }

  // Sentence enders for Latin and Cyrillic, plus the colon that introduces a
  // list -- a natural place to take a breath.
  final parts = _sentenceParts(text);
  for (final part in parts) {
    final trimmed = part.trim();
    if (trimmed.isEmpty) continue;

    if (buffer.length + trimmed.length + 1 > maxChars) {
      flush();
    }

    // A single part longer than the limit is broken at the last space that fits.
    if (trimmed.length > maxChars) {
      var rest = trimmed;
      while (rest.length > maxChars) {
        var cut = rest.lastIndexOf(' ', maxChars);
        if (cut <= 0) cut = maxChars;
        chunks.add(rest.substring(0, cut).trim());
        rest = rest.substring(cut).trim();
      }
      if (rest.isNotEmpty) buffer.write(rest);
      continue;
    }

    if (buffer.isNotEmpty) buffer.write(' ');
    buffer.write(trimmed);
  }
  flush();
  return chunks.where((c) => c.trim().isNotEmpty).toList();
}
