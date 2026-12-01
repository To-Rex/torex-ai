import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/localization/l10n_ext.dart';
import '../../../../core/providers/app_providers.dart';
import '../../../../core/theme/dimensions.dart';
import '../../../../core/theme/palette.dart';
import '../../../../core/ui/pressable.dart';
import '../../../providers/domain/provider_models.dart';
import '../chat_providers.dart';
import 'model_picker.dart';

/// The message composer. Handles multi-line growth, the send/stop morph and the
/// low-contrast model selector chip.
class ChatComposer extends ConsumerStatefulWidget {
  const ChatComposer({
    super.key,
    required this.onSend,
    this.chatId,
    this.onAttach,
    this.onVoice,
    this.onPrompts,
    this.onToggleSearch,
    this.leading,
    this.onStop,
    this.isStreaming = false,
    this.initialText,
    this.hint,
    this.autofocus = false,
    this.compact = false,
    this.enabled = true,
    this.footerSlot,
  });

  final ValueChanged<String> onSend;

  /// Needed to scope the attachment draft. When null, attaching is hidden.
  final String? chatId;
  final VoidCallback? onAttach;
  final VoidCallback? onVoice;
  final VoidCallback? onPrompts;
  final VoidCallback? onToggleSearch;
  final Widget? leading;
  final VoidCallback? onStop;
  final bool isStreaming;
  final String? initialText;
  final String? hint;
  final bool autofocus;
  final bool compact;
  final bool enabled;
  final Widget? footerSlot;

  @override
  ConsumerState<ChatComposer> createState() => ChatComposerState();
}

class ChatComposerState extends ConsumerState<ChatComposer> {
  late final TextEditingController _controller;
  late final FocusNode _focus;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
    _focus = FocusNode();
    _hasText = _controller.text.trim().isNotEmpty;
    _controller.addListener(_onChanged);
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  void _onChanged() {
    final has = _controller.text.trim().isNotEmpty;
    if (has != _hasText) setState(() => _hasText = has);
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onChanged)
      ..dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Used by the parent to inject text (e.g. a quick-action prompt).
  void setText(String text) {
    _controller
      ..text = text
      ..selection = TextSelection.collapsed(offset: text.length);
    _focus.requestFocus();
  }

  void clear() => _controller.clear();

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty || widget.isStreaming) return;
    HapticFeedback.lightImpact();
    _controller.clear();
    widget.onSend(text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    final sendOnEnter = ref.watch(appSettingsProvider.select((s) => s.sendOnEnter));

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(widget.compact ? 24 : 26),
            border: Border.all(
              color: _focus.hasFocus ? p.hairlineStrong : p.hairline,
              width: _focus.hasFocus ? 1 : 0.9,
            ),
            boxShadow: [
              BoxShadow(
                color: p.isLight
                    ? const Color(0xFF2A2114).withValues(alpha: 0.05)
                    : Colors.black.withValues(alpha: 0.30),
                blurRadius: 22,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(widget.compact ? 24 : 26),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
                  child: TextField(
                    controller: _controller,
                    focusNode: _focus,
                    enabled: widget.enabled,
                    autofocus: widget.autofocus,
                    minLines: 1,
                    maxLines: 7,
                    textInputAction: sendOnEnter && !_isMobile
                        ? TextInputAction.send
                        : TextInputAction.newline,
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.sentences,
                    cursorColor: p.accent,
                    cursorWidth: 1.6,
                    style: TextStyle(
                      fontSize: 16,
                      height: 1.5,
                      color: p.ink,
                      letterSpacing: -0.1,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: widget.hint ?? l10n.composerHint,
                      hintStyle: TextStyle(
                        color: p.inkTertiary,
                        fontSize: 16,
                        height: 1.5,
                      ),
                    ),
                    onSubmitted: sendOnEnter && !_isMobile
                        ? (_) => _submit()
                        : null,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 2, 10, 10),
                  child: Row(
                    children: [
                      _ComposerIconButton(
                        icon: Icons.add_rounded,
                        tooltip: widget.onAttach != null
                            ? l10n.attach
                            : l10n.attachSoon,
                        onTap: widget.onAttach,
                      ),
                      if (widget.onVoice != null) ...[
                        const SizedBox(width: 2),
                        _ComposerIconButton(
                          icon: Icons.mic_none_rounded,
                          tooltip: l10n.voiceInput,
                          onTap: widget.onVoice,
                        ),
                      ],
                      if (widget.onToggleSearch != null) ...[
                        const SizedBox(width: 2),
                        _ComposerIconButton(
                          icon: Icons.public_rounded,
                          tooltip: context.l10n.webSearch,
                          active: ref.watch(
                            appSettingsProvider.select(
                              (s) => s.webSearchEnabled,
                            ),
                          ),
                          onTap: widget.onToggleSearch,
                        ),
                      ],
                      if (widget.onPrompts != null) ...[
                        const SizedBox(width: 2),
                        _ComposerIconButton(
                          icon: Icons.auto_awesome_outlined,
                          tooltip: l10n.promptLibrary,
                          onTap: widget.onPrompts,
                        ),
                      ],
                      const SizedBox(width: 6),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: _ModelChip(chatId: widget.chatId),
                        ),
                      ),
                      if (_hasText && !widget.isStreaming)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Text(
                            l10n.send,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: p.inkTertiary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      _SendButton(
                        isStreaming: widget.isStreaming,
                        enabled:
                            (_hasText || widget.isStreaming) && widget.enabled,
                        onSend: _submit,
                        onStop: widget.onStop,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (widget.footerSlot != null) widget.footerSlot!,
      ],
    );
  }

  bool get _isMobile => Theme.of(context).platform != TargetPlatform.macOS;
}

class _SendButton extends StatelessWidget {
  const _SendButton({
    required this.isStreaming,
    required this.enabled,
    required this.onSend,
    required this.onStop,
  });

  final bool isStreaming;
  final bool enabled;
  final VoidCallback onSend;
  final VoidCallback? onStop;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final active = enabled || isStreaming;
    return Pressable(
      onTap: isStreaming ? onStop : (enabled ? onSend : null),
      scale: 0.9,
      child: AnimatedContainer(
        duration: Motion.base,
        curve: Motion.standard,
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: active ? p.ink : p.surfaceSunken,
          shape: BoxShape.circle,
        ),
        child: AnimatedSwitcher(
          duration: Motion.fast,
          transitionBuilder: (child, animation) =>
              ScaleTransition(scale: animation, child: child),
          child: isStreaming
              ? Icon(
                  Icons.stop_rounded,
                  key: const ValueKey('stop'),
                  size: 20,
                  color: p.background,
                )
              : Icon(
                  Icons.arrow_upward_rounded,
                  key: const ValueKey('send'),
                  size: 20,
                  color: active ? p.background : p.inkTertiary,
                ),
        ),
      ),
    );
  }
}

