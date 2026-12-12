import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/title_bar_icon_button.dart';

/// 画布测量、普通卡与故障卡共用同一套尺寸和描边，切换状态不改变内容位置。
abstract final class TaskCardStyle {
  static const padding = EdgeInsets.fromLTRB(14, 12, 14, 10);
  static const kindIconSize = 18.0;
  static const kindTitle = TextStyle(fontSize: 12, fontWeight: FontWeight.w600);
  static const title = TextStyle(
    fontSize: 13,
    height: 1.3,
    fontWeight: FontWeight.w500,
  );
  static const status = TextStyle(fontSize: 11);
  static const actionSize = 22.0;

  // 只过渡前景描边，卡片内容和状态颜色不随选中状态变化。
  static AnimatedContainer frame(
    BuildContext context, {
    required Key key,
    required AppTheme theme,
    required bool selected,
    Color idleColor = Colors.transparent,
    required Widget child,
  }) => AnimatedContainer(
    key: key,
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180),
    curve: Curves.easeOut,
    foregroundDecoration: BoxDecoration(
      borderRadius: AppCornerRadius.mediumCard,
      border: Border.all(color: selected ? theme.basePrimary : idleColor),
    ),
    child: child,
  );
}

/// 状态始终占一行。等待上级或正在重读时也为右侧操作留位，避免文字跳动。
class TaskCardStatusRow extends StatelessWidget {
  const TaskCardStatusRow({
    super.key,
    required this.theme,
    required this.icon,
    required this.label,
    required this.color,
    this.fill = 0,
    this.liveRegion = false,
    this.action,
  });

  final AppTheme theme;
  final IconData icon;
  final String label;
  final Color color;
  final double fill;
  final bool liveRegion;
  final ({Key key, String tooltip, IconData icon, VoidCallback? onPressed})?
  action;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TaskCardStyle.status.copyWith(color: color),
    );
    return Row(
      children: [
        Icon(icon, size: 13, fill: fill, color: color),
        const SizedBox(width: 5),
        Expanded(
          child: liveRegion ? Semantics(liveRegion: true, child: text) : text,
        ),
        if (action case final button?)
          AppTooltip(
            message: button.tooltip,
            child: TitleBarIconButton(
              key: button.key,
              theme: theme,
              isFocused: true,
              icon: button.icon,
              size: TaskCardStyle.actionSize,
              iconSize: 14,
              backgroundColor: Colors.transparent,
              surfaceColor: theme.primary,
              onPressed: button.onPressed,
            ),
          )
        else
          const SizedBox.square(dimension: TaskCardStyle.actionSize),
      ],
    );
  }
}
