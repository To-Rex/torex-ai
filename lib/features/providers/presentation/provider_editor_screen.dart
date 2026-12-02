import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/failure.dart';
import '../../../core/localization/l10n/app_localizations.dart';
import '../../../core/localization/l10n_ext.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/dimensions.dart';
import '../../../core/theme/palette.dart';
import '../../../core/theme/typography.dart';
import '../../../core/ui/app_button.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/pressable.dart';
import '../../chat/presentation/widgets/chat_composer.dart';
import '../../cost/domain/cost_models.dart';
import '../data/provider_clients.dart';
import '../domain/provider_contract.dart';
import '../domain/provider_models.dart';

/// Create or edit a provider: identity, credentials, headers and models.
class ProviderEditorScreen extends ConsumerStatefulWidget {
  const ProviderEditorScreen({
    super.key,
    required this.provider,
    this.isNew = false,
  });

  final ProviderConfig provider;
  final bool isNew;

  @override
  ConsumerState<ProviderEditorScreen> createState() =>
      _ProviderEditorScreenState();
}

class _ProviderEditorScreenState extends ConsumerState<ProviderEditorScreen> {
  late final TextEditingController _name;
  late final TextEditingController _baseUrl;
  late final TextEditingController _apiKey;
  late final TextEditingController _modelInput;
  late ProviderKind _kind;
  late List<ProviderModel> _models;
  late Map<String, String> _headers;
  late bool _enabled;
  late int _timeout;
  ReasoningEffort? _reasoningEffort;
  bool _showKey = false;
  bool _testing = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final provider = widget.provider;
    _name = TextEditingController(text: provider.name);
    _baseUrl = TextEditingController(text: provider.baseUrl);
    _apiKey = TextEditingController();
    _modelInput = TextEditingController();
    _kind = provider.kind;
    _models = List.of(provider.models);
    _headers = Map.of(provider.headers);
    _enabled = provider.enabled;
    _timeout = provider.timeoutSeconds;
    _reasoningEffort = provider.reasoningEffort;

