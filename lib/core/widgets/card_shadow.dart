/*
 * @Description: 统一管理 MD3 双层物理阴影分级（接触影 + 环境影），适配浅色/纸张/深色三套主题。
 */

import 'package:material_ui/material_ui.dart';

import '../theme/definition.dart';
import 'window_shadow.dart';

/// 应用统一海拔层级：
/// - [none]：聊天纯文本、聊天气泡、语音台词卡、代码块、设置内联分组底板。
/// - [chip]：分段控件内的选中滑块指示器。
/// - [card]：画布智能体节点卡片、主页设备卡、设备控制卡。
/// - [floating]：聊天输入框、批准/提问卡、画布悬浮工具条、悬浮导航栏。
/// - [overlay]：右键菜单、下拉菜单、账号菜单、悬浮大纲气泡。
enum AppElevationLevel { none, chip, card, floating, overlay }

/// 全局唯一阴影源：采用 Google MD3 双层阴影（贴边接触影 + 柔和环境影）。
abstract final class AppElevation {
  static const none = <BoxShadow>[];

  /// 独立桌面窗口与托盘窗口的 5 层紧凑贴边阴影（静态回退常量）。
  static const window = appWindowShadows;

  /// 独立桌面窗口与系统托盘右键菜单共用的 5 层紧凑贴边阴影，适配三套主题墨色。
  /// 使用负扩展半径收紧外缘，确保 10px 主窗口边距与 16px 托盘边距内绝不裁切。
  static List<BoxShadow> windowFor(AppTheme theme) {
    final strong = _ink(theme, 0.30, 0.30, 0.30);
    final mid = _ink(theme, 0.20, 0.20, 0.20);
    final soft = _ink(theme, 0.10, 0.10, 0.10);
    return [
      BoxShadow(color: strong, blurRadius: 5, spreadRadius: -1),
      BoxShadow(color: strong, blurRadius: 4, spreadRadius: -2),
      BoxShadow(color: mid, blurRadius: 3, spreadRadius: -3),
      BoxShadow(color: mid, blurRadius: 2, spreadRadius: -4),
      BoxShadow(color: soft, blurRadius: 1, spreadRadius: -5),
    ];
  }

  static Color _ink(AppTheme theme, double lightA, double paperA, double darkA) {
    final color = theme.adaptiveSurface(
      light: const Color(0xFF18181B),
      // 暖笺棕墨（H≈37°、S≈27%），避免低饱和 #2B2620 在暖纸底上叠加后显灰。
      paper: const Color(0xFF5C4D35),
      dark: Colors.black,
    );
    final alpha = switch (theme.type) {
      ThemeType.dark => lightA + (darkA - lightA) * theme.darkProgress,
      ThemeType.paper => darkA + (paperA - darkA) * theme.lightProgress,
      ThemeType.light => darkA + (lightA - darkA) * theme.lightProgress,
    };
    return color.withValues(alpha: alpha);
  }

  /// 分段滑块等极轻接触影（低于 MD3 Level 1）。
  static List<BoxShadow> chip(AppTheme theme) => [
    BoxShadow(
      color: _ink(theme, 0.12, 0.12, 0.30),
      blurRadius: 2,
      offset: const Offset(0, 1),
    ),
    BoxShadow(
      color: _ink(theme, 0.06, 0.06, 0.18),
      blurRadius: 1,
      offset: const Offset(0, 0.5),
    ),
  ];

  /// Level 1（MD3 1dp）：画布节点卡、设备卡、概览控制卡。
  /// 保留官方 MD3 几何（`0 1px 2px 0` + `0 1px 3px 1px`），透明度按桌面观感柔和调优（2:1 比例）。
  static List<BoxShadow> card(AppTheme theme) => [
    BoxShadow(
      color: _ink(theme, 0.18, 0.18, 0.36),
      blurRadius: 2,
      offset: const Offset(0, 1),
    ),
    BoxShadow(
      color: _ink(theme, 0.09, 0.09, 0.18),
      blurRadius: 3,
      spreadRadius: 1,
      offset: const Offset(0, 1),
    ),
  ];

  /// Level 2（紧凑贴边）：聊天输入框、批准/提问面板、画布悬浮工具条、拖动代理。
  /// 收紧 blurRadius 与 offset，避免阴影过度发散冲淡外层框体轮廓。
  static List<BoxShadow> floating(AppTheme theme) => [
    BoxShadow(
      color: _ink(theme, 0.10, 0.12, 0.26),
      blurRadius: 2,
      offset: const Offset(0, 1),
    ),
    BoxShadow(
      color: _ink(theme, 0.06, 0.08, 0.18),
      blurRadius: 5,
      offset: const Offset(0, 1.5),
    ),
  ];

  /// Level 3（MD3 6dp）：右键菜单、下拉列表、悬浮气泡弹窗。
  /// 保留官方 MD3 几何（`0 1px 3px 0` + `0 4px 8px 3px`），透明度按桌面观感柔和调优（2:1 比例）。
  static List<BoxShadow> overlay(AppTheme theme) => [
    BoxShadow(
      color: _ink(theme, 0.22, 0.22, 0.46),
      blurRadius: 3,
      offset: const Offset(0, 1),
    ),
    BoxShadow(
      color: _ink(theme, 0.11, 0.11, 0.24),
      blurRadius: 8,
      spreadRadius: 3,
      offset: const Offset(0, 4),
    ),
  ];

  static List<BoxShadow> forLevel(AppTheme theme, AppElevationLevel level) =>
      switch (level) {
        AppElevationLevel.none => none,
        AppElevationLevel.chip => chip(theme),
        AppElevationLevel.card => card(theme),
        AppElevationLevel.floating => floating(theme),
        AppElevationLevel.overlay => overlay(theme),
      };
}

/// 只绘制卡片外部阴影，不改变底色、尺寸或点击反馈。
class CardShadow extends StatelessWidget {
  const CardShadow({
    super.key,
    required this.theme,
    required this.borderRadius,
    required this.child,
    this.level = AppElevationLevel.card,
  });

  final AppTheme theme;
  final BorderRadius borderRadius;
  final Widget child;
  final AppElevationLevel level;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: borderRadius,
      boxShadow: AppElevation.forLevel(theme, level),
    ),
    child: child,
  );
}
