import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../core/localization/l10n_ext.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/dimensions.dart';
import '../../../core/theme/palette.dart';
import '../../../core/ui/app_button.dart';
import '../../../core/ui/pressable.dart';
import '../data/prompt_repository.dart';

final promptRepositoryProvider = Provider<PromptRepository>((ref) {
  final db = ref.watch(databaseProvider);
  return PromptRepository(db);
});

final promptsProvider = StreamProvider<List<PromptTemplate>>((ref) {
  return ref.watch(promptRepositoryProvider).watch();
});

final promptCategoryProvider = StateProvider<String>((ref) => 'all');

/// Chooses a saved prompt to insert into the composer.
///
/// Returns the chosen template, or null when dismissed.
class PromptLibrarySheet extends ConsumerStatefulWidget {
  const PromptLibrarySheet({super.key});

  static Future<PromptTemplate?> show(BuildContext context) {
    return showModalBottomSheet<PromptTemplate>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const PromptLibrarySheet(),
    );
  }

  @override
  ConsumerState<PromptLibrarySheet> createState() => _PromptLibrarySheetState();
}

class _PromptLibrarySheetState extends ConsumerState<PromptLibrarySheet> {
  late final TextEditingController _search;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _search = TextEditingController();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final prompts = ref.watch(promptsProvider).value ?? const [];
    final category = ref.watch(promptCategoryProvider);

