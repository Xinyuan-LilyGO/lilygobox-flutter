part of 'agent_workspace_provider.dart';

/// 持久化会话快照；回收站不持有运行中的状态对象。
class AiRecycledAgent {
  AiRecycledAgent({
    required Map<String, dynamic> record,
    required this.deletedAt,
    this.position,
    this.connections = const [],
  }) : id = record['id'] as String,
       title = record['title'] as String,
       task = record['task'] as String,
       parentId = record['parentId'] as String?,
       _isolated =
           (record['conversation'] as Map?)?['@recycledConversation'] != null,
       _roleplayFingerprint = _readRoleplayFingerprint(record),
       _speechModelIds = _readSpeechModelIds(record['conversation']),
       _record = jsonEncode(record);
  final String _record;
  final bool _isolated;
  Map<String, dynamic> get record =>
      jsonDecode(_record) as Map<String, dynamic>;
  final DateTime deletedAt;
  final List<double>? position;
  final List<Map<String, dynamic>> connections;
  final String id;
  final String title;
  final String task;
  final String? parentId;
  final String? _roleplayFingerprint;
  final Set<String> _speechModelIds;

  static Set<String> _readSpeechModelIds(Object? conversation) => {
    if (conversation case {'speechVoice': {'modelId': final String id}}) id,
    if (conversation case {'speechRecognitionId': final String id}) id,
  };

  static String? _readRoleplayFingerprint(Map<String, dynamic> record) {
    final conversation = record['conversation'];
    if (conversation case {'roleplay': {'binding': {'card': final Map card}}}) {
      try {
        return AiRoleplayCard.fromSnapshot(card).templateFingerprint;
      } on FormatException {
        return null;
      } on TypeError {
        return null;
      }
    }
    return null;
  }

  AiRecycledAgent _withoutRoleplay() {
    final updated = record;
    (updated['conversation'] as Map).remove('roleplay');
    return AiRecycledAgent(
      record: updated,
      deletedAt: deletedAt,
      position: position,
      connections: connections,
    );
  }

  AiRecycledAgent _withoutSpeechModels(Map<String, SpeechModel> models) {
    final updated = record;
    final conversation = updated['conversation'] as Map;
    if (conversation['speechVoice'] case {'modelId': final String id}
        when models[id]?.kind == .synthesis) {
      conversation.remove('speechVoice');
      conversation.remove('speechSynthesisPaused');
      conversation.remove('speechAutoPlay');
    }
    if (conversation['speechRecognitionId'] case final String id
        when models[id]?.kind == .recognition) {
      conversation.remove('speechRecognitionId');
      conversation.remove('speechRecognitionPaused');
      conversation.remove('speechContinuousRecognition');
      conversation.remove('speechContinuousPaused');
      conversation.remove('speechVoiceInterrupt');
      conversation.remove('speechWakeWords');
      conversation.remove('speechIdleTimeoutSeconds');
      conversation.remove('speechRecognitionDenoise');
      conversation.remove('speechRecognitionEchoCancellation');
    }
    return AiRecycledAgent(
      record: updated,
      deletedAt: deletedAt,
      position: position,
      connections: connections,
    );
  }

  Map<String, Object?> toJson() => {
    'record': record,
    'deletedAt': deletedAt.toIso8601String(),
    'position': position,
    'connections': connections,
  };
  Map<String, Object?> toStorage() => {
    'record': _record,
    'deletedAt': deletedAt.toIso8601String(),
    'position': position,
    'connections': connections,
  };
  factory AiRecycledAgent.fromJson(Map value) {
    final record = Map<String, dynamic>.from(value['record'] as Map);
    if (record['id'] is! String ||
        !RegExp(r'^\d+-\d+$').hasMatch(record['id'] as String) ||
        record['title'] is! String ||
        record['task'] is! String ||
        record['conversation'] is! Map) {
      throw const FormatException('Invalid recycled agent');
    }
    return AiRecycledAgent(
      record: record,
      deletedAt: DateTime.parse(value['deletedAt'] as String),
      position: (value['position'] as List?)
          ?.map((v) => (v as num).toDouble())
          .toList(),
      connections: (value['connections'] as List? ?? [])
          .map((v) => Map<String, dynamic>.from(v as Map))
          .toList(),
    );
  }
}

