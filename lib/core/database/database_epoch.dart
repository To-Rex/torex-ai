import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';

/// Bumped every time the SQLite file is replaced underneath the app.
///
/// Every repository provider watches this through [createDatabase].
/// Incrementing it tears the old `AppDatabase` down and builds a new one, so
/// all `StreamProvider`s re-subscribe against the restored file without the
/// user restarting anything.
final databaseEpochProvider = NotifierProvider<DatabaseEpoch, int>(
  DatabaseEpoch.new,
);

class DatabaseEpoch extends Notifier<int> {
  @override
  int build() => 0;

  /// Invalidates every provider that depends on the database.
  void bump() => state = state + 1;
}

/// Builds the database for the current [databaseEpochProvider] generation.
///
/// Replacing the file on disk invalidates the open handle, so a new instance is
/// created for the new epoch. The previous one is closed first: its queries are
/// cancelled, which is what makes an in-flight restore safe instead of hanging.
AppDatabase createDatabase(Ref ref) {
  // Watching (not reading) is what forces dependent providers to rebuild.
  ref.watch(databaseEpochProvider);

  final db = AppDatabase();
  ref.onDispose(() {
    // Ignore errors: the handle may already be closed by a restore.
    db.close().catchError((Object _) {});
  });
  return db;
}
