import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language_provider.dart';
import '../../../core/storage/preferences.dart';
import '../../../core/theme/app_corner_radius.dart';
import '../../../core/theme/definition.dart';
import '../../../core/theme/material_palette.dart';
import '../../../core/widgets/action_button.dart';
import '../../../core/widgets/app_capsule_slider.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/app_scroll_behavior.dart';
import '../../../core/widgets/app_tooltip.dart';
import '../../../core/widgets/confirmation_dialog.dart';
import '../../../core/widgets/dialog_style.dart';
import '../../../core/widgets/menu_item_surface.dart';
import '../../../core/widgets/popup_menu_option.dart';
import '../../../core/widgets/popup_menu_surface.dart';
import '../../../core/widgets/popup_menu_transition.dart';
import '../../../core/widgets/settings/compact_switch.dart';
import '../../../core/widgets/settings/fields.dart';
import '../../../core/widgets/settings/search_field.dart';
import '../../../core/widgets/settings/select.dart';
import '../../../core/widgets/title_bar_icon_button.dart';
import '../../settings/presentation/widgets/content_layout.dart';
import '../data/lan_device_audio_bridge.dart';
import '../data/speech_aec3.dart';
import '../domain/speech_model.dart';
import '../state/speech_provider.dart';
import 'speech_labels.dart';
import 'speech_model_dialog.dart';

class SpeechChatControls extends StatefulWidget {
  const SpeechChatControls({
    super.key,
    required this.theme,
    required this.speech,
    required this.bindings,
    required this.onChanged,
    required this.compact,
    this.kinds = SpeechModelKind.values,
    this.fieldStyle = false,
    this.hardwareOwnersFor,
    this.onTakeOverHardware,
    this.triggerBuilder,
  });

  final AppTheme theme;
  final SpeechProvider speech;
  final SpeechBindings bindings;
  final ValueChanged<SpeechBindings> onChanged;
  final bool compact;
  final List<SpeechModelKind> kinds;
  final bool fieldStyle;
  final Map<String, ({String id, String title, bool busy})> Function(
    SpeechModelKind kind,
  )?
  hardwareOwnersFor;
  final bool Function(SpeechModelKind kind, String deviceId)?
  onTakeOverHardware;
  final Widget Function(
    BuildContext context,
    VoidCallback toggle,
    SpeechModelKind kind,
  )?
  triggerBuilder;

  @override
  State<SpeechChatControls> createState() => _SpeechChatControlsState();
}

class _SpeechChatControlsState extends State<SpeechChatControls> {
  final _menu = MenuController();
  final _search = TextEditingController();
  static const _kinds = [
    SpeechModelKind.synthesis,
    SpeechModelKind.recognition,
  ];
  final _controllers = {for (final kind in _kinds) kind: MenuController()};
  bool _showingList = false;

  AppTheme get _theme => widget.theme;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String? _boundId(SpeechModelKind kind) => widget.bindings.modelIdFor(kind);

  String? _defaultAvailableHardwareId(SpeechModelKind kind) {
    final devices = widget.speech.listAudioDevices(kind);
    if (devices.isEmpty) return null;
    final preferred =
        devices.where((d) => d.isDefault).firstOrNull ?? devices.first;
    final owners = widget.hardwareOwnersFor?.call(kind) ?? const {};
    return owners.containsKey(preferred.id) ? null : preferred.id;
  }

