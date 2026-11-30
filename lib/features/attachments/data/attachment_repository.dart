import 'dart:convert';
import 'dart:io';
import 'package:drift/drift.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/database/app_database.dart';
import '../domain/attachment_models.dart';

/// Copies picked files into the app's own storage and keeps the database row in
/// sync. Bytes never live in SQLite — only a relative path does.
class AttachmentRepository {
  AttachmentRepository(this._db, {Future<Directory> Function()? dirProvider})
    : _directoryOverride = dirProvider;


  final AppDatabase _db;

  /// Overridable so tests (and future desktop builds) can point at a temp dir
  /// without the platform channel.
  final Future<Directory> Function()? _directoryOverride;

  Future<Directory>? _cachedDir;

  Future<Directory> _baseDir() {
    // Memoise: every store() and dataUrl() would otherwise re-enter the
    // platform channel, which is both slow and a source of test hangs.
    return _cachedDir ??= _resolveBaseDir();
  }

  Future<Directory> _resolveBaseDir() async {
    final override = _directoryOverride;
    if (override != null) {
      final dir = await override();
      if (!dir.existsSync()) dir.createSync(recursive: true);
      return dir;
    }
    final support = await getApplicationSupportDirectory();
    final dir = Directory('${support.path}/attachments');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  Future<File> resolveFile(Attachment attachment) async {
    final base = await _baseDir();
    return File('${base.path}/${attachment.storagePath}');
  }

  /// Persists [bytes] and returns the stored row.
  Future<Attachment> store({
    required String chatId,
    required String fileName,
    required Uint8List bytes,
    String? mimeType,
  }) async {
    if (bytes.length > AttachmentLimits.maxBytes) {
      throw const AttachmentTooLarge();
    }

    final base = await _baseDir();
    final id = 'att-${DateTime.now().microsecondsSinceEpoch}';
    final ext = AttachmentLimits.extensionOf(fileName);
    final relative = ext.isEmpty ? id : '$id.$ext';
    final file = File('${base.path}/$relative');
    // Synchronous: these are picked files (bounded by the 20 MB cap) and the
    // UI awaits the call anyway. Async file I/O inside flutter_test's
    // fake-async zone blocks forever, which also made this untestable.
    file.writeAsBytesSync(bytes);

    final mime = mimeType ?? AttachmentLimits.mimeFor(fileName);
    final kind = mime.startsWith('image/')
        ? AttachmentKind.image
        : AttachmentLimits.isText(fileName)
        ? AttachmentKind.text
        : AttachmentKind.document;

    final extracted = AttachmentTextExtractor.extract(
      path: file.path,
      mimeType: mime,
    );

    final order = await _db.nextAttachmentOrder(chatId);
    await _db.insertAttachment(
      AttachmentsCompanion.insert(
        id: id,
        chatId: chatId,
        kind: Value(kind.wire),
        fileName: fileName,
        mimeType: Value(mime),
        byteSize: Value(bytes.length),
        storagePath: relative,
        extractedText: Value(extracted),
        sortOrder: Value(order),
        createdAt: Value(DateTime.now()),
      ),
    );

    return Attachment(
      id: id,
      chatId: chatId,
      kind: kind,
      fileName: fileName,
      mimeType: mime,
      byteSize: bytes.length,
      storagePath: relative,
      sortOrder: order,
      createdAt: DateTime.now(),
      extractedText: extracted,
    );
  }

  Future<void> attachToMessage(List<String> ids, String messageId) {
    return _db.linkAttachmentsToMessage(ids, messageId);
  }

  Stream<List<Attachment>> watchForMessage(String messageId) {
    return _db.watchAttachmentsForMessage(messageId).map(
      (rows) => rows.map(Attachment.fromRow).toList(),
    );
  }

  Future<Attachment?> findById(String id) async {
    final row = await _db.attachmentById(id);
    return row == null ? null : Attachment.fromRow(row);
  }

  Future<List<Attachment>> forMessage(String messageId) async {
    final rows = await _db.attachmentsForMessage(messageId);
    return rows.map(Attachment.fromRow).toList();
  }

  Future<List<Attachment>> forChat(String chatId) async {
    final rows = await _db.attachmentsForChat(chatId);
    return rows.map(Attachment.fromRow).toList();
  }

  /// Reads an image and returns a `data:` URL vision models accept.
  Future<String?> dataUrl(Attachment attachment) async {
    if (!attachment.isImage) return null;
    final file = await resolveFile(attachment);
    if (!file.existsSync()) return null;
    final bytes = file.readAsBytesSync();
    return 'data:${attachment.mimeType};base64,${base64Encode(bytes)}';
  }

  Future<void> delete(Attachment attachment) async {
    final file = await resolveFile(attachment);
    if (file.existsSync()) {
      try {
        file.deleteSync();
      } on FileSystemException {
        // A missing or locked file must not block the database cleanup.
      }
    }
    await _db.deleteAttachment(attachment.id);
  }

  /// Removes files that are no longer referenced by any row.
  Future<void> pruneOrphans() async {
    await _db.pruneOrphanAttachments();
    final base = await _baseDir();
    final rows = await _db.select(_db.attachments).get();
    final keep = rows.map((r) => r.storagePath).toSet();
    for (final entity in base.listSync()) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      if (!keep.contains(name)) {
        try {
          entity.deleteSync();
        } on FileSystemException {
          // Best effort.
        }
      }
    }
  }
}

class AttachmentTooLarge implements Exception {
  const AttachmentTooLarge();

  @override
  String toString() => 'AttachmentTooLarge';
}
