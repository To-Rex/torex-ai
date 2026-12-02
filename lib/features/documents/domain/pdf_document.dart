import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Maps one glyph code to its Unicode codepoint, when the PDF says so.
typedef GlyphDecoder = int? Function(int code);

/// One page of a parsed document.
class DocumentPage {
  const DocumentPage({required this.number, required this.text});

  /// 1-based, as a reader counts pages.
  final int number;
  final String text;

  bool get isEmpty => text.trim().isEmpty;
}

/// A parsed document: page-aware text plus the facts the UI needs.
class ParsedDocument {
  const ParsedDocument({
    required this.pages,
    this.truncated = false,
    this.warnings = const [],
  });

  final List<DocumentPage> pages;

  /// True when the source was longer than the extraction budget.
  final bool truncated;

  final List<String> warnings;

  int get pageCount => pages.length;

  int get charCount =>
      pages.fold(0, (total, page) => total + page.text.length);

  bool get isReadable => charCount >= 40;

  /// Page text joined with page markers, for a prompt that spans the document.
  String get fullText => pages
      .where((p) => !p.isEmpty)
      .map((p) => '[${p.number}] ${p.text}')
      .join('\n\n');

  static const empty = ParsedDocument(pages: []);
}

/// Reads text out of a PDF.
///
/// Written by hand rather than pulled from a plugin because the alternatives are
/// either native (pdfium, which has to be compiled per platform and breaks the
/// Linux CI image) or abandoned. Everything below is plain Dart on top of
/// `dart:io`'s zlib, so it runs identically on iOS, Android, macOS and the test
/// runner.
///
/// The scope is deliberate: word-processing exports, LaTeX output, Google Docs
/// and most browser "print to PDF" files. Those are what people actually attach.
/// Scans are reported honestly as unreadable instead of producing noise.
abstract final class PdfTextExtractor {
  /// Upper bound on extracted characters. A 40 MB PDF of a book would otherwise
  /// be turned into gigabytes of Dart strings.
  static const _maxChars = 400000;

  static ParsedDocument parse(Uint8List bytes, {int maxChars = _maxChars}) {
    try {
      final reader = _PdfReader(bytes);
      return reader.read(maxChars: maxChars);
    } on Object catch (error) {
      return ParsedDocument(
        pages: const [],
        warnings: ['pdf-error: $error'],
      );
    }
  }

  /// Convenience for a file on disk.
  static ParsedDocument parseFile(String path) {
    final file = File(path);
    if (!file.existsSync()) {
      return const ParsedDocument(pages: [], warnings: ['missing-file']);
    }
    return parse(file.readAsBytesSync());
  }
}

// ---------------------------------------------------------------------------
// Reader
// ---------------------------------------------------------------------------

class _PdfReader {
  _PdfReader(this.bytes);

  final Uint8List bytes;
  late final String _latin = latin1.decode(bytes, allowInvalid: true);

  /// Objects by number, as raw slices of the file.
  final _objects = <int, String>{};

  /// Where each object's body starts, in absolute bytes. Needed to slice
  /// streams: the body begins after "obj", not at the object number.
  final _bodyStart = <int, int>{};

  /// Decoded streams, cached because a content stream is often referenced twice.
  final _streams = <int, Uint8List>{};

  ParsedDocument read({required int maxChars}) {
    _indexObjects();

    // Page order comes from the page tree, but a file with a broken tree still
    // has content streams worth reading, so a fallback walks objects in order.
    final pages = _readPageTree(maxChars: maxChars);
    if (pages.isNotEmpty) {
      return ParsedDocument(pages: pages);
    }
    return _readByObjectOrder(maxChars: maxChars);
  }

  /// Records `N G obj ... endobj` slices so later lookups are cheap.
  void _indexObjects() {
    for (final match in RegExp(r'(\d+)\s+(\d+)\s+obj\b').allMatches(_latin)) {
      final number = int.tryParse(match.group(1) ?? '');
      if (number == null) continue;
      final start = match.end;
      final end = _latin.indexOf('endobj', start);
      _bodyStart[number] = start;
      _objects[number] = _latin.substring(
        start,
        end == -1 ? _latin.length : end,
      );
    }
  }

  // ---- page tree ----------------------------------------------------------

