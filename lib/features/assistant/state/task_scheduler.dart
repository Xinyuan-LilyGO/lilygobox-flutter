part of 'provider.dart';

// 查询计划不会解除冲突。切换不同目标组时，不沿用上一次的失败次数。
final class _ScheduleGuard {
  ({int revision, String? group, String? active, String error, String? target})?
  _last;
  int _count = 0;
  bool get stopped => _count >= 3;
  bool get activationConflict => stopped && _last?.target != null;

  void reset() {
    _count = 0;
    _last = null;
  }

  static bool _hasOp(Map<String, Object?> args, String kind) {
    final ops = args['operations'];
    return ops is List && ops.any((op) => op is Map && op['op'] == kind);
  }

  static bool handles(Map<String, Object?> args) =>
      _hasOp(args, 'report') || _hasOp(args, 'activate') || _hasOp(args, 'retry');

  String reject(
    int revision,
    _TaskSchedule? schedule,
    String message,
    Map<String, Object?> args,
  ) {
    final activationTarget = _hasOp(args, 'activate')
        ? args['groupId']?.toString() ?? ''
        : null;
    final key = (
      revision: revision,
      group: schedule?.group,
      active: schedule?.active,
      error: message,
      target: activationTarget,
    );
    _count = _last == key ? _count + 1 : 1;
    _last = key;
    return jsonEncode({
      'applied': false,
      'error': message,
      'revision': revision,
      'groupId': schedule?.group,
      'activeTaskId': schedule?.active,
      'requestedGroupId': ?activationTarget,
      'instruction': stopped
          ? 'Repeated conflict. Stop retrying.'
          : activationTarget != null
          ? 'No group change. Check list_tasks and the execution binding. '
                'Do not retry the same activation or take over another flow.'
          : 'Read list_tasks before correcting the report. Do not replay work '
                'or report another task. If no active task is bound, stop reporting.',
    });
  }
}

// Owned by one live flow, never restored from a saved conversation.
final class _TaskSchedule {
  _TaskSchedule(this.group);
  final String group;
  String? active;
  static const maxRetries = 2;
  final retryCounts = <String, int>{};
  bool recoveryExhausted(PlanTask task) =>
      (retryCounts[task.id] ?? 0) >= maxRetries;
  bool reportedCancellation = false;
  final pendingProcesses = <String>{};
  final failures = <String>{};
  final _successfulTools = <String, String>{};

  void start(String? id) {
    if (active == id) return;
    active = id;
    pendingProcesses.clear();
    failures.clear();
    _successfulTools.clear();
  }

  void observe(AiProcessingStep step, String operationId) {
    if (active == null ||
        const {
          'manage_tasks',
          'list_tasks',
          'control_task_flow',
        }.contains(step.name)) {
      return;
    }
    final command = step.name == 'run_command' || step.name == 'read_process';
    final key = command ? 'process' : step.name;
    var ok = step.succeeded;
    var canVerify = !command;
    if (command && step.output.startsWith('{')) {
      final data = jsonDecode(step.output) as Map;
      final id = data['process_id'] ?? step.arguments['process_id'];
      if (id is String) {
        if (data['running'] == true) {
          pendingProcesses.add(id);
        } else {
          pendingProcesses.remove(id);
        }
      }
      ok =
          ok &&
          data['timed_out'] != true &&
          data['stopped'] != true &&
          (data['running'] == true || data['exit_code'] == 0);
      canVerify = data['running'] == false &&
          data['exit_code'] == 0 &&
          data['output_has_more'] != true;
    }
    if (ok) {
      failures.remove(key);
      if (canVerify) _successfulTools[operationId] = key;
    } else {
      failures.add(key);
    }
  }

  bool acceptsRecovery(Object? value) {
    if (value is! List) return false;
    final recovered = <String>{};
    for (final entry in value) {
      if (entry is! Map) return false;
      final failedTool = entry['failedTool'];
      final successfulTool = _successfulTools[entry['operationId']];
      if (failedTool is! String ||
          !failures.contains(failedTool) ||
          successfulTool == null ||
          successfulTool == failedTool) {
        return false;
      }
      recovered.add(failedTool);
    }
    return recovered.containsAll(failures);
  }

