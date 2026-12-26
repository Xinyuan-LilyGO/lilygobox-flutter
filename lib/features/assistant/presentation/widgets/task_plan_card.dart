import 'dart:async';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/context_menu/right_click_menu.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/card_selection.dart';
import '../../../../core/widgets/confirmation_dialog.dart';
import '../../../../core/widgets/title_bar_icon_button.dart';
import '../../domain/task_plan.dart';
import '../../state/provider.dart';
import 'composer_metric_style.dart';

extension TaskProgress on TaskPlan {
  int get total => tasks.length;
  int get done => tasks.where((t) => t.status == 'completed').length;
  String get progress => '$done/$total';
}

String _status(String s, bool zh) => switch (s) {
  'completed' => zh ? '已完成' : 'Completed',
  'paused' => zh ? '已暂停' : 'Paused',
  'interrupted' => zh ? '运行中断' : 'Run interrupted',
  'cancelled' => zh ? '已取消' : 'Cancelled',
  'running' => zh ? '进行中' : 'Running',
  'blocked' => zh ? '受阻' : 'Blocked',
  'failed' => zh ? '失败' : 'Failed',
  _ => zh ? '待处理' : 'Pending',
};

String? applyPlanEdit(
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

Widget taskActionButton(
  AppTheme theme,
  String label,
  IconData icon,
  VoidCallback? onPressed, {
  Key? key,
  bool compact = false,
}) {
  final cardBase = theme.adaptiveColor(
    dark: theme.secondary,
    light: theme.popupSurfaceColor,
  );
  return AppTooltip(
    message: label,
    child: TitleBarIconButton(
      key: key,
      theme: theme,
      isFocused: true,
      size: compact ? 22 : 28,
      iconSize: compact ? 14 : 18,
      backgroundColor: Colors.transparent,
      surfaceColor: theme.primary,
      // 卡片悬停时会先叠加一层状态色，内部操作按钮再叠一层保证深浅/纸张下都不融色。
      hoverColor: theme.interactionHoverColor(
        theme.interactionHoverColor(cardBase),
      ),
      icon: icon,
      onPressed: onPressed,
    ),
  );
}

Widget taskStepAction(
  AppTheme theme,
  bool zh,
  PlanTask task,
  ValueChanged<Map<String, dynamic>> apply, {
  Key? key,
}) {
  final resume = task.status == 'paused' || task.status == 'cancelled';
  if (task.status == 'interrupted') {
    return taskActionButton(
      theme,
      zh ? '恢复' : 'Resume',
      Symbols.play_arrow_rounded,
      () => apply({'op': 'retry', 'id': task.id}),
      key: key,
    );
  }
  if (task.needsRetry) {
    return taskActionButton(
      theme,
      zh ? '重试' : 'Retry',
      Symbols.refresh_rounded,
      () => apply({'op': 'retry', 'id': task.id}),
      key: key,
    );
  }
  return taskActionButton(
    theme,
    resume ? (zh ? '恢复' : 'Resume') : (zh ? '暂停' : 'Pause'),
    resume ? Symbols.play_arrow_rounded : Symbols.pause_rounded,
    () => apply({
      'op': 'update',
      'id': task.id,
      'status': resume ? 'pending' : 'paused',
    }),
    key: key,
  );
}

class TaskPlanDetails extends StatefulWidget {
  const TaskPlanDetails({
    super.key,
    required this.theme,
    required this.assistant,
    this.plan,
    this.onStatusChanged,
  });
  final AppTheme theme;
  final AiAssistantProvider assistant;
  final TaskPlan? plan;
  final VoidCallback? onStatusChanged;
  @override
  State<TaskPlanDetails> createState() => _TaskPlanDetailsState();
}

class _TaskPlanDetailsState extends State<TaskPlanDetails> {
  final _stepSelection = CardSelection<String>();
  final _embeddedScroll = ScrollController();
  String? error;

  void _onSelectionChanged() => setState(() {});

  void _pinEmbeddedScroll() {
    if (_embeddedScroll.hasClients && _embeddedScroll.offset != 0) {
      _embeddedScroll.jumpTo(0);
    }
  }

  @override
  void initState() {
    super.initState();
    _stepSelection.addListener(_onSelectionChanged);
    _embeddedScroll.addListener(_pinEmbeddedScroll);
  }

  @override
  void dispose() {
    _stepSelection.removeListener(_onSelectionChanged);
    _stepSelection.dispose();
    _embeddedScroll.removeListener(_pinEmbeddedScroll);
    _embeddedScroll.dispose();
    super.dispose();
  }
  Future<void> cancel(TaskPlan plan, PlanTask task) async {
    final confirmed = await showAppConfirmation(
      context: context,
      theme: theme,
      actionKey: 'task-cancel',
      title: zh ? '取消任务？' : 'Cancel task?',
      description: zh
          ? '将「${task.title}」标为已取消，保留该步骤和执行记录，可稍后恢复。'
          : 'Mark “${task.title}” as cancelled. The step and its history will be kept. You can restore it later.',
      confirmLabel: zh ? '确认取消' : 'Cancel task',
    );
    if (mounted && confirmed) {
      apply(plan, {'op': 'update', 'id': task.id, 'status': 'cancelled'});
    }
  }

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

  Future<void> removeSelected(TaskPlan plan) async {
    final ids = _stepSelection.selected;
    if (ids.isEmpty) return;
    final tasks = [
      for (final task in plan.tasks)
        if (ids.contains(task.id)) task,
    ];
    if (tasks.isEmpty) return;
    if (tasks.length == 1) {
      await remove(plan, tasks.first);
      if (mounted && !plan.tasks.any((t) => t.id == tasks.first.id)) {
        _stepSelection.exit();
      }
      return;
    }
    final dependent = plan.tasks
        .where(
          (item) =>
              !ids.contains(item.id) && item.dependencies.any(ids.contains),
        )
        .firstOrNull;
    if (dependent != null) {
      setState(
        () => error = zh
            ? '「${dependent.title}」仍依赖所选任务，无法删除。'
            : 'Cannot delete: ${dependent.title} requires selected tasks.',
      );
      return;
    }
    final confirmed = await showAppConfirmation(
      context: context,
      theme: theme,
      actionKey: 'task-delete-selected',
      title: zh ? '删除 ${tasks.length} 个步骤？' : 'Delete ${tasks.length} steps?',
      description: zh
          ? '将从当前计划中删除以下 ${tasks.length} 个步骤：'
          : 'Delete these ${tasks.length} steps from the plan:',
      confirmLabel: zh ? '删除 ${tasks.length} 个步骤' : 'Delete ${tasks.length} steps',
      destructive: true,
      extra: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 160),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final t in tasks)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '• ${t.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: theme.textColorPrimary,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || !confirmed) return;
    try {
      owner.editTaskPlan(
        [
          for (final id in ids) {'op': 'delete', 'id': id},
        ],
        expectedRevision: plan.revision,
        groupId: plan.groupId,
      );
      setState(() => error = null);
      _stepSelection.exit();
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  bool get zh => Localizations.localeOf(context).languageCode == 'zh';
  AppTheme get theme => widget.theme;
  AiAssistantProvider get owner => widget.assistant;
  void apply(TaskPlan plan, Map<String, dynamic> op) {
    final message = applyPlanEdit(owner, plan, op, zh);
    setState(() => error = message);
    if (message == null &&
        (op['status'] == 'cancelled' || op['status'] == 'pending')) {
      widget.onStatusChanged?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan ?? owner.viewedPlan;
    final embedded = widget.plan != null;
    final small = ComposerMetricStyle.label(theme);
    _stepSelection.sync([
      for (final t in plan.tasks)
        if (t.status != 'running') t.id,
    ]);
    final selectionBar = _stepSelection.active
        ? Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: CardSelectionBar<String>(
                selection: _stepSelection,
                theme: theme,
                inline: true,
                buttonBackgroundColor: Color.alphaBlend(
                  theme.secondary.withValues(alpha: .6),
                  theme.primary,
                ),
                onDelete: _stepSelection.selected.isEmpty
                    ? null
                    : () => unawaited(removeSelected(plan)),
              ),
            ),
          )
        : null;
    final notice = error != null
        ? Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          )
        : plan.tasks.isEmpty
        ? Center(child: Text(zh ? '暂无任务' : 'No tasks yet', style: small))
        : null;
    // Finished sidebar plans have no drag handles and need no inner viewport.
    if (embedded && (plan.finished || plan.tasks.length < 2)) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ?selectionBar,
          ?notice,
          for (final (i, task) in plan.tasks.indexed) row(plan, task, i, small),
        ],
      );
    }
    final steps = CustomScrollView(
      controller: embedded ? _embeddedScroll : null,
      physics: embedded ? const NeverScrollableScrollPhysics() : null,
      key: ValueKey(('plan-scroll', plan.groupId)),
      shrinkWrap: true,
      primary: false,
      slivers: [
        if (selectionBar != null) SliverToBoxAdapter(child: selectionBar),
        if (notice != null) SliverToBoxAdapter(child: notice),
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
    if (embedded) return steps;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .52,
      ),
      child: steps,
    );
  }

  Widget row(TaskPlan plan, PlanTask t, int i, TextStyle small) {
    final done = t.status == 'completed';

    final running = t.status == 'running';
    final actions = Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (!done) taskStepAction(theme, zh, t, (op) => apply(plan, op)),
        if (!done && t.status != 'cancelled')
          taskActionButton(
            theme,
            zh ? '取消任务' : 'Cancel task',
            Symbols.cancel_rounded,
            () => cancel(plan, t),
          ),
      ],
    );
    final title = Text(t.title, style: ComposerMetricStyle.taskTitle(theme));
    final status = Text(
      _status(t.status, zh),
      style: t.status == 'interrupted'
          ? small.copyWith(color: theme.warningColor)
          : small,
    );
    final hasNote = t.note.trim().isNotEmpty;
    final hasDragHandle = plan.tasks.length > 1 && !plan.finished;
    final lineLeft = 6.0 + (hasDragHandle ? 28.0 : 0.0) + 9.0;
    return Stack(
      key: ValueKey('task-${t.id}'),
      children: [
        Padding(
          padding: EdgeInsets.only(bottom: i + 1 < plan.tasks.length ? 6 : 0),
          child: SelectableCard<String>(
            selection: _stepSelection,
            id: t.id,
            enabled: !running,
            radius: 16,
            theme: theme,
            menu: running
                ? null
                : [
                    RightClickMenuItem(
                      label: zh ? '删除' : 'Delete',
                      icon: Symbols.delete_outline_rounded,
                      onTap: () => remove(plan, t),
                    ),
                  ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
        children: [
          if (plan.tasks.length > 1 && !plan.finished)
            ReorderableDragStartListener(
              key: ValueKey('drag-${t.id}'),
              index: i,
              child: MouseRegion(
                cursor: SystemMouseCursors.grab,
                hitTestBehavior: HitTestBehavior.opaque,
                child: ColoredBox(
                  color: Colors.transparent,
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
                        : Symbols.radio_button_unchecked_rounded,
                    semanticLabel: done ? _status(t.status, zh) : null,
                    size: 16,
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
            ),
          ),
        ),
        if (i + 1 < plan.tasks.length)
          Positioned(
            left: lineLeft,
            bottom: 0,
            height: 6,
            child: Container(width: 1, color: theme.dividerColor),
          ),
      ],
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