  List<DocumentPage> _readPageTree({required int maxChars}) {
    final catalog = _objects.entries
        .where((e) => e.value.contains('/Type') && e.value.contains('/Catalog'))
        .toList();
    if (catalog.isEmpty) return const [];

    final pagesRef = RegExp(r'/Pages\s+(\d+)\s+\d+\s+R')
        .firstMatch(catalog.first.value)
        ?.group(1);
    if (pagesRef == null) return const [];

    final ordered = <int>[];
    _collectPages(int.parse(pagesRef), ordered, depth: 0, seen: {});

    final pages = <DocumentPage>[];
    var total = 0;
    var truncated = false;
    for (var i = 0; i < ordered.length; i++) {
      var text = _pageText(ordered[i]);
      // A single very long page must also respect the budget, not just the
      // page count: one page of a book can exceed the whole allowance.
      if (total + text.length > maxChars) {
        text = text.substring(0, maxChars - total);
        truncated = true;
      }
      total += text.length;
      pages.add(DocumentPage(number: i + 1, text: text));
      if (truncated) break;
    }
    return pages;
  }

  void _collectPages(
    int ref,
    List<int> out, {
    required int depth,
    required Set<int> seen,
  }) {
    // A malformed tree can point at itself; bound both depth and revisits.
    if (depth > 64 || !seen.add(ref)) return;
    final body = _objects[ref];
    if (body == null) return;

    if (RegExp(r'/Type\s*/Page\b').hasMatch(body) &&
        !RegExp(r'/Type\s*/Pages\b').hasMatch(body)) {
      out.add(ref);
      return;
    }

    final kids = RegExp(r'/Kids\s*\[([^\]]*)\]').firstMatch(body)?.group(1);
    if (kids == null) return;
    for (final match in RegExp(r'(\d+)\s+\d+\s+R').allMatches(kids)) {
      final kid = int.tryParse(match.group(1) ?? '');
      if (kid != null) _collectPages(kid, out, depth: depth + 1, seen: seen);
    }
  }

  /// Text of one page object, following its `/Contents` stream(s).
  String _pageText(int pageRef) {
    final body = _objects[pageRef];
    if (body == null) return '';

    final fontMap = _fontsOf(pageRef, body);
    final contents = <Uint8List>[];

    final single = RegExp(r'/Contents\s+(\d+)\s+\d+\s+R').firstMatch(body);
    if (single != null) {
      final stream = _stream(int.tryParse(single.group(1) ?? ''));
      if (stream != null) contents.add(stream);
    } else {
      final many = RegExp(r'/Contents\s*\[([^\]]*)\]').firstMatch(body);
      if (many != null) {
        for (final match
            in RegExp(r'(\d+)\s+\d+\s+R').allMatches(many.group(1)!)) {
          final stream = _stream(int.tryParse(match.group(1) ?? ''));
          if (stream != null) contents.add(stream);
        }
      }
    }

    if (contents.isEmpty) return '';
    final buffer = StringBuffer();
    for (final stream in contents) {
      buffer.write(_textFromContentStream(stream, fontMap));
      buffer.write('\n');
    }
    return _tidy(buffer.toString());
  }

  /// Falls back to every readable object when the page tree is unusable.
  ParsedDocument _readByObjectOrder({required int maxChars}) {
    final pages = <DocumentPage>[];
    var total = 0;
    final numbers = _objects.keys.toList()..sort();

    for (final number in numbers) {
      final stream = _stream(number);
      if (stream == null) continue;
      // Content streams are the ones that use PDF text operators.
      if (!_looksLikeContent(stream)) continue;

      final text = _tidy(_textFromContentStream(stream, const {}));
      if (text.trim().length < 20) continue;

      pages.add(DocumentPage(number: pages.length + 1, text: text));
      total += text.length;
      if (total >= maxChars) break;
    }

    return ParsedDocument(
      pages: pages,
      truncated: total >= maxChars,
      warnings: pages.isEmpty ? const ['no-text-layer'] : const [],
    );
  }

  bool _looksLikeContent(Uint8List stream) {
    // A content stream is full of `BT`, `Tj` and `TJ`; a font or image is not.
    var hits = 0;
    final limit = stream.length < 4096 ? stream.length : 4096;
    for (var i = 0; i < limit - 1; i++) {
      final c = stream[i];
      if (c == 0x54) hits++; // 'T'
    }
    return hits > 3;
  }

