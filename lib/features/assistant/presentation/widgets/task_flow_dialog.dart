import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/rendering.dart'
    show ClipRectLayer, RenderProxyBox, RenderProxySliver, SliverGeometry;
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

import '../../../../core/context_menu/right_click_menu.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/widgets/app_scroll_behavior.dart';
import '../../../../core/widgets/card_selection.dart';
import '../../../../core/widgets/confirmation_dialog.dart';
import '../../../../core/widgets/dialog_style.dart';
import '../../../../core/widgets/menu_item_surface.dart';
import '../../../../core/widgets/settings/compact_switch.dart';
import '../../../../core/widgets/settings/search_field.dart';
import '../../../../generated/l10n/app_localizations.dart';
import '../../domain/models.dart';
import '../../domain/process_timeline.dart';
import '../../domain/task_plan.dart';
import '../../domain/task_plan_links.dart';
import '../../state/provider.dart';
import 'ai_duration.dart';
import 'error_text.dart';
import 'process_event_view.dart';
import 'queue_reorder.dart';
import 'response_model_details.dart';
import 'task_plan_card.dart';

/// 两个工作区标签共用卡片和操作，只构建当前标签的数据。
class WorkspaceTasks extends StatelessWidget {
  const WorkspaceTasks({
    super.key,
    this.plansOnly = false,
    this.onJumpToMessage,
    this.onEditQueued,
    this.onOpenPlan,
    this.focusPlanId,
    required this.assistant,
    required this.theme,
  });

  final bool plansOnly;
  final ValueChanged<String>? onJumpToMessage;
  final ValueChanged<String>? onEditQueued;
  final ValueChanged<String>? onOpenPlan;
  final String? focusPlanId;
  final AiAssistantProvider assistant;
  final AppTheme theme;

  @override
  Widget build(BuildContext context) => _FlowPanel(
    onJumpToMessage: onJumpToMessage,
    onEditQueued: onEditQueued,
    onOpenPlan: onOpenPlan,
    focusPlanId: focusPlanId,
    key: ValueKey((assistant, plansOnly, focusPlanId)),
    plansOnly: plansOnly,
    theme: theme,
    assistant: assistant,
  );
}

class _FlowPanel extends StatefulWidget {
  const _FlowPanel({
    super.key,
    this.plansOnly = false,
    this.onJumpToMessage,
    this.onEditQueued,
    this.onOpenPlan,
    this.focusPlanId,
    required this.theme,
    required this.assistant,
  });

  final AppTheme theme;
  final bool plansOnly;
  final ValueChanged<String>? onJumpToMessage;
  final ValueChanged<String>? onEditQueued;
  final ValueChanged<String>? onOpenPlan;
  final String? focusPlanId;
  final AiAssistantProvider assistant;

  @override
  State<_FlowPanel> createState() => _FlowPanelState();
}

typedef _Row = ({
  AiAssistantProvider owner,
  AiMessage input,
  AiFlowSnapshot? flow,
  AiMessage reply,
  int status,
});

class _TaskViewState {
  String query = '';
  int filter = 0;
  final expanded = <String>{};
  // 缓存卡片实测高度，避免面板关闭重开或切标签后 SuperSliverList 误判总高度触发回弹跳动。
  final cardHeights = <String, double>{};
}

class _FlowPanelState extends State<_FlowPanel> with TickerProviderStateMixin {
  final _selection = CardSelection<String>();
  void _selectionChanged() => setState(() {});
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  final _expandAnimations = <String, AnimationController>{};
  Timer? _timer;
  late final _TaskViewState _view;
  String get _search => _view.query.trim().toLowerCase();
  int get _filter => _view.filter;
  Set<String> get _expanded => _view.expanded;

  bool get _zh => Localizations.localeOf(context).languageCode == 'zh';

  @override
  void initState() {
    super.initState();
    _selection.addListener(_selectionChanged);
    final bucket = PageStorage.maybeOf(context);
    final id = (WorkspaceTasks, widget.assistant, widget.plansOnly);
    _view =
        bucket?.readState(context, identifier: id) as _TaskViewState? ??
        _TaskViewState();
    bucket?.writeState(context, _view, identifier: id);
    if (widget.plansOnly && widget.focusPlanId != null) {
      _view.query = '';
      _view.filter = 0;
      _expanded.add(widget.focusPlanId!);
    }
    _searchController.text = _view.query;
    widget.assistant.addListener(_refreshSoon);
  }

