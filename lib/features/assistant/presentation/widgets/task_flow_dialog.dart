import 'dart:async';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/definition.dart';
import '../../../../core/widgets/app_lazy_list_view.dart';
import '../../../../core/widgets/confirmation_dialog.dart';
import '../../data/model_request_scheduler.dart';
import '../../domain/models.dart';
import '../../domain/process_timeline.dart';
import '../../state/agent_workspace_provider.dart';
import '../../state/provider.dart';
import 'ai_duration.dart';
import 'process_event_view.dart';

String taskFlowLabel(BuildContext context) =>
    Localizations.localeOf(context).languageCode == 'zh' ? '任务流' : 'Task flows';

Future<void> showTaskFlows(
  BuildContext context,
  AppTheme theme, {
  AiWorkspaceProvider? workspace,
  AiAssistantProvider? assistant,
  ValueChanged<AiAgentWorkspace>? open,
}) => showDialog<void>(
  context: context,
  builder: (context) => AppDialog(
    theme: theme,
    title: taskFlowLabel(context),
    constraints: const BoxConstraints(maxWidth: 820),
    contentPadding: const EdgeInsets.fromLTRB(0, 20, 0, 24),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(
          Localizations.localeOf(context).languageCode == 'zh' ? '关闭' : 'Close',
        ),
      ),
    ],
    content: SizedBox(
      width: 808,
      height: MediaQuery.sizeOf(context).height * .62,
      child: _FlowPanel(
        theme: theme,
        workspace: workspace,
        assistant: assistant,
        open: open,
      ),
    ),
  ),
);

/// 右栏只展示当前会话，不引入画布导航和全局调度设置。
class WorkspaceTasks extends StatelessWidget {
  const WorkspaceTasks({
    super.key,
    required this.assistant,
    required this.theme,
  });

  final AiAssistantProvider assistant;
  final AppTheme theme;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    child: _FlowPanel(
      key: ObjectKey(assistant),
      theme: theme,
      assistant: assistant,
      embedded: true,
    ),
  );
}

class _FlowPanel extends StatefulWidget {
  const _FlowPanel({
    super.key,
    required this.theme,
    this.workspace,
    this.assistant,
    this.open,
    this.embedded = false,
  });
  final bool embedded;
  final AppTheme theme;
  final AiWorkspaceProvider? workspace;
  final AiAssistantProvider? assistant;
  final ValueChanged<AiAgentWorkspace>? open;
  @override
  State<_FlowPanel> createState() => _FlowPanelState();
}

typedef _Row = ({
  AiAssistantProvider owner,
  AiAgentWorkspace? agent,
  String title,
  AiFlowSnapshot? flow,
  AiMessage reply,
  int status,
});

class _FlowPanelState extends State<_FlowPanel> {
  Timer? timer;
  int filter = 0;
  String search = '';
  String? selected;
  bool get zh => Localizations.localeOf(context).languageCode == 'zh';
  @override
  void initState() {
    super.initState();
    if (widget.embedded) {
      widget.assistant!.addListener(_refreshSoon);
    } else {
      // 画布弹窗只按秒读取快照，不订阅每个智能体的逐字输出。
      timer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    }
  }

