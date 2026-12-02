import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/localization/l10n_ext.dart';
import '../../../../core/theme/palette.dart';
import '../../../../core/time/clock.dart';
import '../../../bookmarks/presentation/bookmarks_screen.dart';
import '../../../cost/presentation/cost_screen.dart';
import '../../../projects/presentation/projects_screen.dart';
import '../../../settings/presentation/appearance_sheet.dart';
import '../../../settings/presentation/settings_screen.dart';
import '../../domain/chat_models.dart';
import '../chat_providers.dart';
import 'chat_actions_sheet.dart';

/// The left drawer: brand, new chat, search, conversation list.
class AppDrawer extends ConsumerWidget {
  const AppDrawer({
    super.key,
    required this.activeChatId,
    required this.onNewChat,
    required this.onOpenChat,
    required this.onOpenSearch,
  });

  final String? activeChatId;
  final VoidCallback onNewChat;
  final ValueChanged<String> onOpenChat;
  final VoidCallback onOpenSearch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final l10n = context.l10n;
    final chats = ref.watch(chatSummariesProvider).value ?? const [];
    final groups = groupChats(chats, ref.watch(clockProvider)());

    return Drawer(
      backgroundColor: p.background,
      surfaceTintColor: Colors.transparent,
      width: MediaQuery.sizeOf(context).width * 0.86,
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 12, 4),
              child: Row(
                children: [
                  Text(
                    'Torex AI',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: p.ink,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: onOpenSearch,
                    icon: Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: p.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
              child: _NewChatButton(onTap: onNewChat),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                children: [
                  if (groups.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 20, 8, 0),
                      child: Text(
                        l10n.noChatsBody,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  if (groups.pinned.isNotEmpty) ...[
                    _SectionLabel(text: l10n.pinned, icon: Icons.push_pin_outlined),
                    for (final chat in groups.pinned)
                      _ChatTile(
                        chat: chat,
                        active: chat.id == activeChatId,
                        onTap: () => onOpenChat(chat.id),
                      ),
                  ],
                  if (groups.today.isNotEmpty) ...[
                    _SectionLabel(text: l10n.today),
                    for (final chat in groups.today)
                      _ChatTile(
                        chat: chat,
                        active: chat.id == activeChatId,
                        onTap: () => onOpenChat(chat.id),
                      ),
                  ],
                  if (groups.yesterday.isNotEmpty) ...[
                    _SectionLabel(text: l10n.yesterday),
                    for (final chat in groups.yesterday)
                      _ChatTile(
                        chat: chat,
                        active: chat.id == activeChatId,
                        onTap: () => onOpenChat(chat.id),
                      ),
                  ],
                  if (groups.previous.isNotEmpty) ...[
                    _SectionLabel(text: l10n.older),
                    for (final chat in groups.previous)
                      _ChatTile(
                        chat: chat,
                        active: chat.id == activeChatId,
                        onTap: () => onOpenChat(chat.id),
                      ),
                  ],
                ],
              ),
            ),
            Divider(height: 0.8, color: p.hairline),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
              child: Column(
                children: [
                  _DrawerAction(
                    icon: Icons.folder_outlined,
                    label: l10n.projects,
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const ProjectsScreen(),
                        ),
                      );
                    },
                  ),
                  _DrawerAction(
                    icon: Icons.folder_copy_outlined,
                    label: l10n.folders,
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const FoldersScreen(),
                        ),
                      );
                    },
                  ),
                  _DrawerAction(
                    icon: Icons.bookmark_border_rounded,
                    label: l10n.bookmarksTitle,
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const BookmarksScreen(),
                        ),
                      );
                    },
                  ),
                  _DrawerAction(
                    icon: Icons.receipt_long_outlined,
                    label: l10n.costTitle,
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const CostScreen()),
                      );
                    },
                  ),
                  _DrawerAction(
                    icon: Icons.settings_outlined,
                    label: l10n.settings,
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const SettingsScreen()),
                      );
                    },
                  ),
                  _DrawerAction(
                    icon: Icons.palette_outlined,
                    label: l10n.appearance,
                    onTap: () => AppearanceSheet.show(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerAction extends StatelessWidget {
  const _DrawerAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        minimumSize: const Size(double.infinity, 40),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: p.inkSecondary),
          const SizedBox(width: 12),
          Text(
            label,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w500,
              color: p.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _NewChatButton extends StatelessWidget {
  const _NewChatButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    return Material(
      color: p.ink,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Icon(Icons.edit_outlined, size: 17, color: p.background),
              const SizedBox(width: 10),
              Text(
                l10n.newChat,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: p.background,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.text, this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 16, 10, 6),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: p.inkTertiary),
            const SizedBox(width: 5),
          ],
          Text(
            text.toUpperCase(),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: p.inkTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatTile extends StatelessWidget {
  const _ChatTile({
    required this.chat,
    required this.active,
    required this.onTap,
  });

  final ChatSummary chat;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    final title = chat.title.trim().isEmpty ? l10n.untitled : chat.title;
    return Material(
      color: active ? p.surfaceSunken : Colors.transparent,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        onLongPress: () => ChatActionsSheet.show(context, chat),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              color: active ? p.ink : p.inkSecondary,
              letterSpacing: -0.1,
            ),
          ),
        ),
      ),
    );
  }
}
