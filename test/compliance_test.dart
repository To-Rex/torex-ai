import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:torex_ai/core/database/app_database.dart';
import 'package:torex_ai/core/providers/app_providers.dart';
import 'package:torex_ai/core/security/secure_key_store.dart';
import 'package:torex_ai/features/reports/data/report_repository.dart';
import 'package:torex_ai/features/settings/domain/app_settings.dart';

/// Store-compliance surface: reporting an answer, the AI disclaimer flag and the
/// demo key precedence rules.
void main() {
  group('answer reports', () {
    late AppDatabase db;
    late ReportRepository repo;
    late List<(String, String)> shared;

    setUp(() {
      db = AppDatabase.withExecutor(NativeDatabase.memory());
      shared = [];
      repo = ReportRepository(
        db,
        share: (text, subject) async => shared.add((text, subject)),
      );
    });

    tearDown(() async {
      await db.close();
    });

    test('stores a report with a bounded excerpt', () async {
      final long = 'x' * 2000;
      final report = await repo.save(
        chatId: 'c1',
        messageId: 'm1',
        reason: ReportReason.harmful,
        answer: long,
        note: 'juda xavfli',
        modelId: 'gpt-4o',
        providerId: 'openai',
      );

      expect(report.reason, ReportReason.harmful);
      expect(report.note, 'juda xavfli');
      expect(
        report.excerpt.length,
        lessThanOrEqualTo(ReportRepository.excerptLength + 1),
      );
      expect(report.excerpt.endsWith('…'), isTrue);

      final stored = await repo.all();
      expect(stored, hasLength(1));
      expect(stored.single.id, report.id);
      expect(stored.single.reason, ReportReason.harmful);
    });

    test('the excerpt never contains the whole conversation', () async {
      await repo.save(
        chatId: 'c1',
        messageId: 'm1',
        reason: ReportReason.incorrect,
        answer: 'Qisqa javob',
      );
      final stored = (await repo.all()).single;
      expect(stored.excerpt, 'Qisqa javob');
    });

    test('submitting shares a readable report addressed to support', () async {
      final report = await repo.save(
        chatId: 'c1',
        messageId: 'm1',
        reason: ReportReason.sexual,
        answer: 'nomaqbul matn',
        note: 'izoh',
      );

      await repo.submit(report, chatTitle: 'Mening suhbatim');

      expect(shared, hasLength(1));
      final (text, subject) = shared.single;
      expect(subject, contains('sexual'));
      expect(text, contains('Torex AI — answer report'));
      expect(text, contains(report.id));
      expect(text, contains('Mening suhbatim'));
      expect(text, contains('sexual'));
      expect(text, contains('izoh'));
      expect(text, contains('nomaqbul matn'));
    });

    test('reports are listed newest first and can be deleted', () async {
      final base = DateTime(2026, 5, 12, 10);
      final first = await repo.save(
        chatId: 'c1',
        messageId: 'm1',
        reason: ReportReason.other,
        answer: 'a',
        createdAt: base,
      );
      await repo.save(
        chatId: 'c1',
        messageId: 'm2',
        reason: ReportReason.violence,
        answer: 'b',
        createdAt: base.add(const Duration(minutes: 1)),
      );

      final listed = await repo.all();
      expect(listed.first.reason, ReportReason.violence);

      await repo.delete(first.id);
      expect(await repo.all(), hasLength(1));
    });

    test('export includes the support address', () async {
      await repo.save(
        chatId: 'c1',
        messageId: 'm1',
        reason: ReportReason.hate,
        answer: 'x',
      );
      final json = repo.exportJson(await repo.all());
      expect(json, contains(ReportRepository.supportEmail));
      expect(json, contains('"reason": "hate"'));
    });

    test('the iOS and Android mailboxes are real addresses', () {
      expect(ReportRepository.supportEmail, 'torex.amaki@icloud.com');
      expect(ReportRepository.androidSupportEmail, 'torex.amaki@gmail.com');
      expect(ReportRepository.supportEmail, contains('@'));
      expect(ReportRepository.androidSupportEmail, contains('@'));
    });

    test('every reason maps to a stable wire value', () {
      for (final reason in ReportReason.values) {
        expect(ReportReason.fromWire(reason.wire), reason);
        expect(reason.labelKey, startsWith('reportReason'));
      }
      expect(ReportReason.fromWire('nonsense'), ReportReason.other);
    });
  });

  group('demo key precedence', () {
    test('a user key always wins over the bundled demo key', () async {
      final keyStore = _FakeKeyStore({'deploy': 'sk-user'});
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(
            AppDatabase.withExecutor(NativeDatabase.memory()),
          ),
          secureKeyStoreProvider.overrideWithValue(keyStore),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(providerKeysProvider.notifier);
      // Simulate a loaded demo key next to a user key.
      container.read(providerKeysProvider.notifier).debugSeed({
        'deploy': 'sk-user',
        '__demo_deploy__': 'demo-key',
      });

      expect(controller.userKeyFor('deploy'), 'sk-user');
      expect(controller.keyFor('deploy'), 'sk-user');
      expect(controller.isUsingDemoKey('deploy'), isFalse);
      expect(controller.hasKey('deploy'), isTrue);
    });

    test('the demo key is used when the user has none', () async {
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(
            AppDatabase.withExecutor(NativeDatabase.memory()),
          ),
          secureKeyStoreProvider.overrideWithValue(_FakeKeyStore({})),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(providerKeysProvider.notifier)
        ..debugSeed({'__demo_deploy__': 'demo-key'});

      expect(controller.keyFor('deploy'), 'demo-key');
      expect(controller.isUsingDemoKey('deploy'), isTrue);
      expect(controller.hasKey('deploy'), isTrue);
      // Other providers are untouched by the demo key.
      expect(controller.keyFor('openai'), isNull);
      expect(controller.hasKey('openai'), isFalse);
    });

    test('without any key the provider reports as unconfigured', () {
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(
            AppDatabase.withExecutor(NativeDatabase.memory()),
          ),
          secureKeyStoreProvider.overrideWithValue(_FakeKeyStore({})),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(providerKeysProvider.notifier);
      expect(controller.hasKey('deploy'), isFalse);
      expect(controller.keyFor('deploy'), isNull);
      expect(controller.hasDemoKey, isFalse);
    });
  });

  group('compliance settings', () {
    test('the AI notice starts unseen and round-trips', () {
      const fresh = AppSettings();
      expect(fresh.aiNoticeSeen, isFalse);

      final seen = fresh.copyWith(aiNoticeSeen: true);
      expect(seen.aiNoticeSeen, isTrue);

      final restored = AppSettings.fromMap(seen.toMap());
      expect(restored.aiNoticeSeen, isTrue);
    });

    test('a missing value defaults to unseen', () {
      final restored = AppSettings.fromMap({'language': 'uz'});
      expect(restored.aiNoticeSeen, isFalse);
    });
  });
}

/// Minimal key store so the demo-key logic can be exercised without the
/// platform channel.
class _FakeKeyStore implements SecureKeyStore {
  _FakeKeyStore(this._values);

  final Map<String, String> _values;

  @override
  Future<String?> read(String providerId) async => _values[providerId];

  @override
  Future<void> write(String providerId, String apiKey) async {
    _values[providerId] = apiKey;
  }

  @override
  Future<void> delete(String providerId) async {
    _values.remove(providerId);
  }

  @override
  Future<Map<String, String>> readAll(Iterable<String> providerIds) async {
    return {
      for (final id in providerIds)
        if (_values.containsKey(id)) id: _values[id]!,
    };
  }

  @override
  Future<void> deleteAll() async => _values.clear();
}