    if (!widget.isNew) {
      final key = ref.read(providerKeysProvider)[provider.id];
      if (key != null) _apiKey.text = key;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _baseUrl.dispose();
    _apiKey.dispose();
    _modelInput.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final name = _name.text.trim();
    final baseUrl = _baseUrl.text.trim();
    if (name.isEmpty) {
      context.showNotice(l10n.providerNameRequired, isError: true);
      return;
    }
    if (baseUrl.isEmpty && _kind != ProviderKind.custom) {
      context.showNotice(l10n.providerUrlRequired, isError: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final config = widget.provider.copyWith(
        name: name,
        kind: _kind,
        baseUrl: baseUrl.isEmpty ? widget.provider.baseUrl : baseUrl,
        models: _models,
        headers: _headers,
        enabled: _enabled,
        timeoutSeconds: _timeout,
        reasoningEffort: _reasoningEffort,
        clearReasoningEffort: _reasoningEffort == null,
      );
      await ref.read(providerRepositoryProvider).save(config);
      final key = _apiKey.text.trim();
      if (key.isNotEmpty) {
        await ref.read(providerKeysProvider.notifier).save(config.id, key);
      }
      if (mounted) {
        context.showNotice(l10n.providerSaved);
        Navigator.pop(context);
      }
    } on Object catch (error) {
      if (mounted) context.showFailure(error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _test() async {
    final l10n = context.l10n;
    final key = _apiKey.text.trim();
    final isLocal = widget.provider.copyWith(baseUrl: _baseUrl.text.trim()).allowsKeylessRequests;
    if (key.isEmpty && !isLocal) {
      context.showNotice(l10n.providerKeyRequired, isError: true);
      return;
    }
    setState(() => _testing = true);
    try {
      final client = ProviderClientFactory().create(_kind);
      final connection = ProviderConnection(
        id: widget.provider.id,
        kind: _kind.wire,
        baseUrl: _baseUrl.text.trim(),
        apiKey: key,
        headers: {
          ..._headers,
          if (_models.isNotEmpty) 'X-Ping-Model': _models.first.id,
        },
        timeout: Duration(seconds: _timeout),
      );
      await client.ping(
        connection: connection,
        token: CancellationToken(),
      );
      if (mounted) context.showNotice(l10n.connectionSuccess);
    } on Object catch (error) {
      if (mounted) {
        final failure = error is AppFailure ? error : error.toFailure();
        final message = localizeFailure(l10n, failure.kind);
        context.showNotice('${l10n.connectionFailed} · $message', isError: true);
      }
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _delete() async {
    final l10n = context.l10n;
    final ok = await confirmAction(
      context,
      title: l10n.deleteProviderTitle,
      message: l10n.deleteProviderBody(_name.text.trim()),
      confirmLabel: l10n.delete,
      cancelLabel: l10n.cancel,
    );
    if (!ok) return;
    await ref.read(providerKeysProvider.notifier).remove(widget.provider.id);
    await ref.read(providerRepositoryProvider).delete(widget.provider.id);
    if (mounted) {
      context.showNotice(l10n.providerDeleted);
      Navigator.pop(context);
    }
  }

  void _addModel([String? id]) {
    final value = (id ?? _modelInput.text).trim();
    if (value.isEmpty) return;
    if (_models.any((m) => m.id == value)) return;
    setState(() {
      _models = [..._models, ProviderModel(id: value)];
      _modelInput.clear();
    });
  }

  /// Levels offered for this provider: the union across its models, or the
  /// full set when the user typed a reasoning model by hand.
  List<ReasoningEffort> get _availableEfforts {
    final fromModels = <ReasoningEffort>{
      for (final m in _models) ...m.reasoningEfforts,
    };
    if (fromModels.isNotEmpty) {
      return fromModels.toList()
        ..sort((a, b) => a.index.compareTo(b.index));
    }
    if (_kind == ProviderKind.deploy || _kind == ProviderKind.custom) {
      return const [ReasoningEffort.none, ReasoningEffort.low, ReasoningEffort.high, ReasoningEffort.max];
    }
    return const [];
  }

  String _effortLabel(AppLocalizations l10n, ReasoningEffort effort) =>
      switch (effort) {
        ReasoningEffort.none => l10n.reasoningOff,
        ReasoningEffort.low => l10n.reasoningLow,
        ReasoningEffort.medium => l10n.reasoningMedium,
        ReasoningEffort.high => l10n.reasoningHigh,
        ReasoningEffort.max => l10n.reasoningMax,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(widget.isNew ? l10n.newProvider : l10n.editProvider),
        actions: [
          if (!widget.isNew && !widget.provider.builtIn)
            IconButton(
              icon: Icon(Icons.delete_outline_rounded, color: p.danger),
              onPressed: _delete,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
        children: [
          _Section(
            title: l10n.general,
            children: [
              _Field(
                label: l10n.providerName,
                controller: _name,
                hint: l10n.providerNameHint,
              ),
              const SizedBox(height: 14),
              Text(
                l10n.providerType,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: p.inkSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final kind in ProviderKind.values)
                    _KindChip(
                      kind: kind,
                      selected: _kind == kind,
                      label: _kindLabel(l10n, kind),
                      onTap: () => setState(() {
                        _kind = kind;
                        if (kind != ProviderKind.custom &&
                            _baseUrl.text.trim().isEmpty) {
                          _baseUrl.text = _presetUrl(kind);
                        }
                      }),
                    ),
                ],
              ),
            ],
          ),
          _Section(
            title: l10n.apiKey,
            children: [
              TextField(
                controller: _apiKey,
                obscureText: !_showKey,
                autocorrect: false,
                enableSuggestions: false,
                style: const TextStyle(
                  fontFamily: AppTypography.mono,
                  fontSize: 14,
                ),
                decoration: InputDecoration(
                  hintText: l10n.apiKeyHint,
                  suffixIcon: IconButton(
                    icon: Icon(
                      _showKey
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 19,
                    ),
                    onPressed: () => setState(() => _showKey = !_showKey),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.lock_outline_rounded, size: 12, color: p.success),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      l10n.apiKeyStoredSecurely,
                      style: TextStyle(fontSize: 11.5, color: p.inkTertiary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _Field(
                label: l10n.baseUrl,
                controller: _baseUrl,
                hint: l10n.baseUrlHint,
                keyboard: TextInputType.url,
                mono: true,
              ),
            ],
          ),
          _Section(
            title: l10n.providerModels,
            children: [
              Text(
                l10n.providerModelsHint,
                style: TextStyle(fontSize: 12, color: p.inkTertiary),
              ),
              const SizedBox(height: 12),
              for (final model in _models)
                _EditableModelRow(
                  key: ValueKey(model.id),
                  model: model,
                  onChanged: (next) => setState(
                    () => _models = [
                      for (final m in _models) m.id == next.id ? next : m,
                    ],
                  ),
                  onRemove: () => setState(
                    () => _models = _models.where((m) => m.id != model.id).toList(),
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _modelInput,
                      style: const TextStyle(
                        fontFamily: AppTypography.mono,
                        fontSize: 13.5,
                      ),
                      decoration: InputDecoration(hintText: l10n.modelIdHint),
                      onSubmitted: (_) => _addModel(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _AddButton(onTap: _addModel),
                ],
              ),
              if (_kind != ProviderKind.custom &&
                  widget.provider.builtIn &&
                  widget.provider.models.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  l10n.presetModels,
                  style: TextStyle(fontSize: 11.5, color: p.inkTertiary),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final model in widget.provider.models)
                      if (!_models.any((m) => m.id == model.id))
                        Pressable(
                          onTap: () => _addModel(model.id),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: p.surfaceSunken,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: p.hairline),
                            ),
                            child: Text(
                              model.id,
                              style: TextStyle(
                                fontFamily: AppTypography.mono,
                                fontSize: 10.5,
                                color: p.inkSecondary,
                              ),
                            ),
                          ),
                        ),
                  ],
                ),
              ],
            ],
          ),
          _Section(
            title: l10n.customHeaders,
            children: [
              if (_headers.isEmpty)
                Text(
                  l10n.customHeadersHint,
                  style: TextStyle(fontSize: 12, color: p.inkTertiary),
                ),
              for (final entry in _headers.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: Text(
                          entry.key,
                          style: const TextStyle(
                            fontFamily: AppTypography.mono,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text(
                          entry.value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: p.inkSecondary,
                          ),
                        ),
                      ),
                      Pressable(
                        onTap: () => setState(
                          () => _headers = {..._headers}..remove(entry.key),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Icon(
                            Icons.close_rounded,
                            size: 15,
                            color: p.inkTertiary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              TextButton.icon(
                onPressed: () => _addHeader(context),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: Text(l10n.addHeader),
              ),
            ],
          ),
          if (_availableEfforts.isNotEmpty)
            _Section(
              title: l10n.reasoningEffort,
              children: [
                Text(
                  l10n.reasoningEffortHint,
                  style: TextStyle(fontSize: 12, color: p.inkTertiary),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final effort in _availableEfforts)
                      _EffortChip(
                        label: _effortLabel(l10n, effort),
                        selected: _reasoningEffort == effort,
                        onTap: () => setState(
                          () => _reasoningEffort =
                              _reasoningEffort == effort ? null : effort,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          _Section(
            title: l10n.advancedSettings,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.requestTimeout,
                      style: TextStyle(fontSize: 14, color: p.ink),
                    ),
                  ),
                  Text(
                    '$_timeout s',
                    style: TextStyle(
                      fontFamily: AppTypography.mono,
                      fontSize: 13,
                      color: p.inkSecondary,
                    ),
                  ),
                ],
              ),
              Slider(
                value: _timeout.toDouble(),
                min: 15,
                max: 180,
                divisions: 11,
                onChanged: (v) => setState(() => _timeout = v.round()),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.enableProvider,
                      style: TextStyle(fontSize: 14, color: p.ink),
                    ),
                  ),
                  Switch(
                    value: _enabled,
                    onChanged: (v) => setState(() => _enabled = v),
                  ),
                ],
              ),
            ],
          ),
          OutlinedButton.icon(
            onPressed: _testing ? null : _test,
            icon: _testing
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.wifi_tethering_rounded, size: 18),
            label: Text(_testing ? l10n.testing : l10n.testConnection),
          ),
          const SizedBox(height: 12),
          AppButton(
            label: l10n.saveChanges,
            onPressed: _saving ? null : _save,
            loading: _saving,
            icon: Icons.check_rounded,
          ),
        ],
      ),
    );
  }

  String _kindLabel(AppLocalizations l10n, ProviderKind kind) => switch (kind) {
    ProviderKind.deploy => l10n.providerTypeDeploy,
    ProviderKind.openai => l10n.providerTypeOpenai,
    ProviderKind.anthropic => l10n.providerTypeAnthropic,
    ProviderKind.gemini => l10n.providerTypeGemini,
    ProviderKind.custom => l10n.custom,
  };

  String _presetUrl(ProviderKind kind) => switch (kind) {
    ProviderKind.deploy => 'https://api-cdn.deploy.com/api/v1',
    ProviderKind.openai => 'https://api.openai.com/v1',
    ProviderKind.anthropic => 'https://api.anthropic.com/v1',
    ProviderKind.gemini => 'https://generativelanguage.googleapis.com/v1beta',
    ProviderKind.custom => '',
  };

  Future<void> _addHeader(BuildContext context) async {
    final l10n = context.l10n;
    final nameController = TextEditingController();
    final valueController = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.addHeader),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: InputDecoration(labelText: l10n.headerName),
              autofocus: true,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: valueController,
              decoration: InputDecoration(labelText: l10n.headerValue),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.add),
          ),
        ],
      ),
    );
    if (result == true) {
      final name = nameController.text.trim();
      final value = valueController.text.trim();
      if (name.isNotEmpty) {
        setState(() => _headers = {..._headers, name: value});
      }
    }
    nameController.dispose();
    valueController.dispose();
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: p.inkTertiary,
            ),
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.controller,
    this.hint,
    this.keyboard,
    this.mono = false,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboard;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            color: p.inkSecondary,
          ),
        ),
        const SizedBox(height: 7),
        TextField(
          controller: controller,
          keyboardType: keyboard,
          style: TextStyle(
            fontFamily: mono ? AppTypography.mono : null,
            fontSize: mono ? 13.5 : 15,
          ),
          decoration: InputDecoration(hintText: hint),
        ),
      ],
    );
  }
}

