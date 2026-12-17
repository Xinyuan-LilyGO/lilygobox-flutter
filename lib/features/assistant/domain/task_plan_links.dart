import 'dart:convert';

import 'models.dart';
import 'task_plan.dart';

/// Resolve only explicit links, never titles or the position of a message.
class TaskPlanLinks {
  final _plans = <String, Map<String, TaskPlan>>{};
  final _owners = <String, Set<String>>{};
  final _created = <String, String>{};
  final _uncertain = <String>{};
  bool _incomplete = false;

  TaskPlanLinks(List<AiMessage> messages, TaskPlan plan) {
    final groups = {for (final g in plan.groups) g.groupId: g};
    final roots = <String, String>{};
    for (final m in messages) {
      if (m.role == 'user') {
        final parent = m.flowInputId;
        if (parent == null) {
          roots[m.id] = m.id;
        } else if (roots[parent] case final root?) {
          roots[m.id] = root;
        }
        continue;
      }
      if (m.role != 'assistant') continue;
      final root = roots[m.flowInputId];
      for (final step in m.processingSteps) {
        if (step.name != 'manage_tasks' || !step.succeeded) continue;
        Object? result;
        try {
          result = jsonDecode(step.output);
        } on FormatException {
          result = null;
        }
        if (result case {'groupId': final String id, 'revision': int _}) {
          final group = groups[id];
          if (group == null) continue;
          if (root == null) {
            _uncertain.add(id);
            continue;
          }
          (_plans[root] ??= {})[id] = group;
          (_owners[id] ??= {}).add(root);
          // Group IDs use the revision of creation, not the later scheduler
          // revision returned when the first task was started.
          final revision = step.arguments['revision'];
          final ops = step.arguments['operations'];
          if (revision is int &&
              id == 'g${revision + 1}' &&
              ops is List &&
              ops.any((op) => op is Map && op['op'] == 'create') &&
              group.history.any(
                (entry) => entry.startsWith('v${revision + 1} AI create '),
              )) {
            _created[id] = root;
          }
        } else {
          // A truncated success might have mutated an otherwise exclusive plan.
          final target = step.arguments['groupId'];
          if (target is String) {
            _uncertain.add(target);
          } else {
            _incomplete = true;
          }
        }
      }
    }
  }

  List<TaskPlan> plansFor(String rootInputId) =>
      _plans[rootInputId]?.values.toList(growable: false) ?? const [];
  Set<String> deletableFor(String rootInputId) => {
    if (!_incomplete)
      for (final group in plansFor(rootInputId))
        if (_created[group.groupId] == rootInputId &&
            _owners[group.groupId]?.length == 1 &&
            !_uncertain.contains(group.groupId) &&
            !group.tasks.any((t) => t.status == 'running'))
          group.groupId,
  };
}
