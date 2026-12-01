import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/core/localization/l10n/app_localizations.dart';
import 'package:torex_ai/core/providers/app_providers.dart';
import 'package:torex_ai/core/theme/app_theme.dart';
import 'package:torex_ai/core/theme/palette.dart';
import 'package:torex_ai/core/theme/typography.dart';
import 'package:torex_ai/features/settings/domain/app_settings.dart';
import 'package:torex_ai/features/web_search/presentation/search_providers.dart';

import 'support/test_harness.dart';

/// The globe toggle is the only way to turn grounding on from a composer, so
/// three behaviours matter: it flips the flag, it returns the new state, and it
/// warns when there is nothing that can actually search.
void main() {
  Future<TestHarness> boot({
    bool enabled = false,
    String engine = 'tavily',
    Map<String, String>? bundledKeys,
  }) async {
    final harness = await TestHarness.create(
      settings: AppSettings(
        onboardingCompleted: true,
        webSearchEnabled: enabled,
        searchEngine: engine,
      ),
      seedChats: false,
    );
    if (bundledKeys != null) {
      harness.container
          .read(searchKeysProvider.notifier)
          .debugSeedBundled(bundledKeys);
    }
    return harness;
  }

  Widget host(TestHarness harness) {
    return UncontrolledProviderScope(
      container: harness.container,
      child: MaterialApp(
        locale: const Locale('uz'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: AppTheme.build(
          palette: Palette.light(AppAccent.saffron),
          text: AppTypography.textTheme(Palette.light(AppAccent.saffron), 1),
        ),
        home: const Scaffold(body: _ToggleProbe()),
      ),
    );
  }

  testWidgets('turning search on flips the setting', (tester) async {
    final harness = await boot(bundledKeys: const {'tavily': 'tvly-test'});
    addTearDown(harness.dispose);

    await tester.pumpWidget(host(harness));
    await tester.tap(find.text('toggle'));
    await tester.pumpAndSettle();

    expect(
      harness.container.read(appSettingsProvider).webSearchEnabled,
      isTrue,
    );
  });

  testWidgets('turning search off flips it back', (tester) async {
    final harness = await boot(
      enabled: true,
      bundledKeys: const {'tavily': 'tvly-test'},
    );
    addTearDown(harness.dispose);

    await tester.pumpWidget(host(harness));
    await tester.tap(find.text('toggle'));
    await tester.pumpAndSettle();

    expect(
      harness.container.read(appSettingsProvider).webSearchEnabled,
      isFalse,
    );
  });

  testWidgets('no working engine warns, but the preference still flips', (
    tester,
  ) async {
    // SearXNG is selected with no address, so search cannot actually run.
    final harness = await boot(engine: 'searxng');
    addTearDown(harness.dispose);

    await tester.pumpWidget(host(harness));
    await tester.tap(find.text('toggle'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Qidiruv xizmatiga kalit'), findsOneWidget);
    expect(
      harness.container.read(appSettingsProvider).webSearchEnabled,
      isTrue,
      reason: 'the warning is advisory; the setting still changed',
    );
  });
  group('availableEngines', () {
    Future<SearchKeysController> controller(Map<String, String>? key) async {
      final harness = await TestHarness.create(seedChats: false);
      addTearDown(harness.dispose);
      final keys = harness.container.read(searchKeysProvider.notifier);
      if (key != null) {
        for (final entry in key.entries) {
          await keys.save(entry.key, entry.value);
        }
      }
      return keys;
    }

    test('a keyed engine without a key is not available', () async {
      final keys = await controller(null);
      expect(keys.availableEngines('tavily'), isEmpty);
    });

    test('the configured engine with a key leads the list', () async {
      final keys = await controller(const {'brave': 'b'});
      final engines = keys.availableEngines('brave');
      expect(engines.map((e) => e.id), ['brave']);
    });

    test('every engine with a key joins the fallback chain', () async {
      final keys = await controller(const {'tavily': 't', 'brave': 'b'});
      final engines = keys.availableEngines('brave');
      expect(engines.first.id, 'brave', reason: 'preference comes first');
      expect(engines.map((e) => e.id), containsAll(['brave', 'tavily']));
    });

    test('SearXNG needs an address, not a key', () async {
      final keys = await controller(null);
      expect(
        keys.availableEngines('searxng'),
        isEmpty,
        reason: 'no address means it cannot search',
      );
      expect(
        keys.availableEngines('searxng', baseUrl: 'https://searx.example.com'),
        isNotEmpty,
      );
    });

    test('a blank address does not count as configured', () async {
      final keys = await controller(null);
      expect(keys.availableEngines('searxng', baseUrl: '   '), isEmpty);
    });
  });
}

/// Exercises the shared helper exactly as the composers call it.
class _ToggleProbe extends ConsumerWidget {
  const _ToggleProbe();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Center(
      child: TextButton(
        onPressed: () async {
          await toggleWebSearch(context, ref);
        },
        child: const Text('toggle'),
      ),
    );
  }
}