extension AiAgentRecycleBin on AiWorkspaceProvider {
  List<AiRecycledAgent> get recycledAgents =>
      _recycledAgentsCache ??= List.unmodifiable(
        [..._recycledAgents]
          ..sort((a, b) => b.deletedAt.compareTo(a.deletedAt)),
      );
  int get recycleRetentionDays => _recycleRetentionDays;
  bool get recycleBusy => _recycleOperation;
  bool get canRecycleUnavailable =>
      !_disposed &&
      !_restoreFailed &&
      !_restoring &&
      !_recycleOperation &&
      _retryingAgents.isEmpty &&
      main.storage != null;
  Future<void>? get pendingRecycleRestore => _recycleRestoreDone?.future;
  DateTime? recycleExpiry(AiRecycledAgent entry) => _recycleRetentionDays == 0
      ? null
      : entry.deletedAt.add(Duration(days: _recycleRetentionDays));

  Future<void> _restoreRecycleState(Map data) async {
    _recycleRetentionDays = switch (data['recycleRetentionDays']) {
      0 => 0,
      7 => 7,
      90 => 90,
      _ => 30,
    };
    final seen = <String>{};
    final restored = <AiRecycledAgent>[];
    final slice = Stopwatch()..start();
    for (final raw in data['recycleBin'] as List? ?? []) {
      if (slice.elapsedMilliseconds >= 8) {
        await Future<void>.delayed(Duration.zero);
        if (_disposed) return;
        slice.reset();
      }
      final entry = AiRecycledAgent.fromJson(raw as Map);
      if (!seen.add(entry.id)) {
        throw const FormatException('Duplicate recycled agent');
      }
      restored.add(entry);
    }
    _replaceRecycledAgents(restored);
  }

  List<AiRecycledAgent> _recycleEntries(Set<String> ids) {
    final hasActive = ids.any(_topologyAgents.containsKey);
    final graph = hasActive
        ? _snapshotGraph(_topologyAgents.keys.toSet())
        : null;
    final edgesById = <String, List<Map<String, dynamic>>>{};
    final edges = graph == null
        ? _unavailableLinks
        : graph.edges.followedBy(_unavailableLinks);
    for (final edge in edges) {
      for (final id in [edge.fromId, edge.toId]) {
        if (ids.contains(id)) {
          (edgesById[id] ??= []).add({
            'fromId': edge.fromId,
            'toId': edge.toId,
          });
        }
      }
    }
    final now = DateTime.now();
    return [
      for (final id in ids)
        AiRecycledAgent(
          record: _unavailable.containsKey(id)
              ? {
                  ..._protectedRecord(_unavailable[id]!),
                  'conversation': {'@recycledConversation': id},
                }
              : !find(id)!.conversationLoaded
              ? {
                  ..._snapshotSession(find(id)!, graph!.parents[id]),
                  'conversation': {'@recycledConversation': id},
                }
              : _snapshotSession(find(id)!, graph!.parents[id]),
          deletedAt: now,
          position: (_unavailablePositions[id] ?? canvasPositions[id])
              ?.toList(),
          connections: edgesById[id] ?? const [],
        ),
    ];
  }

