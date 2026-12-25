const maxTaskOperationsPerBatch = 100;
const _maxHistory = 100;
const _statuses = {
  'pending',
  'running',
  'paused',
  'interrupted',
  'blocked',
  'completed',
  'cancelled',
  'failed',
};

String _text(Object? value, int limit, {bool optional = false}) {
  if (value is! String ||
      value.length > limit ||
      (!optional && value.trim().isEmpty)) {
    throw FormatException('Expected text of at most $limit characters');
  }
  return value.trim();
}

int _number(Object? value, int max) {
  if (value is! int || value < 0 || value > max) {
    throw FormatException('Expected integer from 0 to $max');
  }
  return value;
}

List _list(Object? value, [int? limit]) {
  if (value is! List) throw const FormatException('Expected list');
  if (limit != null && value.length > limit) {
    throw FormatException('Expected list of at most $limit items');
  }
  return value;
}

List<String> _ids(Object? value) {
  final ids = _list(value).map((v) => _text(v, 64)).toList();
  if (ids.toSet().length != ids.length) {
    throw const FormatException('Duplicate task reference');
  }
  return List.unmodifiable(ids);
}

bool _flag(Object? value) {
  if (value is! bool) throw const FormatException('Expected boolean');
  return value;
}

final class PlanTask {
  PlanTask._(Map data)
    : id = _text(data['id'], 64),
      title = _text(data['title'], 200),
      note = _text(data['note'], 2000, optional: true),
      priority = _number(data['priority'], 2),
      dependencies = _ids(data['dependencies']),
      status = _text(data['status'], 16),
      _retrying = data['retrying'] == true && data['status'] == 'pending',
      _userStopped = _flag(data['userStopped']) {
    if (status != data['status'] ||
        !_statuses.contains(status) ||
        (_userStopped && !_stopped(status))) {
      throw FormatException('Invalid status for $id');
    }
  }

  final String id, title, note, status;
  final int priority;
  final bool _userStopped, _retrying;
  bool get needsRetry =>
      status == 'blocked' || status == 'failed' || status == 'interrupted';
  final List<String> dependencies;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'note': note,
    'priority': priority,
    'status': status,
    'dependencies': dependencies,
    'userStopped': _userStopped,
    if (_retrying) 'retrying': true,
  };
}

bool _stopped(Object? status) => status == 'paused' || status == 'cancelled';

final class TaskPlan {
  const TaskPlan.empty()
    : manualOrder = false,
      revision = 0,
      tasks = const [],
      history = const [],
      groupId = 'legacy',
      groupTitle = '',
      otherGroups = const [];

  // Only the current group owns the directory. Its entries are flat, immutable
  // snapshots; switching groups never copies the underlying tasks.
  final String groupId, groupTitle;
  final bool manualOrder;
  final List<TaskPlan> otherGroups;
  bool get finished =>
      tasks.isNotEmpty &&
      tasks.every((t) => t.status == 'completed' || t.status == 'cancelled');
  Iterable<TaskPlan> get groups sync* {
    if (tasks.isNotEmpty) yield this;
    yield* otherGroups;
  }

  TaskPlan._view(
    TaskPlan source,
    this.revision,
    this.groupId,
    this.groupTitle,
    this.otherGroups,
  ) : manualOrder = source.manualOrder,
      tasks = source.tasks,
      history = source.history;

  TaskPlan _flat(int version) =>
      TaskPlan._view(this, version, groupId, groupTitle, const []);

  TaskPlan selectGroup(String? id) {
    if (id == null || id == groupId) return this;
    final target = otherGroups.where((g) => g.groupId == id).firstOrNull;
    if (target == null) throw const FormatException('Unknown plan group');
    return TaskPlan._view(
      target,
      revision,
      id,
      target.groupTitle,
      List.unmodifiable([
        if (tasks.isNotEmpty) _flat(revision),
        for (final g in otherGroups)
          if (g != target) g._flat(revision),
      ]),
    );
  }

  TaskPlan _newGroup(String title) => TaskPlan._view(
    const TaskPlan.empty(),
    revision,
    'g${revision + 1}',
    _text(title, 120),
    List.unmodifiable([for (final g in groups) g._flat(revision)]),
  );

