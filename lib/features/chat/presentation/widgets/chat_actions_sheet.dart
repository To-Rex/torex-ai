import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/localization/l10n_ext.dart';
import '../../../../core/providers/app_providers.dart';
import '../../../../core/theme/dimensions.dart';
import '../../../../core/theme/palette.dart';
import '../../../../core/ui/pressable.dart';
import '../../../projects/data/project_repository.dart';
import '../../domain/chat_models.dart';
import '../chat_providers.dart';
import 'chat_composer.dart';

/// Long-press actions for a conversation: pin, rename, move, delete.
class ChatActionsSheet extends ConsumerWidget {
  const ChatActionsSheet({super.key, required this.chat});

  final ChatSummary chat;

  static Future<void> show(BuildContext context, ChatSummary chat) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => ChatActionsSheet(chat: chat),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final l10n = context.l10n;
    final projects = ref.watch(projectRepositoryProvider);

    return Container(
      decoration: BoxDecoration(
        color: p.surfaceElevated,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.xxl)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: p.hairlineStrong,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
              child: Text(
                chat.title.trim().isEmpty ? l10n.untitled : chat.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            _Action(
              icon: chat.pinned ? Icons.push_pin : Icons.push_pin_outlined,
              label: chat.pinned ? l10n.unpin : l10n.pin,
              onTap: () async {
                await ref
                    .read(chatRepositoryProvider)
                    .updateMeta(chat.id, pinned: !chat.pinned);
                if (context.mounted) {
                  Navigator.pop(context);
                  context.showNotice(
                    chat.pinned ? l10n.chatUnpinned : l10n.chatPinned,
                  );
                }
              },
            ),
            _Action(
              icon: Icons.drive_file_rename_outline_rounded,
              label: l10n.rename,
              onTap: () {
                Navigator.pop(context);
                _rename(context, ref, chat);
              },
            ),
            _Action(
              icon: Icons.folder_outlined,
              label: l10n.moveToProject,
              onTap: () async {
                Navigator.pop(context);
                final all = await projects.watchProjects().first;
                if (!context.mounted) return;
                await _moveToProject(context, ref, chat, all);
              },
            ),
            _Action(
              icon: chat.folderId == null
                  ? Icons.folder_outlined
                  : Icons.folder_rounded,
              label: chat.folderId == null
                  ? l10n.addToFolder
                  : l10n.removeFromFolder,
              onTap: () async {
                Navigator.pop(context);
                await _toggleFolder(context, ref, chat);
              },
            ),
            _Action(
              icon: chat.archived ? Icons.unarchive_outlined : Icons.archive_outlined,
              label: chat.archived ? l10n.unarchive : l10n.archive,
              onTap: () async {
                await ref
                    .read(chatRepositoryProvider)
                    .updateMeta(chat.id, archived: !chat.archived);
                if (context.mounted) {
                  Navigator.pop(context);
                  context.showNotice(
                    chat.archived ? l10n.chatUnarchived : l10n.chatArchived,
                  );
                }
              },
            ),
            _Action(
              icon: Icons.delete_outline_rounded,
              label: l10n.delete,
              destructive: true,
              onTap: () async {
                Navigator.pop(context);
                await deleteChatWithConfirmation(context, ref, chat);
              },
            ),
            const SizedBox(height: 14),
          ],
        ),
      ),
    );
  }

  Future<void> _rename(
    BuildContext context,
    WidgetRef ref,
    ChatSummary chat,
  ) async {
    final l10n = context.l10n;
    final controller = TextEditingController(text: chat.title);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.renameChatTitle),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(hintText: l10n.untitled),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    if (result != null && result.isNotEmpty && context.mounted) {
      await ref
          .read(chatRepositoryProvider)
          .updateMeta(chat.id, title: result);
      if (context.mounted) context.showNotice(l10n.chatRenamed);
    }
    controller.dispose();
  }

  /// Adds the chat to a folder, or removes it if it already belongs to one.
  Future<void> _toggleFolder(
    BuildContext context,
    WidgetRef ref,
    ChatSummary chat,
  ) async {
    final l10n = context.l10n;
    if (chat.folderId != null) {
      await ref
          .read(chatRepositoryProvider)
          .updateMeta(chat.id, clearFolder: true);
      if (context.mounted) context.showNotice(l10n.chatMoved);
      return;
    }

    final folders = await FolderRepository(
      ref.read(databaseProvider),
    ).watchFolders().first;
    if (!context.mounted) return;

    final selected = await showModalBottomSheet<String?>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        decoration: BoxDecoration(
          color: context.palette.surfaceElevated,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(Radii.xxl),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 18),
              Text(
                l10n.selectFolder,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              if (folders.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    l10n.emptyFoldersBody,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              for (final folder in folders)
                ListTile(
                  leading: const Icon(Icons.folder_outlined),
                  title: Text(folder.name),
                  trailing: folder.id == chat.folderId
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () => Navigator.pop(context, folder.id),
                ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
    if (selected == null || !context.mounted) return;
    await ref
        .read(chatRepositoryProvider)
        .updateMeta(chat.id, folderId: selected);
    if (context.mounted) context.showNotice(l10n.chatMoved);
  }

  Future<void> _moveToProject(
    BuildContext context,
    WidgetRef ref,
    ChatSummary chat,
    List<Project> projects,
  ) async {
    final l10n = context.l10n;
    final selected = await showModalBottomSheet<String?>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        decoration: BoxDecoration(
          color: context.palette.surfaceElevated,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.xxl)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 18),
              Text(l10n.selectProject, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 10),
              ListTile(
                leading: const Icon(Icons.block_rounded),
                title: Text(l10n.noProject),
                onTap: () => Navigator.pop(context, ''),
              ),
              for (final project in projects)
                ListTile(
                  leading: Text(project.emoji),
                  title: Text(project.name),
                  trailing: project.id == chat.projectId
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () => Navigator.pop(context, project.id),
                ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
    if (selected == null || !context.mounted) return;
    await ref.read(chatRepositoryProvider).updateMeta(
      chat.id,
      projectId: selected.isEmpty ? null : selected,
      clearProject: selected.isEmpty,
    );
    if (context.mounted) context.showNotice(l10n.chatMoved);
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = destructive ? p.danger : p.ink;
    return Pressable(
      onTap: onTap,
      scale: 0.99,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 19, color: destructive ? p.danger : p.inkSecondary),
            const SizedBox(width: 14),
            Text(
              label,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shared delete flow with a localized confirmation.
Future<void> deleteChatWithConfirmation(
  BuildContext context,
  WidgetRef ref,
  ChatSummary chat,
) async {
  final l10n = context.l10n;
  final title = chat.title.trim().isEmpty ? l10n.untitled : chat.title;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.deleteChatTitle),
      content: Text(l10n.deleteChatBody(title)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          style: TextButton.styleFrom(
            foregroundColor: context.palette.danger,
          ),
          child: Text(l10n.delete),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    await ref.read(chatRepositoryProvider).delete(chat.id);
    if (context.mounted) context.showNotice(l10n.chatDeleted);
  }
}

/// Kept out of the sheet so callers can create a chat and push it in one go.
Future<Chat> startNewChat(
  WidgetRef ref, {
  String? projectId,
  String? folderId,
  String? title,
  ModelRef? model,
}) async {
  final active = ref.read(activeModelProvider);
  final chat = Chat(
    id: newChatId(),
    title: title ?? '',
    providerId: model?.providerId ?? active?.providerId ?? '',
    modelId: model?.modelId ?? active?.modelId ?? '',
    systemPrompt: '',
    pinned: false,
    archived: false,
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
    lastMessageAt: DateTime.now(),
    projectId: projectId,
    folderId: folderId,
  );
  await ref.read(chatRepositoryProvider).create(chat);
  return chat;
}

/// Exposed so the composer can be injected from the chat screen.
typedef ComposerHandle = ChatComposerState;
