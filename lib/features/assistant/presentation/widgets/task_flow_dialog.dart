import 'dart:async';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/widgets/app_lazy_list_view.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/settings/search_field.dart';
import '../../../../core/widgets/title_bar_icon_button.dart';
import '../../domain/models.dart';
import '../../domain/process_timeline.dart';
import '../../domain/task_plan.dart';
import '../../state/provider.dart';
import 'ai_duration.dart';
import 'process_event_view.dart';

String taskFlowLabel(BuildContext context) =>
    Localizations.localeOf(context).languageCode == 'zh' ? '任务流' : 'Task flows';

/// 右侧工作区「任务流」标签页：展示当前会话的任务计划与实时流程。
class WorkspaceTasks extends StatelessWidget {
  const WorkspaceTasks({
    super.key,
    required this.assistant,
    required this.theme,
  });

  final AiAssistantProvider assistant;
  final AppTheme theme;

  @override
  Widget build(BuildContext context) =>
      _FlowPanel(key: ObjectKey(assistant), theme: theme, assistant: assistant);
}

class _FlowPanel extends StatefulWidget {
  const _FlowPanel({super.key, required this.theme, required this.assistant});

  final AppTheme theme;
  final AiAssistantProvider assistant;

  @override
  State<_FlowPanel> createState() => _FlowPanelState();
}

typedef _Row = ({
  AiAssistantProvider owner,
  String title,
  AiFlowSnapshot? flow,
  AiMessage reply,
  int status,
});

class _FlowPanelState extends State<_FlowPanel> {
  final _searchController = TextEditingController();
  Timer? _timer;
  int _filter = 0;
  String _search = '';
  String? _selected;

  bool get _zh => Localizations.localeOf(context).languageCode == 'zh';

  @override
  void initState() {
    super.initState();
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
    _searchController.dispose();
    super.dispose();
  }

  Iterable<_Row> _rows(AiAssistantProvider owner) sync* {
    for (final f in owner.taskFlows) {
      yield (
        owner: owner,
        title: f.input.content,
        flow: f,
        reply: f.reply,
        status: f.paused
            ? 3
            : f.waiting || f.parked
            ? 2
            : 1,
      );
    }
    for (final m in owner.queuedTasks) {
      yield (owner: owner, title: m.content, flow: null, reply: m, status: 2);
    }
  }

  Iterable<AiMessage> _segments(_Row row) sync* {
    final latest = row.reply;
    if (latest.previousReplyId != null) {
      final previous = <AiMessage>[];
      var id = latest.previousReplyId;
      for (final message in row.owner.messages.reversed) {
        if (message.id != id || message.role != 'assistant') continue;
        previous.add(message);
        id = message.previousReplyId;
        if (id == null) break;
      }
      yield* previous.reversed;
    }
    yield latest;
  }

