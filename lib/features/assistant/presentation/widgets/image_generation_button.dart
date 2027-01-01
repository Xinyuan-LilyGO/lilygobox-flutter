import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/widgets/animated_symbol_icon.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/dialog_style.dart';
import '../../../../core/widgets/interaction_decoration.dart';
import '../../../../core/widgets/menu_item_surface.dart';
import '../../../../core/widgets/popup_menu_surface.dart';
import '../../../../core/widgets/popup_menu_transition.dart';
import '../../../../core/widgets/settings/compact_switch.dart';
import '../../domain/image_generation.dart';
import '../../domain/models.dart';
import '../../state/provider.dart';
import 'model_brand_icon.dart';
import 'model_selector.dart';

/// 聊天输入框工具栏内紧邻文本模型左侧的紧凑绘图模型入口。
/// 浮层阴影、圆角、入场动画、点击外部关闭及字体样式与 [ModelSelector] 保持完全一致。
class ImageGenerationButton extends StatefulWidget {
  const ImageGenerationButton({
    super.key,
    required this.theme,
    required this.assistant,
    this.fieldSurfaceColor,
  });

  final AppTheme theme;
  final AiAssistantProvider assistant;

  /// 创建等标准弹窗中使用紧凑字段按钮，下方左对齐展开。
  final Color? fieldSurfaceColor;

  static const buttonSize = 28.0;

  @override
  State<ImageGenerationButton> createState() => _ImageGenerationButtonState();
}

class _ImageGenerationButtonState extends State<ImageGenerationButton> {
  final _menu = MenuController();
  final _tapRegionGroup = Object();
  int _openRevision = 0;

