import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/definition.dart';

abstract final class ComposerMetricStyle {
  static const padding = EdgeInsets.symmetric(horizontal: 6, vertical: 5);

  static TextStyle barLabel(AppTheme theme) => label(theme);

  static TextStyle barValue(AppTheme theme) => value(theme);

  static const button = TextStyle(fontSize: 12, fontWeight: FontWeight.w400);

  static TextStyle heading(AppTheme theme) => TextStyle(
    color: theme.textColorPrimary,
    fontSize: 14,
    fontWeight: FontWeight.w600,
  );

  static TextStyle taskTitle(AppTheme theme, {required bool running}) =>
      TextStyle(
        color: theme.textColorPrimary,
        fontSize: running ? 13.5 : 13,
        fontWeight: running ? FontWeight.w500 : FontWeight.w400,
      );

  static TextStyle label(AppTheme theme) => TextStyle(
    color: theme.textColorTertiary,
    fontSize: 12,
    fontWeight: FontWeight.w400,
  );

  static TextStyle value(AppTheme theme) => TextStyle(
    color: theme.textColorSecondary,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    fontFeatures: const [ui.FontFeature.tabularFigures()],
  );
}
