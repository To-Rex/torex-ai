import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:drift/drift.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/database/app_database.dart';
import '../../settings/data/settings_repository.dart';

class ImportResult {
  const ImportResult({required this.chats, required this.messages});

  final int chats;
  final int messages;

  bool get isEmpty => chats == 0;
}

enum BackupFormat { json, zip }

/// Moves a workspace in and out of the device.
///
/// JSON stays human readable and matches the original export format; the zip is
/// the complete snapshot including projects, prompts, settings, attachments and
/// the raw SQLite file so a restore is byte-faithful.
class WorkspaceTransfer {
  WorkspaceTransfer(this._db);

  final AppDatabase _db;

  // ---------------------------------------------------------------------
  // JSON
  // ---------------------------------------------------------------------

  Future<String?> exportJson() async {
    final chats = await _db.watchChats(includeArchived: true).first;
    if (chats.isEmpty) return null;

    final payload = <Map<String, dynamic>>[];
    for (final chat in chats) {
      final messages = await _db.getMessages(chat.id);
      payload.add({
        'id': chat.id,
        'title': chat.title,
        'providerId': chat.providerId,
        'modelId': chat.modelId,
        'systemPrompt': chat.systemPrompt,
        'projectId': chat.projectId,
        'pinned': chat.pinned,
        'archived': chat.archived,
        'createdAt': chat.createdAt.toIso8601String(),
        'updatedAt': chat.updatedAt.toIso8601String(),
        'messages': [
          for (final m in messages)
            {
              'role': m.role,
              'content': m.content,
              'modelId': m.modelId,
              'providerId': m.providerId,
              'reasoningContent': m.reasoningContent,
              'tokenCount': m.tokenCount,
              'createdAt': m.createdAt.toIso8601String(),
            },
        ],
      });
    }

    return const JsonEncoder.withIndent('  ').convert({
      'app': 'Torex AI',
      'format': 2,
      'exportedAt': DateTime.now().toIso8601String(),
      'chats': payload,
    });
  }

