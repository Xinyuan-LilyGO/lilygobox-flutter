/*
 * @Description: 统一弹出菜单的无边框浮层背景和阴影，区分菜单与底层页面。
 */

import 'package:material_ui/material_ui.dart';

import '../theme/app_corner_radius.dart';
import '../theme/definition.dart';
import '../theme/material_palette.dart';
import 'card_shadow.dart';

/// 浮层卡片。内容面板使用 [PopupMenuSurface.panel]，紧凑菜单按行圆角设置内边距。
class PopupMenuSurface extends StatelessWidget {
  /// 面板底色由外框保留，不随列表滚动，末项和空状态不再另加底距。
  static const panelInset = 8.0;
  static const listMaxHeight = 326.0;
  static const verticalInset = 16.0;
  static const fieldAnchorGap = 8.0;
  static const searchablePickerWidth = 336.0;
  static const searchablePickerMaxHeight = 360.0;

  const PopupMenuSurface({
    super.key,
    required this.theme,
    required this.child,
    this.padding = const EdgeInsets.all(AppCornerRadius.contextMenuPanelInset),
    this.borderRadius = AppCornerRadius.compactControl,
    this.maxHeight = double.infinity,
    this.backgroundColor,
    this.shadows,
  });

  /// [maxHeight] 是整张卡片的高度上限，包含固定底距和可选的顶部留白。
  PopupMenuSurface.panel({
    Key? key,
    required AppTheme theme,
    required Widget child,
    double maxHeight = double.infinity,
    double topInset = 0,
    double horizontalInset = 0,
  }) : this(
         key: key,
         theme: theme,
         borderRadius: AppCornerRadius.settingsPanel,
         maxHeight: maxHeight,
         padding: EdgeInsets.fromLTRB(
           horizontalInset,
           topInset,
           horizontalInset,
           panelInset,
         ),
         child: child,
       );

  final double maxHeight;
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
        constraints: BoxConstraints(maxHeight: maxHeight),
        padding: padding,
        clipBehavior: Clip.antiAlias,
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
