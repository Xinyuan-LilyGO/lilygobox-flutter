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
import 'package:lilygobox/features/assistant/domain/task_plan.dart';

import 'package:lilygobox/features/assistant/state/provider.dart';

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
  test(
    'deleting the resumed task keeps only the inserted question across restore',
    () async {
      final a = scope.provider;
      a.workspaceToolDefinitions = [
        {
          'type': 'function',
          'function': {'name': 'list_agents'},
        },
      ];
      a.workspaceToolHandler = (_, _) async {
        await a.sendMessage('Side question', independent: true);
        return {'result': 'original tool output'};
      };
      answer = (n) => switch (n) {
        1 => call('list_agents', {}),
        2 => {'content': 'Side answer'},
        _ => {'content': 'Original resumed'},
      };
      await a.sendMessage('Original');
      final root = a.messages.first.id;
      expect(requests, hasLength(3));
      expect(jsonEncode(requests), isNot(contains('historyOwners')));
      final saved = a.snapshotWorkspaceConversation();
      expect(jsonEncode(saved['history']), contains('original tool output'));
      a.clearConversation();
      a.restoreWorkspaceConversation({
        ...saved,
        'summary': 'Original compacted',
      });
      a.deleteTaskRecord(root);
      final clean = a.snapshotWorkspaceConversation();
      expect(clean['summary'], '');
      expect((clean['history'] as List).map((r) => r['content']), [
        'Side question',
        'Side answer',
      ]);
      expect(a.messages.map((m) => m.content), [
        'Side question',
        'Side answer',
      ]);
      a.clearConversation();
      a.restoreWorkspaceConversation(clean);
      await a.sendMessage('Continue');
      expect(
        jsonEncode(requests.last['messages']),
        isNot(contains('Original')),
      );
      expect(jsonEncode(requests.last['messages']), contains('Side answer'));
    },
  );

  test('nested guidance, optional plans, and rollback on unknown group', () {
    final a = scope.provider;
    const create = {'op': 'create', 'title': 'First'};
    final plan = const TaskPlan.empty().apply(
      [create],
      user: false,
      expectedRevision: 0,
      newGroupTitle: 'First',
    );
    final rows = [
      for (final (id, parent) in [
        ('a', null),
        ('b', 'a'),
        ('c', 'b'),
        ('d', null),
      ]) ...[
        AiMessage(id: id, role: 'user', content: id, flowInputId: parent),
        AiMessage(
          id: 'r$id',
          role: 'assistant',
          content: 'answer $id',
          flowInputId: id,
          processingSteps: [
            if (id == 'c')
              AiProcessingStep(
                name: 'manage_tasks',
                succeeded: true,
                arguments: const {
                  'revision': 0,
                  'newGroupTitle': 'First',
                  'operations': [create],
                },
                output: '{"groupId":"g1","revision":1}',
              ),
          ],
        ),
      ],
    ];
    a.restoreDecodedConversation((
      metadata: <String, dynamic>{'taskPlan': plan.toJson()},
      messages: rows,
      history: [
        for (final row in rows)
          <String, Object?>{'role': row.role, 'content': row.content},
      ],
    ));
    a.editTaskPlan(
      [
        {'op': 'create', 'title': 'Other'},
      ],
      expectedRevision: 1,
      newGroupTitle: 'Other',
    );
    final snapshot = jsonEncode(a.snapshotWorkspaceConversation());
    expect(() => a.deleteTaskRecords({'a', 'missing'}), throwsFormatException);
    expect(() => a.deleteTaskRecords({'a', 'b'}), throwsFormatException);
    final plans = a.taskPlan.groups.toList();
    expect(
      () => a.deletePlanGroups([plans.first, plans.first]),
      throwsFormatException,
    );
    expect(() => a.deleteTaskRecord('b'), throwsFormatException);
    expect(
      () => a.deleteTaskRecord('d', planIds: {'g1'}),
      throwsFormatException,
    );
    expect(
      () => a.deleteTaskRecord('a', planIds: {'g1', 'g2'}),
      throwsFormatException,
    );
    expect(
      () => a.deleteTaskRecord('a', planIds: {'g1', 'bad'}),
      throwsFormatException,
    );
    expect(jsonEncode(a.snapshotWorkspaceConversation()), snapshot);
    a.deleteTaskRecord('a', planIds: {'g1'});
    expect(a.taskPlan.groups.single.groupTitle, 'Other');
    expect(a.messages.map((m) => m.id), ['d', 'rd']);
    expect(a.snapshotWorkspaceConversation()['history'], hasLength(2));
    a.clearConversation();
    a.restoreWorkspaceConversation(jsonDecode(snapshot));
    a.deleteTaskRecords({'a', 'd'});
    expect(a.messages, isEmpty);
    expect(a.snapshotWorkspaceConversation()['history'], isEmpty);
    a.deletePlanGroups(a.taskPlan.groups.toList());
    expect(a.taskPlan.groups, isEmpty);
  });

  test('unverified legacy interleaving is refused without mutation', () {
    final a = scope.provider;
    a.restoreDecodedConversation((
      metadata: <String, dynamic>{},
      messages: [
        AiMessage(id: 'a', role: 'user', content: 'same'),
        AiMessage(id: 'b', role: 'user', content: 'same'),
        AiMessage(
          id: 'r',
          role: 'assistant',
          content: 'late',
          flowInputId: 'a',
        ),
      ],
      history: [
        for (final text in ['same', 'same'])
          <String, Object?>{'role': 'user', 'content': text},
        <String, Object?>{'role': 'assistant', 'content': 'late'},
      ],
    ));
    final saved = jsonEncode(a.snapshotWorkspaceConversation());
    expect(() => a.deleteTaskRecord('a'), throwsFormatException);
    expect(jsonEncode(a.snapshotWorkspaceConversation()), saved);
  });

  test('refuse while active, remove stopped continuation', () async {
    final a = scope.provider;
    final ready = Completer<void>();
    final result = Completer<Map<String, dynamic>>();
    answer = (_) {
      ready.complete();
      return result.future;
    };
    final turn = a.sendMessage('Stop me');
    await ready.future;
    final id = a.messages.first.id;
    expect(() => a.deleteTaskRecord(id), throwsFormatException);
    a.stopGeneration();
    result.complete({'content': 'late'});
    await turn;
    expect(a.canContinue, isTrue);
    a.deleteTaskRecord(id);
    expect(a.canContinue, isFalse);
    expect(a.messages, isEmpty);
    expect(a.snapshotWorkspaceConversation()['history'], isEmpty);
  });

  test('clear searchable summary copies without removing a surviving task', () {
    final a = scope.provider;
    final step = AiProcessingStep(
      name: 'compact_context',
      arguments: const {},
      succeeded: true,
      output: 'sensitive summary',
    );
    final event = AiProcessEvent(
      type: AiProcessEventType.action,
      elapsed: Duration.zero,
      action: step,
    );
    a.restoreDecodedConversation((
      metadata: <String, dynamic>{'summary': 'sensitive summary'},
      messages: [
        AiMessage(id: 'a', role: 'user', content: 'remove'),
        AiMessage(id: 'b', role: 'user', content: 'keep'),
        AiMessage(
          id: 'r',
          role: 'assistant',
          flowInputId: 'b',
          content: 'retained',
          processEvents: [event],
        ),
        AiMessage(
          id: 'compact',
          role: 'compaction',
          content: '',
          processingSteps: [step],
          processEvents: [event],
        ),
      ],
      history: <Map<String, Object?>>[],
    ));
    a.deleteTaskRecord('a');
    expect(a.messages.map((m) => m.id), ['b', 'r']);
    expect(
      jsonEncode(a.snapshotWorkspaceConversation()),
      isNot(contains('sensitive summary')),
    );
  });

  test('refuse a tool pair split across different owners', () {
    final a = scope.provider;
    a.restoreDecodedConversation((
      metadata: <String, dynamic>{
        'historyOwners': ['a', 'a', 'b'],
      },
      messages: [
        AiMessage(id: 'a', role: 'user', content: 'first'),
        AiMessage(id: 'b', role: 'user', content: 'other'),
      ],
      history: <Map<String, Object?>>[
        {'role': 'user', 'content': 'first'},
        {
          'role': 'assistant',
          'tool_calls': [
            {'id': 'one'},
          ],
        },
        {'role': 'tool', 'tool_call_id': 'one', 'content': 'answer'},
      ],
    ));
    expect(() => a.deleteTaskRecord('a'), throwsFormatException);
    expect(a.messages, hasLength(2));
  });
}
