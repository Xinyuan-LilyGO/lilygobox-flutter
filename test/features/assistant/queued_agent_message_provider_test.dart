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

import 'package:lilygobox/features/assistant/state/provider.dart'
    show AiTaskControls;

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

  Future<void> queue(String id, {String source = 'parent'}) =>
      scope.provider.receiveAgentMessage(
        sourceId: source,
        sourceTitle: 'Manager',
        sourceKind: 'worker',
        messageId: id,
        content: 'Original $id',
        delegatedApproval: (
          origin: scope.provider,
          request: 'Human request',
          attachments: const [],
          assignments: ['Original $id'],
          isCurrent: () => true,
        ),
      );
  String manage(
    String mode,
    String id, {
    String source = 'parent',
    String? text,
  }) => scope.provider.manageQueuedAgentMessage(
    sourceId: source,
    messageId: id,
    mode: mode,
    message: text,
  );
  late Completer<void> ready;
  late Completer<void> release;
  late List<String?> authorizations;
  setUp(() {
    ready = Completer<void>();
    release = Completer<void>();
    authorizations = [];
    answer = (n) async {
      authorizations.add(scope.provider.captureDelegatedApproval()?.request);
      if (n == 1) {
        ready.complete();
        await release.future;
      }
      return {'content': 'Done $n'};
    };
  });

  test(
    'source-only edit preserves queue identity but drops old delegation',
    () async {
      final a = scope.provider;
      final turn = a.sendMessage('Start');
      await ready.future;
      await queue('one');
      await queue('two', source: 'other');
      await a.sendMessage('human');
      final [first, second, human] = a.pendingGuidance;
      expect(first.id, 'one');
      await expectLater(queue('one'), throwsFormatException);
      for (final mode in ['cancel', 'edit', 'guide', 'insert']) {
        for (final id in [second.id, human.id, a.messages.first.id]) {
          expect(
            () => manage(mode, id, text: mode == 'edit' ? 'forbidden' : null),
            throwsStateError,
          );
        }
      }
      expect(() => manage('edit', 'one', text: '  '), throwsFormatException);
      expect(
        () => manage('cancel', 'one', text: 'unexpected'),
        throwsFormatException,
      );
      expect(manage('edit', 'one', text: ' revised '), 'edited');
      final edited = a.pendingGuidance.first;
      expect(edited.id, first.id);
      expect(edited.createdAt, first.createdAt);
      expect(edited.toolArguments, first.toolArguments);
      expect(edited.content, 'revised');
      expect(manage('cancel', 'two', source: 'other'), 'cancelled');
      expect(() => manage('cancel', 'two', source: 'other'), throwsStateError);
      release.complete();
      await turn;
      expect(authorizations, ['Start', null, 'human']);
      expect(jsonEncode(requests), isNot(contains('Original one')));
      expect(jsonEncode(requests), isNot(contains('Original two')));
      expect(() => manage('cancel', 'one'), throwsStateError);
    },
  );

  test(
    'insert is independent, not a wait report, and retains source identity',
    () async {
      final a = scope.provider;
      final turn = a.sendMessage('Start');
      await ready.future;
      await a.sendMessage('normal');
      await queue('priority');
      a.promoteIndependent('priority');
      a.queueIndependent('priority');
      expect(a.pendingGuidance, hasLength(2));
      expect(manage('insert', 'priority'), 'inserted');
      expect(a.pendingGuidance.single.content, 'normal');
      expect(a.isIndependentPending('priority'), isTrue);
      expect(a.takePendingAgentReports({'parent'}), isEmpty);
      expect(() => manage('cancel', 'priority'), throwsStateError);
      release.complete();
      await turn;
      final users = a.messages.where((m) => m.role == 'user').toList();
      expect(users.map((m) => m.content), [
        'Start',
        'Original priority',
        'normal',
      ]);
      expect(users[1].flowInputId, isNull);
      expect(users[1].toolName, 'agent_message');
      expect(users[1].toolArguments?['delivery_mode'], 'insert');
      expect(users[1].toolArguments?['source_agent_id'], 'parent');
      expect(authorizations, ['Start', 'Human request', 'normal']);
      expect(
        jsonEncode(requests[1]['messages']),
        contains('connected_task_message'),
      );
    },
  );

  test('guide redirects same turn and protects in-flight message', () async {
    final a = scope.provider;
    final turn = a.sendMessage('Start');
    await ready.future;
    await queue('guide');
    expect(manage('edit', 'guide', text: 'change direction'), 'edited');
    expect(manage('guide', 'guide'), 'guided');
    expect(a.pendingTurnSteerId, 'guide');
    expect(() => manage('cancel', 'guide'), throwsStateError);
    expect(() => manage('edit', 'guide', text: 'race'), throwsStateError);
    release.complete();
    await turn;
    final guided = a.messages.singleWhere((m) => m.id == 'guide');
    expect(guided.flowInputId, a.messages.first.id);
    expect(guided.toolName, 'agent_message');
    expect(guided.toolArguments?['delivery_mode'], 'guide');
    expect(authorizations, ['Start', null]);
    expect(jsonEncode(requests.last['messages']), contains('change direction'));
  });

  test(
    'paused flow and manually stopped agent cannot be restarted by source',
    () async {
      final a = scope.provider;
      final turn = a.sendMessage('Start');
      await ready.future;
      await queue('waiting');
      a.setFlowPaused(a.messages.first.id, true);
      for (final mode in ['guide', 'insert']) {
        expect(() => manage(mode, 'waiting'), throwsStateError);
      }
      a.stopGeneration();
      release.complete();
      await turn;
      expect(a.manuallyPaused, isTrue);
      await queue('after-stop');
      for (final mode in ['guide', 'insert']) {
        expect(() => manage(mode, 'after-stop'), throwsStateError);
      }
      expect(manage('edit', 'after-stop', text: 'new text'), 'edited');
      expect(manage('cancel', 'waiting'), 'cancelled');
      expect(a.manuallyPaused, isTrue);
      expect(a.busy, isFalse);
      expect(requests, hasLength(1));
    },
  );
}