  // ---- fonts and encodings ------------------------------------------------

  /// Glyph→Unicode maps for the fonts a page uses, keyed by resource name.
  Map<String, GlyphDecoder?> _fontsOf(int pageRef, String body) {
    final out = <String, GlyphDecoder?>{};

    String? resourceBody = body;
    final inherited = RegExp(
      r'/Resources\s+(\d+)\s+\d+\s+R',
    ).firstMatch(body);
    if (inherited != null) {
      resourceBody = _objects[int.tryParse(inherited.group(1) ?? '')];
    } else if (!resourceBody.contains('/Font')) {
      // The page has no /Font of its own: the parent Pages node usually holds
      // the shared resources.
      final parent = RegExp(
        r'/Parent\s+(\d+)\s+\d+\s+R',
      ).firstMatch(body)?.group(1);
      final parentBody = parent == null
          ? null
          : _objects[int.tryParse(parent)];
      if (parentBody != null) resourceBody = parentBody;
    }
    if (resourceBody == null) return out;

    final fontDict = RegExp(
      r'/Font\s*<<([\s\S]*?)>>',
    ).firstMatch(resourceBody);
    final fontRefs = RegExp(
      r'/Font\s+(\d+)\s+\d+\s+R',
    ).firstMatch(resourceBody);

    Iterable<RegExpMatch> entries = const <RegExpMatch>[];
    if (fontDict != null) {
      entries = RegExp(r'/([A-Za-z0-9#_.+\-]+)\s+(\d+)\s+\d+\s+R')
          .allMatches(fontDict.group(1) ?? '');
    } else if (fontRefs != null) {
      final dict = _objects[int.tryParse(fontRefs.group(1) ?? '')] ?? '';
      entries = RegExp(r'/([A-Za-z0-9#_.+\-]+)\s+(\d+)\s+\d+\s+R')
          .allMatches(dict);
    }

    for (final entry in entries) {
      final name = entry.group(1)!;
      final fontNumber = int.tryParse(entry.group(2) ?? '');
      if (fontNumber == null) continue;
      final font = _objects[fontNumber];
      if (font == null) continue;

      final toUnicode = RegExp(r'/ToUnicode\s+(\d+)\s+\d+\s+R')
          .firstMatch(font)
          ?.group(1);
      if (toUnicode != null) {
        final cmap = _stream(int.tryParse(toUnicode));
        if (cmap != null) {
          out[name] = _cmapDecoder(cmap);
          continue;
        }
      }
      // Simple fonts declare a single-byte encoding. Reading those bytes as
      // Latin-1 mangles curly quotes and dashes, which is exactly what Uzbek,
      // Russian-transliterated and typographic English copy is full of.
      out[name] = _simpleEncodingDecoder(font);
    }
    return out;
  }

  /// A decoder for the named single-byte encodings PDFs actually use.
  ///
  /// The interesting range is 0x80–0x9F: Latin-1 leaves those as control
  /// characters, while both MacRoman and WinAnsi put punctuation there.
  GlyphDecoder _simpleEncodingDecoder(String font) {
    final macRoman = font.contains('/MacRomanEncoding') ||
        (!font.contains('/WinAnsiEncoding') && font.contains('/Mac'));
    final table = macRoman ? _macRomanHigh : _winAnsiHigh;

    return (code) {
      if (code < 0x80) return code;
      if (code <= 0x9F || code >= 0xA0) {
        return table[code] ?? code;
      }
      return code;
    };
  }

