import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';

import 'package:lilygobox/features/assistant/state/provider.dart' show AiTaskControls;

import 'assistant_test_scope.dart';

void main() {
  late AssistantTestScope scope;
  final requests = <Map<String, dynamic>>[];
  late FutureOr<Map<String, dynamic>> Function(int) answer;
  setUp(() async {
    requests.clear();
    final theme = ThemeProvider();
    final language = LanguageProvider();
    final shell = AppShellProvider();
    final split = SplitViewProvider();
    scope = await createAssistantTestScope(
      theme: theme,
      language: language,
      shell: shell,
      splitView: split,
      client: MockClient((request) async {
        requests.add(jsonDecode(utf8.decode(request.bodyBytes)));
        return http.Response(
          jsonEncode({
            'choices': [
              {'message': await answer(requests.length)},
            ],
          }),
          200,
        );
      }),
    );
    addTearDown(() {
      scope.dispose();
      theme.dispose();
      language.dispose();
      shell.dispose();
      split.dispose();
    });
    await scope.provider.initialized;
    await scope.provider.saveService(
      name: 'Fixture',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['fixture'],
      apiKey: 'test-key',
    );
    scope.provider.autoSaveMemory = false;
  });
  Map<String, dynamic> call(String name, Map<String, dynamic> args) => {
    'tool_calls': [
      {
        'id': 'call-${requests.length}',
        'type': 'function',
        'function': {'name': name, 'arguments': jsonEncode(args)},
      },
    ],
  };
  Map<String, dynamic> schedule() => call('manage_tasks', {
    'revision': 0,
    'newGroupTitle': 'Build',
    'operations': [
      {'op': 'create', 'id': 'a', 'title': 'First'},
      {
        'op': 'create',
        'id': 'b',
        'title': 'Second',
        'dependencies': ['a'],
      },
      {'op': 'create', 'id': 'c', 'title': 'Third'},
    ],
  });
  Map<String, dynamic> report(String id, {String status = 'completed', bool answered = false}) =>
      call('manage_tasks', {
        'revision': scope.provider.taskPlan.revision,
        if (answered) 'answered': true,
        'operations': [
          {
            'op': 'report',
            'id': id,
            'status': status,
            'note': 'Verified result for $id',
          },
        ],
      });
  test('cancelled report ends execution without starting another task', () async {
    final a = scope.provider;
    answer = (n) => switch (n) {
      1 => schedule(),
      2 => report('a', status: 'cancelled'),
      _ => {'content': 'Unexpected follow-up'},
    };
    await a.sendMessage('Build');
    expect(requests, hasLength(2));
    expect(a.taskPlan.tasks.map((t) => t.status), ['cancelled', 'pending', 'pending']);
    expect(a.messages.last.status, AiResponseStatus.completed);
  });

  for (final delete in [false, true]) {
    test('group action checks revision before stopping a bound flow: $delete', () async {
      final a = scope.provider;
      final ready = Completer<void>();
      final reply = Completer<Map<String, dynamic>>();
      answer = (n) {
        if (n == 1) return schedule();
        ready.complete();
        return reply.future;
      };
      final turn = a.sendMessage('Build');
      await ready.future;
      final old = a.taskPlan;
      a.editTaskPlan([{'op': 'update', 'id': 'b', 'note': 'new'}],
          expectedRevision: old.revision);
      final action = delete ? a.deletePlanGroup : a.cancelPlanGroup;
      expect(() => action(old), throwsFormatException);
      expect(a.taskFlows.single.stopping, isFalse);
      action(a.taskPlan);
      reply.complete(report('a'));
      await turn;
      expect(a.taskPlan.revision, old.revision + 2);
      if (delete) {
        expect(a.taskPlan.groups, isEmpty);
      } else {
        expect(a.taskPlan.tasks.map((t) => t.status), everyElement('cancelled'));
        expect(a.taskPlan.tasks[1].note, 'new');
      }
    });
  }

  test('missing dependency rejects the batch and permits a corrected plan', () async {
    answer = (n) => switch (n) {
      1 => call('manage_tasks', {
        'revision': 0,
        'newGroupTitle': 'Build',
        'operations': [
          {'op': 'create', 'title': 'First'},
          {'op': 'create', 'title': 'Second', 'dependencies': ['t-new-1']},
        ],
      }),
      2 => schedule(),
      3 => report('a'),
      4 => report('b'),
      5 => report('c'),
      _ => {'content': 'Done'},
    };
    await scope.provider.sendMessage('Build');
    final result = jsonDecode(requests[1]['messages'].last['content'] as String);
    expect(result['applied'], isFalse);
    expect(result['revision'], 0);
    expect(result['error'], 'missing_dependency');
    expect(result['dependencyId'], 't-new-1');
    expect(scope.provider.taskPlan.groups, hasLength(1));
    expect(scope.provider.taskPlan.finished, isTrue);
  });

  test('unbound reports cannot block a normal reply or edit a plan', () async {
    final a = scope.provider;
    answer = (n) => n <= 3 ? report('old') : {'content': 'Done'};
    await a.sendMessage('Hello');
    expect(a.taskPlan.revision, 0);
    expect(a.messages.last.content, 'Done');
    for (final request in requests.skip(1)) {
      final receipt = jsonDecode(request['messages'].last['content'] as String);
      expect(receipt['skipped'], 'no_active_task');
      expect(receipt['applied'], isFalse);
    }
  });

  test('duplicate completion cannot advance the next step', () async {
    final a = scope.provider;
    answer = (n) => switch (n) {
      1 => schedule(),
      2 || 3 => report('a'),
      4 => report('b'),
      5 || 6 => report('c'),
      _ => {'content': 'Done'},
    };
    await a.sendMessage('Build');
    for (final index in [3, 6]) {
      final receipt = jsonDecode(requests[index]['messages'].last['content'] as String);
      expect(receipt['skipped'], 'already_completed');
      expect(receipt['activeTaskId'], index == 3 ? 'b' : null);
    }
    expect(a.messages.last.content, 'Done');
  });

  test('repeated cross-group reports stop without completing the bound task', () async {
    final a = scope.provider;
    answer = (n) => switch (n) {
      1 => schedule(),
      2 || 4 || 5 => call('manage_tasks', {
        'revision': a.taskPlan.revision,
        'groupId': 'unrelated',
        'operations': [
          {'op':'report', 'id':'a', 'status':'completed', 'note':'attempt $n'},
        ],
      }),
      3 => call('list_tasks', {}),
      _ => {'content':'Unexpected retry'},
    };
    await a.sendMessage('Build');
    expect(requests, hasLength(5));
    final conflict = jsonDecode(requests[2]['messages'].last['content'] as String);
    expect(conflict['groupId'], a.taskPlan.groupId);
    expect(conflict['activeTaskId'], 'a');
    final snapshot = jsonDecode(requests[3]['messages'].last['content'] as String);
    expect(snapshot['executionGroupId'], a.taskPlan.groupId);
    expect(snapshot['activeTaskId'], 'a');
    expect(a.taskPlan.tasks.first.status, 'blocked');
    expect(a.taskPlan.tasks.last.status, 'pending');
  });

  test('waiting for a silent model advances the clock until completion', () async {
    final provider = scope.provider;
    final entered = Completer<void>();
    final release = Completer<void>();
    answer = (_) async {
      entered.complete();
      await release.future;
      return {'content': 'Done'};
    };
    final run = provider.sendMessage('Wait');
    await entered.future.timeout(const Duration(seconds: 4));
    try {
      final initial = provider.messages.last;
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      final current = provider.messages.last;
      expect(current.id, initial.id);
      expect(provider.isFlowPaused(current.id), isFalse);
      expect(current.elapsed!, greaterThan(initial.elapsed ?? Duration.zero));
    } finally {
      release.complete();
      await run;
    }
    final elapsed = provider.messages.last.elapsed;
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    expect(provider.messages.last.elapsed, elapsed);
    expect(provider.busy, isFalse);
  });

  test('resuming a dormant plan changes state without sending or launching', () async {
    final a = scope.provider;
    a.editTaskPlan([
      {'op':'create','id':'a','title':'First'},
      {'op':'create','id':'b','title':'Second'},
    ],expectedRevision:0,newGroupTitle:'Build');
    a.editTaskPlan([
      {'op':'update','id':'a','status':'completed'},
      {'op':'update','id':'b','status':'paused'},
    ],expectedRevision:a.taskPlan.revision);
    final id=a.taskPlan.groupId;
    a.editTaskPlan([{'op':'update','id':'b','status':'pending'}],expectedRevision:a.taskPlan.revision);
    await Future<void>.delayed(Duration.zero);
    expect(requests, isEmpty);
    expect(a.messages, isEmpty);
    expect(a.busy, isFalse);
    expect(a.taskPlan.groups.single.groupId, id);
    expect(a.taskPlan.tasks.map((t) => t.status), ['completed', 'pending']);
  });
  test(
    'scheduler rejects premature final and selects reordered ready steps',
    () async {
      final provider = scope.provider;
      final active = <String>[];
      answer = (n) {
        final plan = provider.taskPlan;
        active.add(
          plan.tasks.where((t) => t.status == 'running').firstOrNull?.id ?? '-',
        );
        if (n == 2) {
          provider.editTaskPlan([
            {'op': 'move', 'id': 'c', 'index': 1},
          ], expectedRevision: plan.revision);
          return {'content': 'False finish'};
        }
        return switch (n) {
          1 => schedule(),
          3 => report('a'),
          4 => report('c'),
          5 => report('b'),
          _ => {'content': 'Done'},
        };
      };
      await provider.sendMessage('Build and verify');
      expect(active, ['-', 'a', 'a', 'c', 'b', '-']);
      expect(provider.taskPlan.finished, isTrue);
      expect(
        provider.messages.any((m) => m.content.contains('False finish')),
        isFalse,
      );
      expect(provider.messages.last.content, 'Done');
    },
  );
  for (final mode in ['answered', 'progress', 'empty']) {
    test('resumed task after independent question: $mode', () async {
      final provider = scope.provider;
      provider.workspaceToolDefinitions = [
        {
          'type': 'function',
          'function': {'name': 'list_agents'},
        },
      ];
      provider.workspaceToolHandler = (_, _) async {
        await provider.sendMessage('Side question', independent: true);
        return {'result': 'verified-output'};
      };
      answer = (n) => switch (n) {
        1 => schedule(),
        2 => call('list_agents', {}),
        3 => {'content': 'Side answer'},
        4 => report('a'),
        5 => report('b'),
        6 => {
          ...report('c', answered: mode != 'progress'),
          if (mode != 'empty') 'content': mode == 'answered' ? 'Final' : 'Progress',
        },
        _ => {'content': 'Final'},
      };
      await provider.sendMessage('Build');
      expect(requests, hasLength(mode == 'answered' ? 6 : 7));
      expect(jsonEncode(requests[3]['messages']), contains('verified-output'));
      expect(provider.taskPlan.finished, isTrue);
      for (final text in ['Side answer', 'Final']) {
        expect(provider.messages.where((m) => m.content == text), hasLength(1));
      }
    });
  }
  test('repeated inserts cannot replay an unchanged text-only step forever', () async {
    final provider = scope.provider;
    Future<void> insert(String text) async {
      await provider.sendMessage(text);
      provider.promoteIndependent(provider.pendingGuidance.single.id);
    }

    answer = (n) async {
      if (n == 1) return schedule();
      if (n == 2) {
        await insert('First question');
        return report('a');
      }
      if (n == 3) {
        await insert('Second question');
        return call('list_tasks', {});
      }
      if (n == 4) return {'content': 'Second answer'};
      if (n == 5) return {'content': 'First answer'};
      // Bound the fixture even if the client never breaks the loop.
      if (n > 11) throw StateError('Repeated the same step indefinitely');
      return {'reasoning_content': 'Checking $n', 'content': 'Not a report $n'};
    };
    await provider.sendMessage('Build');
    expect(requests.length, 10);
    expect(provider.error, isNull);
    expect(provider.busy, isFalse);
    expect(provider.parkedTaskCount, 0);
    expect(provider.taskPlan.tasks.map((t) => t.status), [
      'completed', 'blocked', 'pending',
    ]);
    for (final text in ['First answer', 'Second answer']) {
      expect(provider.messages.where((m) => m.content == text), hasLength(1));
    }
    final reply = provider.messages.last;
    expect(reply.flowInputId, provider.messages.first.id);
    expect(reply.content, contains('Second'));
    expect(reply.content, isNot(contains('Not a report')));
    expect(reply.retries, isEmpty);
    expect(
      reply.processEvents.where((e) => e.type == AiProcessEventType.reasoning),
      hasLength(5),
    );
    final attempts = requests.skip(5).map((r) => jsonEncode(r['messages']));
    expect(attempts.toSet().length, 5);
    final reminder = requests.last['messages'].last['content'] as String;
    expect(reminder, contains('activeTaskId="b"'));
    expect(reminder, contains('4 text-only responses'));
    expect(attempts.last, isNot(contains('Not a report')));
  });

  test('a tool call clears the text-only streak on the same step', () async {
    final provider = scope.provider;
    answer = (n) => switch (n) {
      1 => schedule(),
      2 || 3 || 4 || 5 => {'content': 'Premature answer'},
      6 => call('list_tasks', {}),
      7 || 8 || 9 || 10 => {'content': 'Still not a report'},
      11 => report('a'),
      12 => report('b'),
      13 => report('c'),
      14 => {'content': 'Verified'},
      _ => throw StateError('Unexpected follow-up'),
    };
    await provider.sendMessage('Build');
    expect(requests.length, 14);
    expect(provider.taskPlan.finished, isTrue);
    expect(provider.messages.last.content, 'Verified');
    expect(requests[6]['messages'].last['role'], 'tool');
    expect(requests[11]['messages'].last['role'], 'tool');
  });

  test('keeps working past all three former scheduling limits', () async {
    answer = (n) => switch (n) {
      1 => schedule(),
      <= 5 => {'content': 'Not yet reported'},
      <= 122 => call('list_tasks', {}),
      123 => report('a'),
      124 => report('b'),
      125 => report('c'),
      126 => {'content': 'Finished'},
      _ => throw StateError('Unexpected extra request'),
    };
    await scope.provider.sendMessage('Build');
    expect(requests, hasLength(126));
    expect(scope.provider.taskPlan.tasks.map((t) => t.status),
        ['completed', 'completed', 'completed']);
    expect(scope.provider.messages.last.content, 'Finished');
  });
  test('plain send while paused answers separately until manual resume', () async {
    final a = scope.provider;
    final paused = Completer<void>();
    final replied = Completer<void>();
    a.addListener(() {
      if (!replied.isCompleted && a.messages.any((m) =>
          m.content == 'Side answer' && m.finishedAt != null)) {
        replied.complete();
      }
    });
    answer = (n) {
      if (n == 2) {
        a.setFlowPaused(a.messages.first.id, true);
        paused.complete();
        return {'content': 'Interrupted'};
      }
      return switch (n) {
        1 => schedule(),
        3 => {'content': 'Side answer'},
        4 => report('a'),
        5 => report('b'),
        6 => report('c'),
        _ => {'content': 'Done'},
      };
    };
    final turn = a.sendMessage('Build');
    await paused.future.timeout(const Duration(seconds: 5));
    final id = a.messages.first.id;
    await a.sendMessage('Side question');
    await replied.future.timeout(const Duration(seconds: 5));
    expect(a.isFlowPaused(a.taskFlows.firstWhere((f) => f.input.id == id).reply.id), isTrue);
    expect(requests, hasLength(3));
    expect(a.taskPlan.tasks, hasLength(3));
    a.setFlowPaused(id, false);
    await turn.timeout(const Duration(seconds: 5));
    expect(a.taskPlan.finished, isTrue);
  });
  for (final oldStatus in ['blocked', 'failed', 'paused']) {
    test('new investigation leaves $oldStatus work untouched', () async {
      final a = scope.provider;
      a.editTaskPlan([
        {'op': 'create', 'id': 'old', 'title': 'Original edit'},
      ], expectedRevision: 0, newGroupTitle: 'Build');
      a.editTaskPlan([
        {'op': 'update', 'id': 'old', 'status': oldStatus},
      ], expectedRevision: a.taskPlan.revision);
      final oldGroup = a.taskPlan.groupId;
      answer = (n) => switch (n) {
        1 => call('list_tasks', {}),
        2 => call('manage_tasks', {
          'revision': a.taskPlan.revision,
          'groupId': oldGroup,
          'operations': [
            {'op': 'create', 'id': 'research', 'title': 'Research'},
          ],
        }),
        3 => report('research'),
        _ => {'content': 'Research results'},
      };
      await a.sendMessage('Research only, do not resume edits')
          .timeout(const Duration(seconds: 5));
      expect(requests, hasLength(4));
      expect(a.messages.last.content, 'Research results');
      expect(a.taskPlan.selectGroup(oldGroup).tasks.single.status, oldStatus);
      expect(a.taskPlan.tasks.single.status, 'completed');
      expect(a.taskPlan.groupId, isNot(oldGroup));
    });
  }
  for (final status in ['blocked', 'failed']) {
    test('$status can recover in the same request', () async {
      final a = scope.provider;
      answer = (n) => switch (n) {
        1 => schedule(),
        2 => report('a', status: status),
        3 => call('manage_tasks', {
          'revision': a.taskPlan.revision,
          'groupId': a.taskPlan.groupId,
          'operations': [{'op': 'retry', 'id': 'a'}],
        }),
        4 => report('a'),
        5 => report('b'),
        6 => report('c'),
        _ => {'content': 'Done'},
      };
      await a.sendMessage('Build');
      expect(requests.length, 7);
      expect(a.taskPlan.tasks.map((t) => t.status), everyElement('completed'));
      expect(a.messages.where((m) => m.role == 'user').map((m) => m.content), ['Build']);
    });
  }
  test('repeated failure stops after two autonomous retries', () async {
    final a = scope.provider;
    answer = (n) => switch (n) {
      1 => schedule(),
      2 || 4 || 6 => report('a', status: 'failed'),
      3 || 5 => call('manage_tasks', {
        'revision': a.taskPlan.revision,
        'operations': [{'op': 'retry', 'id': 'a'}],
      }),
      _ => {'content': 'Unexpected extra request'},
    };
    await a.sendMessage('Build');
    expect(requests.length, 6);
    expect(a.taskPlan.tasks.first.status, 'failed');
    expect(a.taskPlan.nextReady, isNull);
    expect(a.messages.last.content, contains('Automatic recovery limit reached'));
  });
  test('out of order report and status bypass are rejected', () async {
    answer = (n) => switch (n) {
      1 => schedule(),
      2 => report('b'),
      3 => call('manage_tasks', {
        'revision': scope.provider.taskPlan.revision,
        'operations': [
          {'op': 'update', 'id': 'a', 'status': 'completed'},
        ],
      }),
      4 => report('a', status: 'blocked'),
      5 => report('c'),
      _ => {'content': 'Blocked'},
    };
    await scope.provider.sendMessage('Build');
    expect(scope.provider.taskPlan.tasks.map((t) => t.status), [
      'blocked',
      'pending',
      'pending',
    ]);
    expect(requests.length, 6);
    expect(requests[2]['messages'].last['content'], contains('active id'));
    expect(requests[3]['messages'].last['content'], contains('Scheduler owns'));
  });
  test('failed workspace work cannot be reported completed', () async {
    final provider = scope.provider;
    provider.workspaceToolDefinitions = [
      {
        'type': 'function',
        'function': {'name': 'list_agents'},
      },
    ];
    provider.workspaceToolHandler = (_, _) async => {
      'ok': false,
      'error': 'Unavailable',
    };
    answer = (n) => switch (n) {
      1 => schedule(),
      2 => call('list_agents', {}),
      3 => report('a'),
      4 => report('a', status: 'failed'),
      5 => report('c'),
      _ => {'content': 'Needs review'},
    };
    await provider.sendMessage('Build');
    expect(
      requests[3]['messages'].last['content'],
      contains('Resolve failed tools'),
    );
    expect(requests.length, 6);
    expect(provider.taskPlan.tasks.last.status, 'pending');
    expect(provider.taskPlan.tasks.first.status, 'failed');
    expect(provider.taskPlan.tasks[1].status, 'pending');
  });
  test('a verified alternative releases the next planned step', () async {
    final provider = scope.provider;
    provider.workspaceToolDefinitions = [
      for (final name in ['list_agents', 'get_agent_topology'])
        {'type': 'function', 'function': {'name': name}},
    ];
    provider.workspaceToolHandler = (name, _) async => name == 'list_agents'
        ? {'ok': false, 'error': 'Unavailable'}
        : {'ok': true, 'agents': ['main']};
    Map<String, dynamic> recover(String operationId) => call('manage_tasks', {
      'revision': provider.taskPlan.revision,
      'operations': [
        {
          'op': 'report',
          'id': 'a',
          'status': 'completed',
          'note': 'Verified the agent list through topology',
          'recoveries': [
            {'failedTool': 'list_agents', 'operationId': operationId},
          ],
        },
      ],
    });
    answer = (n) {
      if (n == 5) {
        final state = (requests.last['messages'] as List)
            .map((message) => message['content'])
            .whereType<String>()
            .lastWhere((text) => text.startsWith('Execution scheduler: '));
        final operationId = RegExp(r'"operationId":"([^"]+)"')
            .firstMatch(state)!.group(1)!;
        expect(state, contains('get_agent_topology'));
        return recover(operationId);
      }
      return switch (n) {
        1 => schedule(),
        2 => call('list_agents', {}),
        3 => call('get_agent_topology', {}),
        4 => recover('unknown'),
        6 => report('b'),
        7 => report('c'),
        _ => {'content': 'Done'},
      };
    };
    await provider.sendMessage('Build');
    expect(requests[4]['messages'].last['content'], contains('verified alternatives'));
    expect(provider.taskPlan.tasks.map((t) => t.status), everyElement('completed'));
  });

  test('pause while model is responding prevents old tool execution', () async {
    final provider = scope.provider;
    var executions = 0;
    provider.workspaceToolDefinitions = [
      {
        'type': 'function',
        'function': {'name': 'list_agents'},
      },
    ];
    provider.workspaceToolHandler = (_, _) async {
      executions++;
      return {'ok': true};
    };
    final paused = Completer<void>();
    answer = (n) {
      if (n == 2) {
        provider.setFlowPaused(provider.messages.first.id, true);
        paused.complete();
        return call('list_agents', {});
      }
      return switch (n) {
        1 => schedule(),
        3 => report('a'),
        4 => report('b'),
        5 => report('c'),
        _ => {'content': 'Done'},
      };
    };
    final turn = provider.sendMessage('Build');
    await paused.future.timeout(const Duration(seconds: 5));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(requests, hasLength(2));
    provider.setFlowPaused(provider.messages.first.id, false);
    await turn.timeout(const Duration(seconds: 5));
    expect(executions, 0);
    expect(provider.taskPlan.finished, isTrue);
  });
  for (final resume in [true, false]) {
    test('middle breakpoint waits then resumes or skips: $resume', () async {
      final provider = scope.provider;
      final reached = Completer<void>();
      void check() {
        if (!reached.isCompleted && provider.taskPlan.waitingAtBreakpoint) {
          reached.complete();
        }
      }
      provider.addListener(check);
      final seen = <String>[];
      answer = (n) {
        if (n == 1) return schedule();
        final active = provider.taskPlan.tasks.where((t) => t.status == 'running').firstOrNull;
        if (active == null || n > 6) return {'content': 'Done'};
        seen.add(active.id);
        return report(active.id);
      };
      void pauseBeforeSecond() {
        final plan = provider.taskPlan;
        if (plan.tasks.length == 3 && plan.tasks.first.status == 'running') {
          provider.removeListener(pauseBeforeSecond);
          provider.editTaskPlan([{'op':'update','id':'b','status':'paused'}],expectedRevision:plan.revision);
        }
      }
      provider.addListener(pauseBeforeSecond);
      final run = provider.sendMessage('Test breakpoint');
      await reached.future.timeout(const Duration(seconds: 4));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(seen, ['a']);
      expect(provider.busy, isTrue);
      final paused = provider.taskFlows.single.reply;
      expect(provider.isFlowPaused(paused.id), isTrue);
      expect(paused.elapsed, isNotNull);
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      expect(provider.taskFlows.single.reply.elapsed, paused.elapsed);
      provider.removeListener(check);
      provider.editTaskPlan([{'op':'update','id':'b','status':resume?'pending':'cancelled'}],expectedRevision:provider.taskPlan.revision);
      await run.timeout(const Duration(seconds: 4));
      expect(provider.isFlowPaused(paused.id), isFalse);
      expect(provider.busy, isFalse);
      expect(seen, ['a',if(resume)'b','c']);
      expect(provider.taskPlan.finished,isTrue);
    });
  }
  test('a finished group can hand off to a partially complete plan in the same turn', () async {
    final provider = scope.provider;
    provider.editTaskPlan([
      {'op': 'create', 'id': 'profile', 'title': 'Profile', 'status': 'completed'},
      {
        'op': 'create',
        'id': 'verify',
        'title': 'Verify performance',
        'dependencies': ['profile'],
      },
    ], expectedRevision: 0, newGroupTitle: 'Performance');
    final pending = provider.taskPlan.groupId;
    answer = (n) => switch (n) {
      1 => call('manage_tasks', {
        'revision': provider.taskPlan.revision,
        'newGroupTitle': 'Drag',
        'operations': [
          {'op': 'create', 'id': 'drag', 'title': 'Check dragging'},
        ],
      }),
      2 => report('drag'),
      3 => call('list_tasks', {'groupId': pending}),
      4 => call('manage_tasks', {
        'revision': provider.taskPlan.revision,
        'groupId': pending,
        'operations': [
          {'op': 'update', 'id': 'verify', 'note': 'Continue verification'},
        ],
      }),
      5 => report('verify'),
      6 => {'content': 'Both verified'},
      _ => throw StateError('Unexpected follow-up'),
    };
    await provider.sendMessage('Check dragging, then continue performance verification');
    final listing = jsonDecode(requests[3]['messages'].last['content'] as String);
    expect(listing['groupId'], pending);
    expect(listing['activeTaskId'], isNull);
    expect(listing['nextReady'], 'verify');
    final receipt = requests[4]['messages'].last['content'] as String;
    expect(receipt, contains('"activeTaskId":"verify"'));
    expect(jsonDecode(receipt)['groupId'], pending);
    expect(provider.error, isNull);
    expect(provider.taskPlan.groups.map((group) => group.finished), [true, true]);
    expect(provider.taskPlan.tasks.map((task) => task.id), ['profile', 'verify']);
    expect(provider.taskPlan.otherGroups.single.tasks.single.note, 'Verified result for drag');
    expect(provider.messages.last.content, 'Both verified');
  });

  group('explicit plan activation', () {
    String addPlan(String title, {String status = 'pending'}) {
      final provider = scope.provider;
      provider.editTaskPlan(
        [
          {
            'op': 'create',
            'id': 'verify',
            'title': 'Verify $title',
            'status': status,
            'note': 'Initial note for $title',
          },
        ],
        expectedRevision: provider.taskPlan.revision,
        newGroupTitle: title,
      );
      return provider.taskPlan.groupId;
    }

    Map<String, dynamic> activate(String groupId, {int? revision}) =>
        call('manage_tasks', {
          'revision': revision ?? scope.provider.taskPlan.revision,
          'groupId': groupId,
          'operations': [
            {'op': 'activate'},
          ],
        });

    // The next request may include a resume instruction after the tool result.
    Map<String, dynamic> receipt(int callNumber) {
      final history = requests[callNumber]['messages'] as List;
      final result = history.lastWhere(
        (m) => m['role'] == 'tool' && m['tool_call_id'] == 'call-$callNumber',
      );
      return jsonDecode(result['content'] as String) as Map<String, dynamic>;
    }

    test('multiple handoffs reuse step IDs without starting unrelated work', () async {
      final provider = scope.provider;
      final first = addPlan('Drag');
      final second = addPlan('Performance');
      final untouched = addPlan('Unrelated');
      final revision = provider.taskPlan.revision;
      final executed = <String>[];
      provider.workspaceToolDefinitions = [
        {
          'type': 'function',
          'function': {'name': 'list_agents'},
        },
      ];
      provider.workspaceToolHandler = (_, _) async {
        executed.add(provider.viewedPlan.groupId);
        return {'ok': true};
      };
      answer = (n) => switch (n) {
        1 => activate(first),
        2 || 5 => report('verify'),
        3 => activate(second),
        4 => call('list_agents', {}),
        6 => call('manage_tasks', {
          'revision': provider.taskPlan.revision,
          'newGroupTitle': 'Package',
          'operations': [
            {'op': 'create', 'id': 'package', 'title': 'Check package'},
          ],
        }),
        7 => report('package'),
        8 => {'content': 'All requested work verified'},
        _ => throw StateError('Unexpected follow-up'),
      };
      await provider.sendMessage('Check drag and performance, then packaging');
      expect(provider.error, isNull);
      expect(requests.length, 8);
      expect(receipt(1)['revision'], revision + 1);
      expect(receipt(1)['groupId'], first);
      expect(receipt(2)['canHandOff'], isTrue);
      expect(receipt(3)['revision'], revision + 3);
      expect(receipt(3)['groupId'], second);
      expect(receipt(3)['activeTaskId'], 'verify');
      expect(executed, [second]);
      expect(receipt(5)['canHandOff'], isTrue);
      expect(receipt(6)['activeTaskId'], 'package');
      final book = provider.taskPlan;
      expect(book.groups.length, 4);
      expect(book.groupTitle, 'Package');
      expect(book.finished, isTrue);
      expect(book.selectGroup(first).finished, isTrue);
      expect(book.selectGroup(second).finished, isTrue);
      expect(book.selectGroup(untouched).tasks.single.status, 'pending');
      expect(provider.messages.last.content, 'All requested work verified');
    });

    test('an insert cannot take ownership of the parked original plan', () async {
      final provider = scope.provider;
      final original = addPlan('Original');
      final inserted = addPlan('Inserted');
      answer = (n) async {
        if (n == 2) {
          await provider.sendMessage('Inserted question', independent: true);
          return call('list_tasks', {});
        }
        return switch (n) {
          1 || 5 => activate(original),
          3 => activate(inserted),
          4 || 9 => report('verify'),
          6 || 8 => call('list_tasks', {}),
          7 => {'content': 'Inserted answer'},
          10 => {'content': 'Original answer'},
          _ => throw StateError('Unexpected follow-up'),
        };
      };
      await provider.sendMessage('Continue original');
      expect(provider.error, isNull);
      expect(requests.length, 10);
      expect(receipt(5)['applied'], isFalse);
      expect(receipt(5)['error'], contains('another active flow'));
      expect(receipt(5)['requestedGroupId'], original);
      expect(receipt(6)['executionGroupId'], inserted);
      expect(receipt(6)['activeTaskId'], isNull);
      expect(receipt(8)['executionGroupId'], original);
      expect(receipt(8)['activeTaskId'], 'verify');
      expect(provider.parkedTaskCount, 0);
      expect(provider.taskPlan.groups.every((g) => g.finished), isTrue);
      expect(provider.messages.where((m) => m.content == 'Inserted answer'), hasLength(1));
      expect(provider.messages.last.content, 'Original answer');
    });

    for (final status in [
      'paused',
      'blocked',
      'failed',
      'interrupted',
      'running',
      'completed',
      'cancelled',
    ]) {
      test('a $status target stays unchanged after a refused handoff', () async {
        final provider = scope.provider;
        final target = addPlan('Protected', status: status);
        final source = addPlan('Source');
        final before = provider.taskPlan.selectGroup(target).tasks.single.toJson();
        answer = (n) => switch (n) {
          1 => activate(source),
          2 => report('verify'),
          3 => activate(target),
          4 => call('list_tasks', {}),
          5 => {'content': 'Source only'},
          _ => throw StateError('Unexpected follow-up'),
        };
        await provider.sendMessage('Check the source and inspect the target');
        expect(provider.error, isNull);
        expect(requests.length, 5);
        expect(receipt(3)['applied'], isFalse);
        expect(receipt(3)['requestedGroupId'], target);
        expect(receipt(4)['revision'], receipt(2)['revision']);
        expect(receipt(4)['executionGroupId'], source);
        expect(receipt(4)['canHandOff'], isTrue);
        expect(provider.taskPlan.groupId, source);
        expect(provider.taskPlan.selectGroup(target).tasks.single.toJson(), before);
      });
    }

    test('early, stale and mixed attempts do not mutate the target', () async {
      final provider = scope.provider;
      final first = addPlan('First');
      final second = addPlan('Second');
      final stale = provider.taskPlan.revision;
      answer = (n) => switch (n) {
        1 => activate(first),
        2 || 6 => activate(second),
        3 || 7 => report('verify'),
        4 => activate(second, revision: stale),
        5 => call('manage_tasks', {
          'revision': provider.taskPlan.revision,
          'groupId': second,
          'operations': [
            {'op': 'activate'},
            {'op': 'update', 'id': 'verify', 'title': 'Bad edit'},
          ],
        }),
        8 => {'content': 'Done'},
        _ => throw StateError('Unexpected follow-up'),
      };
      await provider.sendMessage('Continue the first and then the second');
      expect(requests.length, 8);
      expect(receipt(2)['activeTaskId'], 'verify');
      expect(receipt(2)['revision'], receipt(1)['revision']);
      expect(receipt(4)['error'], contains('Revision conflict'));
      for (final i in [2, 4, 5]) {
        expect(receipt(i)['applied'], isFalse);
        expect(receipt(i)['groupId'], first);
      }
      expect(receipt(6)['revision'], receipt(3)['revision'] + 1);
      expect(receipt(6)['groupId'], second);
      expect(provider.taskPlan.tasks.single.title, 'Verify Second');
      expect(provider.taskPlan.groups.every((g) => g.finished), isTrue);
      expect(provider.error, isNull);
    });

    test('only repeated conflicts for the same target stop retries', () async {
      final provider = scope.provider;
      final source = addPlan('Source');
      final paused = addPlan('Paused', status: 'paused');
      final blocked = addPlan('Blocked', status: 'blocked');
      answer = (n) => switch (n) {
        1 => activate(source),
        2 => report('verify'),
        3 => activate(paused),
        4 || 5 || 7 => activate(blocked),
        6 => call('list_tasks', {'groupId': blocked}),
        _ => throw StateError('Did not stop retrying activation'),
      };
      await provider.sendMessage('Check plans');
      expect(requests.length, 7);
      expect(provider.error, isNull);
      expect(provider.busy, isFalse);
      expect(provider.messages.last.content, contains('3'));
      expect(provider.taskPlan.groupId, source);
      expect(provider.taskPlan.finished, isTrue);
      expect(provider.taskPlan.selectGroup(paused).tasks.single.status, 'paused');
      expect(provider.taskPlan.selectGroup(blocked).tasks.single.status, 'blocked');
      expect(provider.taskPlan.revision, receipt(2)['revision']);
    });
  });

  test('creating steps in a completed group starts a fresh checklist', () async {
    final provider = scope.provider;
    answer = (n) => switch (n) {
      1 => schedule(),
      2 => report('a'),
      3 => report('b'),
      4 => report('c'),
      6 => call('manage_tasks', {
        'revision': provider.taskPlan.revision,
        'groupId': provider.taskPlan.groupId,
        'operations': [
          {'op': 'create', 'id': 'next', 'title': 'Next batch'},
        ],
      }),
      7 => report('next'),
      _ => {'content': 'Done'},
    };
    await provider.sendMessage('Build');
    final first = provider.taskPlan;
    expect(first.finished, isTrue);
    await provider.sendMessage('Continue with another batch');
    final current = provider.taskPlan;
    expect(current.groupId, isNot(first.groupId));
    expect(current.tasks.single.id, 'next');
    expect(current.tasks.single.status, 'completed');
    expect(current.otherGroups.single.tasks, hasLength(3));
  });
  test('new requests, group lookup and follow-up edits survive conversation restore', () async {
    final provider = scope.provider;
    answer = (n) => switch (n) {
      1 => call('manage_tasks', {
        'planOnly': true,
        'revision': 0,
        'newGroupTitle': 'First goal',
        'operations': [
          {'op': 'create', 'id': 'a', 'title': 'First'},
        ],
      }),
      3 => call('manage_tasks', {
        'planOnly': true,
        'revision': 1,
        'operations': [
          {'op': 'create', 'title': 'Second'},
        ],
      }),
      5 => call('list_tasks', {'groupId': 'g1'}),
      6 => call('manage_tasks', {
        'planOnly': true,
        'revision': 2,
        'groupId': 'g1',
        'operations': [
          {'op': 'create', 'title': 'Follow-up'},
        ],
      }),
      _ => {'content': 'Answer'},
    };
    await provider.sendMessage('First goal');
    await provider.sendMessage('Second goal');
    expect(provider.taskPlan.tasks.single.title, 'Second');
    expect(provider.taskPlan.otherGroups.single.tasks.single.status, 'pending');
    await provider.sendMessage('One more thing about the first goal');
    final listed = jsonDecode(requests[5]['messages'].last['content']);
    expect(listed['groupId'], 'g1');
    expect(listed['groups'], hasLength(2));
    final snapshot = jsonDecode(
      jsonEncode(provider.snapshotWorkspaceConversation()),
    );
    provider.clearConversation();
    provider.restoreWorkspaceConversation(snapshot);
    expect(provider.taskPlan.groupTitle, 'First goal');
    expect(provider.taskPlan.tasks.map((t) => t.title), ['First', 'Follow-up']);
    expect(provider.taskPlan.otherGroups.single.tasks.single.title, 'Second');
  });
  test('model and UI share plan, list notes, persist and clear', () async {
    final provider = scope.provider;
    provider.editTaskPlan([
      {
        'op': 'create',
        'id': 'a',
        'title': 'First',
        'status': 'completed',
      },
    ], expectedRevision: 0);
    answer = (n) => switch (n) {
      1 => call('manage_tasks', {
        'planOnly': true,
        'revision': 1,
        'operations': [
          {'op': 'update', 'id': 'a', 'note': 'Verified'},
          {
            'op': 'create',
            'id': 'b',
            'title': 'Second',
            'dependencies': ['a'],
            'note': 'keep note',
          },
        ],
      }),
      2 => call('list_tasks', {}),
      _ => {'content': 'Answer'},
    };
    await provider.sendMessage('Plan work');
    expect(requests, hasLength(3));
    expect(requests.first['tools'].toString(), contains('manage_tasks'));
    expect(requests.first['messages'].toString(), contains('First'));
    expect(requests[1]['messages'].toString(), contains('keep note'));
    expect(
      jsonDecode(requests.last['messages'].last['content'])['tasks'],
      hasLength(2),
    );
    expect(provider.taskPlan.nextReady?.id, 'b');
    final snapshot = jsonDecode(
      jsonEncode(provider.snapshotWorkspaceConversation()),
    );
    provider.clearConversation();
    expect(provider.taskPlan.tasks, isEmpty);
    provider.restoreWorkspaceConversation(snapshot);
    expect(provider.taskPlan.revision, 2);
    expect(provider.taskPlan.tasks.first.note, 'Verified');
    expect(provider.taskPlan.tasks.last.note, 'keep note');
  });
  test(
    'in-flight model cannot clobber user edit even with guessed revision',
    () async {
      final provider = scope.provider;
      answer = (n) {
        if (n > 1) return {'content': 'Updated'};
        provider.editTaskPlan([
          {'op': 'create', 'id': 'x', 'title': 'Manual'},
        ], expectedRevision: 0);
        return call('manage_tasks', {
          'revision': 1,
          'operations': [
            {'op': 'update', 'id': 'x', 'title': 'Stale'},
          ],
        });
      };
      await provider.sendMessage('Work');
      expect(requests, hasLength(2));
      expect(
        requests.last['messages'].last['content'],
        contains('Plan changed'),
      );
      expect(provider.taskPlan.tasks.single.title, 'Manual');
    },
  );
  test('reopening a running plan never launches work', () async {
    final provider = scope.provider;
    provider.editTaskPlan([
      {'op': 'create', 'title': 'Check', 'status': 'running'},
    ], expectedRevision: 0);
    final snapshot = jsonDecode(
      jsonEncode(provider.snapshotWorkspaceConversation()),
    );
    provider.clearConversation();
    provider.restoreWorkspaceConversation(snapshot);
    expect(provider.taskPlan.tasks.single.status, 'interrupted');
    final interrupted = provider.taskPlan.tasks.single;
    expect(interrupted.needsRetry, isTrue);
    expect(requests, isEmpty);
    answer = (n) => switch (n) {
      1 => call('manage_tasks', {
        'revision': provider.taskPlan.revision,
        'groupId': provider.taskPlan.groupId,
        'operations': [{'op': 'retry', 'id': interrupted.id}],
      }),
      2 => report(interrupted.id),
      _ => {'content': 'Done'},
    };
    await provider.sendMessage('Continue checking');
    expect(requests.length, 3);
    expect(provider.taskPlan.tasks.single.status, 'completed');
  });
  for (final confirm in [false, true]) {
    test('parked cancellation requires confirmation: $confirm', () async {
      final provider = scope.provider;
      provider.workspaceToolDefinitions = [
        {
          'type': 'function',
          'function': {'name': 'list_agents'},
        },
      ];
      provider.workspaceToolHandler = (_, _) async {
        await provider.sendMessage('Cancel previous task', independent: true);
        return {'result': 'ok'};
      };
      answer = (n) => switch (n) {
        1 => call('list_agents', {}),
        2 => call('control_task_flow', {
          'flow_id': provider.messages.first.id,
          'action': 'cancel',
        }),
        _ => {'content': 'Done'},
      };
      final ready = Completer<void>();
      provider.addListener(() {
        if (provider.pendingUserInput != null && !ready.isCompleted) {
          ready.complete();
        }
      });
      final turn = provider.sendMessage('Original');
      await ready.future.timeout(const Duration(seconds: 5));
      expect(provider.parkedTaskCount, 1);
      final prompt = provider.pendingUserInput!;
      final q = prompt.questions.single;
      expect(q.question, contains('Original'));
      provider.resolveUserInput(prompt.id, {
        q.id: [q.options[confirm ? 1 : 0].label],
      });
      await turn;
      expect(
        jsonDecode(
          (requests[2]['messages'] as List).lastWhere(
            (m) => m['role'] == 'tool' && m['tool_call_id'] == 'call-2',
          )['content'],
        )['applied'],
        confirm,
      );
      expect(
        provider.messages[1].status,
        confirm ? AiResponseStatus.stopped : AiResponseStatus.completed,
      );
    });
  }
}
