part of 'provider.dart';

/// 仅保存工具批次之间的执行位置。模型、历史、权限和请求循环仍归同一个智能体。
class _TaskFlow {
  _TaskFlow(this.input, this.replyId, this.anchor);

  final Map<String, Object?>? anchor;

  final AiMessage input;
  String? planGroup;
  _TaskSchedule? schedule;
  // Local to this execution, never persisted or shared with another flow.
  final scheduleGuard = _ScheduleGuard();
  // 只统计同一执行流、同一计划版本中连续被拒绝的纯文字回复，不限制工具批次。
  ({int revision, int count})? missingAction;
  String replyId;
  final segments = <String>{};
  final processes = <String>{};
  bool paused = false;
  final cancellation = Completer<void>();
  bool get cancelled => cancellation.isCompleted;
  bool get ready => !paused && waiting.isEmpty;
  final waiting = <String>{};
  final exited = <String>{};
  Duration started = Duration.zero;
  Duration origin = Duration.zero;
  Duration suspended = Duration.zero;
  Duration? parkedAt;
  DateTime? parkedDate;

  String? previousReplyId;

  int request = 0;
  bool attemptedCompaction = false;
  bool recovered = false;
  int tokens = 0;
  Duration outputDuration = Duration.zero;
  String? memory;
  String? owner;
  int revision = -1;
  bool resumed = false;
}

class _TaskFlows {
  _TaskFlow? current;
  final parked = <_TaskFlow>[];
  final priority = <String, ({AiMessage reply, Stopwatch wait})>{};
  Completer<void>? signal;

  void wake() {
    final pending = signal;
    signal = null;
    pending?.complete();
  }

  void clear({bool keepPriority = false}) {
    wake();
    current = null;
    parked.clear();
    if (!keepPriority) priority.clear();
  }
}

extension _TaskSwitching on AiAssistantProvider {
  bool _atBreakpoint(_TaskFlow? flow) {
    final schedule = flow?.schedule;
    return schedule != null &&
        _scheduledPlan(schedule)?.waitingAtBreakpoint == true;
  }

  bool _canResume(_TaskFlow flow) => flow.ready && !_atBreakpoint(flow);

  void _prioritizeQuestion(String id) {
    _flows.priority.putIfAbsent(id, () => (
      reply: AiMessage(
        id: _newId(), role: 'assistant', content: '',
        flowInputId: id, createdAt: DateTime.now(),
      ),
      wait: Stopwatch()..start(),
    ));
    _flows.wake();
  }

  Future<void> _stopOwnedProcess(String id) async {
    try {
      await _tools.stopFlowProcess(id);
    } on StateError {
      // 已结束且从短期缓存回收的进程无需再次停止。
    }
  }

  void _watchExit(String id) {
    final flow = _flows.current;
    if (flow == null || !flow.waiting.add(id)) return;
    // 退出通知只是调度信号，不读取输出，也不异步改写已配对的工具历史。
    unawaited(
      _tools.waitForProcessExit(id).then((_) {
        if (_disposed ||
            _stopRequested ||
            (_flows.current != flow && !_flows.parked.contains(flow))) {
          return;
        }
        flow.waiting.remove(id);
        flow.exited.add(id);
        _flows.wake();
      }),
    );
  }

  String? get _flowInstruction {
    final flow = _flows.current;
    if (flow == null) return null;
    final userStopped = flow.exited
        .where((id) => _tools.processStoppedBy(id) == 'user')
        .toList();

    return [
      if (flow.resumed)
        'Resume the earlier unfinished task in this same conversation. Intervening questions have their own replies. Do not redo completed actions. Use the marked task input or, if compacted, the earlier summary. Respect later corrections and cancellations; this reminder grants no permissions.'
      else if (_flows.parked.isNotEmpty)
        'Respond only to the new independent question. Earlier unfinished tasks will resume automatically. Do not continue or change them as part of this reply.',
      if (flow.exited.isNotEmpty)
        'Exit notification: ${flow.exited.join(', ')}. Use read_process with the previous cursor to check output and exit status before reporting results.',
      if (userStopped.isNotEmpty)
        'Processes manually stopped by the user: ${userStopped.join(', ')}. Do not automatically restart or retry them unless the user explicitly asks.',
      if (flow.schedule case final schedule? when schedule.active != null) ...[
        if (flow.resumed)
          'The current execution is bound to groupId=${jsonEncode(schedule.group)}, '
              'activeTaskId=${jsonEncode(schedule.active)}. Other tasks’ tool receipts '
              'and answers do not change this binding.',
        if (flow.missingAction case final missed?
            when missed.revision == _taskPlan.revision)
          'The last ${missed.count} text-only responses did not advance this step '
              'and were not delivered. Do not repeat them. Use a relevant tool '
              'within existing permissions, or call manage_tasks with op=report '
              'for the active step. Report blocked if unable to proceed; do not '
              'claim completion without evidence.',
      ],
    ].join('\n');
  }