  /// 故障卡与正常卡混选时，先在同一事务中交接原文引用，再发布画布变化。
  /// 尚未选中的下级跳过被移除的祖先，不能随损坏的会话一起进入回收站。
  Future<void> recycleCanvasNodes(Set<String> ids) async {
    _ensureWritable();
    if (!canRecycleUnavailable) return;
    final isolated = ids.where(_unavailable.containsKey).toSet();
    if (isolated.isEmpty) {
      removeMany(ids);
      return;
    }
    final storage = main.storage;
    if (storage == null) throw StateError('Storage unavailable');
    final done = _canvasRecycleDone = Completer<void>();
    _recycleOperation = true;
    _recycleChanged();
    final released = <String>[];
    try {
      await _lastSave;
      if (_disposed) return;
      final selected = ids
          .where((id) => isolated.contains(id) || find(id) != null)
          .toSet();
      final active = selected.difference(isolated);
      final entries = _recycleEntries(selected);
      final remaining = <String, Map<String, Object?>>{};
      for (final entry in _unavailable.entries) {
        if (selected.contains(entry.key)) continue;
        final record = _protectedRecord(entry.value);
        var parent = record['parentId'] as String?;
        if (!selected.contains(parent)) continue;
        while (parent != null && selected.contains(parent)) {
          parent =
              _unavailable[parent]?['parentId'] as String? ??
              find(parent)?.parentId;
        }
        if (parent != null && parent != 'main' && !_savedEndpoint(parent)) {
          parent = null;
        }
        remaining[entry.key] = {
          ...record,
          'parentId': parent,
          'kind': parent == null
              ? AiWorkspaceKind.primary.name
              : AiWorkspaceKind.permanent.name,
        };
        if (!_unavailable.containsKey(parent)) released.add(entry.key);
      }
      final parents = active.isEmpty
          ? const <String, String?>{}
          : _parentsAfterDeletion(active);
      final workflow = _workflowForStorage(retainDirtyConversations: true);
      final records = workflow['sessions'] as List<Map<String, Object?>>;
      records.removeWhere((record) => selected.contains(record['id']));
      for (final record in records) {
        final id = record['id'] as String;
        if (remaining[id] case final replacement?) {
          record.addAll(replacement);
        } else if (parents.containsKey(id) &&
            record['parentId'] != parents[id]) {
          record['parentId'] = parents[id];
          record['kind'] = parents[id] == null
              ? AiWorkspaceKind.primary.name
              : AiWorkspaceKind.permanent.name;
        }
      }
      (workflow['connections'] as List).removeWhere(
        (edge) =>
            selected.contains(edge['fromId']) ||
            selected.contains(edge['toId']),
      );
      workflow['canvas'] = Map.of(_canvasForStorage)
        ..removeWhere((id, _) => selected.contains(id));
      if (selected.contains(_selectedId)) workflow['selectedId'] = null;
      (workflow['recycleBin'] as List<Map<String, Object?>>).addAll(
        entries.map((entry) => entry.toStorage()),
      );
      await storage.saveWorkflow(workflow);
      if (_disposed) return;
      _unavailable.addAll(remaining);
      _unavailable.removeWhere((id, _) => isolated.contains(id));
      _unavailablePositions.removeWhere((id, _) => isolated.contains(id));
      _retryFailedAgents.removeAll(isolated);
      canvasPositions = Map.of(canvasPositions)
        ..removeWhere((id, _) => selected.contains(id));
      // 提交期间若其他操作已回收同一张正常卡，保留更新的快照，不能重复登记。
      _replaceRecycledAgents([
        ..._recycledAgents,
        for (final entry in entries)
          if (isolated.contains(entry.id) || find(entry.id) != null) entry,
      ]);
      _removeActive(active);
      _unavailableLinks.removeWhere(
        (edge) =>
            selected.contains(edge.fromId) || selected.contains(edge.toId),
      );
      // 回收站现在持有原文引用，旧的纯活动卡快照不再适用于这一版拓扑。
      _invalidateRecycleHistory();
      _saveSucceeded();
    } finally {
      _canvasRecycleDone = null;
      _recycleOperation = false;
      done.complete();
      if (!_disposed) _notify();
    }
    for (final id in released) {
      await retryUnavailableAgent(id);
    }
  }

  List<AiRecycledAgent> _prepareRecycleImport(
    Map data,
    Map<String, String> mapping,
  ) {
    final entries = [
      for (final raw in data['recycleBin'] as List? ?? [])
        AiRecycledAgent.fromJson(raw as Map),
    ];
    for (final entry in entries) {
      if (entry._isolated) {
        throw const FormatException(
          'Local conversation references cannot be imported',
        );
      }
      if (mapping.containsKey(entry.id)) {
        throw const FormatException('Duplicate imported agent');
      }
      mapping[entry.id] =
          '${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';
    }
    return [
      for (final entry in entries) _remapImportedRecycledAgent(entry, mapping),
    ];
  }

