import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/widgets/animated_symbol_icon.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/interaction_decoration.dart';
import '../../../../core/widgets/menu_item_surface.dart';
import '../../../../core/widgets/popup_menu_surface.dart';
import '../../../../core/widgets/popup_menu_transition.dart';
import '../../../../core/widgets/settings/compact_switch.dart';
import '../../../../core/widgets/settings/fields.dart';
import '../../../../core/widgets/settings/select.dart';
import '../../domain/image_generation.dart';
import '../../domain/models.dart';
import '../../state/provider.dart';
import 'model_selector.dart';

const _customOption = '__custom__';

/// 聊天输入框工具栏内紧邻文本模型左侧的紧凑绘图模型入口。
/// 浮层阴影、圆角、入场动画、点击外部关闭及字体样式与 [ModelSelector] 保持完全一致。
class ImageGenerationButton extends StatefulWidget {
  const ImageGenerationButton({
    super.key,
    required this.theme,
    required this.assistant,
  });

  final AppTheme theme;
  final AiAssistantProvider assistant;

  static const buttonSize = 28.0;

  @override
  State<ImageGenerationButton> createState() => _ImageGenerationButtonState();
}

class _ImageGenerationButtonState extends State<ImageGenerationButton> {
  final _menu = MenuController();
  final _tapRegionGroup = Object();
  final _customSizeController = TextEditingController();
  int _openRevision = 0;
  bool _customMode = false;
  bool _customInvalid = false;

  static const _edgeGap = 16.0;
  static const _openAiSizes = [
    '1024x1024',
    '1536x1024',
    '1024x1536',
    '1792x1024',
    '1024x1792',
    'auto',
  ];
  static const _geminiRatios = ['1:1', '16:9', '9:16', '4:3', '3:4'];
  static final _sizePattern = RegExp(r'^[1-9]\d*[xX][1-9]\d*$');
  static final _ratioPattern = RegExp(r'^[1-9]\d*:[1-9]\d*$');

  @override
  void dispose() {
    _customSizeController.dispose();
    super.dispose();
  }

