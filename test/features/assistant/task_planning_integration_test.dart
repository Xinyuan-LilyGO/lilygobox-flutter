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
  late Map<String, dynamic> Function(int) answer;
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
              {'message': answer(requests.length)},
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

  test('resuming a dormant plan restarts only its pending step', () async {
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
    answer=(n)=>n==1?report('b'):{'content':'done'};
    a.editTaskPlan([{'op':'update','id':'b','status':'pending'}],expectedRevision:a.taskPlan.revision);
    for(var i=0;i<100 && (requests.isEmpty || a.busy);i++) {
      await Future<void>.delayed(const Duration(milliseconds:10));
    }
    expect(requests,hasLength(2));
    expect(a.taskPlan.groups.single.groupId,id);
    expect(a.taskPlan.finished,isTrue);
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
  for (final status in ['blocked', 'failed']) {
    test('$status stops the group until UI retry', () async {
      final a = scope.provider;
      answer = (n) => switch (n) {
        1 => schedule(),
        2 => report('a', status: status),
        3 => report('a'),
        4 => report('b'),
        5 => report('c'),
        _ => {'content': 'Done'},
      };
      await a.sendMessage('Build');
      expect(requests, hasLength(2));
      expect(a.taskPlan.nextReady, isNull);
      expect(a.messages.last.content, contains('Verified result for a'));
      a.editTaskPlan([
        {'op': 'retry', 'id': 'a'},
      ], expectedRevision: a.taskPlan.revision);
      for (var i = 0; i < 100 && (requests.length == 2 || a.busy); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(requests, hasLength(6));
      expect(a.taskPlan.finished, isTrue);
    });
  }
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
    expect(requests, hasLength(4));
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
    expect(requests, hasLength(4));
    expect(provider.taskPlan.tasks.last.status, 'pending');
    expect(provider.taskPlan.tasks.first.status, 'failed');
    expect(provider.taskPlan.tasks[1].status, 'pending');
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
      provider.removeListener(check);
      provider.editTaskPlan([{'op':'update','id':'b','status':resume?'pending':'cancelled'}],expectedRevision:provider.taskPlan.revision);
      await run.timeout(const Duration(seconds: 4));
      expect(seen, ['a',if(resume)'b','c']);
      expect(provider.taskPlan.finished,isTrue);
    });
  }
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
    expect(provider.taskPlan.tasks.single.status, 'paused');
    expect(requests, isEmpty);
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
