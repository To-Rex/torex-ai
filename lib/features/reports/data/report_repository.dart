import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/database/app_database.dart';

/// Why the user flagged an answer. The `wire` value is what gets stored, so the
/// stored rows stay readable even if the UI translations change.
enum ReportReason {
  harmful('harmful', 'reportReasonHarmful'),
  sexual('sexual', 'reportReasonSexual'),
  hate('hate', 'reportReasonHate'),
  violence('violence', 'reportReasonViolence'),
  incorrect('incorrect', 'reportReasonWrong'),
  other('other', 'reportReasonOther');

  const ReportReason(this.wire, this.labelKey);

  final String wire;
  final String labelKey;

  static ReportReason fromWire(String? wire) => ReportReason.values.firstWhere(
    (r) => r.wire == wire,
    orElse: () => ReportReason.other,
  );
}

class AnswerReport {
  const AnswerReport({
    required this.id,
    required this.chatId,
    required this.messageId,
    required this.reason,
    required this.note,
    required this.excerpt,
    required this.createdAt,
    this.modelId,
    this.providerId,
  });

  final String id;
  final String chatId;
  final String messageId;
  final ReportReason reason;
  final String note;
  final String excerpt;
  final DateTime createdAt;
  final String? modelId;
  final String? providerId;

  factory AnswerReport.fromRow(ReportRow row) => AnswerReport(
    id: row.id,
    chatId: row.chatId,
    messageId: row.messageId,
    reason: ReportReason.fromWire(row.reason),
    note: row.note,
    excerpt: row.excerpt,
    createdAt: row.createdAt,
    modelId: row.modelId,
    providerId: row.providerId,
  );

  /// Plain text a support mailbox can read without any app installed.
  String toShareText({required String chatTitle}) {
    final buffer = StringBuffer()
      ..writeln('Torex AI — answer report')
      ..writeln('Report: $id')
      ..writeln('Date: ${createdAt.toIso8601String()}')
      ..writeln('Chat: $chatTitle')
      ..writeln('Reason: ${reason.wire}')
      ..writeln('Provider: ${providerId ?? '—'}')
      ..writeln('Model: ${modelId ?? '—'}')
      ..writeln('Message: $messageId');
    if (note.trim().isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('Note:')
        ..writeln(note.trim());
    }
    buffer
      ..writeln()
      ..writeln('Excerpt:')
      ..writeln(excerpt);
    return buffer.toString();
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'chatId': chatId,
    'messageId': messageId,
    'reason': reason.wire,
    'note': note,
    'excerpt': excerpt,
    'modelId': modelId,
    'providerId': providerId,
    'createdAt': createdAt.toIso8601String(),
  };
}

/// Stores flags locally and hands them to the support mailbox.
///
/// The store is intentionally local-first: a report is saved and the list is
/// visible to the user. Sending is an explicit action through the system share
/// sheet, which is both transparent and store-review friendly.
class ReportRepository {
  ReportRepository(this._db, {this.share});

  final AppDatabase _db;

  /// Injected so tests can capture what would have been shared.
  final Future<void> Function(String text, String subject)? share;

  static const supportEmail = 'torex.amaki@icloud.com';
  static const androidSupportEmail = 'torex.amaki@gmail.com';

  /// Characters of the flagged answer kept for review. Enough to identify the
  /// problem, short enough not to duplicate the conversation.
  static const excerptLength = 600;

  Stream<List<AnswerReport>> watch() => _db
      .watchReports()
      .map((rows) => rows.map(AnswerReport.fromRow).toList());

  Future<List<AnswerReport>> all() async {
    final rows = await _db.getReports();
    return rows.map(AnswerReport.fromRow).toList();
  }

  Future<AnswerReport> save({
    required String chatId,
    required String messageId,
    required ReportReason reason,
    required String answer,
    String note = '',
    String? modelId,
    String? providerId,
    DateTime? createdAt,
  }) async {
    final trimmed = answer.trim();
    final excerpt = trimmed.length > excerptLength
        ? '${trimmed.substring(0, excerptLength)}…'
        : trimmed;
    // Ordering matters for the history list, so the timestamp can be pinned by
    // callers that create several reports in the same millisecond.
    final now = createdAt ?? DateTime.now();
    final id = 'rep-${now.microsecondsSinceEpoch}';

    await _db.insertReport(
      ReportsCompanion.insert(
        id: id,
        chatId: chatId,
        messageId: messageId,
        reason: reason.wire,
        note: Value(note.trim()),
        excerpt: Value(excerpt),
        modelId: Value(modelId),
        providerId: Value(providerId),
        createdAt: Value(now),
      ),
    );

    return AnswerReport(
      id: id,
      chatId: chatId,
      messageId: messageId,
      reason: reason,
      note: note.trim(),
      excerpt: excerpt,
      createdAt: now,
      modelId: modelId,
      providerId: providerId,
    );
  }

  /// Opens the system share sheet with a human readable report addressed to the
  /// support mailbox.
  Future<void> submit(
    AnswerReport report, {
    required String chatTitle,
  }) async {
    final text = report.toShareText(chatTitle: chatTitle);
    final sender = share;
    if (sender != null) {
      await sender(text, 'Torex AI report — ${report.reason.wire}');
      return;
    }
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        subject: 'Torex AI report — ${report.reason.wire}',
      ),
    );
  }

  Future<void> delete(String id) => _db.deleteReport(id);

  /// JSON the Settings screen can copy, so the list survives a reinstall.
  String exportJson(List<AnswerReport> reports) => const JsonEncoder.withIndent(
    '  ',
  ).convert({
    'app': 'Torex AI',
    'support': supportEmail,
    'exportedAt': DateTime.now().toIso8601String(),
    'reports': reports.map((r) => r.toJson()).toList(),
  });
}
