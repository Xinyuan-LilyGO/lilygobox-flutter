/*
 * @Description: 按需创建并保留已访问页面，切换时暂停隐藏页面动画并隔离键盘焦点。
 */

import 'package:material_ui/material_ui.dart';

import '../theme/update_scope.dart';

class RetainedPageStack extends StatefulWidget {
  const RetainedPageStack({
    super.key,
    required this.pages,
    required this.activeKey,
    this.eagerKeys = const {},
    this.animateTransitions = true,
    this.shouldAnimateTransition,
  });
  final Map<Object, Widget> pages;
  final Object activeKey;
  final Set<Object> eagerKeys;
  final bool animateTransitions;
  final bool Function(Object fromKey, Object toKey)? shouldAnimateTransition;

  @override
  State<RetainedPageStack> createState() => _RetainedPageStackState();
}

class _RetainedPageStackState extends State<RetainedPageStack>
    with SingleTickerProviderStateMixin {
  final Set<Object> _visited = {};
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    value: 1,
  );

  @override
  void didUpdateWidget(RetainedPageStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    _visited.removeWhere((key) => !widget.pages.containsKey(key));
    if (!widget.animateTransitions || MediaQuery.disableAnimationsOf(context)) {
      _fade.value = 1;
    } else if (oldWidget.activeKey != widget.activeKey) {
      final animate =
          widget.shouldAnimateTransition?.call(
            oldWidget.activeKey,
            widget.activeKey,
          ) ??
          true;
      if (animate) {
        _fade.forward(from: 0);
      } else {
        _fade.value = 1;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    _visited.add(widget.activeKey);
    _visited.addAll(widget.eagerKeys);
    final keys = widget.pages.keys.toList();
    return FadeTransition(
      opacity: widget.animateTransitions ? _fade : kAlwaysCompleteAnimation,
      child: IndexedStack(
        sizing: StackFit.expand,
        index: keys.indexOf(widget.activeKey),
        children: [
          for (final key in keys)
            TickerMode(
              key: ValueKey(key),
              enabled: key == widget.activeKey,
              child: ExcludeFocus(
                excluding: key != widget.activeKey,
                child: _visited.contains(key)
                    ? ThemeUpdateScope(
                        active: key == widget.activeKey,
                        child: widget.pages[key]!,
                      )
                    : const SizedBox.shrink(),
              ),
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }
}