  TaskPlan renameGroup(
    String id,
    String title, {
    required int expectedRevision,
  }) {
    _checkDirectoryRevision(expectedRevision);
    final renamed = _text(title, 120);
    final all = groups.toList();
    final index = all.indexWhere((group) => group.groupId == id);
    if (index < 0) throw const FormatException('Unknown plan group');
    final target = all[index];
    all[index] = TaskPlan._view(
      target,
      revision + 1,
      target.groupId,
      renamed,
      const [],
    );
    return _directoryResult(all, revision + 1, groupId);
  }

  // A group may exceed the per-tool operation limit. Commit it as one edit.
  TaskPlan cancelGroup(String id, {required int expectedRevision}) {
    _checkDirectoryRevision(expectedRevision);
    final all = groups.toList();
    final index = all.indexWhere((group) => group.groupId == id);
    if (index < 0) throw const FormatException('Unknown plan group');
    final target = all[index];
    final changes = [...target.history, 'v${revision + 1} user cancel group'];
    if (changes.length > _maxHistory) changes.removeAt(0);
    final cancelled = TaskPlan._(
      revision + 1,
      [
        for (final task in target.tasks)
          if (task.status == 'completed' || task.status == 'cancelled')
            task
          else
            PlanTask._({
              ...task.toJson(),
              'status': 'cancelled',
              'userStopped': true,
            }),
      ],
      changes,
      manualOrder: target.manualOrder,
    );
    all[index] = TaskPlan._view(
      cancelled, revision + 1, id, target.groupTitle, const [],
    );
    return _directoryResult(all, revision + 1, groupId);
  }

  TaskPlan deleteGroup(String id, {required int expectedRevision}) {
    _checkDirectoryRevision(expectedRevision);
    final all = groups.toList();
    final removed = all.indexWhere((group) => group.groupId == id);
    if (removed < 0) throw const FormatException('Unknown plan group');
    all.removeAt(removed);
    final nextRevision = revision + 1;
    if (all.isEmpty) {
      return TaskPlan._view(
        const TaskPlan.empty(),
        nextRevision,
        'legacy',
        '',
        const [],
      );
    }
    return _directoryResult(
      all,
      nextRevision,
      groupId == id ? all.first.groupId : groupId,
    );
  }

  void _checkDirectoryRevision(int expectedRevision) {
    if (expectedRevision != revision || revision >= 9007199254740991) {
      throw FormatException('Revision conflict: current revision $revision');
    }
  }

  TaskPlan _directoryResult(
    List<TaskPlan> all,
    int nextRevision,
    String preferredId,
  ) {
    final index = all.indexWhere((group) => group.groupId == preferredId);
    final currentIndex = index < 0 ? 0 : index;
    final current = all[currentIndex];
    return TaskPlan._view(
      current,
      nextRevision,
      current.groupId,
      current.groupTitle,
      List.unmodifiable([
        for (final (i, group) in all.indexed)
          if (i != currentIndex) group._flat(nextRevision),
      ]),
    );
  }

  TaskPlan pauseInterrupted() {
    if (!groups.any((g) => g.tasks.any((t) => t.status == 'running'))) {
      return this;
    }
    final nextRevision = revision + 1;
    final restored = <TaskPlan>[];
    for (final group in groups) {
      final changes = [...group.history];
      final items = [
        for (final task in group.tasks)
          if (task.status == 'running')
            PlanTask._({...task.toJson(), 'status': 'interrupted'})
          else
            task,
      ];
      for (final task in group.tasks.where((t) => t.status == 'running')) {
        changes.add('v$nextRevision system interrupt ${task.id}');
      }
      if (changes.length > _maxHistory) {
        changes.removeRange(0, changes.length - _maxHistory);
      }
      restored.add(TaskPlan._view(
        TaskPlan._(nextRevision, items, changes, manualOrder: group.manualOrder),
        nextRevision,
        group.groupId,
        group.groupTitle,
        const [],
      ));
    }
    return _directoryResult(restored, nextRevision, groupId);
  }

  TaskPlan._(
    this.revision,
    List<PlanTask> items,
    List<String> changes, {
    required this.manualOrder,
  }) : groupId = 'legacy',
       groupTitle = '',
       otherGroups = const [],
       tasks = List.unmodifiable(items),
       history = List.unmodifiable(changes) {
    _validateDependencies(tasks);
  }

  final int revision;
  final List<PlanTask> tasks;
  final List<String> history;

