import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/localization/l10n_ext.dart';
import '../../../../core/theme/dimensions.dart';
import '../../../../core/theme/palette.dart';
import '../../chat/presentation/chat_providers.dart';
import '../../documents/presentation/document_sheet.dart';
import '../domain/attachment_models.dart';

/// Live list of files attached to one message, rendered under its bubble.
///
/// Watching the database keeps it correct when an image finishes linking or
/// when the whole workspace is restored.
class MessageAttachments extends ConsumerWidget {
  const MessageAttachments({
    super.key,
    required this.messageId,
    this.alignEnd = false,
  });

  final String messageId;
  final bool alignEnd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(messageAttachmentsProvider(messageId));
    final files = async.value ?? const <Attachment>[];
    if (files.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        alignment: alignEnd ? WrapAlignment.end : WrapAlignment.start,
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final file in files)
            _AttachmentCard(attachment: file, alignEnd: alignEnd),
        ],
      ),
    );
  }
}

class _AttachmentCard extends ConsumerWidget {
  const _AttachmentCard({required this.attachment, required this.alignEnd});

  final Attachment attachment;
  final bool alignEnd;

  void _openDocument(BuildContext context) {
    // Tapping "ask about this page" drops the question into the composer of the
    // chat that owns the message, so the follow-up stays in the same thread.
    DocumentSheet.show(
      context,
      attachment: attachment,
      onAskAboutPage: (page) {
        final messenger = ScaffoldMessenger.maybeOf(context);
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              context.l10n.documentAskPage,
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final l10n = context.l10n;
    final isImage = attachment.isImage;

    // A readable document opens its own sheet: the reader can see what the app
    // extracted, page by page, before trusting an answer built on it.
    final isDocument = !isImage && attachment.hasText && attachment.mimeType == 'application/pdf';

    return Tooltip(
      message: isDocument ? l10n.documentOpen : l10n.attachmentOpen,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: isImage
            ? () => _preview(context, ref)
            : isDocument
            ? () => _openDocument(context)
            : null,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 220),
          padding: EdgeInsets.fromLTRB(isImage ? 4 : 9, isImage ? 4 : 7, 10, isImage ? 4 : 7),
          decoration: BoxDecoration(
            color: p.surfaceSunken,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: p.hairline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isImage)
                _Thumbnail(attachment: attachment)
              else
                Icon(
                  _iconFor(attachment),
                  size: 15,
                  color: p.inkSecondary,
                ),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      attachment.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: p.ink,
                      ),
                    ),
                    Text(
                      attachment.readableSize,
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 9.5,
                        color: p.inkTertiary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _preview(BuildContext context, WidgetRef ref) async {
    final file = await ref
        .read(attachmentRepositoryProvider)
        .resolveFile(attachment);
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(20),
        child: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Radii.md),
            child: Image.file(
              file,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => ColoredBox(
                color: context.palette.surfaceElevated,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(context.l10n.attachmentMissing),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static IconData _iconFor(Attachment attachment) {
    final ext = AttachmentLimits.extensionOf(attachment.fileName);
    if (ext == 'pdf') return Icons.picture_as_pdf_outlined;
    if (attachment.hasText) return Icons.code_rounded;
    return Icons.description_outlined;
  }
}

/// Small square preview decoded from the stored file.
class _Thumbnail extends ConsumerWidget {
  const _Thumbnail({required this.attachment});

  final Attachment attachment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final file = ref
        .watch(attachmentFileProvider(attachment.id))
        .value;

    return ClipRRect(
      borderRadius: BorderRadius.circular(7),
      child: SizedBox(
        width: 34,
        height: 34,
        child: file == null
            ? ColoredBox(
                color: p.surface,
                child: Icon(
                  Icons.image_outlined,
                  size: 15,
                  color: p.inkTertiary,
                ),
              )
            : Image.file(
                file,
                fit: BoxFit.cover,
                cacheWidth: 120,
                errorBuilder: (_, _, _) => ColoredBox(
                  color: p.surface,
                  child: Icon(
                    Icons.broken_image_outlined,
                    size: 15,
                    color: p.inkTertiary,
                  ),
                ),
              ),
      ),
    );
  }
}