  // 合并流式增量；常驻侧栏空闲时不轮询历史。
  void _refreshSoon() {
    timer ??= Timer(const Duration(milliseconds: 150), () {
      timer = null;
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    if (widget.embedded) widget.assistant!.removeListener(_refreshSoon);
    timer?.cancel();
    super.dispose();
  }

  Iterable<_Row> rows(
    AiAssistantProvider owner,
    AiAgentWorkspace? agent,
  ) sync* {
    final flows = owner.taskFlows;
    final active = <String>{};
    for (final f in flows) {
      active.add(f.reply.id);
      yield (
        owner: owner,
        agent: agent,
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
      yield (
        owner: owner,
        agent: agent,
        title: m.content,
        flow: null,
        reply: m,
        status: 2,
      );
    }
    // 每个会话只展示最近的已结束回复，不复制历史日志。
    final history = owner.messages;
    final seen = {for (final f in flows) f.input.id};
    var count = 0;
    for (var i = history.length - 1; i >= 0 && count < 20; i--) {
      final m = history[i];
      if (m.role != 'assistant' ||
          active.contains(m.id) ||
          m.nextReplyId != null ||
          m.finishedAt == null ||
          m.continuesReply) {
        continue;
      }
      final status = switch (m.status) {
        AiResponseStatus.failed => 5,
        AiResponseStatus.stopped => 6,
        _ => 4,
      };
      // 接续气泡前面的真人消息属于插入问题，必须通过任务标识回查原输入。
      final inputId = m.flowInputId;
      if (inputId != null && !seen.add(inputId)) continue;
      var j = i - 1;
      while (j >= 0 &&
          (inputId == null
              ? history[j].role != 'user'
              : history[j].id != inputId)) {
        j--;
      }
      if (inputId == null && j >= 0 && !seen.add(history[j].id)) continue;
      yield (
        owner: owner,
        agent: agent,
        title: j < 0 ? m.content : history[j].content,
        flow: null,
        reply: m,
        status: status,
      );
      count++;
      if (inputId == null) i = j;
    }
  }

  // 仅展开时回查接续链，避免把插入问题的执行记录混入原任务。
  Iterable<AiMessage> _segments(_Row row) sync* {
    final latest = row.reply;
    if (widget.embedded && latest.previousReplyId != null) {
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

  @override
  Widget build(BuildContext context) {
    final labels = zh
        ? ['全部', '运行中', '等待中', '已暂停', '已完成', '失败', '已停止']
        : [
            'All',
            'Running',
            'Waiting',
            'Paused',
            'Completed',
            'Failed',
            'Stopped',
          ];
    final theme = widget.theme;
    final list = [
      if (widget.assistant case final owner?) ...rows(owner, null),
      for (final session
          in widget.workspace?.sessions ?? const <AiAgentWorkspace>[])
        if (!session.closed) ...rows(session.assistant, session),
    ];
    list.sort((a, b) {
      final order = (a.status <= 3 ? 0 : 1).compareTo(b.status <= 3 ? 0 : 1);
      if (order != 0) return order;
      return (b.reply.finishedAt ?? b.reply.createdAt)?.compareTo(
            a.reply.finishedAt ?? a.reply.createdAt ?? DateTime(0),
          ) ??
          0;
    });
    final visible = list
        .where(
          (r) =>
              (filter == 0 || r.status == filter) &&
              '${r.agent?.title ?? ''} ${r.agent?.id ?? ''} ${r.title}'
                  .toLowerCase()
                  .contains(search),
        )
        .toList();
    final pool = ModelRequestScheduler.shared;
    final embedded = widget.embedded;
    final inset = EdgeInsets.symmetric(horizontal: embedded ? 0 : 24);
    final counts = List.filled(labels.length, 0);
    counts[0] = list.length;
    for (final row in list) {
      counts[row.status]++;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: inset,
          child: TextField(
            onChanged: (v) => setState(() => search = v.trim().toLowerCase()),
            decoration: InputDecoration(
              isDense: true,
              prefixIcon: const Icon(Symbols.search_rounded),
              hintText: embedded
                  ? (zh ? '搜索任务' : 'Search tasks')
                  : (zh ? '搜索智能体、ID 或任务' : 'Find agent, ID or task'),
              suffixIcon: embedded
                  ? PopupMenuButton<int>(
                      tooltip: zh ? '按状态筛选' : 'Filter by status',
                      initialValue: filter,
                      onSelected: (value) => setState(() => filter = value),
                      itemBuilder: (_) => [
                        for (var i = 0; i < labels.length; i++)
                          PopupMenuItem(
                            value: i,
                            child: Text('${labels[i]} ${counts[i]}'),
                          ),
                      ],
                      icon: Icon(
                        Symbols.filter_list_rounded,
                        color: filter == 0
                            ? theme.textColorSecondary
                            : Theme.of(context).colorScheme.primary,
                      ),
                    )
                  : null,
            ),
          ),
        ),
        if (embedded && filter != 0)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => setState(() => filter = 0),
              icon: const Icon(Symbols.close_rounded, size: 16),
              label: Text('${labels[filter]} ${counts[filter]}'),
            ),
          ),
        if (!embedded)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: inset,
            child: Row(
              children: [
                for (var i = 0; i < labels.length; i++)
                  TextButton(
                    onPressed: () => setState(() => filter = i),
                    child: Text(
                      '${labels[i]} ${counts[i]}',
                      style: TextStyle(
                        color: i == filter
                            ? theme.textColorPrimary
                            : theme.textColorTertiary,
                        fontWeight: i == filter ? FontWeight.bold : null,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: visible.isEmpty
              ? Center(child: Text(zh ? '暂无任务' : 'No tasks'))
              : AppLazyListView(
                  padding: inset,
                  primary: false,
                  itemCount: visible.length,
                  itemBuilder: (context, index) {
                    final r = visible[index];
                    final flow = r.flow;
                    final m = r.reply;
                    final expanded = selected == m.id;
                    final entries = [
                      if (expanded)
                        for (final segment in _segments(r))
                          for (final entry in visibleAiProcessTimeline(
                            segment.processEvents,
                          ))
                            (segment, entry),
                    ];
                    final current = r.status <= 3;
                    final section =
                        embedded &&
                        (index == 0 ||
                            (visible[index - 1].status <= 3) != current);
                    return Column(
                      key: ValueKey(m.id),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (section)
                          Padding(
                            padding: const EdgeInsets.only(top: 16, bottom: 4),
                            child: Text(
                              current
                                  ? (zh ? '当前任务' : 'Current tasks')
                                  : (zh ? '历史任务' : 'Task history'),
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: theme.textColorSecondary,
                              ),
                            ),
                          ),
                        InkWell(
                          mouseCursor: SystemMouseCursors.click,
                          onTap: () =>
                              setState(() => selected = expanded ? null : m.id),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                Icon(
                                  expanded
                                      ? Symbols.expand_more_rounded
                                      : Symbols.chevron_right_rounded,
                                  size: 18,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        r.title.isEmpty
                                            ? (zh ? '附件任务' : 'Attachment')
                                            : r.title,
                                        maxLines: embedded ? 2 : 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        [
                                          if (r.agent != null) r.agent!.title,
                                          if (!embedded && m.model != null)
                                            m.model!,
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
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: r.status == 5
                                              ? Theme.of(context)
                                                    .colorScheme
                                                    .error
                                              : theme.textColorSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (flow != null) ...[
                                  IconButton(
                                    key: ValueKey(
                                      'flow-pause-${flow.input.id}',
                                    ),
                                    tooltip: flow.paused
                                        ? (zh ? '继续调度' : 'Resume')
                                        : (zh
                                              ? '在安全边界暂停调度，已启动的命令继续运行'
                                              : 'Pause at next boundary; running commands continue'),
                                    onPressed: flow.stopping
                                        ? null
                                        : () => setState(
                                            () => r.owner.setFlowPaused(
                                              flow.input.id,
                                              !flow.paused,
                                            ),
                                          ),
                                    icon: Icon(
                                      flow.paused
                                          ? Symbols.play_arrow_rounded
                                          : Symbols.pause_rounded,
                                    ),
                                  ),
                                  IconButton(
                                    key: ValueKey('flow-stop-${flow.input.id}'),
                                    tooltip: zh
                                        ? '仅停止此任务'
                                        : 'Stop this task only',
                                    onPressed: flow.stopping
                                        ? null
                                        : () => setState(
                                            () =>
                                                r.owner.stopFlow(flow.input.id),
                                          ),
                                    icon: const Icon(Symbols.stop_rounded),
                                  ),
                                ],
                                if (r.agent != null && widget.open != null)
                                  IconButton(
                                    tooltip: zh ? '打开智能体' : 'Open agent',
                                    icon: const Icon(
                                      Symbols.open_in_new_rounded,
                                    ),
                                    onPressed: () {
                                      Navigator.pop(context);
                                      widget.open!(r.agent!);
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ),
                        if (expanded) ...[
                          SelectableText(r.title),
                          if (embedded && entries.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                zh ? '执行记录' : 'Execution history',
                                style: TextStyle(
                                  color: theme.textColorSecondary,
                                  fontWeight: FontWeight.w600,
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
                                      identical(
                                        e.event,
                                        m.processEvents.lastOrNull,
                                      )
                                  ? m.elapsed
                                  : null,
                              isThinking:
                                  r.status == 1 &&
                                  m.status == AiResponseStatus.thinking &&
                                  identical(
                                    e.event,
                                    m.processEvents.lastOrNull,
                                  ),
                              theme: theme,
                              processSnapshot: r.owner.processSnapshot,
                            ),
                          if (m.role == 'assistant' && m.content.isNotEmpty)
                            SelectableText(m.content),
                        ],
                        const Divider(height: 1),
                      ],
                    );
                  },
                ),
        ),
        if (!embedded)
          ListenableBuilder(
            listenable: pool,
            builder: (context, _) {
              Widget limit(String label, int value, ValueChanged<int> change) =>
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(label),
                      IconButton(
                        tooltip: '$label −',
                        onPressed: value <= 1 ? null : () => change(value - 1),
                        icon: const Icon(Symbols.remove_rounded),
                      ),
                      Text('$value'),
                      IconButton(
                        tooltip: '$label +',
                        onPressed: value >= 32 ? null : () => change(value + 1),
                        icon: const Icon(Symbols.add_rounded),
                      ),
                    ],
                  );
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: inset,
                child: Row(
                  children: [
                    Text(
                      zh
                          ? '模型请求：运行 ${pool.runningCount} · 排队 ${pool.waitingCount}'
                          : 'Requests: ${pool.runningCount} running · ${pool.waitingCount} queued',
                    ),
                    const SizedBox(width: 16),
                    limit(
                      zh ? '全局上限' : 'Global limit',
                      pool.globalLimit,
                      (n) => pool.globalLimit = n,
                    ),
                    limit(
                      zh ? '单端点上限' : 'Per endpoint',
                      pool.defaultLimit,
                      (n) => pool.defaultLimit = n,
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}