  factory TaskPlan.fromJson(Object? value) {
    if (value == null) return const TaskPlan.empty();
    if (value is! Map) throw const FormatException('Invalid plan');
    final current = _readGroup(value);
    if (current.groupId == 'legacy' && value['otherGroups'] == null) {
      return current._recoverLatestBatch();
    }
    final others = <TaskPlan>[];
    final ids = {current.groupId};
    final raw = value['otherGroups'] ?? const [];
    if (raw is! List) throw const FormatException('Invalid group directory');
    for (final row in raw) {
      if (row is! Map) throw const FormatException('Invalid group');
      final g = _readGroup(row);
      if (!ids.add(g.groupId) || g.tasks.isEmpty) {
        throw const FormatException('Invalid group');
      }
      others.add(g._flat(current.revision));
    }
    return TaskPlan._view(
      current,
      current.revision,
      current.groupId,
      current.groupTitle,
      List.unmodifiable(others),
    );
  }

  // Older clients appended independent batches to a single checklist. Only
  // separate an identifiable trailing batch from a finished, unrelated prefix.
  TaskPlan _recoverLatestBatch() {
    final create = RegExp(r'^v(\d+) AI create ');
    final entry = history.reversed.where(create.hasMatch).firstOrNull;
    if (entry == null) return this;
    final version = int.tryParse(create.firstMatch(entry)![1]!);
    if (version == null || version > revision) return this;
    final start = history.indexWhere((e) => e.startsWith('v$version '));
    if (start <= 0) return this;
    final batch = history
        .skip(start)
        .takeWhile((e) => e.startsWith('v$version '))
        .toList();
    final cut = tasks.length - batch.length;
    if (cut <= 0 ||
        tasks
            .take(cut)
            .any((t) => t.status != 'completed' && t.status != 'cancelled')) {
      return this;
    }
    final latest = tasks.sublist(cut);
    for (final (i, t) in latest.indexed) {
      if (batch[i] != 'v$version AI create ${t.id}: ${t.title}') return this;
    }
    final ids = latest.map((t) => t.id).toSet();
    if (tasks.any(
      (t) => t.dependencies.any((id) => ids.contains(id) != ids.contains(t.id)),
    )) {
      return this;
    }
    final old = TaskPlan._(
      revision,
      tasks.sublist(0, cut),
      history.sublist(0, start),
      manualOrder: manualOrder,
    );
    final current = TaskPlan._(
      revision,
      latest,
      history.sublist(start),
      manualOrder: manualOrder,
    );
    return TaskPlan._view(
      current,
      revision,
      'g$version',
      String.fromCharCodes(latest.first.title.runes.take(60)),
      List.unmodifiable([old]),
    );
  }

  static TaskPlan _readGroup(Map value) {
    final plan = TaskPlan._(
      _number(value['revision'], 9007199254740991),
      manualOrder: _flag(value['manualOrder'] ?? false),
      [
        for (final item in _list(value['tasks']))
          if (item is Map)
            PlanTask._({'userStopped': _stopped(item['status']), ...item})
          else
            throw const FormatException('Invalid task'),
      ],
      [
        for (final entry in _list(value['history'] ?? [], _maxHistory))
          _text(entry, 512),
      ],
    );
    return TaskPlan._view(
      plan,
      plan.revision,
      _text(value['groupId'] ?? 'legacy', 64),
      _text(value['groupTitle'] ?? '', 120, optional: true),
      const [],
    );
  }

  Map<String, dynamic> toJson() => {
    'groupId': groupId,
    'groupTitle': groupTitle,
    if (manualOrder) 'manualOrder': true,
    if (otherGroups.isNotEmpty)
      'otherGroups': [for (final g in otherGroups) g.toJson()],
    'revision': revision,
    'tasks': tasks.map((t) => t.toJson()).toList(),
    'history': history,
  };

  PlanTask? get blocker => tasks.where((t) => t.needsRetry).firstOrNull;
  bool get waitingAtBreakpoint =>
      tasks.any((t) => t.status == 'paused' && t._userStopped) &&
      !tasks.any((t) => t.status == 'running') &&
      nextReady == null;

  PlanTask? get nextReady {
    if (blocker != null) return null;
    final done = {
      for (final t in tasks)
        if (t.status == 'completed') t.id,
    };
    // A retried step must succeed before unrelated steps may run.
    final retry = tasks.where((t) => t._retrying).firstOrNull;
    PlanTask? best;
    for (final t in tasks) {
      if (t.status == 'paused' && t._userStopped) break;
      if (retry != null && t != retry) continue;
      if (t.status == 'pending' &&
          (best == null || (!manualOrder && t.priority > best.priority)) &&
          t.dependencies.every(done.contains)) {
        best = t;
      }
    }
    return best;
  }

