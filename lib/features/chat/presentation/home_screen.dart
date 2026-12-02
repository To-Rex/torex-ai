import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/l10n_ext.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/dimensions.dart';
import '../../../core/theme/palette.dart';
import '../../../core/theme/typography.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/pressable.dart';
import '../../../core/ui/surfaces.dart';
import '../../legal/presentation/legal_screens.dart';
import '../../search/presentation/search_screen.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../sharing/data/share_receiver.dart';
import '../../web_search/presentation/search_providers.dart';
import 'chat_providers.dart';
import 'chat_screen.dart';
import 'widgets/app_drawer.dart';
import 'widgets/chat_actions_sheet.dart';
import 'widgets/chat_composer.dart';

/// Home = greeting, composer, quick actions and recent conversations.
/// Also hosts the tablet split layout.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  String? _activeChatId;
  final _composerKey = GlobalKey<ChatComposerState>();
  StreamSubscription<SharedContent>? _shareSub;

  @override
  void initState() {
    super.initState();
    // Honour a pending "open this chat" request issued before this screen was
    // built (for example from the search screen).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final pending = ref.read(openChatRequestProvider);
      if (pending != null) {
        ref.read(openChatRequestProvider.notifier).consume();
        setState(() => _activeChatId = pending);
      }
    });

    // A share can launch the app or arrive while it is already open.
    final receiver = ref.read(shareReceiverProvider);
    _shareSub = receiver.stream.listen(_acceptShare);
    unawaited(
      receiver.initialShare().then((content) {
        if (content != null) _acceptShare(content);
      }),
    );
  }

  @override
  void dispose() {
    unawaited(_shareSub?.cancel());
    super.dispose();
  }

  /// Turns a share into a new conversation with the text staged and any images
  /// attached, because "share to Torex" should mean "ask about this".
  Future<void> _acceptShare(SharedContent content) async {
    if (content.isEmpty || !mounted) return;

    final chat = await startNewChat(ref);
    if (!mounted) return;
    setState(() => _activeChatId = chat.id);

    for (final path in content.files) {
      try {
        final file = File(path);
        if (!file.existsSync()) continue;
        await ref
            .read(draftAttachmentsProvider(chat.id).notifier)
            .add(
              fileName: path.split('/').last,
              bytes: await file.readAsBytes(),
            );
      } on Object {
        // A file that vanished between the intent and now is not worth an error
        // dialog; the text still lands in the composer.
      }
    }

    if (content.hasText) {
      _composerKey.currentState?.setText(content.text.trim());
    }
  }

  Future<void> _startChat({String? text}) async {
    // Store policy: the user must know this is an AI before relying on it.
    if (!ref.read(appSettingsProvider).aiNoticeSeen) {
      await AiNoticeSheet.show(context);
      if (!mounted) return;
    }

    final chat = await startNewChat(ref);
    if (!mounted) return;
    setState(() => _activeChatId = chat.id);
    if (text != null && text.isNotEmpty) {
      await ref.read(chatRuntimeProvider(chat.id).notifier).send(text);
    }
  }

  void _openChat(String id) {
    setState(() => _activeChatId = id);
    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String?>(openChatRequestProvider, (_, next) {
      if (next == null) return;
      ref.read(openChatRequestProvider.notifier).consume();
      setState(() => _activeChatId = next);
    });

    final isTablet = MediaQuery.sizeOf(context).width >= Breakpoints.tablet;
    if (isTablet) return _buildTablet(context);

    return Scaffold(
      key: _scaffoldKey,
      drawer: AppDrawer(
        activeChatId: _activeChatId,
        onNewChat: () {
          Navigator.pop(context);
          setState(() => _activeChatId = null);
        },
        onOpenChat: _openChat,
        onOpenSearch: () {
          Navigator.pop(context);
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const SearchScreen()),
          );
        },
      ),
      body: _activeChatId == null
          ? _HomeBody(
              onStartChat: _startChat,
              onOpenChat: _openChat,
              onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
              composerKey: _composerKey,
            )
          : ChatScreen(
              key: ValueKey(_activeChatId),
              chatId: _activeChatId!,
              onBack: () => setState(() => _activeChatId = null),
              onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
            ),
    );
  }

  Widget _buildTablet(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      body: Row(
        children: [
          SizedBox(
            width: 288,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: p.surface,
                border: Border(right: BorderSide(color: p.hairline)),
              ),
              child: AppDrawer(
                activeChatId: _activeChatId,
                onNewChat: () => setState(() => _activeChatId = null),
                onOpenChat: _openChat,
                onOpenSearch: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SearchScreen()),
                ),
              ),
            ),
          ),
          Expanded(
            child: _activeChatId == null
                ? _HomeBody(
                    onStartChat: _startChat,
                    onOpenChat: _openChat,
                    onOpenDrawer: () {},
                    composerKey: _composerKey,
                    showMenuButton: false,
                  )
                : ChatScreen(
                    key: ValueKey(_activeChatId),
                    chatId: _activeChatId!,
                    onBack: () => setState(() => _activeChatId = null),
                    onOpenDrawer: () {},
                    showBack: false,
                  ),
          ),
        ],
      ),
    );
  }
}

class _HomeBody extends ConsumerWidget {
  const _HomeBody({
    required this.onStartChat,
    required this.onOpenChat,
    required this.onOpenDrawer,
    required this.composerKey,
    this.showMenuButton = true,
  });

