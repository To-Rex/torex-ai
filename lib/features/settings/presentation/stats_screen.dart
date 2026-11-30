import 'dart:io';

import 'package:drift/drift.dart' show TableInfo;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/localization/l10n_ext.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/dimensions.dart';
import '../../../core/theme/palette.dart';
import '../../../core/theme/typography.dart';
import '../../../core/ui/pressable.dart';

/// Aggregate usage numbers, computed from the local database.
class WorkspaceStats {
  const WorkspaceStats({
    required this.chats,
    required this.messages,
    required this.tokens,
    required this.projects,
    required this.folders,
    required this.prompts,
    required this.attachments,
    required this.reasoningTokens,
    required this.databaseBytes,
    this.since,
  });

  final int chats;
  final int messages;
  final int tokens;
  final int projects;
  final int folders;
  final int prompts;
  final int attachments;
  final int reasoningTokens;
  final int databaseBytes;
  final DateTime? since;

  static const empty = WorkspaceStats(
    chats: 0,
    messages: 0,
    tokens: 0,
    projects: 0,
    folders: 0,
    prompts: 0,
    attachments: 0,
    reasoningTokens: 0,
    databaseBytes: 0,
  );
}

/// Overridable so tests can skip the platform channel.
final statsDatabasePathProvider = Provider<Future<String?> Function()>((ref) {
  return () async {
    final dir = await getApplicationDocumentsDirectory();
    return '${dir.path}/torex_ai.sqlite';
  };
});

final workspaceStatsProvider = FutureProvider<WorkspaceStats>((ref) async {
  final db = ref.watch(databaseProvider);

  Future<int> countOf(TableInfo table) async {
    final rows = await db.customSelect(
      'SELECT COUNT(*) AS c FROM ${table.actualTableName}',
    ).get();
    return rows.first.read<int>('c');
  }

  Future<int> sumOf(String table, String column) async {
    final rows = await db.customSelect(
      'SELECT COALESCE(SUM($column), 0) AS s FROM $table',
    ).get();
    return rows.first.read<int>('s');
  }

  final chats = await countOf(db.chats);
  final messages = await countOf(db.messages);
  final tokens = await sumOf('messages', 'token_count');
  final reasoning = await sumOf('messages', 'reasoning_tokens');
  final projects = await countOf(db.projects);
  final folders = await countOf(db.folders);
  final prompts = await countOf(db.prompts);
  final attachments = await countOf(db.attachments);

  DateTime? since;
  final first = await db.customSelect(
    'SELECT MIN(created_at) AS d FROM chats',
  ).getSingle();
  final raw = first.data['d'];
  if (raw is int && raw > 0) {
    since = DateTime.fromMillisecondsSinceEpoch(raw * 1000);
  }

  var bytes = 0;
  try {
    final path = await ref.read(statsDatabasePathProvider)();
    if (path != null) {
      final file = File(path);
      if (file.existsSync()) bytes = file.lengthSync();
    }
  } on Object {
    // Size is cosmetic; never fail the screen over it.
  }

  return WorkspaceStats(
    chats: chats,
    messages: messages,
    tokens: tokens,
    reasoningTokens: reasoning,
    projects: projects,
    folders: folders,
    prompts: prompts,
    attachments: attachments,
    databaseBytes: bytes,
    since: since,
  );
});

class StatsScreen extends ConsumerWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final p = context.palette;
    final stats = ref.watch(workspaceStatsProvider);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(l10n.stats),
      ),
      body: stats.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(child: Text(l10n.somethingWentWrong)),
        data: (data) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Text(
                l10n.statsSubtitle,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              _StatCard(
                children: [
                  _StatRow(
                    icon: Icons.forum_outlined,
                    label: l10n.statsChats,
                    value: '${data.chats}',
                  ),
                  _StatRow(
                    icon: Icons.chat_bubble_outline_rounded,
                    label: l10n.statsMessages,
                    value: '${data.messages}',
                  ),
                  _StatRow(
                    icon: Icons.data_usage_rounded,
                    label: l10n.statsTokens,
                    value: _compact(data.tokens),
                  ),
                  if (data.reasoningTokens > 0)
                    _StatRow(
                      icon: Icons.psychology_outlined,
                      label: l10n.reasoningLabel,
                      value: _compact(data.reasoningTokens),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              _StatCard(
                children: [
                  _StatRow(
                    icon: Icons.folder_outlined,
                    label: l10n.statsProjects,
                    value: '${data.projects}',
                  ),
                  _StatRow(
                    icon: Icons.folder_copy_outlined,
                    label: l10n.statsFolders,
                    value: '${data.folders}',
                  ),
                  _StatRow(
                    icon: Icons.auto_awesome_outlined,
                    label: l10n.statsPrompts,
                    value: '${data.prompts}',
                  ),
                  _StatRow(
                    icon: Icons.attach_file_rounded,
                    label: l10n.statsAttachments,
                    value: '${data.attachments}',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _StatCard(
                children: [
                  _StatRow(
                    icon: Icons.storage_rounded,
                    label: l10n.statsStorage,
                    value: _bytes(data.databaseBytes),
                  ),
                  if (data.since != null)
                    _StatRow(
                      icon: Icons.calendar_today_outlined,
                      label: l10n.statsSince,
                      value: _date(data.since!),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              Pressable(
                onTap: () => ref.invalidate(workspaceStatsProvider),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.refresh_rounded,
                        size: 15,
                        color: p.accent,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        l10n.retry,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: p.accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  static String _compact(int value) {
    if (value < 1000) return '$value';
    if (value < 1000000) return '${(value / 1000).toStringAsFixed(1)}k';
    return '${(value / 1000000).toStringAsFixed(1)}M';
  }

  static String _bytes(int value) {
    if (value < 1024) return '$value B';
    if (value < 1024 * 1024) return '${(value / 1024).toStringAsFixed(0)} KB';
    return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  static String _date(DateTime value) {
    final d = value.toLocal();
    final month = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '${d.year}-$month-$day';
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: p.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        children: [
          Icon(icon, size: 17, color: p.inkSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 14, color: p.ink),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontFamily: AppTypography.mono,
              fontSize: 13,
              color: p.inkSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