  // 合并流式增量；常驻侧栏空闲时不轮询历史。
  void _refreshSoon() {
    _timer ??= Timer(const Duration(milliseconds: 150), () {
      _timer = null;
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    widget.assistant.removeListener(_refreshSoon);
    _timer?.cancel();
    for (final controller in _expandAnimations.values) {
      controller.dispose();
    }
    _expandAnimations.clear();
    _selection.dispose();
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _toggleLazyRecord(String id) {
    final existing = _expandAnimations[id];
    if (MediaQuery.disableAnimationsOf(context)) {
      if (existing != null) {
        _expandAnimations.remove(id);
        existing.dispose();
      }
      setState(() {
        if (!_expanded.remove(id)) _expanded.add(id);
      });
      return;
    }
    final currentlyExpanded = _expanded.contains(id);
    if (existing != null) {
      final targetForward = existing.status != AnimationStatus.forward &&
          existing.status != AnimationStatus.completed;
      if (targetForward) {
        _expanded.add(id);
        existing.forward();
      } else {
        existing.reverse();
      }
      setState(() {});
      return;
    }
    final controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
      value: currentlyExpanded ? 1.0 : 0.0,
    );
    _expandAnimations[id] = controller;
    controller.addStatusListener((status) {
      if (status != AnimationStatus.completed &&
          status != AnimationStatus.dismissed) {
        return;
      }
      if (!identical(_expandAnimations[id], controller)) return;
      _expandAnimations.remove(id);
      if (status == AnimationStatus.dismissed) _expanded.remove(id);
      controller.dispose();
      if (mounted) setState(() {});
    });
    if (currentlyExpanded) {
      controller.reverse();
    } else {
      _expanded.add(id);
      controller.forward();
    }
    setState(() {});
  }

  String? _editedPlan;
  String? get _focus => _editedPlan ?? widget.focusPlanId;

  void _keepPlanVisible(String id) {
    setState(() {
      final group = widget.assistant.taskPlan.groups
          .where((g) => g.groupId == id)
          .firstOrNull;
      if (group != null && _filter != _planStatus(group)) _view.filter = 0;
      _editedPlan = id;
    });
  }

  int _planStatus(TaskPlan g) {
    final states = g.tasks.map((t) => t.status).toSet();
    return states.contains('running')
        ? 1
        : g.finished
        ? (states.contains('cancelled') ? 6 : 4)
        : states.contains('paused')
        ? 3
        : states.contains('interrupted')
        ? 10
        : states.contains('failed')
        ? 5
        : states.contains('blocked')
        ? 7
        : 2;
  }

  int _linkRevision = -1;
  late TaskPlanLinks _links;
  TaskPlanLinks get links {
    final owner = widget.assistant;
    if (_linkRevision != owner.persistenceRevision) {
      _links = TaskPlanLinks(owner.messages, owner.taskPlan);
      _linkRevision = owner.persistenceRevision;
    }
    return _links;
  }

  int _historyRevision = -1;
  List<_Row> _history = const [];

  _RecordIndex _index = _RecordIndex(const []);

  List<_Row> _rows(AiAssistantProvider owner) {
    final live = owner.taskFlows;
    final queue = owner.queuedTasks.toList();
    if (_historyRevision != owner.persistenceRevision) {
      _index = _RecordIndex(owner.messages);
      final excluded = {
        for (final f in live) _index.root(f.input.id),
        for (final q in queue) q.id,
      };
      _history = [
        for (final (input, reply) in _index.history(excluded))
          if (!owner.taskRecordHidden(input.id) &&
              !_index.guides(input.id).any((g) => owner.taskRecordHidden(g.id)))
            (
              owner: owner,
              input: input,
              reply: reply,
              flow: null,
              status: reply.interrupted ? 10 : switch (reply.status) {
                AiResponseStatus.failed => 5,
                AiResponseStatus.stopped => 6,
                _ => 4,
              },
            ),
      ]..sort((a, b) => _recordTime(b).compareTo(_recordTime(a)));
      _historyRevision = owner.persistenceRevision;
    }
    final rows = <_Row>[
      for (final f in live)
        (
          owner: owner,
          input: _index.inputs[_index.root(f.input.id)] ?? f.input,
          flow: f,
          reply: f.reply,
          status: f.paused
              ? 3
              : f.waiting || f.parked
              ? 2
              : 1,
        ),
      for (final q in queue)
        (owner: owner, input: q, flow: null, reply: q, status: 8),
    ];
    return rows..addAll(_history);
  }

  DateTime _recordTime(_Row row) =>
      row.reply.finishedAt ??
      row.reply.createdAt?.add(row.reply.elapsed ?? Duration.zero) ??
      row.input.createdAt ??
      DateTime.fromMillisecondsSinceEpoch(0);

  bool _isHistoryStatus(int status) => const {4, 5, 6, 10}.contains(status);

  Color _statusDotColor(int status, AppTheme theme, BuildContext context) {
    return switch (status) {
      1 => MaterialPalette.terminalIndicatorGreen,
      2 || 3 || 8 || 10 => theme.warningColor,
      5 || 7 => Theme.of(context).colorScheme.error,
      4 => theme.basePrimary,
      _ => theme.textColorTertiary,
    };
  }

  @override
  Widget build(BuildContext context) {
    final zh = _zh;
    final theme = widget.theme;
    final labels = zh
        ? ['全部', '运行中', '等待中', '已暂停', '已完成', '失败', '已停止', '受阻', '排队中', '历史任务', '运行中断']
        : [
            'All',
            'Running',
            'Waiting',
            'Paused',
            'Completed',
            'Failed',
            'Stopped',
            'Blocked',
            'Queued',
            'History',
            'Run interrupted',
          ];

    if (widget.plansOnly) labels[6] = zh ? '已取消' : 'Cancelled';
    // 搜索先限定统计范围，状态筛选只影响展示的卡片。
    final query = _search;
    bool matches(String text) => text.toLowerCase().contains(query);
    final allRows = widget.plansOnly ? const <_Row>[] : _rows(widget.assistant);
    final list = query.isNotEmpty && !widget.plansOnly
        ? allRows
              .where(
                (row) =>
                    matches(row.input.content) ||
                    _index.guides(row.input.id).any((g) => matches(g.content)),
              )
              .toList()
        : allRows;
    final groups = <({TaskPlan plan, int status})>[];
    if (widget.plansOnly) {
      for (final g in widget.assistant.taskPlan.groups) {
        if (query.isNotEmpty &&
            !matches(g.groupTitle) &&
            !g.tasks.any((t) => matches(t.title))) {
          continue;
        }
        final status = _planStatus(g);
        groups.add((plan: g, status: status));
      }
    }
    final counts = List.filled(labels.length, 0);
    counts[0] = list.length + groups.length;
    for (final g in groups) {
      counts[g.status]++;
    }
    for (final row in list) {
      counts[row.status]++;
      if (_isHistoryStatus(row.status)) counts[9]++;
    }

    final filter = counts[_filter] == 0 ? 0 : _filter;
    final matchingGroups = groups.where(
      (r) => filter == 0 || filter == r.status,
    );
    // Each group shares the plan revision; its own last edit is in its log.
    final version = RegExp(r'^v(\d+) ');
    final ranked =
        [
          for (final (index, row) in matchingGroups.indexed)
            (
              row: row,
              index: index,
              revision:
                  int.tryParse(
                    version
                            .firstMatch(row.plan.history.lastOrNull ?? '')
                            ?.group(1) ??
                        '',
                  ) ??
                  0,
            ),
        ]..sort((a, b) {
          if ((a.row.status == 1) != (b.row.status == 1)) {
            return a.row.status == 1 ? -1 : 1;
          }
          final recent = b.revision.compareTo(a.revision);
          return recent != 0 ? recent : a.index.compareTo(b.index);
        });
    final plans = [for (final item in ranked) item.row];
    // Use the lazy list's center sliver to open even an off-screen plan.

    final visible = filter == 0
        ? list
        : list
              .where(
                (r) =>
                    r.status == filter ||
                    (filter == 9 && _isHistoryStatus(r.status)),
              )
              .toList();

    bool selectable(_Row row) => row.flow == null && row.status != 8;
    _selection.sync(
      widget.plansOnly
          ? plans.map((g) => g.plan.groupId)
          : visible.where(selectable).map((r) => r.input.id),
      allIds: widget.plansOnly
          ? widget.assistant.taskPlan.groups.map((g) => g.groupId)
          : allRows.where(selectable).map((r) => r.input.id),
    );
    final filterOrder = [
      0,
      for (final i in const [1, 8, 2, 3, 9, 10, 7, 4, 5, 6])
        if (counts[i] > 0) i,
    ];

    final cardColor = theme.adaptiveColor(
      dark: theme.secondary,
      light: theme.popupSurfaceColor,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final searchField = CardSelectionTarget<String>(
                selection: _selection,
                child: SettingSearchField(
                  theme: theme,
                  controller: _searchController,
                  backgroundColor: cardColor,
                  hintText: widget.plansOnly
                      ? (zh ? '搜索计划' : 'Search plans')
                      : (zh ? '搜索任务' : 'Search tasks'),
                  onChanged: (v) => setState(() {
                    _editedPlan = null;
                    _view.query = v;
                  }),
                  onClear: () => setState(() {
                    _searchController.clear();
                    _view.query = '';
                  }),
                ),
              );
              if (!_selection.active) return searchField;
              final bar = CardSelectionBar<String>(
                selection: _selection,
                theme: theme,
                inline: true,
                buttonBackgroundColor: cardColor,
                onDelete: _selection.selected.isEmpty
                    ? null
                    : () {
                        final ids = _selection.selected;
                        if (widget.plansOnly) {
                          _deletePlans([
                            for (final g in widget.assistant.taskPlan.groups)
                              if (ids.contains(g.groupId)) g,
                          ]);
                        } else {
                          _deleteRecords([
                            for (final r in allRows)
                              if (selectable(r) && ids.contains(r.input.id)) r,
                          ]);
                        }
                      },
              );
              if (constraints.maxWidth < 500) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    searchField,
                    const SizedBox(height: 6),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: bar,
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: searchField),
                  const SizedBox(width: 8),
                  bar,
                ],
              );
            },
          ),
        ),
        if (filterOrder.length > 1 || query.isNotEmpty) ...[
          CardSelectionTarget<String>(
            selection: _selection,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: filterOrder.map((i) {
                final selected = filter == i;
                return _TaskFilterPill(
                  inkKey: ValueKey('task-filter-$i'),
                  theme: theme,
                  cardColor: cardColor,
                  selected: selected,
                  label: '${labels[i]} ${counts[i]}',
                  onTap: () => setState(() {
                    _editedPlan = null;
                    _view.filter = i;
                  }),
                );
              }).toList(),
            ),
          ),
          ),
          const SizedBox(height: 8),
        ],
        Expanded(
          child: visible.isEmpty && plans.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Symbols.assignment_rounded,
                        size: 30,
                        color: theme.textColorTertiary,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        query.isNotEmpty
                            ? (zh ? '无匹配结果' : 'No matching results')
                            : widget.plansOnly
                            ? (zh ? '暂无计划' : 'No plans')
                            : (zh ? '暂无任务' : 'No tasks'),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: theme.textColorTertiary,
                        ),
                      ),
                    ],
                  ),
                )
              : widget.plansOnly &&
                    _focus != null &&
                    plans.any((p) => p.plan.groupId == _focus)
              ? _focusedPlans(context, theme, zh, labels, plans)
              : !widget.plansOnly
              ? _records(theme, zh, labels, visible)
              : _cardList(
                  itemCount: plans.length,
                  idOf: (i) => plans[i].plan.groupId,
                  itemBuilder: (context, position) => _buildPlanCard(
                    context,
                    theme,
                    zh,
                    labels,
                    plans[position],
                  ),
                ),
        ),
      ],
    );
  }

  double _estimateCardExtent(int? index, String Function(int) idOf, int count) {
    // SuperSliverList 仅在 index == null 返回 <= 0 时才按项查询预估高度。
    if (index == null) return 0;
    if (index < 0 || index >= count) return 59;
    final id = idOf(index);
    return _view.cardHeights[id] ?? (_expanded.contains(id) ? 400 : 59);
  }

  Widget _cardList({
    required int itemCount,
    required String Function(int) idOf,
    required IndexedWidgetBuilder itemBuilder,
  }) => AppScrollbar(
    controller: _scrollController,
    interactive: true,
    child: CustomScrollView(
      key: PageStorageKey(('task-list', widget.plansOnly)),
      controller: _scrollController,
      primary: false,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
          sliver: SuperSliverList.builder(
            extentEstimation: (index, _) =>
                _estimateCardExtent(index, idOf, itemCount),
            itemCount: itemCount,
            itemBuilder: itemBuilder,
          ),
        ),
      ],
    ),
  );

  Widget _records(
    AppTheme theme,
    bool zh,
    List<String> labels,
    List<_Row> rows,
  ) {
    final owner = widget.assistant;
    final pending = owner.pendingGuidance;
    final positions = {for (final (i, m) in pending.indexed) m.id: i + 1};
    final start = rows.indexWhere((r) => r.status == 8);
    final queued = start < 0
        ? <_Row>[]
        : rows.skip(start).takeWhile((r) => r.status == 8).toList();
    final ids = [for (final row in queued) row.input.id];
    final movable = ids
        .where(
          (id) => positions.containsKey(id) && id != owner.pendingTurnSteerId,
        )
        .toSet();
    Widget card(BuildContext context, int index) {
      final row = rows[index];
      final id = row.input.id;
      return _buildFlowCard(
        context,
        theme,
        zh,
        labels,
        row,
        position: row.status == 8 ? positions[id] : null,
        dragIndex: row.status == 8 && movable.length > 1 && movable.contains(id)
            ? index - start
            : null,
      );
    }

    final hasQueue = movable.length >= 2;
    final end = hasQueue ? start + queued.length : 0;
    final slivers = <Widget>[
      if (hasQueue) ...[
        ..._recordRangeSlivers(theme, zh, labels, rows, 0, start, card),
        SliverReorderableList(
          // 更换队列或搜索结果时结束旧拖动，避免旧下标指向新任务。
          key: ValueKey((
            Object.hashAll(ids),
            owner.pendingTurnSteerId,
          )),
          itemCount: queued.length,
          proxyDecorator: queueDragProxyFor(theme),
          itemBuilder: (context, i) => card(context, start + i),
          onReorderItem: (from, to) {
            if (from == to || !movable.contains(ids[to])) return;
            owner.reorderPendingGuidance(ids[from], ids[to]);
            // 不等流式消息的 150ms 节流刷新，避免松手时卡片跳回原位。
            setState(() {});
          },
        ),
        ..._recordRangeSlivers(
          theme,
          zh,
          labels,
          rows,
          end,
          rows.length,
          card,
        ),
      ] else
        ..._recordRangeSlivers(
          theme,
          zh,
          labels,
          rows,
          0,
          rows.length,
          card,
        ),
    ];
    return AppScrollbar(
      controller: _scrollController,
      interactive: true,
      child: CustomScrollView(
        key: const PageStorageKey(('task-list', false)),
        controller: _scrollController,
        primary: false,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
            sliver: SliverMainAxisGroup(slivers: slivers),
          ),
        ],
      ),
    );
  }

  static const _lazyDetailThreshold = 16;

  ({
    List<(AiMessage, AiProcessEntry)> entries,
    AiMessage? snapshot,
    Duration? interruptedAt,
  })
  _flowEventData(_Row r) {
    final segments = _index.segments(r.input.id, r.reply).map(r.owner.chatSegment).toList();
    final snapshot = segments.reversed
        .where(
          (s) =>
              s.model != null ||
              s.reasoningEffort != null ||
              s.processingSpeed != null,
        )
        .firstOrNull;
    final entries = [
      for (final segment in segments)
        for (final entry in visibleAiProcessTimeline(segment.processEvents))
          (segment, entry),
    ];
    final elapsed = _index.total(r.reply);
    return (
      entries: entries,
      snapshot: snapshot,
      interruptedAt: r.reply.interrupted ? elapsed : null,
    );
  }

  bool _isLazyExpandedRecord(_Row r) =>
      r.status != 8 && _flowEventData(r).entries.length > _lazyDetailThreshold;

  List<Widget> _recordRangeSlivers(
    AppTheme theme,
    bool zh,
    List<String> labels,
    List<_Row> rows,
    int from,
    int to,
    IndexedWidgetBuilder card,
  ) {
    final result = <Widget>[];
    var runStart = from;
    void flush(int runEnd) {
      final count = runEnd - runStart;
      if (count <= 0) return;
      final base = runStart;
      result.add(
        SuperSliverList.builder(
          extentEstimation: (index, _) =>
              _estimateCardExtent(index, (i) => rows[base + i].input.id, count),
          itemCount: count,
          itemBuilder: (context, i) => card(context, base + i),
        ),
      );
    }

    for (var i = from; i < to; i++) {
      final row = rows[i];
      if (!_isLazyExpandedRecord(row)) continue;
      flush(i);
      result.add(_lazyExpandedRecordSliver(theme, zh, labels, row));
      runStart = i + 1;
    }
    flush(to);
    return result;
  }

  Widget _focusedPlans(
    BuildContext context,
    AppTheme theme,
    bool zh,
    List<String> labels,
    List<({TaskPlan plan, int status})> plans,
  ) {
    final start = plans.indexWhere((p) => p.plan.groupId == _focus);
    final center = ValueKey(('plan-center', _focus));
    Widget card(int index) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: _buildPlanCard(context, theme, zh, labels, plans[index]),
    );
    return AppScrollbar(
      controller: _scrollController,
      interactive: true,
      child: CustomScrollView(
        controller: _scrollController,
        primary: false,
        key: PageStorageKey(('linked-plan', _focus)),
        center: center,
        slivers: [
          SuperSliverList.builder(
            extentEstimation: (index, _) => _estimateCardExtent(
              index,
              (i) => plans[start - i - 1].plan.groupId,
              start,
            ),
            itemCount: start,
            itemBuilder: (_, i) => card(start - i - 1),
          ),
          SuperSliverList.builder(
            key: center,
            extentEstimation: (index, _) => _estimateCardExtent(
              index,
              (i) => plans[start + i].plan.groupId,
              plans.length - start,
            ),
            itemCount: plans.length - start,
            itemBuilder: (_, i) => card(start + i),
          ),
        ],
      ),
    );
  }

  Widget _buildPlanCard(
    BuildContext context,
    AppTheme theme,
    bool zh,
    List<String> labels,
    ({TaskPlan plan, int status}) item,
  ) {
    final plan = item.plan;
    final status = item.status;
    final id = plan.groupId;
    final target =
        plan.tasks.where((t) => t.status == 'running').firstOrNull ??
        plan.blocker ??
        plan.nextReady ??
        plan.tasks.where((t) => t.status == 'paused').firstOrNull ??
        plan.tasks.where((t) => t.status == 'cancelled').firstOrNull;
    final cancel = zh ? '取消计划' : 'Cancel plan';
    return _taskCard(
      key: ValueKey('flow-plan-$id'),
      id: id,
      status: status,
      title: plan.groupTitle.isEmpty
          ? (zh ? '任务计划' : 'Task plan')
          : plan.groupTitle,
      subtitle: '${labels[status]} · ${plan.progress}',
      menu: _flowMenu(plan: plan),
      actions: [
        if (target != null)
          taskStepAction(theme, zh, target, (op) {
            final error = applyPlanEdit(widget.assistant, plan, op, zh);
            if (error != null) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(error)));
            } else {
              if (target.status == 'cancelled') {
                _keepPlanVisible(id);
              } else {
                setState(() {});
              }
            }
          }, key: ValueKey('plan-step-$id')),
        if (!plan.finished)
          taskActionButton(
            theme,
            cancel,
            Symbols.cancel_rounded,
            () => _runFlowAction('cancel', cancel, plan: plan),
            key: ValueKey('plan-cancel-$id'),
          ),
        if (_planTarget(id) case final reply?)
          _jumpButton('plan-jump-$id', reply),
      ],
      details: () => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TaskSegments(theme: theme, plan: plan),
          const SizedBox(height: 8),
          TaskPlanDetails(
            key: ValueKey(('details', id)),
            theme: theme,
            assistant: widget.assistant,
            plan: plan,
            onStatusChanged: () => _keepPlanVisible(id),
          ),
        ],
      ),
    );
  }

  int _targetRevision = -1;
  final _targets = <String, String>{};

  String? _planTarget(String id) {
    final owner = widget.assistant;
    if (widget.onJumpToMessage == null) return null;
    if (_targetRevision != owner.persistenceRevision) {
      _targets.clear();
      // Use visible segments so folded tool-only replies resolve to their host.
      for (final message in owner.displaySegments) {
        if (message.role != 'assistant') continue;
        for (final step in message.processingSteps) {
          if (step.name != 'manage_tasks' || !step.succeeded) continue;
          try {
            if (jsonDecode(step.output) case {
              'groupId': final String group,
              'revision': int _,
            }) {
              _targets[group] = message.id;
            }
          } on FormatException {
            // Legacy or truncated tool results have no reliable destination.
          }
        }
      }
      _targetRevision = owner.persistenceRevision;
    }
    return _targets[id];
  }

  Widget _jumpButton(String key, String target, {bool compact = false}) =>
      taskActionButton(
        widget.theme,
        _zh ? '定位到聊天消息' : 'Show in chat',
        Symbols.north_east_rounded,
        () => widget.onJumpToMessage?.call(target),
        key: ValueKey(key),
        compact: compact,
      );

  Widget _buildCardHeader({
    required BuildContext context,
    required AppTheme theme,
    required String id,
    required int status,
    required String title,
    required String subtitle,
    required List<Widget> actions,
    required bool expanded,
    required Color cardColor,
    required BorderRadius borderRadius,
    int? dragIndex,
    Animation<double>? chevronAnimation,
    VoidCallback? onToggle,
  }) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
    const curve = Curves.easeInOutCubic;
    final chevron = Icon(
      Symbols.chevron_right_rounded,
      size: 18,
      color: theme.textColorSecondary,
    );
    return MenuItemSurface(
      theme: theme,
      backgroundColor: Colors.transparent,
      surfaceColor: cardColor,
      hoverColor: theme.interactionHoverColor(cardColor),
      borderRadius: borderRadius,
      onPressed: onToggle ??
          () {
            final row = widget.plansOnly
                ? null
                : _rows(widget.assistant)
                    .where((r) => r.input.id == id)
                    .firstOrNull;
            if (row != null &&
                row.status != 8 &&
                _flowEventData(row).entries.length > _lazyDetailThreshold) {
              _toggleLazyRecord(id);
              return;
            }
            setState(() {
              if (!_expanded.remove(id)) _expanded.add(id);
            });
          },
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 8,
        ),
        child: Row(
          children: [
            if (dragIndex != null)
              QueueDragHandle(
                key: ValueKey('record-drag-$id'),
                index: dragIndex,
                theme: theme,
              ),
            if (chevronAnimation != null)
              AnimatedBuilder(
                animation: chevronAnimation,
                builder: (context, child) => Transform.rotate(
                  angle:
                      Curves.easeInOutCubic.transform(chevronAnimation.value) *
                      0.25 *
                      math.pi *
                      2,
                  child: child,
                ),
                child: chevron,
              )
            else
              AnimatedRotation(
                turns: expanded ? .25 : 0,
                duration: duration,
                curve: curve,
                child: chevron,
              ),
            const SizedBox(width: 6),
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _statusDotColor(status, theme, context),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                      color: theme.textColorPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: theme.textColorTertiary,
                    ),
                  ),
                ],
              ),
            ),
            ...actions,
          ],
        ),
      ),
    );
  }

  Widget _taskCard({
    required Key key,
    required String id,
    required int status,
    required String title,
    required String subtitle,
    required List<RightClickMenuItem> menu,
    required List<Widget> actions,
    bool selectable = true,
    int? dragIndex,
    required Widget Function() details,
  }) {
    final theme = widget.theme;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
    const curve = Curves.easeInOutCubic;
    final expanded = _expanded.contains(id);
    final cardColor = theme.adaptiveColor(
      dark: theme.secondary,
      light: theme.popupSurfaceColor,
    );
    return KeyedSubtree(
      key: key,
      child: _CardExtentRecorder(
        id: id,
        heights: _view.cardHeights,
        child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: SelectableCard<String>(
          selection: _selection,
          id: id,
          enabled: selectable,
          theme: theme,
          menu: menu,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: AppCornerRadius.settingsPanel,
            ),
            // 隔离滚动卡片内部的墨水层，并复用 MenuItemSurface 提供与侧栏一致的平滑悬停过渡。
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildCardHeader(
                    context: context,
                    theme: theme,
                    id: id,
                    status: status,
                    title: title,
                    subtitle: subtitle,
                    actions: actions,
                    expanded: expanded,
                    cardColor: cardColor,
                    borderRadius: AppCornerRadius.settingsPanel,
                    dragIndex: dragIndex,
                  ),
              TweenAnimationBuilder<double>(
                tween: Tween(end: expanded ? 1.0 : 0.0),
                duration: duration,
                curve: curve,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Builder(builder: (_) => details()),
                ),
                builder: (_, progress, child) {
                  if (progress == 0) return const SizedBox.shrink();
                  return ClipRect(
                    child: Align(
                      alignment: Alignment.topCenter,
                      heightFactor: progress,
                      child: IgnorePointer(ignoring: !expanded, child: child),
                    ),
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
    );
  }

  Widget _lazyExpandedRecordSliver(
    AppTheme theme,
    bool zh,
    List<String> labels,
    _Row r,
  ) {
    final id = r.input.id;
    final m = r.reply;
    final flow = r.flow;
    final guides = _index.guides(id);
    final linked = links.plansFor(id);
    final elapsed = _index.total(m);
    final data = _flowEventData(r);
    final entries = data.entries;
    final snapshot = data.snapshot;
    final interruptedAt = data.interruptedAt;
    final selected = _selection.selected.contains(id);
    final cardColor = theme.adaptiveColor(
      dark: theme.secondary,
      light: theme.popupSurfaceColor,
    );
    final expanded = _expanded.contains(id);
    final controller = _expandAnimations[id];
    final showBody = expanded || controller != null;
    final bodyGroup = showBody
        ? SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: Builder(
                  builder: (context) => Material(
                    type: MaterialType.transparency,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        12,
                        10,
                        12,
                        entries.isNotEmpty ? 8 : 0,
                      ),
                      child: _buildFlowMeta(
                        context,
                        theme,
                        zh,
                        labels,
                        id,
                        guides,
                        linked,
                        snapshot,
                        entries.isNotEmpty,
                        interruptedAt != null,
                        m.requestError != null,
                      ),
                    ),
                  ),
                ),
              ),
              // 长任务卡片展开后按行懒构建，避免一次性创建数百条 AiProcessEventView。
              SuperSliverList.builder(
                extentEstimation: (index, _) {
                  if (index == null) return 0;
                  if (index < 0 || index >= entries.length) return 28;
                  final key = '$id::${entries[index].$2.id}';
                  return _view.cardHeights[key] ?? 28;
                },
                itemCount: entries.length,
                itemBuilder: (context, index) {
                  final (segment, e) = entries[index];
                  return _CardExtentRecorder(
                    id: '$id::${e.id}',
                    heights: _view.cardHeights,
                    child: Material(
                      type: MaterialType.transparency,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: _buildFlowEventRow(theme, r, m, segment, e),
                      ),
                    ),
                  );
                },
              ),
              SliverToBoxAdapter(
                child: Builder(
                  builder: (context) => Material(
                    type: MaterialType.transparency,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: _buildFlowFooter(
                        context,
                        theme,
                        m,
                        interruptedAt,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          )
        : null;
    final headerSliver = SliverToBoxAdapter(
      key: ValueKey(('record-sliver-head', id)),
      child: Builder(
        builder: (context) => SelectableCard<String>(
          selection: _selection,
          id: id,
          enabled: flow == null && r.status != 8,
          theme: theme,
          menu: _flowMenu(row: r),
          showBorder: false,
          child: Material(
            type: MaterialType.transparency,
            child: _buildCardHeader(
              context: context,
              theme: theme,
              id: id,
              status: r.status,
              title: r.input.content.isEmpty
                  ? (zh ? '附件任务' : 'Attachment')
                  : r.input.content,
              subtitle: _flowSubtitle(
                context,
                zh,
                labels,
                r,
                elapsed,
                guides.length,
                linked.length,
                null,
              ),
              actions: _flowActions(theme, zh, r, null),
              expanded: expanded,
              cardColor: cardColor,
              borderRadius: AppCornerRadius.settingsPanel,
              chevronAnimation: controller,
              onToggle: () => _toggleLazyRecord(id),
            ),
          ),
        ),
      ),
    );
    return SliverPadding(
      key: ValueKey(('record-sliver', id)),
      padding: const EdgeInsets.only(bottom: 6),
      sliver: DecoratedSliver(
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: AppCornerRadius.settingsPanel,
          border: selected ? Border.all(color: theme.basePrimary) : null,
        ),
        sliver: SliverMainAxisGroup(
          slivers: [
            headerSliver,
            if (bodyGroup == null)
              const SliverToBoxAdapter(child: SizedBox.shrink())
            else if (controller == null)
              bodyGroup
            else
              AnimatedBuilder(
                animation: controller,
                builder: (context, child) {
                  final progress = Curves.easeInOutCubic.transform(
                    controller.value,
                  );
                  return _SliverExpandClip(
                    progress: progress,
                    sliver: child!,
                  );
                },
                child: bodyGroup,
              ),
          ],
        ),
      ),
    );
  }

  String _flowSubtitle(
    BuildContext context,
    bool zh,
    List<String> labels,
    _Row r,
    Duration? elapsed,
    int guideCount,
    int linkedCount,
    int? position,
  ) => [
    r.flow?.stopping == true ? (zh ? '正在停止' : 'Stopping') : labels[r.status],
    if (position != null) zh ? '第 $position 位' : '#$position',
    if (elapsed != null) aiDuration(context, elapsed, live: r.status == 1),
    if (guideCount > 0)
      zh
          ? '引导 $guideCount 次'
          : '$guideCount ${guideCount == 1 ? "guide" : "guides"}',
    if (linkedCount > 0)
      zh
          ? '计划 $linkedCount 个'
          : '$linkedCount ${linkedCount == 1 ? "plan" : "plans"}',
  ].join(' · ');

  List<Widget> _flowActions(
    AppTheme theme,
    bool zh,
    _Row r,
    int? position,
  ) {
    final flow = r.flow;
    final m = r.reply;
    final id = r.input.id;
    late final l10n = AppLocalizations.of(context);
    late final removable = r.owner.canRemovePendingGuidance(id);
    return [
      if (flow == null && r.status == 8) ...[
        if (r.input.toolName != 'agent_message')
          taskActionButton(
            theme,
            l10n.aiIndependentTurn,
            Symbols.bolt_rounded,
            r.owner.canGuideNow ? () => r.owner.promoteIndependent(id) : null,
            key: ValueKey('queued-insert-$id'),
          ),
        taskActionButton(
          theme,
          l10n.aiGuideTask,
          Symbols.near_me_rounded,
          r.owner.canGuideNow
              ? () => unawaited(r.owner.steerPendingMessage(id))
              : null,
          key: ValueKey('queued-guide-$id'),
        ),
        taskActionButton(
          theme,
          l10n.aiEditQueuedMessage,
          Symbols.edit_rounded,
          r.owner.canGuideNow && removable && widget.onEditQueued != null
              ? () => widget.onEditQueued!(id)
              : null,
          key: ValueKey('queued-edit-$id'),
        ),
        taskActionButton(
          theme,
          zh ? '取消排队' : 'Cancel queued task',
          Symbols.close_rounded,
          removable ? () => r.owner.removePendingGuidance(id) : null,
          key: ValueKey('queued-remove-$id'),
        ),
      ],
      if (flow != null) ...[
        taskActionButton(
          theme,
          flow.paused
              ? (zh ? '继续调度' : 'Resume')
              : (zh
                    ? '在安全边界暂停调度，已启动的命令继续运行'
                    : 'Pause at next boundary; running commands continue'),
          flow.paused ? Symbols.play_arrow_rounded : Symbols.pause_rounded,
          flow.stopping
              ? null
              : () => setState(
                  () => r.owner.setFlowPaused(flow.input.id, !flow.paused),
                ),
          key: ValueKey('flow-pause-$id'),
        ),
        taskActionButton(
          theme,
          zh ? '仅停止此任务' : 'Stop this task only',
          Symbols.stop_rounded,
          flow.stopping
              ? null
              : () => setState(() => r.owner.stopFlow(flow.input.id)),
          key: ValueKey('flow-stop-$id'),
        ),
      ],
      if (widget.onJumpToMessage != null && r.status != 8)
        _jumpButton('record-jump-$id', m.id),
    ];
  }

  Widget _buildFlowMeta(
    BuildContext context,
    AppTheme theme,
    bool zh,
    List<String> labels,
    String id,
    List<AiMessage> guides,
    List<TaskPlan> linked,
    AiMessage? snapshot,
    bool hasEntries,
    bool hasInterrupted,
    bool hasError,
  ) {
    final fontSize = MediaQuery.textScalerOf(context).scale(12.5);
    final lineHeight = (fontSize * 1.6).clamp(22.0, double.infinity);
    Widget firstLine(Widget child) => SizedBox(
      height: lineHeight,
      child: Center(widthFactor: 1, child: child),
    );
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          color: theme.textColorTertiary,
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (guides.isNotEmpty) ...[
          heading(zh ? '引导记录' : 'Guidance history'),
          for (final g in guides)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: firstLine(
                      Icon(
                        Symbols.near_me_rounded,
                        size: 14,
                        color: theme.basePrimary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      g.content.isEmpty ? (zh ? '附件' : 'Attachment') : g.content,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: lineHeight / fontSize,
                        leadingDistribution: TextLeadingDistribution.even,
                        color: theme.textColorPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  firstLine(
                    Text(
                      formatAiElapsed(_index.offsets[g.id]!),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: theme.textColorTertiary,
                      ),
                    ),
                  ),
                  if (widget.onJumpToMessage != null) ...[
                    const SizedBox(width: 6),
                    firstLine(
                      _jumpButton('guide-jump-${g.id}', g.id, compact: true),
                    ),
                  ],
                ],
              ),
            ),
        ],
        if (linked.isNotEmpty) ...[
          heading(zh ? '关联计划' : 'Linked plans'),
          for (final plan in linked)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Icon(
                    Symbols.checklist_rounded,
                    size: 14,
                    color: theme.basePrimary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      plan.groupTitle.isEmpty
                          ? (zh ? '任务计划' : 'Task plan')
                          : plan.groupTitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: theme.textColorPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    "${_planStatus(plan) == 6 ? (zh ? '已取消' : 'Cancelled') : labels[_planStatus(plan)]} · ${plan.progress}",
                    style: TextStyle(
                      fontSize: 11.5,
                      color: theme.textColorTertiary,
                    ),
                  ),
                  if (widget.onOpenPlan != null) ...[
                    const SizedBox(width: 6),
                    taskActionButton(
                      theme,
                      zh ? '定位到任务计划' : 'Show in plans',
                      Symbols.north_east_rounded,
                      () => widget.onOpenPlan!(plan.groupId),
                      compact: true,
                      key: ValueKey('linked-$id-${plan.groupId}'),
                    ),
                  ],
                ],
              ),
            ),
        ],
        if (!hasEntries && snapshot == null && !hasError && !hasInterrupted)
          Text(
            zh ? '暂无执行记录' : 'No execution events',
            style: TextStyle(fontSize: 12, color: theme.textColorTertiary),
          ),
        if (hasEntries || snapshot != null || hasInterrupted)
          heading(zh ? '执行记录' : 'Execution history'),
        if (snapshot != null)
          ...responseModelDetails(
            AppLocalizations.of(context),
            theme,
            snapshot,
          ),
      ],
    );
  }

  Widget _buildFlowEventRow(
    AppTheme theme,
    _Row r,
    AiMessage m,
    AiMessage segment,
    AiProcessEntry e,
  ) => AiProcessEventView(
    key: ValueKey((segment.id, e.id)),
    event: e.event,
    operationEvents: e.events,
    reasoningEnd: e.reasoningEnd,
    liveElapsed:
        (r.status == 1 && segment.id == m.id) ||
            r.owner.organizingReply(segment.id)
        ? r.owner.liveProcessElapsed(segment, e.event)
        : null,
    isThinking:
        r.status == 1 &&
        segment.id == m.id &&
        segment.status == AiResponseStatus.thinking &&
        identical(e.event, segment.processEvents.lastOrNull),
    theme: theme,
    processSnapshot: r.owner.processSnapshot,
    onStopProcess: r.owner.stopProcess,
  );

  Widget _buildFlowFooter(
    BuildContext context,
    AppTheme theme,
    AiMessage m,
    Duration? interruptedAt,
  ) {
    if (interruptedAt == null && m.requestError == null) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (interruptedAt != null)
          AiProcessEventView(
            key: ValueKey('record-interrupted-${m.id}'),
            event: AiProcessEvent(
              type: AiProcessEventType.status,
              status: AiResponseStatus.stopped,
              elapsed: interruptedAt,
            ),
            theme: theme,
            interrupted: true,
          ),
        if (m.requestError case final error?)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: SelectableText(
              aiErrorText(AppLocalizations.of(context), error),
              style: TextStyle(
                fontSize: 12.5,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildFlowCard(
    BuildContext context,
    AppTheme theme,
    bool zh,
    List<String> labels,
    _Row r, {
    int? position,
    int? dragIndex,
  }) {
    final flow = r.flow;
    final m = r.reply;
    final id = r.input.id;
    final guides = _index.guides(id);
    final elapsed = _index.total(m);
    final linked = links.plansFor(id);
    return _taskCard(
      key: ValueKey(('record', id)),
      id: id,
      status: r.status,
      dragIndex: dragIndex,
      title: r.input.content.isEmpty
          ? (zh ? '附件任务' : 'Attachment')
          : r.input.content,
      subtitle: _flowSubtitle(
        context,
        zh,
        labels,
        r,
        elapsed,
        guides.length,
        linked.length,
        position,
      ),
      selectable: flow == null && r.status != 8,
      menu: _flowMenu(row: r),
      actions: _flowActions(theme, zh, r, position),
      details: () {
        final data = _flowEventData(r);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildFlowMeta(
              context,
              theme,
              zh,
              labels,
              id,
              guides,
              linked,
              data.snapshot,
              data.entries.isNotEmpty,
              data.interruptedAt != null,
              m.requestError != null,
            ),
            if (data.snapshot != null && data.entries.isNotEmpty)
              const SizedBox(height: 8),
            for (final (segment, e) in data.entries)
              _buildFlowEventRow(theme, r, m, segment, e),
            _buildFlowFooter(context, theme, m, data.interruptedAt),
          ],
        );
      },
    );
  }

  List<RightClickMenuItem> _flowMenu({_Row? row, TaskPlan? plan}) {
    final owner = widget.assistant;
    final zh = _zh;
    final input = row?.input;
    final queued = row?.status == 8;
    final live = row?.flow;
    final items = <String, String>{
      if (plan != null) ...{
        if (!plan.finished) 'cancel': zh ? '取消计划' : 'Cancel plan',
        'delete': zh ? '删除计划' : 'Delete plan',
      } else if (queued && input != null) ...{
        if (owner.canGuideNow && input.toolName != 'agent_message') ...{
          if (owner.isIndependentPending(input.id))
            'queue': zh ? '排队任务' : 'Queue task'
          else
            'insert': zh ? '插入任务' : 'Insert task',
          'guide': zh ? '引导任务' : 'Guide task',
        },
        if (owner.canRemovePendingGuidance(input.id))
          'remove': zh ? '取消排队' : 'Cancel queued task',
      } else ...{
        if (widget.onJumpToMessage != null)
          'jump': zh ? '定位到聊天消息' : 'Show in chat',
        if (live != null && !live.stopping) 'stop': zh ? '停止任务' : 'Stop task',
        if (live == null) ...{
          if (input?.toolName == null && owner.canSendMessage)
            'again': zh ? '作为新任务重试' : 'Retry as new task',
          'deleteRecord': _deleteRecordLabel,
        },
      },
    };
    final entries = items.entries.toList();
    return [
      for (final item in entries)
        RightClickMenuItem(
          label: item.value,
          icon: switch (item.key) {
            'jump' => Symbols.north_east_rounded,
            'again' => Symbols.refresh_rounded,
            'insert' => Symbols.bolt_rounded,
            'queue' => Symbols.playlist_add_rounded,
            'guide' => Symbols.near_me_rounded,
            'cancel' || 'remove' => Symbols.cancel_rounded,
            'stop' => Symbols.stop_rounded,
            _ => Symbols.delete_outline_rounded,
          },
          onTap: () =>
              _runFlowAction(item.key, item.value, row: row, plan: plan),
        ),
    ];
  }

  String get _deleteRecordLabel => _zh ? '删除任务' : 'Delete task';

  Future<void> _deleteRecords(List<_Row> rows) async {
    if (rows.isEmpty) return;
    final zh = _zh;
    final owner = widget.assistant;
    final ids = rows.map((r) => r.input.id).toSet();
    void error(String text) =>
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(text)));
    if (owner.busy) {
      error(
        zh
            ? '请等当前任务结束后再删除。'
            : 'Wait for the current task to finish before deleting.',
      );
      return;
    }
    final revision = owner.persistenceRevision;
    String normalizeTitle(String raw, String fallback) {
      final collapsed = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
      return collapsed.isEmpty ? fallback : collapsed;
    }

    final titles = [
      for (final row in rows)
        normalizeTitle(row.input.content, zh ? '附件任务' : 'Attachment'),
    ];
    final singleTitle = titles.first.length > 80
        ? '${titles.first.substring(0, 80)}…'
        : titles.first;
    final exclusiveIds = ids.expand(links.deletableFor).toSet();
    final linkedIds = {
      for (final id in ids)
        for (final p in links.plansFor(id))
          if (!p.tasks.any((t) => t.status == 'running')) p.groupId,
    };
    final hasRunningLinkedPlan = ids
        .expand(links.plansFor)
        .any((p) => p.tasks.any((t) => t.status == 'running'));
    final linkedPlans = owner.taskPlan.groups
        .where((p) => linkedIds.contains(p.groupId))
        .toList();
    final selected = Set<String>.of(linkedIds);
    final bodyStyle = TextStyle(
      fontSize: 13,
      height: 1.5,
      color: widget.theme.textColorSecondary,
    );
    final confirmed = await showAppConfirmation(
      context: context,
      theme: widget.theme,
      actionKey: 'delete-record',
      title: rows.length == 1
          ? _deleteRecordLabel
          : (zh ? '删除 ${rows.length} 项任务' : 'Delete ${rows.length} tasks'),
      description: rows.length == 1
          ? (zh ? '待删除的任务：$singleTitle' : 'Task to delete: $singleTitle')
          : (zh
                ? '待删除的 ${rows.length} 项任务：'
                : 'Tasks to delete (${rows.length}):'),
      confirmLabel: zh
          ? (rows.length > 1 ? '删除 ${rows.length} 项任务' : '删除任务')
          : (rows.length > 1 ? 'Delete ${rows.length} tasks' : 'Delete task'),
      destructive: true,
      extra: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (rows.length > 1) ...[
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 160),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final title in titles)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '• $title',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            color: widget.theme.textColorPrimary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          Text(
            zh
                ? '将永久删除所选任务的原始消息、引导消息、助手回复，以及关联的执行记录（含命令终端、文件审阅和审批记录）。如果当前会话有压缩摘要，整份摘要也会被清空。\n\n已执行的操作不会撤销，项目文件不会改变。'
                : 'This permanently deletes the original message, guidance, assistant replies, and execution records (including terminal output, file review diffs, and approval logs) for the selected tasks. The entire conversation summary, if any, will also be cleared.\n\nPast actions will not be undone. Project files will stay unchanged.',
            style: bodyStyle,
          ),
          if (linkedIds.isNotEmpty) ...[
            const SizedBox(height: 12),
            StatefulBuilder(
              builder: (context, update) {
                final deleteLinkedPlans = selected.length == linkedIds.length;
                final hasShared = !linkedIds.every(exclusiveIds.contains);
                final planNames = [
                  for (final plan in linkedPlans)
                    plan.groupTitle.trim().isEmpty
                        ? (zh ? '任务计划' : 'Task plan')
                        : plan.groupTitle.trim(),
                ].join(zh ? '、' : ', ');
                final detail = hasShared
                    ? (zh
                          ? '$planNames（部分与其他任务共享）'
                          : '$planNames (includes shared plans)')
                    : planNames;
                return MergeSemantics(
                  child: Row(
                    spacing: 8,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 4,
                          children: [
                            Text(
                              zh ? '同时删除关联计划' : 'Also delete linked plans',
                              style: AppDialogStyle.fieldTitleStyle(
                                widget.theme,
                              ),
                            ),
                            Text(
                              detail,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppDialogStyle.descriptionStyle(
                                widget.theme,
                              ),
                            ),
                          ],
                        ),
                      ),
                      CompactSettingSwitch(
                        controlKey: const ValueKey('delete-record-linked-plans'),
                        theme: widget.theme,
                        surface: AppDialogStyle.backgroundColor(widget.theme),
                        value: deleteLinkedPlans,
                        onChanged: (value) => update(() {
                          if (value) {
                            selected.addAll(linkedIds);
                          } else {
                            selected.clear();
                          }
                        }),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
          if (hasRunningLinkedPlan) ...[
            const SizedBox(height: 8),
            Text(
              zh
                  ? '运行中的关联计划将保留。'
                  : 'Running linked plans will be kept.',
              style: bodyStyle,
            ),
          ],
        ],
      ),
    );
    if (!mounted || !confirmed) return;
    if (owner.persistenceRevision != revision || owner.busy) {
      error(zh ? '会话已更新，请重新确认。' : 'Conversation changed. Please review again.');
      return;
    }
    try {
      owner.deleteTaskRecords(ids, planIds: selected);
      _selection.exit();
      setState(() => _expanded.removeAll(ids));
    } on FormatException catch (e) {
      error(zh ? '无法安全删除该任务，已保留原记录。' : e.message);
    }
  }

  Future<void> _deletePlans(List<TaskPlan> plans) async {
    if (plans.isEmpty) return;
    final zh = _zh;
    final totalSteps = plans.fold<int>(0, (sum, p) => sum + p.tasks.length);
    final titles = [
      for (final p in plans)
        p.groupTitle.trim().isEmpty
            ? (zh ? '任务计划' : 'Task plan')
            : p.groupTitle.trim().replaceAll(RegExp(r'\s+'), ' '),
    ];
    final confirmed = await showAppConfirmation(
      context: context,
      theme: widget.theme,
      actionKey: 'flow-delete',
      title: plans.length == 1
          ? (zh ? '删除计划' : 'Delete plan')
          : (zh ? '删除 ${plans.length} 个计划' : 'Delete ${plans.length} plans'),
      description: plans.length == 1
          ? _planDeletionDescription(plans.first)
          : (zh
                ? '待删除的 ${plans.length} 个计划：'
                : 'Plans to delete (${plans.length}):'),
      confirmLabel: plans.length == 1
          ? (zh ? '删除计划' : 'Delete plan')
          : (zh ? '删除 ${plans.length} 个计划' : 'Delete ${plans.length} plans'),
      destructive: true,
      extra: plans.length == 1
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 160),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final title in titles)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '• $title',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.4,
                                color: widget.theme.textColorPrimary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  zh
                      ? '将永久删除以上 ${plans.length} 个计划及其全部 $totalSteps 个步骤。正在执行的关联任务会停止，未开始的步骤将不再执行。\n\n聊天记录会保留。已执行的操作不会撤销，项目文件不会改变。'
                      : 'This permanently deletes these ${plans.length} plans and all $totalSteps steps. Running tasks linked to them will stop, and pending steps will not run.\n\nChat messages will be kept. Past actions will not be undone. Project files will stay unchanged.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: widget.theme.textColorSecondary,
                  ),
                ),
              ],
            ),
    );
    if (!mounted || !confirmed) return;
    try {
      widget.assistant.deletePlanGroups(plans);
      _expanded.removeAll(plans.map((p) => p.groupId));
      _selection.exit();
    } on FormatException {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            zh ? '计划已更新，请检查后重试。' : 'Plan changed. Review and try again.',
          ),
        ),
      );
    }
  }

  String _planDeletionDescription(TaskPlan plan) {
    final zh = _zh;
    final title = plan.groupTitle.trim().isEmpty
        ? (zh ? '任务计划' : 'Task plan')
        : plan.groupTitle.trim();
    final count = plan.tasks.length;
    return zh
        ? '待删除的计划：$title\n\n将永久删除该计划及其全部 $count 个步骤。正在执行的关联任务会停止，未开始的步骤将不再执行。\n\n聊天记录会保留。已执行的操作不会撤销，项目文件不会改变。'
        : 'Plan to delete: $title\n\nThis permanently deletes the plan and ${count == 1 ? 'its only step' : 'all $count steps'}. Running tasks linked to this plan will stop, and pending steps will not run.\n\nChat messages will be kept. Past actions will not be undone. Project files will stay unchanged.';
  }

  Future<void> _runFlowAction(
    String action,
    String label, {
    _Row? row,
    TaskPlan? plan,
  }) async {
    final zh = _zh;
    final owner = widget.assistant;
    final input = row?.input;
    final queued = row?.status == 8;
    if ({'delete', 'cancel', 'stop', 'again'}.contains(action)) {
      final confirmed = await showAppConfirmation(
        context: context,
        theme: widget.theme,
        actionKey: 'flow-$action',
        title: label,
        description: action == 'delete' && plan != null
            ? _planDeletionDescription(plan)
            : action == 'cancel'
            ? (zh
                  ? '将取消未完成的步骤，保留计划和执行记录，可稍后恢复。'
                  : 'Cancel unfinished steps and keep the plan and history. Steps can be restored later.')
            : action == 'again'
            ? (zh
                  ? '将重新发送原始请求，可能重复执行操作。'
                  : 'Resending may repeat previous actions.')
            : (zh
                  ? '将停止关联的执行，保留聊天记录。'
                  : 'Associated work will stop. Chat messages will be kept.'),
        confirmLabel: label,
        destructive: action != 'again',
      );
      if (!mounted || !confirmed) return;
    }
    if (plan != null) {
      try {
        if (action == 'delete') {
          owner.deletePlanGroup(plan);
        } else {
          owner.cancelPlanGroup(plan);
          _keepPlanVisible(plan.groupId);
        }
      } on FormatException {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              zh ? '计划已更新，请检查后重试。' : 'Plan changed. Review and try again.',
            ),
          ),
        );
      }
      return;
    }
    if (input == null || row == null) return;
    final id = input.id;
    if (queued && !owner.queuedTasks.any((m) => m.id == id)) return;
    switch (action) {
      case 'jump':
        widget.onJumpToMessage?.call(row.reply.id);
      case 'insert':
        owner.promoteIndependent(id);
      case 'queue':
        owner.queueIndependent(id);
      case 'guide':
        unawaited(owner.steerPendingMessage(id));
      case 'remove':
        owner.removePendingGuidance(id);
      case 'again':
        if (owner.canSendMessage) {
          unawaited(
            owner.sendMessage(input.content, attachments: input.attachments),
          );
        }
      case 'stop':
        if (!owner.taskFlows.any(
          (f) => f.input.id == row.flow?.input.id && f.reply.id == row.reply.id,
        )) {
          return;
        }
        owner.stopFlow(row.flow!.input.id);
      case 'deleteRecord':
        await _deleteRecords([row]);
    }
  }
}

