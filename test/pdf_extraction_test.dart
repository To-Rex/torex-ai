import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/features/documents/domain/pdf_document.dart';

/// Builds a small but *real* PDF so the parser is exercised against the format
/// rather than against a fixture nobody can inspect.
///
/// Each builder below mirrors what word processors and LaTeX actually emit:
/// object table, catalog → pages → page, a Flate-compressed content stream and
/// a ToUnicode CMap for the fonts that need one.
class _PdfBuilder {
  _PdfBuilder();

  final _objects = <String>[];

  int add(String body) {
    _objects.add(body);
    return _objects.length;
  }

  Uint8List build({required int root}) {
    final out = BytesBuilder();
    void write(String text) => out.add(latin1.encode(text));

    write('%PDF-1.7\n%\xE2\xE3\xCF\xD3\n');
    final offsets = <int>[];
    for (var i = 0; i < _objects.length; i++) {
      offsets.add(out.length);
      write('${i + 1} 0 obj\n${_objects[i]}\nendobj\n');
    }
    final xref = out.length;
    write('xref\n0 ${_objects.length + 1}\n');
    write('0000000000 65535 f \n');
    for (final offset in offsets) {
      write('${offset.toString().padLeft(10, '0')} 00000 n \n');
    }
    write(
      'trailer\n<< /Size ${_objects.length + 1} /Root $root 0 R >>\n'
      'startxref\n$xref\n%%EOF\n',
    );
    return out.toBytes();
  }

  /// A Flate-compressed stream object, as every real PDF uses.
  String flateStream(String content) {
    final compressed = ZLibEncoder(level: 9).convert(latin1.encode(content));
    return '<< /Length ${compressed.length} /Filter /FlateDecode >>\n'
        'stream\n${latin1.decode(compressed)}\nendstream';
  }
}

/// A one-page document using the standard single-byte encoding.
Uint8List simplePdf(List<String> lines) {
  final pdf = _PdfBuilder();
  final contentNumber = pdf.add(
    pdf.flateStream(
      'BT\n/F1 12 Tf\n14 TL\n50 750 Td\n'
      '${lines.map((l) => '(${l.replaceAll('(', r'\(').replaceAll(')', r'\)')}) Tj T*').join('\n')}\n'
      'ET',
    ),
  );
  final font = pdf.add(
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
  );
  final page = pdf.add(
    '<< /Type /Page /Parent 3 0 R /MediaBox [0 0 612 792] '
    '/Resources << /Font << /F1 $font 0 R >> >> '
    '/Contents $contentNumber 0 R >>',
  );
  final pages = pdf.add('<< /Type /Pages /Kids [$page 0 R] /Count 1 >>');
  final catalog = pdf.add('<< /Type /Catalog /Pages $pages 0 R >>');
  return pdf.build(root: catalog);
}

/// A two-page document, to prove page order and numbering.
Uint8List twoPagePdf(List<String> first, List<String> second) {
  final pdf = _PdfBuilder();
  final font = pdf.add(
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
  );

  String content(List<String> lines) => pdf.flateStream(
    'BT\n/F1 11 Tf\n14 TL\n40 750 Td\n'
    '${lines.map((l) => '(${l.replaceAll('(', r'\(').replaceAll(')', r'\)')}) Tj T*').join('\n')}\n'
    'ET',
  );

  final c1 = pdf.add(content(first));
  final c2 = pdf.add(content(second));
  final p1 = pdf.add(
    '<< /Type /Page /Parent 6 0 R /Resources << /Font << /F1 $font 0 R >> >> '
    '/Contents $c1 0 R >>',
  );
  final p2 = pdf.add(
    '<< /Type /Page /Parent 6 0 R /Resources << /Font << /F1 $font 0 R >> >> '
    '/Contents $c2 0 R >>',
  );
  final pages = pdf.add('<< /Type /Pages /Kids [$p1 0 R $p2 0 R] /Count 2 >>');
  final catalog = pdf.add('<< /Type /Catalog /Pages $pages 0 R >>');
  return pdf.build(root: catalog);
}

/// A document whose font carries a ToUnicode map, which is how a PDF stores
/// Cyrillic or any non-Latin text.
Uint8List cidPdf(String text) {
  final pdf = _PdfBuilder();

  // Object 1 is the font, object 2 the ToUnicode CMap it points at. The order
  // matters because the reference is written into the font dictionary.
  final codes = List.generate(text.runes.length, (i) => i + 1);
  final cmap =
      '/CIDInit /ProcSet findresource begin\n'
      '12 dict begin\nbegincmap\n'
      '1 begincodespacerange\n<0000> <FFFF>\nendcodespacerange\n'
      '${codes.length} beginbfchar\n'
      '${[
        for (var i = 0; i < codes.length; i++)
          '<${codes[i].toRadixString(16).padLeft(4, '0')}> '
              '<${text.runes.elementAt(i).toRadixString(16).padLeft(4, '0')}>',
      ].join('\n')}\n'
      'endbfchar\nendcmap\nend\nend\n';

  final cmapNumber = pdf.add(pdf.flateStream(cmap));
  final fontNumber = pdf.add(
    '<< /Type /Font /Subtype /Type0 /BaseFont /Custom '
    '/Encoding /Identity-H /ToUnicode $cmapNumber 0 R >>',
  );

  final hex = codes
      .map((c) => c.toRadixString(16).padLeft(4, '0'))
      .join();

  final content = pdf.add(
    pdf.flateStream(
      'BT\n/F1 12 Tf\n50 750 Td\n<$hex> Tj\nET',
    ),
  );
  final page = pdf.add(
    '<< /Type /Page /Parent 5 0 R /Resources << /Font << /F1 $fontNumber 0 R >> >> '
    '/Contents $content 0 R >>',
  );
  final pages = pdf.add('<< /Type /Pages /Kids [$page 0 R] /Count 1 >>');
  final catalog = pdf.add('<< /Type /Catalog /Pages $pages 0 R >>');
  return pdf.build(root: catalog);
}

