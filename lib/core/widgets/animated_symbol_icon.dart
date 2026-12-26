/*
 * @Description: 按 MD3 规范驱动 Material Symbols 图标的填充态（FILL 0 ↔ 1）平滑过渡。
 */

import 'package:material_ui/material_ui.dart';

/// 遵循 Google Material Design 3 图标激活规范：
/// 未选中／未激活时 `fill = 0`（描边），选中／激活时 `fill = 1`（实心）。
class AnimatedSymbolIcon extends StatelessWidget {
  const AnimatedSymbolIcon(
    this.icon, {
    super.key,
    required this.filled,
    this.size,
    this.color,
    this.weight,
    this.grade,
    this.opticalSize,
    this.duration = const Duration(milliseconds: 180),
    this.curve = Curves.easeOutCubic,
  });

  final IconData icon;
  final bool filled;
  final double? size;
  final Color? color;
  final double? weight;
  final double? grade;
  final double? opticalSize;
  final Duration duration;
  final Curve curve;

  @override
  Widget build(BuildContext context) {
    final target = filled ? 1.0 : 0.0;
    final effectiveDuration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : duration;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: target),
      duration: effectiveDuration,
      curve: curve,
      builder: (context, fill, _) => Icon(
        icon,
        size: size,
        color: color,
        fill: fill,
        weight: weight,
        grade: grade,
        opticalSize: opticalSize,
      ),
    );
  }
}