  // 无活动步骤也可能是暂停、受阻或者依赖未满足，不能仅凭 active 为空解除绑定。
  bool canHandOff(TaskPlan plan) =>
      group == plan.groupId &&
      active == null &&
      !reportedCancellation &&
      plan.finished;

  String instruction(TaskPlan plan) {
    final state = jsonEncode({
      'groupId': group,
      'activeTaskId': active,
      'unresolvedTools': failures.toList(),
      'pendingProcesses': pendingProcesses.toList(),
      if (failures.isNotEmpty)
        'successfulOperations': [
          for (final entry in _successfulTools.entries.toList().reversed.take(16))
            {'operationId': entry.key, 'tool': entry.value},
        ],
    });
    if (canHandOff(plan)) {
      return 'Execution scheduler: $state This group is finished. If the user '
          'requested more work, use manage_tasks in a separate batch with '
          'groupId and only [{"op":"activate"}] for a ready group, or '
          'newGroupTitle for new steps. Check activeTaskId before doing work. '
          'Otherwise summarize the results. Do not start unrelated plans.';
    }
    final blocker = plan.blocker;
    if (active == null && blocker != null && !recoveryExhausted(blocker)) {
      return 'Execution scheduler: $state Step ${blocker.id} is ${blocker.status}. '
          'Review the failure and completed work. If you can correct the issue '
          'within this request, use manage_tasks with the latest revision and '
          'only a retry operation for ${blocker.id}. Do not repeat side effects. '
          'Otherwise explain what remains blocked and what input is needed.';
    }
    if (active == null) {
      return 'Execution scheduler: $state No runnable item. Summarize results '
          'and any outstanding or paused work.';
    }
    return 'Execution scheduler: $state Only work on activeTaskId. Do not '
        'repeat completed actions. Report its outcome via manage_tasks. '
        'If including the full final answer with the last successful report, '
        'set answered=true; otherwise answer after reporting. If unable to '
        'verify, report blocked with reason.';
  }
}

extension _ScheduleControl on AiAssistantProvider {
  TaskPlan? _scheduledPlan(_TaskSchedule schedule) {
    if (!_taskPlan.groups.any((g) => g.groupId == schedule.group)) return null;
    return _taskPlan.selectGroup(schedule.group);
  }

  // Scheduler status changes use the same revision checks and protection as
  // model edits, without bringing a background group to the foreground.
  void _setScheduledStatus(
    _TaskSchedule schedule,
    String status, {
    String? reason,
  }) {
    final plan = _scheduledPlan(schedule);
    final id = schedule.active;
    if (plan == null || id == null) return;
    final task = plan.tasks.where((t) => t.id == id).firstOrNull;
    if (task == null || task.status != 'running') return;
    _taskPlan = _taskPlan
        .apply(
          [
            {
              'op': 'update',
              'id': id,
              'status': status,
              if (reason != null && task.note.isEmpty) 'note': reason,
            },
          ],
          groupId: plan.groupId,
          expectedRevision: plan.revision,
          user: false,
        )
        .selectGroup(_taskPlan.groupId);
  }

  // 允许模型纠正过早的文字答复，但不能无限重发同一个未推进的步骤。
  // 这里不计网络重试、流式增量、工具调用或插入任务自己的回复。
  String? _handleMissingAction(_TaskFlow flow, _TaskSchedule schedule) {
    const limit = 5;
    final previous = flow.missingAction;
    final revision = _taskPlan.revision;
    final count = previous != null && previous.revision == revision
        ? previous.count + 1
        : 1;
    flow.missingAction = (revision: revision, count: count);
    if (count < limit) return null;

    final task = _scheduledPlan(schedule)?.tasks
        .where((t) => t.id == schedule.active && t.status == 'running')
        .firstOrNull;
    if (task == null) return null;
    final zh = (_settings.language.locale?.languageCode ??
            PlatformDispatcher.instance.locale.languageCode) == 'zh';
    final reason = zh
        ? '模型连续 $count 次只返回文字，未调用工具或上报步骤结果，已停止自动重试。'
        : 'The model returned text $count times in a row without calling a tool '
            'or reporting the step result. Automatic retries have stopped.';
    _setScheduledStatus(schedule, 'blocked', reason: reason);
    return zh
        ? '步骤「${task.title}」受阻。$reason\n请核对进度后再重试此步骤。'
        : 'Step “${task.title}” is blocked. $reason\nCheck progress before retrying this step.';
  }

