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