  TaskPlan apply(
    List<Map<String, dynamic>> operations, {
    required bool user,
    required int expectedRevision,
    String? groupId,
    String? newGroupTitle,
  }) {
    if (expectedRevision != revision || revision >= 9007199254740991) {
      throw FormatException('Revision conflict: current revision $revision');
    }
    if (operations.isEmpty || operations.length > maxTaskOperationsPerBatch) {
      throw const FormatException(
        'Expected 1–$maxTaskOperationsPerBatch operations',
      );
    }
    if (groupId != null && newGroupTitle != null) {
      throw const FormatException('Choose an existing group or create one');
    }
    final target = newGroupTitle == null
        ? selectGroup(groupId)
        : _newGroup(newGroupTitle);
    final draft = _Draft(target.tasks.toList(), user, revision + 1);
    final changes = [...target.history];
    for (final op in operations) {
      final description = draft.edit(op);
      changes.add('v${draft.revision} ${user ? 'user' : 'AI'} $description');
    }
    if (changes.length > _maxHistory) {
      changes.removeRange(0, changes.length - _maxHistory);
    }
    // Validate only at commit so a batch may include forward references.
    final edited = TaskPlan._(
      draft.revision,
      draft.items,
      changes,
      manualOrder:
          target.manualOrder ||
          (user && operations.any((op) => op['op'] == 'move')),
    );
    final updated = TaskPlan._view(
      edited,
      draft.revision,
      target.groupId,
      target.groupTitle,
      const [],
    );
    final promote = !user || newGroupTitle != null || tasks.isEmpty;
    final ordered = [
      if (promote) updated,
      for (final old in groups)
        if (old.groupId != target.groupId)
          old._flat(draft.revision)
        else if (!promote)
          updated,
    ]..removeWhere((g) => g.tasks.isEmpty);
    if (ordered.isEmpty) return updated;
    final first = ordered.first;
    return TaskPlan._view(
      first,
      draft.revision,
      first.groupId,
      first.groupTitle,
      List.unmodifiable(ordered.skip(1)),
    );
  }
}

void _validateDependencies(List<PlanTask> tasks) {
  final byId = {for (final task in tasks) task.id: task};
  if (byId.length != tasks.length) {
    throw const FormatException('Duplicate task id');
  }
  final visiting = <String>{}, visited = <String>{};
  // Use an explicit stack so long dependency chains do not exhaust the call stack.
  final stack = <(String, Iterator<String>)>[];
  void enter(String id) {
    final task = byId[id];
    if (task == null) throw FormatException('Missing dependency: $id');
    if (!visiting.add(id)) throw FormatException('Dependency cycle: $id');
    stack.add((id, task.dependencies.iterator));
  }

  for (final root in byId.keys) {
    if (visited.contains(root)) continue;
    enter(root);
    while (stack.isNotEmpty) {
      final (id, dependencies) = stack.last;
      if (dependencies.moveNext()) {
        if (!visited.contains(dependencies.current)) {
          enter(dependencies.current);
        }
      } else {
        stack.removeLast();
        visiting.remove(id);
        visited.add(id);
      }
    }
  }
}

const _fields = {'title', 'note', 'status', 'priority', 'dependencies'};

class _Draft {
  _Draft(this.items, this.user, this.revision);
  final List<PlanTask> items;
  final bool user;
  final int revision;
  int _serial = 0;

  String _newId() {
    String id;
    do {
      id = 't$revision-${++_serial}';
    } while (items.any((t) => t.id == id));
    return id;
  }

  int _index(String id) {
    final index = items.indexWhere((t) => t.id == id);
    if (index < 0) throw FormatException('Unknown task: $id');
    return index;
  }

  void _checkStructural(PlanTask task) {
    if (!user && task._userStopped) {
      throw FormatException('Protected task: ${task.id}');
    }
  }