// Join only actual execution segments, not plain reasoning/status events.
// The terminal segment may have no tools of its own after a task switch.
Iterable<(AiMessage, AiMessage)> taskHistory(
  List<AiMessage> messages,
  Set<String> excluded,
) => _RecordIndex(messages).history(excluded);

// Only task records fold guidance. Chat and scheduling keep their segment IDs.
class _RecordIndex {
  final inputs = <String, AiMessage>{};
  final _roots = <String, String>{};
  final _guides = <String, List<AiMessage>>{};
  final offsets = <String, Duration>{};
  final _segments = <String, List<AiMessage>>{};
  final executed = <String>{};
  String root(String id) => _roots[id] ?? id;
  List<AiMessage> guides(String id) => _guides[id] ?? const [];
  Duration? total(AiMessage reply) {
    final elapsed = reply.flowElapsed ?? reply.elapsed ??
        (reply.interrupted ? reply.processEvents.lastOrNull?.elapsed : null);
    return elapsed == null
        ? null
        : (offsets[reply.flowInputId] ?? Duration.zero) + elapsed;
  }

  Iterable<AiMessage> segments(String id, AiMessage latest) sync* {
    for (final m in _segments[id] ?? const <AiMessage>[]) {
      if (m.id != latest.id) yield m;
    }
    yield latest;
  }

