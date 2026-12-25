import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/features/assistant/domain/task_plan.dart';

typedef Op = Map<String, dynamic>;

Op create(String id, {List<String> after = const [], int priority = 0}) => {
  'op': 'create',
  'id': id,
  'title': id,
  'dependencies': after,
  'priority': priority,
};
Op update(String id, String status) => {
  'op': 'update',
  'id': id,
  'status': status,
};
TaskPlan apply(TaskPlan plan, List<Op> ops, {bool user = false}) =>
    plan.apply(ops, user: user, expectedRevision: plan.revision);
TaskPlan restore(TaskPlan plan) =>
    TaskPlan.fromJson(jsonDecode(jsonEncode(plan)));

void main() {
  test('cancel a large background group atomically and delete through empty', () {
    var plan = apply(const TaskPlan.empty(), [
      for (var i = 0; i < 100; i++) create('t$i'),
    ]);
    plan = apply(plan, [create('extra'), update('t0', 'completed')]);
    plan = plan.apply([create('other')], user: true,
        expectedRevision: plan.revision, newGroupTitle: 'Other');
    final version = plan.revision;
    final result = restore(plan.cancelGroup('legacy', expectedRevision: version));
    expect(result.revision, version + 1);
    expect(result.tasks.single.status, 'pending');
    final group = result.selectGroup('legacy');
    expect(group.tasks.first.status, 'completed');
    expect(group.tasks.skip(1).map((t) => t.status), everyElement('cancelled'));
    expect(() => apply(group, [update('extra', 'pending')]), throwsFormatException);
    expect(() => result.deleteGroup('legacy', expectedRevision: version), throwsFormatException);
    final last = result.deleteGroup(result.groupId, expectedRevision: result.revision);
    expect(last.groupId, 'legacy');
    final empty = restore(last.deleteGroup('legacy', expectedRevision: last.revision));
    expect(empty.groups, isEmpty);
    expect(empty.revision, version + 3);
  });
  test('250 tasks survive restore while batch and history stay bounded', () {
    var plan = const TaskPlan.empty();
    List<Op> batch(int start, int count) =>
        List.generate(count, (i) => create('step${start + i}'));
    expect(() => apply(plan, batch(0, 101)), throwsFormatException);
    plan = apply(plan, batch(0, 100));
    plan = apply(plan, batch(100, 100));
    plan = apply(plan, batch(200, 50));
    final saved = restore(plan);
    expect(saved.tasks.map((t) => t.id), List.generate(250, (i) => 'step$i'));
    expect(saved.history, hasLength(100));
    expect(saved.history.first, contains('step150'));
    expect(saved.history.last, contains('step249'));
    expect(() => apply(saved, [create('step249')]), throwsFormatException);
  });

  test('split, restore and merge more than 100 prerequisites', () {
    final base = apply(const TaskPlan.empty(), [
      create('first'),
      create('last', after: ['first']),
    ]);
    final split = restore(apply(base, [
      {
        'op': 'split',
        'id': 'first',
        'titles': List.generate(125, (i) => 'part $i'),
      },
    ]));
    final ids = split.tasks.take(125).map((t) => t.id).toList();
    expect(split.tasks.last.dependencies, ids);
    expect(() => apply(split, [
      {'op': 'update', 'id': ids.last, 'dependencies': ['last']},
    ]), throwsFormatException);
    final merged = restore(apply(split, [
      {'op': 'merge', 'ids': ids},
    ], user: true));
    expect(merged.tasks, hasLength(2));
    expect(merged.tasks.last.dependencies, ['first']);
  });

  test('blocker is local and retry precedes urgent work after restore', () {
    final plan = const TaskPlan.empty().apply([
      create('urgent', priority: 2),
      create('a'),
      update('a', 'blocked'),
    ], user: true, expectedRevision: 0, newGroupTitle: 'A');
    final book = plan.apply([create('other')], user: true,
        expectedRevision: plan.revision, newGroupTitle: 'B');
    expect(book.nextReady?.id, 'other');
    expect(book.selectGroup(plan.groupId).nextReady, isNull);
    final retry = book.apply([
      {'op': 'retry', 'id': 'a'},
    ], user: true, expectedRevision: book.revision, groupId: plan.groupId);
    expect(restore(retry).selectGroup(plan.groupId).nextReady?.id, 'a');
    expect(apply(retry.selectGroup(plan.groupId), [update('a', 'completed')]).nextReady?.id, 'urgent');
  });
  test(
    'legacy completed prefix and independent trailing batch recover separately',
    () {
      final first = apply(const TaskPlan.empty(), [
        for (var i = 0; i < 14; i++)
          {...create('old$i'), 'status': 'completed'},
      ]);
      final book = restore(apply(first, [create('new'), create('other')]));
      expect(book.tasks, hasLength(2));
      expect(book.otherGroups.single.tasks, hasLength(14));
      expect(restore(book).toJson(), book.toJson());
      expect(
        restore(
          apply(first, [
            create('follow', after: ['old0']),
          ]),
        ).tasks,
        hasLength(15),
      );
    },
  );
  test('manual ordering survives restore and skips unmet prerequisites', () {
    final first = apply(const TaskPlan.empty(), [
      create('urgent', priority: 2),
      create('normal'),
      create('blocked', after: ['urgent']),
    ]);
    final sorted = apply(first, [
      {'op': 'move', 'id': 'normal', 'index': 0},
      {'op': 'move', 'id': 'blocked', 'index': 0},
    ], user: true);
    expect(restore(sorted).nextReady?.id, 'normal');
  });
  test(
    'request groups isolate steps, dependencies, limits, history and revisions',
    () {
      final original = const TaskPlan.empty().apply(
        [for (var i = 0; i < 100; i++) create('t$i')],
        user: false,
        expectedRevision: 0,
        newGroupTitle: 'First',
      );
      final book = original.apply(
        [create('t0')],
        user: false,
        expectedRevision: 1,
        newGroupTitle: 'Second',
      );
      expect(book.tasks, hasLength(1));
      expect(book.otherGroups.single.tasks, hasLength(100));
      expect(book.history, hasLength(1));
      expect(
        () => book.apply(
          [
            create('y', after: ['t99']),
          ],
          user: false,
          expectedRevision: 2,
        ),
        throwsFormatException,
      );
      expect(
        () => book.apply(
          [update('t0', 'completed')],
          user: true,
          groupId: original.groupId,
          expectedRevision: 1,
        ),
        throwsFormatException,
      );
      final edited = book.apply(
        [update('t0', 'completed')],
        user: true,
        groupId: original.groupId,
        expectedRevision: 2,
      );
      expect(edited.groupId, book.groupId);
      expect(edited.tasks.first.status, 'pending');
      expect(
        edited.selectGroup(original.groupId).tasks.first.status,
        'completed',
      );
      final restored = restore(edited);
      expect(restored.toJson(), edited.toJson());
      final resumed = restored.apply(
        [update('t1', 'running')],
        user: false,
        expectedRevision: 3,
        groupId: original.groupId,
      );
      expect(resumed.groupId, original.groupId);
      expect(resumed.otherGroups.single.groupId, book.groupId);
    },
  );
  test('running work restores as resumable interruption', () {
    final plan = apply(const TaskPlan.empty(), [
      create('a'),
      update('a', 'running'),
      create('b'),
      update('b', 'completed'),
    ]);
    final restored = restore(plan).pauseInterrupted();
    expect(restored.tasks.map((t) => t.status), ['interrupted', 'completed']);
    expect(restored.nextReady, isNull);
    final resumed = restored.apply(
      [{'op': 'retry', 'id': 'a'}],
      user: true,
      expectedRevision: restored.revision,
    );
    expect(resumed.tasks.first.status, 'pending');
    expect(resumed.nextReady?.id, 'a');
  });

  test(
    'legacy plan stays intact and interrupted work resumes in every group',
    () {
      final json =
          apply(const TaskPlan.empty(), [
              create('a'),
              update('a', 'running'),
            ]).toJson()
            ..remove('groupId')
            ..remove('groupTitle');
      final old = TaskPlan.fromJson(json);
      final active = old.apply(
        [create('b'), update('b', 'running')],
        user: false,
        expectedRevision: 1,
        newGroupTitle: 'New',
      );
      final restored = restore(active).pauseInterrupted();
      expect(restored.groups.map((g) => g.tasks.single.status), [
        'interrupted',
        'interrupted',
      ]);
      final deleted = restored.apply(
        [
          {'op': 'delete', 'id': 'b'},
        ],
        user: true,
        expectedRevision: restored.revision,
      );
      expect(deleted.tasks.single.id, 'a');
      expect(deleted.otherGroups, isEmpty);
    },
  );

  const empty = TaskPlan.empty();
  final base = apply(empty, [create('a'), create('b')]);

  test('one revision per batch, stale and partial writes never commit', () {
    expect(base.revision, 1);
    expect(base.history, hasLength(2));
    expect(empty.tasks, isEmpty);
    final snapshot = jsonEncode(base);
    expect(
      () => base.apply([create('c')], user: true, expectedRevision: 0),
      throwsFormatException,
    );
    expect(
      () => apply(base, [update('a', 'completed'), create('b')]),
      throwsFormatException,
    );
    expect(jsonEncode(base), snapshot);
  });

  test('snapshots isolate arguments, tasks, dependencies and history', () {
    final deps = ['a'];
    final plan = apply(base, [create('c', after: deps)]);
    deps.clear();
    expect(plan.tasks.last.dependencies, ['a']);
    expect(plan.tasks.clear, throwsUnsupportedError);
    expect(plan.tasks.last.dependencies.clear, throwsUnsupportedError);
    expect(plan.history.clear, throwsUnsupportedError);
    expect(restore(plan).toJson(), plan.toJson());
  });

  test(
    'pending tasks respect completed prerequisites, priority and manual order',
    () {
      final plan = apply(empty, [
        create('c', after: ['a', 'b'], priority: 2),
        create('a'),
        create('b'),
        create('d', priority: 1),
      ]);
      expect(plan.nextReady?.id, 'd');
      final moved = apply(plan, [
        update('d', 'running'),
        {'op': 'move', 'id': 'b', 'index': 0},
      ], user: true);
      expect(moved.nextReady?.id, 'b');
      final waiting = apply(moved, [
        update('b', 'completed'),
        update('a', 'failed'),
      ]);
      expect(waiting.nextReady, isNull);
      expect(
        apply(waiting, [
          {'op': 'retry', 'id': 'a'},
        ]).nextReady?.id,
        'a',
      );
      expect(apply(waiting, [update('a', 'completed')]).nextReady?.id, 'c');
    },
  );

  test('missing, repeated, self and cyclic dependencies fail at commit', () {
    for (final ops in <List<Op>>[
      [
        create('a', after: ['missing']),
      ],
      [
        create('a', after: ['a']),
      ],
      [
        create('a'),
        create('b', after: ['a', 'a']),
      ],
      [
        create('a', after: ['b']),
        create('b', after: ['c']),
        create('c', after: ['a']),
      ],
      [
        create('a'),
        create('b', after: ['a']),
        {'op': 'delete', 'id': 'a'},
      ],
    ]) {
      expect(() => apply(empty, ops, user: true), throwsFormatException);
    }
  });

  test('legacy task data loads without retaining obsolete fields', () {
    final data = jsonDecode(jsonEncode(base));
    data['tasks'][0]['locked'] = true;
    final plan = TaskPlan.fromJson(data);
    expect(jsonEncode(plan), isNot(contains('"locked"')));
    expect(apply(plan, [
      {'op': 'update', 'id': 'a', 'title': 'Updated'},
    ]).tasks.first.title, 'Updated');
  });

  test('AI cannot delete even unlocked tasks or remove them via merge', () {
    expect(
      () => apply(base, [
        update('a', 'completed'),
        {'op': 'delete', 'id': 'b'},
      ]),
      throwsFormatException,
    );
    expect(base.tasks.first.status, 'pending');
    final cancelled = apply(base, [update('b', 'cancelled')]);
    expect(cancelled.tasks.last.status, 'cancelled');
    expect(cancelled.tasks, hasLength(2));
    final merge = <Op>[
      {
        'op': 'merge',
        'ids': ['a', 'b'],
      },
    ];
    final merged = restore(apply(base, merge));
    expect(merged.tasks.map((t) => t.id), ['a', 'b']);
    expect(merged.tasks.last.status, 'cancelled');
    expect(apply(base, merge, user: true).tasks.single.id, 'a');
  });
  for (final status in ['paused', 'cancelled']) {
    test('user $status survives restore and cannot be bypassed by AI', () {
      final stopped = restore(apply(base, [update('a', status)], user: true));
      for (final op in <Op>[
        update('a', 'pending'),
        update('a', 'running'),
        update('a', 'failed'),
        {'op': 'update', 'id': 'a', 'title': 'replaced'},
        {'op': 'retry', 'id': 'a'},
        {'op': 'delete', 'id': 'a'},
        {'op': 'update', 'id': 'a', 'userStopped': false},
      ]) {
        expect(() => apply(stopped, [op]), throwsFormatException);
      }
      expect(stopped.nextReady?.id, status == 'paused' ? null : 'b');
      expect(
        apply(stopped, [
          {'op': 'retry', 'id': 'a'},
        ], user: true).nextReady?.id,
        'a',
      );
      final aiStopped = restore(apply(base, [update('a', status)]));
      expect(
        apply(aiStopped, [
          {'op': 'retry', 'id': 'a'},
        ]).nextReady?.id,
        'a',
      );
    });
  }

  test(
    'split and merge repair outgoing dependencies without losing prerequisites',
    () {
      final chain = apply(base, [
        create('c', after: ['a']),
        create('d', after: ['c']),
      ]);
      final split = apply(chain, [
        {
          'op': 'split',
          'id': 'c',
          'titles': ['first', 'second'],
        },
      ]);
      final other = split.tasks[3];
      expect(other.dependencies, ['a']);
      expect(split.tasks.last.dependencies, ['c', other.id]);
      final merged = apply(split, [
        {
          'op': 'merge',
          'ids': ['c', other.id],
          'title': 'combined',
        },
      ]);
      expect(merged.tasks[2].title, 'combined');
      expect(merged.tasks[2].dependencies, ['a']);
      expect(merged.tasks.last.dependencies, ['c']);
      expect(restore(merged).toJson(), merged.toJson());
    },
  );

  test('bounded history and unique generated ids', () {
    final full = apply(
      empty,
      List.generate(100, (i) => {'op': 'create', 'title': 'item $i'}),
    );
    expect(full.tasks.map((t) => t.id).toSet(), hasLength(100));
    final extended = apply(full, [create('extra')]);
    expect(extended.tasks, hasLength(101));
    expect(extended.tasks.last.id, 'extra');
    expect(extended.history, hasLength(100));
    final edited = apply(full, [
      update(full.tasks.first.id, 'completed'),
    ], user: true);
    expect(edited.history, hasLength(100));
    expect(edited.history.last, contains('v2 user update'));
    expect(edited.history.last, contains('completed'));
  });

  test('reject malformed operations and damaged persisted plans', () {
    for (final op in <Op>[
      {'op': 'unknown'},
      {'op': 'create', 'title': ' '},
      {'op': 'create', 'title': 'a' * 201},
      {'op': 'update', 'id': 'a', 'note': false},
      {'op': 'move', 'id': 'a', 'index': 2},
      create('c', priority: 3),
      update('a', 'invalid'),
      {'op': 'create', 'title': 'x', 'dependencies': 'a'},
    ]) {
      expect(() => apply(base, [op]), throwsFormatException);
    }
    expect(() => apply(base, []), throwsFormatException);
    expect(TaskPlan.fromJson(null).tasks, isEmpty);
    for (final data in [
      false,
      {'revision': -1, 'tasks': []},
      {
        'revision': 1,
        'tasks': [null],
      },
      {
        ...base.toJson(),
        'tasks': [base.tasks.first.toJson(), base.tasks.first.toJson()],
      },
      {
        ...base.toJson(),
        'tasks': [
          {
            ...base.tasks.first.toJson(),
            'dependencies': ['a'],
          },
        ],
      },
    ]) {
      expect(() => TaskPlan.fromJson(data), throwsFormatException);
    }
  });
}