  void _select(SpeechModelKind kind, SpeechModel? model) {
    if (model != null &&
        (widget.speech.busy ||
            widget.speech.library.modelFor(kind, model.id) == null)) {
      return;
    }
    final bindings = widget.bindings;
    if (model != null) setState(() => _showingList = false);
    if (_boundId(kind) == model?.id) return;
    final hardwareId = model == null ? null : _defaultAvailableHardwareId(kind);
    widget.onChanged(
      bindings.withResetModel(kind, model?.id, hardwareId: hardwareId),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.speech,
    builder: (_, _) => RawMenuAnchorGroup(
      controller: _menu,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          for (final kind in widget.kinds)
            Flexible(
              child: RawMenuAnchor(
                controller: _controllers[kind]!,
                onClose: () {
                  if (mounted) {
                    setState(() {
                      _showingList = false;
                      _search.clear();
                    });
                  }
                },
                overlayBuilder: (context, info) =>
                    _buildPanel(context, info, kind),
                builder: (context, menu, _) {
                  final trigger = _buildTrigger(context, menu, kind);
                  if (widget.compact || widget.fieldStyle) return trigger;
                  return ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: trigger,
                  );
                },
              ),
            ),
        ],
      ),
    ),
  );

  Widget _buildTrigger(
    BuildContext context,
    MenuController menu,
    SpeechModelKind kind,
  ) {
    final l10n = context.l10n;
    final hover = _theme.secondaryTextHoverColor;
    final library = widget.speech.library;
    final model = library.modelFor(kind, _boundId(kind));
    final kindLabel = speechKindLabel(l10n, kind);
    final selectedDeviceId = widget.bindings.hardwareIdFor(kind);
    final owners = widget.hardwareOwnersFor?.call(kind) ?? const {};
    final occupiedBy = selectedDeviceId == null
        ? null
        : owners[selectedDeviceId]?.title;
    final disabled = occupiedBy != null;
    final label = model?.name ?? kindLabel;
    final tooltip = disabled
        ? l10n.speechHardwareOccupiedTooltip(occupiedBy)
        : model == null
        ? kindLabel
        : '$kindLabel · ${model.name}';
    void toggle() => menu.isOpen ? menu.close() : menu.open();
    if (widget.triggerBuilder case final customTrigger?) {
      return customTrigger(context, toggle, kind);
    }
    if (widget.fieldStyle) {
      final background = _theme.selectControlColorForSurface(
        AppDialogStyle.backgroundColor(_theme),
      );
      final fieldLabel =
          model?.name ??
          (kind == .synthesis
              ? l10n.speechNoSynthesis
              : l10n.speechNoRecognition);
      return AppTooltip(
        message: tooltip,
        child: Semantics(
          button: true,
          expanded: menu.isOpen,
          label: tooltip,
          excludeSemantics: true,
          onTap: toggle,
          child: MenuItemSurface(
            key: ValueKey('speech-chat-menu-${kind.name}'),
            theme: _theme,
            backgroundColor: background,
            surfaceColor: background,
            foregroundColor: disabled
                ? _theme.textColorTertiary
                : _theme.textColorSecondary,
            borderRadius: AppCornerRadius.full,
            onPressed: toggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 20),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      model == null
                          ? Symbols.block_rounded
                          : kind == .synthesis
                          ? Symbols.volume_up_rounded
                          : Symbols.mic_rounded,
                      size: 16,
                      fill: 0,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        fieldLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    AnimatedRotation(
                      turns: menu.isOpen ? 0 : -.25,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : PopupMenuTransition.duration,
                      child: const Icon(Symbols.expand_more_rounded, size: 14),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    return AppTooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        expanded: menu.isOpen,
        label: tooltip,
        excludeSemantics: true,
        onTap: toggle,
        child: MenuItemSurface(
          key: ValueKey('speech-chat-menu-${kind.name}'),
          theme: _theme,
          backgroundColor: hover.withValues(alpha: 0),
          surfaceColor: _theme.primary,
          hoverColor: hover,
      borderRadius: AppCornerRadius.full,
          onPressed: toggle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  kind == .synthesis
                      ? Symbols.volume_up_rounded
                      : Symbols.mic_rounded,
                  size: 22,
                  fill: 0,
                  color: disabled
                      ? _theme.textColorTertiary
                      : _theme.textColorSecondary,
                ),
                if (!widget.compact) ...[
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: disabled
                            ? _theme.textColorTertiary
                            : _theme.textColorSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  AnimatedRotation(
                    turns: menu.isOpen ? 0 : -.25,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : PopupMenuTransition.duration,
                    child: Icon(
                      Symbols.expand_more_rounded,
                      size: 14,
                      color: disabled
                          ? _theme.textColorTertiary
                          : _theme.textColorSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPanel(
    BuildContext context,
    RawMenuOverlayInfo info,
    SpeechModelKind kind,
  ) {
    const gap = PopupMenuSurface.fieldAnchorGap;
    final model = _showingList
        ? null
        : widget.speech.library.modelFor(kind, _boundId(kind));
    // 详情面板直接展示全部开关与二级说明，避免在常见窗口高度下出现侧边滚动条。
    final maxPanelHeight = model == null
        ? PopupMenuSurface.searchablePickerMaxHeight
        : 680.0;
    final bounds =
        (const EdgeInsets.all(PopupMenuSurface.verticalInset) +
                MediaQuery.paddingOf(context) +
                MediaQuery.viewInsetsOf(context))
            .deflateRect(Offset.zero & info.overlaySize);
    if (bounds.isEmpty) return const SizedBox.shrink();
    final anchor = info.anchorRect;
    final aboveEdge = (anchor.top - gap).clamp(bounds.top, bounds.bottom);
    final belowEdge = (anchor.bottom + gap).clamp(bounds.top, bounds.bottom);
    final aboveSpace = aboveEdge - bounds.top;
    final belowSpace = bounds.bottom - belowEdge;
    final above = belowSpace < maxPanelHeight && aboveSpace > belowSpace;
    final height = (above ? aboveSpace : belowSpace).clamp(0.0, maxPanelHeight);
    final width = PopupMenuSurface.searchablePickerWidth.clamp(
      0.0,
      bounds.width,
    );
    if (height <
        MediaQuery.textScalerOf(context).scale(model == null ? 110 : 64)) {
      return const SizedBox.shrink();
    }
    return Positioned(
      left: anchor.left.clamp(bounds.left, bounds.right - width),
      width: width,
      top: above ? null : belowEdge,
      bottom: above ? info.overlaySize.height - aboveEdge : null,
      child: TapRegion(
        groupId: info.tapRegionGroupId,
        onTapOutside: (_) => _menu.close(),
        child: Focus(
          autofocus: true,
          onKeyEvent: (_, event) {
            if (event.logicalKey != LogicalKeyboardKey.escape) {
              return KeyEventResult.ignored;
            }
            if (event is KeyDownEvent) _menu.close();
            return KeyEventResult.handled;
          },
          child: PopupMenuTransition(
            alignment: above ? Alignment.bottomLeft : Alignment.topLeft,
            child: PopupMenuSurface(
              key: const ValueKey('speech-chat-panel'),
              theme: _theme,
              borderRadius: AppCornerRadius.settingsPanel,
              padding: EdgeInsets.zero,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: height),
                child: PopupMenuPageTransition(
                  child: _buildPage(context, kind, model),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPage(
    BuildContext context,
    SpeechModelKind kind,
    SpeechModel? model,
  ) {
    final l10n = context.l10n;
    final query = _search.text.trim().toLowerCase();
    return Column(
      key: ValueKey(model?.id),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            model == null ? popupMenuOptionPanelInset : 12,
            8,
            model == null ? popupMenuOptionPanelInset : 12,
            8,
          ),
          child: Row(
            spacing: 8,
            children: [
              if (model != null)
                AppTooltip(
                  message: l10n.back,
                  child: TitleBarIconButton(
                    key: const ValueKey('speech-chat-back'),
                    theme: _theme,
                    isFocused: true,
                    icon: Symbols.arrow_back_rounded,
                    size: 26,
                    iconSize: 16,
                    backgroundColor: PopupMenuSurface.backgroundColorFor(
                      _theme,
                    ),
                    onPressed: () => setState(() => _showingList = true),
                  ),
                ),
              Expanded(
                child: Text(
                  speechKindLabel(l10n, kind),
                  style: AppDialogStyle.fieldTitleStyle(_theme).copyWith(
                    fontWeight: FontWeight.w600,
                    color: _theme.textColorPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (model == null) ...[
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(8, 0, 8, 8),
            child: SettingSearchField(
              fieldKey: const ValueKey('speech-chat-search'),
              theme: _theme,
              controller: _search,
              hintText: l10n.speechSearchModels,
              backgroundColor: _theme.primary,
              onChanged: (_) => setState(() {}),
              onClear: () => setState(_search.clear),
            ),
          ),
        ],
        Flexible(
          child: ScrollbarTheme(
            data: ScrollbarTheme.of(
              context,
            ).copyWith(crossAxisMargin: AppScrollBehavior.scrollbarEdgeInset),
            child: ScrollConfiguration(
              behavior: const AppScrollBehavior(),
              child: SingleChildScrollView(
                key: ValueKey((model?.id, query)),
                primary: false,
                padding: EdgeInsetsDirectional.fromSTEB(
                  model == null ? popupMenuOptionPanelInset : 12,
                  0,
                  model == null ? popupMenuOptionPanelInset : 12,
                  8,
                ),
                child: model == null
                    ? _choices(context, kind, query)
                    : _details(context, model),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _choices(BuildContext context, SpeechModelKind kind, String query) {
    final l10n = context.l10n;
    final library = widget.speech.library;
    final bound = _boundId(kind);
    final boundModel = library.modelFor(kind, bound);
    final models = library.models
        .where(
          (model) =>
              model.kind == kind &&
              (model.available || model.id == bound) &&
              model.name.toLowerCase().contains(query),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: popupMenuOptionSpacing,
      children: [
        buildPopupMenuOption(
          key: ValueKey('speech-chat-none-${kind.name}'),
          theme: _theme,
          leading: const SizedBox.square(
            dimension: 28,
            child: Icon(Symbols.block_rounded, size: 16, fill: 0),
          ),
          title: kind == .synthesis
              ? l10n.speechNoSynthesis
              : l10n.speechNoRecognition,
          description: kind == .synthesis
              ? l10n.speechNoSynthesisSummary
              : l10n.speechNoRecognitionSummary,
          uniformHeight: true,
          borderRadius: AppCornerRadius.settingsPanel,
          selected: bound == null,
          onPressed: () => _select(kind, null),
        ),
        for (final model in models) _modelOption(context, model),
        if (bound != null && boundModel == null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              l10n.speechUnavailableModel,
              style: AppDialogStyle.descriptionStyle(_theme),
            ),
          ),
        if (models.isEmpty && (bound == null || boundModel != null))
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              query.isEmpty ? l10n.speechNoModels : l10n.speechNoMatchingModels,
              style: AppDialogStyle.descriptionStyle(_theme),
            ),
          ),
      ],
    );
  }

  Widget _modelOption(BuildContext context, SpeechModel model) {
    final l10n = context.l10n;
    final selected = _boundId(model.kind) == model.id;
    final description = model.available
        ? speechModelSubtitle(l10n, model)
        : l10n.speechUnavailableModel;
    return buildPopupMenuOption(
      key: ValueKey('speech-chat-model-${model.id}'),
      theme: _theme,
      leading: SpeechModelIcon(
        theme: _theme,
        kind: model.kind,
        size: 28,
        backgroundColor: selected ? _theme.primary : null,
      ),
      title: model.name,
      description: description,
      uniformHeight: true,
      borderRadius: AppCornerRadius.settingsPanel,
      selected: selected,
      next: true,
      onPressed: () => _select(model.kind, model),
    );
  }

  Widget _detailsToggleRow({
    required Key controlKey,
    required String title,
    String? description,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    return MergeSemantics(
      child: Row(
        spacing: 8,
        children: [
          Expanded(
            child: description == null
                ? Text(
                    title,
                    style: AppDialogStyle.fieldTitleStyle(_theme),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        title,
                        style: AppDialogStyle.fieldTitleStyle(_theme),
                      ),
                      Text(
                        description,
                        style: AppDialogStyle.descriptionStyle(_theme),
                      ),
                    ],
                  ),
          ),
          CompactSettingSwitch(
            controlKey: controlKey,
            theme: _theme,
            surface: PopupMenuSurface.backgroundColorFor(_theme),
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _details(BuildContext context, SpeechModel model) {
    final l10n = context.l10n;
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final voice = widget.bindings.voice?.voice ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        SpeechModelInfo(theme: _theme, model: model),
        if (!model.available)
          Text(
            l10n.speechMissingFiles,
            style: AppDialogStyle.descriptionStyle(_theme),
          ),
        _detailsToggleRow(
          controlKey: ValueKey('speech-chat-toggle-${model.kind.name}'),
          title: model.kind == .synthesis
              ? l10n.speechEnableSynthesis
              : l10n.speechEnableRecognition,
          value: widget.bindings.enabledFor(model.kind),
          onChanged: model.available && !widget.speech.busy
              ? (enabled) => widget.onChanged(
                  widget.bindings.withEnabled(model.kind, enabled),
                )
              : null,
        ),
        if (model.available && model.kind == .recognition)
          _detailsToggleRow(
            controlKey: const ValueKey('speech-chat-toggle-echo-cancellation'),
            title: l10n.speechEnableEchoCancellation,
            description: zh
                ? '消除外放回声；下方增强项随此开关生效。'
                : 'Cancels speaker echo; enables WebRTC options below.',
            value: widget.bindings.recognitionEchoCancellation,
            onChanged: !widget.speech.busy
                ? (enabled) => widget.onChanged(
                    widget.bindings.withRecognitionEchoCancellation(enabled),
                  )
                : null,
          ),
        if (model.available && model.kind == .recognition)
          ..._webrtcFeatureToggles(context),
        if (model.available && model.kind == .recognition)
          _detailsToggleRow(
            controlKey: const ValueKey('speech-chat-toggle-denoise'),
            title: l10n.speechEnableDenoise,
            description: zh
                ? '神经人声降噪，适合键盘声等复杂背景噪声。'
                : 'Neural denoising for complex background noise.',
            value: widget.bindings.recognitionDenoise,
            onChanged: !widget.speech.busy
                ? (enabled) => widget.onChanged(
                    widget.bindings.withRecognitionDenoise(enabled),
                  )
                : null,
          ),
        if (model.available && model.kind == .recognition)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppActionButton(
                key: const ValueKey('speech-chat-recognition-settings'),
                theme: _theme,
                surfaceColor: PopupMenuSurface.backgroundColorFor(_theme),
                label: l10n.speechRecognitionSettings,
                icon: Symbols.tune_rounded,
                iconFill: 0,
                iconSize: 15,
                iconSpacing: 5,
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                onPressed: () {
                  _menu.close();
                  unawaited(_editRecognitionSettings(this.context, model));
                },
              ),
              _hardwarePickerButton(context, .recognition),
            ],
          ),
        if (model.available && model.kind == .synthesis)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppActionButton(
                key: const ValueKey('speech-chat-voice-settings'),
                theme: _theme,
                surfaceColor: PopupMenuSurface.backgroundColorFor(_theme),
                label: l10n.speechSynthesisSettings,
                icon: Symbols.tune_rounded,
                iconFill: 0,
                iconSize: 15,
                iconSpacing: 5,
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                onPressed: () {
                  _menu.close();
                  unawaited(_editVoice(this.context, model, voice));
                },
              ),
              _hardwarePickerButton(context, .synthesis),
            ],
          ),
      ],
    );
  }

  List<Widget> _webrtcFeatureToggles(BuildContext context) {
    final prefs = context.watch<AppPreferences?>();
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final hpf =
        prefs?.boolValue(
          WebRtcAec3Library.prefHighPassFilter,
          WebRtcAec3Library.defaultHpfEnabled,
        ) ??
        WebRtcAec3Library.defaultHpfEnabled;
    final agc2 =
        prefs?.boolValue(
          WebRtcAec3Library.prefAgc2,
          WebRtcAec3Library.defaultAgc2Enabled,
        ) ??
        WebRtcAec3Library.defaultAgc2Enabled;
    final ns =
        prefs?.boolValue(
          WebRtcAec3Library.prefNoiseSuppression,
          WebRtcAec3Library.defaultNsEnabled,
        ) ??
        WebRtcAec3Library.defaultNsEnabled;

    void update({bool? nextHpf, bool? nextAgc2, bool? nextNs}) {
      final h = nextHpf ?? hpf;
      final a = nextAgc2 ?? agc2;
      final n = nextNs ?? ns;
      WebRtcAec3Library.configureDefaultFeatures(
        hpfEnabled: h,
        agc2Enabled: a,
        nsEnabled: n,
      );
      if (nextHpf != null) {
        prefs?.setValue(WebRtcAec3Library.prefHighPassFilter, h);
      }
      if (nextAgc2 != null) {
        prefs?.setValue(WebRtcAec3Library.prefAgc2, a);
      }
      if (nextNs != null) {
        prefs?.setValue(WebRtcAec3Library.prefNoiseSuppression, n);
      }
      if (prefs == null) setState(() {});
    }

    final enabled = !widget.speech.busy;
    return [
      _detailsToggleRow(
        controlKey: const ValueKey('speech-chat-toggle-hpf'),
        title: zh ? '高通滤波 (HPF)' : 'High-Pass Filter (HPF)',
        description: zh
            ? '滤除低频震动与喷麦，建议开启。'
            : 'Filters low-frequency rumble and plosives.',
        value: hpf,
        onChanged: enabled ? (v) => update(nextHpf: v) : null,
      ),
      _detailsToggleRow(
        controlKey: const ValueKey('speech-chat-toggle-agc2'),
        title: zh ? '自动增益控制 (AGC2)' : 'Auto Gain Control (AGC2)',
        description: zh
            ? '自动均衡说话音量大小，提升识别稳定性。'
            : 'Balances speaking volume for steadier recognition.',
        value: agc2,
        onChanged: enabled ? (v) => update(nextAgc2: v) : null,
      ),
      _detailsToggleRow(
        controlKey: const ValueKey('speech-chat-toggle-ns'),
        title: zh ? '噪声抑制 (WebRTC NS)' : 'Noise Suppression (WebRTC NS)',
        description: zh
            ? '传统降噪；已开 GTCRN 时建议保持关闭。'
            : 'Classic NS; keep off when GTCRN is enabled.',
        value: ns,
        onChanged: enabled ? (v) => update(nextNs: v) : null,
      ),
    ];
  }

  String _externalDeviceLabel(
    BuildContext context,
    String deviceId,
    String name,
  ) {
    final l10n = context.l10n;
    return LanDeviceAudioBridge.instance.isDeviceOnline(deviceId)
        ? l10n.speechExternalDeviceLabel(name)
        : l10n.speechExternalOfflineDeviceLabel(name);
  }

  String _hardwareDeviceLabel(
    BuildContext context,
    SpeechModelKind kind,
    String? deviceId,
  ) {
    final l10n = context.l10n;
    if (deviceId == null) return l10n.speechNoHardwareDevice;
    final live = widget.speech
        .listAudioDevices(kind)
        .where((d) => d.id == deviceId)
        .firstOrNull;
    if (live != null) {
      return parseLanDeviceAudioId(deviceId) != null
          ? _externalDeviceLabel(context, deviceId, live.name)
          : live.name;
    }
    final known = widget.speech.knownHardwareName(deviceId);
    return known != null && known.isNotEmpty
        ? l10n.speechDisconnectedNamedDevice(known)
        : l10n.speechDisconnectedDevice;
  }

  Widget _hardwarePickerButton(BuildContext context, SpeechModelKind kind) {
    final l10n = context.l10n;
    final selectedId = widget.bindings.hardwareIdFor(kind);
    final deviceLabel = _hardwareDeviceLabel(context, kind, selectedId);
    final owners = widget.hardwareOwnersFor?.call(kind) ?? const {};
    final occupiedBy = selectedId == null ? null : owners[selectedId]?.title;
    return AppTooltip(
      message: occupiedBy != null
          ? l10n.speechHardwareOccupiedTooltip(occupiedBy)
          : '${l10n.speechHardwareDeviceTitle} · $deviceLabel',
      child: AppActionButton(
        key: ValueKey('speech-chat-hardware-${kind.name}'),
        theme: _theme,
        surfaceColor: PopupMenuSurface.backgroundColorFor(_theme),
        label: l10n.speechHardwareDeviceTitle,
        icon: kind == .recognition
            ? Symbols.mic_rounded
            : Symbols.volume_up_rounded,
        iconFill: 0,
        iconSize: 15,
        iconSpacing: 5,
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        onPressed: () {
          _menu.close();
          unawaited(_editHardwareDevice(this.context, kind));
        },
      ),
    );
  }

  Future<void> _editHardwareDevice(
    BuildContext context,
    SpeechModelKind kind,
  ) async {
    final l10n = context.l10n;
    final theme = _theme;
    var devices = widget.speech.listAudioDevices(kind);
    var selectedId = widget.bindings.hardwareIdFor(kind);
    var gain = kind == .recognition
        ? clampSpeechMicGain(widget.bindings.micGain)
        : clampSpeechSynthesisGain(widget.bindings.synthesisGain);
    var refreshing = false;
    var dialogOpen = true;
    var saved = false;
    final result = await showDialog<({String? deviceId, double gain})?>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          final owners = widget.hardwareOwnersFor?.call(kind) ?? const {};
          final surface = AppDialogStyle.backgroundColor(theme);
          final selectedExists =
              selectedId == null || devices.any((d) => d.id == selectedId);
          final items = <DropdownMenuItem<String?>>[
            DropdownMenuItem<String?>(
              value: null,
              child: Text(l10n.speechNoHardwareDevice),
            ),
            for (final device in devices)
              DropdownMenuItem<String?>(
                value: device.id,
                enabled: owners[device.id]?.busy != true,
                child: Text(
                  owners[device.id] != null
                      ? '${owners[device.id]!.busy ? l10n.speechHardwareBusy : l10n.speechHardwareOccupied} · ${device.name}'
                      : parseLanDeviceAudioId(device.id) != null
                      ? _externalDeviceLabel(context, device.id, device.name)
                      : device.isDefault
                      ? '${l10n.speechDefaultDevice} · ${device.name}'
                      : device.name,
                ),
              ),
            if (!selectedExists)
              DropdownMenuItem<String?>(
                value: selectedId,
                enabled: false,
                child: Text(switch (widget.speech.knownHardwareName(
                  selectedId!,
                )) {
                  final name? when name.isNotEmpty =>
                    l10n.speechDisconnectedNamedDevice(name),
                  _ => l10n.speechDisconnectedDevice,
                }),
              ),
          ];
          return AppDialog(
            theme: theme,
            title: l10n.speechHardwareDeviceTitle,
            titleFontWeight: FontWeight.w500,
            constraints: const BoxConstraints(maxWidth: 500),
            contentPadding: const EdgeInsets.fromLTRB(0, 20, 0, 24),
            content: SizedBox(
              width: 500,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 18,
                  children: [
                    Row(
                      spacing: 12,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 4,
                            children: [
                              Text(
                                kind == .recognition
                                    ? l10n.speechHardwareInputFieldTitle
                                    : l10n.speechHardwareOutputFieldTitle,
                                style: AppDialogStyle.fieldTitleStyle(theme),
                              ),
                              Text(
                                kind == .recognition
                                    ? l10n.speechHardwareInputFieldDescription
                                    : l10n.speechHardwareOutputFieldDescription,
                                style: AppDialogStyle.descriptionStyle(theme),
                              ),
                            ],
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 6,
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 200),
                              child: SettingSelect<String?>(
                                key: ValueKey(
                                  'speech-hardware-select-${kind.name}',
                                ),
                                theme: theme,
                                surfaceColor: surface,
                                value: selectedId,
                                dropdownWidth: 320,
                                items: items,
                                onChanged: (value) async {
                                  if (value != null &&
                                      owners[value] != null &&
                                      value != selectedId) {
                                    final owner = owners[value]!;
                                    if (owner.busy) return;
                                    final confirmed = await showAppConfirmation(
                                      context: context,
                                      theme: theme,
                                      actionKey:
                                          'speech-hardware-takeover-confirm',
                                      title: l10n.speechHardwareTakeoverTitle,
                                      description: l10n
                                          .speechHardwareTakeoverMessage(
                                            owner.title,
                                            owner.id,
                                          ),
                                      confirmLabel:
                                          l10n.speechHardwareTakeoverConfirm,
                                    );
                                    if (!dialogOpen ||
                                        !context.mounted ||
                                        confirmed != true) {
                                      return;
                                    }
                                  }
                                  update(() => selectedId = value);
                                },
                              ),
                            ),
                            AppTooltip(
                              message: l10n.speechRefreshDevices,
                              child: MenuItemSurface(
                                key: const ValueKey('speech-hardware-refresh'),
                                theme: theme,
                                backgroundColor: theme.secondaryTextHoverColor
                                    .withValues(alpha: 0),
                                surfaceColor: surface,
                                hoverColor: refreshing
                                    ? theme.secondaryTextHoverColor.withValues(
                                        alpha: 0,
                                      )
                                    : theme.secondaryTextHoverColor,
                                borderRadius: BorderRadius.circular(14),
                                onPressed: refreshing
                                    ? null
                                    : () {
                                        update(() {
                                          refreshing = true;
                                          devices = widget.speech
                                              .listAudioDevices(kind);
                                        });
                                        unawaited(
                                          Future<void>.delayed(
                                            const Duration(milliseconds: 400),
                                          ).then((_) {
                                            if (dialogOpen && context.mounted) {
                                              update(() => refreshing = false);
                                            }
                                          }),
                                        );
                                      },
                                child: SizedBox(
                                  width: 28,
                                  height: 28,
                                  child: Center(
                                    child: refreshing
                                        ? SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              valueColor:
                                                  AlwaysStoppedAnimation<Color>(
                                                    theme.basePrimary,
                                                  ),
                                            ),
                                          )
                                        : Icon(
                                            Symbols.refresh_rounded,
                                            size: 16,
                                            color: theme.textColorSecondary,
                                          ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 6,
                      children: [
                        Row(
                          spacing: 8,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 4,
                                children: [
                                  Text(
                                    kind == .recognition
                                        ? l10n.speechMicGain
                                        : l10n.speechSynthesisGain,
                                    style: AppDialogStyle.fieldTitleStyle(
                                      theme,
                                    ),
                                  ),
                                  Text(
                                    kind == .recognition
                                        ? l10n.speechMicGainDescription
                                        : l10n.speechSynthesisGainDescription,
                                    style: AppDialogStyle.descriptionStyle(
                                      theme,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '${gain.toStringAsFixed(1)}x',
                              style: AppDialogStyle.fieldTitleStyle(theme),
                            ),
                          ],
                        ),
                        AppCapsuleSlider(
                          key: ValueKey(
                            kind == .recognition
                                ? 'speech-mic-gain-slider'
                                : 'speech-synthesis-gain-slider',
                          ),
                          theme: theme,
                          value: ((gain - 0.1) / 2.9).clamp(0.0, 1.0),
                          icon: kind == .recognition
                              ? Symbols.mic_rounded
                              : Symbols.volume_up_rounded,
                          label: kind == .recognition
                              ? l10n.speechMicGain
                              : l10n.speechSynthesisGain,
                          semanticFormatter: (normalized) {
                            final raw =
                                ((0.1 + normalized * 2.9) * 10).round() / 10;
                            final value = kind == .recognition
                                ? clampSpeechMicGain(raw)
                                : clampSpeechSynthesisGain(raw);
                            return '${value.toStringAsFixed(1)}x';
                          },
                          onChanged: (normalized) => update(() {
                            final raw =
                                ((0.1 + normalized * 2.9) * 10).round() / 10;
                            gain = kind == .recognition
                                ? clampSpeechMicGain(raw)
                                : clampSpeechSynthesisGain(raw);
                          }),
                        ),
                      ],
                    ),
                    if (devices.isEmpty)
                      Text(
                        l10n.speechNoAudioDevicesFound,
                        style: AppDialogStyle.descriptionStyle(theme),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              AppActionButton(
                key: const ValueKey('speech-hardware-cancel'),
                theme: theme,
                label: l10n.settingsCancel,
                onPressed: () => Navigator.of(context).pop(),
              ),
              AppActionButton(
                key: const ValueKey('speech-hardware-save'),
                theme: theme,
                label: l10n.speechSave,
                primary: true,
                onPressed: () {
                  saved = true;
                  Navigator.of(context).pop((deviceId: selectedId, gain: gain));
                },
              ),
            ],
          );
        },
      ),
    );
    dialogOpen = false;
    if (!mounted || !saved || result == null) return;
    if (result.deviceId != null) {
      final owners = widget.hardwareOwnersFor?.call(kind) ?? const {};
      if (owners[result.deviceId] case final owner?) {
        if (owner.busy ||
            widget.onTakeOverHardware?.call(kind, result.deviceId!) == false) {
          showAppNotice(
            ScaffoldMessenger.of(this.context),
            l10n.speechHardwareBusyNotice,
          );
          return;
        }
      }
    }
    final updated = widget.bindings.withHardwareIdFor(kind, result.deviceId);
    widget.onChanged(
      kind == .recognition
          ? updated.withMicGain(result.gain)
          : updated.withSynthesisGain(result.gain),
    );
  }

  Future<void> _editRecognitionSettings(
    BuildContext context,
    SpeechModel model,
  ) async {
    final result = await showSpeechRecognitionSettingsDialog(
      context,
      theme: _theme,
      model: model,
      initialContinuous: widget.bindings.continuousRecognition,
      initialVoiceInterrupt: widget.bindings.voiceInterrupt,
      initialWakeWords: widget.bindings.wakeWords,
      initialIdleTimeoutSeconds: widget.bindings.idleTimeoutSeconds,
      initialSendSilenceSeconds: widget.bindings.sendSilenceSeconds,
      initialMinTriggerLength: widget.bindings.minTriggerLength,
      initialInterruptStopsGeneration: widget.bindings.interruptStopsGeneration,
      initialMicGain: widget.bindings.micGain,
      initialIncludeWakeWordInCommand: widget.bindings.includeWakeWordInCommand,
    );
    if (!mounted ||
        result == null ||
        widget.speech.busy ||
        widget.speech.library.modelFor(model.kind, model.id) == null ||
        widget.bindings.recognitionId != model.id) {
      return;
    }
    widget.onChanged(
      widget.bindings
          .withContinuousRecognition(result.continuous)
          .withVoiceInterrupt(result.voiceInterrupt)
          .withWakeWords(result.wakeWords)
          .withIdleTimeoutSeconds(result.idleTimeoutSeconds)
          .withSendSilenceSeconds(result.sendSilenceSeconds)
          .withMinTriggerLength(result.minTriggerLength)
          .withInterruptStopsGeneration(result.interruptStopsGeneration)
          .withMicGain(result.micGain)
          .withIncludeWakeWordInCommand(result.includeWakeWordInCommand),
    );
  }

  Future<void> _editVoice(
    BuildContext context,
    SpeechModel model,
    int current,
  ) async {
    final result = await showSpeechSynthesisSettingsDialog(
      context,
      theme: _theme,
      model: model,
      currentVoice: current,
      initialAutoPlay: widget.bindings.autoPlay,
      initialGain: widget.bindings.synthesisGain,
      initialSpeed: widget.bindings.synthesisSpeed,
      initialFallbackReadBody: widget.bindings.fallbackReadBody,
      speech: widget.speech,
    );
    if (!mounted ||
        result == null ||
        widget.speech.busy ||
        widget.speech.library.modelFor(model.kind, model.id) == null ||
        widget.bindings.voice?.modelId != model.id) {
      return;
    }
    widget.onChanged(
      widget.bindings
          .withVoice((modelId: model.id, voice: result.voice))
          .withAutoPlay(result.autoPlay)
          .withSynthesisGain(result.gain)
          .withSynthesisSpeed(result.speed)
          .withFallbackReadBody(result.fallbackReadBody),
    );
  }
}

Future<
  ({
    int voice,
    bool autoPlay,
    double gain,
    double speed,
    bool fallbackReadBody,
  })?
>
showSpeechSynthesisSettingsDialog(
  BuildContext context, {
  required AppTheme theme,
  required SpeechModel model,
  required int currentVoice,
  required bool initialAutoPlay,
  double initialGain = defaultSpeechSynthesisGain,
  double initialSpeed = defaultSpeechSynthesisSpeed,
  bool initialFallbackReadBody = false,
  SpeechProvider? speech,
}) {
  final l10n = context.l10n;
  var voice = currentVoice < model.voiceCount ? currentVoice : 0;
  var autoPlay = initialAutoPlay;
  var gain = clampSpeechSynthesisGain(initialGain);
  var speed = clampSpeechSynthesisSpeed(initialSpeed);
  var fallbackReadBody = initialFallbackReadBody;
  final previewOwner = Object();
  return showDialog<
        ({
          int voice,
          bool autoPlay,
          double gain,
          double speed,
          bool fallbackReadBody,
        })
      >(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, update) => AppDialog(
            theme: theme,
            title: l10n.speechSynthesisSettings,
            titleFontWeight: FontWeight.w500,
            constraints: const BoxConstraints(maxWidth: 540),
            contentPadding: const EdgeInsets.fromLTRB(0, 20, 0, 24),
            content: SizedBox(
              width: 540,
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [
                    SpeechModelInfo(
                      key: const ValueKey('speech-agent-voice-model-info'),
                      theme: theme,
                      model: model,
                    ),
                    MergeSemantics(
                      child: Row(
                        spacing: 8,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 4,
                              children: [
                                Text(
                                  l10n.speechAutoRead,
                                  style: AppDialogStyle.fieldTitleStyle(theme),
                                ),
                                Text(
                                  l10n.speechAutoReadDescription,
                                  style: AppDialogStyle.descriptionStyle(theme),
                                ),
                              ],
                            ),
                          ),
                          CompactSettingSwitch(
                            controlKey: const ValueKey('speech-chat-auto-read'),
                            theme: theme,
                            surface: AppDialogStyle.backgroundColor(theme),
                            value: autoPlay,
                            onChanged: (value) =>
                                update(() => autoPlay = value),
                          ),
                        ],
                      ),
                    ),
                    MergeSemantics(
                      child: Row(
                        spacing: 8,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 4,
                              children: [
                                Text(
                                  l10n.speechFallbackReadBody,
                                  style: AppDialogStyle.fieldTitleStyle(theme),
                                ),
                                Text(
                                  l10n.speechFallbackReadBodyDescription,
                                  style: AppDialogStyle.descriptionStyle(theme),
                                ),
                              ],
                            ),
                          ),
                          CompactSettingSwitch(
                            controlKey: const ValueKey(
                              'speech-fallback-read-body',
                            ),
                            theme: theme,
                            surface: AppDialogStyle.backgroundColor(theme),
                            value: fallbackReadBody,
                            onChanged: (value) =>
                                update(() => fallbackReadBody = value),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 6,
                      children: [
                        Row(
                          spacing: 8,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 4,
                                children: [
                                  Text(
                                    l10n.speechSynthesisSpeed,
                                    style: AppDialogStyle.fieldTitleStyle(
                                      theme,
                                    ),
                                  ),
                                  Text(
                                    l10n.speechSynthesisSpeedDescription,
                                    style: AppDialogStyle.descriptionStyle(
                                      theme,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '${speed.toStringAsFixed(2)}x',
                              style: AppDialogStyle.fieldTitleStyle(theme),
                            ),
                          ],
                        ),
                        AppCapsuleSlider(
                          key: const ValueKey('speech-synthesis-speed-slider'),
                          theme: theme,
                          value: ((speed - 0.5) / 1.5).clamp(0.0, 1.0),
                          icon: Symbols.speed_rounded,
                          label: l10n.speechSynthesisSpeed,
                          semanticFormatter: (normalized) {
                            final value = clampSpeechSynthesisSpeed(
                              ((0.5 + normalized * 1.5) * 20).round() / 20,
                            );
                            return '${value.toStringAsFixed(2)}x';
                          },
                          onChanged: (normalized) => update(
                            () => speed = clampSpeechSynthesisSpeed(
                              ((0.5 + normalized * 1.5) * 20).round() / 20,
                            ),
                          ),
                        ),
                      ],
                    ),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final scale =
                            MediaQuery.textScalerOf(context).scale(13) / 13;
                        final selectWidth = 220 * scale;
                        const spacing = 8.0;
                        final previewWidth = speech != null ? 72 * scale : 0.0;
                        final inline =
                            constraints.maxWidth >=
                            selectWidth +
                                (speech != null ? spacing + previewWidth : 0) +
                                spacing +
                                180 * scale;
                        final select = Semantics(
                          label: l10n.speechAgentVoiceLabel,
                          child: SpeechVoiceSelect(
                            key: const ValueKey('speech-agent-voice'),
                            theme: theme,
                            model: model,
                            voice: voice,
                            onChanged: (value) {
                              if (value != null && value != voice) {
                                speech?.stopPlayback(previewOwner);
                                update(() => voice = value);
                              }
                            },
                          ),
                        );
                        final preview = speech == null
                            ? null
                            : ListenableBuilder(
                                listenable: speech,
                                builder: (context, _) {
                                  final playing = speech.isPlaying(
                                    previewOwner,
                                  );
                                  return AppActionButton.dialog(
                                    key: const ValueKey(
                                      'speech-agent-voice-preview',
                                    ),
                                    theme: theme,
                                    label: playing
                                        ? l10n.speechStopPlayback
                                        : l10n.speechPreview,
                                    onPressed: playing
                                        ? () =>
                                              speech.stopPlayback(previewOwner)
                                        : speech.busy || speech.hasCapture
                                        ? null
                                        : () => unawaited(() async {
                                            final error = await speech.play(
                                              previewOwner,
                                              speechPreviewTextFor(
                                                l10n,
                                                model.format,
                                              ),
                                              selection: (
                                                modelId: model.id,
                                                voice: voice,
                                              ),
                                              gain: gain,
                                              speed: speed,
                                            );
                                            if (error != null &&
                                                context.mounted) {
                                              showAppNotice(
                                                ScaffoldMessenger.of(context),
                                                speechErrorLabel(l10n, error),
                                              );
                                            }
                                          }()),
                                  );
                                },
                              );
                        final voiceControls = preview == null
                            ? select
                            : Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: spacing,
                                children: [
                                  if (inline)
                                    SizedBox(width: selectWidth, child: select)
                                  else
                                    Expanded(child: select),
                                  preview,
                                ],
                              );
                        final field = SettingsField(
                          theme: theme,
                          title: l10n.speechAgentVoiceLabel,
                          description: l10n.speechAgentVoiceDescription,
                          child: inline ? null : voiceControls,
                        );
                        return inline
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: spacing,
                                children: [
                                  Expanded(child: field),
                                  voiceControls,
                                ],
                              )
                            : field;
                      },
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              AppActionButton.dialog(
                theme: theme,
                label: l10n.settingsCancel,
                onPressed: () => Navigator.pop(context),
              ),
              AppActionButton.dialog(
                key: const ValueKey('speech-agent-save'),
                theme: theme,
                label: l10n.speechSave,
                primary: true,
                onPressed: () => Navigator.pop(context, (
                  voice: voice,
                  autoPlay: autoPlay,
                  gain: gain,
                  speed: speed,
                  fallbackReadBody: fallbackReadBody,
                )),
              ),
            ],
          ),
        ),
      )
      .whenComplete(() => speech?.stopPlayback(previewOwner));
}

Future<
  ({
    bool continuous,
    bool voiceInterrupt,
    List<String> wakeWords,
    int idleTimeoutSeconds,
    double sendSilenceSeconds,
    int minTriggerLength,
    bool interruptStopsGeneration,
    double micGain,
    bool includeWakeWordInCommand,
  })?
>
showSpeechRecognitionSettingsDialog(
  BuildContext context, {
  required AppTheme theme,
  required SpeechModel model,
  required bool initialContinuous,
  bool initialVoiceInterrupt = true,
  required List<String> initialWakeWords,
  int initialIdleTimeoutSeconds = defaultSpeechIdleTimeoutSeconds,
  double initialSendSilenceSeconds = defaultSpeechSendSilenceSeconds,
  int initialMinTriggerLength = defaultSpeechMinTriggerLength,
  bool initialInterruptStopsGeneration = true,
  double initialMicGain = defaultSpeechMicGain,
  bool initialIncludeWakeWordInCommand = true,
}) =>
    showDialog<
      ({
        bool continuous,
        bool voiceInterrupt,
        List<String> wakeWords,
        int idleTimeoutSeconds,
        double sendSilenceSeconds,
        int minTriggerLength,
        bool interruptStopsGeneration,
        double micGain,
        bool includeWakeWordInCommand,
      })
    >(
      context: context,
      builder: (_) => _RecognitionSettingsDialog(
        theme: theme,
        model: model,
        initialContinuous: initialContinuous,
        initialVoiceInterrupt: initialVoiceInterrupt,
        initialWakeWords: initialWakeWords,
        initialIdleTimeoutSeconds: initialIdleTimeoutSeconds,
        initialSendSilenceSeconds: initialSendSilenceSeconds,
        initialMinTriggerLength: initialMinTriggerLength,
        initialInterruptStopsGeneration: initialInterruptStopsGeneration,
        initialMicGain: initialMicGain,
        initialIncludeWakeWordInCommand: initialIncludeWakeWordInCommand,
      ),
    );

class _RecognitionSettingsDialog extends StatefulWidget {
  const _RecognitionSettingsDialog({
    required this.theme,
    required this.model,
    required this.initialContinuous,
    required this.initialVoiceInterrupt,
    required this.initialWakeWords,
    required this.initialIdleTimeoutSeconds,
    required this.initialSendSilenceSeconds,
    required this.initialMinTriggerLength,
    required this.initialInterruptStopsGeneration,
    required this.initialMicGain,
    required this.initialIncludeWakeWordInCommand,
  });

  final AppTheme theme;
  final SpeechModel model;
  final bool initialContinuous;
  final bool initialVoiceInterrupt;
  final List<String> initialWakeWords;
  final int initialIdleTimeoutSeconds;
  final double initialSendSilenceSeconds;
  final int initialMinTriggerLength;
  final bool initialInterruptStopsGeneration;
  final double initialMicGain;
  final bool initialIncludeWakeWordInCommand;

  @override
  State<_RecognitionSettingsDialog> createState() =>
      _RecognitionSettingsDialogState();
}

class _RecognitionSettingsDialogState
    extends State<_RecognitionSettingsDialog> {
  final _controller = TextEditingController();
  late final _timeoutController = TextEditingController(
    text:
        '${widget.initialIdleTimeoutSeconds > 0 ? widget.initialIdleTimeoutSeconds : defaultSpeechIdleTimeoutSeconds}',
  );
  late final _silenceController = TextEditingController(
    text: widget.initialSendSilenceSeconds.toStringAsFixed(1),
  );
  late final _minTriggerController = TextEditingController(
    text: '${widget.initialMinTriggerLength}',
  );
  late bool _continuous = widget.initialContinuous;
  late bool _voiceInterrupt = widget.initialVoiceInterrupt;
  late bool _idleTimeoutEnabled = widget.initialIdleTimeoutSeconds > 0;
  late bool _interruptStopsGeneration = widget.initialInterruptStopsGeneration;
  late final double _micGain = clampSpeechMicGain(widget.initialMicGain);
  late bool _includeWakeWordInCommand = widget.initialIncludeWakeWordInCommand;
  late List<String> _wakeWords = List<String>.from(widget.initialWakeWords);

  @override
  void dispose() {
    _controller.dispose();
    _timeoutController.dispose();
    _silenceController.dispose();
    _minTriggerController.dispose();
    super.dispose();
  }

  int _parsedTimeoutSeconds() {
    if (!_idleTimeoutEnabled) return 0;
    final parsed = int.tryParse(_timeoutController.text.trim());
    if (parsed == null || parsed <= 0) {
      return widget.initialIdleTimeoutSeconds > 0
          ? widget.initialIdleTimeoutSeconds
          : defaultSpeechIdleTimeoutSeconds;
    }
    return parsed;
  }

  double _parsedSendSilenceSeconds() {
    final parsed = double.tryParse(_silenceController.text.trim());
    return parsed == null
        ? widget.initialSendSilenceSeconds
        : clampSpeechSendSilenceSeconds(parsed);
  }

  int _parsedMinTriggerLength() {
    final parsed = int.tryParse(_minTriggerController.text.trim());
    return parsed == null
        ? widget.initialMinTriggerLength
        : clampSpeechMinTriggerLength(parsed);
  }

  void _addWord() {
    final next = normalizeWakeWords([..._wakeWords, _controller.text]);
    _controller.clear();
    setState(() => _wakeWords = next);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = widget.theme;
    return AppDialog(
      theme: theme,
      title: l10n.speechRecognitionSettings,
      titleFontWeight: FontWeight.w500,
      constraints: const BoxConstraints(maxWidth: 540),
      contentPadding: const EdgeInsets.fromLTRB(0, 20, 0, 24),
      content: SizedBox(
        width: 540,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              SpeechModelInfo(
                key: const ValueKey('speech-agent-recognition-model-info'),
                theme: theme,
                model: widget.model,
              ),
              MergeSemantics(
                child: Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          Text(
                            l10n.speechContinuousRecognition,
                            style: AppDialogStyle.fieldTitleStyle(theme),
                          ),
                          Text(
                            l10n.speechContinuousRecognitionDescription,
                            style: AppDialogStyle.descriptionStyle(theme),
                          ),
                        ],
                      ),
                    ),
                    CompactSettingSwitch(
                      controlKey: const ValueKey('speech-chat-continuous'),
                      theme: theme,
                      surface: AppDialogStyle.backgroundColor(theme),
                      value: _continuous,
                      onChanged: (value) => setState(() => _continuous = value),
                    ),
                  ],
                ),
              ),
              IgnorePointer(
                ignoring: !_continuous,
                child: AnimatedOpacity(
                  opacity: _continuous ? 1 : 0.65,
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 160),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 14,
                    children: [
                      MergeSemantics(
                        child: Row(
                          spacing: 8,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 4,
                                children: [
                                  Text(
                                    l10n.speechVoiceInterrupt,
                                    style: AppDialogStyle.fieldTitleStyle(
                                      theme,
                                    ),
                                  ),
                                  Text(
                                    l10n.speechVoiceInterruptDescription,
                                    style: AppDialogStyle.descriptionStyle(
                                      theme,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            CompactSettingSwitch(
                              controlKey: const ValueKey(
                                'speech-voice-interrupt',
                              ),
                              theme: theme,
                              surface: AppDialogStyle.backgroundColor(theme),
                              value: _continuous && _voiceInterrupt,
                              onChanged: _continuous
                                  ? (value) =>
                                        setState(() => _voiceInterrupt = value)
                                  : null,
                            ),
                          ],
                        ),
                      ),
                      MergeSemantics(
                        child: Row(
                          spacing: 8,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 4,
                                children: [
                                  Text(
                                    l10n.speechInterruptStopsGeneration,
                                    style: AppDialogStyle.fieldTitleStyle(
                                      theme,
                                    ),
                                  ),
                                  Text(
                                    l10n.speechInterruptStopsGenerationDescription,
                                    style: AppDialogStyle.descriptionStyle(
                                      theme,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            CompactSettingSwitch(
                              controlKey: const ValueKey(
                                'speech-interrupt-stop-generation',
                              ),
                              theme: theme,
                              surface: AppDialogStyle.backgroundColor(theme),
                              value: _continuous && _interruptStopsGeneration,
                              onChanged: _continuous
                                  ? (value) => setState(
                                      () => _interruptStopsGeneration = value,
                                    )
                                  : null,
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 10,
                        children: [
                          MergeSemantics(
                            child: Row(
                              spacing: 8,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    spacing: 4,
                                    children: [
                                      Text(
                                        l10n.speechIdleTimeout,
                                        style: AppDialogStyle.fieldTitleStyle(
                                          theme,
                                        ),
                                      ),
                                      Text(
                                        l10n.speechIdleTimeoutDescription,
                                        style: AppDialogStyle.descriptionStyle(
                                          theme,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                CompactSettingSwitch(
                                  controlKey: const ValueKey(
                                    'speech-idle-timeout-switch',
                                  ),
                                  theme: theme,
                                  surface: AppDialogStyle.backgroundColor(
                                    theme,
                                  ),
                                  value: _continuous && _idleTimeoutEnabled,
                                  onChanged: _continuous
                                      ? (value) => setState(
                                          () => _idleTimeoutEnabled = value,
                                        )
                                      : null,
                                ),
                              ],
                            ),
                          ),
                          if (_continuous && _idleTimeoutEnabled)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 12,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    spacing: 4,
                                    children: [
                                      Text(
                                        l10n.speechIdleTimeoutDuration,
                                        style: AppDialogStyle.fieldTitleStyle(
                                          theme,
                                        ),
                                      ),
                                      Text(
                                        l10n.speechIdleTimeoutDurationDescription,
                                        style: AppDialogStyle.descriptionStyle(
                                          theme,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                SizedBox(
                                  width: 112,
                                  child: SettingControlledTextField(
                                    key: const ValueKey(
                                      'speech-idle-timeout-input',
                                    ),
                                    theme: theme,
                                    controller: _timeoutController,
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.digitsOnly,
                                    ],
                                    maxLength: 5,
                                    suffixIcon: Padding(
                                      padding: const EdgeInsetsDirectional.only(
                                        end: 10,
                                      ),
                                      child: Center(
                                        widthFactor: 1,
                                        child: Text(
                                          l10n.speechIdleTimeoutUnit,
                                          style:
                                              AppDialogStyle.descriptionStyle(
                                                theme,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 12,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 4,
                              children: [
                                Text(
                                  l10n.speechSendSilence,
                                  style: AppDialogStyle.fieldTitleStyle(theme),
                                ),
                                Text(
                                  l10n.speechSendSilenceDescription,
                                  style: AppDialogStyle.descriptionStyle(theme),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(
                            width: 112,
                            child: SettingControlledTextField(
                              key: const ValueKey('speech-send-silence-input'),
                              theme: theme,
                              controller: _silenceController,
                              enabled: _continuous,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[0-9.]'),
                                ),
                              ],
                              maxLength: 4,
                              suffixIcon: Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  end: 10,
                                ),
                                child: Center(
                                  widthFactor: 1,
                                  child: Text(
                                    l10n.speechIdleTimeoutUnit,
                                    style: AppDialogStyle.descriptionStyle(
                                      theme,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 12,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 4,
                              children: [
                                Text(
                                  l10n.speechMinTriggerLength,
                                  style: AppDialogStyle.fieldTitleStyle(theme),
                                ),
                                Text(
                                  l10n.speechMinTriggerLengthDescription,
                                  style: AppDialogStyle.descriptionStyle(theme),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(
                            width: 112,
                            child: SettingControlledTextField(
                              key: const ValueKey('speech-min-trigger-input'),
                              theme: theme,
                              controller: _minTriggerController,
                              enabled: _continuous,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              maxLength: 2,
                              suffixIcon: Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  end: 10,
                                ),
                                child: Center(
                                  widthFactor: 1,
                                  child: Text(
                                    l10n.speechMinTriggerLengthUnit,
                                    style: AppDialogStyle.descriptionStyle(
                                      theme,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      MergeSemantics(
                        child: Row(
                          spacing: 8,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 4,
                                children: [
                                  Text(
                                    l10n.speechIncludeWakeWord,
                                    style: AppDialogStyle.fieldTitleStyle(
                                      theme,
                                    ),
                                  ),
                                  Text(
                                    l10n.speechIncludeWakeWordDescription,
                                    style: AppDialogStyle.descriptionStyle(
                                      theme,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            CompactSettingSwitch(
                              controlKey: const ValueKey(
                                'speech-include-wake-word',
                              ),
                              theme: theme,
                              surface: AppDialogStyle.backgroundColor(theme),
                              value: _continuous && _includeWakeWordInCommand,
                              onChanged: _continuous
                                  ? (value) => setState(
                                      () => _includeWakeWordInCommand = value,
                                    )
                                  : null,
                            ),
                          ],
                        ),
                      ),
                      SettingsField(
                        theme: theme,
                        title: l10n.speechWakeWords,
                        description: l10n.speechWakeWordsDescription,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 10,
                          children: [
                            Row(
                              spacing: 8,
                              children: [
                                Expanded(
                                  child: SettingControlledTextField(
                                    key: const ValueKey(
                                      'speech-wake-word-input',
                                    ),
                                    theme: theme,
                                    controller: _controller,
                                    enabled: _continuous,
                                    hintText: l10n.speechWakeWordHint,
                                    onSubmitted: _continuous
                                        ? (_) => _addWord()
                                        : null,
                                  ),
                                ),
                                AppActionButton.settings(
                                  key: const ValueKey('speech-wake-word-add'),
                                  theme: theme,
                                  label: l10n.speechAddWakeWord,
                                  onPressed: _continuous ? _addWord : null,
                                ),
                              ],
                            ),
                            if (_wakeWords.isNotEmpty)
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final word in _wakeWords)
                                    _wakeWordChip(
                                      theme,
                                      word,
                                      onRemove: () => setState(
                                        () => _wakeWords = _wakeWords
                                            .where((item) => item != word)
                                            .toList(),
                                      ),
                                    ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        AppActionButton.dialog(
          theme: theme,
          label: l10n.settingsCancel,
          onPressed: () => Navigator.pop(context),
        ),
        AppActionButton.dialog(
          key: const ValueKey('speech-recognition-save'),
          theme: theme,
          label: l10n.speechSave,
          primary: true,
          onPressed: () => Navigator.pop(context, (
            continuous: _continuous,
            voiceInterrupt: _voiceInterrupt,
            wakeWords: _wakeWords,
            idleTimeoutSeconds: _parsedTimeoutSeconds(),
            sendSilenceSeconds: _parsedSendSilenceSeconds(),
            minTriggerLength: _parsedMinTriggerLength(),
            interruptStopsGeneration: _interruptStopsGeneration,
            micGain: _micGain,
            includeWakeWordInCommand: _includeWakeWordInCommand,
          )),
        ),
      ],
    );
  }
}

Widget _wakeWordChip(
  AppTheme theme,
  String word, {
  required VoidCallback onRemove,
}) {
  final chipColor = PopupMenuSurface.backgroundColorFor(theme);
  return DecoratedBox(
    decoration: BoxDecoration(
      color: chipColor,
      borderRadius: AppCornerRadius.full,
    ),
    child: Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(10, 4, 4, 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          Flexible(
            child: Text(
              word,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: theme.textColorPrimary),
            ),
          ),
          MenuItemSurface(
            key: ValueKey('speech-wake-word-remove-$word'),
            theme: theme,
            onPressed: onRemove,
            backgroundColor: chipColor.withValues(alpha: 0),
            surfaceColor: chipColor,
            hoverColor: theme.hoverColorForBackground(chipColor),
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 20,
              height: 20,
              child: Icon(
                Symbols.close,
                size: 13,
                color: theme.textColorSecondary,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