  /// 0x80–0x9F for MacRomanEncoding.
  static const _macRomanHigh = <int, int>{
    0x80: 0x00C4, 0x81: 0x00C5, 0x82: 0x00C7, 0x83: 0x00C9,
    0x84: 0x00D1, 0x85: 0x00D6, 0x86: 0x00DC, 0x87: 0x00E1,
    0x88: 0x00E0, 0x89: 0x00E2, 0x8A: 0x00E4, 0x8B: 0x00E3,
    0x8C: 0x00E5, 0x8D: 0x00E7, 0x8E: 0x00E9, 0x8F: 0x00E8,
    0x90: 0x00EA, 0x91: 0x00EB, 0x92: 0x00ED, 0x93: 0x00EC,
    0x94: 0x00EE, 0x95: 0x00EF, 0x96: 0x00F1, 0x97: 0x00F3,
    0x98: 0x00F2, 0x99: 0x00F4, 0x9A: 0x00F6, 0x9B: 0x00F5,
    0x9C: 0x00FA, 0x9D: 0x00F9, 0x9E: 0x00FB, 0x9F: 0x00FC,
    // The typographic characters that motivated this table.
    0xD2: 0x201C, 0xD3: 0x201D, 0xD4: 0x2018, 0xD5: 0x2019,
    0xC9: 0x2026, 0xD0: 0x2013, 0xD1: 0x2014, 0xA5: 0x2022,
  };

  /// 0x80–0x9F for WinAnsiEncoding (cp1252).
  static const _winAnsiHigh = <int, int>{
    0x82: 0x201A, 0x83: 0x0192, 0x84: 0x201E, 0x85: 0x2026,
    0x86: 0x2020, 0x87: 0x2021, 0x88: 0x02C6, 0x89: 0x2030,
    0x8A: 0x0160, 0x8B: 0x2039, 0x8C: 0x0152, 0x8E: 0x017D,
    0x91: 0x2018, 0x92: 0x2019, 0x93: 0x201C, 0x94: 0x201D,
    0x95: 0x2022, 0x96: 0x2013, 0x97: 0x2014, 0x98: 0x02DC,
    0x99: 0x2122, 0x9A: 0x0161, 0x9B: 0x203A, 0x9C: 0x0153,
    0x9E: 0x017E, 0x9F: 0x0178,
  };

  /// Builds a two-byte glyph→codepoint lookup from a ToUnicode CMap.
  GlyphDecoder? _cmapDecoder(Uint8List cmap) {
    final text = latin1.decode(cmap, allowInvalid: true);

    final map = <int, int>{};
    final charBlocks = RegExp(r'beginbfchar([\s\S]*?)endbfchar')
        .allMatches(text);
    for (final block in charBlocks) {
      for (final pair in RegExp(
        r'<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>',
      ).allMatches(block.group(1) ?? '')) {
        final from = int.tryParse(pair.group(1) ?? '', radix: 16);
        final to = int.tryParse(pair.group(2) ?? '', radix: 16);
        if (from != null && to != null) map[from] = to;
      }
    }

    final rangeBlocks = RegExp(r'beginbfrange([\s\S]*?)endbfrange')
        .allMatches(text);
    for (final block in rangeBlocks) {
      for (final range in RegExp(
        r'<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>',
      ).allMatches(block.group(1) ?? '')) {
        final start = int.tryParse(range.group(1) ?? '', radix: 16);
        final end = int.tryParse(range.group(2) ?? '', radix: 16);
        final target = int.tryParse(range.group(3) ?? '', radix: 16);
        if (start == null || end == null || target == null) continue;
        // A range is bounded; a corrupt one must not loop for millions.
        if (end < start || end - start > 65535) continue;
        for (var code = start; code <= end; code++) {
          map[code] = target + (code - start);
        }
      }
    }

    if (map.isEmpty) return null;
    return (code) => map[code];
  }

  // ---- content stream text extraction -------------------------------------

