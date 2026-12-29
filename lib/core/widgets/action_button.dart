/*
 * @Description: 统一紫色与灰色文字操作按钮，沿用主页配色、悬停渐变及点击波纹。
 */

import 'package:material_ui/material_ui.dart';

import '../theme/app_corner_radius.dart';
import '../theme/definition.dart';
import '../theme/material_palette.dart';
import 'dialog_style.dart';
import 'menu_item_surface.dart';

/// 各页面通过 primary 选择紫色或灰色，配色与交互统一由此处管理。
class AppActionButton extends StatelessWidget {
  const AppActionButton({
    super.key,
    required this.theme,
    required this.label,
    required this.onPressed,
    this.primary = false,
    this.destructive = false,
    this.settingBackground = false,
    this.tertiaryBackground = false,
    this.backgroundColor,
    this.hoverColor,
    this.surfaceColor,
    this.icon,
    this.iconFill,
    this.iconSize = 20,
    this.iconSpacing = 8,
    double? fontSize,
    EdgeInsetsGeometry? padding,
    BorderRadius? borderRadius,
  }) : _hasExplicitFontSize = fontSize != null,
       fontSize = fontSize ?? (primary || destructive ? 14 : 12),
       padding =
           padding ??
           (primary || destructive
               ? const EdgeInsets.symmetric(horizontal: 16, vertical: 8)
               : const EdgeInsets.symmetric(horizontal: 14, vertical: 8)),
       borderRadius =
           borderRadius ?? AppCornerRadius.actionButton;

  /// 标准提示框操作使用统一的 12px 字号，其他交互沿用公共按钮。
  factory AppActionButton.dialog({
    Key? key,
    required AppTheme theme,
    required String label,
    required VoidCallback? onPressed,
    bool primary = false,
    bool destructive = false,
    BorderRadius? borderRadius,
  }) => AppActionButton(
    key: key,
    theme: theme,
    label: label,
    onPressed: onPressed,
    primary: primary,
    destructive: destructive,
    fontSize: AppDialogStyle.actionFontSize,
    borderRadius: borderRadius,
  );

  /// 设置页普通操作统一沿用恢复默认设置按钮的配色和交互。
  factory AppActionButton.settings({
    Key? key,
    required AppTheme theme,
    required String label,
    required VoidCallback? onPressed,
  }) => AppActionButton(
    key: key,
    theme: theme,
    label: label,
    onPressed: onPressed,
  );

  factory AppActionButton.compact({
    Key? key,
    required AppTheme theme,
    required String label,
    required VoidCallback? onPressed,
    bool destructive = false,
    Color? backgroundColor,
    Color? surfaceColor,
  }) => AppActionButton(
    key: key,
    theme: theme,
    label: label,
    onPressed: onPressed,
    destructive: destructive,
    backgroundColor: backgroundColor,
    surfaceColor: surfaceColor,
    fontSize: 12,
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
  );

  final AppTheme theme;
  final String label;
  final VoidCallback? onPressed;
  final bool primary;

  /// 危险操作使用红色底色，继续复用统一的悬停和点击动画。
  final bool destructive;

  /// 提示框次要操作沿用适合弹窗背景的原有底色。
  final bool settingBackground;

  /// 第三层背景卡片上的普通操作使用专用灰阶及交互反馈。
  final bool tertiaryBackground;

  final Color? backgroundColor;
  final Color? hoverColor;
  final Color? surfaceColor;
  final IconData? icon;
  final double? iconFill;
  final double iconSize;
  final double iconSpacing;
  final double fontSize;
  final bool _hasExplicitFontSize;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    // 灰色操作统一沿用恢复默认设置按钮，紫色保留主要操作配色。
    final enabled = onPressed != null;
    final filled = primary || destructive;
    final dialog = context.findAncestorWidgetOfExactType<Dialog>();
    final dialogScope = AppDialogScope.maybeOf(context);
    final inDialog = dialog != null || dialogScope != null;
    final dialogSurface =
        dialogScope?.surfaceColor ??
        dialog?.backgroundColor ??
        AppDialogStyle.backgroundColor(theme);
    final cardColors = tertiaryBackground && !filled
        ? theme.tertiarySurfaceButtonColors
        : null;
    final activeBackground =
        backgroundColor ??
        cardColors?.background ??
        (destructive
            ? theme.materialColors.error
            : primary
            ? theme.basePrimary
            : inDialog
            ? AppDialogStyle.neutralButtonColor(theme, dialogSurface)
            : settingBackground
            ? Color.alphaBlend(
                theme.secondary.withValues(alpha: .9),
                theme.primary,
              )
            : surfaceColor == null
            ? theme.settingsControlBackgroundColor
            : theme.selectControlColorForSurface(surfaceColor!));
    final disabledSurface = inDialog ? dialogSurface : surfaceColor ?? theme.primary;
    final background = enabled
        ? activeBackground
        : theme.adaptiveColor(
            dark: Color.alphaBlend(
              theme.materialColors.onSurface.withValues(alpha: .12),
              disabledSurface,
            ),
            light: theme.selectControlColorForSurface(disabledSurface),
          );
    final foreground = !enabled
        ? theme.materialColors.onSurface.withValues(alpha: .38)
        : destructive
        ? theme.materialColors.onError
        : primary
        ? theme.materialColors.onPrimary
        : theme.textColorSecondary;
    final text = Text(
      label,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: inDialog && !_hasExplicitFontSize
            ? AppDialogStyle.actionFontSize
            : fontSize,
        fontWeight: filled ? FontWeight.w600 : FontWeight.w400,
        color: foreground,
      ),
    );

    return Semantics(
      button: true,
      enabled: enabled,
      child: MenuItemSurface(
        theme: theme,
        onPressed: onPressed,
        backgroundColor: background,
        surfaceColor: surfaceColor,
        highlightColor: cardColors == null
            ? null
            : theme.tertiarySurfaceButtonHighlightColor,
        splashColor: cardColors == null
            ? null
            : theme.tertiarySurfaceButtonSplashColor,
        hoverColor:
            hoverColor ??
            cardColors?.hover ??
            (inDialog
                ? (filled
                    ? Color.alphaBlend(
                        foreground.withValues(alpha: .1),
                        background,
                      )
                    : theme.interactionHoverColor(background))
                : !filled
                ? theme.hoverColorForBackground(background)
                : Color.alphaBlend(
                    foreground.withValues(alpha: 0.1),
                    background,
                  )),
        borderRadius: borderRadius,
        child: Padding(
          padding: padding,
          child: icon == null
              ? Center(widthFactor: 1, heightFactor: 1, child: text)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      icon,
                      size: iconSize,
                      fill: iconFill,
                      color: foreground,
                    ),
                    if (label.isNotEmpty) ...[
                      SizedBox(width: iconSpacing),
                      Flexible(child: text),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}
