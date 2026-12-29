/*
 * @Description: 统一标准提示框及嵌入式批准面板的文字、背景和普通按钮配色。
 */

import 'package:material_ui/material_ui.dart';

import '../theme/app_corner_radius.dart';
import '../theme/definition.dart';
import '../theme/material_palette.dart';

/// 弹窗和嵌入式提示共用的视觉规格，以编辑服务提示框为基准。
abstract final class AppDialogStyle {
  static const borderRadius = AppCornerRadius.standardDialog;
  static const contentPadding = EdgeInsets.all(24);
  static const actionFontSize = 12.0;

  /// 浅色/纸张对话框使用更清透的 canvas 层级，避免控件色过暗发闷；深色保持 control 抬升层级。
  static Color backgroundColor(AppTheme theme) => theme.adaptiveColor(
    dark: theme.materialColors.surfaceContainerHigh,
    light: theme.canvas,
  );

  static TextStyle titleStyle(AppTheme theme) => TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.normal,
    color: theme.textColorPrimary,
  );

  static TextStyle fieldTitleStyle(AppTheme theme) => TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: theme.textColorSecondary,
  );

  static TextStyle descriptionStyle(AppTheme theme) =>
      TextStyle(fontSize: 11, height: 1.4, color: theme.textColorTertiary);

  /// 浅色/纸张表面按 HSL 仅降明度，保留底色色相避免混灰；深色保留现有层级。
  static Color neutralButtonColor(AppTheme theme, Color surface) =>
      theme.adaptiveColor(
        dark: theme.settingsControlBackgroundColor,
        light: theme.buttonColorsForSurface(surface).background,
      );
}

/// 让嵌入式提示与真正的对话框共用普通按钮的背景和交互规则。
class AppDialogScope extends InheritedWidget {
  const AppDialogScope({
    super.key,
    required this.surfaceColor,
    required super.child,
  });

  final Color surfaceColor;

  static AppDialogScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppDialogScope>();

  @override
  bool updateShouldNotify(AppDialogScope oldWidget) =>
      surfaceColor != oldWidget.surfaceColor;
}
