/*
 * @Description: 集中管理设备特色卡片及电池图形的亮暗主题配色，随全局主题平滑过渡。
 */
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/definition.dart';
import '../../../../core/theme/material_palette.dart';

/// 电池专用颜色独立于应用公共主题，避免改变其他卡片的配色。
class DeviceBatteryColors {
  const DeviceBatteryColors(this.theme);

  final AppTheme theme;

  Color get background => theme.primary;
  Color get foreground => theme.textColorPrimary;
  Color get muted => theme.textColorTertiary;
  Color get fill => theme.batteryFillColor;

  /// 低于 20% 使用主题错误红色；20% 及以上保持正常绿色。
  Color fillFor(double progress) => progress < .2 ? theme.errorColor : fill;

  Color get empty => theme.secondary;
}

/// 我的设备卡片与同级控制卡保持统一表面层级与文字配色（符合 MD3）。
class DeviceIdentityColors {
  const DeviceIdentityColors(this.theme);

  final AppTheme theme;

  Color get offlineBackground => background;
  Color get background => theme.primary;
  Color get foreground => theme.textColorPrimary;
  Color get muted => theme.textColorTertiary;
}