  AiRecycledAgent _remapImportedRecycledAgent(
    AiRecycledAgent entry,
    Map<String, String> mapping,
  ) {
    final record = entry.record;
    record['id'] = mapping[entry.id];
    record['parentId'] = mapping[entry.parentId];
    final permissions = AiPermissions.fromJson(record.remove('permissions'));
    if (!permissions.isDefault) {
      record['permissions'] = permissions.toJson();
    }
    return AiRecycledAgent(
      record: record,
      deletedAt: entry.deletedAt,
      position: entry.position,
      connections: [
        for (final connection in entry.connections)
          if (mapping.containsKey(connection['fromId']) &&
              mapping.containsKey(connection['toId']))
            {
              'fromId': mapping[connection['fromId']],
              'toId': mapping[connection['toId']],
            },
      ],
    );
  }

  void _invalidateRecycleHistory() {
    recycleRevision++;
    for (final snapshot in _editSnapshots.toList()) {
      releaseTopologyEdit(snapshot);
    }
  }

  Future<void> _saveRecycleState({Set<String> purgeIds = const {}}) async {
    _ensureWritable();
    _saveTimer?.cancel();
    _saveTimer = null;
    await _lastSave;
    final storage = main.storage;
    if (storage == null) throw StateError('Storage unavailable');
    final dirty = Set.of(_dirtyConversations);
    try {
      final workflow = _workflowForStorage(omitRecycled: purgeIds);
      if (purgeIds.isEmpty) {
        await storage.saveWorkflow(workflow);
      } else {
        await storage.request('commitRecycle', {
          'value': workflow,
          'owners': purgeIds.toList(),
        });
      }
      _saveSucceeded();
    } catch (_) {
      _dirtyConversations.addAll(dirty);
      // 回收操作取代了待执行的保存，回滚后仍须安排一次普通快照。
      _scheduleSave();
      rethrow;
    }
  }

  Future<void> restoreRecycledAgent(String id) => restoreRecycledAgents([id]);

