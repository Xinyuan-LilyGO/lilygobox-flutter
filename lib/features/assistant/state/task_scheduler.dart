part of 'provider.dart';

// A read or a rewritten note is not a change in execution ownership.
final class _ReportGuard {
  (int, String?, String?, String)? _last;
  int _count = 0;
  bool get stopped => _count >= 3;
  void reset() {
    _count = 0;
    _last = null;
  }

  String reject(int revision, _TaskSchedule? schedule, String message) {
    final key = (revision, schedule?.group, schedule?.active, message);
    _count = _last == key ? _count + 1 : 1;
    _last = key;
    return jsonEncode({
      'error': message,
      'revision': revision,
      'groupId': schedule?.group,
      'activeTaskId': schedule?.active,
      'instruction': stopped ? 'Repeated conflict. Stop reporting.' : 'Read list_tasks before correcting the report. Do not replay work or report another task. If no active task is bound, stop reporting.',
    });
  }
}

// Owned by one live flow, never restored from a saved conversation.
final class _TaskSchedule {
  _TaskSchedule(this.group);
  final String group;
  String? active;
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

  String get instruction {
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
  void _setScheduledStatus(_TaskSchedule schedule, String status) {
    final plan = _scheduledPlan(schedule);
    final id = schedule.active;
    if (plan == null || id == null) return;
    final task = plan.tasks.where((t) => t.id == id).firstOrNull;
    if (task == null || task.status != 'running') return;
    _taskPlan = _taskPlan
        .apply(
          [
            {'op': 'update', 'id': id, 'status': status},
          ],
          groupId: plan.groupId,
          expectedRevision: plan.revision,
          user: false,
        )
        .selectGroup(_taskPlan.groupId);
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
    final plan = _scheduledPlan(schedule);
    if (plan == null || plan.blocker != null) {
      schedule.start(null);
      return;
    }
    final running = plan.tasks.where((t) => t.status == 'running').firstOrNull;
    if (running != null) {
      schedule.start(running.id);
      return;
    }
    final next = plan.nextReady;
    if (next == null) {
      schedule.start(null);
      return;
    }
    _taskPlan = plan.apply(
      [
        {'op': 'update', 'id': next.id, 'status': 'running'},
      ],
      user: false,
      expectedRevision: plan.revision,
    );
    schedule.start(next.id);
  }

  void _scheduleEdit(_TaskFlow flow, TaskPlan plan, Map<String, Object?> args) {
    final previous = flow.schedule;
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
    if (flow.paused || flow.cancelled) {
      throw const FormatException('Flow is not active');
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
        if (status == 'completed') {
          if (previous.pendingProcesses.isNotEmpty) {
            throw const FormatException(
              'Wait for pending processes before reporting completed',
            );
          }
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
    flow.reportGuard.reset();
    _taskPlan = candidate;
    flow.planGroup = candidate.groupId;
    if (!only) {
      final schedule = flow.schedule ??= _TaskSchedule(candidate.groupId);
      if (cancelled) {
        schedule.reportedCancellation = true;
        schedule.start(null);
        return;
      }
      _advanceSchedule(flow);
    }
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
