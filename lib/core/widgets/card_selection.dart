import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../context_menu/right_click_menu.dart';
import '../theme/definition.dart';
import 'action_button.dart';
import 'app_tooltip.dart';

/// A selection belongs to a list, keeping selections across filter changes when [allIds] is provided.
class CardSelection<T> extends ChangeNotifier {
  final _ids = <T>{};
  Set<T> _visible = {};
  T? _anchor;
  bool _active = false;
  bool _disposed = false;
  final _focus = FocusNode(debugLabel: 'card selection');
  VoidCallback? _barDelete;
  VoidCallback? _barRestore;
  String? _barDeleteLabel;
  bool get active => _active;
  Set<T> get selected => Set.unmodifiable(_ids);
  bool get all => _visible.isNotEmpty && _visible.every(_ids.contains);
  (int, int)? get _rangeBounds {
    final list = _visible.toList();
    var minIdx = -1;
    var maxIdx = -1;
    for (var i = 0; i < list.length; i++) {
      if (!_ids.contains(list[i])) continue;
      if (minIdx < 0) minIdx = i;
      maxIdx = i;
    }
    if (minIdx < 0 || minIdx >= maxIdx) return null;
    for (var i = minIdx; i <= maxIdx; i++) {
      if (!_ids.contains(list[i])) return (minIdx, maxIdx);
    }
    return null;
  }

  bool get canSelectRange => _rangeBounds != null;

  void selectRange() {
    if (_disposed) return;
    final bounds = _rangeBounds;
    if (bounds == null) return;
    final list = _visible.toList();
    _ids.addAll(list.sublist(bounds.$1, bounds.$2 + 1));
    _changed();
  }

  void sync(Iterable<T> ids, {Iterable<T>? allIds}) {
    _visible = ids.toSet();
    final retained = allIds?.toSet() ?? _visible;
    _ids.retainAll(retained);
    if (!_visible.contains(_anchor)) _anchor = null;
    if (retained.isEmpty) _active = false;
  }

  void _bindBarActions({
    VoidCallback? onDelete,
    VoidCallback? onRestore,
    String? deleteLabel,
  }) {
    final hadDelete = _barDelete != null;
    final hadRestore = _barRestore != null;
    final labelChanged = _barDeleteLabel != deleteLabel;
    _barDelete = onDelete;
    _barRestore = onRestore;
    _barDeleteLabel = deleteLabel;
    if ((hadDelete != (onDelete != null) ||
            hadRestore != (onRestore != null) ||
            labelChanged) &&
        !_disposed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed) notifyListeners();
      });
    }
  }

  void start(T id) {
    if (_disposed || !_visible.contains(id)) return;
    _ids.add(id);
    _anchor = id;
    _changed();
  }

  void toggle(T id) {
    if (_disposed || !_visible.contains(id)) return;
    if (HardwareKeyboard.instance.isShiftPressed && _anchor != null) {
      final list = _visible.toList();
      final a = list.indexOf(_anchor as T), b = list.indexOf(id);
      _ids.addAll(list.getRange(a < b ? a : b, (a > b ? a : b) + 1));
    } else {
      if (!_ids.remove(id)) {
        _ids.add(id);
        _anchor = id;
      } else if (_ids.isEmpty) {
        exit();
        return;
      } else {
        _anchor = id;
      }
    }
    _changed();
  }

  void selectAll() {
    if (_disposed || _visible.isEmpty) return;
    _ids.addAll(_visible);
    _changed();
  }

  void clear() {
    if (_disposed) return;
    _ids.clear();
    _anchor = null;
    _changed();
  }

  void _changed() {
    _active = true;
    notifyListeners();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed &&
          active &&
          _focus.context != null &&
          ModalRoute.isCurrentOf(_focus.context!) != false) {
        _focus.requestFocus();
      }
    });
  }

  void exit() {
    if (_disposed || !active) return;
    _active = false;
    _anchor = null;
    _ids.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _focus.dispose();
    super.dispose();
  }
}

class SelectableCard<T> extends StatefulWidget {
  const SelectableCard({
    super.key,
    required this.selection,
    required this.id,
    required this.theme,
    required this.child,
    this.enabled = true,
    this.radius = 16,
    this.menu,
  });
  final CardSelection<T> selection;
  final T id;
  final AppTheme theme;
  final Widget child;
  final bool enabled;
  final double radius;
  final List<RightClickMenuItem>? menu;
  @override
  State<SelectableCard<T>> createState() => _SelectableCardState<T>();
}