  final Future<void> Function({String? text}) onStartChat;
  final ValueChanged<String> onOpenChat;
  final VoidCallback onOpenDrawer;
  final GlobalKey<ChatComposerState> composerKey;
  final bool showMenuButton;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final p = context.palette;
    final chats = ref.watch(chatSummariesProvider).value ?? const [];
    final recent = chats.take(4).toList();
    final hour = ref.watch(clockProvider)().hour;
    final greeting = switch (hour) {
      >= 5 && < 12 => l10n.homeMorning,
      >= 12 && < 18 => l10n.homeAfternoon,
      >= 18 && < 23 => l10n.homeEvening,
      _ => l10n.homeNight,
    };

    return AuroraBackground(
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              child: Row(
                children: [
                  if (showMenuButton)
                    _HeaderButton(
                      icon: Icons.menu_rounded,
                      onTap: onOpenDrawer,
                    )
                  else
                    const SizedBox(width: 8),
                  const Spacer(),
                  _HeaderButton(
                    icon: Icons.search_rounded,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SearchScreen()),
                    ),
                  ),
                  _HeaderButton(
                    icon: Icons.settings_outlined,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SettingsScreen()),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: Breakpoints.contentMax,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          greeting,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 0.2,
                            color: p.inkTertiary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          l10n.homeHeadline,
                          style: TextStyle(
                            fontFamily: AppTypography.display,
                            fontFamilyFallback: AppTypography.displayFallback,
                            fontSize: 38,
                            height: 1.08,
                            letterSpacing: -0.8,
                            color: p.ink,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          l10n.homeSubtitle,
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.5,
                            color: p.inkSecondary,
                          ),
                        ),
                        const SizedBox(height: 26),
                        ChatComposer(
                          key: composerKey,
                          onSend: (text) => onStartChat(text: text),
                          hint: l10n.homeComposerHint,
                          onToggleSearch: () =>
                              toggleWebSearch(context, ref),
                        ),
                        const SizedBox(height: 18),
                        _QuickActions(onPick: (prompt) => onStartChat(text: prompt)),
                        const SizedBox(height: 30),
                        if (recent.isNotEmpty) ...[
                          Row(
                            children: [
                              Text(
                                l10n.recentChats,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.5,
                                  color: p.inkTertiary,
                                ),
                              ),
                              const Spacer(),
                              Pressable(
                                onTap: onOpenDrawer,
                                child: Text(
                                  l10n.seeAll,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                    color: p.accent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          for (final chat in recent)
                            _RecentTile(
                              title: chat.title.trim().isEmpty
                                  ? l10n.untitled
                                  : chat.title,
                              subtitle: _relative(context, ref, chat.lastMessageAt),
                              onTap: () => onOpenChat(chat.id),
                              onLongPress: () =>
                                  ChatActionsSheet.show(context, chat),
                            ),
                        ] else
                          _EmptyChats(onStart: () => onStartChat()),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _relative(BuildContext context, WidgetRef ref, DateTime time) {
    final l10n = context.l10n;
    final diff = ref.watch(clockProvider)().difference(time);
    if (diff.inMinutes < 1) return l10n.justNow;
    if (diff.inMinutes < 60) return l10n.minutesAgo(diff.inMinutes);
    if (diff.inHours < 24) return l10n.hoursAgo(diff.inHours);
    return l10n.daysAgo(diff.inDays);
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      scale: 0.9,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Icon(icon, size: 21, color: p.inkSecondary),
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.onPick});

  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final actions = <(IconData, String, String)>[
      (Icons.code_rounded, l10n.quickExplainCode, l10n.quickExplainCodePrompt),
      (Icons.edit_note_rounded, l10n.quickWriteEmail, l10n.quickWriteEmailPrompt),
      (Icons.translate_rounded, l10n.quickTranslate, l10n.quickTranslatePrompt),
      (Icons.lightbulb_outline_rounded, l10n.quickBrainstorm, l10n.quickBrainstormPrompt),
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final action in actions)
          Pressable(
            onTap: () => onPick(action.$3),
            scale: 0.97,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
              decoration: BoxDecoration(
                color: p.surface.withValues(alpha: p.isLight ? 0.7 : 0.5),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: p.hairline),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(action.$1, size: 15, color: p.inkSecondary),
                  const SizedBox(width: 7),
                  Text(
                    action.$2,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: p.inkSecondary,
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

class _RecentTile extends StatelessWidget {
  const _RecentTile({
    required this.title,
    required this.subtitle,
    required this.onTap,
    required this.onLongPress,
  });

  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      onLongPress: onLongPress,
      scale: 0.99,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: p.surface.withValues(alpha: p.isLight ? 0.6 : 0.4),
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(color: p.hairline),
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: p.surfaceSunken,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.chat_bubble_outline_rounded,
                size: 15,
                color: p.inkTertiary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                      color: p.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 11.5, color: p.inkTertiary),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: p.hairlineStrong),
          ],
        ),
      ),
    );
  }
}

class _EmptyChats extends StatelessWidget {
  const _EmptyChats({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: p.surface.withValues(alpha: p.isLight ? 0.5 : 0.3),
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: p.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.noChatsTitle, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 5),
          Text(l10n.noChatsBody, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          Pressable(
            onTap: onStart,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    l10n.startFirstChat,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: p.accent,
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                Icon(Icons.arrow_forward_rounded, size: 14, color: p.accent),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
