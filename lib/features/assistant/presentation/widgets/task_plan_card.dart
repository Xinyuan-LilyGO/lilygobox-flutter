import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/confirmation_dialog.dart';
import '../../domain/task_plan.dart';
import '../../state/provider.dart';
import 'composer_metric_style.dart';
import 'task_flow_dialog.dart';

extension TaskProgress on TaskPlan {
  int get total => tasks.where((t) => t.status != 'cancelled').length;
  int get done => tasks.where((t) => t.status == 'completed').length;
  String get progress => '$done/$total';
  String taskHint(bool zh) {
    int count(String status) => tasks.where((t) => t.status == status).length;
    return zh
        ? '已完成 $progress · 进行中 ${count('running')} · 待处理 ${count('pending')}'
        : 'Completed $progress · Running ${count('running')} · Pending ${count('pending')}';
  }
}

String _status(String s, bool zh) => switch (s) {
  'completed' => zh ? '已完成' : 'Completed',
  'paused' => zh ? '已暂停' : 'Paused',
  'cancelled' => zh ? '已取消' : 'Cancelled',
  'running' => zh ? '进行中' : 'Running',
  'blocked' => zh ? '受阻' : 'Blocked',
  'failed' => zh ? '失败' : 'Failed',
  _ => zh ? '待处理' : 'Pending',
};

String? _apply(
  AiAssistantProvider owner,
  TaskPlan plan,
  Map<String, dynamic> op,
  bool zh,
) {
  try {
    owner.editTaskPlan(
      [op],
      expectedRevision: plan.revision,
      groupId: plan.groupId,
    );
    return null;
  } on FormatException catch (e) {
    if (!zh) return e.message;
    if (e.message.startsWith('Revision conflict')) return '计划已更新，请重新打开后再试。';
    if (e.message.startsWith('Dependency cycle')) return '任务不能循环依赖。';
    if (e.message.startsWith('Missing dependency')) return '其他任务仍依赖此任务，请先移除依赖。';
    return '无法保存，请检查任务数量及内容。';
  }
}

class TaskFlowLink extends StatelessWidget {
  const TaskFlowLink({
    super.key,
    required this.theme,
    required this.assistant,
    this.onReturn,
  });
  final VoidCallback? onReturn;
  TaskFlowLink withReturn(VoidCallback callback) =>
      TaskFlowLink(theme: theme, assistant: assistant, onReturn: callback);
  final AppTheme theme;
  final AiAssistantProvider assistant;
  @override
  Widget build(BuildContext context) => TextButton.icon(
    key: const ValueKey('task-plan-flows'),
    onPressed: () async {
      var picked = false;
      await showTaskFlows(
        context,
        theme,
        assistant: assistant,
        onPicked: () => picked = true,
      );
      if (picked) onReturn?.call();
    },
    style: TextButton.styleFrom(
      foregroundColor: theme.textColorPrimary,
      backgroundColor: theme.textColorPrimary.withValues(alpha: 0.07),
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      minimumSize: const Size(0, 28),
      visualDensity: VisualDensity.standard,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: ComposerMetricStyle.button,
    ),
    icon: const Icon(Symbols.assignment_rounded, size: 15),
    label: Text(taskFlowLabel(context)),
  );
}

class TaskPlanDetails extends StatefulWidget {
  const TaskPlanDetails({
    super.key,
    required this.theme,
    required this.assistant,
  });
  final AppTheme theme;
  final AiAssistantProvider assistant;
  @override
  State<TaskPlanDetails> createState() => _TaskPlanDetailsState();
}

class _TaskPlanDetailsState extends State<TaskPlanDetails> {
  String? error;
  Future<void> remove(TaskPlan plan, PlanTask task) async {
    final dependent = plan.tasks
        .where((item) => item.dependencies.contains(task.id))
        .firstOrNull;
    if (dependent != null) {
      setState(
        () => error = zh
            ? '「${dependent.title}」仍依赖此任务，无法删除。'
            : 'Cannot delete: ${dependent.title} requires this task.',
      );
      return;
    }
    final confirmed = await showAppConfirmation(
      context: context,
      theme: theme,
      actionKey: 'task-delete',
      title: zh ? '删除任务？' : 'Delete task?',
      description: task.title,
      confirmLabel: zh ? '删除' : 'Delete',
      destructive: true,
    );
    if (mounted && confirmed) apply(plan, {'op': 'delete', 'id': task.id});
  }