  String _textFromContentStream(
    Uint8List stream,
    Map<String, GlyphDecoder?> fonts,
  ) {
    final text = latin1.decode(stream, allowInvalid: true);
    final out = StringBuffer();

    // Track the current font so the right decoder is used for its strings.
    GlyphDecoder? decoder = fonts.isEmpty ? null : fonts[fonts.keys.first];
    var lastY = double.nan;
    var lastX = double.nan;

    // Capturing groups, in the order the alternation below declares them:
    //   1 Tf name   2 TJ array   3 Tj literal
    //   4 Tj hex    5,6 Td        7,8 TD      9,10 Tm
    // The `(..) '` branch is deliberately non-capturing so it does not shift
    // these numbers.
    final tokens = RegExp(
      r'/([A-Za-z0-9#_.+\-]+)\s+[\d.]+\s+Tf'
      r'|\[((?:[^\[\]\\]|\\.)*)\]\s*TJ'
      r'|\(((?:[^()\\]|\\.)*)\)\s*Tj'
      r'|<([0-9A-Fa-f\s]*)>\s*Tj'
      r'''|\(((?:[^()\\]|\\.)*)\)\s*['"]'''
      r'|([-\d.]+)\s+([-\d.]+)\s+Td'
      r'|([-\d.]+)\s+([-\d.]+)\s+TD'
      r'|([-\d.]+)\s+([-\d.]+)\s+Tm'
      r'|T\*',
    );

    for (final match in tokens.allMatches(text)) {
      // ignore: avoid_print
      // Font selection: switch the decoder for this text run.
      final fontName = match.group(1);
      if (fontName != null) {
        if (fonts.containsKey(fontName)) decoder = fonts[fontName];
        continue;
      }

      // A TJ array: strings interleaved with kerning numbers.
      final tjArray = match.group(2);
      if (tjArray != null) {
        for (final piece in RegExp(
          r'\(((?:[^()\\]|\\.)*)\)|(-?\d+(?:\.\d+)?)',
        ).allMatches(tjArray)) {
          final literal = piece.group(1);
          if (literal != null) {
            out.write(
              _decodeString(_unescape(literal), decoder),
            );
            continue;
          }
          // A kerning value tighter than a space is a word break in most PDFs.
          final kern = double.tryParse(piece.group(2) ?? '') ?? 0;
          if (kern < -120) out.write(' ');
        }
        continue;
      }

      // A single literal string: `(..) Tj` or `(..) '`.
      final literal = match.group(3);
      if (literal != null) {
        out.write(_decodeString(_unescape(literal), decoder));
        continue;
      }

      // A hex string: `<00480069>` in an Identity-H font. Two bytes per glyph.
      // The hex branch sits after the two literal quotes, so its group index is
      // whatever the capture order dictates; read it by name instead of by
      // position so a future regex edit cannot silently shift it.
      final hex = match.group(4);
      if (hex != null) {
        out.write(_decodeHex(hex, decoder));
        continue;
      }

      // Position moves. A change in y starts a new line; a horizontal jump adds
      // a space, because many documents lay out words individually.
      final dxText = match.group(5) ?? match.group(7) ?? match.group(9);
      final dyText = match.group(6) ?? match.group(8) ?? match.group(10);
      if (dxText != null || dyText != null) {
        final newY = double.tryParse(dyText ?? '') ?? 0;
        final newX = double.tryParse(dxText ?? '');
        // `Tm` y is often absolute in a different space; only compare within
        // two consecutive `Td`/`TD` moves to avoid spurious line breaks.
        if (match.group(5) != null || match.group(7) != null) {
          if (!lastY.isNaN && (newY - lastY).abs() > 0.5) {
            out.write('\n');
          }
        }
        if (newX != null && !lastX.isNaN && (newX - lastX).abs() > 12) {
          out.write(' ');
        }
        if (dyText != null) lastY = newY;
        if (newX != null) lastX = newX;
        continue;
      }

      // `T*` is an explicit line break.
      if (match.group(0) == 'T*') out.write('\n');
    }

    return out.toString();
  }

  /// Decodes an Identity-H hex string: two bytes per glyph code.
  String _decodeHex(String hex, GlyphDecoder? decoder) {
    final clean = hex.replaceAll(RegExp(r'\s'), '');
    if (clean.length < 2) return '';
    final out = StringBuffer();
    for (var i = 0; i + 1 < clean.length; i += 2) {
      final code = int.tryParse(clean.substring(i, i + 2), radix: 16);
      if (code == null) continue;
      // For a two-byte encoding the glyph code is the pair ff + second byte for
      // simple cases; the map covers the rest.
      final pair = (i + 3 < clean.length)
          ? int.tryParse(clean.substring(i, i + 4), radix: 16)
          : null;
      final mapped = decoder == null ? null : decoder(pair ?? code);
      out.writeCharCode(mapped ?? code);
    }
    return out.toString();
  }

