import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/l10n_ext.dart';
import '../../../core/theme/dimensions.dart';
import '../../../core/theme/palette.dart';
import '../../../core/ui/pressable.dart';
import '../../chat/presentation/chat_providers.dart';
import '../../chat/presentation/widgets/chat_actions_sheet.dart';

/// Conversations the user archived, with a one-tap restore.
class ArchiveScreen extends ConsumerWidget {
  const ArchiveScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final p = context.palette;
    final archived = ref.watch(archivedChatsProvider).value ?? const [];

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(l10n.archiveTitle),
      ),
      body: archived.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.inventory_2_outlined,
                      size: 32,
                      color: p.inkTertiary,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      l10n.archiveEmpty,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l10n.archiveHint,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                for (final chat in archived)
                  Pressable(
                    scale: 0.99,
                    onLongPress: () => ChatActionsSheet.show(context, chat),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(Radii.md),
                        border: Border.all(color: p.hairline),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 15,
                            color: p.inkTertiary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              chat.title.trim().isEmpty
                                  ? l10n.untitled
                                  : chat.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 14, color: p.ink),
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              await ref
                                  .read(chatRepositoryProvider)
                                  .updateMeta(chat.id, archived: false);
                              if (context.mounted) {
                                context.showNotice(l10n.chatUnarchived);
                              }
                            },
                            child: Text(
                              l10n.restore,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: p.accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