class _KindChip extends StatelessWidget {
  const _KindChip({
    required this.kind,
    required this.selected,
    required this.label,
    required this.onTap,
  });

  final ProviderKind kind;
  final bool selected;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      scale: 0.97,
      child: AnimatedContainer(
        duration: Motion.fast,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? p.accentSoft : p.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? p.accent : p.hairline,
            width: selected ? 1.2 : 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              providerIcon(kind),
              size: 14,
              color: selected ? p.accent : p.inkTertiary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? p.accent : p.inkSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A model with its price, editable in place.
///
/// Prices are per model because they differ by an order of magnitude within one
/// provider. Leaving both fields empty means "unknown", which the cost screen
/// shows as tokens only rather than pretending the model is free.
class _EditableModelRow extends StatefulWidget {
  const _EditableModelRow({
    super.key,
    required this.model,
    required this.onChanged,
    required this.onRemove,
  });

  final ProviderModel model;
  final ValueChanged<ProviderModel> onChanged;
  final VoidCallback onRemove;

  @override
  State<_EditableModelRow> createState() => _EditableModelRowState();
}

class _EditableModelRowState extends State<_EditableModelRow> {
  late final TextEditingController _input;
  late final TextEditingController _output;

  @override
  void initState() {
    super.initState();
    final pricing = ModelPricing.tryParse(widget.model.pricingJson);
    _input = TextEditingController(text: _format(pricing?.input));
    _output = TextEditingController(text: _format(pricing?.output));
  }

  @override
  void dispose() {
    _input.dispose();
    _output.dispose();
    super.dispose();
  }

  static String _format(double? value) {
    if (value == null || value <= 0) return '';
    final text = value.toStringAsFixed(4);
    return text.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  }

  void _commit() {
    final input = double.tryParse(_input.text.trim().replaceAll(',', '.'));
    final output = double.tryParse(_output.text.trim().replaceAll(',', '.'));
    final json = ((input ?? 0) <= 0 && (output ?? 0) <= 0)
        ? null
        : '{"in":${input ?? 0},"out":${output ?? 0}}';
    widget.onChanged(
      ProviderModel(
        id: widget.model.id,
        label: widget.model.label,
        reasoning: widget.model.reasoning,
        reasoningEfforts: widget.model.reasoningEfforts,
        serverSearch: widget.model.serverSearch,
        pricingJson: json,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: p.surfaceSunken,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.model.id,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppTypography.mono,
                    fontSize: 12.5,
                  ),
                ),
              ),
              Pressable(
                onTap: widget.onRemove,
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: Icon(
                    Icons.close_rounded,
                    size: 15,
                    color: p.inkTertiary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Row(
              children: [
                Expanded(
                  child: _PriceField(
                    controller: _input,
                    label: l10n.costPricingInput,
                    onChanged: _commit,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _PriceField(
                    controller: _output,
                    label: l10n.costPricingOutput,
                    onChanged: _commit,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      scale: 0.92,
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: p.ink,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(Icons.add_rounded, size: 20, color: p.background),
      ),
    );
  }
}

/// One of the two price boxes in the provider editor.
class _PriceField extends StatelessWidget {
  const _PriceField({
    required this.controller,
    required this.label,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return TextField(
      controller: controller,
      onChanged: onChanged == null ? null : (_) => onChanged!(),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 13),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(fontSize: 11.5, color: p.inkTertiary),
        isDense: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.xs),
          borderSide: BorderSide(color: p.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.xs),
          borderSide: BorderSide(color: p.hairline),
        ),
      ),
    );
  }
}

class _EffortChip extends StatelessWidget {
  const _EffortChip({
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
    return Pressable(
      onTap: onTap,
      scale: 0.96,
      child: AnimatedContainer(
        duration: Motion.fast,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? p.accentSoft : p.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? p.accent : p.hairline,
            width: selected ? 1.2 : 0.8,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? p.accent : p.inkSecondary,
          ),
        ),
      ),
    );
  }
}