  Future<void> restoreRecycledAgents(Iterable<String> ids) async {
    await initialized;
    _ensureWritable();
    if (_disposed || _recycleOperation) return;
    final selected = ids.toSet();
    final pending = {
      for (final entry in _recycledAgents)
        if (selected.contains(entry.id) &&
            find(entry.id) == null &&
            !_unavailable.containsKey(entry.id))
          entry.id: entry,
    };
    if (pending.isEmpty) return;
    final done = _recycleRestoreDone = Completer<void>();
    _recycleOperation = true;
    _recycleChanged();
    final staged = <AiAgentWorkspace>[];
    final isolated = <String, Map<String, Object?>>{};
    final snapshots = <Map<String, Object?>>[];
    final positions = <String, List<double>>{};
    var published = false;
    try {
      final ordered = <AiRecycledAgent>[];
      final visited = <String>{};
      for (final entry in pending.values) {
        final chain = <AiRecycledAgent>[];
        AiRecycledAgent? current = entry;
        while (current != null && visited.add(current.id)) {
          chain.add(current);
          current = pending[current.parentId];
        }
        ordered.addAll(chain.reversed);
      }
      final earlier = <String>{};
      final slice = Stopwatch()..start();
      for (final entry in ordered) {
        if (slice.elapsedMilliseconds >= 8) {
          await Future<void>.delayed(Duration.zero);
          slice.reset();
        }
        if (_disposed) return;
        if (entry._isolated) {
          // 先原样交还会话引用，提交后按普通故障卡重读。仍不可读也能回到画布。
          final parent = entry.parentId;
          final linked =
              parent != null &&
              (parent == 'main' ||
                  earlier.contains(parent) ||
                  _savedEndpoint(parent));
          isolated[entry.id] = {
            ...entry.record,
            'parentId': linked ? parent : null,
            'kind': linked
                ? AiWorkspaceKind.permanent.name
                : AiWorkspaceKind.primary.name,
            'conversation': {'@conversation': entry.id},
          };
        } else {
          final session = await _prepareRecycledAgent(entry);
          staged.add(session);
          if (_disposed) return;
          snapshots.add(
            _sessionForStorage(
              session,
              session.assistant.snapshotWorkspaceConversation(),
            ),
          );
        }
        earlier.add(entry.id);
        if (entry.position case final position?) {
          positions[entry.id] = List.of(position);
        }
      }
      await Future<void>.delayed(Duration.zero);
      await _lastSave;
      if (_disposed) return;
      final storage = main.storage;
      if (storage == null) throw StateError('Storage unavailable');

      void restoreParent(AiAgentWorkspace session, Set<String> earlier) {
        final parentId = pending[session.id]!.parentId;
        session.parentId =
            earlier.contains(parentId) || find(parentId)?.closed == false
            ? parentId
            : null;
        session.kind = session.parentId == null
            ? AiWorkspaceKind.primary
            : AiWorkspaceKind.permanent;
        earlier.add(session.id);
      }

      earlier.clear();
      for (final (index, session) in staged.indexed) {
        restoreParent(session, earlier);
        snapshots[index]['parentId'] = session.parentId;
        snapshots[index]['kind'] = session.kind.name;
      }
      earlier.addAll(isolated.keys);
      final existingLinks = _unavailableLinks.map((edge) => edge.id).toSet();
      final edges = <String, AiTaskConnection>{};
      for (final entry in ordered) {
        for (final connection in entry.connections) {
          final from = connection['fromId'] as String;
          final to = connection['toId'] as String;
          if (from == to ||
              !(earlier.contains(from) || _savedEndpoint(from)) ||
              !(earlier.contains(to) || _savedEndpoint(to))) {
            continue;
          }
          final key = _connectionId(from, to);
          if (_supplementalConnections.containsKey(key) ||
              existingLinks.contains(key) ||
              edges.containsKey(key)) {
            continue;
          }
          final ends = [from, to]..sort();
          edges[key] = AiTaskConnection(
            id: key,
            fromId: ends.first,
            toId: ends.last,
            isHierarchy: false,
          );
        }
      }
      final dirty = Set<String>.of(_dirtyConversations);
      try {
        final workflow = _workflowForStorage(omitRecycled: earlier);
        (workflow['sessions'] as List<Map<String, Object?>>)
          ..addAll(snapshots)
          ..addAll(isolated.values);
        workflow['canvas'] = {..._canvasForStorage, ...positions};
        (workflow['connections'] as List<Map<String, String>>).addAll([
          for (final edge in edges.values)
            {'fromId': edge.fromId, 'toId': edge.toId},
        ]);
        // 未加载的沟通线仅供显示，不能让它改变活动卡的实际从属关系。
        if (isolated.isEmpty && _unavailable.isEmpty) {
          normalizeWorkflowData(workflow);
        }
        await storage.saveWorkflow(workflow);
      } catch (_) {
        _dirtyConversations.addAll(dirty);
        rethrow;
      }
      if (_disposed) return;

      earlier.clear();
      for (final session in staged) {
        restoreParent(session, earlier);
        _register(session, synchronize: false);
        _dirtyConversations.remove(session.id);
      }
      published = true;
      _unavailable.addAll(isolated);
      earlier.addAll(isolated.keys);
      for (final id in isolated.keys) {
        if (positions[id] case final position?) {
          _unavailablePositions[id] = position;
        }
      }
      for (final edge in edges.values) {
        if (_unavailable.containsKey(edge.fromId) ||
            _unavailable.containsKey(edge.toId)) {
          _unavailableLinks.add(edge);
        } else {
          _supplementalConnections.putIfAbsent(edge.id, () => edge);
        }
      }
      _pruneConnections();
      canvasPositions.addAll(positions);
      _replaceRecycledAgents(
        _recycledAgents.where((entry) => !earlier.contains(entry.id)),
      );
      _invalidateRecycleHistory();
    } finally {
      if (!published) {
        for (final session in staged) {
          session.assistant.dispose();
        }
      }
      _recycleRestoreDone = null;
      _recycleOperation = false;
      done.complete();
      _notify();
    }
    for (final entry in isolated.entries) {
      if (!isolated.containsKey(entry.value['parentId'])) {
        await retryUnavailableAgent(entry.key);
      }
    }
  }

