import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import '../../../core/database/app_database.dart';

/// What an attachment fundamentally is, which decides how it is sent to a model.
enum AttachmentKind {
  image('image'),
  document('document'),
  text('text');

  const AttachmentKind(this.wire);
  final String wire;

  static AttachmentKind fromWire(String? wire) => switch (wire) {
    'image' => AttachmentKind.image,
    'text' => AttachmentKind.text,
    _ => AttachmentKind.document,
  };
}

/// A file the user picked for a prompt, with just enough metadata for the UI
/// and the request builder to reason about it.
class Attachment {
  const Attachment({
    required this.id,
    required this.chatId,
    required this.kind,
    required this.fileName,
    required this.mimeType,
    required this.byteSize,
    required this.storagePath,
    required this.sortOrder,
    required this.createdAt,
    this.messageId,
    this.extractedText,
    this.width,
    this.height,
    this.thumbnailBase64,
  });

  final String id;
  final String chatId;
  final String? messageId;
  final AttachmentKind kind;
  final String fileName;
  final String mimeType;
  final int byteSize;
  final String storagePath;
  final int sortOrder;
  final DateTime createdAt;
  final String? extractedText;
  final int? width;
  final int? height;
  final String? thumbnailBase64;

  bool get isImage => kind == AttachmentKind.image;
  bool get hasText => (extractedText ?? '').trim().isNotEmpty;

  String get readableSize {
    if (byteSize < 1024) return '$byteSize B';
    if (byteSize < 1024 * 1024) {
      return '${(byteSize / 1024).toStringAsFixed(0)} KB';
    }
    return '${(byteSize / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Attachment copyWith({String? messageId, String? extractedText}) {
    return Attachment(
      id: id,
      chatId: chatId,
      messageId: messageId ?? this.messageId,
      kind: kind,
      fileName: fileName,
      mimeType: mimeType,
      byteSize: byteSize,
      storagePath: storagePath,
      sortOrder: sortOrder,
      createdAt: createdAt,
      extractedText: extractedText ?? this.extractedText,
      width: width,
      height: height,
      thumbnailBase64: thumbnailBase64,
    );
  }

  factory Attachment.fromRow(AttachmentRow row) => Attachment(
    id: row.id,
    chatId: row.chatId,
    messageId: row.messageId,
    kind: AttachmentKind.fromWire(row.kind),
    fileName: row.fileName,
    mimeType: row.mimeType,
    byteSize: row.byteSize,
    storagePath: row.storagePath,
    sortOrder: row.sortOrder,
    createdAt: row.createdAt,
    extractedText: row.extractedText,
    width: row.width,
    height: row.height,
    thumbnailBase64: row.thumbnailBase64,
  );
}

/// Extensions the picker accepts, grouped so the UI can offer sensible filters.
abstract final class AttachmentLimits {
  static const maxBytes = 20 * 1024 * 1024;
  static const maxPerMessage = 5;

  /// Files whose text we can read directly.
  static const textExtensions = {
    'txt', 'md', 'markdown', 'json', 'yaml', 'yml', 'xml', 'csv', 'tsv',
    'html', 'css', 'scss', 'js', 'jsx', 'ts', 'tsx', 'dart', 'py', 'rb',
    'go', 'rs', 'java', 'kt', 'swift', 'c', 'h', 'cpp', 'hpp', 'cs', 'php',
    'sh', 'bash', 'zsh', 'sql', 'toml', 'ini', 'env', 'log', 'gradle', 'lua',
  };

  static const imageExtensions = {
    'png', 'jpg', 'jpeg', 'webp', 'gif', 'heic', 'heif',
  };

  static bool isImage(String path) =>
      imageExtensions.contains(extensionOf(path));

  static bool isText(String path) =>
      textExtensions.contains(extensionOf(path));

  static String extensionOf(String path) {
    final dot = path.lastIndexOf('.');
    if (dot < 0 || dot == path.length - 1) return '';
    return path.substring(dot + 1).toLowerCase();
  }

  static String mimeFor(String path) {
    final ext = extensionOf(path);
    return switch (ext) {
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      'heic' => 'image/heic',
      'heif' => 'image/heif',
      'pdf' => 'application/pdf',
      'json' => 'application/json',
      'md' || 'markdown' => 'text/markdown',
      'csv' => 'text/csv',
      'html' => 'text/html',
      _ when isText(ext) => 'text/plain',
      _ => 'application/octet-stream',
    };
  }
}

/// Reads text out of a file without a full PDF engine.
///
/// PDFs are decoded only when they contain an uncompressed text stream, which
/// covers documents exported by most editors; otherwise the caller falls back to
/// telling the model that the file was attached but not readable.
abstract final class AttachmentTextExtractor {
  static const _maxChars = 60000;

  /// Reads text synchronously: the caller already awaited the pick, the file
  /// is capped at 20 MB, and async file I/O inside flutter_test's fake-async
  /// zone never completes.
  static String? extract({required String path, required String mimeType}) {
    final file = File(path);
    if (!file.existsSync()) return null;
    final size = file.lengthSync();
    if (size > AttachmentLimits.maxBytes) return null;

    if (mimeType == 'application/pdf') {
      return _extractPdf(file.readAsBytesSync());
    }
    if (mimeType.startsWith('text/') || AttachmentLimits.isText(path)) {
      final text = file.readAsStringSync();
      return text.length > _maxChars ? text.substring(0, _maxChars) : text;
    }
    return null;
  }

  /// Pulls `(...)` strings out of PDF content streams.
  static String? _extractPdf(Uint8List bytes) {
    final raw = latin1.decode(bytes, allowInvalid: true);
    final buffer = StringBuffer();
    final textChunks = RegExp(r'\(([^()\\]{2,})\)').allMatches(raw);
    for (final match in textChunks) {
      final chunk = match.group(1) ?? '';
      // Skip binary noise and PDF operators.
      if (chunk.trim().isEmpty) continue;
      if (chunk.codeUnits.any((c) => c < 32 && c != 10 && c != 13)) continue;
      buffer.write(chunk);
      buffer.write(' ');
      if (buffer.length > _maxChars) break;
    }
    final text = buffer.toString().trim();
    return text.length < 40 ? null : text;
  }
}