  void _advanceSchedule(_TaskFlow flow) {
    final schedule = flow.schedule;
    if (schedule == null ||
        schedule.reportedCancellation ||
        flow.cancelled ||
        flow.paused ||
        _pendingSteerOrStop) {
      return;
    }
    final advanced = _startReadyStep(schedule, _scheduledPlan(schedule));
    if (advanced != null) _taskPlan = advanced;
  }

  // 先在候选计划上启动下一步。若版本或依赖校验失败，不发布半切换的计划和绑定。
  // 没有状态变更时返回 null，恢复后台执行流不会改变前台计划的显示顺序。
  TaskPlan? _startReadyStep(_TaskSchedule schedule, TaskPlan? plan) {
    if (plan == null || plan.blocker != null) {
      schedule.start(null);
      return null;
    }
    final running = plan.tasks.where((t) => t.status == 'running').firstOrNull;
    if (running != null) {
      schedule.start(running.id);
      return null;
    }
    final next = plan.nextReady;
    if (next == null) {
      schedule.start(null);
      return null;
    }
    final advanced = plan.apply(
      [
        {'op': 'update', 'id': next.id, 'status': 'running'},
      ],
      user: false,
      expectedRevision: plan.revision,
    );
    schedule.start(next.id);
    return advanced;
  }

