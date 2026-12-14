/*
 * @Description: 按需创建并保留已访问页面，切换时暂停隐藏页面动画并隔离键盘焦点。
 */

import 'package:flutter/rendering.dart';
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
  Object? _outgoingKey;
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    value: 1,
  )..addStatusListener(_handleFadeStatus);

  void _handleFadeStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _outgoingKey != null) {
      setState(() => _outgoingKey = null);
    }
  }

  void _finishTransition() {
    _outgoingKey = null;
    _fade.value = 1;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled) {
      _finishTransition();
    }
  }

  @override
  void didUpdateWidget(RetainedPageStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    _visited.removeWhere((key) => !widget.pages.containsKey(key));
    final from = oldWidget.activeKey;
    final to = widget.activeKey;
    if (!widget.animateTransitions ||
        MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled ||
        !widget.pages.containsKey(from)) {
      _finishTransition();
    } else if (from != to) {
      if (widget.shouldAnimateTransition?.call(from, to) == false) {
        _finishTransition();
        return;
      }
      // 快速返回时交换上下层，保持两页当前的混合比例。
      final start = _outgoingKey == to ? 1 - _fade.value : 0.0;
      if (start == 1) {
        _finishTransition();
        return;
      }
      _outgoingKey = from;
      _fade.value = start;
      // 首次构建、布局长对话可能超过整个过渡时长。等布局完成后再计时，
      // 此前仍绘制旧页，不能用 isAnimating 判断它是否可见。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.activeKey == to && _outgoingKey == from) {
          _fade.forward();
        }
      });
    } else if (_outgoingKey != null &&
        !widget.pages.containsKey(_outgoingKey)) {
      _finishTransition();
    }
  }

  @override
  Widget build(BuildContext context) {
    _visited.add(widget.activeKey);
    _visited.addAll(widget.eagerKeys);
    final keys = widget.pages.keys.toList();
    final activeIndex = keys.indexOf(widget.activeKey);
    final outgoingIndex = _outgoingKey == null
        ? -1
        : keys.indexOf(_outgoingKey!);
    return _RetainedStack(
      activeIndex: activeIndex,
      outgoingIndex: outgoingIndex >= 0 ? outgoingIndex : null,
      children: [
        for (final key in keys)
          _buildPage(
            key,
            isActive: key == widget.activeKey,
            isOutgoing: key == _outgoingKey,
          ),
      ],
    );
  }

  Widget _buildPage(
    Object key, {
    required bool isActive,
    required bool isOutgoing,
  }) {
    final visible = isActive || isOutgoing;
    final child = TickerMode(
      enabled: isActive,
      child: ExcludeFocus(
        excluding: !isActive,
        child: ExcludeSemantics(
          excluding: !isActive,
          child: IgnorePointer(
            ignoring: !isActive,
            child: _visited.contains(key)
                ? ThemeUpdateScope(
                    active: isActive,
                    // 保持层级不变，否则退场时会销毁页面及其滚动状态。
                    child: FadeTransition(
                      opacity: isActive ? _fade : kAlwaysCompleteAnimation,
                      child: widget.pages[key]!,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ),
    );
    return Visibility(
      key: ValueKey(key),
      visible: visible,
      maintainState: true,
      maintainAnimation: true,
      child: child,
    );
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }
}

class _RetainedStack extends MultiChildRenderObjectWidget {
  const _RetainedStack({
    required this.activeIndex,
    required this.outgoingIndex,
    required super.children,
  });

  final int activeIndex;
  final int? outgoingIndex;

  @override
  _RenderRetainedStack createRenderObject(BuildContext context) =>
      _RenderRetainedStack(activeIndex, outgoingIndex);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderRetainedStack renderObject,
  ) {
    renderObject
      ..activeIndex = activeIndex
      ..outgoingIndex = outgoingIndex;
  }
}

class _RenderRetainedStack extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, StackParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, StackParentData> {
  _RenderRetainedStack(this._activeIndex, this._outgoingIndex);

  int _activeIndex;
  set activeIndex(int value) {
    if (_activeIndex == value) return;
    _activeIndex = value;
    markNeedsLayout();
  }

  int? _outgoingIndex;
  set outgoingIndex(int? value) {
    if (_outgoingIndex == value) return;
    _outgoingIndex = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! StackParentData) {
      child.parentData = StackParentData();
    }
  }

  RenderBox? _childAt(int? target) {
    if (target == null || target < 0) return null;
    var index = 0;
    var child = firstChild;
    while (child != null) {
      if (index == target) return child;
      child = childAfter(child);
      index++;
    }
    return null;
  }

  @override
  void performLayout() {
    size = constraints.biggest;
    final childConstraints = BoxConstraints.tight(size);
    final outgoing = _childAt(_outgoingIndex);
    if (outgoing != null) {
      outgoing.layout(childConstraints);
    }
    final active = _childAt(_activeIndex);
    if (active != null && !identical(active, outgoing)) {
      active.layout(childConstraints);
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final outgoing = _childAt(_outgoingIndex);
    if (outgoing != null) {
      context.paintChild(outgoing, offset);
    }
    final active = _childAt(_activeIndex);
    if (active != null && !identical(active, outgoing)) {
      context.paintChild(active, offset);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final active = _childAt(_activeIndex);
    if (active == null) return false;
    return active.hitTest(result, position: position);
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    final active = _childAt(_activeIndex);
    if (active != null) visitor(active);
  }
}
