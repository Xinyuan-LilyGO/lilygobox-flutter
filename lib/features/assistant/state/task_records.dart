part of 'provider.dart';

extension _TaskRecords on AiAssistantProvider {
  void _restoreHistoryOwners(Object? raw) {
    if (_history.isEmpty) return;
    if (raw is List && raw.length == _history.length) {
      _historyOwners.addAll(raw.map((id) => id is String ? id : null));
      return;
    }
    // Migrate only simple, chronological transcripts. In particular, a
    // resumed reply after an inserted question does not belong to that question.
    final owners = raw == null ? _legacyOwners() : null;
    _historyOwners.addAll(
      owners ?? List<String?>.filled(_history.length, null),
    );
  }

  List<String>? _legacyOwners() {
    final inputs = <AiMessage>[];
    for (final row in _messages) {
      if (row.role == 'user') {
        if (row.toolName == 'capture_device_camera') return null;
        inputs.add(row);
      } else if (row.role == 'assistant' &&
          inputs.isNotEmpty &&
          row.flowInputId != inputs.last.id) {
        return null;
      }
    }
    final owners = <String>[];
    var index = 0;
    var owner = '';
    for (final row in _history) {
      if (row['role'] == 'user') {
        if (index >= inputs.length) return null;
        final input = inputs[index++];
        final source = input.toolArguments?['source_agent_id'];
        final title = input.toolArguments?['source_agent_title'];
        if (source != null && source is! String ||
            title != null && title is! String) {
          return null;
        }
        final content = _messageContent(
          _workspaceHistoryText(
            input.content,
            source as String?,
            title as String?,
          ),
          input.attachments,
        );
        if (jsonEncode(content) != jsonEncode(row['content'])) return null;
        owner = input.id;
      } else if (owner.isEmpty &&
          row['role'] != 'system' &&
          inputs.isNotEmpty) {
        return null;
      }
      owners.add(row['role'] == 'system' ? '' : owner);
    }
    return index == inputs.length ? owners : null;
  }

  void _checkHistoryOwners(Set<String> inputs) {
    const invalid = FormatException('Cannot verify task context ownership');
    if (_history.length != _historyOwners.length) throw invalid;
    final pending = <String, String>{};
    for (final (index, row) in _history.indexed) {
      final owner = _historyOwners[index];
      if (owner == null || (owner.isNotEmpty && !inputs.contains(owner))) {
        throw invalid;
      }
      if (row['role'] == 'tool') {
        if (pending.remove(row['tool_call_id']) != owner) throw invalid;
        continue;
      }
      if (pending.isNotEmpty) throw invalid;
      if (row['tool_calls'] case final calls?) {
        if (row['role'] != 'assistant' || calls is! List) throw invalid;
        for (final call in calls) {
          final id = call is Map ? call['id'] : null;
          if (id is! String || id.isEmpty || pending.containsKey(id)) {
            throw invalid;
          }
          pending[id] = owner;
        }
      }
    }
    if (pending.isNotEmpty) throw invalid;
  }