  void _saveFlow(_TaskFlow flow, {bool park = true}) {
    _flushActiveReasoning();
    final i = _messages.indexWhere((m) => m.id == _activeMessageId);
    flow.parkedAt ??= _turnStopwatch.elapsed;
    flow.parkedDate ??= DateTime.now();
    _messages[i] = _withTurnDetails(_messages[i]);
    flow
      ..replyId = _activeMessageId!
      ..started = _segmentStartedAt
      ..request = _activeRequestNumber
      ..attemptedCompaction = _attemptedTurnCompaction
      ..recovered = _contextRecoveryAttempted
      ..tokens = _streamedOutputTokens
      ..outputDuration = _streamedOutputDuration
      ..memory = _turnMemory
      ..owner = _turnMemoryOwner
      ..revision = _turnMemoryRevision;
    if (park) {
      _flows.parked.add(flow);
    }
  }

  // 只切换展示段。模型历史、已配对的工具调用和审批归属都不重新写入。
  void _resumeAtBottom(_TaskFlow flow) {
    final parked = flow.parkedAt;
    if (parked == null) return;
    final index = _messages.lastIndexWhere((m) => m.id == flow.replyId);
    final previous = _messages[index];
    final now = _turnStopwatch.elapsed;
    final id = _newId();
    _messages[index] = previous.copyWith(
      nextReplyId: id,
      status: AiResponseStatus.completed,
      finishedAt: flow.parkedDate,
    );
    flow.segments.add(previous.id);
    flow
      ..previousReplyId = previous.id
      ..replyId = id
      ..resumed = true
      ..started = now
      ..suspended += now - parked
      ..parkedAt = null
      ..parkedDate = null;
    _messages.add(
      AiMessage(
        id: id,
        role: 'assistant',
        content: '',
        createdAt: DateTime.now(),
        flowInputId: flow.input.id,
        previousReplyId: previous.id,
      ),
    );
  }

  void _activateFlow(_TaskFlow flow) {
    _processNotifyTimer?.cancel();
    _processNotifyTimer = null;
    _discardActiveReasoning();
    _flows.current = flow;
    if (_canResume(flow)) _resumeAtBottom(flow);
    final reply = _messages.firstWhere((m) => m.id == flow.replyId);
    _activeMessageId = reply.id;
    _activeMessageCreatedAt = reply.createdAt;
    _segmentStartedAt = flow.started;
    _activeRequestNumber = flow.request;
    _attemptedTurnCompaction = flow.attemptedCompaction;
    _contextRecoveryAttempted = flow.recovered;
    _streamedOutputTokens = flow.tokens;
    _streamedOutputDuration = flow.outputDuration;
    _turnMemory = flow.memory;
    _turnMemoryOwner = flow.owner;
    _turnMemoryRevision = flow.revision;
    _activeProcessingSteps
      ..clear()
      ..addAll(reply.processingSteps);
    _activeProcessEvents
      ..clear()
      ..addAll(reply.processEvents);
    _activeRetries
      ..clear()
      ..addAll(reply.retries);
    _activeStatus = reply.status ?? AiResponseStatus.connecting;
    _refreshElapsed();
  }

  void _closeFlow(String id, AiResponseStatus status) {
    final index = _messages.indexWhere((m) => m.id == id);
    if (index < 0) return;
    final reply = _messages[index];
    final elapsed = reply.elapsed ?? Duration.zero;
    _messages[index] = reply.copyWith(
      status: status,
      finishedAt: DateTime.now(),
      processEvents: [
        ...reply.processEvents,
        AiProcessEvent(
          type: AiProcessEventType.status,
          elapsed: elapsed,
          status: status,
        ),
      ],
    );
  }

