/*
 * @Description: 统一应用设置的紧凑内容布局、设置字段和局部深浅配色。
 */

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/widgets/action_button.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/dialog_style.dart';

class SettingsColors {
  const SettingsColors(this.theme);
  final AppTheme theme;
  Color get sidebar => theme.settingsSidebarColor;
  Color get content => theme.secondary;
  Color get control => theme.materialColors.surfaceContainerHigh;
  Color get hover => theme.settingsHoverColor;
  Color get divider => theme.materialColors.outlineVariant;
}

class SettingsContentLayout extends StatelessWidget {
  const SettingsContentLayout({
    super.key,
    required this.theme,
    required this.title,
    required this.description,
    required this.children,
  });
  final AppTheme theme;
  final String title;
  final String description;
  final List<Widget> children;

  static const contentWidth = 760.0;
  static const pagePadding = EdgeInsets.fromLTRB(24, 22, 24, 32);

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: pagePadding,
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: contentWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsContentHeader(
              theme: theme,
              title: title,
              description: description,
            ),
            ...children,
          ],
        ),
      ),
    ),
  );
}

/// 普通设置页面与延迟构建的模型服务列表共用的标题。
class SettingsContentHeader extends StatelessWidget {
  const SettingsContentHeader({
    super.key,
    required this.theme,
    required this.title,
    required this.description,
  });
  final AppTheme theme;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(right: 40),
        child: Text(
          title,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: theme.textColorPrimary,
          ),
        ),
      ),
      const SizedBox(height: 4),
      Text(
        description,
        style: TextStyle(
          fontSize: 12,
          height: 1.5,
          color: theme.textColorTertiary,
        ),
      ),
      const SizedBox(height: 14),
      Divider(height: 1, color: SettingsColors(theme).divider),
      const SizedBox(height: 14),
    ],
  );
}

class SettingsCollectionHeader extends StatelessWidget {
  const SettingsCollectionHeader({
    super.key,
    required this.theme,
    required this.title,
    required this.description,
    this.actionLabel,
    this.onAction,
    this.actionKey,
    this.extraAction,
  });

  final AppTheme theme;
  final String title;
  final String description;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Key? actionKey;
  final Widget? extraAction;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final heading = Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: theme.textColorPrimary,
        ),
      );
      final buttons = [
        if (actionLabel case final label?)
          AppActionButton(
            key: actionKey,
            theme: theme,
            label: label,
            icon: Symbols.add_rounded,
            iconSize: 18,
            iconSpacing: 6,
            fontSize: 12,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            onPressed: onAction,
          ),
        ?extraAction,
      ];
      final actions = switch (buttons) {
        [] => null,
        [final button] => button,
        _ => Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: buttons,
        ),
      };
      final descriptionText = Text(
        description,
        style: TextStyle(
          fontSize: 12,
          height: 1.4,
          color: theme.textColorTertiary,
        ),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (actions == null) ...[
            heading,
            const SizedBox(height: 3),
            descriptionText,
          ] else if (constraints.maxWidth < 480 && actionLabel != null) ...[
            heading,
            const SizedBox(height: 3),
            descriptionText,
            const SizedBox(height: 8),
            Align(alignment: AlignmentDirectional.centerEnd, child: actions),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      heading,
                      const SizedBox(height: 3),
                      descriptionText,
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth:
                        constraints.maxWidth *
                        (actionLabel == null ? .55 : .75),
                  ),
                  child: actions,
                ),
              ],
            ),
        ],
      );
    },
  );
}

/// 无边框设置分组，保持与存储管理页面一致的表面样式。
class SettingsPanel extends StatelessWidget {
  const SettingsPanel({
    super.key,
    required this.theme,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.borderRadius = AppCornerRadius.settingsPanel,
  });
  final AppTheme theme;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: theme.primary,
      borderRadius: borderRadius,
    ),
    child: Padding(padding: padding, child: child),
  );
}

class SettingsDragHandle extends StatelessWidget {
  const SettingsDragHandle({
    super.key,
    required this.theme,
    required this.index,
    required this.total,
    required this.enabled,
    required this.label,
    required this.onMove,
  });