  _RecordIndex(List<AiMessage> messages) {
    const control = {
      'control_task_flow',
      'list_tasks',
      'manage_tasks',
      'search_memory',
      'first_auto_name',
    };
    for (final m in messages) {
      if (m.role == 'user') {
        final parent = m.flowInputId;
        if (parent != null && inputs.containsKey(parent)) {
          final id = root(parent);
          _roots[m.id] = id;
          (_guides[id] ??= []).add(m);
          final previous = _segments[id]?.lastOrNull;
          offsets[m.id] = previous == null
              ? Duration.zero
              : total(previous) ?? Duration.zero;
        }
        inputs[m.id] = m;
        continue;
      }
      final inputId = m.flowInputId;
      if (inputId == null ||
          m.role != 'assistant' ||
          m.toolName != null ||
          m.isRoleplayOpening) {
        continue;
      }
      final id = root(inputId);
      (_segments[id] ??= []).add(m);
      if (!executed.contains(id) &&
          (m.interrupted || m.processingSteps.any((step) => !control.contains(step.name)) ||
              m.processEvents.any(
                (event) =>
                    event.type == AiProcessEventType.action &&
                    !control.contains(event.action?.name ?? event.toolName),
              ))) {
        executed.add(id);
      }
    }
  }
  Iterable<(AiMessage, AiMessage)> history(Set<String> excluded) sync* {
    final hidden = excluded.map(root).toSet();
    for (final id in executed) {
      if (hidden.contains(id)) continue;
      final input = inputs[id];
      final m = _segments[id]!.last;
      if (input == null ||
          m.nextReplyId != null ||
          (m.finishedAt == null && !m.interrupted) ||
          !const {
            AiResponseStatus.completed,
            AiResponseStatus.stopped,
            AiResponseStatus.failed,
          }.contains(m.status)) {
        continue;
      }
      yield (input, m);
    }
  }
}

