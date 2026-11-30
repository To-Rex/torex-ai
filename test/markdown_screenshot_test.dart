@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:torex_ai/core/localization/l10n/app_localizations.dart';
import 'package:torex_ai/core/theme/app_theme.dart';
import 'package:torex_ai/core/theme/palette.dart';
import 'package:torex_ai/core/theme/typography.dart';
import 'package:torex_ai/core/ui/markdown_view.dart';
import 'support/golden_harness.dart';



/// Renders markdown in both palettes to guard typography, tables, quotes and
/// syntax highlighting against regressions.
void main() {
  setUpAll(() async => loadAppFonts());

  const sample = '''
## Natijalar

Bu **qalin**, bu *kursiv*, bu esa `inline kod`.

1. Birinchi qadam
2. Ikkinchi qadam
   - ichki ro‘yxat
   - yana biri

> Iqtibos bloki — muhim fikr shu yerda.

| Qurilma | Narx | Holat |
| --- | --- | --- |
| iPhone 15 | 999 USD | Mavjud |
| Pixel 9 | 799 USD | Mavjud |

```dart
Future<void> main() async {
  final container = ProviderContainer();
  await container.read(bootstrapProvider.future);
  runApp(UncontrolledProviderScope(container: container, child: App()));
}
```

Havola: [flutter.dev](https://flutter.dev)

---

Yakuniy xat.
''';

  Widget wrap(Palette palette) {
    return MaterialApp(
      locale: const Locale('uz'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: AppTheme.build(
        palette: palette,
        text: AppTypography.textTheme(palette, 1),
      ),
      home: const Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(20),
            child: MarkdownView(data: sample),
          ),
        ),
      ),
    );
  }

  testWidgets('markdown renders in the light palette', (tester) async {
    usePhoneSurface(tester);
    await tester.pumpWidget(wrap(Palette.light(AppAccent.saffron)));
    await tester.pumpAndSettle();
    expect(find.text('Natijalar'), findsOneWidget);
    expect(find.text('Iqtibos bloki — muhim fikr shu yerda.'), findsOneWidget);
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('screenshots/markdown_light.png'),
    );
  });

  testWidgets('markdown renders in the dark palette', (tester) async {
    usePhoneSurface(tester);
    await tester.pumpWidget(wrap(Palette.dark(AppAccent.indigo)));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('screenshots/markdown_dark.png'),
    );
  });
}
