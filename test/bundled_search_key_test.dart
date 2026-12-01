import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/core/database/app_database.dart';
import 'package:torex_ai/core/providers/app_providers.dart';
import 'package:torex_ai/features/web_search/presentation/search_providers.dart';

import 'support/test_harness.dart';

/// A build can ship a Tavily key so search works without setup; the user's own
/// key must always win over it.
void main() {
  test('the bundled key is used when the user has none', () {
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(
          AppDatabase.withExecutor(NativeDatabase.memory()),
        ),
        secureKeyStoreProvider.overrideWithValue(InMemoryKeyStore()),
      ],
    );
    addTearDown(container.dispose);

    final controller = container.read(searchKeysProvider.notifier)
      ..debugSeedBundled({'tavily': 'tvly-bundled'});

    expect(controller.keyFor('tavily'), 'tvly-bundled');
    expect(controller.hasKey('tavily'), isTrue);
    expect(controller.isUsingBundledKey('tavily'), isTrue);
    // Other engines are untouched.
    expect(controller.keyFor('brave'), isNull);
  });

  test('a user key overrides the bundled one', () async {
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(
          AppDatabase.withExecutor(NativeDatabase.memory()),
        ),
        secureKeyStoreProvider.overrideWithValue(InMemoryKeyStore()),
      ],
    );
    addTearDown(container.dispose);

    final controller = container.read(searchKeysProvider.notifier)
      ..debugSeedBundled({'tavily': 'tvly-bundled'});

    await controller.save('tavily', 'tvly-mine');

    expect(controller.keyFor('tavily'), 'tvly-mine');
    expect(controller.isUsingBundledKey('tavily'), isFalse);
  });

  test('removing the user key falls back to the bundled one', () async {
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(
          AppDatabase.withExecutor(NativeDatabase.memory()),
        ),
        secureKeyStoreProvider.overrideWithValue(InMemoryKeyStore()),
      ],
    );
    addTearDown(container.dispose);

    final controller = container.read(searchKeysProvider.notifier)
      ..debugSeedBundled({'tavily': 'tvly-bundled'});
    await controller.save('tavily', 'tvly-mine');
    await controller.remove('tavily');

    expect(controller.keyFor('tavily'), 'tvly-bundled');
    expect(controller.isUsingBundledKey('tavily'), isTrue);
  });
}
