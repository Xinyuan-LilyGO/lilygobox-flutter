import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/card_shadow.dart';

class QueueDragHandle extends StatefulWidget {
  const QueueDragHandle({super.key, required this.index, required this.theme});

  final int index;
  final AppTheme theme;

  @override
  State<QueueDragHandle> createState() => _QueueDragHandleState();
}

class _QueueDragHandleState extends State<QueueDragHandle> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => AppTooltip(
    message: Localizations.localeOf(context).languageCode == 'zh'
        ? '拖动调整执行顺序'
        : 'Drag to reorder queued tasks',
    child: MouseRegion(
      cursor: SystemMouseCursors.grab,
      hitTestBehavior: HitTestBehavior.opaque,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: ReorderableDragStartListener(
        index: widget.index,
        child: ColoredBox(
          color: Colors.transparent,
          child: SizedBox(
            width: 22,
            height: 32,
            child: Icon(
              Symbols.drag_indicator_rounded,
              size: 18,
              color: _hover
                  ? widget.theme.iconColor
                  : widget.theme.textColorTertiary,
            ),
          ),
        ),
      ),
    ),
  );
}

Widget Function(Widget, int, Animation<double>) queueDragProxyFor(
  AppTheme theme,
) =>
    (Widget child, int index, Animation<double> animation) => MouseRegion(
      cursor: SystemMouseCursors.grabbing,
      child: Material(
        type: MaterialType.transparency,
        child: AnimatedBuilder(
          animation: animation,
          child: child,
          builder: (context, child) => DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: AppCornerRadius.settingsPanel,
              boxShadow: BoxShadow.lerpList(
                AppElevation.none,
                AppElevation.floating(theme),
                animation.value,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
