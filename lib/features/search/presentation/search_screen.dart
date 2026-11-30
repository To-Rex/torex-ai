import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../core/localization/l10n_ext.dart';
import '../../../core/theme/palette.dart';
import '../../../core/ui/pressable.dart';
import '../../chat/domain/chat_models.dart';
import '../../chat/presentation/chat_providers.dart';

class SearchResults {
  const SearchResults({required this.chats, required this.messages});

  final List<ChatSummary> chats;
  final List<ChatMessageEntity> messages;

  bool get isEmpty => chats.isEmpty && messages.isEmpty;
}

/// Full-text search over chat titles and message bodies.
final searchQueryProvider = StateProvider<String>((ref) => '');

final searchResultsProvider = FutureProvider<SearchResults>((ref) async {
  final query = ref.watch(searchQueryProvider).trim();
  if (query.isEmpty) {
    return const SearchResults(chats: [], messages: []);
  }
  final repo = ref.watch(chatRepositoryProvider);
  final chats = await repo.search(query);
  final messages = await repo.searchMessages(query);
  return SearchResults(chats: chats, messages: messages);
});

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), () {
      ref.read(searchQueryProvider.notifier).state = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final query = ref.watch(searchQueryProvider);
    final results = ref.watch(searchResultsProvider);
    final chats = ref.watch(chatSummariesProvider).value ?? const [];

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                    onPressed: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: p.surfaceSunken,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: p.hairline),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.search_rounded,
                            size: 18,
                            color: p.inkTertiary,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: TextField(
                              controller: _controller,
                              focusNode: _focus,
                              onChanged: _onChanged,
                              style: const TextStyle(fontSize: 15),
                              decoration: InputDecoration(
                                isDense: true,
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                hintText: l10n.searchHint,
                                hintStyle: TextStyle(
                                  fontSize: 14.5,
                                  color: p.inkTertiary,
                                ),
                              ),
                            ),
                          ),
                          if (_controller.text.isNotEmpty)
                            Pressable(
                              onTap: () {
                                _controller.clear();
                                ref.read(searchQueryProvider.notifier).state =
                                    '';
                                setState(() {});
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: p.inkTertiary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: query.trim().isEmpty
                  ? _RecentSearches(chats: chats)
                  : results.when(
                      loading: () => const Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                      error: (_, _) =>
                          Center(child: Text(l10n.somethingWentWrong)),
                      data: (data) {
                        if (data.isEmpty) {
                          return _NoResults(query: query);
                        }
                        return ListView(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                              child: Text(
                                l10n.searchResults(
                                  data.chats.length + data.messages.length,
                                ),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.4,
                                  color: p.inkTertiary,
                                ),
                              ),
                            ),
                            if (data.chats.isNotEmpty) ...[
                              _ResultLabel(label: l10n.chats),
                              for (final chat in data.chats)
                                _ChatResult(
                                  chat: chat,
                                  query: query,
                                  onTap: () {
                                    ref
                                        .read(openChatRequestProvider.notifier)
                                        .request(chat.id);
                                    Navigator.pop(context);
                                  },
                                ),
                            ],
                            if (data.messages.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              _ResultLabel(label: l10n.searchInMessages),
                              for (final message in data.messages)
                                _MessageResult(
                                  message: message,
                                  query: query,
                                ),
                            ],
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentSearches extends StatelessWidget {
  const _RecentSearches({required this.chats});

  final List<ChatSummary> chats;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final recent = chats.take(6).toList();
    if (recent.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.search_rounded, size: 30, color: p.inkTertiary),
              const SizedBox(height: 12),
              Text(
                l10n.searchEmptyTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 5),
              Text(
                l10n.searchEmptyBody,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Text(
            l10n.recentSearches,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
              color: p.inkTertiary,
            ),
          ),
        ),
        for (final chat in recent)
          Pressable(
            onTap: () => Navigator.pop(context),
            scale: 0.99,
            child: Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: p.hairline),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.history_rounded,
                    size: 15,
                    color: p.inkTertiary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      chat.title.trim().isEmpty ? l10n.untitled : chat.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13.5, color: p.ink),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _ResultLabel extends StatelessWidget {
  const _ResultLabel({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: p.inkTertiary,
        ),
      ),
    );
  }
}

class _ChatResult extends StatelessWidget {
  const _ChatResult({
    required this.chat,
    required this.query,
    required this.onTap,
  });

  final ChatSummary chat;
  final String query;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      scale: 0.99,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(12),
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
              child: _HighlightedText(
                text: chat.title,
                query: query,
                style: TextStyle(fontSize: 13.5, color: p.ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageResult extends ConsumerWidget {
  const _MessageResult({required this.message, required this.query});

  final ChatMessageEntity message;
  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final l10n = context.l10n;
    return Pressable(
      onTap: () {
        ref
            .read(openChatRequestProvider.notifier)
            .request(message.chatId);
        Navigator.pop(context);
      },
      onLongPress: () {},
      scale: 0.99,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: p.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  message.isUser ? l10n.you : l10n.assistantLabel,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                    color: p.accent,
                  ),
                ),
                const Spacer(),
                Text(
                  _relative(context, message.createdAt),
                  style: TextStyle(fontSize: 10, color: p.inkTertiary),
                ),
              ],
            ),
            const SizedBox(height: 5),
            _HighlightedText(
              text: message.content,
              query: query,
              maxLines: 3,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: p.inkSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _relative(BuildContext context, DateTime time) {
    final l10n = context.l10n;
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 60) return l10n.minutesAgo(diff.inMinutes.clamp(1, 59));
    if (diff.inHours < 24) return l10n.hoursAgo(diff.inHours);
    return l10n.daysAgo(diff.inDays);
  }
}

class _HighlightedText extends StatelessWidget {
  const _HighlightedText({
    required this.text,
    required this.query,
    required this.style,
    this.maxLines = 1,
  });

  final String text;
  final String query;
  final TextStyle style;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final lower = text.toLowerCase();
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      return Text(
        text,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    final spans = <TextSpan>[];
    var index = 0;
    while (true) {
      final found = lower.indexOf(q, index);
      if (found < 0) {
        spans.add(TextSpan(text: text.substring(index)));
        break;
      }
      if (found > index) {
        spans.add(TextSpan(text: text.substring(index, found)));
      }
      spans.add(
        TextSpan(
          text: text.substring(found, found + q.length),
          style: TextStyle(
            backgroundColor: p.accentSoft,
            color: p.ink,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
      index = found + q.length;
    }
    return Text.rich(
      TextSpan(children: spans),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }
}

class _NoResults extends StatelessWidget {
  const _NoResults({required this.query});
  final String query;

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
            Icon(Icons.search_off_rounded, size: 30, color: p.inkTertiary),
            const SizedBox(height: 12),
            Text(
              l10n.searchNoResults,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 5),
            Text(
              l10n.searchNoResultsBody(query),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
