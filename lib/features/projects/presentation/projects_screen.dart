import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/l10n_ext.dart';
import '../../../core/theme/dimensions.dart';
import '../../../core/theme/palette.dart';
import '../../../core/ui/app_button.dart';
import '../../../core/ui/pressable.dart';
import '../../chat/domain/chat_models.dart';
import '../../chat/presentation/chat_providers.dart';
import '../../chat/presentation/chat_screen.dart';
import '../../chat/presentation/widgets/chat_actions_sheet.dart';
import '../data/project_repository.dart';

export 'folders_screen.dart' show FoldersScreen, foldersProvider;

final projectsProvider = StreamProvider<List<Project>>((ref) {
  return ref.watch(projectRepositoryProvider).watchProjects();
});

final projectChatsProvider =
    StreamProvider.family<List<ChatSummary>, String>((ref, projectId) {
      return ref
          .watch(chatRepositoryProvider)
          .watchProjectChats(projectId);
    });

class ProjectsScreen extends ConsumerWidget {
  const ProjectsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final projectsAsync = ref.watch(projectsProvider);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(l10n.projectsTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            onPressed: () => ProjectEditorSheet.show(context),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: projectsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(child: Text(l10n.somethingWentWrong)),
        data: (projects) {
          if (projects.isEmpty) return _EmptyProjects();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
                child: Text(
                  l10n.projectsSubtitle,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              for (final project in projects)
                _ProjectCard(project: project),
            ],
          );
        },
      ),
    );
  }
}

class _ProjectCard extends ConsumerWidget {
  const _ProjectCard({required this.project});

  final Project project;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final l10n = context.l10n;
    final chats =
        ref.watch(projectChatsProvider(project.id)).value ?? const [];
    final colorIndex = project.color % _projectColors.length;
    final tint = _projectColors[colorIndex];

    return Pressable(
      scale: 0.99,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ProjectDetailScreen(projectId: project.id),
        ),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(color: p.hairline),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: p.isLight ? 0.12 : 0.18),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: tint.withValues(alpha: 0.3)),
              ),
              child: Text(
                project.emoji,
                style: const TextStyle(fontSize: 21),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    project.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.2,
                      color: p.ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    project.description.trim().isEmpty
                        ? l10n.chatsCount(chats.length)
                        : project.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: p.inkTertiary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${chats.length}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                  ),
                ),
                const SizedBox(height: 1),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 15,
                  color: p.hairlineStrong,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyProjects extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final l10n = context.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.folder_open_rounded, size: 34, color: p.inkTertiary),
            const SizedBox(height: 14),
            Text(
              l10n.emptyProjectsTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              l10n.emptyProjectsBody,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 18),
            AppButton(
              label: l10n.newProject,
              onPressed: () => ProjectEditorSheet.show(context),
              expand: false,
              icon: Icons.add_rounded,
            ),
          ],
        ),
      ),
    );
  }
}

class ProjectDetailScreen extends ConsumerWidget {
  const ProjectDetailScreen({super.key, required this.projectId});

  final String projectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final p = context.palette;
    final project = ref.watch(projectProvider(projectId)).value;
    final chats =
        ref.watch(projectChatsProvider(projectId)).value ?? const [];

    if (project == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(l10n.projectNotFound)),
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            Text(project.emoji, style: const TextStyle(fontSize: 16)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                project.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => ProjectEditorSheet.show(context, project: project),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
        children: [
          if (project.description.trim().isNotEmpty) ...[
            Text(
              project.description,
              style: TextStyle(
                fontSize: 14,
                height: 1.55,
                color: p.inkSecondary,
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (project.instructions.trim().isNotEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: p.surfaceSunken,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: p.hairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.tune_rounded,
                        size: 13,
                        color: p.inkTertiary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        l10n.projectInstructions,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.4,
                          color: p.inkTertiary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Text(
                    project.instructions,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.5,
                      color: p.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
          if (chats.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Column(
                children: [
                  Icon(
                    Icons.forum_outlined,
                    size: 28,
                    color: p.inkTertiary,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    l10n.noProjectChats,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            )
          else
            for (final chat in chats)
              Pressable(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ProjectChatScreen(
                      chatId: chat.id,
                      projectId: projectId,
                    ),
                  ),
                ),
                onLongPress: () =>
                    ChatActionsSheet.show(context, chat),
                scale: 0.99,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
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
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 17,
                        color: p.hairlineStrong,
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final chat = await startNewChat(
            ref,
            projectId: projectId,
            title: project.name,
          );
          if (context.mounted) {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ProjectChatScreen(
                  chatId: chat.id,
                  projectId: projectId,
                ),
              ),
            );
          }
        },
        backgroundColor: p.ink,
        foregroundColor: p.background,
        icon: const Icon(Icons.add_rounded, size: 20),
        label: Text(l10n.newChat),
      ),
    );
  }
}

class ProjectChatScreen extends ConsumerWidget {
  const ProjectChatScreen({
    super.key,
    required this.chatId,
    required this.projectId,
  });

  final String chatId;
  final String projectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ChatScreen(
      chatId: chatId,
      onBack: () => Navigator.pop(context),
      onOpenDrawer: () {},
    );
  }
}

/// Create / edit project sheet.
class ProjectEditorSheet extends ConsumerStatefulWidget {
  const ProjectEditorSheet({super.key, this.project});

  final Project? project;

  static Future<void> show(BuildContext context, {Project? project}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ProjectEditorSheet(project: project),
    );
  }

  @override
  ConsumerState<ProjectEditorSheet> createState() => _ProjectEditorSheetState();
}

class _ProjectEditorSheetState extends ConsumerState<ProjectEditorSheet> {
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _instructions;
  late String _emoji;
  late int _color;