  Future<AiAgentWorkspace> _prepareRecycledAgent(AiRecycledAgent entry) async {
    final assistant = main.forkForWorkspace();
    try {
      final raw = main.storage != null && !entry._isolated
          ? Map<String, dynamic>.from(
              await main.storage!.request('expandValue', {
                    'value': entry.record,
                  })
                  as Map,
            )
          : entry.record;
      if (_disposed) {
        assistant.dispose();
        throw StateError('Workspace is closed');
      }
      final conversation = Map<String, dynamic>.from(
        raw['conversation'] as Map,
      );
      final serviceId = conversation['serviceId'] as String;
      final model = conversation['model'] as String;
      final service = main.services.where((s) => s.id == serviceId).firstOrNull;
      if (service != null &&
          service.models.contains(model) &&
          main.hasServiceKey(serviceId)) {
        await assistant.selectModel(serviceId, model);
        final effort = AiReasoningEffort.values
            .where((e) => e.name == conversation['effort'])
            .firstOrNull;
        if (effort != null) await assistant.setReasoningEffort(effort);
        final speed = assistant.processingSpeeds
            .where((e) => e.name == conversation['processingSpeed'])
            .firstOrNull;
        if (speed != null) await assistant.setProcessingSpeed(speed);
      } else {
        assistant.markWorkspaceSelectionUnavailable(
          serviceId: serviceId,
          model: model,
        );
      }
      assistant.setPermissions(AiPermissions.fromJson(raw['permissions']));
      assistant.restoreWorkspaceConversation(conversation);
      if (raw.containsKey('workspacePause')) {
        assistant.restoreWorkspacePauseState(raw['workspacePause']);
      }
      for (final kind in SpeechModelKind.values) {
        final deviceId = assistant.speechBindings.hardwareIdFor(kind);
        if (deviceId != null && speechHardwareOwner(kind, deviceId) != null) {
          assistant.setSpeechBindings(
            assistant.speechBindings.withHardwareIdFor(kind, null),
          );
        }
      }
      return AiAgentWorkspace(
        id: entry.id,
        title: entry.title,
        task: entry.task,
        firstAutoName: raw['firstAutoName'] == true,
        firstDialogueSeen: raw['firstDialogueSeen'] == true,
        assistant: assistant,
        createdAt: DateTime.parse(raw['createdAt'] as String),
        kind: AiWorkspaceKind.primary,
      );
    } catch (_) {
      assistant.dispose();
      rethrow;
    }
  }

  Future<void> permanentlyDeleteRecycledAgents(Iterable<String> ids) async {
    await initialized;
    await _purgeRecycled(ids.toSet());
  }

  Future<void> _purgeRecycled(Set<String> ids) async {
    if (_disposed || _recycleOperation) return;
    final removing = {
      for (final entry in _recycledAgents)
        if (ids.contains(entry.id)) entry.id,
    };
    if (removing.isEmpty) return;
    _recycleOperation = true;
    _recycleChanged();
    try {
      await _saveRecycleState(purgeIds: removing);
      _replaceRecycledAgents(
        _recycledAgents.where((entry) => !removing.contains(entry.id)),
      );
      _purgedAgentIds.addAll(removing);
      _invalidateRecycleHistory();
    } finally {
      _recycleOperation = false;
      if (_dirtyConversations.isNotEmpty) _scheduleSave();
      if (!_disposed) _recycleChanged();
    }
  }

  Future<void> _purgeExpiredSafely() async {
    try {
      await purgeExpiredRecycledAgents();
    } catch (error) {
      // 回收站维护失败不能导致初始化中断或后续聊天无法保存。
      _saveFailed(error);
    }
  }

  Future<void> purgeExpiredRecycledAgents({DateTime? now}) async {
    if (_restoring || _restoreFailed || _recycleRetentionDays == 0) return;
    final instant = now ?? DateTime.now();
    await _purgeRecycled({
      for (final e in _recycledAgents)
        if (!recycleExpiry(e)!.isAfter(instant)) e.id,
    });
  }

  Future<void> setRecycleRetentionDays(int days) async {
    await initialized;
    if (![0, 7, 30, 90].contains(days) || _recycleOperation) return;
    final previous = _recycleRetentionDays;
    _recycleRetentionDays = days;
    try {
      await _saveRecycleState();
    } catch (_) {
      _recycleRetentionDays = previous;
      rethrow;
    }
    await purgeExpiredRecycledAgents();
    _notify();
  }
}