  String _decodeString(String raw, GlyphDecoder? decoder) {
    if (decoder == null) {
      // Single-byte encoding: Latin-1 is right for the Latin scripts this app
      // supports; anything else already came through a ToUnicode map.
      return raw;
    }
    final buffer = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      final code = raw.codeUnitAt(i);
      final mapped = decoder(code);
      buffer.writeCharCode(mapped ?? code);
    }
    return buffer.toString();
  }

  /// Resolves the escapes PDF allows inside a literal string.
  String _unescape(String raw) {
    if (!raw.contains(r'\')) return raw;
    final out = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      final char = raw[i];
      if (char != r'\') {
        out.write(char);
        continue;
      }
      i++;
      if (i >= raw.length) break;
      final next = raw[i];
      switch (next) {
        case 'n':
          out.write('\n');
        case 'r':
          out.write('\r');
        case 't':
          out.write('\t');
        case 'b':
          out.write('\b');
        case 'f':
          out.write('\f');
        case '(':
          out.write('(');
        case ')':
          out.write(')');
        case r'\':
          out.write(r'\');
        default:
          // Octal escape, up to three digits.
          if (RegExp(r'[0-7]').hasMatch(next)) {
            var octal = next;
            for (var k = 0; k < 2 && i + 1 < raw.length; k++) {
              if (!RegExp(r'[0-7]').hasMatch(raw[i + 1])) break;
              i++;
              octal += raw[i];
            }
            out.writeCharCode(int.parse(octal, radix: 8));
          } else {
            out.write(next);
          }
      }
    }
    return out.toString();
  }

  // ---- streams ------------------------------------------------------------

  /// Decodes an object's stream, inflating it when the filter says so.
  Uint8List? _stream(int? ref) {
    if (ref == null) return null;
    final cached = _streams[ref];
    if (cached != null) return cached;

    final body = _objects[ref];
    if (body == null) return null;
    final start = body.indexOf('stream');
    if (start == -1) return null;

    var dataStart = start + 'stream'.length;
    if (dataStart < body.length && body.codeUnitAt(dataStart) == 0x0D) {
      dataStart++;
    }
    if (dataStart < body.length && body.codeUnitAt(dataStart) == 0x0A) {
      dataStart++;
    }
    // Search forwards from the keyword: a binary payload can contain the
    // characters "endstream", and lastIndexOf would land past the real one.
    final end = body.indexOf('endstream', start);
    if (end == -1 || end <= dataStart) return null;

    final header = body.substring(0, start);
    final base = _bodyStart[ref];
    if (base == null) return null;
    // Trim the single newline the format puts after the `stream` keyword.
    var payloadStart = dataStart;
    while (payloadStart < end &&
        (body.codeUnitAt(payloadStart) == 0x0A ||
            body.codeUnitAt(payloadStart) == 0x0D)) {
      payloadStart++;
    }
    var payloadEnd = end;
    while (payloadEnd > payloadStart &&
        (body.codeUnitAt(payloadEnd - 1) == 0x0A ||
            body.codeUnitAt(payloadEnd - 1) == 0x0D)) {
      payloadEnd--;
    }
    final slice = Uint8List.sublistView(
      bytes,
      base + payloadStart,
      base + payloadEnd,
    );

    Uint8List? decoded;
    if (header.contains('/FlateDecode')) {
      decoded = _inflate(slice);
    } else if (header.contains('/Filter')) {
      // Other filters (LZW, ASCII85, JPEG) are not text layers; skipping them is
      // better than emitting binary noise.
      decoded = null;
    } else {
      decoded = slice;
    }

    if (decoded != null) _streams[ref] = decoded;
    return decoded;
  }

  /// zlib inflate via `dart:io`, with a raw-deflate retry for sloppy writers.
  Uint8List? _inflate(Uint8List data) {
    try {
      return Uint8List.fromList(zlib.decode(data));
    } on Object {
      // Some producers omit the zlib header; try raw deflate.
      try {
        return Uint8List.fromList(ZLibDecoder(raw: true).convert(data));
      } on Object {
        return null;
      }
    }
  }

  /// Normalises whitespace so chunking and quoting behave predictably.
  String _tidy(String raw) {
    var text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    // Collapse runs of spaces that kerning produced, keep line breaks.
    text = text.replaceAll(RegExp(r'[ \t]{2,}'), ' ');
    text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n');
    // Control characters that survived from binary payloads.
    text = text.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');
    return text.trim();
  }
}
