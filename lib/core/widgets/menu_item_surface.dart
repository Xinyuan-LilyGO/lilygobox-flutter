/*
 * @Description: 统一菜单和设置控件的选中配色、悬停渐变与点击波纹。
 */

import 'package:material_ui/material_ui.dart';

import '../theme/app_corner_radius.dart';
import '../theme/definition.dart';
import '../theme/material_palette.dart';
import 'interaction_decoration.dart';

/// 设置菜单与侧栏入口共用的交互表面。
///
/// 选中颜色优先于悬停颜色；默认禁止重复选中，下拉项可允许点击收起。
class MenuItemSurface extends StatefulWidget {
  const MenuItemSurface({
    super.key,
    required this.theme,
    required this.onPressed,
    required this.child,
    this.isSelected = false,
    this.disableWhenSelected = true,
    this.backgroundColor,
    this.surfaceColor,
    this.hoverColor,
    this.selectedColor,
    this.selectedHoverColor,
    this.splashColor,
    this.highlightColor,
    this.inkAboveChild = false,
    this.foregroundColor,
    this.hoverForegroundColor,
    this.border,
    this.borderRadius = AppCornerRadius.compactControl,
  });

  /// 设置输入控件的配色与边框；交互和颜色过渡仍由同一组件处理。
  factory MenuItemSurface.control({
    Key? key,
    required AppTheme theme,
    required VoidCallback? onPressed,
    required Widget child,
    bool showBorder = true,
  }) => MenuItemSurface(
    key: key,
    theme: theme,
    onPressed: onPressed,
    backgroundColor: theme.primary.withValues(alpha: 0.74),
    hoverColor: theme.secondaryTextHoverColor,
    border: showBorder
        ? Border.all(color: theme.dividerColor.withValues(alpha: 0.28))
        : null,
    borderRadius: AppCornerRadius.actionButton,
    child: child,
  );

  static const animationDuration = InteractionDecoration.animationDuration;
  static const animationCurve = InteractionDecoration.animationCurve;

  static bool isHoveredOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_MenuItemHover>()?.hovered ??
      false;

  final AppTheme theme;
  final VoidCallback? onPressed;
  final Widget child;
  final bool isSelected;
  final bool disableWhenSelected;
  final Color? backgroundColor;
  final Color? surfaceColor;
  final Color? hoverColor;

  /// 局部控件可加强选中对比度，默认仍沿用设置导航的选中颜色。
  final Color? selectedColor;

  /// 已选中且允许再次点击时（`disableWhenSelected: false`）的悬停底色；
  /// 传入后已选中项悬停保持选中态色系与前景色，不回退到未选中悬停色。
  final Color? selectedHoverColor;

  /// 特色卡片可指定与自身底色匹配的点击反馈。
  final Color? splashColor;
  final Color? highlightColor;

  /// 自绘图形等不透明内容需要将点击反馈绘制在内容上方。
  final bool inkAboveChild;
  final Color? foregroundColor;
  final Color? hoverForegroundColor;
  final BoxBorder? border;
  final BorderRadius borderRadius;

  @override
  State<MenuItemSurface> createState() => _MenuItemSurfaceState();
}

class _MenuItemSurfaceState extends State<MenuItemSurface> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final enabled =
        widget.onPressed != null &&
        !(widget.isSelected && widget.disableWhenSelected);
    final hovered = _isHovered && enabled;
    final stateColors = theme.buttonColorsForSurface(
      widget.surfaceColor ?? widget.backgroundColor ?? theme.primary,
    );
    final selectedBackground = widget.selectedColor ?? stateColors.selected;
    final hoverBackground = widget.hoverColor ?? stateColors.hover;
    final restBackground = widget.backgroundColor ?? theme.primary;
    // 透明静止背景沿用悬停目标的 RGB、仅将 alpha 置零，避免透明黑插值闪暗。
    final normalizedRest = restBackground.a == 0
        ? hoverBackground.withValues(alpha: 0)
        : restBackground;
    final backgroundColor = widget.isSelected && hovered && widget.selectedHoverColor != null
        ? widget.selectedHoverColor!
        : hovered
        ? hoverBackground
        : widget.isSelected
        ? selectedBackground
        : normalizedRest;
    final foregroundColor = widget.isSelected && hovered && widget.selectedHoverColor != null
        ? widget.foregroundColor
        : hovered
        ? widget.hoverForegroundColor ?? widget.foregroundColor
        : widget.foregroundColor;
    final foreground = foregroundColor == null
        ? widget.child
        : InteractionDecoration.color(
            palette: theme,
            color: foregroundColor,
            builder: (context, color) => IconTheme.merge(
              data: IconThemeData(color: color),
              child: DefaultTextStyle.merge(
                style: TextStyle(color: color),
                child: widget.child,
              ),
            ),
          );
    final content = _MenuItemHover(hovered: hovered, child: foreground);
    final feedback = InkWell(
      onTap: enabled ? widget.onPressed : null,
      mouseCursor: enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      borderRadius: widget.borderRadius,
      hoverColor: Colors.transparent,
      highlightColor:
          widget.highlightColor ?? stateColors.pressed.withValues(alpha: .38),
      splashColor:
          widget.splashColor ?? stateColors.pressed.withValues(alpha: .5),
      splashFactory: InkRipple.splashFactory,
      child: widget.inkAboveChild ? null : content,
    );

    return Semantics(
      selected: widget.isSelected,
      child: MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: InteractionDecoration(
          palette: theme,
          duration: MenuItemSurface.animationDuration,
          curve: MenuItemSurface.animationCurve,
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: widget.borderRadius,
          ),
          // 边框只绘制，不额外增加控件尺寸或改变下拉菜单的定位。
          child: Container(
            foregroundDecoration: widget.border == null
                ? null
                : BoxDecoration(
                    border: widget.border,
                    borderRadius: widget.borderRadius,
                  ),
            // 墨水层放在渐变背景上方，避免点击波纹被遮挡。
            child: Material(
              type: MaterialType.transparency,
              borderRadius: widget.borderRadius,
              clipBehavior: Clip.antiAlias,
              child: widget.inkAboveChild
                  ? Stack(
                      children: [
                        content,
                        Positioned.fill(
                          child: Material(
                            type: MaterialType.transparency,
                            child: feedback,
                          ),
                        ),
                      ],
                    )
                  : feedback,
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuItemHover extends InheritedWidget {
  const _MenuItemHover({required this.hovered, required super.child});

  final bool hovered;

  @override
  bool updateShouldNotify(_MenuItemHover oldWidget) =>
      hovered != oldWidget.hovered;
}