class _SelectableCardState<T> extends State<SelectableCard<T>> {
  final controller = RightClickMenuController();
  @override
  Widget build(BuildContext context) {
    final s = widget.selection;
    final selected = s._ids.contains(widget.id);
    final color = widget.theme.basePrimary;
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    void toggle() => s.toggle(widget.id);
    Widget card = Semantics(
      selected: s.active ? selected : null,
      enabled: s.active ? widget.enabled : null,
      child: MouseRegion(
        cursor: s.active && widget.enabled
            ? SystemMouseCursors.click
            : MouseCursor.defer,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: widget.enabled && !s.active
              ? () => s.start(widget.id)
              : null,
          onTap: s.active && widget.enabled ? toggle : null,
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 167),
            curve: Curves.fastOutSlowIn,
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              border: Border.all(
                color: selected ? color : color.withValues(alpha: 0),
              ),
            ),
            child: IgnorePointer(
              ignoring: s.active,
              child: ExcludeFocus(excluding: s.active, child: widget.child),
            ),
          ),
        ),
      ),
    );
    if (!s.active && widget.enabled) {
      card = ListenableBuilder(
        listenable: HardwareKeyboardModifiers.instance,
        builder: (context, child) {
          final kb = HardwareKeyboard.instance;
          final focused = FocusManager.instance.primaryFocus != null;
          final modifying =
              focused &&
              (kb.isControlPressed || kb.isMetaPressed || kb.isShiftPressed);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: modifying ? toggle : null,
            child: IgnorePointer(ignoring: modifying, child: child),
          );
        },
        child: card,
      );
    }
    final menu = widget.menu;
    if (!s.active && menu == null) return card;
    if (s.active && !widget.enabled) {
      return CardSelectionTarget<T>(selection: s, child: card);
    }
    final List<RightClickMenuItem> items;
    if (s.active) {
      final count = s._ids.length;
      final deleteText = s._barDeleteLabel ?? (zh ? '删除选中' : 'Delete selected');
      items = [
        RightClickMenuItem(
          label: selected
              ? (zh ? '取消选择此项' : 'Deselect item')
              : (zh ? '选择此项' : 'Select item'),
          icon: selected
              ? Symbols.check_box_outline_blank_rounded
              : Symbols.check_box_rounded,
          onTap: toggle,
        ),
        RightClickMenuItem(
          label: zh ? '区间选择' : 'Select range',
          icon: Symbols.linear_scale_rounded,
          isEnabled: s.canSelectRange,
          onTap: s.canSelectRange ? s.selectRange : null,
        ),
        RightClickMenuItem(
          label: s.all
              ? (zh ? '取消全选' : 'Deselect all')
              : (zh ? '全选' : 'Select all'),
          icon: s.all ? Symbols.deselect_rounded : Symbols.select_all_rounded,
          onTap: s.all ? s.clear : s.selectAll,
        ),
        RightClickMenuItem(
          label: zh ? '退出多选' : 'Exit selection',
          icon: Symbols.close_rounded,
          showDivider: s._barRestore != null || s._barDelete != null,
          onTap: s.exit,
        ),
        if (s._barRestore != null)
          RightClickMenuItem(
            label: count > 0
                ? (zh ? '还原选中 ($count)' : 'Restore ($count)')
                : (zh ? '还原选中' : 'Restore'),
            icon: Symbols.restore_from_trash_rounded,
            showDivider: s._barDelete != null,
            isEnabled: count > 0,
            onTap: count > 0 ? s._barRestore : null,
          ),
        if (s._barDelete != null)
          RightClickMenuItem(
            label: count > 0 ? '$deleteText ($count)' : deleteText,
            icon: Symbols.delete_rounded,
            isEnabled: count > 0,
            onTap: count > 0 ? s._barDelete : null,
          ),
      ];
    } else {
      items = [...menu!];
      if (widget.enabled) {
        items.insert(
          items.isEmpty ? 0 : items.length - 1,
          RightClickMenuItem(
            label: zh ? '多选' : 'Multi-select',
            icon: Symbols.select_all_rounded,
            showDivider: items.isNotEmpty,
            onTap: () => s.start(widget.id),
          ),
        );
      }
    }
    final anchor = RightClickMenuBuilder.buildMenuAnchor(
      context: context,
      controller: controller,
      theme: widget.theme,
      menuTapRegionGroupId: s,
      menuItems: [
        for (final item in items)
          RightClickMenuItem(
            key: item.key,
            label: item.label,
            labelWidget: item.labelWidget,
            icon: item.icon,
            isEnabled: item.isEnabled,
            showDivider: item.showDivider,
            isSelected: item.isSelected,
            children: item.children,
            onTap: item.onTap == null
                ? null
                : () {
                    controller.close();
                    item.onTap!();
                  },
          ),
      ],
      onSecondaryTap: () => Tooltip.dismissAllToolTips(),
      fitHeightToWindow: true,
      fitWidthToItems: true,
      child: card,
    );
    return s.active ? CardSelectionTarget<T>(selection: s, child: anchor) : anchor;
  }
}

class HardwareKeyboardModifiers extends ChangeNotifier {
  static final instance = HardwareKeyboardModifiers._();
  HardwareKeyboardModifiers._();
  bool _event(KeyEvent e) {
    if ([
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.controlRight,
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.metaRight,
      LogicalKeyboardKey.shiftLeft,
      LogicalKeyboardKey.shiftRight,
    ].contains(e.logicalKey)) {
      notifyListeners();
    }
    return false;
  }

