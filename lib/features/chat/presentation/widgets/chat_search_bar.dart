import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/localization/l10n_ext.dart';
import '../../../../core/theme/dimensions.dart';
import '../../../../core/theme/palette.dart';
import '../../../../core/ui/pressable.dart';
import '../../domain/chat_models.dart';

/// Find text inside one conversation.
///
/// The global search screen answers "which chat was it in"; this answers "where
/// in this chat was it", which is the question a reader has once they are
/// already reading. Matches are counted and stepped through in order, and the
/// count is shown so the reader knows whether a jump landed on the only hit.
class ChatSearchState {
  const ChatSearchState({
    this.visible = false,
    this.query = '',
    this.activeMatch = 0,
  });

  final bool visible;
  final String query;

  /// Index into the matches, for the "2 / 5" counter.
  final int activeMatch;

  ChatSearchState copyWith({
    bool? visible,
    String? query,
    int? activeMatch,
  }) {
    return ChatSearchState(
      visible: visible ?? this.visible,
      query: query ?? this.query,
      activeMatch: activeMatch ?? this.activeMatch,
    );
  }
}

class ChatSearchController extends Notifier<ChatSearchState> {
  @override
  ChatSearchState build() => const ChatSearchState();

  void open() => state = state.copyWith(visible: true, activeMatch: 0);

  void close() => state = const ChatSearchState();

  void setQuery(String query) =>
      state = state.copyWith(query: query, activeMatch: 0);

  void setMatchCount(int count) {
    if (count == 0) return;
    if (state.activeMatch >= count) {
      state = state.copyWith(activeMatch: count - 1);
    }
  }

  void next(int total) {
    if (total == 0) return;
    state = state.copyWith(activeMatch: (state.activeMatch + 1) % total);
  }

  void previous(int total) {
    if (total == 0) return;
    state = state.copyWith(
      activeMatch: (state.activeMatch - 1 + total) % total,
    );
  }
}

final chatSearchProvider =
    NotifierProvider<ChatSearchController, ChatSearchState>(
      ChatSearchController.new,
    );

/// Which messages contain the query, in timeline order.
List<String> matchMessageIds(List<ChatMessageEntity> messages, String query) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return const [];
  return [
    for (final message in messages)
      if (message.content.toLowerCase().contains(needle)) message.id,
  ];
}

/// The find bar that slides under the header.
class ChatSearchBar extends ConsumerStatefulWidget {
  const ChatSearchBar({
    super.key,
    required this.messages,
    required this.onJumpTo,
  });

  final List<ChatMessageEntity> messages;

  /// Called with the message id the reader should be scrolled to.
  final ValueChanged<String> onJumpTo;

  @override
  ConsumerState<ChatSearchBar> createState() => _ChatSearchBarState();
}

class _ChatSearchBarState extends ConsumerState<ChatSearchBar> {
  late final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(chatSearchProvider);
    final p = context.palette;
    final l10n = context.l10n;
    if (!state.visible) return const SizedBox.shrink();

    final matches = matchMessageIds(widget.messages, state.query);
    // Keep the counter honest if messages arrive or the query narrows.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(chatSearchProvider.notifier).setMatchCount(matches.length);
    });

    final total = matches.length;

    void jump(int index) {
      if (matches.isEmpty) return;
      widget.onJumpTo(matches[index.clamp(0, total - 1)]);
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: p.background,
        border: Border(bottom: BorderSide(color: p.hairline, width: 0.6)),
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 17, color: p.inkTertiary),
          const SizedBox(width: 8),
          // The field takes the leftover space, but the controls are laid out
          // first so the counter is never clipped by the field's edge.
          Expanded(
            flex: 1,
            child: TextField(
              controller: _controller,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: (value) {
                ref.read(chatSearchProvider.notifier).setQuery(value);
                final ids = matchMessageIds(widget.messages, value);
                if (ids.isNotEmpty) widget.onJumpTo(ids.first);
              },
              style: TextStyle(fontSize: 14, color: p.ink),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: l10n.searchInChatHint,
                hintStyle: TextStyle(fontSize: 13.5, color: p.inkTertiary),
              ),
            ),
          ),
          if (state.query.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 8, right: 2),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: total == 0 ? p.danger : p.surfaceSunken,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  l10n.searchInChatCount(total),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    fontFamily: 'JetBrainsMono',
                    color: total == 0 ? p.accentContrast : p.inkSecondary,
                  ),
                ),
              ),
            ),
          _BarIcon(
            icon: Icons.keyboard_arrow_up_rounded,
            tooltip: l10n.speechPrevious,
            enabled: total > 0,
            onTap: () {
              ref.read(chatSearchProvider.notifier).previous(total);
              jump(
                (ref.read(chatSearchProvider).activeMatch),
              );
            },
          ),
          _BarIcon(
            icon: Icons.keyboard_arrow_down_rounded,
            tooltip: l10n.speechNext,
            enabled: total > 0,
            onTap: () {
              ref.read(chatSearchProvider.notifier).next(total);
              jump(ref.read(chatSearchProvider).activeMatch);
            },
          ),
          _BarIcon(
            icon: Icons.close_rounded,
            tooltip: l10n.cancel,
            enabled: true,
            onTap: () {
              _controller.clear();
              ref.read(chatSearchProvider.notifier).close();
            },
          ),
        ],
      ),
    );
  }
}

class _BarIcon extends StatelessWidget {
  const _BarIcon({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: tooltip,
      child: Pressable(
        onTap: enabled ? onTap : null,
        scale: 0.88,
        child: Padding(
          padding: const EdgeInsets.all(7),
          child: Icon(
            icon,
            size: 19,
            color: enabled ? p.inkSecondary : p.hairlineStrong,
          ),
        ),
      ),
    );
  }
}

/// Wraps a message that matches the current find query.
///
/// A tinted left edge rather than a full background: the reader should be able
/// to tell why the app jumped here without the bubble changing shape.
class SearchMatchHighlight extends StatelessWidget {
  const SearchMatchHighlight({
    super.key,
    required this.active,
    required this.child,
  });

  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedContainer(
      duration: Motion.base,
      curve: Motion.standard,
      decoration: BoxDecoration(
        color: active ? p.accentSoft : Colors.transparent,
        border: Border(
          left: BorderSide(
            color: active ? p.accent : Colors.transparent,
            width: 2,
          ),
        ),
      ),
      child: child,
    );
  }
}
