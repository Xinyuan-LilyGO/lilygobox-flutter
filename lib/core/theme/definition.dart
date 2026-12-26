/*
 * @Description: 定义应用基础主题类型、可配置强调色预设、语义配色字段及平滑插值。
 */

import 'package:material_ui/material_ui.dart';

import '../../generated/l10n/app_localizations.dart';

/// 基础材质主题：决定表面层级、文字色阶、分割线与阴影气质。
enum ThemeType {
  dark, // 深色 · 石墨
  light, // 浅色 · 素白
  paper, // 纸张 · 暖笺
}

/// 可配置主题强调色（默认鸢尾紫；不改变基础中性/暖纸表面）。
enum ThemeAccent {
  purple,
  blue,
  teal,
  terracotta,
  rose,
  graphite,
  custom,
}

class AppTheme {
  final ThemeType type;
  final ThemeAccent accentPreset;
  final Color? customAccent;
  final String nameKey;
  final double? _lightProgress;
  final double? _darkProgress;

  /// `0.0` 表示深色，`1.0` 表示浅色或纸张（保持与既有过渡测试兼容）。
  double get lightProgress =>
      _lightProgress ?? (type == ThemeType.dark ? 0 : 1);

  /// `1.0` 表示深色，`0.0` 表示浅色或纸张。
  double get darkProgress =>
      _darkProgress ?? (type == ThemeType.dark ? 1 : 0);

  bool get isDark => darkProgress >= 0.5;

  /// 局部深浅配色也使用全局插值进度，避免切换主题时生硬跳变。
  Color adaptiveColor({required Color dark, required Color light}) =>
      Color.lerp(dark, light, lightProgress)!;

  /// 三态材质主题插值辅助方法（深色 / 浅色 / 纸张）。
  Color adaptiveSurface({
    required Color dark,
    required Color light,
    required Color paper,
  }) => switch (type) {
    ThemeType.dark => Color.lerp(light, dark, darkProgress)!,
    ThemeType.paper => Color.lerp(dark, paper, lightProgress)!,
    ThemeType.light => Color.lerp(dark, light, lightProgress)!,
  };

  // --- MD3 语义化表面层级 ---
  /// 侧栏、顶部标题栏与窗口外框（安静退后半级）。
  final Color sidebar;

  /// 主阅读、聊天、工作流画布与设置内容区（对比度最强、最清透）。
  final Color canvas;

  /// 卡片、消息气泡、输入框内层与悬浮工具条（在 canvas 上自然浮起）。
  final Color card;

  /// 弹出菜单、下拉浮层、对话框高亮卡片（最清晰悬浮层）。
  final Color popup;

  /// 搜索框、下拉控件、中性按钮等交互控件底色。
  final Color control;

  /// 强调色上的高对比度前景文字/图标（按 WCAG 对比度自动匹配白/深字）。
  final Color onAccent;

  /// 状态语义色（独立于用户强调色，避免与成功/警告/危险含义冲突）。
  final Color errorColor;
  final Color onErrorColor;
  final Color successColor;
  final Color warningColor;

  /// 强调色容器内辅助文字与前景色（随强调色自动派生，无写死紫色）。
  final Color accentMutedColor;
  final Color accentForegroundColor;

  // --- 兼容既有控件的角色字段（由语义角色统一赋值） ---
  /// 卡片/气泡/面板表面色（历史命名；侧栏与顶栏请改用 [sidebar]）。
  final Color primary;

  /// 主内容/阅读/画布背景色（对应 [canvas]）。
  final Color secondary;

  /// 第三层嵌套/按下态表面色。
  final Color tertiary;
  final Color textColorPrimary;
  final Color textColorSecondary;
  final Color textColorTertiary;
  final Color primaryTextHoverColor;
  final Color primaryTextSelectedColor;
  final Color secondaryTextHoverColor;
  final Color secondaryTextHoverColorAlt;
  final Color secondaryTextSelectedColor;
  final Color secondaryTextBackgroundColor;
  final Color tertiaryTextBackgroundColor;
  final Color tertiaryTextHoverColor;
  final Color tertiaryTextHighlightColor;
  final Color tertiaryTextSplashColor;
  final Color tertiarySurfaceButtonBackgroundColor;
  final Color tertiarySurfaceButtonHoverColor;
  final Color tertiarySurfaceButtonPressedColor;
  final Color tertiarySurfaceButtonHighlightColor;
  final Color tertiarySurfaceButtonSplashColor;
  final Color appTitleTextColor;
  final Color inactiveTextColor;
  final Color iconColor;
  final Color iconBackgroundColor;
  final Color iconHoverColor;
  final Color iconHighlightColor;
  final Color iconSplashColor;
  final Color inactiveIconColor;
  final Color sidebarIconColor;
  final Color sidebarHoverIconColor;
  final Color sidebarHoverIconColor2;
  final Color sidebarIconBackgroundColor;
  final Color sidebarIndicatorColor;
  final Color dividerColor;
  final Color dividerColorNormal;
  final Color basePrimary;
  final Color baseSecondary;
  final Color baseTertiary;

