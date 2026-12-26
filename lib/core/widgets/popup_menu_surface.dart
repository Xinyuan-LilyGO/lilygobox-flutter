/*
 * @Description: 统一弹出菜单的无边框浮层背景和阴影，区分菜单与底层页面。
 */

import 'package:material_ui/material_ui.dart';

import '../theme/app_corner_radius.dart';
import '../theme/definition.dart';
import '../theme/material_palette.dart';
import 'card_shadow.dart';

/// 账号菜单与右键菜单共用的浮层卡片。
class PopupMenuSurface extends StatelessWidget {
  static const listMaxHeight = 326.0;
  static const verticalInset = 16.0;
  static const fieldAnchorGap = 8.0;
  static const searchablePickerWidth = 336.0;
  static const searchablePickerMaxHeight = 360.0;

  const PopupMenuSurface({
    super.key,
    required this.theme,
    required this.child,
    this.padding = const EdgeInsets.all(5),
    this.borderRadius = AppCornerRadius.compactControl,
    this.backgroundColor,
    this.shadows,
  });

  final AppTheme theme;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;
  final Color? backgroundColor;
  final List<BoxShadow>? shadows;

  /// 菜单项使用相同的实色起点，让悬停颜色直接插值，避免透明叠加。
  static Color backgroundColorFor(AppTheme theme) => theme.popupSurfaceColor;

  /// 菜单与需要同等浮层效果的控件共用，统一来自 [AppElevation.overlay]。
  static List<BoxShadow> shadowsFor(AppTheme theme) =>
      AppElevation.overlay(theme);

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: backgroundColor ?? backgroundColorFor(theme),
          borderRadius: borderRadius,
          boxShadow: shadows ?? shadowsFor(theme),
        ),
        child: child,
      ),
    );
  }
}