  void _scheduleEdit(_TaskFlow flow, TaskPlan plan, Map<String, Object?> args) {
    // 已结束的组不再限制下一次编辑。校验目标成功前不动原绑定，
    // 切换失败时仍可查询原计划、纠正请求或正常收尾。
    final bound = flow.schedule;
    final previous = bound != null && bound.canHandOff(plan) ? null : bound;
    final raw = args['operations'];
    if (raw is! List ||
        raw.isEmpty ||
        raw.any((o) => o is! Map<String, dynamic>)) {
      throw const FormatException('Expected task operations');
    }
    final ops = raw.cast<Map<String, dynamic>>();
    final only = args['planOnly'] ?? false;
    if (only is! bool || (only && previous != null)) {
      throw const FormatException('Cannot detach an active schedule');
    }
    if (previous != null &&
        (plan.groupId != previous.group ||
            args['newGroupTitle'] != null ||
            (args['groupId'] != null && args['groupId'] != previous.group))) {
      throw const FormatException('Finish the active group first');
    }
    if (flow.paused ||
        flow.cancelled ||
        _pendingSteerOrStop ||
        bound?.reportedCancellation == true) {
      throw const FormatException('Flow is not active');
    }
    final retry = ops.where((op) => op['op'] == 'retry').firstOrNull;
    if (retry != null) {
      final target = plan.selectGroup(args['groupId'] as String?).blocker;
      if (only || ops.length != 1 || args['newGroupTitle'] != null ||
          target == null || retry['id'] != target.id || previous?.active != null) {
        throw const FormatException('Retry only the current blocker in a separate execution batch');
      }
      if (previous?.recoveryExhausted(target) == true) {
        throw const FormatException('Automatic recovery limit reached');
      }
    }
    final normalized = <Map<String, dynamic>>[];
    var reported = false;
    var cancelled = false;
    for (final op in ops) {
      final kind = op['op'];
      if (kind == 'report') {
        final note = op['note'];
        final status = op['status'];
        if (reported) throw const FormatException('Only one report per batch');
        if (previous == null || previous.active == null) {
          throw const FormatException('No active id bound to this flow');
        }
        if (op['id'] != previous.active) {
          throw const FormatException('Report does not match the active id');
        }
        if (!plan.tasks.any(
          (t) => t.id == previous.active && t.status == 'running',
        )) {
          throw const FormatException('The active task is no longer running');
        }
        if (!const {'completed', 'blocked', 'failed', 'cancelled'}.contains(status)) {
          throw const FormatException('Expected completed, blocked, failed or cancelled');
        }
        if (note is! String || note.trim().isEmpty) {
          throw const FormatException('Report requires evidence in note');
        }
        if (status != 'cancelled' && previous.pendingProcesses.isNotEmpty) {
          throw const FormatException(
            'Wait for pending processes before reporting the step outcome',
          );
        }
        if (status == 'completed') {
          if (previous.failures.isNotEmpty &&
              !previous.acceptsRecovery(op['recoveries'])) {
            throw const FormatException(
              'Resolve failed tools, cite verified alternatives in recoveries, '
              'or report blocked',
            );
          }
        }
        normalized.add({
          'op': 'update',
          'id': op['id'],
          'status': status,
          'note': note,
        });
        cancelled = status == 'cancelled';
        reported = true;
        continue;
      }
      if (op.containsKey('status') &&
          !(kind == 'create' && op['status'] == 'pending') &&
          !(kind == 'update' && op['status'] == 'cancelled' && !only)) {
        throw const FormatException(
          'Scheduler owns status. Create pending items and use report for outcomes',
        );
      }
      if (kind == 'retry' &&
          !plan.selectGroup(args['groupId'] as String?).tasks.any(
            (t) => t.id == op['id'] && t.needsRetry,
          )) {
        throw const FormatException('Retry only failed, blocked or interrupted items');
      }
      if (previous != null &&
          (kind == 'move' && plan.manualOrder ||
              kind == 'merge' ||
              kind == 'split' && op['id'] == previous.active ||
              op['id'] == previous.active && op.containsKey('dependencies'))) {
        throw const FormatException(
          'Preserve the active step and manual order',
        );
      }
      normalized.add(op);
    }
    final candidate = _applyModelPlan(plan, {
      ...args,
      'operations': normalized,
      if (previous != null) 'groupId': previous.group,
    }, continuing: previous != null);
    if (_liveFlows.any(
      (f) =>
          f != flow && f.schedule?.group == candidate.groupId && !f.cancelled,
    )) {
      throw const FormatException('Group belongs to another active flow');
    }
    if (!only &&
        previous == null &&
        candidate.tasks.any((t) => t.status == 'running')) {
      throw const FormatException('Group already has a running task');
    }
    // Mixed edits must not silently acquire an older stopped schedule.
    // Explicit retry is allowed once it actually clears the blocker.
    if (!only && previous == null &&
        (candidate.blocker != null || candidate.waitingAtBreakpoint)) {
      throw const FormatException(
        'Earlier group is stopped. Leave it unchanged and answer the new '
        'request directly or use newGroupTitle for separate work.',
      );
    }
    if (retry != null && candidate.nextReady?.id != retry['id']) {
      throw const FormatException('Cannot retry before dependencies or user pauses are resolved');
    }
    if (ops.first['op'] == 'activate' && candidate.nextReady == null) {
      throw FormatException(
        candidate.finished
            ? 'Group is already finished. Do not replay completed work.'
            : 'No ready step. Check dependencies and pauses with list_tasks.',
      );
    }

    // 校验通过才交接。只有继续当前组时才保留进程、失败记录和验证凭据。
    final schedule = only ? null : previous ?? _TaskSchedule(candidate.groupId);
    var updated = candidate;
    if (schedule != null) {
      if (cancelled) {
        schedule.reportedCancellation = true;
        schedule.start(null);
      } else {
        updated = _startReadyStep(schedule, candidate) ?? candidate;
        if (retry != null) {
          schedule.retryCounts.update(retry['id'] as String, (n) => n + 1,
              ifAbsent: () => 1);
        }
      }
    }
    flow.scheduleGuard.reset();
    _taskPlan = updated;
    flow.planGroup = updated.groupId;
    flow.schedule = schedule;
  }

  String _unfinishedMessage(_TaskSchedule schedule) {
    final zh =
        (_settings.language.locale?.languageCode ??
            PlatformDispatcher.instance.locale.languageCode) ==
        'zh';
    final plan = _scheduledPlan(schedule);
    final left =
        plan?.tasks
            .where((t) => !const {'completed', 'cancelled'}.contains(t.status))
            .toList() ??
        [];
    final reason = zh ? '计划尚未完成' : 'Plan incomplete';
    final details = left.take(5).map((t) => t.title).join(zh ? '、' : ', ');
    return details.isEmpty ? reason : '$reason${zh ? '：' : ': '}$details';
  }
}