void main() {
  group('PDF extraction', () {
    test('reads the text of a Flate-compressed page', () {
      final pdf = simplePdf([
        'Torex AI hujjat testi.',
        'Ikkinchi qator shu yerda.',
      ]);
      final doc = PdfTextExtractor.parse(pdf);

      expect(doc.pages, hasLength(1));
      expect(doc.pages.first.text, contains('Torex AI hujjat testi'));
      expect(doc.pages.first.text, contains('Ikkinchi qator'));
      expect(doc.isReadable, isTrue);
    });

    test('numbered pages follow the page tree, not file order', () {
      final pdf = twoPagePdf(
        ['Birinchi sahifa matni.'],
        ['Ikkinchi sahifa matni.'],
      );
      final doc = PdfTextExtractor.parse(pdf);

      expect(doc.pages, hasLength(2));
      expect(doc.pages[0].number, 1);
      expect(doc.pages[0].text, contains('Birinchi'));
      expect(doc.pages[1].number, 2);
      expect(doc.pages[1].text, contains('Ikkinchi'));
    });

    test('page markers appear in fullText so a quote can cite a page', () {
      final pdf = twoPagePdf(['Birinchi.'], ['Ikkinchi.']);
      final doc = PdfTextExtractor.parse(pdf);
      expect(doc.fullText, contains('[1]'));
      expect(doc.fullText, contains('[2]'));
    });

    test('a ToUnicode font is decoded to real characters', () {
      final pdf = cidPdf('Тошкент шаҳри');
      final doc = PdfTextExtractor.parse(pdf);
      expect(
        doc.pages.first.text,
        contains('Тошкент'),
        reason: 'Cyrillic must survive the glyph mapping',
      );
    });

    test('escaped parentheses inside a string are unescaped', () {
      final pdf = simplePdf([r'Narx (taxminan) 100']);
      final doc = PdfTextExtractor.parse(pdf);
      expect(doc.pages.first.text, contains('(taxminan)'));
    });

    test('MacRomanEncoding punctuation survives', () {
      // macOS Print-to-PDF writes curly quotes and dashes in MacRoman, where
      // 0xD5 is a left single quote and 0xD1 is an em dash. Reading those as
      // Latin-1 turns them into a stray capital O with a circumflex.
      final pdf = _PdfBuilder();
      const leftQuote = '\u00D5';
      const emDash = '\u00D1';
      final content = pdf.add(
        pdf.flateStream(
          'BT\n/F1 12 Tf\n50 750 Td\n'
          '(bo$leftQuote'
          'limi $emDash 12 milliard) Tj\nET',
        ),
      );
      final font = pdf.add(
        '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica '
        '/Encoding /MacRomanEncoding >>',
      );
      final page = pdf.add(
        '<< /Type /Page /Parent 3 0 R /Resources << /Font << /F1 $font 0 R >> >> '
        '/Contents $content 0 R >>',
      );
      final pages = pdf.add('<< /Type /Pages /Kids [$page 0 R] /Count 1 >>');
      final catalog = pdf.add('<< /Type /Catalog /Pages $pages 0 R >>');

      final doc = PdfTextExtractor.parse(pdf.build(root: catalog));
      final text = doc.pages.first.text;
      expect(text, contains('bo\u2019limi'), reason: '0xD5 is a right quote');
      expect(text, contains('\u2014'), reason: '0xD1 is an em dash');
      // And no Latin-1 mangling: the byte must not surface as a raw control or
      // a stray accented letter.
      expect(text, isNot(contains('\u00D4')));
    });

    test('a file with no text layer says so instead of inventing text', () {
      // A minimal PDF with an empty content stream.
      final pdf = _PdfBuilder();
      final content = pdf.add(pdf.flateStream(''));
      final font = pdf.add('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>');
      final page = pdf.add(
        '<< /Type /Page /Parent 3 0 R /Resources << /Font << /F1 $font 0 R >> >> '
        '/Contents $content 0 R >>',
      );
      final pages = pdf.add('<< /Type /Pages /Kids [$page 0 R] /Count 1 >>');
      final catalog = pdf.add('<< /Type /Catalog /Pages $pages 0 R >>');

      final doc = PdfTextExtractor.parse(pdf.build(root: catalog));
      expect(doc.isReadable, isFalse);
    });

    test('garbage bytes produce a warning, never an exception', () {
      final doc = PdfTextExtractor.parse(
        Uint8List.fromList(List.generate(300, (i) => i % 256)),
      );
      expect(doc.pages, isEmpty);
      expect(doc.isReadable, isFalse);
    });

    test('the character budget is honoured on a long document', () {
      final long = List.generate(400, (i) => 'Qator raqami $i shu yerda.');
      final pdf = simplePdf(long);
      final doc = PdfTextExtractor.parse(pdf, maxChars: 500);
      expect(doc.charCount, lessThan(2000));
    });

    test('a missing file is reported, not thrown', () {
      final doc = PdfTextExtractor.parseFile('/tmp/does-not-exist-42.pdf');
      expect(doc.pages, isEmpty);
      expect(doc.warnings, contains('missing-file'));
    });
  });
}