  // 只有唯一的请求循环可以在批次边界切换；等待期间不轮询、不占用模型请求。
  Future<void> _dispatchFlow({
    bool completed = false,
    bool failed = false,
  }) async {
    final current = _flows.current;
    if (current == null) return;
    if (current.cancelled) completed = true;
    if (completed) {
      if(current.schedule case final schedule?) {
        _setScheduledStatus(schedule,current.cancelled?'cancelled':'blocked');
      }
      _flushActiveReasoning();
      final index = _messages.lastIndexWhere((m) => m.id == current.replyId);
      if (index >= 0) _messages[index] = _withTurnDetails(_messages[index]);
      _closeFlow(
        current.replyId,
        current.cancelled
            ? AiResponseStatus.stopped
            : failed
            ? AiResponseStatus.failed
            : AiResponseStatus.completed,
      );
      _delegatedApprovals[current.input] = null;
    }
    while (!_disposed && !_pendingSteerOrStop) {
      final inputIndex = _pendingGuidance.indexWhere(
        (m) => _flows.priority.containsKey(m.id),
      );
      if (inputIndex >= 0 && (completed || _flows.parked.length < 8)) {
        final input = _pendingGuidance.removeAt(inputIndex);
        final pending = _flows.priority.remove(input.id)!;
        if (!completed) _saveFlow(current);
        _messages.add(input);
        _recordQueuedInput(input);
        final next = _TaskFlow(input, pending.reply.id, _history.last)
          ..origin = _turnStopwatch.elapsed;
        next.started = next.origin - pending.wait.elapsed;
        _messages.add(pending.reply);
        _activateFlow(next);
        return;
      }
      if (current.cancelled && !completed) return;
      if (!completed && _canResume(current)) {
        if (current.parkedAt != null) _activateFlow(current);
        return;
      }
      final ready = _flows.parked.lastIndexWhere(_canResume);
      if (completed || ready >= 0) {
        final next = _flows.parked.removeAt(
          ready < 0 ? _flows.parked.length - 1 : ready,
        );
        if (!completed) _saveFlow(current);
        _activateFlow(next);
        if (!_canResume(next)) await _dispatchFlow();
        return;
      }
      if ((current.paused || _atBreakpoint(current)) && current.parkedAt == null) {
        _saveFlow(current, park: false);
        _refreshElapsed();
      }
      _flows.signal = Completer<void>();
      await _flows.signal!.future;
    }
  }
}

/// 任务控制只接受本智能体当前仍存在的输入 ID；历史记录不可启动或重放。
typedef AiFlowSnapshot = ({
  AiMessage input,
  AiMessage reply,
  bool paused,
  bool parked,
  bool waiting,
  bool stopping,
});

extension AiTaskControls on AiAssistantProvider {
  Iterable<_TaskFlow> get _liveFlows sync* {
    if (_flows.current case final flow?) yield flow;
    yield* _flows.parked;
  }

  List<AiFlowSnapshot> get taskFlows => [
    for (final flow in _liveFlows)
      if (_messages.reversed.where((m) => m.id == flow.replyId).firstOrNull
          case final reply?)
        (
          input: flow.input,
          reply: reply,
          paused: flow.paused,
          parked: _flows.current != flow,
          waiting: flow.waiting.isNotEmpty,
          stopping: flow.cancelled,
        ),
  ];

  // 等待行仅用于聊天展示。调度器接手时复用同一回复 ID，不写入模型历史。
  // Fold only completed empty predecessors on a reciprocal continuation chain.
  // The stored history and tool context retain the original segments and IDs.
  List<AiMessage> get displaySegments {
    final rows = messages;
    if (!rows.any((m) => m.nextReplyId != null)) return rows;
    final pending = <String, List<AiMessage>>{};
    final result = <AiMessage>[];
    final byId = {for (final m in rows.reversed) m.id: m};
    for (final row in rows) {
      byId.remove(row.id);
      final parts = pending.remove(row.id);
      final next = byId[row.nextReplyId];
      if (row.role == 'assistant' && row.status == AiResponseStatus.completed &&
          row.content.trim().isEmpty && row.attachments.isEmpty &&
          row.requestError == null && row.toolName == null &&
          row.flowInputId != null && next?.role == 'assistant' &&
          next!.previousReplyId == row.id && next.flowInputId == row.flowInputId) {
        pending[next.id] = (parts ?? <AiMessage>[])..add(row);
        continue;
      }
      if (parts == null) {
        result.add(row);
        continue;
      }
      var offset = Duration.zero;
      final events = <AiProcessEvent>[];
      for (final part in [...parts, row]) {
        for (final e in normalizeAiProcessEventTimes(part.processEvents)) {
          final retryStart = e.toolArguments?['retryStartUs'];
          events.add(AiProcessEvent(
            type: e.type, elapsed: offset + e.elapsed, status: e.status,
            toolName: e.toolName, operationId: e.operationId,
            toolArguments: retryStart is int
                ? {...?e.toolArguments, 'retryStartUs': retryStart + offset.inMicroseconds}
                : e.toolArguments,
            model: e.model,
            reasoningEffort: e.reasoningEffort, processingSpeed: e.processingSpeed,
            text: e.text, action: e.action, retry: e.retry,
          ));
        }
        offset += part.elapsed ?? Duration.zero;
      }
      result.add(row.copyWith(
        elapsed: offset, processEvents: events,
        processingSteps: [for (final part in parts) ...part.processingSteps, ...row.processingSteps],
        retries: [for (final part in parts) ...part.retries, ...row.retries],
      ));
    }
    return result;
  }