  final AppTheme theme;
  final int index;
  final int total;
  final bool enabled;
  final String label;
  final void Function(int oldIndex, int newIndex) onMove;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      enabled: enabled,
      onIncrease: enabled && index < total - 1
          ? () => onMove(index, index + 1)
          : null,
      onDecrease: enabled && index > 0 ? () => onMove(index, index - 1) : null,
      child: AppTooltip(
        message: label,
        child: MouseRegion(
          cursor: enabled ? SystemMouseCursors.grab : SystemMouseCursors.basic,
          child: ReorderableDragStartListener(
            index: index,
            enabled: enabled,
            child: Container(
              color: Colors.transparent,
              width: 28,
              height: 28,
              child: Icon(
                Symbols.drag_indicator_rounded,
                size: 20,
                color: theme.iconColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SettingsLibraryCard extends StatelessWidget {
  const SettingsLibraryCard({
    super.key,
    required this.theme,
    this.leading,
    required this.details,
    required this.actions,
  });

  final AppTheme theme;
  final Widget? leading;
  final Widget details;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final buttons = Wrap(
      alignment: WrapAlignment.end,
      spacing: 4,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: actions,
    );
    final body = LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth <
            MediaQuery.textScalerOf(context).scale(620)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              details,
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: buttons,
              ),
            ],
          );
        }
        return Row(
          spacing: 12,
          children: [
            Expanded(child: details),
            buttons,
          ],
        );
      },
    );
    return SettingsPanel(
      theme: theme,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: leading == null
          ? body
          : Row(
              children: [
                leading!,
                const SizedBox(width: 8),
                Expanded(child: body),
              ],
            ),
    );
  }
}

/// 统一设置页可拖拽排序列表：支持拖拽中鼠标滚轮滚动。
class SettingsReorderableScrollView extends StatefulWidget {
  const SettingsReorderableScrollView({
    super.key,
    this.listKey,
    this.scrollCacheExtent,
    required this.header,
    required this.itemCount,
    required this.itemBuilder,
    required this.onReorderStart,
    required this.onReorderItem,
    this.onReorderEnd,
  });

  final Key? listKey;
  final ScrollCacheExtent? scrollCacheExtent;
  final Widget header;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final void Function(int index) onReorderStart;
  final ReorderCallback onReorderItem;
  final void Function(int index)? onReorderEnd;

  @override
  State<SettingsReorderableScrollView> createState() =>
      _SettingsReorderableScrollViewState();
}