class _TaskFilterPill extends StatefulWidget {
  const _TaskFilterPill({
    required this.inkKey,
    required this.theme,
    required this.cardColor,
    required this.selected,
    required this.label,
    required this.onTap,
  });

  final Key inkKey;
  final AppTheme theme;
  final Color cardColor;
  final bool selected;
  final String label;
  final VoidCallback onTap;

  @override
  State<_TaskFilterPill> createState() => _TaskFilterPillState();
}

class _TaskFilterPillState extends State<_TaskFilterPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final disabled = MediaQuery.disableAnimationsOf(context);
    final selectDuration = disabled
        ? Duration.zero
        : const Duration(milliseconds: 200);
    final hoverDuration = disabled
        ? Duration.zero
        : MenuItemSurface.animationDuration;
    final stateColors = widget.theme.buttonColorsForSurface(widget.cardColor);
    return Material(
      type: MaterialType.transparency,
      borderRadius: AppCornerRadius.full,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: widget.inkKey,
        mouseCursor: SystemMouseCursors.click,
        borderRadius: AppCornerRadius.full,
        hoverColor: Colors.transparent,
        highlightColor: stateColors.pressed.withValues(alpha: .38),
        splashColor: stateColors.pressed.withValues(alpha: .5),
        splashFactory: InkRipple.splashFactory,
        onHover: (value) {
          if (_hovered != value) setState(() => _hovered = value);
        },
        onTap: widget.onTap,
        // Animate selection & hover scalars, not palette colors: offstage tickers may be muted.
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: widget.selected ? 1.0 : 0.0),
          duration: selectDuration,
          curve: Curves.easeInOutCubic,
          builder: (context, selectProgress, child) =>
              TweenAnimationBuilder<double>(
                tween: Tween(end: _hovered && !widget.selected ? 1.0 : 0.0),
                duration: hoverDuration,
                curve: MenuItemSurface.animationCurve,
                builder: (context, hoverProgress, child) {
                  final idleColor = Color.lerp(
                    widget.cardColor,
                    widget.theme.interactionHoverColor(widget.cardColor),
                    hoverProgress,
                  )!;
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    height: 30,
                    decoration: BoxDecoration(
                      color: Color.lerp(
                        idleColor,
                        widget.theme.basePrimary,
                        selectProgress,
                      ),
                      borderRadius: AppCornerRadius.full,
                    ),
                    child: DefaultTextStyle.merge(
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.lerp(
                          FontWeight.w400,
                          FontWeight.w500,
                          selectProgress,
                        ),
                        color: Color.lerp(
                          widget.theme.textColorSecondary,
                          widget.theme.materialColors.onPrimary,
                          selectProgress,
                        ),
                      ),
                      child: child!,
                    ),
                  );
                },
                child: child,
              ),
          child: Center(
            widthFactor: 1,
            child: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }
}