  static const _emojis = [
    '✦', '📐', '💡', '📚', '🚀', '🎨', '🧠', '🔬', '💼', '🌱', '⚙️', '📈',
  ];

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.project?.name ?? '');
    _description = TextEditingController(
      text: widget.project?.description ?? '',
    );
    _instructions = TextEditingController(
      text: widget.project?.instructions ?? '',
    );
    _emoji = widget.project?.emoji ?? '✦';
    _color = widget.project?.color ?? 0;
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _instructions.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    if (_name.text.trim().isEmpty) {
      context.showNotice(l10n.projectNameRequired, isError: true);
      return;
    }
    final repo = ref.read(projectRepositoryProvider);
    if (widget.project == null) {
      final project = Project(
        id: 'proj-${DateTime.now().microsecondsSinceEpoch}',
        name: _name.text.trim(),
        description: _description.text.trim(),
        instructions: _instructions.text.trim(),
        emoji: _emoji,
        color: _color,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await repo.save(project);
      if (mounted) {
        context.showNotice(l10n.projectCreated);
        Navigator.pop(context);
      }
    } else {
      await repo.save(
        widget.project!.copyWith(
          name: _name.text.trim(),
          description: _description.text.trim(),
          instructions: _instructions.text.trim(),
          emoji: _emoji,
          color: _color,
        ),
      );
      if (mounted) {
        context.showNotice(l10n.projectUpdated);
        Navigator.pop(context);
      }
    }
  }

  Future<void> _delete() async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.deleteProjectTitle),
        content: Text(l10n.deleteProjectBody(widget.project!.name)),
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
      await ref.read(projectRepositoryProvider).delete(widget.project!.id);
      if (mounted) {
        context.showNotice(l10n.projectDeleted);
        Navigator.pop(context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        decoration: BoxDecoration(
          color: p.surfaceElevated,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(Radii.xxl),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
            child: Column(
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
                  widget.project == null ? l10n.createProject : l10n.editProject,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _name,
                  autofocus: widget.project == null,
                  decoration: InputDecoration(
                    labelText: l10n.projectName,
                    hintText: l10n.projectNameHint,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _description,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: l10n.projectDescription,
                    hintText: l10n.projectDescriptionHint,
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _instructions,
                  maxLines: 4,
                  decoration: InputDecoration(
                    labelText: l10n.projectInstructions,
                    hintText: l10n.projectInstructionsHint,
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  l10n.projectEmoji,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: p.inkSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final emoji in _emojis)
                      Pressable(
                        onTap: () => setState(() => _emoji = emoji),
                        child: Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _emoji == emoji
                                ? p.accentSoft
                                : p.surfaceSunken,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _emoji == emoji
                                  ? p.accent
                                  : Colors.transparent,
                            ),
                          ),
                          child: Text(
                            emoji,
                            style: const TextStyle(fontSize: 18),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  l10n.projectColor,
                  style: TextStyle(fontSize: 12.5, color: p.inkSecondary),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (var i = 0; i < _projectColors.length; i++)
                      Pressable(
                        onTap: () => setState(() => _color = i),
                        child: Container(
                          width: 30,
                          height: 30,
                          margin: const EdgeInsets.only(right: 10),
                          decoration: BoxDecoration(
                            color: _projectColors[i],
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _color == i
                                  ? p.ink
                                  : Colors.transparent,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    if (widget.project != null) ...[
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _delete,
                          icon: const Icon(Icons.delete_outline, size: 17),
                          label: Text(l10n.delete),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: p.danger,
                            side: BorderSide(
                              color: p.danger.withValues(alpha: 0.3),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      flex: 2,
                      child: AppButton(
                        label: l10n.save,
                        onPressed: _save,
                        icon: Icons.check_rounded,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const _projectColors = [
  Color(0xFFD98324),
  Color(0xFF14795C),
  Color(0xFF5056C9),
  Color(0xFFBD3D5C),
  Color(0xFF6B7280),
  Color(0xFF2D7D9A),
];
