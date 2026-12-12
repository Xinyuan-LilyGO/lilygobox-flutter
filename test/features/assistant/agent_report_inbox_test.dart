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
import 'package:lilygobox/features/assistant/state/provider.dart';

import 'assistant_test_scope.dart';

void main() {
  late AssistantTestScope scope;
  late AiAssistantProvider agent;
  late Completer<void> started;
  late Completer<void> release;
  final requests = <List<dynamic>>[];
  final tools = <String>[];
  var failFirst = false;
  var retryFirst = false;

  setUp(() async {
    final theme = ThemeProvider();
    final language = LanguageProvider();
    final shell = AppShellProvider();
    final split = SplitViewProvider();
    started = Completer<void>();
    release = Completer<void>();
    requests.clear();
    tools.clear();
    failFirst = false;
    retryFirst = false;
    scope = await createAssistantTestScope(
      theme: theme,
      language: language,
      shell: shell,
      splitView: split,
      client: MockClient((request) async {
        requests.add(jsonDecode(request.body)['messages'] as List);
        final first = requests.length == 1;
        if (first) {
          started.complete();
          await release.future;
          if (retryFirst) return http.Response('Busy', 503);
          if (failFirst) return http.Response('Unauthorized', 401);
        }
        final message = first && tools.isNotEmpty
            ? {
                'tool_calls': [
                  for (final name in tools)
                    {
                      'id': 'call-$name',
                      'type': 'function',
                      'function': {'name': name, 'arguments': '{}'},
                    },
                ],
              }
            : {
                'content': first
                    ? 'Original answer'
                    : tools.isEmpty
                    ? 'NO_REPLY'
                    : 'Combined answer',
              };
        return http.Response(
          jsonEncode({
            'choices': [
              {'message': message},
            ],
          }),
          200,
        );
      }),
    );
    addTearDown(() {
      if (!release.isCompleted) release.complete();
      scope.dispose();
      theme.dispose();
      language.dispose();
      shell.dispose();
      split.dispose();
    });
    agent = scope.provider;
    await agent.initialized;
    await agent.saveService(
      name: 'Fixture',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['test-model'],
      apiKey: 'test-key',
    );
    agent.autoSaveMemory = false;
  });

  Future<void> report(String id, {String source = 'child-a'}) =>
      agent.receiveAgentMessage(
        sourceId: source,
        sourceTitle: 'Worker $source',
        sourceKind: 'permanent',
        content: 'Same finding',
        reportId: id,
      );

  // 只检查实际发往模型的上下文，不把工具定义和界面过程记录算作投递。
  String contextText(Iterable<dynamic> messages) =>
      messages.map((m) => m['content']).join('\n');

  test(
    'wait wins over batch injection and each report ID is consumed once',
    () async {
      tools.addAll(['get_agent_topology', 'wait_agents']);
      agent.workspaceToolDefinitions = [
        for (final name in tools)
          {
            'type': 'function',
            'function': {'name': name},
          },
      ];
      final ran = <String>[];
      agent.workspaceToolHandler = (name, _) async {
        ran.add(name);
        if (ran.length == 1) {
          await report('report-001');
          await report('report-001');
          await report('report-002');
          await report('report-wait', source: 'child-b');
        } else if (name == 'wait_agents') {
          // 模拟等待工具：只取目标来源，其他汇报必须在工具批次完成后才注入。
          final selected = agent.takePendingAgentReports({'child-b'});
          return {
            'reports': [
              for (final m in selected)
                {...?m.toolArguments, 'message_id': m.id, 'message': m.content},
            ],
          };
        }
        return {'result': name};
      };
      release.complete();
      await agent.sendMessage('Collect the findings');
      expect(ran, tools);
      expect(requests, hasLength(2));
      final messages = requests.last;
      final lastTool = messages.lastIndexWhere((m) => m['role'] == 'tool');
      expect(messages.where((m) => m['role'] == 'tool'), hasLength(2));
      expect(
        contextText(messages.take(lastTool + 1)),
        isNot(contains('report-001')),
      );
      expect(messages[lastTool]['content'], contains('report-wait'));
      expect('report-wait'.allMatches(contextText(messages)), hasLength(1));
      final injected = contextText(messages.skip(lastTool + 1));
      final payload = jsonDecode(injected) as Map;
      expect(payload['type'], 'agent_reports');
      final reports = payload['reports'] as List;
      expect(reports.map((m) => m['message_id']), ['report-001', 'report-002']);
      for (final m in reports) {
        expect(m['source_agent_id'], 'child-a');
        expect(m['message'], 'Same finding');
        expect(m['created_at'], isNotEmpty);
      }
      expect(agent.pendingAgentReports, isEmpty);
      expect(agent.pendingGuidance, isEmpty);
      expect(agent.messages.last.content, 'Combined answer');
      expect(
        agent.messages
            .expand((m) => m.processEvents)
            .any((e) => e.toolName == 'agent_reports'),
        isTrue,
      );
    },
  );

  test(
    'late reports trigger one silent follow-up without becoming user input',
    () async {
      final turn = agent.sendMessage('Summarize');
      await started.future;
      await report('report-101');
      await report('report-102', source: 'child-b');
      expect(agent.pendingAgentReports, hasLength(2));
      expect(agent.pendingGuidance, isEmpty);
      expect(requests, hasLength(1));
      release.complete();
      await turn;
      expect(requests, hasLength(2));
      final context = contextText(requests.last);
      expect(context, contains('report-101'));
      expect(context, contains('report-102'));
      expect(agent.pendingAgentReports, isEmpty);
      expect(
        agent.messages.where((m) => m.role == 'user').map((m) => m.content),
        ['Summarize'],
      );
      expect(
        agent.messages.where((m) => m.content.isNotEmpty).map((m) => m.content),
        ['Summarize', 'Original answer'],
      );
      expect(agent.error, isNull);
      // 已确认的 ID 再次送达时，即使智能体已经空闲也不能重新唤醒。
      await report('report-101');
      expect(requests, hasLength(2));
      expect(agent.messages, hasLength(2));
    },
  );

  test(
    'wait takes only selected reports, leaving normal guidance alone',
    () async {
      final turn = agent.sendMessage('Wait for findings');
      await started.future;
      await report('report-201');
      await report('report-202', source: 'child-b');
      await agent.sendMessage('Human follow-up');
      await agent.receiveAgentMessage(
        sourceId: 'parent',
        sourceTitle: 'Parent',
        content: 'Assignment',
      );
      expect(agent.hasPendingAgentReports({'child-a'}), isTrue);
      final selected = agent.takePendingAgentReports({'child-a'});
      expect(selected.single.id, 'report-201');
      expect(selected.single.toolArguments?['source_agent_id'], 'child-a');
      expect(agent.takePendingAgentReports({'child-a'}), isEmpty);
      expect(
        agent.pendingAgentReports.single.toolArguments?['source_agent_id'],
        'child-b',
      );
      expect(agent.pendingGuidance.map((m) => m.content), [
        'Human follow-up',
        'Assignment',
      ]);
      agent.stopGeneration();
      release.complete();
      await turn;
      expect(requests, hasLength(1));
    },
  );

  test(
    'retry uses a frozen batch and leaves newer reports for the next request',
    () async {
      retryFirst = true;
      final turn = report('report-401');
      await started.future;
      await report('report-402');
      await report('report-401');
      release.complete();
      await turn;
      expect(requests, hasLength(3));
      expect(requests[0], requests[1]);
      expect(contextText(requests.first), isNot(contains('report-402')));
      expect('report-402'.allMatches(contextText(requests.last)), hasLength(1));
      expect(agent.pendingAgentReports, isEmpty);
      await report('report-401');
      expect(requests, hasLength(3));
      expect(
        agent.messages.any((m) => m.content.contains('NO_REPLY')),
        isFalse,
      );
    },
  );

  test('in-flight snapshot restores unacknowledged IDs, not consumed or cancelled ones', () async {
    failFirst = true;
    final turn = report('report-501');
    await started.future;
    await report('report-502');
    agent.cancelAgentReport('report-502');
    final restored = agent.forkForWorkspace();
    addTearDown(restored.dispose);
    restored.restoreWorkspaceConversation(
      jsonDecode(jsonEncode(agent.snapshotWorkspaceConversation())),
    );
    expect(restored.busy, isFalse);
    expect(restored.pendingAgentReports.single.id, 'report-501');
    expect(restored.hasAgentReport('report-502'), isTrue);
    release.complete();
    await turn;
    expect(agent.pendingAgentReports.single.id, 'report-501');
    expect(requests, hasLength(1));
    await agent.sendMessage('Resume work');
    expect(requests, hasLength(2));
    expect('report-501'.allMatches(contextText(requests.last)), hasLength(1));
    expect(contextText(requests.last), isNot(contains('report-502')));
    expect(agent.pendingAgentReports, isEmpty);
    expect(agent.messages.last.content, 'NO_REPLY');
  });

  for (final stop in [true, false]) {
    test(
      'reports survive ${stop ? 'stop' : 'failure'} and restore without waking',
      () async {
        failFirst = !stop;
        // 空闲时收到新汇报即发起处理，尚未得到响应的批次也不能丢失。
        final turn = report('report-301');
        await started.future;
        expect(contextText(requests.single), contains('report-301'));
        await report('report-302');
        if (stop) agent.stopGeneration();
        release.complete();
        await turn;
        expect(agent.pendingAgentReports.map((m) => m.id), [
          'report-301',
          'report-302',
        ]);
        expect(agent.pendingGuidance, isEmpty);
        expect(
          agent.messages.last.status,
          stop ? AiResponseStatus.stopped : AiResponseStatus.failed,
        );
        final restored = agent.forkForWorkspace();
        addTearDown(restored.dispose);
        restored.restoreWorkspaceConversation(
          jsonDecode(jsonEncode(agent.snapshotWorkspaceConversation())),
        );
        await Future<void>.delayed(Duration.zero);
        expect(
          restored.pendingAgentReports.first.toolArguments?['source_agent_id'],
          'child-a',
        );
        expect(restored.pendingAgentReports.map((m) => m.id), [
          'report-301',
          'report-302',
        ]);
        expect(restored.pendingGuidance, isEmpty);
        expect(restored.busy, isFalse);
        expect(requests, hasLength(1));
      },
    );
  }
}
