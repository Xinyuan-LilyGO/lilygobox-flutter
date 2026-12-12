/*
 * @Description: 提供带圆形背景及悬停颜色动画的通用图标按钮。
 */

import 'package:material_ui/material_ui.dart';

import '../theme/definition.dart';
import '../theme/material_palette.dart';
import 'interaction_decoration.dart';

class AnimatedCircleIconButton extends StatefulWidget {
  const AnimatedCircleIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.theme,
    this.size = 33,
    this.iconSize = 19,
    this.duration = const Duration(milliseconds: 150),
    this.backgroundColor,
    this.hoverColor,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final AppTheme theme;
  final double size;
  final double iconSize;
  final Duration duration;
  final Color? backgroundColor;
  final Color? hoverColor;

  @override
  State<AnimatedCircleIconButton> createState() =>
      _AnimatedCircleIconButtonState();
}

class _AnimatedCircleIconButtonState extends State<AnimatedCircleIconButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: InteractionDecoration(
        palette: widget.theme,
        duration: widget.duration,

        decoration: BoxDecoration(
          color: _isHovered
              ? widget.hoverColor ?? widget.theme.buttonStateColors.hover
              : widget.backgroundColor ??
                    widget.theme.buttonStateColors.background,
          shape: BoxShape.circle,
        ),
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              mouseCursor: WidgetStateMouseCursor.clickable,
              onTap: widget.onPressed,
              hoverColor: Colors.transparent,
              highlightColor: widget.theme.textColorPrimary.withValues(
                alpha: .04,
              ),
              splashColor: widget.theme.textColorPrimary.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(widget.size / 2),
              child: Center(
                child: Icon(
                  widget.icon,
                  size: widget.iconSize,
                  color: widget.theme.iconColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