class _ComposerIconButton extends StatelessWidget {
  const _ComposerIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  /// Highlighted state, used by the web-search toggle.
  final bool active;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: tooltip,
      child: Pressable(
        onTap: onTap,
        scale: 0.9,
        child: Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: active ? p.accent : p.hairline),
            color: active
                ? p.accentSoft
                : (p.isLight ? p.surfaceSunken.withValues(alpha: 0.5) : null),
          ),
          child: Icon(
            icon,
            size: 18,
            color: active ? p.accent : p.inkSecondary,
          ),
        ),
      ),
    );
  }
}

class _ModelChip extends ConsumerWidget {
  const _ModelChip({this.chatId});

  /// When set, the chip reflects the conversation's pinned model so the label
  /// never disagrees with the header or with what the next send will use.
  final String? chatId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final chat = chatId == null
        ? null
        : ref.watch(chatProvider(chatId!)).value;
    final pinned = (chat != null &&
            chat.modelId.isNotEmpty &&
            chat.providerId.isNotEmpty)
        ? ref
              .watch(availableModelsProvider)
              .where(
                (m) =>
                    m.providerId == chat.providerId &&
                    m.modelId == chat.modelId,
              )
              .firstOrNull
        : null;
    final active = pinned ?? ref.watch(activeModelProvider);
    final providers = ref.watch(providersProvider).value ?? const [];
    final keys = ref.watch(providerKeysProvider.notifier);
    final noKey =
        active != null &&
        !keys.hasKey(active.providerId) &&
        !active.allowsKeyless;

    String label = '-';
    IconData icon = Icons.auto_awesome_rounded;
    if (active != null) {
      label = active.displayLabel;
      final provider =
          providers.where((x) => x.id == active.providerId).firstOrNull;
      icon = providerIcon(provider?.kind ?? ProviderKind.custom);
    }

    return Pressable(
      onTap: () => ModelPickerSheet.show(context),
      scale: 0.96,
      child: Container(
        padding: const EdgeInsets.fromLTRB(9, 6, 10, 6),
        decoration: BoxDecoration(
          color: p.surfaceSunken,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: p.hairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: p.inkSecondary),
            const SizedBox(width: 6),
            // Flexible, not a fixed max: a long model id must shrink rather
            // than overflow the pill by a fraction of a pixel.
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: p.inkSecondary,
                  letterSpacing: -0.1,
                ),
              ),
            ),
            if (noKey) ...[
              const SizedBox(width: 5),
              Icon(Icons.key_off_rounded, size: 13, color: p.danger),
            ],
            const SizedBox(width: 2),
            Icon(Icons.expand_more_rounded, size: 15, color: p.inkTertiary),
          ],
        ),
      ),
    );
  }
}

IconData providerIcon(ProviderKind kind) => switch (kind) {
  ProviderKind.deploy => Icons.rocket_launch_outlined,
  ProviderKind.openai => Icons.hub_outlined,
  ProviderKind.anthropic => Icons.auto_awesome_outlined,
  ProviderKind.gemini => Icons.diamond_outlined,
  ProviderKind.custom => Icons.tune_rounded,
};