  @override
  void addListener(VoidCallback listener) {
    if (!hasListeners) HardwareKeyboard.instance.addHandler(_event);
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) HardwareKeyboard.instance.removeHandler(_event);
  }
}

class CardSelectionBar<T> extends StatelessWidget {
  const CardSelectionBar({
    super.key,
    required this.selection,
    required this.theme,
    this.onDelete,
    this.onRestore,
    this.deleteLabel,
    this.buttonBackgroundColor,
    this.inline = false,
  });
  final CardSelection<T> selection;
  final AppTheme theme;
  final VoidCallback? onDelete, onRestore;
  final String? deleteLabel;
  final Color? buttonBackgroundColor;
  final bool inline;
  @override
  Widget build(BuildContext context) {
    final s = selection;
    final count = s._ids.length;
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final remove = count > 0 ? onDelete : null;
    final restore = count > 0 ? onRestore : null;
    s._bindBarActions(
      onDelete: remove,
      onRestore: restore,
      deleteLabel: deleteLabel,
    );
    if (!s.active) return const SizedBox.shrink();
    final actions = Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 6,
      children: [
        AppTooltip(
          message: zh ? '退出多选' : 'Exit selection',
          child: AppActionButton.compact(
            theme: theme,
            backgroundColor: buttonBackgroundColor,
            label: zh ? '取消' : 'Cancel',
            onPressed: s.exit,
          ),
        ),
        AppTooltip(
          message: zh ? '选中首尾已选项之间的全部内容' : 'Select range between first and last selected',
          child: AppActionButton.compact(
            theme: theme,
            backgroundColor: buttonBackgroundColor,
            label: zh ? '区间选择' : 'Select range',
            onPressed: s.canSelectRange ? s.selectRange : null,
          ),
        ),
        AppActionButton.compact(
          theme: theme,
          backgroundColor: buttonBackgroundColor,
          label: s.all
              ? (zh ? '取消全选' : 'Deselect all')
              : (zh ? '全选' : 'Select all'),
          onPressed: s.all ? s.clear : s.selectAll,
        ),
        if (onRestore != null)
          AppTooltip(
            message: zh ? '还原选中' : 'Restore selected',
            child: AppActionButton.compact(
              theme: theme,
              backgroundColor: buttonBackgroundColor,
              label: count > 0
                  ? (zh ? '还原选中 ($count)' : 'Restore ($count)')
                  : (zh ? '还原选中' : 'Restore'),
              onPressed: restore,
            ),
          ),
        AppTooltip(
          message: deleteLabel ?? (zh ? '删除选中' : 'Delete selected'),
          child: AppActionButton.compact(
            theme: theme,
            destructive: true,
            label: count > 0
                ? '${deleteLabel ?? (zh ? '删除选中' : 'Delete')} ($count)'
                : (deleteLabel ?? (zh ? '删除选中' : 'Delete')),
            onPressed: remove,
          ),
        ),
      ],
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, result) {
        if (!popped) s.exit();
      },
      child: Focus(
        focusNode: s._focus,
        onKeyEvent: (node, e) {
          if (e is! KeyDownEvent || ModalRoute.isCurrentOf(context) == false) {
            return KeyEventResult.ignored;
          }
          final kb = HardwareKeyboard.instance;
          if (e.logicalKey == LogicalKeyboardKey.escape) {
            s.exit();
          } else if (e.logicalKey == LogicalKeyboardKey.keyA &&
              (kb.isControlPressed || kb.isMetaPressed)) {
            s.selectAll();
          } else if (e.logicalKey == LogicalKeyboardKey.delete) {
            remove?.call();
          } else {
            return KeyEventResult.ignored;
          }
          return KeyEventResult.handled;
        },
        child: CardSelectionTarget<T>(
          selection: s,
          child: inline
              ? actions
              : Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                  child: SizedBox(width: double.infinity, child: actions),
                ),
        ),
      ),
    );
  }
}

/// 卡片、多选栏与搜索/筛选控件共用点击分组，点击周围空白处退出多选。
class CardSelectionTarget<T> extends StatelessWidget {
  const CardSelectionTarget({
    super.key,
    required this.selection,
    required this.child,
  });

  final CardSelection<T> selection;
  final Widget child;

  static final _scrollbarHits = Expando<bool>();

  static bool _hitsScrollbar(PointerDownEvent event) {
    final hits = HitTestResult();
    WidgetsBinding.instance.hitTestInView(hits, event.position, event.viewId);
    return hits.path.whereType<BoxHitTestEntry>().any((entry) {
      final target = entry.target;
      if (target is! RenderCustomPaint) return false;
      final painter = target.foregroundPainter;
      return painter is ScrollbarPainter &&
          painter.hitTestInteractive(entry.localPosition, event.kind);
    });
  }

  @override
  Widget build(BuildContext context) {
    return TapRegion(
      groupId: selection,
      onTapOutside: (event) {
        if (!selection.active ||
            ModalRoute.of(context)?.isCurrent == false ||
            (_scrollbarHits[event] ??= _hitsScrollbar(event))) {
          return;
        }
        selection.exit();
      },
      child: child,
    );
  }
}