  const AppTheme({
    this._lightProgress,
    this._darkProgress,
    required this.type,
    this.accentPreset = ThemeAccent.purple,
    this.customAccent,
    required this.nameKey,
    required this.sidebar,
    required this.canvas,
    required this.card,
    required this.popup,
    required this.control,
    required this.onAccent,
    required this.errorColor,
    required this.onErrorColor,
    required this.successColor,
    required this.warningColor,
    required this.accentMutedColor,
    required this.accentForegroundColor,
    required this.primary,
    required this.secondary,
    required this.tertiary,
    required this.textColorPrimary,
    required this.textColorSecondary,
    required this.textColorTertiary,
    required this.primaryTextHoverColor,
    required this.primaryTextSelectedColor,
    required this.secondaryTextBackgroundColor,
    required this.secondaryTextHoverColor,
    required this.secondaryTextHoverColorAlt,
    required this.secondaryTextSelectedColor,
    required this.tertiaryTextBackgroundColor,
    required this.tertiaryTextHoverColor,
    required this.tertiaryTextHighlightColor,
    required this.tertiaryTextSplashColor,
    required this.tertiarySurfaceButtonBackgroundColor,
    required this.tertiarySurfaceButtonHoverColor,
    required this.tertiarySurfaceButtonPressedColor,
    required this.tertiarySurfaceButtonHighlightColor,
    required this.tertiarySurfaceButtonSplashColor,
    required this.appTitleTextColor,
    required this.inactiveTextColor,
    required this.iconColor,
    required this.iconBackgroundColor,
    required this.iconHoverColor,
    required this.iconHighlightColor,
    required this.iconSplashColor,
    required this.inactiveIconColor,
    required this.sidebarIconColor,
    required this.sidebarHoverIconColor,
    required this.sidebarHoverIconColor2,
    required this.sidebarIconBackgroundColor,
    required this.sidebarIndicatorColor,
    required this.dividerColor,
    required this.dividerColorNormal,
    required this.basePrimary,
    required this.baseSecondary,
    required this.baseTertiary,
  });

