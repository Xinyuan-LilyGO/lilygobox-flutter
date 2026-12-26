import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/widgets/card_shadow.dart';
import '../../../../core/widgets/dialog_style.dart';
import '../../../../core/widgets/menu_item_surface.dart';
import '../../../../core/widgets/popup_menu_transition.dart';
import '../../domain/models.dart';
import '../../state/provider.dart';
import 'ai_duration.dart';

typedef _TurnAnchor = ({
  String jumpId,
  String title,
  String replySnippet,
  DateTime? time,
  int status,
  int globalIndex,
});

typedef _TurnSegment = ({
  List<_TurnAnchor> turns,
  int startIndex,
});

typedef _RailNode = ({
  int segIndex,
  bool isPill,
  _TurnSegment segment,
  _TurnAnchor? turn,
});

/// Antigravity 风格左侧单列微缩对话刻度轨：
/// - 短对话（<= 24 轮）：每轮 1 个圆点；
/// - 跨天或超长对话：按自然日折叠为胶囊（单天超过 28 轮时细分），当前所在天/段就地展开为全部圆点。
class ConversationTurnRail extends StatefulWidget {
  const ConversationTurnRail({
    super.key,
    required this.assistant,
    required this.theme,
    required this.onJumpToMessage,
    this.activeTurnId,
  });

  final AiAssistantProvider assistant;
  final AppTheme theme;
  final ValueChanged<String> onJumpToMessage;
  final ValueListenable<String?>? activeTurnId;

  @override
  State<ConversationTurnRail> createState() => _ConversationTurnRailState();
}

class _ConversationTurnRailState extends State<ConversationTurnRail> {
  static const _foldThreshold = 24;
  static const _dayMaxTurns = 28;
  static const _dayChunkSize = 24;
  static const _daySessionGap = Duration(minutes: 30);

  // 页面保活后，切页和悬停不必重新整理全部历史；只在显示浮卡时压缩空白。
  static final _whitespace = RegExp(r'\s+');
  (AiAssistantProvider, int, bool)? _outlineKey;
  List<_TurnAnchor> _turns = const [];
  List<_TurnSegment> _segments = const [];

  final _railScroll = ScrollController();
  final _activeItemKey = GlobalKey();
  Timer? _refresh;
  Timer? _hideTimer;
  int? _hoveredNodeKey;
  double? _hoveredY;
  bool _popoverHovered = false;
  String? _clickedJumpId;
  int? _expandedSegmentIndex;
  String? _lastAutoScrolledId;

  bool get _zh => Localizations.localeOf(context).languageCode == 'zh';

  @override
  void initState() {
    super.initState();
    widget.assistant.addListener(_scheduleRefresh);
    widget.activeTurnId?.addListener(_onScrollTurnChanged);
  }

