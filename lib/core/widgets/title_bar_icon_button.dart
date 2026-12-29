/*
 * @Description: 统一标题栏圆形图标按钮的尺寸、悬停动画和点击反馈。
 */

import 'package:material_ui/material_ui.dart';

import '../theme/definition.dart';
import '../theme/material_palette.dart';
import 'animated_symbol_icon.dart';
import 'interaction_decoration.dart';
import 'menu_item_surface.dart';

/// 标题栏的共用圆形图标按钮，统一尺寸、悬停过渡、波纹和窗口失焦配色。
class TitleBarIconButton extends StatefulWidget {
  const TitleBarIconButton({
    super.key,
    required this.onPressed,
    required this.isFocused,
    required this.theme,
    required this.icon,
    this.size = 24,
    this.iconSize = 16,
    this.isActive = false,
    this.hoverColor,
    this.iconColor,
    this.backgroundColor,
    this.surfaceColor,
    this.progress,
    this.progressIndeterminate = false,
    this.progressStrokeWidth = 2.0,
  });

  final VoidCallback? onPressed;
  final bool isFocused;
  final AppTheme theme;
  final IconData icon;
  final double size;
  final double iconSize;

  /// 切换型或导航型图标在激活态下按 MD3 规则切为实心填充。
  final bool isActive;

  /// 位于不同背景层级时，可复用该层级的主题悬停色。
  final Color? hoverColor;
  final Color? iconColor;

  /// 页面内按钮传入所在背景，标题栏默认继续使用主背景。
  final Color? backgroundColor;
  final Color? surfaceColor;

  /// 可选环形进度（0.0–1.0），用于后台下载等场景在圆球边缘展示实时进度。
  final double? progress;
  final bool progressIndeterminate;
  final double progressStrokeWidth;

  @override
  State<TitleBarIconButton> createState() => _TitleBarIconButtonState();
}

// 状态颜色在公共组件统一处理，调用方始终传入按钮原本的配色。
// 有色按钮禁用或窗口失焦时与窗口底色混合，保留原色，不能直接替换成灰色背景。
({Color background, Color icon}) _resolveButtonColors({
  required AppTheme theme,
  required bool active,
  required Color background,
  required Color? icon,
}) {
  if (active) {
    return (background: background, icon: icon ?? theme.iconColor);
  }
  final mutedBackground = Color.alphaBlend(
    background.withValues(alpha: background.a * .5),
    theme.primary,
  );
  return (
    // 透明图标按钮在禁用或窗口失焦时也不能凭空出现背景圆圈。
    background: background.a == 0 ? background : mutedBackground,
    icon: icon == null
        ? theme.inactiveIconColor
        : Color.alphaBlend(
            icon.withValues(alpha: icon.a * .38),
            mutedBackground,
          ),
  );
}

class _TitleBarIconButtonState extends State<TitleBarIconButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final stateColors = widget.theme.buttonColorsForSurface(
      widget.surfaceColor ?? widget.backgroundColor ?? widget.theme.primary,
    );
    final enabled = widget.onPressed != null;
    final colors = _resolveButtonColors(
      theme: widget.theme,
      active: enabled && widget.isFocused,
      background: widget.backgroundColor ?? stateColors.background,
      icon: widget.iconColor,
    );
    final hover = widget.hoverColor ?? stateColors.hover;
    // 保留目标 RGB，只渐变 alpha，避免从透明黑插值产生偏暗的一帧。
    final background = colors.background.a == 0
        ? hover.withValues(alpha: 0)
        : colors.background;
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = widget.onPressed != null),
      onExit: (_) => setState(() => _isHovered = false),
      child: InteractionDecoration(
        palette: widget.theme,
        duration: MenuItemSurface.animationDuration,
        curve: MenuItemSurface.animationCurve,
        decoration: BoxDecoration(
          color: _isHovered && enabled && widget.isFocused ? hover : background,
          shape: BoxShape.circle,
        ),
        // 墨水层位于背景上方，点击波纹不会被悬停背景遮挡。
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: Material(
            type: MaterialType.transparency,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              mouseCursor: WidgetStateMouseCursor.clickable,
              onTap: widget.onPressed,
              splashFactory: InkRipple.splashFactory,
              customBorder: const CircleBorder(),
              hoverColor: Colors.transparent,
              highlightColor: stateColors.pressed.withValues(alpha: .38),
              splashColor: stateColors.pressed.withValues(alpha: .5),
              child: InteractionDecoration.color(
                palette: widget.theme,
                color: colors.icon,
                duration: MenuItemSurface.animationDuration,
                curve: MenuItemSurface.animationCurve,
                builder: (context, iconColor) => Stack(
                  fit: StackFit.expand,
                  children: [
                    Center(
                      child: AnimatedSymbolIcon(
                        widget.icon,
                        filled: widget.isActive,
                        size: widget.iconSize,
                        color: iconColor,
                        weight: 400,
                      ),
                    ),
                    if (widget.progress != null || widget.progressIndeterminate)
                      IgnorePointer(
                        child: Padding(
                          padding: const EdgeInsets.all(1.5),
                          child: CircularProgressIndicator(
                            key: const ValueKey('titlebar-button-progress'),
                            value: widget.progressIndeterminate
                                ? null
                                : widget.progress,
                            strokeWidth: widget.progressStrokeWidth,
                            strokeCap: StrokeCap.round,
                            backgroundColor: iconColor.withValues(alpha: .28),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              iconColor,
                            ),
                          ),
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
}