class _CardExtentRecorder extends SingleChildRenderObjectWidget {
  const _CardExtentRecorder({
    required this.id,
    required this.heights,
    super.child,
  });

  final String id;
  final Map<String, double> heights;

  @override
  _RenderCardExtentRecorder createRenderObject(BuildContext context) =>
      _RenderCardExtentRecorder(id, heights);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderCardExtentRecorder renderObject,
  ) {
    renderObject
      ..id = id
      ..heights = heights;
  }
}

class _RenderCardExtentRecorder extends RenderProxyBox {
  _RenderCardExtentRecorder(this.id, this.heights);

  String id;
  Map<String, double> heights;

  @override
  void performLayout() {
    super.performLayout();
    if (size.height > 0) heights[id] = size.height;
  }
}

/// 动画期间按比例裁剪长卡片的懒加载详情区，同时保留内部按需构建与外层统一滚动条。
class _SliverExpandClip extends SingleChildRenderObjectWidget {
  const _SliverExpandClip({
    required this.progress,
    required Widget sliver,
  }) : super(child: sliver);

  final double progress;

  @override
  _RenderSliverExpandClip createRenderObject(BuildContext context) =>
      _RenderSliverExpandClip(progress);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSliverExpandClip renderObject,
  ) {
    renderObject.progress = progress;
  }
}