  List<AiMessage> get chatMessages {
    final rows = displaySegments;
    if (_flows.priority.isEmpty) return rows;
    return [
      for (final row in rows) ...[
        row,
        if (_flows.priority[row.id] case final pending?)
          pending.reply.copyWith(elapsed: pending.wait.elapsed),
      ],
    ];
  }

  AiMessage chatSegment(AiMessage message) {
    if (message.status == AiResponseStatus.completed && message.finishedAt != null) {
      final timing = _memoryTiming[message.id];
      if (timing != null) {
        final stored = _messages.lastWhere((m) => m.id == message.id);
        final storedElapsed = stored.elapsed ?? Duration.zero;
        final elapsed = timing.start + timing.clock.elapsed;
        final extension = elapsed > storedElapsed ? elapsed - storedElapsed : Duration.zero;
        return message.copyWith(
          status: AiResponseStatus.executingTools,
          clearFinishedAt: true,
          elapsed: (message.elapsed ?? storedElapsed) + extension,
        );
      }
    }
    if (message.role != 'assistant' || message.finishedAt != null) return message;
    for (final flow in _liveFlows) {
      if (flow.replyId == message.id && flow.parkedDate != null) {
        return message.copyWith(finishedAt: flow.parkedDate);
      }
    }
    return message;
  }

  // A plan breakpoint parks the current reply in place, without setting
  // flow.paused or moving it to the background list. Its clock is frozen
  // until the scheduler activates the next segment.
  bool isFlowPaused(String replyId) => _liveFlows.any(
    (flow) => flow.replyId == replyId &&
        (flow.paused || (flow == _flows.current && flow.parkedAt != null)),
  );

  void setFlowPaused(String inputId, bool paused) {
    if (_disposed || _stopRequested) return;
    final flow = _liveFlows.where((f) => f.input.id == inputId).firstOrNull;
    if (flow == null || flow.cancelled || flow.paused == paused) return;
    flow.paused = paused;
    _flows.wake();
    _notify();
  }

  void cancelPlanGroup(TaskPlan plan) => _editPlanGroups([plan], delete: false);

  void deletePlanGroup(TaskPlan plan) => deletePlanGroups([plan]);

  void deletePlanGroups(List<TaskPlan> plans) => _editPlanGroups(plans, delete: true);

  void _editPlanGroups(List<TaskPlan> plans, {required bool delete}) {
    if (_disposed || _stopRequested) {
      throw const FormatException('Conversation closed or stopping');
    }
    // Stage the complete batch before stopping any associated live work.
    if (plans.isEmpty) return;
    final ids = <String>{};
    var next = _taskPlan;
    for (final plan in plans) {
      if (plan.revision != _taskPlan.revision || !ids.add(plan.groupId)) {
        throw const FormatException('Plan selection changed');
      }
      next = delete
          ? next.deleteGroup(plan.groupId, expectedRevision: next.revision)
          : next.cancelGroup(plan.groupId, expectedRevision: next.revision);
    }
    for (final flow in _liveFlows.toList()) {
      if (ids.contains(flow.schedule?.group ?? flow.planGroup) && !flow.cancelled) {
        _stopFlow(flow);
      }
    }
    _taskPlan = next;
    _flows.wake();
    _notify();
  }

  void stopFlow(String inputId) {
    if (_disposed || _stopRequested) return;
    final flow = _liveFlows.where((f) => f.input.id == inputId).firstOrNull;
    if (flow == null || flow.cancelled) return;
    if(flow.schedule case final schedule?) _setScheduledStatus(schedule,'cancelled');
    _stopFlow(flow);
    _flows.wake();
    _notify();
  }

  void _stopFlow(_TaskFlow flow) {
    flow.cancellation.complete();
    for (final id in flow.processes) {
      unawaited(_stopOwnedProcess(id));
    }
    if (_flows.parked.remove(flow)) {
      _closeFlow(flow.replyId, AiResponseStatus.stopped);
      _delegatedApprovals[flow.input] = null;
    } else {
      _cancelApprovals();
      final abort = _abortModelStep;
      if (abort != null && !abort.isCompleted) {
        _activeOutput?.stop();
        abort.complete();
      }
      _pendingTurnSteerId = null;
      _visibleSteer = null;
    }
  }
}