  static AppTheme lerp(AppTheme begin, AppTheme end, double progress) {
    if (progress <= 0) return begin;
    if (progress >= 1) return end;
    return AppTheme(
      type: end.type,
      accentPreset: end.accentPreset,
      customAccent: Color.lerp(begin.customAccent, end.customAccent, progress),
      nameKey: end.nameKey,
      lightProgress:
          begin.lightProgress +
          (end.lightProgress - begin.lightProgress) * progress,
      darkProgress:
          begin.darkProgress +
          (end.darkProgress - begin.darkProgress) * progress,
      sidebar: Color.lerp(begin.sidebar, end.sidebar, progress)!,
      canvas: Color.lerp(begin.canvas, end.canvas, progress)!,
      card: Color.lerp(begin.card, end.card, progress)!,
      popup: Color.lerp(begin.popup, end.popup, progress)!,
      control: Color.lerp(begin.control, end.control, progress)!,
      onAccent: Color.lerp(begin.onAccent, end.onAccent, progress)!,
      errorColor: Color.lerp(begin.errorColor, end.errorColor, progress)!,
      onErrorColor: Color.lerp(begin.onErrorColor, end.onErrorColor, progress)!,
      successColor: Color.lerp(begin.successColor, end.successColor, progress)!,
      warningColor: Color.lerp(begin.warningColor, end.warningColor, progress)!,
      accentMutedColor: Color.lerp(
        begin.accentMutedColor,
        end.accentMutedColor,
        progress,
      )!,
      accentForegroundColor: Color.lerp(
        begin.accentForegroundColor,
        end.accentForegroundColor,
        progress,
      )!,
      primary: Color.lerp(begin.primary, end.primary, progress)!,
      secondary: Color.lerp(begin.secondary, end.secondary, progress)!,
      tertiary: Color.lerp(begin.tertiary, end.tertiary, progress)!,
      textColorPrimary: Color.lerp(
        begin.textColorPrimary,
        end.textColorPrimary,
        progress,
      )!,
      textColorSecondary: Color.lerp(
        begin.textColorSecondary,
        end.textColorSecondary,
        progress,
      )!,
      textColorTertiary: Color.lerp(
        begin.textColorTertiary,
        end.textColorTertiary,
        progress,
      )!,
      primaryTextHoverColor: Color.lerp(
        begin.primaryTextHoverColor,
        end.primaryTextHoverColor,
        progress,
      )!,
      primaryTextSelectedColor: Color.lerp(
        begin.primaryTextSelectedColor,
        end.primaryTextSelectedColor,
        progress,
      )!,
      secondaryTextHoverColor: Color.lerp(
        begin.secondaryTextHoverColor,
        end.secondaryTextHoverColor,
        progress,
      )!,
      secondaryTextHoverColorAlt: Color.lerp(
        begin.secondaryTextHoverColorAlt,
        end.secondaryTextHoverColorAlt,
        progress,
      )!,
      secondaryTextSelectedColor: Color.lerp(
        begin.secondaryTextSelectedColor,
        end.secondaryTextSelectedColor,
        progress,
      )!,
      secondaryTextBackgroundColor: Color.lerp(
        begin.secondaryTextBackgroundColor,
        end.secondaryTextBackgroundColor,
        progress,
      )!,
      tertiaryTextBackgroundColor: Color.lerp(
        begin.tertiaryTextBackgroundColor,
        end.tertiaryTextBackgroundColor,
        progress,
      )!,
      tertiaryTextHoverColor: Color.lerp(
        begin.tertiaryTextHoverColor,
        end.tertiaryTextHoverColor,
        progress,
      )!,
      tertiaryTextHighlightColor: Color.lerp(
        begin.tertiaryTextHighlightColor,
        end.tertiaryTextHighlightColor,
        progress,
      )!,
      tertiaryTextSplashColor: Color.lerp(
        begin.tertiaryTextSplashColor,
        end.tertiaryTextSplashColor,
        progress,
      )!,
      tertiarySurfaceButtonBackgroundColor: Color.lerp(
        begin.tertiarySurfaceButtonBackgroundColor,
        end.tertiarySurfaceButtonBackgroundColor,
        progress,
      )!,
      tertiarySurfaceButtonHoverColor: Color.lerp(
        begin.tertiarySurfaceButtonHoverColor,
        end.tertiarySurfaceButtonHoverColor,
        progress,
      )!,
      tertiarySurfaceButtonPressedColor: Color.lerp(
        begin.tertiarySurfaceButtonPressedColor,
        end.tertiarySurfaceButtonPressedColor,
        progress,
      )!,
      tertiarySurfaceButtonHighlightColor: Color.lerp(
        begin.tertiarySurfaceButtonHighlightColor,
        end.tertiarySurfaceButtonHighlightColor,
        progress,
      )!,
      tertiarySurfaceButtonSplashColor: Color.lerp(
        begin.tertiarySurfaceButtonSplashColor,
        end.tertiarySurfaceButtonSplashColor,
        progress,
      )!,
      appTitleTextColor: Color.lerp(
        begin.appTitleTextColor,
        end.appTitleTextColor,
        progress,
      )!,
      inactiveTextColor: Color.lerp(
        begin.inactiveTextColor,
        end.inactiveTextColor,
        progress,
      )!,
      iconColor: Color.lerp(begin.iconColor, end.iconColor, progress)!,
      iconBackgroundColor: Color.lerp(
        begin.iconBackgroundColor,
        end.iconBackgroundColor,
        progress,
      )!,
      iconHoverColor: Color.lerp(
        begin.iconHoverColor,
        end.iconHoverColor,
        progress,
      )!,
      iconHighlightColor: Color.lerp(
        begin.iconHighlightColor,
        end.iconHighlightColor,
        progress,
      )!,
      iconSplashColor: Color.lerp(
        begin.iconSplashColor,
        end.iconSplashColor,
        progress,
      )!,
      inactiveIconColor: Color.lerp(
        begin.inactiveIconColor,
        end.inactiveIconColor,
        progress,
      )!,
      sidebarIconColor: Color.lerp(
        begin.sidebarIconColor,
        end.sidebarIconColor,
        progress,
      )!,
      sidebarHoverIconColor: Color.lerp(
        begin.sidebarHoverIconColor,
        end.sidebarHoverIconColor,
        progress,
      )!,
      sidebarHoverIconColor2: Color.lerp(
        begin.sidebarHoverIconColor2,
        end.sidebarHoverIconColor2,
        progress,
      )!,
      sidebarIconBackgroundColor: Color.lerp(
        begin.sidebarIconBackgroundColor,
        end.sidebarIconBackgroundColor,
        progress,
      )!,
      sidebarIndicatorColor: Color.lerp(
        begin.sidebarIndicatorColor,
        end.sidebarIndicatorColor,
        progress,
      )!,
      dividerColor: Color.lerp(begin.dividerColor, end.dividerColor, progress)!,
      dividerColorNormal: Color.lerp(
        begin.dividerColorNormal,
        end.dividerColorNormal,
        progress,
      )!,
      basePrimary: Color.lerp(begin.basePrimary, end.basePrimary, progress)!,
      baseSecondary: Color.lerp(
        begin.baseSecondary,
        end.baseSecondary,
        progress,
      )!,
      baseTertiary: Color.lerp(begin.baseTertiary, end.baseTertiary, progress)!,
    );
  }

  String getName(AppLocalizations appLocalizations) {
    switch (nameKey) {
      case 'theme_dark':
        return appLocalizations.themeDark;
      case 'theme_light':
        return appLocalizations.themeLight;
      case 'theme_paper':
        return appLocalizations.themePaper;
      default:
        return nameKey;
    }
  }
}