  String edit(Map<String, dynamic> op) {
    final action = op['op'];
    final allowed = switch (action) {
      'create' => {..._fields, 'index'},
      'update' => _fields,
      'move' => {'index'},
      'split' => {'titles'},
      'merge' => {'ids', 'title'},
      'delete' || 'retry' => <String>{},
      _ => throw const FormatException('Unknown operation'),
    };
    if (op.keys.any((k) => k != 'op' && k != 'id' && !allowed.contains(k))) {
      throw FormatException('Unexpected field for $action');
    }
    if (action == 'merge') return _merge(op);
    final id = action == 'create' && !op.containsKey('id')
        ? _newId()
        : _text(op['id'], 64);
    if (action == 'create') {
      if (items.any((t) => t.id == id)) {
        throw FormatException('Cannot create $id');
      }
      final task = PlanTask._({
        'note': '',
        'priority': 0,
        'dependencies': [],
        'status': 'pending',
        ...op,
        'id': id,
        'userStopped': user && _stopped(op['status']),
      });
      items.insert(
        op.containsKey('index')
            ? _number(op['index'], items.length)
            : items.length,
        task,
      );
      return 'create $id: ${task.title}';
    }
    final i = _index(id);
    final task = items[i];
    if (action == 'update') {
      final fields = op.keys.where(_fields.contains).toList();
      if (fields.isEmpty) throw const FormatException('Missing update fields');
      if (!user &&
          task._userStopped &&
          (fields.any((k) => k != 'note' && k != 'status') ||
              (fields.contains('status') && op['status'] != task.status))) {
        throw FormatException('Protected task: $id');
      }
      final updated = PlanTask._({
        ...task.toJson(),
        ...op,
        if (user && fields.contains('status'))
          'userStopped': _stopped(op['status']),
      });
      items[i] = updated;
      return 'update $id: ${fields.map((k) => k == 'note' || k == 'dependencies' ? k : '$k=${updated.toJson()[k]}').join(', ')}';
    }
    _checkStructural(task);
    switch (action) {
      case 'move':
        final index = _number(op['index'], items.length - 1);
        items.removeAt(i);
        items.insert(index, task);
        return 'move $id: $i → $index';
      case 'delete':
        if (task.status == 'running') {
          throw const FormatException('Pause or cancel before deleting');
        }
        if (!user) {
          throw const FormatException(
            'Only users may delete tasks; use cancelled status',
          );
        }
        items.removeAt(i);
        return 'delete $id: ${task.title}';
      case 'retry':
        items[i] = PlanTask._({
          ...task.toJson(),
          'status': 'pending',
          'retrying': task.needsRetry,
          'userStopped': false,
        });
        return 'retry $id';
      case 'split':
        final titles = _list(op['titles']);
        if (titles.length < 2) {
          throw const FormatException('Provide at least two titles');
        }
        final parts = [
          for (final (n, title) in titles.indexed)
            PlanTask._({
              ...task.toJson(),
              'id': n == 0 ? id : _newId(),
              'title': title,
            }),
        ];
        _redirect({id}, parts.map((t) => t.id));
        items.replaceRange(i, i + 1, parts);
        return 'split $id: ${parts.length}';
      default:
        throw const FormatException('Unknown operation');
    }
  }

  String _merge(Map<String, dynamic> op) {
    final ids = _ids(op['ids']);
    if (ids.length < 2) throw const FormatException('Provide at least two ids');
    final target = op.containsKey('id') ? _text(op['id'], 64) : ids.first;
    if (!ids.contains(target)) {
      throw const FormatException('Merge target must be in ids');
    }
    final group = [for (final id in ids) items[_index(id)]];
    group.forEach(_checkStructural);
    final index = _index(target);
    final merged = PlanTask._({
      ...items[index].toJson(),
      if (op.containsKey('title')) 'title': op['title'],
      'dependencies': {for (final t in group) ...t.dependencies}
          .difference(ids.toSet())
          .toList(),
    });
    items[index] = merged;
    final removed = ids.toSet()..remove(target);
    if (user) {
      items.removeWhere((t) => removed.contains(t.id));
    } else {
      // AI merges keep every source record, including its original prerequisites.
      for (final id in removed) {
        final i = _index(id);
        items[i] = PlanTask._({...items[i].toJson(), 'status': 'cancelled'});
      }
    }
    _redirect(removed, [target]);
    return 'merge ${ids.length} → $target: ${merged.title}';
  }

  void _redirect(Set<String> oldIds, Iterable<String> replacements) {
    for (final (i, t) in items.indexed) {
      if (oldIds.contains(t.id) || !t.dependencies.any(oldIds.contains)) {
        continue;
      }
      _checkStructural(t);
      items[i] = PlanTask._({
        ...t.toJson(),
        'dependencies': {
          ...t.dependencies.where((id) => !oldIds.contains(id)),
          ...replacements,
        }.toList(),
      });
    }
  }
}