class _RenderSliverExpandClip extends RenderProxySliver {
  _RenderSliverExpandClip(this._progress);

  double _progress;
  set progress(double value) {
    if (_progress == value) return;
    _progress = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      geometry = SliverGeometry.zero;
      return;
    }
    child.layout(constraints, parentUsesSize: true);
    final cg = child.geometry!;
    if (_progress >= 1.0) {
      geometry = cg;
      return;
    }
    if (_progress <= 0.0) {
      geometry = SliverGeometry.zero;
      return;
    }
    final clipLimit = cg.scrollExtent * _progress;
    final paintExtent = math
        .min(cg.paintExtent, math.max(0.0, clipLimit - constraints.scrollOffset))
        .clamp(0.0, constraints.remainingPaintExtent);
    final layoutExtent = math.min(cg.layoutExtent, paintExtent);
    geometry = SliverGeometry(
      scrollExtent: math.min(cg.scrollExtent, clipLimit),
      paintExtent: paintExtent,
      layoutExtent: layoutExtent,
      maxPaintExtent: math.min(cg.maxPaintExtent, clipLimit),
      hitTestExtent: paintExtent,
      hasVisualOverflow: true,
      cacheExtent: math.min(cg.cacheExtent, clipLimit),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final g = geometry;
    if (child == null || g == null || g.paintExtent <= 0) return;
    if (_progress >= 1.0) {
      context.paintChild(child!, offset);
      return;
    }
    final rect = switch (constraints.axis) {
      Axis.vertical =>
        Offset.zero & Size(constraints.crossAxisExtent, g.paintExtent),
      Axis.horizontal =>
        Offset.zero & Size(g.paintExtent, constraints.crossAxisExtent),
    };
    layer = context.pushClipRect(
      needsCompositing,
      offset,
      rect,
      (context, offset) => context.paintChild(child!, offset),
      oldLayer: layer as ClipRectLayer?,
    );
  }
}