  bool get zh => Localizations.localeOf(context).languageCode == 'zh';
  AppTheme get theme => widget.theme;
  AiAssistantProvider get owner => widget.assistant;
  void apply(TaskPlan plan, Map<String, dynamic> op) {
    final message = _apply(owner, plan, op, zh);
    setState(() => error = message);
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * .52,
    ),
    child: body(owner.viewedPlan),
  );
  Widget body(TaskPlan plan) {
    final small = ComposerMetricStyle.label(theme);
    return CustomScrollView(
      key: ValueKey(('plan-scroll', plan.groupId)),
      shrinkWrap: true,
      primary: false,
      slivers: [
        if (error != null)
          SliverToBoxAdapter(
            child: Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (plan.tasks.isEmpty)
          SliverToBoxAdapter(
            child: Center(
              child: Text(zh ? '暂无任务' : 'No tasks yet', style: small),
            ),
          ),
        SliverPadding(
          padding: EdgeInsets.zero,
          sliver: SliverReorderableList(
            key: ValueKey((plan.groupId, plan.revision)),
            itemCount: plan.tasks.length,
            itemBuilder: (context, i) => row(plan, plan.tasks[i], i, small),
            proxyDecorator: (child, index, animation) => Material(
              color: Theme.of(context).colorScheme.surface,
              elevation: 3,
              borderRadius: AppCornerRadius.full,
              child: child,
            ),
            onReorderItem: (from, to) {
              if (from != to) {
                apply(plan, {
                  'op': 'move',
                  'id': plan.tasks[from].id,
                  'index': to,
                });
              }
            },
          ),
        ),
      ],
    );
  }

  Widget row(TaskPlan plan, PlanTask t, int i, TextStyle small) {
    final done = t.status == 'completed';

    final resume = t.status == 'paused' || t.status == 'cancelled';
    void update(Map<String, dynamic> fields) =>
        apply(plan, {'op': 'update', 'id': t.id, ...fields});

    final running = t.status == 'running';
    Widget control(String label, IconData icon, VoidCallback onPressed) =>
        AppTooltip(
          message: label,
          child: IconButton(
            icon: Icon(icon),
            onPressed: onPressed,
            iconSize: 16,
            color: theme.textColorSecondary,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 28, height: 28),
            style: IconButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        );
    final actions = Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (t.status == 'failed')
          control(
            zh ? '重试' : 'Retry',
            Symbols.refresh_rounded,
            () => apply(plan, {'op': 'retry', 'id': t.id}),
          )
        else if (!done)
          control(
            resume ? (zh ? '恢复' : 'Resume') : (zh ? '暂停' : 'Pause'),
            resume ? Symbols.play_arrow_rounded : Symbols.pause_rounded,
            () => update({'status': resume ? 'pending' : 'paused'}),
          ),
        if (!done && t.status != 'cancelled')
          control(
            zh ? '取消任务' : 'Cancel task',
            Symbols.cancel_rounded,
            () => update({'status': 'cancelled'}),
          ),
        if (!running)
          control(
            zh ? '删除' : 'Delete',
            Symbols.delete_rounded,
            () => remove(plan, t),
          ),
      ],
    );
    final title = Text(
      t.title,
      style: ComposerMetricStyle.taskTitle(theme, running: running),
    );
    final status = Text(_status(t.status, zh), style: small);
    final hasNote = t.note.trim().isNotEmpty;
    return KeyedSubtree(
      key: ValueKey('task-${t.id}'),
      child: Row(
        children: [
          if (plan.tasks.length > 1 && !plan.finished)
            ReorderableDragStartListener(
              key: ValueKey('drag-${t.id}'),
              index: i,
              child: MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: SizedBox.square(
                  dimension: 28,
                  child: Icon(
                    Symbols.drag_indicator_rounded,
                    size: 16,
                    color: theme.textColorTertiary,
                    semanticLabel: zh ? '拖动排序' : 'Drag to reorder',
                  ),
                ),
              ),
            ),
          Expanded(
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Positioned(
                  left: 9,
                  top: 0,
                  bottom: 0,
                  child: Column(
                    children: [
                      Expanded(
                        child: Container(
                          width: 1,
                          color: i > 0 ? theme.dividerColor : null,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Expanded(
                        child: Container(
                          width: 1,
                          color: i + 1 < plan.tasks.length
                              ? theme.dividerColor
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox.square(
                  dimension: 19,
                  child: Icon(
                    done
                        ? Symbols.check_circle_rounded
                        : running
                        ? Symbols.circle_rounded
                        : Symbols.radio_button_unchecked_rounded,
                    semanticLabel: done ? _status(t.status, zh) : null,
                    size: running ? 19 : 16,
                    color: done
                        ? theme.basePrimary
                        : running
                        ? MaterialPalette.terminalIndicatorGreen
                        : theme.textColorTertiary,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(26, 4, 0, 4),
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final narrow =
                          box.maxWidth < 380 ||
                          MediaQuery.textScalerOf(context).scale(12) > 18;
                      final task = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          title,
                          if (hasNote)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(t.note, style: small),
                            ),
                        ],
                      );
                      if (done) {
                        return Row(
                          children: [
                            Expanded(child: task),
                            actions,
                          ],
                        );
                      }
                      if (narrow) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            task,
                            OverflowBar(
                              alignment: MainAxisAlignment.spaceBetween,
                              overflowAlignment: OverflowBarAlignment.end,
                              children: [status, actions],
                            ),
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: task),
                          const SizedBox(width: 10),
                          status,
                          const SizedBox(width: 6),
                          actions,
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class TaskSegments extends StatelessWidget {
  const TaskSegments({super.key, required this.theme, required this.plan});
  final AppTheme theme;
  final TaskPlan plan;
  @override
  Widget build(BuildContext context) {
    final total = plan.total;
    return Semantics(
      label: plan.progress,
      child: SizedBox(
        height: 4,
        child: Row(
          children: [
            for (final t in plan.tasks)
              if (t.status != 'cancelled')
                Expanded(
                  child: Container(
                    margin: EdgeInsets.symmetric(
                      horizontal: total > 30 ? 0.4 : 2,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: AppCornerRadius.full,
                      color: switch (t.status) {
                        'completed' => theme.basePrimary,
                        'running' => MaterialPalette.terminalIndicatorGreen,
                        _ => theme.dividerColor,
                      },
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