  /// Restores conversations from an export produced by this app.
  ///
  /// Existing rows are preserved: imported chats get a new id when the old one
  /// already exists, so importing the same backup twice never destroys work.
  Future<ImportResult> importJson(String raw) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw const ImportFailure(ImportError.invalid);
    }
    if (decoded is! Map<String, dynamic>) {
      throw const ImportFailure(ImportError.invalid);
    }

    final chats = decoded['chats'];
    if (chats is! List) throw const ImportFailure(ImportError.invalid);
    if (chats.isEmpty) return const ImportResult(chats: 0, messages: 0);

    var chatCount = 0;
    var messageCount = 0;
    final existing = (await _db.watchChats(includeArchived: true).first)
        .map((c) => c.id)
        .toSet();

    for (final entry in chats) {
      if (entry is! Map) continue;
      final rawId = entry['id']?.toString();
      if (rawId == null || rawId.isEmpty) continue;
      final id = existing.contains(rawId)
          ? 'import-${DateTime.now().microsecondsSinceEpoch}-$chatCount'
          : rawId;

      final createdAt =
          DateTime.tryParse(entry['createdAt']?.toString() ?? '') ??
          DateTime.now();
      final updatedAt =
          DateTime.tryParse(entry['updatedAt']?.toString() ?? '') ?? createdAt;

      await _db.upsertChat(
        ChatsCompanion.insert(
          id: id,
          title: Value(entry['title']?.toString() ?? ''),
          providerId: entry['providerId']?.toString() ?? 'openai',
          modelId: entry['modelId']?.toString() ?? '',
          systemPrompt: Value(entry['systemPrompt']?.toString() ?? ''),
          projectId: Value(entry['projectId']?.toString()),
          pinned: Value(entry['pinned'] == true),
          archived: Value(entry['archived'] == true),
          createdAt: Value(createdAt),
          updatedAt: Value(updatedAt),
          lastMessageAt: Value(updatedAt),
        ),
      );
      chatCount++;

      final messages = entry['messages'];
      if (messages is! List) continue;
      var index = 0;
      for (final m in messages) {
        if (m is! Map) continue;
        final role = m['role']?.toString() ?? 'user';
        final content = m['content']?.toString() ?? '';
        if (content.isEmpty && role == 'assistant') continue;
        final at =
            DateTime.tryParse(m['createdAt']?.toString() ?? '') ?? createdAt;
        await _db.insertMessage(
          MessagesCompanion.insert(
            id: 'imp-${DateTime.now().microsecondsSinceEpoch}-$index',
            chatId: id,
            role: role,
            content: Value(content),
            modelId: Value(m['modelId']?.toString()),
            providerId: Value(m['providerId']?.toString()),
            reasoningContent: Value(m['reasoningContent']?.toString()),
            tokenCount: Value((m['tokenCount'] as num?)?.toInt()),
            sortIndex: Value(index),
            createdAt: Value(at),
            updatedAt: Value(at),
          ),
        );
        index++;
        messageCount++;
      }
    }

    return ImportResult(chats: chatCount, messages: messageCount);
  }

  // ---------------------------------------------------------------------
  // ZIP
  // ---------------------------------------------------------------------

  /// Builds a complete snapshot: database, attachments, prompts and settings.
  Future<Uint8List?> exportZip() async {
    final archive = Archive();

    final support = await getApplicationSupportDirectory();
    final documents = await getApplicationDocumentsDirectory();
    final liveDb = File('${documents.path}/torex_ai.sqlite');

    // VACUUM INTO gives a consistent copy even while the app is writing.
    final snapshot = File('${support.path}/backup.sqlite');
    if (snapshot.existsSync()) snapshot.deleteSync();
    var captured = false;
    try {
      await _db.customStatement('VACUUM INTO ?', [snapshot.path]);
      captured = snapshot.existsSync();
    } on Object {
      captured = false;
    }

    if (captured) {
      archive.addFile(
        ArchiveFile(
          'database.sqlite',
          snapshot.lengthSync(),
          snapshot.readAsBytesSync(),
        ),
      );
      snapshot.deleteSync();
    } else if (liveDb.existsSync()) {
      // Fall back to the file itself when VACUUM is unavailable.
      archive.addFile(
        ArchiveFile(
          'database.sqlite',
          liveDb.lengthSync(),
          liveDb.readAsBytesSync(),
        ),
      );
    } else {
      return null;
    }

    // Attachments travel alongside so a restore keeps images and documents.
    final attachmentsDir = Directory('${support.path}/attachments');
    if (attachmentsDir.existsSync()) {
      for (final entity in attachmentsDir.listSync()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        archive.addFile(
          ArchiveFile('attachments/$name', entity.lengthSync(), entity.readAsBytesSync()),
        );
      }
    }

    final manifest = {
      'app': 'Torex AI',
      'format': 3,
      'exportedAt': DateTime.now().toIso8601String(),
      'settings': (await SettingsRepository(_db).load()).toMap(),
    };
    final manifestBytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(manifest));
    archive.addFile(ArchiveFile('manifest.json', manifestBytes.length, manifestBytes));

    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  /// Restores a snapshot produced by [exportZip].
  ///
  /// The current database is replaced, so callers must confirm with the user
  /// first and restart the app afterwards.
  Future<void> importZip(Uint8List bytes) async {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } on Object {
      throw const ImportFailure(ImportError.invalid);
    }

    final dbEntry = archive.files.firstWhere(
      (f) => f.name == 'database.sqlite',
      orElse: () => throw const ImportFailure(ImportError.invalid),
    );

    final documents = await getApplicationDocumentsDirectory();
    final target = File('${documents.path}/torex_ai.sqlite');

    // Closing wakes every pending query and releases the file handle; the
    // conflict-resolution strategy below then reopens against the new file.
    await _db.closeForRestore();
    await target.writeAsBytes(dbEntry.content as List<int>);

    // Restore attachments next to it.
    final support = await getApplicationSupportDirectory();
    final attachmentsDir = Directory('${support.path}/attachments');
    if (!attachmentsDir.existsSync()) attachmentsDir.createSync(recursive: true);
    for (final file in archive.files) {
      if (!file.name.startsWith('attachments/')) continue;
      if (!file.isFile) continue;
      final data = file.content as List<int>;
      final name = file.name.substring('attachments/'.length);
      if (name.isEmpty) continue;
      File('${attachmentsDir.path}/$name').writeAsBytesSync(data);
    }

    // Prove the restored file actually opens before reporting success. If the
    // archive was corrupt the old handle is already closed, so the caller must
    // rebuild — that still leaves the app usable rather than dead.
    final probe = AppDatabase();
    try {
      await probe.customSelect('SELECT 1').get();
      await probe.select(probe.chats).get();
    } finally {
      await probe.close();
    }
  }
}

enum ImportError { invalid, unreadable }

class ImportFailure implements Exception {
  const ImportFailure(this.error);

  final ImportError error;

  @override
  String toString() => 'ImportFailure($error)';
}
