import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/l10n_ext.dart';
import '../../../core/theme/dimensions.dart';
import '../../../core/theme/palette.dart';
import '../../../core/theme/typography.dart';
import '../../../core/ui/pressable.dart';
import '../../../core/ui/responsive.dart';
import '../../chat/domain/chat_models.dart';
import '../../chat/presentation/chat_providers.dart';
import '../../speech/presentation/speech_widgets.dart';

/// Answers the reader starred, newest first.
///
/// Bookmarks are stored on the message rather than copied into a separate
/// table: the saved answer keeps its model, its sources and its position in the
/// conversation, so opening one lands where it was written instead of in a
/// detached snippet.
final bookmarksProvider = FutureProvider<List<(ChatMessageEntity, String)>>((
  ref,
) async {
  // Watch any conversation's stream so starring an answer anywhere in the app
  // is reflected here without a manual refresh. The query itself is a plain
  // read; watching every message keeps the two sources in step.
  ref.watch(chatSummariesProvider);
  return ref.read(chatRepositoryProvider).bookmarks();
});

class BookmarksScreen extends ConsumerWidget {
  const BookmarksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final p = context.palette;
    final bookmarks = ref.watch(bookmarksProvider);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(l10n.bookmarksTitle),
        centerTitle: isWideLayout(context),
      ),
      body: bookmarks.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(child: Text(l10n.somethingWentWrong)),
        data: (items) {
          if (items.isEmpty) {
            return _Empty(palette: p);
          }
          return ResponsiveBody(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final (message, chatTitle) = items[index];
                return _BookmarkCard(
                  message: message,
                  chatTitle: chatTitle,
                  onOpen: () {
                    ref
                        .read(openChatRequestProvider.notifier)
                        .request(message.chatId);
                    Navigator.pop(context);
                  },
                  onRemove: () async {
                    await ref
                        .read(chatRepositoryProvider)
                        .setBookmarked(message.id, false);
                    ref.invalidate(bookmarksProvider);
                    if (context.mounted) {
                      context.showNotice(l10n.bookmarkRemoved);
                    }
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _BookmarkCard extends StatelessWidget {
  const _BookmarkCard({
    required this.message,
    required this.chatTitle,
    required this.onOpen,
    required this.onRemove,
  });

  final ChatMessageEntity message;
  final String chatTitle;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    final title = chatTitle.trim().isEmpty ? l10n.newChatTitle : chatTitle;

    return Pressable(
      onTap: onOpen,
      scale: 0.99,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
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
                Icon(Icons.bookmark_rounded, size: 13, color: p.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    l10n.bookmarkedFrom(title),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.2,
                      color: p.inkTertiary,
                    ),
                  ),
                ),
                if (message.modelId != null)
                  Text(
                    message.modelId!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.mono,
                      fontSize: 9.5,
                      color: p.inkTertiary,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            // Clipped prose, not rendered markdown: a saved answer is a
            // reminder of what it said, and full rendering here would make the
            // list slow to scroll with long code blocks.
            Text(
              _preview(message.content),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.5,
                color: p.inkSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                SpeakButton(
                  messageId: message.id,
                  text: message.content,
                  compact: true,
                ),
                const Spacer(),
                Tooltip(
                  message: l10n.bookmarkRemove,
                  child: Pressable(
                    onTap: onRemove,
                    scale: 0.9,
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Icon(
                        Icons.bookmark_remove_outlined,
                        size: 16,
                        color: p.inkTertiary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// First meaningful lines, with markdown stripped so the card reads as prose.
  static String _preview(String content) {
    final withoutCode = content.replaceAll(
      RegExp(r'```[\s\S]*?```'),
      ' [kod] ',
    );
    final plain = withoutCode
        .replaceAll(RegExp(r'^#{1,6}\s*', multiLine: true), '')
        .replaceAll(RegExp(r'[*_`>]'), '')
        .replaceAll(RegExp(r'\[([^\]]+)\]\([^)]+\)'), r'$1')
        .replaceAll(RegExp(r'\n{2,}'), '\n')
        .trim();
    return plain;
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.palette});

  final Palette palette;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: p.accentSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.bookmark_border_rounded,
                size: 26,
                color: p.accent,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              l10n.bookmarksEmpty,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              l10n.bookmarksHint,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
