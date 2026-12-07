import 'package:flutter/widgets.dart';

class ScrollEdgeFade extends StatelessWidget {
  const ScrollEdgeFade({
    super.key,
    required this.backgroundColor,
    required this.child,
    this.topFadeHeight = 0,
    this.bottomFadeHeight = 0,
  }) : assert(topFadeHeight >= 0),
       assert(bottomFadeHeight >= 0);

  final Color backgroundColor;
  final double topFadeHeight;
  final double bottomFadeHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      child,
      if (topFadeHeight > 0)
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: topFadeHeight,
          child: _fade(top: true),
        ),
      if (bottomFadeHeight > 0)
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: bottomFadeHeight,
          child: _fade(top: false),
        ),
    ],
  );

  Widget _fade({required bool top}) => IgnorePointer(
    child: ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: top
                ? [backgroundColor, backgroundColor.withValues(alpha: 0)]
                : [backgroundColor.withValues(alpha: 0), backgroundColor],
          ),
        ),
      ),
    ),
  );
}
