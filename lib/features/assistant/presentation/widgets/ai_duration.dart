import 'package:material_ui/material_ui.dart';

const aiTimeFigures = [FontFeature.tabularFigures()];

/// 持续时间按界面语言显示，时间轴位置另用固定宽度的时间戳。
String formatAiDuration(Duration value, {required bool zh, bool live = false}) {
  final us = value.inMicroseconds;
  final ms = value.inMilliseconds;
  if (us <= 0) return zh ? '0 秒' : '0s';
  if (ms == 0) return zh ? '$us 微秒' : '$usμs';
  if (ms < 1000) return zh ? '$ms 毫秒' : '${ms}ms';

  // 运行中只显示已过的整秒，结束后先四舍五入再拆分，统一处理进位。
  final total = live ? value.inSeconds : (us + 500000) ~/ 1000000;
  final h = total ~/ 3600;
  final m = total ~/ 60 % 60;
  final s = total % 60;
  return [
    if (h > 0) zh ? '$h 小时' : '${h}h',
    if (m > 0) zh ? (h == 0 && s == 0 ? '$m 分钟' : '$m 分') : '${m}m',
    if (s > 0) zh ? '$s 秒' : '${s}s',
  ].join(' ');
}

String aiDuration(BuildContext context, Duration value, {bool live = false}) =>
    formatAiDuration(
      value,
      zh: Localizations.localeOf(context).languageCode == 'zh',
      live: live,
    );
