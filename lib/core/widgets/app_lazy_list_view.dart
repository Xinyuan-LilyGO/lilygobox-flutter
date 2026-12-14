/*
 * @Description: 统一的按需构建纵向列表，避免长列表使用全量 SingleChildScrollView 造成卡顿。
 */

import 'package:material_ui/material_ui.dart';

import 'app_scroll_behavior.dart';

/// 基于 [ListView.builder] / [ListView.separated] 的公共按需滚动列表。
///
/// 仅构建可视区域附近的子项，并统一关闭内层重复滚动条装饰以保留 [AppScrollBehavior] 平滑滚轮。
class AppLazyListView extends StatelessWidget {
  const AppLazyListView({
    super.key,
    this.listKey,
    required this.itemCount,
    required this.itemBuilder,
    this.separatorBuilder,
    this.controller,
    this.padding = EdgeInsets.zero,
    this.primary = false,
    this.shrinkWrap = false,
    this.scrollCacheExtent,
    this.showScrollbar = true,
  });

  final Key? listKey;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final IndexedWidgetBuilder? separatorBuilder;
  final ScrollController? controller;
  final EdgeInsetsGeometry padding;
  final bool primary;
  final bool shrinkWrap;
  final ScrollCacheExtent? scrollCacheExtent;
  final bool showScrollbar;

  @override
  Widget build(BuildContext context) {
    final list = ScrollConfiguration(
      behavior: const AppScrollBehavior(scrollbars: false),
      child: separatorBuilder == null
          ? ListView.builder(
              key: listKey,
              controller: controller,
              primary: primary,
              shrinkWrap: shrinkWrap,
              padding: padding,
              scrollCacheExtent: scrollCacheExtent,
              itemCount: itemCount,
              itemBuilder: itemBuilder,
            )
          : ListView.separated(
              key: listKey,
              controller: controller,
              primary: primary,
              shrinkWrap: shrinkWrap,
              padding: padding,
              scrollCacheExtent: scrollCacheExtent,
              itemCount: itemCount,
              itemBuilder: itemBuilder,
              separatorBuilder: separatorBuilder!,
            ),
    );
    if (!showScrollbar) return list;
    return Scrollbar(controller: controller, child: list);
  }
}