  @override
  void didUpdateWidget(ConversationTurnRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assistant != widget.assistant) {
      oldWidget.assistant.removeListener(_scheduleRefresh);
      _refresh?.cancel();
      _refresh = null;
      _clickedJumpId = null;
      _expandedSegmentIndex = null;
      _lastAutoScrolledId = null;
      _hoveredNodeKey = null;
      _hoveredY = null;
      _popoverHovered = false;
      widget.assistant.addListener(_scheduleRefresh);
    }
    if (oldWidget.activeTurnId != widget.activeTurnId) {
      oldWidget.activeTurnId?.removeListener(_onScrollTurnChanged);
      widget.activeTurnId?.addListener(_onScrollTurnChanged);
    }
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _hideTimer?.cancel();
    _railScroll.dispose();
    widget.assistant.removeListener(_scheduleRefresh);
    widget.activeTurnId?.removeListener(_onScrollTurnChanged);
    super.dispose();
  }

  void _onScrollTurnChanged() {
    _clickedJumpId = null;
    _expandedSegmentIndex = null;
    if (mounted) setState(() {});
  }

  void _scheduleRefresh() {
    _refresh ??= Timer(const Duration(milliseconds: 200), () {
      _refresh = null;
      if (mounted) setState(() {});
    });
  }

  void _hoverNode(int key, BuildContext itemContext) {
    _hideTimer?.cancel();
    double? dy;
    final itemBox = itemContext.findRenderObject();
    final railBox = context.findRenderObject();
    if (itemBox is RenderBox &&
        railBox is RenderBox &&
        itemBox.attached &&
        railBox.attached) {
      dy = itemBox
          .localToGlobal(
            Offset(0, itemBox.size.height / 2),
            ancestor: railBox,
          )
          .dy;
    }
    if (_hoveredNodeKey != key || dy != _hoveredY) {
      setState(() {
        _hoveredNodeKey = key;
        if (dy != null) _hoveredY = dy;
      });
    }
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: 180), () {
      if (mounted && !_popoverHovered) {
        setState(() {
          _hoveredNodeKey = null;
          _hoveredY = null;
        });
      }
    });
  }

  bool _isAgentInput(AiMessage message) =>
      message.role == 'user' &&
      message.toolName == 'agent_message' &&
      message.toolArguments?['source_agent_id'] != 'manual' &&
      message.attachments.isEmpty;

  // 智能体输入折叠在回复详情中。高亮仍使用任务输入 ID，跳转则定位可见标题。
  final _replyTargets = <String, String>{};
  final _segmentOwners = <String, String>{};

  void _jumpToMessage(String id) =>
      widget.onJumpToMessage(_replyTargets[id] ?? id);

  String _agentTitle(AiMessage input) {
    final args = input.toolArguments;
    final role = switch (args?['source_agent_kind']) {
      'primary' => _zh ? '主智能体' : 'Main agent',
      'permanent' => _zh ? '子智能体' : 'Child agent',
      _ => _zh ? '智能体' : 'Agent',
    };
    final name = args?['source_agent_title']?.toString().trim() ?? '';
    return [role, if (name.isNotEmpty && name != role) name,
      if (input.content.trim().isNotEmpty) input.content.trim()].join(' · ');
  }

  List<_TurnAnchor> _collectTurns() {
    final owner = widget.assistant;
    final turns = <_TurnAnchor>[];
    final seenInputs = <String>{};
    final history = owner.displaySegments;
    _replyTargets.clear();
    _segmentOwners.clear();
    // Keep the input as the flow identity, but navigate by display segment.
    final anchors = <String, AiMessage>{};
    final latest = <String, String>{};
    final replies = <String, AiMessage>{};
    final segmentTimes = <String, DateTime?>{};
    String? lastTurn;
    for (var i = 0; i < history.length; i++) {
      final m = history[i];
      if (m.role == 'assistant') {
        final id = m.flowInputId;
        if (id == null) continue;
        final previous = latest[id];
        if (previous == null) continue;
        var segment = previous;
        if (m.previousReplyId != null && lastTurn != previous) {
          segment = m.id;
          anchors[segment] = anchors[previous]!;
          segmentTimes[segment] = m.createdAt;
          latest[id] = segment;
        }
        _segmentOwners[m.id] = segment;
        replies[segment] = m;
        lastTurn = segment;
        continue;
      }
      if (m.role != 'user' || !seenInputs.add(m.id)) continue;
      if (owner.isIndependentPending(m.id) || m.id == owner.pendingTurnSteerId) {
        if (lastTurn != null) _segmentOwners[m.id] = lastTurn;
        continue;
      }
      final mode = m.toolArguments?['delivery_mode'];
      if (lastTurn != null && (mode == 'guide' || m.flowInputId != null)) {
        _segmentOwners[m.id] = lastTurn;
        latest[m.id] = lastTurn;
        continue;
      }
      final next = i + 1 < history.length ? history[i + 1] : null;
      final reply = next?.role == 'assistant' && !next!.isRoleplayOpening ? next : null;
      if (_isAgentInput(m)) {
        if (reply == null || reply.elapsed == null ||
            (reply.flowInputId != null && reply.flowInputId != m.id) ||
            (mode == null && reply.flowInputId == null)) {
          continue;
        }
        _replyTargets[m.id] = reply.id;
      }
      lastTurn = m.id;
      latest[m.id] = m.id;
      anchors[m.id] = m;
      if (reply != null) replies[m.id] = reply;
    }
    final flows = {
      for (final flow in owner.taskFlows) latest[flow.input.id]: flow,
    };
    for (final entry in anchors.entries) {
      final key = entry.key;
      final m = entry.value;
      final flow = flows[key];
      final reply = flow?.reply ?? replies[key];
      final status = flow != null
          ? (flow.paused ? 3 : (flow.waiting || flow.parked ? 2 : 1))
          : switch (reply?.status) {
              AiResponseStatus.failed => 5,
              AiResponseStatus.stopped => 6,
              _ => 4,
            };
      final title = _isAgentInput(m) ? _agentTitle(m) : m.content.trim();
      final label = title.isEmpty ? (_zh ? '未命名问题' : 'Untitled prompt') : title;
      turns.add((
        jumpId: key,
        title: key == m.id ? label : '↳ $label',
        replySnippet: reply?.content.trim() ?? '',
        time: segmentTimes[key] ?? m.createdAt,
        status: status,
        globalIndex: turns.length,
      ));
    }
    return turns;
  }

  bool _sameDay(DateTime? a, DateTime? b) {
    if (a == null || b == null) return a == null && b == null;
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  List<_TurnSegment> _buildSegments(List<_TurnAnchor> turns) {
    if (turns.length <= _foldThreshold) {
      return [
        for (var i = 0; i < turns.length; i++)
          (turns: [turns[i]], startIndex: i),
      ];
    }
    final segments = <_TurnSegment>[];
    var dayStart = 0;
    for (var i = 1; i <= turns.length; i++) {
      final boundary =
          i == turns.length || !_sameDay(turns[i - 1].time, turns[i].time);
      if (!boundary) continue;
      final dayLen = i - dayStart;
      if (dayLen <= _dayMaxTurns) {
        segments.add((
          turns: turns.sublist(dayStart, i),
          startIndex: dayStart,
        ));
      } else {
        var chunkStart = dayStart;
        for (var k = dayStart + 1; k <= i; k++) {
          final split = k == i ||
              k - chunkStart >= _dayChunkSize ||
              (turns[k - 1].time != null &&
                  turns[k].time != null &&
                  turns[k].time!.difference(turns[k - 1].time!) >=
                      _daySessionGap);
          if (split) {
            segments.add((
              turns: turns.sublist(chunkStart, k),
              startIndex: chunkStart,
            ));
            chunkStart = k;
          }
        }
      }
      dayStart = i;
    }
    return segments;
  }

  void _ensureActiveVisible(String activeId) {
    if (_lastAutoScrolledId == activeId) return;
    _lastAutoScrolledId = activeId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _activeItemKey.currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.5,
        alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
      );
    });
  }

  String _formatTime(DateTime? dt) {
    if (dt == null) return '--';
    final y = dt.year.toString().padLeft(4, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$y.$mo.$d $h:$m:$s';
  }

  String _formatShortTime(DateTime? dt) {
    if (dt == null) return '--:--';
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String _segmentTitle(_TurnSegment segment) {
    final first = segment.turns.first.time;
    final last = segment.turns.last.time;
    if (first == null) return _zh ? '对话记录' : 'Conversation';
    final date = _zh
        ? '${first.year}年${first.month}月${first.day}日'
        : '${first.year}/${first.month}/${first.day}';
    final t1 = _formatShortTime(first);
    final t2 = last != null ? _formatShortTime(last) : t1;
    return t1 == t2 ? '$date, $t1' : '$date, $t1 – $t2';
  }

  String _segmentSubtitle(_TurnSegment segment) {
    final count = segment.turns.length;
    return _zh
        ? '$count 轮'
        : '$count ${count == 1 ? 'turn' : 'turns'}';
  }

  @override
  Widget build(BuildContext context) {
    final key = (widget.assistant, widget.assistant.revision, _zh);
    if (key != _outlineKey) {
      _turns = _collectTurns();
      _segments = _buildSegments(_turns);
      _outlineKey = key;
    }
    final turns = _turns;
    if (turns.isEmpty) return const SizedBox.shrink();

    final theme = widget.theme;
    final visibleId = _clickedJumpId ?? widget.activeTurnId?.value ?? turns.last.jumpId;
    final activeId = _segmentOwners[visibleId] ?? visibleId;
    final segments = _segments;
    final folded = turns.length > _foldThreshold;

    final activeSegIdx = segments.indexWhere(
      (seg) => seg.turns.any((t) => t.jumpId == activeId),
    );
    final expandedSegIdx = _expandedSegmentIndex != null &&
            _expandedSegmentIndex! < segments.length
        ? _expandedSegmentIndex!
        : (activeSegIdx >= 0 ? activeSegIdx : segments.length - 1);
    _ensureActiveVisible(activeId);

    _RailNode? previewNode;
    if (_hoveredNodeKey case final key?) {
      if (key < 0) {
        final segIdx = -key - 1;
        if (segIdx >= 0 && segIdx < segments.length) {
          previewNode = (
            segIndex: segIdx,
            isPill: true,
            segment: segments[segIdx],
            turn: null,
          );
        }
      } else if (key < turns.length) {
        final segIdx = segments.indexWhere(
          (s) => s.turns.any((t) => t.globalIndex == key),
        );
        if (segIdx >= 0) {
          previewNode = (
            segIndex: segIdx,
            isPill: false,
            segment: segments[segIdx],
            turn: turns[key],
          );
        }
      }
    }

    Widget buildRailDot({
      required int nodeKey,
      required bool isPill,
      required bool isActive,
      required bool isRunning,
      required VoidCallback onTap,
      required Key widgetKey,
    }) {
      final isHovered = _hoveredNodeKey == nodeKey;
      final dotHeight = isPill
          ? (isHovered ? 16.0 : 12.0)
          : (isHovered ? 7.0 : (isActive ? 6.0 : 4.5));
      final dotWidth = isPill
          ? (isHovered || isActive ? 4.5 : 4.0)
          : dotHeight;
      return Builder(
        builder: (itemContext) => MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => _hoverNode(nodeKey, itemContext),
          onExit: (_) => _scheduleHide(),
          child: GestureDetector(
            key: widgetKey,
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3.0, horizontal: 6),
              child: AnimatedContainer(
                key: isActive ? _activeItemKey : null,
                duration: const Duration(milliseconds: 140),
                width: dotWidth,
                height: dotHeight,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: isActive
                      ? theme.basePrimary
                      : isRunning
                      ? MaterialPalette.terminalIndicatorGreen
                      : isHovered
                      ? theme.textColorSecondary.withValues(alpha: 0.85)
                      : theme.textColorTertiary.withValues(alpha: 0.45),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxH = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : 400.0;
        final estimatedCardH =
            previewNode != null && previewNode.isPill
            ? math.min(
                340.0,
                56.0 + previewNode.segment.turns.length * 32.0,
              )
            : 148.0;
        final cardTop = ((_hoveredY ?? maxH / 2) - estimatedCardH / 2)
            .clamp(0.0, math.max(0.0, maxH - estimatedCardH))
            .toDouble();

        return SizedBox(
          width: previewNode != null ? 324 : 20,
          height: maxH,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                top: 0,
                bottom: 0,
                left: 0,
                width: 20,
                child: Center(
                  child: GestureDetector(
                    key: const ValueKey('workspace-turn-rail'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() {
                      if (_hoveredNodeKey == null) {
                        _hoveredNodeKey = turns.last.globalIndex;
                        _hoveredY = maxH / 2;
                      } else {
                        _hoveredNodeKey = null;
                        _hoveredY = null;
                      }
                    }),
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context).copyWith(
                        scrollbars: false,
                      ),
                      child: SingleChildScrollView(
                        controller: _railScroll,
                        primary: false,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var segIdx = 0;
                                segIdx < segments.length;
                                segIdx++)
                              Builder(
                                builder: (context) {
                                  final seg = segments[segIdx];
                                  final expanded = !folded ||
                                      segIdx == expandedSegIdx ||
                                      seg.turns.length == 1;
                                  final segActive = seg.turns.any(
                                    (t) => t.jumpId == activeId,
                                  );
                                  final segRunning = seg.turns.any(
                                    (t) => t.status == 1,
                                  );
                                  Widget buildPill() => buildRailDot(
                                    nodeKey: -(segIdx + 1),
                                    isPill: true,
                                    isActive: segActive,
                                    isRunning: segRunning,
                                    widgetKey: ValueKey(
                                      'outline-segment-$segIdx',
                                    ),
                                    onTap: () {
                                      final target = seg.turns.first.jumpId;
                                      setState(() {
                                        _clickedJumpId = target;
                                        _expandedSegmentIndex = segIdx;
                                        _hoveredNodeKey = null;
                                        _hoveredY = null;
                                      });
                                      _jumpToMessage(target);
                                    },
                                  );
                                  Widget buildDots() => Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      for (final turn in seg.turns)
                                        buildRailDot(
                                          nodeKey: turn.globalIndex,
                                          isPill: false,
                                          isActive: turn.jumpId == activeId,
                                          isRunning: turn.status == 1,
                                          widgetKey: ValueKey(
                                            'outline-anchor-${turn.jumpId}',
                                          ),
                                          onTap: () {
                                            final target = turn.jumpId;
                                            setState(() {
                                              _clickedJumpId = target;
                                              _expandedSegmentIndex = segIdx;
                                              _hoveredNodeKey = null;
                                              _hoveredY = null;
                                            });
                                            _jumpToMessage(target);
                                          },
                                        ),
                                    ],
                                  );
                                  if (!folded || seg.turns.length == 1) {
                                    return buildDots();
                                  }
                                  return AnimatedSize(
                                    duration: const Duration(milliseconds: 240),
                                    curve: Curves.easeOutCubic,
                                    alignment: Alignment.topCenter,
                                    child: expanded ? buildDots() : buildPill(),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (previewNode != null)
                Positioned(
                  left: 28,
                  top: cardTop,
                  child: MouseRegion(
                    onEnter: (_) {
                      _hideTimer?.cancel();
                      _popoverHovered = true;
                    },
                    onExit: (_) {
                      _popoverHovered = false;
                      _scheduleHide();
                    },
                    child: PopupMenuTransition(
                      alignment: Alignment.centerLeft,
                      child: previewNode.isPill
                          ? _segmentCard(
                              segIndex: previewNode.segIndex,
                              segment: previewNode.segment,
                              activeId: activeId,
                              theme: theme,
                            )
                          : _singleTurnCard(
                              segIndex: previewNode.segIndex,
                              turn: previewNode.turn!,
                              totalTurns: turns.length,
                              theme: theme,
                            ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  void _jumpToTurn(int segIndex, String jumpId) {
    setState(() {
      _clickedJumpId = jumpId;
      _expandedSegmentIndex = segIndex;
      _hoveredNodeKey = null;
      _hoveredY = null;
      _popoverHovered = false;
    });
    _jumpToMessage(jumpId);
  }

  Widget _singleTurnCard({
    required int segIndex,
    required _TurnAnchor turn,
    required int totalTurns,
    required AppTheme theme,
  }) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: AppCornerRadius.settingsPanel,
      boxShadow: AppElevation.overlay(theme),
    ),
    child: SizedBox(
      width: 288,
      child: MenuItemSurface(
        key: const ValueKey('workspace-turn-popover'),
        theme: theme,
        backgroundColor: theme.popupSurfaceColor,
        surfaceColor: theme.popupSurfaceColor,
        hoverColor: theme.interactionHoverColor(theme.popupSurfaceColor),
        borderRadius: AppCornerRadius.settingsPanel,
        onPressed: () => _jumpToTurn(segIndex, turn.jumpId),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                turn.title.replaceAll(_whitespace, ' '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14.5,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                  color: theme.textColorPrimary,
                ),
              ),
              if (turn.replySnippet.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  turn.replySnippet.replaceAll(_whitespace, ' '),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: theme.textColorSecondary,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Text(
                    _zh
                        ? '第 ${turn.globalIndex + 1} / $totalTurns 轮'
                        : '${turn.globalIndex + 1} of $totalTurns',
                    style: AppDialogStyle.descriptionStyle(
                      theme,
                    ).copyWith(fontFeatures: aiTimeFigures),
                  ),
                  const Spacer(),
                  Text(
                    _formatTime(turn.time),
                    style: AppDialogStyle.descriptionStyle(
                      theme,
                    ).copyWith(fontFeatures: aiTimeFigures),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _segmentCard({
    required int segIndex,
    required _TurnSegment segment,
    required String activeId,
    required AppTheme theme,
  }) => Container(
    key: const ValueKey('workspace-turn-popover'),
    width: 296,
    constraints: const BoxConstraints(maxHeight: 320),
    decoration: BoxDecoration(
      color: theme.popupSurfaceColor,
      borderRadius: AppCornerRadius.settingsPanel,
      boxShadow: AppElevation.overlay(theme),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MenuItemSurface(
          theme: theme,
          backgroundColor: theme.popupSurfaceColor,
          surfaceColor: theme.popupSurfaceColor,
          hoverColor: theme.interactionHoverColor(theme.popupSurfaceColor),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          onPressed: segment.turns.isEmpty
              ? null
              : () => _jumpToTurn(segIndex, segment.turns.first.jumpId),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _segmentTitle(segment),
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: theme.textColorPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _segmentSubtitle(segment),
                  style: AppDialogStyle.descriptionStyle(
                    theme,
                  ).copyWith(fontFeatures: aiTimeFigures),
                ),
              ],
            ),
          ),
        ),
        Flexible(
          child: ListView.separated(
            primary: false,
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
            itemCount: segment.turns.length,
            separatorBuilder: (_, _) => const SizedBox(height: 4),
            itemBuilder: (context, index) {
              final turn = segment.turns[index];
              final selected = turn.jumpId == activeId;
              return MenuItemSurface(
                theme: theme,
                isSelected: selected,
                disableWhenSelected: false,
                backgroundColor: theme.popupSurfaceColor,
                surfaceColor: theme.popupSurfaceColor,
                selectedColor: theme.basePrimary,
                selectedHoverColor: theme.baseTertiary,
                hoverColor: theme.interactionHoverColor(
                  theme.popupSurfaceColor,
                ),
                foregroundColor: selected
                    ? theme.materialColors.onPrimary
                    : theme.textColorPrimary,
                hoverForegroundColor: theme.textColorPrimary,
                borderRadius: AppCornerRadius.full,
                onPressed: () => _jumpToTurn(segIndex, turn.jumpId),
                child: Builder(
                  builder: (context) {
                    final fg = DefaultTextStyle.of(context).style.color;
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          Text(
                            _formatShortTime(turn.time),
                            style: TextStyle(
                              fontSize: 11,
                              fontFeatures: aiTimeFigures,
                              color: fg?.withValues(alpha: 0.72),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              turn.title.replaceAll(_whitespace, ' '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: fg,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}
