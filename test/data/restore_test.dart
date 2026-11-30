import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/core/database/app_database.dart';
import 'package:torex_ai/core/database/database_epoch.dart';
import 'package:torex_ai/core/providers/app_providers.dart';
import 'package:torex_ai/features/chat/data/chat_repository.dart';
import 'package:torex_ai/features/chat/domain/chat_models.dart';
import 'package:torex_ai/features/chat/presentation/chat_providers.dart';

/// A restore swaps the SQLite file under the app. These tests prove that every
/// provider reconnects and that queries issued around the swap never hang.
void main() {
  late Directory dir;
  late File dbFile;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('torex_restore_');
    dbFile = File('${dir.path}/torex_ai.sqlite');
  });

  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  /// A container whose database points at [dbFile], as production does.
  ProviderContainer containerFor(File file) {
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWith((ref) {
          final epoch = ref.watch(databaseEpochProvider);
          // A fresh connection per epoch, mirroring createDatabase().
          final db = AppDatabase.withExecutor(NativeDatabase(file));
          ref.onDispose(() {
            db.close().catchError((Object _) {});
          });
          // Keep the epoch in the closure so replacing it rebuilds.
          assert(epoch >= 0);
          return db;
        }),
      ],
    );
    return container;
  }

  Future<int> seedChat(ProviderContainer container, String id) async {
    final repo = container.read(chatRepositoryProvider);
    final now = DateTime.now();
    await repo.create(
      Chat(
        id: id,
        title: id,
        providerId: 'openai',
        modelId: 'gpt-4o',
        systemPrompt: '',
        pinned: false,
        archived: false,
        createdAt: now,
        updatedAt: now,
        lastMessageAt: now,
      ),
    );
    return (await repo.watchSummaries().first).length;
  }

  group('database epoch', () {
    test('bumping the epoch hands out a new database instance', () {
      final container = containerFor(dbFile);
      addTearDown(container.dispose);

      final first = container.read(databaseProvider);
      expect(container.read(databaseEpochProvider), 0);

      container.read(databaseEpochProvider.notifier).bump();
      final second = container.read(databaseProvider);

      expect(container.read(databaseEpochProvider), 1);
      expect(identical(first, second), isFalse);
    });

    test('dependent providers rebuild after a bump', () async {
      final container = containerFor(dbFile);
      addTearDown(container.dispose);

      final repoBefore = container.read(chatRepositoryProvider);
      await seedChat(container, 'c1');
      expect((await repoBefore.watchSummaries().first), hasLength(1));

      container.read(databaseEpochProvider.notifier).bump();

      final repoAfter = container.read(chatRepositoryProvider);
      expect(identical(repoBefore, repoAfter), isFalse);
      // The rebuilt repository still talks to the same file.
      expect(await repoAfter.watchSummaries().first, hasLength(1));
    });

    test('a stream keeps emitting after the epoch changes', () async {
      final container = containerFor(dbFile);
      addTearDown(container.dispose);

      container.listen(chatSummariesProvider, (_, _) {});
      await seedChat(container, 'c1');
      await Future<void>.delayed(const Duration(milliseconds: 50));

      container.read(databaseEpochProvider.notifier).bump();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // A second chat written after the bump must reach the live stream.
      await seedChat(container, 'c2');
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final chats = container.read(chatSummariesProvider).value ?? const [];
      expect(chats.map((c) => c.id), containsAll(['c1', 'c2']));
    });
  });

  group('restore safety', () {
    test('closing for restore completes the closing signal', () async {
      final db = AppDatabase.withExecutor(NativeDatabase(dbFile));
      var fired = false;
      unawaited(db.closing.then((_) => fired = true));

      await db.closeForRestore();
      await Future<void>.delayed(Duration.zero);

      expect(fired, isTrue);
    });

    test('the closing signal resolves even when nothing was open', () async {
      final db = AppDatabase.withExecutor(NativeDatabase(dbFile));
      await expectLater(
        db.closeForRestore().timeout(const Duration(seconds: 2)),
        completes,
      );
      await expectLater(
        db.closing.timeout(const Duration(seconds: 2)),
        completes,
      );
    });

    test('a pending query does not hang across a restore', () async {
      final db = AppDatabase.withExecutor(NativeDatabase(dbFile));
      await db.customStatement('PRAGMA foreign_keys = ON');

      // Start work, then close underneath it.
      final pending = db.customSelect('SELECT 1').get();
      unawaited(pending.then((_) {}, onError: (Object _) {}));
      await db.closeForRestore();

      // Either it finished or it failed fast; it must not hang.
      await expectLater(
        pending.timeout(const Duration(seconds: 3)).then((_) {}).catchError(
          (Object _) {},
        ),
        completes,
      );
    });

    test('the restored file is what a fresh connection reads', () async {
      // Seed a source database, close it, then copy it as a "backup".
      final source = AppDatabase.withExecutor(NativeDatabase(dbFile));
      final repo = ChatRepository(source);
      final now = DateTime.now();
      await repo.create(
        Chat(
          id: 'restored',
          title: 'Tiklangan suhbat',
          providerId: 'openai',
          modelId: 'gpt-4o',
          systemPrompt: '',
          pinned: false,
          archived: false,
          createdAt: now,
          updatedAt: now,
          lastMessageAt: now,
        ),
      );
      await source.closeForRestore();
      final backup = Uint8List.fromList(dbFile.readAsBytesSync());

      // Wipe the live file, then write the backup back.
      dbFile.writeAsBytesSync(utf8.encode(''), flush: true);
      dbFile.writeAsBytesSync(backup, flush: true);

      final reopened = AppDatabase.withExecutor(NativeDatabase(dbFile));
      addTearDown(reopened.close);
      final chats = await reopened.watchChats(includeArchived: true).first;
      expect(chats.map((c) => c.id), ['restored']);
      expect(chats.single.title, 'Tiklangan suhbat');
    });
  });
}