  bool _isValidCustom(String value, {required bool isGemini}) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return false;
    return isGemini
        ? _ratioPattern.hasMatch(trimmed)
        : (trimmed.toLowerCase() == 'auto' || _sizePattern.hasMatch(trimmed));
  }

  AiModelService? _resolveLiveService(
    AiAssistantProvider assistant,
    AiImageGenerationConfig config,
  ) {
    final id = config.serviceId;
    if (id == null || id.isEmpty) return null;
    final service = assistant.services.where((s) => s.id == id).firstOrNull;
    if (service == null || !assistant.hasServiceKey(service.id)) return null;
    return service;
  }

  void _syncCustomState(
    AiImageGenerationConfig config, {
    required bool isGemini,
  }) {
    final presets = isGemini ? _geminiRatios : _openAiSizes;
    final current = isGemini ? config.defaultAspectRatio : config.defaultSize;
    final isCustom = !presets.contains(current);
    _customMode = isCustom;
    _customInvalid = false;
    if (isCustom) {
      _customSizeController.text = current;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.assistant,
    builder: (context, _) {
      final theme = widget.theme;
      final assistant = widget.assistant;
      final l10n = context.l10n;
      final zh = l10n.localeName.startsWith('zh');
      final config = assistant.imageGenerationConfig;
      final selectedService = _resolveLiveService(assistant, config);
      final modelExists =
          selectedService != null &&
          config.model.isNotEmpty &&
          selectedService.models.contains(config.model);
      final active = config.enabled && modelExists;
      final isGemini =
          selectedService != null &&
          AiImageGenerationProtocol.fromServiceProtocol(
                selectedService.protocol,
              ) ==
              AiImageGenerationProtocol.googleGemini;
      final sizeLabel = isGemini
          ? config.defaultAspectRatio
          : config.defaultSize;
      final tooltip = active
          ? (zh
                ? '绘图模型：${config.model} · $sizeLabel'
                : 'Image model: ${config.model} · $sizeLabel')
          : config.enabled
          ? (zh ? '绘图模型：${l10n.aiSelectModel}' : 'Image model: ${l10n.aiSelectModel}')
          : (zh ? '绘图模式：已关闭' : 'Image mode: Off');
      final surface = PopupMenuSurface.backgroundColorFor(theme);
      final available = MediaQuery.sizeOf(context);
      final menuWidth = (available.width - _edgeGap * 4).clamp(0.0, 280.0);

      return MenuAnchor(
        controller: _menu,
        clipBehavior: Clip.none,
        alignmentOffset: Offset(-menuWidth - _edgeGap * 2, 0),
        crossAxisUnconstrained: true,
        style: const MenuStyle(
          alignment: AlignmentDirectional.bottomEnd,
          backgroundColor: WidgetStatePropertyAll(Colors.transparent),
          elevation: WidgetStatePropertyAll(0),
          shadowColor: WidgetStatePropertyAll(Colors.transparent),
          surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
          padding: WidgetStatePropertyAll(EdgeInsets.zero),
        ),
        onOpen: () => setState(() {
          _openRevision++;
          _syncCustomState(config, isGemini: isGemini);
        }),
        onClose: () {
          if (mounted) setState(() {});
        },
        menuChildren: [
          // 留白参与碰撞布局，完整保留圆角和双层阴影，避免被窗口/菜单边界裁成黑角。
          Padding(
            padding: const EdgeInsets.all(_edgeGap),
            child: PopupMenuTransition(
              key: ValueKey(_openRevision),
              alignment: Alignment.bottomRight,
              child: SizedBox(
                width: menuWidth,
                child: TapRegion(
                  groupId: _tapRegionGroup,
                  onTapOutside: (_) {
                    if (_menu.isOpen) _menu.close();
                  },
                  child: PopupMenuSurface(
                    theme: theme,
                    borderRadius: AppCornerRadius.settingsPanel,
                    padding: const EdgeInsets.all(14),
                    child: AnimatedSize(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : PopupMenuTransition.duration,
                      curve: InteractionDecoration.animationCurve,
                      alignment: Alignment.topCenter,
                      child: _buildPanel(
                        context,
                        theme: theme,
                        assistant: assistant,
                        zh: zh,
                        config: config,
                        selectedService: selectedService,
                        modelExists: modelExists,
                        isGemini: isGemini,
                        surface: surface,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
        builder: (context, controller, _) => TapRegion(
          groupId: _tapRegionGroup,
          child: AppTooltip(
            message: tooltip,
            child: Semantics(
              label: tooltip,
              button: true,
              child: MenuItemSurface(
                key: const ValueKey('ai-image-gen-button'),
                theme: theme,
                surfaceColor: theme.assistantQueueSurfaceColor,
                backgroundColor: theme.assistantQueueSurfaceColor,
                borderRadius: BorderRadius.circular(
                  ImageGenerationButton.buttonSize / 2,
                ),
                onPressed: () {
                  if (controller.isOpen) {
                    controller.close();
                  } else {
                    controller.open();
                  }
                },
                child: SizedBox(
                  width: ImageGenerationButton.buttonSize,
                  height: ImageGenerationButton.buttonSize,
                  child: Center(
                    child: AnimatedSymbolIcon(
                      Symbols.image_rounded,
                      filled: active,
                      size: 16,
                      color: theme.textColorSecondary,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _buildPanel(
    BuildContext context, {
    required AppTheme theme,
    required AiAssistantProvider assistant,
    required bool zh,
    required AiImageGenerationConfig config,
    required AiModelService? selectedService,
    required bool modelExists,
    required bool isGemini,
    required Color surface,
  }) {
    final presets = isGemini ? _geminiRatios : _openAiSizes;
    final currentValue = isGemini
        ? config.defaultAspectRatio
        : config.defaultSize;
    final dropdownValue = _customMode || !presets.contains(currentValue)
        ? _customOption
        : currentValue;
    // 模型不存在或服务被移除时传 null，触发 ModelSelector 显示「选择模型」。
    final auxiliarySelection = modelExists && selectedService != null
        ? (
            serviceId: selectedService.id,
            model: config.model,
            reasoningEffort: null,
            processingSpeed: null,
          )
        : null;

    void save(AiImageGenerationConfig next) {
      assistant.updateImageGenerationConfig(next);
    }

    Widget fieldRow(String label, Widget control) => Row(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            height: 1.4,
            color: theme.textColorSecondary,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: control,
          ),
        ),
      ],
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                zh ? '绘图模式' : 'Image mode',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  height: 1.4,
                  color: theme.textColorPrimary,
                ),
              ),
            ),
            CompactSettingSwitch(
              controlKey: const ValueKey('composer-image-gen-enabled'),
              theme: theme,
              surface: surface,
              value: config.enabled,
              onChanged: (enabled) => save(config.copyWith(enabled: enabled)),
            ),
          ],
        ),
        if (!config.enabled) ...[
          const SizedBox(height: 6),
          Text(
            zh
                ? '默认关闭，开启后可选择绘图模型。'
                : 'Off by default. Turn on to pick an image model.',
            style: TextStyle(
              fontSize: 12,
              height: 1.4,
              color: theme.textColorTertiary,
            ),
          ),
        ] else ...[
          const SizedBox(height: 12),
          fieldRow(
            zh ? '模型' : 'Model',
            ModelSelector(
              triggerKey: const ValueKey('composer-image-gen-model-selector'),
              theme: theme,
              assistant: assistant,
              auxiliarySelection: auxiliarySelection,
              auxiliaryFollowsChat: false,
              showReasoning: false,
              fieldSurfaceColor: surface,
              dropdownTapRegionGroupId: _tapRegionGroup,
              onAuxiliarySelected: (selection) {
                final nextService = assistant.services
                    .where((s) => s.id == selection.serviceId)
                    .firstOrNull;
                final nextIsGemini =
                    nextService != null &&
                    AiImageGenerationProtocol.fromServiceProtocol(
                          nextService.protocol,
                        ) ==
                        AiImageGenerationProtocol.googleGemini;
                final nextConfig = config.copyWith(
                  serviceId: selection.serviceId,
                  model: selection.model,
                  clearProtocol: true,
                );
                setState(
                  () => _syncCustomState(nextConfig, isGemini: nextIsGemini),
                );
                save(nextConfig);
              },
            ),
          ),
          const SizedBox(height: 10),
          fieldRow(
            isGemini ? (zh ? '比例' : 'Ratio') : (zh ? '尺寸' : 'Size'),
            SettingSelect<String>(
              key: ValueKey(
                'composer-image-gen-size-${isGemini ? 'ratio' : 'px'}',
              ),
              theme: theme,
              surfaceColor: surface,
              dropdownTapRegionGroupId: _tapRegionGroup,
              dropdownWidth: 168,
              value: dropdownValue,
              triggerBuilder: (context, onPressed) {
                final controlBackground = theme.selectControlColorForSurface(
                  surface,
                );
                return MenuItemSurface(
                  theme: theme,
                  borderRadius: AppCornerRadius.full,
                  surfaceColor: controlBackground,
                  backgroundColor: controlBackground,
                  hoverColor: theme.hoverColorForBackground(controlBackground),
                  onPressed: onPressed,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 20),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            dropdownValue == _customOption
                                ? (zh ? '自定义' : 'Custom')
                                : dropdownValue,
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.textColorSecondary,
                            ),
                          ),
                          const SizedBox(width: 3),
                          Icon(
                            Symbols.chevron_right_rounded,
                            size: 16,
                            color: theme.textColorSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
              items: [
                for (final preset in presets)
                  DropdownMenuItem(
                    value: preset,
                    child: Text(
                      preset,
                      style: const TextStyle(fontSize: 13, height: 1.4),
                    ),
                  ),
                DropdownMenuItem(
                  value: _customOption,
                  child: Text(
                    zh ? '自定义' : 'Custom',
                    style: const TextStyle(fontSize: 13, height: 1.4),
                  ),
                ),
              ],
              onChanged: (value) {
                if (value == null) return;
                if (value == _customOption) {
                  setState(() {
                    _customMode = true;
                    if (_customSizeController.text.trim().isEmpty) {
                      _customSizeController.text = currentValue;
                    }
                    _customInvalid = !_isValidCustom(
                      _customSizeController.text,
                      isGemini: isGemini,
                    );
                  });
                  return;
                }
                setState(() {
                  _customMode = false;
                  _customInvalid = false;
                });
                save(
                  isGemini
                      ? config.copyWith(defaultAspectRatio: value)
                      : config.copyWith(defaultSize: value),
                );
              },
            ),
          ),
          if (dropdownValue == _customOption) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 52),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SettingControlledTextField(
                    key: const ValueKey('composer-image-gen-custom-size'),
                    theme: theme,
                    controller: _customSizeController,
                    hasError: _customInvalid,
                    hintText: isGemini ? '16:9' : '1280x720',
                    onChanged: (raw) {
                      final valid = _isValidCustom(raw, isGemini: isGemini);
                      setState(() => _customInvalid = !valid);
                      if (valid) {
                        final value = isGemini
                            ? raw.trim()
                            : raw.trim().toLowerCase();
                        save(
                          isGemini
                              ? config.copyWith(defaultAspectRatio: value)
                              : config.copyWith(defaultSize: value),
                        );
                      }
                    },
                  ),
                  if (_customInvalid) ...[
                    const SizedBox(height: 4),
                    Text(
                      isGemini
                          ? (zh
                                ? '请输入如 16:9 的比例格式'
                                : 'Use ratio format like 16:9')
                          : (zh
                                ? '请输入如 1280x720 或 auto'
                                : 'Use WxH like 1280x720 or auto'),
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ],
    );
  }
}