class _SettingsReorderableScrollViewState
    extends State<SettingsReorderableScrollView> {
  final ScrollController _scrollController = ScrollController();
  bool _dragging = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (!_dragging ||
        event is! PointerScrollEvent ||
        !_scrollController.hasClients) {
      return;
    }
    final position = _scrollController.position;
    final target = (position.pixels + event.scrollDelta.dy).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (target != position.pixels) {
      _scrollController.jumpTo(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerSignal: _handlePointerSignal,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const pagePadding = SettingsContentLayout.pagePadding;
          final sidePadding =
              ((constraints.maxWidth - SettingsContentLayout.contentWidth) / 2)
                  .clamp(pagePadding.left, double.infinity);
          final padding = pagePadding.copyWith(
            left: sidePadding,
            right: sidePadding,
          );
          final hasItems = widget.itemCount > 0;
          return CustomScrollView(
            controller: _scrollController,
            scrollCacheExtent: widget.scrollCacheExtent,
            slivers: [
              SliverPadding(
                padding: hasItems ? padding.copyWith(bottom: 0) : padding,
                sliver: SliverToBoxAdapter(child: widget.header),
              ),
              if (hasItems)
                SliverPadding(
                  padding: padding.copyWith(top: 0),
                  sliver: SliverReorderableList(
                    key: widget.listKey,
                    autoScrollerVelocityScalar: 500,
                    dragBoundaryProvider: (context) =>
                        _SettingsDragBoundary(context, this.context),
                    itemCount: widget.itemCount,
                    proxyDecorator: (child, index, animation) => IgnorePointer(
                      child: Material(color: Colors.transparent, child: child),
                    ),
                    onReorderStart: (index) {
                      _dragging = true;
                      widget.onReorderStart(index);
                    },
                    onReorderEnd: (index) {
                      _dragging = false;
                      widget.onReorderEnd?.call(index);
                    },
                    onReorderItem: widget.onReorderItem,
                    itemBuilder: widget.itemBuilder,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

// 拖拽代理限制在列表可见区域内，边缘保留少量余量以触发自动滚动。
class _SettingsDragBoundary extends DragBoundaryDelegate<Rect> {
  _SettingsDragBoundary(this.listContext, this.viewportContext);

  final BuildContext listContext;
  final BuildContext viewportContext;

  Rect _bounds(Rect item) {
    final sliver = listContext.findRenderObject()! as RenderSliver;
    final viewport = viewportContext.findRenderObject()! as RenderBox;
    final origin = MatrixUtils.transformPoint(
      sliver.getTransformTo(null),
      Offset.zero,
    );
    final viewportOrigin = viewport.localToGlobal(Offset.zero);
    final top = math.max(
      viewportOrigin.dy,
      origin.dy - sliver.constraints.scrollOffset,
    );
    final bottom = math.min(
      viewportOrigin.dy + viewport.size.height + 1,
      origin.dy -
          sliver.constraints.scrollOffset +
          sliver.geometry!.scrollExtent,
    );
    return Rect.fromLTRB(
      origin.dx,
      top,
      origin.dx + sliver.constraints.crossAxisExtent,
      math.max(bottom, top + item.height),
    );
  }

  @override
  bool isWithinBoundary(Rect item) {
    final bounds = _bounds(item);
    return item.left >= bounds.left &&
        item.right <= bounds.right &&
        item.top >= bounds.top &&
        item.bottom <= bounds.bottom;
  }

  @override
  Rect nearestPositionWithinBoundary(Rect item) {
    final bounds = _bounds(item);
    return Rect.fromLTWH(
      item.left.clamp(
        bounds.left,
        math.max(bounds.left, bounds.right - item.width),
      ),
      item.top.clamp(
        bounds.top,
        math.max(bounds.top, bounds.bottom - item.height),
      ),
      item.width,
      item.height,
    );
  }
}

class SettingsSection extends StatelessWidget {
  static const contentPadding = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 10,
  );
  const SettingsSection({
    super.key,
    required this.theme,
    required this.title,
    required this.description,
    this.child,
    this.trailing,
    this.stacked = false,
  });
  final AppTheme theme;
  final String title;
  final String description;
  final Widget? child;
  final Widget? trailing;
  final bool stacked;

  @override
  Widget build(BuildContext context) => SettingsPanel(
    theme: theme,
    padding: contentPadding,
    child: LayoutBuilder(
      builder: (context, constraints) {
        if (stacked || constraints.maxWidth < 560) {
          return SettingsField(
            theme: theme,
            title: title,
            description: description,
            trailing: trailing,
            child: child,
          );
        }
        return Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: theme.textColorPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: theme.textColorTertiary,
                    ),
                  ),
                ],
              ),
            ),
            if (trailing != null || child != null) ...[
              const SizedBox(width: 20),
              if (trailing != null)
                trailing!
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 240),
                  child: child,
                ),
            ],
          ],
        );
      },
    ),
  );
}

class SettingsField extends StatelessWidget {
  const SettingsField({
    super.key,
    required this.theme,
    required this.title,
    required this.description,
    this.child,
    this.trailing,
    this.stackTrailingBelowWidth,
  });
  final AppTheme theme;
  final String title;
  final String description;
  final Widget? child;
  final Widget? trailing;

  /// 空间不足时将非 Flexible 的右侧控件移到说明下方。
  final double? stackTrailingBelowWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final stacked =
          trailing != null &&
          stackTrailingBelowWidth != null &&
          constraints.maxWidth < stackTrailingBelowWidth!;
      final text = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppDialogStyle.fieldTitleStyle(theme)),
          if (description.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(description, style: AppDialogStyle.descriptionStyle(theme)),
          ],
        ],
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (stacked) ...[
            text,
            const SizedBox(height: 8),
            SizedBox(width: double.infinity, child: trailing),
          ] else
            Row(
              children: [
                Expanded(flex: 2, child: text),
                if (trailing case final action?) ...[
                  const SizedBox(width: 8),
                  if (stackTrailingBelowWidth != null)
                    Flexible(
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: action,
                      ),
                    )
                  else if (action is Flexible)
                    Flexible(
                      flex: action.flex,
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: action.child,
                      ),
                    )
                  else
                    action,
                ],
              ],
            ),
          if (child case final control?) ...[
            const SizedBox(height: 8),
            control,
          ],
        ],
      );
    },
  );
}
