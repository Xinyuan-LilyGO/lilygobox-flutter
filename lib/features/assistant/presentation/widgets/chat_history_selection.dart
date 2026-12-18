import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart'
    show
        RenderBox,
        Selectable,
        SelectedContent,
        SelectionEdgeUpdateEvent,
        SelectionEventType,
        SelectionResult;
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
        onCopy: () {
          if (_allSelected && widget.hasUnloadedMessages()) {
            unawaited(_copyAll());
          } else {
            final copy = copySelectionWithLineBreaks(
              _selectionAreaKey.currentState,
            );
            if (copy != null) {
              unawaited(copy);
            } else {
              Actions.invoke(region.context, CopySelectionTextIntent.copy);
            }
          }
          region.hideToolbar();
        },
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
        () => copySelectionWithLineBreaks(_selectionAreaKey.currentState),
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

Future<void>? copySelectionWithLineBreaks(SelectionAreaState? area) {
  if (area == null || !area.mounted) return null;
  final root = area.selectableRegion.context;
  if (root is! Element) return null;
  final selectables = <Selectable>[];
  final seen = <Selectable>{};
  void visit(Element element) {
    final widget = element.widget;
    if (widget is SelectionContainer && widget.delegate == null) return;
    if (widget is SelectionRegistrarScope) {
      final registrar = widget.registrar;
      if (registrar is MultiSelectableSelectionContainerDelegate) {
        for (final selectable in registrar.selectables) {
          if (selectable is! State && seen.add(selectable)) {
            selectables.add(selectable);
          }
        }
      }
    }
    element.visitChildren(visit);
  }

  root.visitChildren(visit);
  final selected = _joinSelectedContents(selectables);
  if (selected == null) return null;
  return Clipboard.setData(ClipboardData(text: selected.plainText));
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
  _HistoryCopyAction(this.allSelected, this.copyAll, this.copySelection);

  final bool Function() allSelected;
  final Future<void> Function() copyAll;
  final Future<void>? Function() copySelection;

  @override
  Object? invoke(CopySelectionTextIntent intent) {
    if (allSelected()) return copyAll();
    return copySelection() ?? callingAction?.invoke(intent);
  }
}

final _trailingWhitespace = RegExp(r'\s$');
final _leadingWhitespace = RegExp(r'^\s');
final _listMarkerPattern = RegExp(r'^(?:\d+\.|[•\-*])$');

SelectedContent? _joinSelectedContents(List<Selectable> selectables) {
  final items =
      <({Selectable selectable, String text, ({Rect start, Rect end})? bounds})>[
        for (final selectable in selectables)
          if (selectable.getSelectedContent()?.plainText case final text?
              when text.isNotEmpty)
            (
              selectable: selectable,
              text: text,
              bounds: _selectedGlobalBounds(selectable),
            ),
      ];
  if (items.isEmpty) return null;
  if (items.length == 1) return SelectedContent(plainText: items.single.text);
  items.sort((a, b) {
    final aStart = a.bounds?.start;
    final bStart = b.bounds?.start;
    if (aStart == null || bStart == null) return 0;
    if (!_sameSelectionLine(aStart, bStart)) {
      return aStart.top.compareTo(bStart.top);
    }
    return aStart.left.compareTo(bStart.left);
  });

  final buffer = StringBuffer()..write(items.first.text);
  var prevBounds = items.first.bounds;
  for (var i = 1; i < items.length; i++) {
    final prevText = items[i - 1].text;
    final curr = items[i];
    final currBounds = curr.bounds;
    if (prevBounds != null && currBounds != null) {
      final separator = _selectionSeparator(
        prevText,
        curr.text,
        prevBounds.start,
        prevBounds.end,
        currBounds.start,
      );
      if (separator.isNotEmpty) buffer.write(separator);
    }
    buffer.write(curr.text);
    prevBounds = currBounds;
  }
  return SelectedContent(plainText: buffer.toString());
}

bool _sameSelectionLine(Rect a, Rect b) {
  final overlapY = math.min(a.bottom, b.bottom) - math.max(a.top, b.top);
  final minHeight = math.min(a.height, b.height);
  return overlapY > math.max(2.0, minHeight * 0.25);
}

String _selectionSeparator(
  String prevText,
  String currText,
  Rect prevStart,
  Rect prevEnd,
  Rect currStart,
) {
  if (prevText.endsWith('\n') || currText.startsWith('\n')) return '';
  if (_listMarkerPattern.hasMatch(prevText.trim()) &&
      currStart.left >= prevStart.left &&
      (_sameSelectionLine(prevStart, currStart) ||
          _sameSelectionLine(prevEnd, currStart))) {
    return _leadingWhitespace.hasMatch(currText) ? '' : ' ';
  }
  final sameLine = _sameSelectionLine(prevEnd, currStart);
  if (!sameLine && currStart.center.dy > prevEnd.center.dy) {
    return '\n';
  }
  if (sameLine &&
      !_trailingWhitespace.hasMatch(prevText) &&
      !_leadingWhitespace.hasMatch(currText)) {
    final gapX = math.max(
      currStart.left - prevEnd.right,
      prevEnd.left - currStart.right,
    );
    if (gapX >= 10.0) return ' ';
  }
  return '';
}

({Rect start, Rect end})? _selectedGlobalBounds(Selectable selectable) {
  final localRects = selectable.value.selectionRects.isNotEmpty
      ? selectable.value.selectionRects
      : selectable.boundingBoxes;
  if (localRects.isEmpty) return null;
  final transform = selectable.getTransformTo(null);
  Rect? start;
  Rect? end;
  for (final local in localRects) {
    final rect = MatrixUtils.transformRect(transform, local);
    if (!rect.isFinite) continue;
    if (start == null ||
        rect.top < start.top - 0.5 ||
        ((rect.top - start.top).abs() <= 0.5 && rect.left < start.left)) {
      start = rect;
    }
    if (end == null ||
        rect.bottom > end.bottom + 0.5 ||
        ((rect.bottom - end.bottom).abs() <= 0.5 && rect.right > end.right)) {
      end = rect;
    }
  }
  if (start == null || end == null) return null;
  return (start: start, end: end);
}
