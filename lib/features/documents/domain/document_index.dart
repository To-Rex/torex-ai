import 'dart:math' as math;

/// A retrievable slice of a document, with the page it came from.
class DocumentChunk {
  const DocumentChunk({
    required this.page,
    required this.text,
    required this.startOffset,
  });

  /// 1-based page number, so an answer can say "3-betda".
  final int page;
  final String text;

  /// Character offset inside the page, used to widen the chunk for context.
  final int startOffset;

  int get length => text.length;
}

/// How much of a document to put in front of the model.
class RetrievalBudget {
  const RetrievalBudget({
    this.maxChunks = 6,
    this.chunkChars = 900,
    this.maxTotalChars = 5400,
  });

  final int maxChunks;
  final int chunkChars;
  final int maxTotalChars;
}

/// Splits pages into overlapping chunks and picks the ones that answer a
/// question.
///
/// This is a lexical retriever, not an embedding one, and that is a deliberate
/// trade: it runs instantly on any device with no model download, no vector
/// table and no extra storage, and for the way people ask about a PDF ("what
/// does it say about pricing?") matching the question's terms against
/// paragraphs works well. Embeddings would be better for paraphrase; they are
/// not worth a 100 MB download here.
abstract final class DocumentIndex {
  /// Chunks a document, keeping page numbers.
  ///
  /// Chunks are paragraph-aligned with a small overlap: a sentence that spans a
  /// boundary should still be retrieved whole.
  static List<DocumentChunk> chunk(
    List<({int number, String text})> pages, {
    int chunkChars = 900,
    int overlapChars = 120,
  }) {
    final out = <DocumentChunk>[];

    for (final page in pages) {
      final text = page.text.trim();
      if (text.isEmpty) continue;

      var start = 0;
      while (start < text.length) {
        var end = math.min(start + chunkChars, text.length);

        // Prefer to break at a paragraph, then a sentence, then a word.
        if (end < text.length) {
          final window = text.substring(start, end);
          final paragraph = window.lastIndexOf('\n\n');
          final sentence = window.lastIndexOf(RegExp(r'[.!?…]\s'));
          final word = window.lastIndexOf(' ');
          if (paragraph > chunkChars * 0.4) {
            end = start + paragraph;
          } else if (sentence > chunkChars * 0.4) {
            end = start + sentence + 1;
          } else if (word > 0) {
            end = start + word;
          }
        }

        final piece = text.substring(start, end).trim();
        if (piece.isNotEmpty) {
          out.add(
            DocumentChunk(page: page.number, text: piece, startOffset: start),
          );
        }

        if (end >= text.length) break;
        // Step back a little so a sentence cut in half is still complete in the
        // next chunk.
        start = math.max(end - overlapChars, start + 1);
      }
    }
    return out;
  }

  /// Picks the chunks most likely to answer [query], best first.
  static List<DocumentChunk> select(
    List<DocumentChunk> chunks,
    String query, {
    RetrievalBudget budget = const RetrievalBudget(),
  }) {
    if (chunks.isEmpty) return const [];

    final terms = _terms(query);
    if (terms.isEmpty) {
      // The query was all stop words, so there is nothing to rank against.
      // Returning the opening pages beats returning nothing: the caller can
      // still show the model what the document is about.
      return chunks
          .take(budget.maxChunks.clamp(1, 2))
          .toList();
    }

    final scored = <({DocumentChunk chunk, double score})>[];
    for (var i = 0; i < chunks.length; i++) {
      final score = _score(chunks[i], terms, position: i, total: chunks.length);
      if (score > 0) scored.add((chunk: chunks[i], score: score));
    }

    if (scored.isEmpty) return const [];
    scored.sort((a, b) => b.score.compareTo(a.score));

    // Restore document order in the final selection: a model reading advice out
    // of order answers worse than one reading a contiguous passage.
    final picked = scored
        .take(budget.maxChunks)
        .map((e) => e.chunk)
        .toList()
      ..sort((a, b) {
        final byPage = a.page.compareTo(b.page);
        return byPage != 0 ? byPage : a.startOffset.compareTo(b.startOffset);
      });

    var total = 0;
    final bounded = <DocumentChunk>[];
    for (final chunk in picked) {
      if (total + chunk.length > budget.maxTotalChars) break;
      total += chunk.length;
      bounded.add(chunk);
    }
    return bounded;
  }

  /// The context block handed to the model.
  static String contextOf(List<DocumentChunk> chunks, {String? fileName}) {
    if (chunks.isEmpty) return '';
    final buffer = StringBuffer();
    if (fileName != null && fileName.trim().isNotEmpty) {
      buffer.writeln('=== $fileName ===');
    }
    for (final chunk in chunks) {
      buffer.writeln('[${chunk.page}-bet] ${chunk.text}');
      buffer.writeln();
    }
    return buffer.toString().trim();
  }

  // ---- scoring ------------------------------------------------------------

  /// Words worth matching: lowercase, no punctuation, no stop words.
  static Set<String> _terms(String query) {
    final words = query
        .toLowerCase()
        .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.length >= 3)
        .where((w) => !_stopWords.contains(w));
    return words.toSet();
  }

  static double _score(
    DocumentChunk chunk,
    Set<String> terms, {
    required int position,
    required int total,
  }) {
    final text = chunk.text.toLowerCase();
    var hits = 0.0;
    for (final term in terms) {
      final count = RegExp(
        RegExp.escape(term),
        unicode: true,
      ).allMatches(text).length;
      if (count == 0) continue;
      // Repeated occurrences matter, but not linearly: a chunk that says the
      // word ten times is not ten times more relevant.
      hits += 1 + math.log(count) / math.ln2 * 0.3;
    }
    if (hits == 0) return 0;

    // Normalise by length so a long chunk does not win just by size, and give a
    // small edge to earlier material, where summaries and definitions live.
    final density = hits / math.max(chunk.length / 400, 1);
    final positionBonus = total <= 1 ? 0.0 : 0.15 * (1 - position / total);
    return density + positionBonus;
  }

  static const _stopWords = {
    // Uzbek
    'va', 'bu', 'shu', 'uchun', 'bilan', 'ham', 'lekin', 'yoki', 'qanday',
    'nima', 'qaysi', 'qancha', 'nega', 'nimaga', 'kerak', 'bo‘ladi', 'boladi',
    'haqida', 'ayting', 'aytib', 'bering', 'bera', 'olsiz', 'mumkin',
    'qilib', 'qiling', 'edi', 'ekan', 'barcha', 'har', 'bir',
    'kam', 'juda', 'yana', 'endi', 'keyin', 'oldin', 'hozir',
    // Russian
    'что', 'как', 'это', 'для', 'или', 'быть', 'если', 'где', 'когда', 'почему',
    'скажи', 'расскажи', 'можно', 'нужно', 'какой', 'какая', 'сколько',
    // English
    'the', 'and', 'for', 'with', 'what', 'how', 'why', 'when', 'where', 'this',
    'that', 'from', 'about', 'does', 'can', 'you', 'are', 'was', 'were',
  };
}