  static const _edgeGap = 16.0;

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
      final tooltip = active
          ? (zh ? '绘图模型：${config.model}' : 'Image model: ${config.model}')
          : config.enabled
          ? (zh ? '绘图模型：${l10n.aiSelectModel}' : 'Image model: ${l10n.aiSelectModel}')
          : (zh ? '绘图模式：已关闭' : 'Image mode: Off');
      final surface = PopupMenuSurface.backgroundColorFor(theme);
      final field = widget.fieldSurfaceColor != null;
      if (field) {
        final fieldColor = theme.selectControlColorForSurface(
          widget.fieldSurfaceColor!,
        );
        final fieldLabel = active
            ? config.model
            : config.enabled
            ? l10n.aiSelectModel
            : (zh ? '已关闭' : 'Off');
        return RawMenuAnchor(
          controller: _menu,
          onOpen: () => setState(() => _openRevision++),
          onClose: () {
            if (mounted) setState(() {});
          },
          overlayBuilder: (context, info) => _buildFieldOverlay(
            context,
            info,
            theme: theme,
            assistant: assistant,
            zh: zh,
            config: config,
            selectedService: selectedService,
            modelExists: modelExists,
            surface: surface,
          ),
          builder: (context, controller, _) => AppTooltip(
            message: tooltip,
            child: Semantics(
              label: tooltip,
              button: true,
              child: MenuItemSurface(
                key: const ValueKey('ai-image-gen-button'),
                theme: theme,
                borderRadius: AppCornerRadius.full,
                backgroundColor: fieldColor,
                surfaceColor: fieldColor,
                onPressed: () =>
                    controller.isOpen ? controller.close() : controller.open(),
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
                        active
                            ? IconTheme.merge(
                                data: IconThemeData(
                                  color: theme.textColorSecondary,
                                ),
                                child: ModelBrandIcon(model: config.model),
                              )
                            : AnimatedSymbolIcon(
                                Symbols.image_rounded,
                                filled: false,
                                size: 16,
                                color: theme.textColorSecondary,
                              ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            fieldLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.textColorSecondary,
                            ),
                          ),
                        ),
                        AnimatedRotation(
                          turns: controller.isOpen ? 0 : -.25,
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : PopupMenuTransition.duration,
                          child: Icon(
                            Symbols.expand_more_rounded,
                            size: 14,
                            color: theme.textColorSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }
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
        onOpen: () => setState(() => _openRevision++),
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
                  child: PopupMenuSurface.panel(
                    theme: theme,
                    maxHeight: math.max(0.0, available.height - _edgeGap * 4),
                    topInset: 14,
                    horizontalInset: 14,
                    child: _maybeAnimateSize(
                      context,
                      alignment: Alignment.bottomRight,
                      child: _buildPanel(
                        context,
                        theme: theme,
                        assistant: assistant,
                        zh: zh,
                        config: config,
                        selectedService: selectedService,
                        modelExists: modelExists,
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

  Widget _buildFieldOverlay(
    BuildContext context,
    RawMenuOverlayInfo info, {
    required AppTheme theme,
    required AiAssistantProvider assistant,
    required bool zh,
    required AiImageGenerationConfig config,
    required AiModelService? selectedService,
    required bool modelExists,
    required Color surface,
  }) {
    const inset = PopupMenuSurface.verticalInset;
    const gap = PopupMenuSurface.fieldAnchorGap;
    const preferredHeight = 140.0;
    final bounds =
        (const EdgeInsets.all(inset) +
                MediaQuery.paddingOf(context) +
                MediaQuery.viewInsetsOf(context))
            .deflateRect(Offset.zero & info.overlaySize);
    if (bounds.isEmpty) return const SizedBox.shrink();

    final anchor = info.anchorRect;
    final aboveEdge = (anchor.top - gap).clamp(bounds.top, bounds.bottom);
    final belowEdge = (anchor.bottom + gap).clamp(bounds.top, bounds.bottom);
    final above = aboveEdge - bounds.top;
    final below = bounds.bottom - belowEdge;
    final opensAbove = below < preferredHeight && above > below;
    final width = math.min(bounds.width, 280.0);
    final left = anchor.left.clamp(bounds.left, bounds.right - width);
    return Positioned(
      left: left,
      width: width,
      top: opensAbove ? null : belowEdge,
      bottom: opensAbove ? info.overlaySize.height - aboveEdge : null,
      child: TapRegion(
        groupId: info.tapRegionGroupId,
        onTapOutside: (_) {
          if (_menu.isOpen) _menu.close();
        },
        child: Focus(
          autofocus: true,
          onKeyEvent: (_, event) {
            if (event.logicalKey != LogicalKeyboardKey.escape) {
              return KeyEventResult.ignored;
            }
            if (event is KeyDownEvent) _menu.close();
            return KeyEventResult.handled;
          },
          child: Material(
            type: MaterialType.transparency,
            child: PopupMenuTransition(
              key: ValueKey(_openRevision),
              alignment: opensAbove ? Alignment.bottomLeft : Alignment.topLeft,
              child: PopupMenuSurface.panel(
                theme: theme,
                maxHeight: opensAbove ? above : below,
                topInset: 14,
                horizontalInset: 14,
                child: _maybeAnimateSize(
                  context,
                  alignment: opensAbove
                      ? Alignment.bottomLeft
                      : Alignment.topLeft,
                  child: _buildPanel(
                    context,
                    theme: theme,
                    assistant: assistant,
                    zh: zh,
                    config: config,
                    selectedService: selectedService,
                    modelExists: modelExists,
                    surface: surface,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _maybeAnimateSize(
    BuildContext context, {
    required Alignment alignment,
    required Widget child,
  }) {
    final content = SingleChildScrollView(primary: false, child: child);
    if (MediaQuery.disableAnimationsOf(context)) return content;
    return AnimatedSize(
      duration: PopupMenuTransition.duration,
      curve: InteractionDecoration.animationCurve,
      alignment: alignment,
      child: content,
    );
  }

  Widget _buildPanel(
    BuildContext context, {
    required AppTheme theme,
    required AiAssistantProvider assistant,
    required bool zh,
    required AiImageGenerationConfig config,
    required AiModelService? selectedService,
    required bool modelExists,
    required Color surface,
  }) {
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
        Text(label, style: AppDialogStyle.fieldTitleStyle(theme)),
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    zh ? '绘图模式' : 'Image mode',
                    style: AppDialogStyle.fieldTitleStyle(theme),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    zh ? '开启后可选择绘图模型。' : 'Turn on to pick an image model.',
                    style: AppDialogStyle.descriptionStyle(theme),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            CompactSettingSwitch(
              controlKey: const ValueKey('composer-image-gen-enabled'),
              theme: theme,
              surface: surface,
              value: config.enabled,
              onChanged: (enabled) => save(config.copyWith(enabled: enabled)),
            ),
          ],
        ),
        if (config.enabled) ...[
          const SizedBox(height: 16),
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
                save(
                  config.copyWith(
                    serviceId: selection.serviceId,
                    model: selection.model,
                    clearProtocol: true,
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}