  Color _statusDotColor(int status, AppTheme theme, BuildContext context) {
    return switch (status) {
      1 => MaterialPalette.terminalIndicatorGreen,
      2 || 3 => theme.warningColor,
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
        ? ['全部', '运行中', '等待中', '已暂停', '已完成', '失败', '已停止', '受阻']
        : [
            'All',
            'Running',
            'Waiting',
            'Paused',
            'Completed',
            'Failed',
            'Stopped',
            'Blocked',
          ];

    final list = _rows(widget.assistant).toList()
      ..sort((a, b) {
        return (b.reply.finishedAt ?? b.reply.createdAt)?.compareTo(
              a.reply.finishedAt ?? a.reply.createdAt ?? DateTime(0),
            ) ??
            0;
      });

    final groups = <({TaskPlan plan, int status})>[];
    for (final g in widget.assistant.taskPlan.groups) {
      final states = g.tasks.map((t) => t.status).toSet();
      final status = states.contains('running')
          ? 1
          : g.finished
          ? (states.contains('completed') ? 4 : 6)
          : states.contains('paused')
          ? 3
          : states.contains('failed')
          ? 5
          : states.contains('blocked')
          ? 7
          : 2;
      groups.add((plan: g, status: status));
    }

    final counts = List.filled(labels.length, 0);
    counts[0] = list.length + groups.length;
    for (final g in groups) {
      counts[g.status]++;
    }
    for (final row in list) {
      counts[row.status]++;
    }

    final matchingGroups = groups.where(
      (r) =>
          (_filter == 0 || _filter == r.status) &&
          (r.plan.groupTitle.toLowerCase().contains(_search) ||
              r.plan.tasks.any((t) => t.title.toLowerCase().contains(_search))),
    );
    final plans = [
      ...matchingGroups.where((r) => !r.plan.finished),
      ...matchingGroups.where((r) => r.plan.finished),
    ];
    final visible = list
        .where(
          (r) =>
              (_filter == 0 || r.status == _filter) &&
              r.title.toLowerCase().contains(_search),
        )
        .toList();

    final filterOrder = [
      0,
      for (final i in const [1, 2, 3, 7, 4, 5, 6])
        if (counts[i] > 0 || _filter == i) i,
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
          child: SettingSearchField(
            theme: theme,
            controller: _searchController,
            backgroundColor: cardColor,
            hintText: zh ? '搜索任务' : 'Search tasks',
            onChanged: (v) => setState(() => _search = v.trim().toLowerCase()),
            onClear: () => setState(() {
              _searchController.clear();
              _search = '';
            }),
          ),
        ),
        if (filterOrder.length > 1)
          SizedBox(
            height: 30,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              scrollDirection: Axis.horizontal,
              itemCount: filterOrder.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, idx) {
                final i = filterOrder[idx];
                final selected = _filter == i;
                return InkWell(
                  mouseCursor: SystemMouseCursors.click,
                  borderRadius: AppCornerRadius.full,
                  onTap: () => setState(() => _filter = i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected
                          ? theme.basePrimary.withValues(alpha: 0.12)
                          : cardColor,
                      borderRadius: AppCornerRadius.full,
                    ),
                    child: Text(
                      '${labels[i]} ${counts[i]}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: selected
                            ? FontWeight.w500
                            : FontWeight.w400,
                        color: selected
                            ? theme.basePrimary
                            : theme.textColorSecondary,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 8),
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
                        zh ? '暂无任务' : 'No tasks',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: theme.textColorTertiary,
                        ),
                      ),
                    ],
                  ),
                )
              : AppLazyListView(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
                  primary: false,
                  itemCount: plans.length + visible.length,
                  itemBuilder: (context, position) {
                    if (position < plans.length) {
                      return _buildPlanCard(
                        context,
                        theme,
                        zh,
                        labels,
                        plans[position],
                        showHeading: position == 0,
                      );
                    }
                    final index = position - plans.length;
                    return _buildFlowCard(
                      context,
                      theme,
                      zh,
                      labels,
                      visible,
                      index,
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildPlanCard(
    BuildContext context,
    AppTheme theme,
    bool zh,
    List<String> labels,
    ({TaskPlan plan, int status}) item, {
    required bool showHeading,
  }) {
    final plan = item.plan;
    final status = item.status;
    final selectedPlan = plan.groupId == widget.assistant.viewedPlan.groupId;
    final total = plan.tasks.where((t) => t.status != 'cancelled').length;
    final done = plan.tasks.where((t) => t.status == 'completed').length;
    return Column(
      key: ValueKey('flow-plan-${plan.groupId}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeading)
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 2, 2, 6),
            child: Text(
              zh ? '任务计划' : 'Task plans',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: theme.textColorSecondary,
              ),
            ),
          ),
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: theme.adaptiveColor(
              dark: theme.secondary,
              light: theme.popupSurfaceColor,
            ),
            borderRadius: AppCornerRadius.settingsPanel,
          ),
          child: InkWell(
            mouseCursor: SystemMouseCursors.click,
            borderRadius: AppCornerRadius.settingsPanel,
            onTap: () => widget.assistant.viewPlanGroup(plan.groupId),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _statusDotColor(status, theme, context),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          plan.groupTitle.isEmpty
                              ? (zh ? '任务计划' : 'Task plan')
                              : plan.groupTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: selectedPlan || status == 1
                                ? FontWeight.w500
                                : FontWeight.w400,
                            color: theme.textColorPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${labels[status]} · $done/$total',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: theme.textColorTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (selectedPlan) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: theme.basePrimary.withValues(alpha: 0.12),
                        borderRadius: AppCornerRadius.full,
                      ),
                      child: Text(
                        zh ? '当前' : 'Current',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: theme.basePrimary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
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
    List<_Row> visible,
    int index,
  ) {
    final r = visible[index];
    final flow = r.flow;
    final m = r.reply;
    final expanded = _selected == m.id;
    final entries = [
      if (expanded)
        for (final segment in _segments(r))
          for (final entry in visibleAiProcessTimeline(segment.processEvents))
            (segment, entry),
    ];
    final cardColor = theme.adaptiveColor(
      dark: theme.secondary,
      light: theme.popupSurfaceColor,
    );
    return Column(
      key: ValueKey(m.id),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (index == 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 6, 2, 6),
            child: Text(
              zh ? '当前任务' : 'Current tasks',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: theme.textColorSecondary,
              ),
            ),
          ),
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: theme.adaptiveColor(
              dark: theme.secondary,
              light: theme.popupSurfaceColor,
            ),
            borderRadius: AppCornerRadius.settingsPanel,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                mouseCursor: SystemMouseCursors.click,
                borderRadius: AppCornerRadius.settingsPanel,
                onTap: () => setState(() => _selected = expanded ? null : m.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        expanded
                            ? Symbols.expand_more_rounded
                            : Symbols.chevron_right_rounded,
                        size: 18,
                        color: theme.textColorSecondary,
                      ),
                      const SizedBox(width: 6),
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _statusDotColor(r.status, theme, context),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.title.isEmpty
                                  ? (zh ? '附件任务' : 'Attachment')
                                  : r.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: theme.textColorPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              [
                                flow?.stopping == true
                                    ? (zh ? '正在停止' : 'Stopping')
                                    : labels[r.status],
                                if (m.elapsed != null)
                                  aiDuration(
                                    context,
                                    m.flowElapsed ?? m.elapsed!,
                                    live: r.status == 1,
                                  ),
                              ].join(' · '),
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
                      if (flow != null) ...[
                        AppTooltip(
                          message: flow.paused
                              ? (zh ? '继续调度' : 'Resume')
                              : (zh
                                    ? '在安全边界暂停调度，已启动的命令继续运行'
                                    : 'Pause at next boundary; running commands continue'),
                          child: TitleBarIconButton(
                            key: ValueKey('flow-pause-${flow.input.id}'),
                            theme: theme,
                            isFocused: true,
                            size: 28,
                            iconSize: 18,
                            backgroundColor: Colors.transparent,
                            surfaceColor: cardColor,
                            hoverColor: cardColor,
                            icon: flow.paused
                                ? Symbols.play_arrow_rounded
                                : Symbols.pause_rounded,
                            onPressed: flow.stopping
                                ? null
                                : () => setState(
                                    () => r.owner.setFlowPaused(
                                      flow.input.id,
                                      !flow.paused,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        AppTooltip(
                          message: zh ? '仅停止此任务' : 'Stop this task only',
                          child: TitleBarIconButton(
                            key: ValueKey('flow-stop-${flow.input.id}'),
                            theme: theme,
                            isFocused: true,
                            size: 28,
                            iconSize: 18,
                            backgroundColor: Colors.transparent,
                            surfaceColor: cardColor,
                            hoverColor: cardColor,
                            icon: Symbols.stop_rounded,
                            onPressed: flow.stopping
                                ? null
                                : () => setState(
                                    () => r.owner.stopFlow(flow.input.id),
                                  ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (expanded) ...[
                Divider(
                  height: 1,
                  color: theme.dividerColor.withValues(alpha: 0.6),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SelectableText(
                        r.title,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: theme.textColorPrimary,
                        ),
                      ),
                      if (entries.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 10, bottom: 6),
                          child: Text(
                            zh ? '执行记录' : 'Execution history',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: theme.textColorSecondary,
                            ),
                          ),
                        ),
                      for (final (segment, e) in entries)
                        AiProcessEventView(
                          key: ValueKey((segment.id, e.id)),
                          event: e.event,
                          operationEvents: e.events,
                          reasoningEnd: e.reasoningEnd,
                          liveElapsed:
                              r.status == 1 &&
                                  identical(e.event, m.processEvents.lastOrNull)
                              ? m.elapsed
                              : null,
                          isThinking:
                              r.status == 1 &&
                              m.status == AiResponseStatus.thinking &&
                              identical(e.event, m.processEvents.lastOrNull),
                          theme: theme,
                          processSnapshot: r.owner.processSnapshot,
                        ),
                      if (m.role == 'assistant' && m.content.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: SelectableText(
                            m.content,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: theme.textColorSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
