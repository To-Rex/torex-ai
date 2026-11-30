import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/localization/l10n_ext.dart';
import '../../../core/theme/dimensions.dart';
import '../../../core/theme/palette.dart';
import '../../../core/theme/typography.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/pressable.dart';
import '../../chat/presentation/chat_providers.dart';
import '../domain/attachment_models.dart';

/// Bottom sheet offering the ways to add a file to the next prompt.
abstract final class AttachmentPickerSheet {
  static Future<void> show(BuildContext context, {required String chatId}) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _AttachmentPicker(chatId: chatId),
    );
  }
}

class _AttachmentPicker extends ConsumerWidget {
  const _AttachmentPicker({required this.chatId});

  final String chatId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final p = context.palette;
    final draft = ref.watch(draftAttachmentsProvider(chatId));
    final full = draft.length >= AttachmentLimits.maxPerMessage;

    return Container(
      decoration: BoxDecoration(
        color: p.surfaceElevated,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(Radii.xxl),
        ),
        border: Border.all(color: p.hairline, width: 0.8),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
              Text(
                l10n.attachTitle,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                l10n.attachHint(AttachmentLimits.maxPerMessage),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              if (full)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    l10n.attachLimitReached(AttachmentLimits.maxPerMessage),
                    style: TextStyle(fontSize: 12.5, color: p.warning),
                  ),
                ),
              SheetTile(
                icon: Icons.photo_library_outlined,
                label: l10n.attachPhoto,
                subtitle: l10n.attachPhotoHint,
                onTap: full ? null : () => _pickImage(context, ref),
              ),
              SheetTile(
                icon: Icons.description_outlined,
                label: l10n.attachFile,
                subtitle: l10n.attachFileHint,
                onTap: full ? null : () => _pickFile(context, ref),
              ),
              if (draft.isNotEmpty) ...[
                const SizedBox(height: 12),
                _DraftList(chatId: chatId),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickImage(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    try {
      final picker = ImagePicker();
      final files = await picker.pickMultiImage(imageQuality: 85);
      if (files.isEmpty) return;
      if (!context.mounted) return;

      final controller = ref.read(draftAttachmentsProvider(chatId).notifier);
      for (final file in files) {
        if (controller.isFull) break;
        final bytes = await file.readAsBytes();
        await controller.add(
          fileName: file.name,
          bytes: bytes,
          mimeType: file.mimeType,
        );
      }
      if (context.mounted) Navigator.pop(context);
    } on Object {
      if (context.mounted) {
        context.showNotice(l10n.attachFailed, isError: true);
      }
    }
  }

  Future<void> _pickFile(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    try {
      final files = await FilePicker.pickFiles();
      if (files.isEmpty) return;
      if (!context.mounted) return;

      final controller = ref.read(draftAttachmentsProvider(chatId).notifier);
      for (final file in files) {
        if (controller.isFull) break;
        final size = file.lengthSync();
        if (size != null && size > AttachmentLimits.maxBytes) {
          if (context.mounted) {
            context.showNotice(l10n.attachTooLarge, isError: true);
          }
          continue;
        }
        final bytes = await file.readAsBytes();
        if (bytes.length > AttachmentLimits.maxBytes) {
          if (context.mounted) {
            context.showNotice(l10n.attachTooLarge, isError: true);
          }
          continue;
        }
        await controller.add(fileName: file.name, bytes: bytes);
      }
      if (context.mounted) Navigator.pop(context);
    } on Object {
      if (context.mounted) {
        context.showNotice(l10n.attachFailed, isError: true);
      }
    }
  }
}

class _DraftList extends ConsumerWidget {
  const _DraftList({required this.chatId});

  final String chatId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final draft = ref.watch(draftAttachmentsProvider(chatId));
    if (draft.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.attachedFiles,
          style: Theme.of(context).textTheme.labelSmall,
        ),
        const SizedBox(height: 8),
        for (final file in draft)
          AttachmentChip(
            attachment: file,
            onRemove: () => ref
                .read(draftAttachmentsProvider(chatId).notifier)
                .remove(file),
          ),
      ],
    );
  }
}

/// A compact row showing one attached file with its size and a remove action.
class AttachmentChip extends StatelessWidget {
  const AttachmentChip({
    super.key,
    required this.attachment,
    this.onRemove,
    this.dense = false,
  });

  final Attachment attachment;
  final VoidCallback? onRemove;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: EdgeInsets.fromLTRB(10, dense ? 6 : 8, onRemove == null ? 10 : 4, dense ? 6 : 8),
      decoration: BoxDecoration(
        color: p.surfaceSunken,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.hairline),
      ),
      child: Row(
        children: [
          Icon(
            attachment.isImage
                ? Icons.image_outlined
                : Icons.description_outlined,
            size: dense ? 14 : 16,
            color: p.inkSecondary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              attachment.fileName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: dense ? 11.5 : 12.5,
                color: p.ink,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            attachment.readableSize,
            style: TextStyle(
              fontFamily: AppTypography.mono,
              fontSize: 10,
              color: p.inkTertiary,
            ),
          ),
          if (onRemove != null)
            Pressable(
              onTap: onRemove,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: p.inkTertiary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
