import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/database/database_epoch.dart';
import '../../../core/localization/l10n/app_localizations.dart';
import '../../../core/localization/l10n_ext.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/dimensions.dart';
import '../../../core/theme/palette.dart';
import '../../../core/theme/typography.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/surfaces.dart';
import '../../chat/presentation/archive_screen.dart';
import '../../chat/presentation/chat_providers.dart';
import '../../chat/presentation/widgets/model_picker.dart';
import '../../legal/presentation/legal_screens.dart';
import '../../personalization/presentation/style_profile_screen.dart';
import '../../personalization/presentation/style_providers.dart';
import '../../projects/presentation/folders_screen.dart';
import '../../prompts/presentation/prompt_library.dart';
import '../../providers/presentation/providers_screen.dart';
import '../../reports/data/report_repository.dart';
import '../../reports/presentation/report_sheet.dart';
import '../../web_search/data/search_engines.dart';
import '../../web_search/presentation/search_providers.dart';
import '../data/workspace_transfer.dart';
import '../domain/app_settings.dart';
import 'appearance_sheet.dart';
import 'stats_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final p = context.palette;
    final settings = ref.watch(appSettingsProvider);
    final searchKeys = ref.watch(searchKeysProvider.notifier);
    final profile = ref.watch(styleControllerProvider);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(l10n.settingsTitle),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          _SettingsGroup(
            title: l10n.appearance,
            children: [
              _SettingsRow(
                icon: Icons.brightness_6_outlined,
                label: l10n.theme,
                value: _themeLabel(l10n, settings.themeMode),
                onTap: () => AppearanceSheet.show(context),
              ),
              _SettingsRow(
                icon: Icons.translate_rounded,
                label: l10n.language,
                value: _languageLabel(settings.languageCode),
                onTap: () => _showLanguagePicker(context, ref),
              ),
              _SettingsRow(
                icon: Icons.format_size_rounded,
                label: l10n.textSize,
                value: _textSizeLabel(l10n, settings.textSize),
                onTap: () => _showTextSizePicker(context, ref),
              ),
            ],
          ),
          if (ref.watch(providerKeysProvider.notifier).hasDemoKey)
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: p.accentSoft,
                borderRadius: BorderRadius.circular(Radii.md),
                border: Border.all(color: p.accent.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  Icon(Icons.vpn_key_outlined, size: 16, color: p.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      l10n.demoKeyNotice,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.45,
                        color: p.inkSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          _SettingsGroup(
            title: l10n.settingsProviders,
            children: [
              _SettingsRow(
                icon: Icons.hub_outlined,
                label: l10n.providers,
                value: l10n.settingsProvidersSubtitle,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ProvidersScreen()),
                ),
              ),
              _SettingsRow(
                icon: Icons.folder_outlined,
                label: l10n.foldersTitle,
                value: l10n.emptyFoldersBody,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const FoldersScreen()),
                ),
              ),
              _SettingsRow(
                icon: Icons.memory_rounded,
                label: l10n.currentModel,
                value: ref.watch(activeModelProvider)?.displayLabel ?? '-',
                onTap: () => ModelPickerSheet.show(context),
              ),
            ],
          ),
          _SettingsGroup(
            title: l10n.settingsChat,
            children: [
              _SwitchRow(
                icon: Icons.bolt_outlined,
                label: l10n.settingsStreaming,
                subtitle: l10n.settingsStreamingSubtitle,
                value: settings.streaming,
                onChanged: (v) => ref
                    .read(appSettingsProvider.notifier)
                    .update((s) => s.copyWith(streaming: v)),
              ),
              _SwitchRow(
                icon: Icons.timer_outlined,
                label: l10n.settingsShowTimestamps,
                subtitle: l10n.settingsShowTimestampsSubtitle,
                value: settings.showTimestamps,
                onChanged: (v) => ref
                    .read(appSettingsProvider.notifier)
                    .update((s) => s.copyWith(showTimestamps: v)),
              ),
              _SwitchRow(
                icon: Icons.vibration_rounded,
                label: l10n.settingsHaptics,
                subtitle: l10n.settingsHapticsSubtitle,
                value: settings.haptics,
                onChanged: (v) {
                  if (v) HapticFeedback.lightImpact();
                  ref
                      .read(appSettingsProvider.notifier)
                      .update((s) => s.copyWith(haptics: v));
                },
              ),
              _SliderRow(
                icon: Icons.thermostat_rounded,
                label: l10n.settingsTemperature,
                subtitle: l10n.settingsTemperatureSubtitle,
                value: settings.temperature,
                min: 0,
                max: 2,
                display: settings.temperature.toStringAsFixed(1),
                onChanged: (v) => ref
                    .read(appSettingsProvider.notifier)
                    .update((s) => s.copyWith(temperature: v)),
              ),
              _SliderRow(
                icon: Icons.image_outlined,
                label: l10n.imageHistory,
                subtitle: settings.imageHistoryTurns == 0
                    ? l10n.imageHistoryOff
                    : l10n.imageHistorySubtitle,
                value: settings.imageHistoryTurns.toDouble(),
                min: 0,
                max: 6,
                divisions: 6,
                display: settings.imageHistoryTurns == 0
                    ? l10n.imageHistoryOff
                    : '${settings.imageHistoryTurns}',
                onChanged: (v) => ref
                    .read(appSettingsProvider.notifier)
                    .update((s) => s.copyWith(imageHistoryTurns: v.round())),
              ),
              _SliderRow(
                icon: Icons.short_text_rounded,
                label: l10n.settingsMaxTokens,
                subtitle: '',
                value: settings.maxTokens.toDouble(),
                min: 256,
                max: 8192,
                display: '${settings.maxTokens}',
                onChanged: (v) => ref
                    .read(appSettingsProvider.notifier)
                    .update((s) => s.copyWith(maxTokens: v.round())),
              ),
            ],
          ),
          _SettingsGroup(
            title: l10n.general,
            children: [
              _SettingsRow(
                icon: Icons.auto_awesome_outlined,
                label: l10n.promptLibrary,
                value: l10n.promptLibraryHint,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const PromptsScreen()),
                ),
              ),
              _SettingsRow(
                icon: Icons.inventory_2_outlined,
                label: l10n.archiveTitle,
                value: l10n.archiveHint,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ArchiveScreen()),
                ),
              ),
              _SettingsRow(
                icon: Icons.insights_rounded,
                label: l10n.stats,
                value: l10n.statsSubtitle,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const StatsScreen()),
                ),
              ),
            ],
          ),
          _SettingsGroup(
            title: l10n.styleSectionSettings,
            children: [
              _SwitchRow(
                icon: Icons.auto_awesome_rounded,
                label: l10n.styleLearning,
                subtitle: settings.styleLearning
                    ? (profile.isEmpty
                          ? l10n.styleWaitingHeadline
                          : l10n.styleSample(profile.sampleSize))
                    : l10n.styleOffHeadline,
                value: settings.styleLearning,
                onChanged: (v) => _toggleStyle(context, ref, v),
              ),
              _SettingsRow(
                icon: Icons.tune_rounded,
                label: l10n.styleTitle,
                value: profile.isEmpty
                    ? l10n.styleNotEnough
                    : '${profile.traits.length}',
                onTap: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const StyleProfileScreen(),
                    ),
                  );
                  ref.invalidate(styleControllerProvider);
                },
              ),
            ],
          ),
          _SettingsGroup(
            title: l10n.speechSettings,
            children: [
              _SliderRow(
                icon: Icons.speed_rounded,
                label: l10n.speechRate,
                subtitle: l10n.speechRateHint,
                value: settings.speechRate,
                min: 0.25,
                max: 0.9,
                divisions: 13,
                display: '${(settings.speechRate * 2).toStringAsFixed(1)}×',
                onChanged: (v) => ref
                    .read(appSettingsProvider.notifier)
                    .update((s) => s.copyWith(speechRate: v)),
              ),
            ],
          ),
          _SettingsGroup(
            title: l10n.webSearch,
            children: [
              _SwitchRow(
                icon: Icons.public_rounded,
                label: l10n.webSearch,
                subtitle: settings.webSearchEnabled
                    ? l10n.webSearchOn
                    : l10n.webSearchOff,
                value: settings.webSearchEnabled,
                onChanged: (v) => ref
                    .read(appSettingsProvider.notifier)
                    .update((s) => s.copyWith(webSearchEnabled: v)),
              ),
              _SettingsRow(
                icon: Icons.travel_explore_rounded,
                label: l10n.searchEngine,
                value: _engineLabel(settings.searchEngine),
                onTap: () => _showEnginePicker(context, ref),
              ),
              _SettingsRow(
                icon: Icons.key_outlined,
                label: l10n.searchEngineKey,
                value: searchKeys.isUsingBundledKey(settings.searchEngine)
                    ? l10n.demoKeyBadge
                    : (searchKeys.hasKey(settings.searchEngine)
                          ? l10n.keySaved
                          : l10n.keyMissing),
                onTap: () => _editSearchKey(context, ref, settings.searchEngine),
              ),
              if (settings.searchEngine == 'searxng')
                _SettingsRow(
                  icon: Icons.dns_outlined,
                  label: l10n.searchEngineBaseUrl,
                  value: settings.searchBaseUrl.isEmpty
                      ? l10n.searchEngineBaseUrlHint
                      : settings.searchBaseUrl,
                  onTap: () => _editSearchBaseUrl(context, ref),
                ),
              _SliderRow(
                icon: Icons.format_list_numbered_rounded,
                label: l10n.searchResultsCount(settings.searchMaxResults),
                subtitle: l10n.searchEngineHint,
                value: settings.searchMaxResults.toDouble(),
                min: 1,
                max: 10,
                divisions: 9,
                display: '${settings.searchMaxResults}',
                onChanged: (v) => ref
                    .read(appSettingsProvider.notifier)
                    .update((s) => s.copyWith(searchMaxResults: v.round())),
              ),
            ],
          ),
          _SettingsGroup(
            title: l10n.settingsData,
            children: [
              _SettingsRow(
                icon: Icons.ios_share_rounded,
                label: l10n.exportChats,
                value: l10n.exportChatsSubtitle,
                onTap: () => _export(context, ref),
              ),
              _SettingsRow(
                icon: Icons.download_rounded,
                label: l10n.importChats,
                value: l10n.importChatsSubtitle,
                onTap: () => _importJson(context, ref),
              ),
              _SettingsRow(
                icon: Icons.archive_outlined,
                label: l10n.backupZip,
                value: l10n.backupZipSubtitle,
                onTap: () => _backupZip(context, ref),
              ),
              _SettingsRow(
                icon: Icons.settings_backup_restore_rounded,
                label: l10n.restoreTitle,
                value: l10n.restoreConfirmTitle,
                destructive: true,
                onTap: () => _restoreZip(context, ref),
              ),
              _SettingsRow(
                icon: Icons.delete_sweep_outlined,
                label: l10n.clearChats,
                value: l10n.clearChatsSubtitle,
                destructive: true,
                onTap: () => _clearChats(context, ref),
              ),
              _SettingsRow(
                icon: Icons.restart_alt_rounded,
                label: l10n.settingsReset,
                value: l10n.settingsResetBody,
                onTap: () => _reset(context, ref),
              ),
            ],
          ),
          _SettingsGroup(
            title: l10n.about,
            children: [
              _SettingsRow(
                icon: Icons.privacy_tip_outlined,
                label: l10n.privacyPolicy,
                value: l10n.privacyPolicySubtitle,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen()),
                ),
              ),
              _SettingsRow(
                icon: Icons.flag_outlined,
                label: l10n.reportHistory,
                value: l10n.reportFromAnswer,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ReportsScreen()),
                ),
              ),
              _SettingsRow(
                icon: Icons.info_outline_rounded,
                label: l10n.aboutTitle,
                value: l10n.aboutVersion(_version),
                onTap: () => _showAbout(context),
              ),
              _SettingsRow(
                icon: Icons.shield_outlined,
                label: l10n.localOnly,
                value: l10n.localOnlyBody,
                onTap: () {},
              ),
              _SettingsRow(
                icon: Icons.mail_outline_rounded,
                label: l10n.contactSupport,
                value: ReportRepository.supportEmail,
                onTap: () => showModalBottomSheet<void>(
                  context: context,
                  backgroundColor: Colors.transparent,
                  builder: (_) => Padding(
                    padding: const EdgeInsets.all(20),
                    child: Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: p.surfaceElevated,
                        borderRadius: BorderRadius.circular(Radii.lg),
                        border: Border.all(color: p.hairline),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            l10n.contactSupport,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 10),
                          const SelectableText(
                            ReportRepository.supportEmail,
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const SelectableText(
                            ReportRepository.androidSupportEmail,
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 14),
                          OutlinedButton(
                            onPressed: () {
                              unawaited(
                                Clipboard.setData(
                                  const ClipboardData(
                                    text: ReportRepository.supportEmail,
                                  ),
                                ),
                              );
                              Navigator.pop(context);
                              context.showNotice(l10n.copied);
                            },
                            child: Text(l10n.copy),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Center(
            child: Column(
              children: [
                const BrandMark(size: 32),
                const SizedBox(height: 10),
                Text(
                  l10n.aboutMadeIn,
                  style: TextStyle(fontSize: 11.5, color: p.inkTertiary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String get _version => '1.0.0';

  String _themeLabel(AppLocalizations l10n, AppThemeMode mode) => switch (mode) {
    AppThemeMode.light => l10n.themeLight,
    AppThemeMode.dark => l10n.themeDark,
    AppThemeMode.night => l10n.themeNight,
    AppThemeMode.system => l10n.themeSystem,
  };

  String _languageLabel(String code) => switch (code) {
    'ru' => 'Русский',
    'en' => 'English',
    _ => 'O‘zbekcha',
  };

  String _textSizeLabel(AppLocalizations l10n, TextSizePreference size) =>
      switch (size) {
        TextSizePreference.small => l10n.textSizeSmall,
        TextSizePreference.normal => l10n.textSizeDefault,
        TextSizePreference.large => l10n.textSizeLarge,
      };

  Future<void> _showLanguagePicker(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final current = ref.read(appSettingsProvider).languageCode;
    final selected = await AppSheet.show<String>(
      context,
      title: l10n.settingsLanguage,
      subtitle: l10n.settingsLanguageSubtitle,
      builder: (context) => [
        SheetTile(
          icon: Icons.language_rounded,
          label: l10n.languageUz,
          subtitle: 'O‘zbek tili',
          selected: current == 'uz',
          trailing: current == 'uz'
              ? Icon(Icons.check_rounded, size: 18, color: context.palette.accent)
              : null,
          onTap: () => Navigator.pop(context, 'uz'),
        ),
        SheetTile(
          icon: Icons.language_rounded,
          label: l10n.languageRu,
          subtitle: 'Русский язык',
          selected: current == 'ru',
          trailing: current == 'ru'
              ? Icon(Icons.check_rounded, size: 18, color: context.palette.accent)
              : null,
          onTap: () => Navigator.pop(context, 'ru'),
        ),
        SheetTile(
          icon: Icons.language_rounded,
          label: l10n.languageEn,
          subtitle: 'English',
          selected: current == 'en',
          trailing: current == 'en'
              ? Icon(Icons.check_rounded, size: 18, color: context.palette.accent)
              : null,
          onTap: () => Navigator.pop(context, 'en'),
        ),
      ],
    );
    if (selected != null && context.mounted) {
      await ref.read(appSettingsProvider.notifier).setLanguage(selected);
      if (context.mounted) context.showNotice(context.l10n.languageChanged);
    }
  }

  Future<void> _showTextSizePicker(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final current = ref.read(appSettingsProvider).textSize;
    final selected = await AppSheet.show<TextSizePreference>(
      context,
      title: l10n.textSize,
      builder: (context) => [
        for (final size in TextSizePreference.values)
          SheetTile(
            icon: Icons.format_size_rounded,
            label: _textSizeLabel(l10n, size),
            selected: current == size,
            trailing: current == size
                ? Icon(Icons.check_rounded, size: 18, color: context.palette.accent)
                : null,
            onTap: () => Navigator.pop(context, size),
          ),
      ],
    );
    if (selected != null && context.mounted) {
      await ref
          .read(appSettingsProvider.notifier)
          .update((s) => s.copyWith(textSize: selected));
    }
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final json = await ref.read(dataExporterProvider).exportJson();
    if (!context.mounted) return;
    if (json == null) {
      context.showNotice(l10n.exportEmpty);
      return;
    }
    await Clipboard.setData(ClipboardData(text: json));
    if (!context.mounted) return;
    try {
      await SharePlus.instance.share(
        ShareParams(text: json, subject: 'Torex AI export'),
      );
    } on Object {
      if (context.mounted) context.showNotice(l10n.copied);
    }
  }

  String _engineLabel(String id) => switch (id) {
    'brave' => 'Brave Search',
    'searxng' => 'SearXNG',
    _ => 'Tavily',
  };

  Future<void> _showEnginePicker(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final current = ref.read(appSettingsProvider).searchEngine;
    final selected = await AppSheet.show<String>(
      context,
      title: l10n.searchEngine,
      subtitle: l10n.searchEngineHint,
      builder: (context) => [
        for (final engine in SearchEngines.all)
          SheetTile(
            icon: engine.requiresKey
                ? Icons.cloud_outlined
                : Icons.dns_outlined,
            label: engine.label,
            subtitle: engine.requiresKey
                ? (ref
                          .read(searchKeysProvider.notifier)
                          .hasKey(engine.id)
                      ? l10n.keySaved
                      : l10n.keyMissing)
                : l10n.searchEngineBaseUrlHint,
            selected: current == engine.id,
            trailing: current == engine.id
                ? Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: context.palette.accent,
                  )
                : null,
            onTap: () => Navigator.pop(context, engine.id),
          ),
      ],
    );
    if (selected != null && context.mounted) {
      await ref
          .read(appSettingsProvider.notifier)
          .update((s) => s.copyWith(searchEngine: selected));
    }
  }

  Future<void> _editSearchKey(
    BuildContext context,
    WidgetRef ref,
    String engineId,
  ) async {
    final l10n = context.l10n;
    final controller = TextEditingController(
      text: ref.read(searchKeysProvider.notifier).keyFor(engineId) ?? '',
    );
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.searchEngineKey),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: false,
          autocorrect: false,
          style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 13),
          decoration: InputDecoration(
            hintText: l10n.searchEngineKeyHint,
            helperText: l10n.apiKeyStoredSecurely,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    if (save == true) {
      await ref
          .read(searchKeysProvider.notifier)
          .save(engineId, controller.text.trim());
      if (context.mounted) context.showNotice(l10n.keySaved);
    }
    controller.dispose();
  }

  Future<void> _editSearchBaseUrl(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final controller = TextEditingController(
      text: ref.read(appSettingsProvider).searchBaseUrl,
    );
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.searchEngineBaseUrl),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            hintText: l10n.searchEngineBaseUrlHint,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    if (save == true) {
      await ref
          .read(appSettingsProvider.notifier)
          .update((s) => s.copyWith(searchBaseUrl: controller.text.trim()));
      if (context.mounted) context.showNotice(l10n.saved);
    }
    controller.dispose();
  }

  Future<void> _importJson(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    try {
      final picked = await FilePicker.pickFile();
      if (picked == null) return;
      final raw = utf8.decode(await picked.readAsBytes());
      if (!context.mounted) return;

      final result = await WorkspaceTransfer(
        ref.read(databaseProvider),
      ).importJson(raw);
      if (!context.mounted) return;
      if (result.isEmpty) {
        context.showNotice(l10n.importEmpty);
      } else {
        context.showNotice(l10n.importDone(result.chats));
      }
    } on ImportFailure {
      if (context.mounted) {
        context.showNotice(l10n.importInvalid, isError: true);
      }
    } on Object {
      if (context.mounted) {
        context.showNotice(l10n.importFailed, isError: true);
      }
    }
  }

  Future<void> _backupZip(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    try {
      final bytes = await WorkspaceTransfer(
        ref.read(databaseProvider),
      ).exportZip();
      if (!context.mounted) return;
      if (bytes == null) {
        context.showNotice(l10n.exportEmpty);
        return;
      }
      final dir = await getApplicationDocumentsDirectory();
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .split('.')
          .first;
      final file = File('${dir.path}/torex-backup-$stamp.zip');
      await file.writeAsBytes(bytes);
      if (!context.mounted) return;
      context.showNotice(l10n.backupDone);
      final saved = XFile(file.path);
      await SharePlus.instance.share(
        ShareParams(files: [saved], subject: 'Torex AI backup'),
      );
    } on Object {
      if (context.mounted) {
        context.showNotice(l10n.importFailed, isError: true);
      }
    }
  }

  Future<void> _restoreZip(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;

    // A restore replaces the whole workspace, so the confirmation states the
    // consequence in its own words instead of reusing the menu label.
    final ok = await confirmAction(
      context,
      title: l10n.restoreConfirmTitle,
      message: l10n.restoreConfirmBody,
      confirmLabel: l10n.restoreConfirmAction,
      cancelLabel: l10n.cancel,
    );
    if (!ok || !context.mounted) return;

    final picked = await FilePicker.pickFile();
    if (picked == null || !context.mounted) return;

    context.showNotice(l10n.restoring);
    try {
      final bytes = await picked.readAsBytes();
      if (!context.mounted) return;

      await WorkspaceTransfer(
        ref.read(databaseProvider),
      ).importZip(bytes);

      // Reopen the entire provider graph against the restored file. Without
      // this bump the app would keep talking to a closed handle.
      ref.read(databaseEpochProvider.notifier).bump();

      if (!context.mounted) return;
      context.showNotice(l10n.restoreDone);
    } on ImportFailure {
      // The archive was unusable. The old handle is closed by now, so rebuild
      // anyway: the untouched file on disk is what the user should get back.
      ref.read(databaseEpochProvider.notifier).bump();
      if (context.mounted) {
        context.showNotice(l10n.restoreFailed, isError: true);
      }
    } on Object {
      ref.read(databaseEpochProvider.notifier).bump();
      if (context.mounted) {
        context.showNotice(l10n.restoreFailed, isError: true);
      }
    }
  }

  Future<void> _toggleStyle(
    BuildContext context,
    WidgetRef ref,
    bool value,
  ) async {
    final l10n = context.l10n;
    if (!value) {
      // Off deletes, so the confirmation says so plainly.
      final ok = await confirmAction(
        context,
        title: l10n.styleTurnOffTitle,
        message: l10n.styleTurnOffBody,
        confirmLabel: l10n.styleTurnOff,
        cancelLabel: l10n.cancel,
      );
      if (!ok) return;
      await ref.read(styleControllerProvider.notifier).disableAndErase();
    } else {
      await ref.read(styleControllerProvider.notifier).enable();
    }
    if (context.mounted) {
      context.showNotice(value ? l10n.styleEnabled : l10n.styleErased);
    }
  }

  Future<void> _clearChats(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final ok = await confirmAction(
      context,
      title: l10n.clearChatsTitle,
      message: l10n.clearChatsBody,
      confirmLabel: l10n.deleteAll,
      cancelLabel: l10n.cancel,
    );
    if (!ok) return;
    await ref.read(chatRepositoryProvider).deleteAll();
    // The style profile is derived from these chats. Leaving it behind would
    // mean the app still "knows" the reader after they deleted the source.
    await ref
        .read(appSettingsProvider.notifier)
        .update(
          (s) => s.copyWith(styleGuide: '', styleProfileJson: ''),
        );
    ref.invalidate(styleControllerProvider);
    if (context.mounted) context.showNotice(l10n.chatsCleared);
  }

  Future<void> _reset(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final ok = await confirmAction(
      context,
      title: l10n.settingsResetTitle,
      message: l10n.settingsResetBody,
      confirmLabel: l10n.settingsReset,
      cancelLabel: l10n.cancel,
    );
    if (!ok) return;
    await ref.read(appSettingsProvider.notifier).reset();
    if (context.mounted) context.showNotice(l10n.settingsResetDone);
  }

  void _showAbout(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: p.surfaceElevated,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(Radii.xxl),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const BrandMark(size: 44),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Torex AI',
                          style: TextStyle(
                            fontFamily: AppTypography.display,
                            fontSize: 26,
                            letterSpacing: -0.4,
                            color: p.ink,
                          ),
                        ),
                        Text(
                          l10n.aboutVersion(_version),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: p.inkTertiary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  l10n.aboutBody,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.6,
                    color: p.inkSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  l10n.disclaimer,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.5,
                    color: p.inkTertiary,
                  ),
                ),
                const SizedBox(height: 18),
                _AboutLine(
                  icon: Icons.shield_outlined,
                  text: l10n.aboutPrivacy,
                ),
                const _AboutLine(
                  icon: Icons.code_rounded,
                  text: 'Flutter · Drift · Riverpod',
                ),
                _AboutLine(
                  icon: Icons.favorite_outline,
                  text: l10n.aboutMadeIn,
                ),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () => showLicensePage(
                    context: context,
                    applicationName: 'Torex AI',
                    applicationVersion: _version,
                  ),
                  child: Text(l10n.aboutLicenses),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AboutLine extends StatelessWidget {
  const _AboutLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        children: [
          Icon(icon, size: 15, color: p.inkTertiary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12.5, color: p.inkSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
            child: Text(
              title.toUpperCase(),
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.9,
                color: p.inkTertiary,
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(Radii.md),
              border: Border.all(color: p.hairline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(children: children),
          ),
        ],
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Icon(
                icon,
                size: 18,
                color: destructive ? p.danger : p.inkSecondary,
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        color: destructive ? p.danger : p.ink,
                      ),
                    ),
                    if (value.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        value,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: p.inkTertiary,
                        ),
                      ),
                    ],
                  ],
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
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: p.inkSecondary),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    color: p.ink,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 11.5, color: p.inkTertiary),
                  ),
                ],
              ],
            ),
          ),
          Transform.scale(
            scale: 0.82,
            child: Switch(value: value, onChanged: onChanged),
          ),
        ],
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.value,
    required this.min,
    required this.max,
    required this.display,
    required this.onChanged,
    this.divisions,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final double value;
  final double min;
  final double max;
  final String display;
  final ValueChanged<double> onChanged;
  final int? divisions;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
      child: Column(
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: p.inkSecondary),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        color: p.ink,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 1),
                      Text(
                        subtitle,
                        style: TextStyle(fontSize: 11.5, color: p.inkTertiary),
                      ),
                    ],
                  ],
                ),
              ),
              Text(
                display,
                style: TextStyle(
                  fontFamily: AppTypography.mono,
                  fontSize: 12.5,
                  color: p.inkSecondary,
                ),
              ),
            ],
          ),
          Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
