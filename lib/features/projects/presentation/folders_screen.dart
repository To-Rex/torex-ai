import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/l10n_ext.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/dimensions.dart';
import '../../../core/theme/palette.dart';
import '../../../core/ui/app_button.dart';
import '../../../core/ui/pressable.dart';
import '../../chat/presentation/chat_providers.dart';
import '../data/project_repository.dart';

/// Folders are listed by the project feature; kept here next to the UI that
/// consumes them.
final foldersProvider = StreamProvider<List<Folder>>((ref) {
  return FolderRepository(ref.watch(databaseProvider)).watchFolders();
});


/// Folder management: create, rename, delete and see chat counts.
class FoldersScreen extends ConsumerWidget {
  const FoldersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final folders = ref.watch(foldersProvider).value ?? const [];
    final chats = ref.watch(chatSummariesProvider).value ?? const [];

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(l10n.foldersTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            onPressed: () => _edit(context, ref, null),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: folders.isEmpty
          ? _EmptyFolders(onCreate: () => _edit(context, ref, null))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                for (final folder in folders)
                  _FolderTile(
                    folder: folder,
                    count: chats.where((c) => c.folderId == folder.id).length,
                    onEdit: () => _edit(context, ref, folder),
                  ),
              ],
            ),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, Folder? folder) async {
    final l10n = context.l10n;
    final controller = TextEditingController(text: folder?.name ?? '');
    final saved = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(folder == null ? l10n.createFolder : l10n.editFolder),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: l10n.folderName,
            hintText: l10n.folderNameHint,
          ),
          onSubmitted: (v) => Navigator.pop(context, v.trim()),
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
    controller.dispose();
    if (saved == null) return;
    if (saved.isEmpty) {
      if (context.mounted) {
        context.showNotice(l10n.folderNameRequired, isError: true);
      }
      return;
    }
    final repo = FolderRepository(ref.read(databaseProvider));
    await repo.save(
      Folder(
        id: folder?.id ?? 'folder-${DateTime.now().microsecondsSinceEpoch}',
        name: saved,
        sortOrder: folder?.sortOrder ?? 0,
        createdAt: folder?.createdAt ?? DateTime.now(),
      ),
    );
    if (context.mounted) {
      context.showNotice(
        folder == null ? l10n.folderCreated : l10n.folderUpdated,
      );
    }
  }
}

class _FolderTile extends ConsumerWidget {
  const _FolderTile({
    required this.folder,
    required this.count,
    required this.onEdit,
  });

  final Folder folder;
  final int count;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final l10n = context.l10n;
    return Pressable(
      scale: 0.99,
      onTap: onEdit,
      onLongPress: () => _confirmDelete(context, ref),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(color: p.hairline),
        ),
        child: Row(
          children: [
            Icon(Icons.folder_outlined, size: 19, color: p.inkSecondary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                folder.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: p.ink,
                ),
              ),
            ),
            Text(
              l10n.chatsCount(count),
              style: TextStyle(fontSize: 11.5, color: p.inkTertiary),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.deleteFolderTitle),
        content: Text(l10n.deleteFolderBody(folder.name)),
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
    if (ok == true) {
      await FolderRepository(ref.read(databaseProvider)).delete(folder.id);
      if (context.mounted) context.showNotice(l10n.folderDeleted);
    }
  }
}

class _EmptyFolders extends StatelessWidget {
  const _EmptyFolders({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.folder_open_rounded, size: 32, color: p.inkTertiary),
            const SizedBox(height: 14),
            Text(
              l10n.emptyFoldersTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              l10n.emptyFoldersBody,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 18),
            AppButton(
              label: l10n.newFolder,
              onPressed: onCreate,
              expand: false,
              icon: Icons.add_rounded,
            ),
          ],
        ),
      ),
    );
  }
}