    final filtered = prompts.where((prompt) {
      final matchesCategory =
          category == 'all' || prompt.category == category;
      final matchesQuery =
          _query.isEmpty ||
          prompt.title.toLowerCase().contains(_query.toLowerCase()) ||
          prompt.body.toLowerCase().contains(_query.toLowerCase());
      return matchesCategory && matchesQuery;
    }).toList();

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      decoration: BoxDecoration(
        color: p.surfaceElevated,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(Radii.xxl),
        ),
        border: Border.all(color: p.hairline, width: 0.8),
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
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.promptLibrary,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          l10n.promptLibraryHint,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => _edit(context, ref, null),
                    icon: const Icon(Icons.add_rounded, size: 22),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                controller: _search,
                onChanged: (value) => setState(() => _query = value.trim()),
                decoration: InputDecoration(
                  hintText: l10n.search,
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 34,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  _CategoryChip(
                    label: l10n.all,
                    selected: category == 'all',
                    onTap: () => ref
                        .read(promptCategoryProvider.notifier)
                        .state = 'all',
                  ),
                  _CategoryChip(
                    label: l10n.categoryGeneral,
                    selected: category == 'general',
                    onTap: () => ref
                        .read(promptCategoryProvider.notifier)
                        .state = 'general',
                  ),
                  _CategoryChip(
                    label: l10n.categoryCode,
                    selected: category == 'code',
                    onTap: () => ref
                        .read(promptCategoryProvider.notifier)
                        .state = 'code',
                  ),
                  _CategoryChip(
                    label: l10n.categoryWriting,
                    selected: category == 'writing',
                    onTap: () => ref
                        .read(promptCategoryProvider.notifier)
                        .state = 'writing',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                children: [
                  for (final prompt in filtered)
                    _PromptTile(
                      prompt: prompt,
                      onUse: () async {
                        await ref
                            .read(promptRepositoryProvider)
                            .recordUse(prompt.id);
                        if (context.mounted) Navigator.pop(context, prompt);
                      },
                      onEdit: () => _edit(context, ref, prompt),
                      onDelete: () => _delete(context, ref, prompt),
                    ),
                  if (filtered.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(28),
                      child: Center(
                        child: Text(
                          l10n.noResults,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    PromptTemplate? existing,
  ) async {
    final result = await showDialog<PromptTemplate>(
      context: context,
      builder: (_) => _PromptEditorDialog(existing: existing),
    );
    if (result == null) return;
    await ref.read(promptRepositoryProvider).save(result);
    if (context.mounted) context.showNotice(context.l10n.promptSaved);
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    PromptTemplate prompt,
  ) async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.deletePromptTitle),
        content: Text(l10n.deletePromptBody(prompt.title)),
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
      await ref.read(promptRepositoryProvider).delete(prompt.id);
      if (context.mounted) context.showNotice(l10n.promptDeleted);
    }
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Pressable(
        onTap: onTap,
        scale: 0.96,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? p.accentSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(
              color: selected ? p.accent : p.hairline,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? p.accent : p.inkSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _PromptTile extends StatelessWidget {
  const _PromptTile({
    required this.prompt,
    required this.onUse,
    required this.onEdit,
    required this.onDelete,
  });

  final PromptTemplate prompt;
  final VoidCallback onUse;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onUse,
      onLongPress: onEdit,
      scale: 0.99,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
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
                Expanded(
                  child: Text(
                    prompt.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: p.ink,
                    ),
                  ),
                ),
                if (prompt.useCount > 0)
                  Text(
                    '${prompt.useCount}',
                    style: TextStyle(fontSize: 11, color: p.inkTertiary),
                  ),
                Pressable(
                  onTap: onDelete,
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
            const SizedBox(height: 3),
            Text(
              prompt.body.replaceAll('\n', ' ').trim(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: p.inkSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PromptEditorDialog extends StatefulWidget {
  const _PromptEditorDialog({this.existing});

  final PromptTemplate? existing;

  @override
  State<_PromptEditorDialog> createState() => _PromptEditorDialogState();
}

class _PromptEditorDialogState extends State<_PromptEditorDialog> {
  late final TextEditingController _title;
  late final TextEditingController _body;
  late String _category;
  String? _error;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.existing?.title ?? '');
    _body = TextEditingController(text: widget.existing?.body ?? '');
    _category = widget.existing?.category ?? 'general';
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(
        widget.existing == null ? l10n.newPrompt : l10n.editPrompt,
      ),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _title,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: l10n.promptTitle,
                  errorText: _error,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _body,
                minLines: 4,
                maxLines: 8,
                decoration: InputDecoration(
                  labelText: l10n.promptBody,
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: InputDecoration(labelText: l10n.promptCategory),
                items: [
                  DropdownMenuItem(
                    value: 'general',
                    child: Text(l10n.categoryGeneral),
                  ),
                  DropdownMenuItem(
                    value: 'code',
                    child: Text(l10n.categoryCode),
                  ),
                  DropdownMenuItem(
                    value: 'writing',
                    child: Text(l10n.categoryWriting),
                  ),
                ],
                onChanged: (value) =>
                    setState(() => _category = value ?? 'general'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () {
            final title = _title.text.trim();
            final body = _body.text.trim();
            if (title.isEmpty) {
              setState(() => _error = l10n.promptTitleRequired);
              return;
            }
            if (body.isEmpty) {
              setState(() => _error = l10n.promptBodyRequired);
              return;
            }
            Navigator.pop(
              context,
              PromptTemplate(
                id:
                    widget.existing?.id ??
                    'prompt-${DateTime.now().microsecondsSinceEpoch}',
                title: title,
                body: body,
                category: _category,
                useCount: widget.existing?.useCount ?? 0,
                builtIn: widget.existing?.builtIn ?? false,
              ),
            );
          },
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

/// Full-page library used from Settings.
class PromptsScreen extends ConsumerWidget {
  const PromptsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final prompts = ref.watch(promptsProvider).value ?? const [];
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(l10n.promptLibrary),
      ),
      body: prompts.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(l10n.nothingHere),
                  const SizedBox(height: 12),
                  AppButton(
                    label: l10n.newPrompt,
                    onPressed: () => PromptLibrarySheet.show(context),
                    expand: false,
                  ),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                for (final prompt in prompts)
                  _PromptTile(
                    prompt: prompt,
                    onUse: () => PromptLibrarySheet.show(context),
                    onEdit: () => PromptLibrarySheet.show(context),
                    onDelete: () => ref
                        .read(promptRepositoryProvider)
                        .delete(prompt.id),
                  ),
              ],
            ),
    );
  }
}
