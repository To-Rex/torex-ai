import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/l10n/app_localizations.dart';
import '../../../core/localization/l10n_ext.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/dimensions.dart';
import '../../../core/theme/palette.dart';
import '../../../core/ui/pressable.dart';
import '../../chat/presentation/chat_providers.dart';
import '../data/report_repository.dart';

final reportRepositoryProvider = Provider<ReportRepository>((ref) {
  return ReportRepository(ref.watch(databaseProvider));
});

final reportsProvider = StreamProvider<List<AnswerReport>>((ref) {
  return ref.watch(reportRepositoryProvider).watch();
});

/// Bottom sheet that collects the reason for flagging an answer.
///
/// Required by store policy: every AI answer must offer a way to report it.
class ReportAnswerSheet extends ConsumerStatefulWidget {
  const ReportAnswerSheet({
    super.key,
    required this.chatId,
    required this.messageId,
    required this.answer,
    this.modelId,
    this.providerId,
  });

  final String chatId;
  final String messageId;
  final String answer;
  final String? modelId;
  final String? providerId;

  static Future<void> show(
    BuildContext context, {
    required String chatId,
    required String messageId,
    required String answer,
    String? modelId,
    String? providerId,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ReportAnswerSheet(
        chatId: chatId,
        messageId: messageId,
        answer: answer,
        modelId: modelId,
        providerId: providerId,
      ),
    );
  }

  @override
  ConsumerState<ReportAnswerSheet> createState() => _ReportAnswerSheetState();
}

class _ReportAnswerSheetState extends ConsumerState<ReportAnswerSheet> {
  ReportReason? _reason;
  final _note = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  String _reasonLabel(AppLocalizations l10n, ReportReason reason) =>
      switch (reason) {
        ReportReason.harmful => l10n.reportReasonHarmful,
        ReportReason.sexual => l10n.reportReasonSexual,
        ReportReason.hate => l10n.reportReasonHate,
        ReportReason.violence => l10n.reportReasonViolence,
        ReportReason.incorrect => l10n.reportReasonWrong,
        ReportReason.other => l10n.reportReasonOther,
      };

  Future<void> _submit() async {
    final l10n = context.l10n;
    final reason = _reason;
    if (reason == null) {
      setState(() => _error = l10n.reportNeedReason);
      return;
    }

    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      final repo = ref.read(reportRepositoryProvider);
      final report = await repo.save(
        chatId: widget.chatId,
        messageId: widget.messageId,
        reason: reason,
        answer: widget.answer,
        note: _note.text,
        modelId: widget.modelId,
        providerId: widget.providerId,
      );

      // The report is stored either way; sharing is the delivery step.
      final chat = await ref
          .read(chatRepositoryProvider)
          .getChat(widget.chatId);
      await repo.submit(
        report,
        chatTitle: (chat?.title.trim().isEmpty ?? true)
            ? l10n.untitled
            : chat!.title,
      );

      if (!mounted) return;
      Navigator.pop(context);
      context.showNotice(l10n.reportSent);
    } on Object {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = l10n.reportFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        decoration: BoxDecoration(
          color: p.surfaceElevated,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(Radii.xxl),
          ),
          border: Border.all(color: p.hairline, width: 0.8),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 18),
                    decoration: BoxDecoration(
                      color: p.hairlineStrong,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Icon(Icons.flag_outlined, size: 20, color: p.danger),
                    const SizedBox(width: 9),
                    Text(
                      l10n.reportTitle,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.reportBody,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                for (final reason in ReportReason.values)
                  _ReasonTile(
                    label: _reasonLabel(l10n, reason),
                    selected: _reason == reason,
                    onTap: () => setState(() {
                      _reason = reason;
                      _error = null;
                    }),
                  ),
                const SizedBox(height: 10),
                TextField(
                  controller: _note,
                  minLines: 2,
                  maxLines: 4,
                  decoration: InputDecoration(
                    labelText: l10n.reportNote,
                    alignLabelWithHint: true,
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(fontSize: 12.5, color: p.danger),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _sending ? null : () => Navigator.pop(context),
                        child: Text(l10n.cancel),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: _sending ? null : _submit,
                        icon: _sending
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.send_rounded, size: 16),
                        label: Text(l10n.reportSend),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  ReportRepository.supportEmail,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 11,
                    color: p.inkTertiary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReasonTile extends StatelessWidget {
  const _ReasonTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      scale: 0.99,
      haptic: false,
      child: AnimatedContainer(
        duration: Motion.fast,
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        decoration: BoxDecoration(
          color: selected ? p.accentSoft : p.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? p.accent : p.hairline,
            width: selected ? 1.2 : 0.8,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: 17,
              color: selected ? p.accent : p.inkTertiary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? p.accent : p.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Settings screen listing every stored report with copy and delete actions.
class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final p = context.palette;
    final reports = ref.watch(reportsProvider).value ?? const [];

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(l10n.reportHistory),
      ),
      body: reports.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.flag_outlined,
                      size: 30,
                      color: p.inkTertiary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      l10n.reportEmpty,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                  child: Text(
                    l10n.reportCount(reports.length),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                for (final report in reports)
                  _ReportTile(report: report),
              ],
            ),
    );
  }
}

class _ReportTile extends ConsumerWidget {
  const _ReportTile({required this.report});

  final AnswerReport report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final p = context.palette;
    final date = report.createdAt.toLocal();

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: p.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.flag_rounded, size: 14, color: p.danger),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  report.reason.wire,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                  ),
                ),
              ),
              Text(
                '${date.year}-${date.month.toString().padLeft(2, '0')}-'
                '${date.day.toString().padLeft(2, '0')}',
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 10,
                  color: p.inkTertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            report.excerpt,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              height: 1.45,
              color: p.inkSecondary,
            ),
          ),
          Row(
            children: [
              TextButton(
                onPressed: () =>
                    ref.read(reportRepositoryProvider).submit(
                      report,
                      chatTitle: l10n.untitled,
                    ),
                child: Text(l10n.reportSend),
              ),
              const Spacer(),
              Pressable(
                onTap: () =>
                    ref.read(reportRepositoryProvider).delete(report.id),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(
                    Icons.delete_outline_rounded,
                    size: 16,
                    color: p.inkTertiary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
