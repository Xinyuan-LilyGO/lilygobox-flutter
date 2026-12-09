import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart'
    show RenderBox, SelectionEdgeUpdateEvent, SelectionEventType, SelectionResult;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/context_menu/text_selection_menu.dart';
import '../../domain/models.dart';

class ChatHistorySelection extends StatefulWidget {
  const ChatHistorySelection({
    super.key,
    required this.focusNode,
    required this.messages,
    required this.hasUnloadedMessages,
    required this.child,
    this.onSelectionChanged,
  });

  final FocusNode focusNode;
  final List<AiMessage> messages;
  final bool Function() hasUnloadedMessages;
  final Widget child;
  final VoidCallback? onSelectionChanged;

  @override
  State<ChatHistorySelection> createState() => ChatHistorySelectionState();
}

class ChatHistorySelectionState extends State<ChatHistorySelection> {
  final _selectionAreaKey = GlobalKey<SelectionAreaState>();
  bool _allSelected = false;
  bool hasSelection = false;
  int? _mousePointer;
  Offset? _dragPosition;
  bool _refreshPending = false;

  /// 滚轮动画会移动正文而不产生鼠标移动事件；布局完成后重新定位拖选终点。
  bool _followDrag(ScrollUpdateNotification notification, BuildContext region) {
    final pointer = _mousePointer;
    if (pointer == null ||
        _dragPosition == null ||
        !hasSelection ||
        notification.metrics.axis != Axis.vertical ||
        _refreshPending) {
      return false;
    }
    _refreshPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshPending = false;
      final position = _dragPosition;
      if (!region.mounted ||
          pointer != _mousePointer ||
          position == null ||
          !widget.focusNode.hasFocus ||
          !hasSelection) {
        return;
      }
      final status = SelectableRegionSelectionStatusScope.maybeOf(region);
      if (status?.value != SelectableRegionSelectionStatus.changing) return;
      final registrar = region
          .getInheritedWidgetOfExactType<SelectionRegistrarScope>()
          ?.registrar;
      if (registrar is SelectionContainerDelegate) {
        registrar.dispatchSelectionEvent(
          SelectionEdgeUpdateEvent.forEnd(globalPosition: position),
        );
      }
    });
    return false;
  }

  Future<void> _copyAll() async {
    final contents = [for (final message in widget.messages) message.content];
    final text = contents.length < 1024
        ? _joinMessages(contents)
        : await compute(_joinMessages, contents);
    await Clipboard.setData(ClipboardData(text: text));
  }

  Widget _contextMenu(BuildContext context, SelectableRegionState region) =>
      AppTextSelectionMenu.buildRegionWithActions(
        context,
        region,
        onSelectAll: () {
          region.selectAll();
          _allSelected = widget.hasUnloadedMessages();
          region.hideToolbar();
        },
        onCopy: _allSelected && widget.hasUnloadedMessages()
            ? () {
                unawaited(_copyAll());
                region.hideToolbar();
              }
            : null,
      );

  @override
  Widget build(BuildContext context) => Actions(
    actions: {
      SelectAllTextIntent: _HistorySelectAllAction(
        () => _allSelected = widget.hasUnloadedMessages(),
      ),
      CopySelectionTextIntent: _HistoryCopyAction(
        () => _allSelected && widget.hasUnloadedMessages(),
        _copyAll,
      ),
    },
    child: Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            event.logicalKey != LogicalKeyboardKey.controlLeft &&
            event.logicalKey != LogicalKeyboardKey.controlRight &&
            event.logicalKey != LogicalKeyboardKey.shiftLeft &&
            event.logicalKey != LogicalKeyboardKey.shiftRight &&
            event.logicalKey != LogicalKeyboardKey.keyC &&
            event.logicalKey != LogicalKeyboardKey.keyA) {
          _allSelected = false;
        }
        return KeyEventResult.ignored;
      },
      child: Listener(
        onPointerDown: (event) {
          if (event.buttons == kPrimaryMouseButton) _allSelected = false;
          if (event.kind == PointerDeviceKind.mouse &&
              event.buttons == kPrimaryMouseButton) {
            if (!hasSelection) {
              _selectionAreaKey.currentState?.selectableRegion.clearSelection();
            }
            _mousePointer = event.pointer;
            _dragPosition = null;
          }
        },
        onPointerMove: (event) {
          if (event.pointer == _mousePointer) _dragPosition = event.position;
        },
        onPointerUp: (event) {
          if (event.pointer == _mousePointer) _mousePointer = null;
        },
        onPointerCancel: (event) {
          if (event.pointer == _mousePointer) _mousePointer = null;
        },
        child: SelectionArea(
          key: _selectionAreaKey,
          focusNode: widget.focusNode,
          onSelectionChanged: (content) {
            final previous = hasSelection;
            hasSelection = content != null && content.plainText.isNotEmpty;
            if (!hasSelection) _allSelected = false;
            if (previous != hasSelection) widget.onSelectionChanged?.call();
          },
          contextMenuBuilder: _contextMenu,
          child: Builder(
            builder: (region) => NotificationListener<ScrollUpdateNotification>(
              onNotification: (notification) =>
                  _followDrag(notification, region),
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

String _joinMessages(List<String> contents) => contents.join('\n\n');

/// 隔离嵌套滚动容器的横向越界判定，避免右侧气泡等窄滚动区在拖选下方文本时误返回 previous。
class ScrollableSelectionGuard extends StatefulWidget {
  const ScrollableSelectionGuard({super.key, required this.child});

  final Widget child;

  @override
  State<ScrollableSelectionGuard> createState() =>
      _ScrollableSelectionGuardState();
}

class _ScrollableSelectionGuardState extends State<ScrollableSelectionGuard> {
  late final _delegate = _ScrollableSelectionGuardDelegate(
    () => context.findRenderObject() as RenderBox?,
  );

  @override
  void dispose() {
    _delegate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SelectionContainer(delegate: _delegate, child: widget.child);
}

class _ScrollableSelectionGuardDelegate
    extends StaticSelectionContainerDelegate {
  _ScrollableSelectionGuardDelegate(this._box);

  final RenderBox? Function() _box;

  @override
  SelectionResult handleSelectionEdgeUpdate(SelectionEdgeUpdateEvent event) {
    final box = _box();
    if (box != null && box.attached && box.hasSize) {
      final topLeft = box.localToGlobal(Offset.zero);
      final bottomRight = box.localToGlobal(box.size.bottomRight(Offset.zero));
      final dy = event.globalPosition.dy;
      if ((dy < topLeft.dy || dy > bottomRight.dy) &&
          (event.globalPosition.dx < topLeft.dx ||
              event.globalPosition.dx > bottomRight.dx)) {
        final clampedX = event.globalPosition.dx
            .clamp(topLeft.dx, bottomRight.dx)
            .toDouble();
        final adjusted = Offset(clampedX, dy);
        event = event.type == SelectionEventType.endEdgeUpdate
            ? SelectionEdgeUpdateEvent.forEnd(
                globalPosition: adjusted,
                granularity: event.granularity,
              )
            : SelectionEdgeUpdateEvent.forStart(
                globalPosition: adjusted,
                granularity: event.granularity,
              );
      }
    }
    return super.handleSelectionEdgeUpdate(event);
  }
}

class _HistorySelectAllAction extends Action<SelectAllTextIntent> {
  _HistorySelectAllAction(this.onSelectAll);

  final VoidCallback onSelectAll;

  @override
  Object? invoke(SelectAllTextIntent intent) {
    final result = callingAction?.invoke(intent);
    onSelectAll();
    return result;
  }
}

class _HistoryCopyAction extends Action<CopySelectionTextIntent> {
  _HistoryCopyAction(this.allSelected, this.copyAll);

  final bool Function() allSelected;
  final Future<void> Function() copyAll;

  @override
  Object? invoke(CopySelectionTextIntent intent) =>
      allSelected() ? copyAll() : callingAction?.invoke(intent);
}
