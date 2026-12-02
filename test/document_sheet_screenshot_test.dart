@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/features/attachments/domain/attachment_models.dart';
import 'package:torex_ai/features/documents/presentation/document_sheet.dart';

import 'support/golden_harness.dart';
import 'support/test_harness.dart';

/// The document sheet is where a reader checks that the app actually read their
/// PDF. It is worth its own screenshot: the page badges, the "ask about this
/// page" affordance and the unreadable state are all product decisions.
void main() {
  setUpAll(() async => loadAppFonts());

  Attachment pdfWith(String text) => Attachment(
    id: 'a1',
    chatId: 'c1',
    kind: AttachmentKind.document,
    fileName: '2026-hisobot.pdf',
    mimeType: 'application/pdf',
    byteSize: 84000,
    storagePath: 'a1.pdf',
    sortOrder: 0,
    createdAt: DateTime(2026, 12, 2),
    extractedText: text,
  );

  const readable = '''
[1] Kirish. Bu hisobot kompaniyaning 2026 yildagi faoliyatini umumlashtiradi. Asosiy bo‘limlar: moliya, mahsulot va jamoa. Hujjat boshqaruv kengashi uchun tayyorlangan.
[2] Moliya. Yillik tushum 12 milliard so‘mga yetdi, bu o‘tgan yilga nisbatan 34 foiz o‘sish. Xarajatlar 8 milliard so‘mni tashkil etdi. Sof foyda 4 milliard so‘m.
[3] Mahsulot. Yangi mobil ilova chiqarildi. Foydalanuvchilar soni 240 mingga yetdi, oylik faol foydalanuvchilar 96 ming.
''';

  testWidgets('screenshot: document sheet with pages', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: false);
    addTearDown(harness.dispose);

    await tester.pumpWidget(
      harness.app(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => DocumentSheet.show(
                  context,
                  attachment: pdfWith(readable),
                  onAskAboutPage: (_) {},
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('2026-hisobot.pdf'), findsOneWidget);
    expect(find.textContaining('3 bet'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('screenshots/document_sheet.png'),
    );
  });

  testWidgets('screenshot: document sheet for a scan', (tester) async {
    usePhoneSurface(tester);
    final harness = await TestHarness.create(seedChats: false);
    addTearDown(harness.dispose);

    await tester.pumpWidget(
      harness.app(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => DocumentSheet.show(
                  context,
                  attachment: pdfWith(''),
                  onAskAboutPage: (_) {},
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // An unreadable document must say so instead of showing an empty list.
    expect(find.textContaining('o‘qib bo‘lmadi'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('screenshots/document_sheet_scan.png'),
    );
  });
}