  void _deleteTaskRecords(Set<String> inputIds, Set<String> planIds) {
    if (_disposed ||
        _busy ||
        _activeMessageId != null ||
        _compacting.value ||
        organizingMemory ||
        _liveFlows.isNotEmpty ||
        _pendingGuidance.isNotEmpty) {
      throw const FormatException('Conversation is active');
    }
    final inputs = <String>{};
    final removed = <String>{};
    final ids = <String>{};
    const invalid = FormatException('Cannot verify task record ownership');
    for (final row in _messages) {
      if (row.id.isEmpty || !ids.add(row.id)) throw invalid;
      final parent = row.flowInputId;
      if (parent != null && !inputs.contains(parent)) throw invalid;
      if (row.role == 'assistant' &&
          parent == null &&
          inputs.isNotEmpty &&
          !row.processEvents.any(
            (event) => event.toolName == 'agent_reports',
          )) {
        throw invalid;
      }
      if (row.role == 'user') {
        if (inputIds.contains(row.id)) {
          if (parent != null || row.toolName == 'capture_device_camera') {
            throw invalid;
          }
          removed.add(row.id);
        }
        inputs.add(row.id);
      }
      if (removed.contains(parent)) removed.add(row.id);
    }
    if (inputIds.isEmpty || !inputs.containsAll(inputIds)) throw invalid;
    for (final row in _messages) {
      for (final link in [?row.previousReplyId, ?row.nextReplyId]) {
        if (removed.contains(row.id) != removed.contains(link)) throw invalid;
      }
    }
    _checkHistoryOwners(inputs);
    if (planIds.isNotEmpty) {
      final links = TaskPlanLinks(_messages, _taskPlan);
      final allowed = {
        for (final id in inputIds)
          for (final p in links.plansFor(id))
            if (!p.tasks.any((t) => t.status == 'running')) p.groupId,
      };
      if (!allowed.containsAll(planIds)) {
        throw const FormatException('Cannot verify linked plan');
      }
    }
    var next = _taskPlan;
    for (final id in planIds) {
      next = next.deleteGroup(id, expectedRevision: next.revision);
    }
    final history = <Map<String, Object?>>[];
    final owners = <String?>[];
    for (final (i, owner) in _historyOwners.indexed) {
      if (removed.contains(owner)) continue;
      history.add(_history[i]);
      owners.add(owner);
    }
    // Compact actions duplicate the rolling summary in both manual and
    // inline timelines. Do not leave a searchable copy in surviving replies.
    bool summary(AiProcessingStep? step) =>
        step?.name == 'compact_context' && step!.succeeded;
    bool summaryEvent(AiProcessEvent event) => summary(event.action);
    final messages = <AiMessage>[];
    for (final row in _messages) {
      if (removed.contains(row.id)) continue;
      if (!row.processingSteps.any(summary) &&
          !row.processEvents.any(summaryEvent)) {
        messages.add(row);
      } else if (row.role != 'compaction') {
        messages.add(
          row.copyWith(
            processingSteps: row.processingSteps
                .where((s) => !summary(s))
                .toList(),
            processEvents: row.processEvents
                .where((e) => !summaryEvent(e))
                .toList(),
          ),
        );
      }
    }
    // Everything above is validation or staging. Never publish half a delete.
    _taskPlan = next;
    _hiddenTaskInputs.removeAll(removed);
    _messages
      ..clear()
      ..addAll(messages);
    _activeProcessingSteps.removeWhere(summary);
    _activeProcessEvents.removeWhere(summaryEvent);
    _history
      ..clear()
      ..addAll(history);
    _historyOwners
      ..clear()
      ..addAll(owners);
    _historyBreakdown = null;
    // A rolling summary cannot be redacted by message ID. A stopped
    // compaction also owns a frozen copy of the old context.
    _setContextSummary('');
    _lastCompaction = null;
    _stoppedCompaction = null;
    _lastModelUsage = null;
    _resetTurnMemory();
    if (removed.contains(_latestHumanApprovalInput?.id)) {
      _latestHumanApprovalInput = null;
    }
    if (removed.contains(_stoppedMessageId) ||
        removed.contains(_stoppedFlow?.input.id) ||
        planIds.contains(
          _stoppedFlow?.schedule?.group ?? _stoppedFlow?.planGroup,
        )) {
      _stoppedMessageId = null;
      _stoppedFlow = null;
    }
    if (removed.contains(_lastSettledReplyId)) {
      _lastSettledReplyId = _messages.reversed
          .where((m) => m.role == 'assistant')
          .firstOrNull
          ?.id;
      _error = null;
      _activeProcessingSteps.clear();
      _activeRetries.clear();
      _activeProcessEvents.clear();
      _forkStreamingContent = '';
    }
    _notify();
  }
}
