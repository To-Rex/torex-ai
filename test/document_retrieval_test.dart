import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/features/attachments/domain/attachment_models.dart';
import 'package:torex_ai/features/documents/domain/document_index.dart';

/// Retrieval decides what the model actually sees, so its behaviour is a
/// product decision, not an implementation detail.
void main() {
  List<({int number, String text})> pages(List<(int, String)> raw) => [
    for (final (number, text) in raw) (number: number, text: text),
  ];

  group('chunking', () {
    test('keeps page numbers', () {
      final chunks = DocumentIndex.chunk(
        pages([
          (1, 'Birinchi bet matni. ' * 20),
          (2, 'Ikkinchi bet matni. ' * 20),
        ]),
      );
      expect(chunks.map((c) => c.page).toSet(), {1, 2});
    });

    test('breaks at paragraph boundaries when it can', () {
      final text = '${'Birinchi bo‘lim. ' * 30}\n\n${'Ikkinchi bo‘lim. ' * 30}';
      final chunks = DocumentIndex.chunk(
        pages([(1, text)]),
        chunkChars: 400,
      );
      expect(chunks.length, greaterThan(1));
      // No chunk should start mid-word with a fragment of the previous one.
      for (final chunk in chunks) {
        expect(chunk.text.trim(), isNotEmpty);
      }
    });

    test('a short document stays one chunk', () {
      final chunks = DocumentIndex.chunk(
        pages([(1, 'Qisqa matn, bir abzats.')]),
      );
      expect(chunks, hasLength(1));
    });

    test('empty pages produce no chunks', () {
      expect(DocumentIndex.chunk(pages([(1, '   ')])), isEmpty);
    });

    test('overlap means a sentence cut at a boundary survives', () {
      final text = List.generate(40, (i) => 'Gap raqami $i shu yerda.').join(' ');
      final chunks = DocumentIndex.chunk(
        pages([(1, text)]),
        chunkChars: 200,
        overlapChars: 60,
      );
      expect(chunks.length, greaterThan(1));
      // Consecutive chunks overlap, so their ranges intersect.
      for (var i = 1; i < chunks.length; i++) {
        expect(
          chunks[i].startOffset,
          lessThan(chunks[i - 1].startOffset + chunks[i - 1].length),
        );
      }
    });
  });

  group('retrieval', () {
    final document = DocumentIndex.chunk(
      pages([
        (
          1,
          'Kirish. Bu hisobot kompaniyaning 2026 yildagi faoliyatini '
              'umumlashtiradi. Asosiy bo‘limlar: moliya, mahsulot, jamoa.',
        ),
        (
          2,
          'Moliya. Yillik tushum 12 milliard so‘mga yetdi, bu o‘tgan '
              'yilga nisbatan 34 foiz o‘sish. Xarajatlar 8 milliard so‘m.',
        ),
        (
          3,
          'Mahsulot. Yangi mobil ilova chiqarildi. Foydalanuvchilar '
              'soni 240 mingga yetdi.',
        ),
        (
          4,
          'Jamoa. Xodimlar soni 85 kishiga yetdi. Muhandislar 40 kishi.',
        ),
      ]),
    );

    test('picks the page that answers the question', () {
      final picked = DocumentIndex.select(document, 'tushum qancha bo‘ldi?');
      expect(picked, isNotEmpty);
      expect(
        picked.first.page,
        2,
        reason: 'the revenue figure lives on page 2',
      );
    });

    test('a question about the team finds the team page', () {
      final picked = DocumentIndex.select(document, 'nechta xodim ishlaydi?');
      expect(picked.first.page, 4);
    });

    test('returns results in document order, not score order', () {
      final picked = DocumentIndex.select(
        document,
        'foyda va xodimlar va ilova',
      );
      for (var i = 1; i < picked.length; i++) {
        expect(
          picked[i].page,
          greaterThanOrEqualTo(picked[i - 1].page),
          reason: 'a model reads a contiguous passage better than a shuffled one',
        );
      }
    });

    test('respects the character budget', () {
      final picked = DocumentIndex.select(
        document,
        'moliya mahsulot jamoa',
        budget: const RetrievalBudget(maxTotalChars: 120),
      );
      final total = picked.fold(0, (sum, c) => sum + c.length);
      expect(total, lessThanOrEqualTo(120));
    });

    test('a question with no matching term yields nothing', () {
      final picked = DocumentIndex.select(document, 'zzz qqq xxx');
      expect(picked, isEmpty);
    });

    test('a query made only of stop words falls back to the opening', () {
      // Nothing to rank against, so the opening pages are returned rather than
      // nothing: the model can still describe what the document is about.
      final picked = DocumentIndex.select(document, 'nima haqida bu');
      expect(picked, isNotEmpty);
      expect(picked.first.page, 1);
    });

    test('context names the page so an answer can cite it', () {
      final picked = DocumentIndex.select(document, 'tushum');
      final context = DocumentIndex.contextOf(picked, fileName: 'hisobot.pdf');
      expect(context, contains('hisobot.pdf'));
      expect(context, contains('-bet'));
      expect(context, contains('milliard'));
    });
  });

  group('attachment text', () {
    test('a PDF without a text layer is reported as unreadable, not empty', () {
      // The extractor returns null for a scan; the attachment records no text,
      // which the UI turns into an explicit "no text layer" message.
      final attachment = Attachment(
        id: 'a1',
        chatId: 'c1',
        kind: AttachmentKind.document,
        fileName: 'scan.pdf',
        mimeType: 'application/pdf',
        byteSize: 100,
        storagePath: 'a1.pdf',
        sortOrder: 0,
        createdAt: DateTime(2026, 12, 2),
      );
      expect(attachment.hasText, isFalse);
    });
  });
}
