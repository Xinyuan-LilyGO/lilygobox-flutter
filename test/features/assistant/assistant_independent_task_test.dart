// 验证同一会话中的独立提问只在工具批次边界切换任务。
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/features/assistant/data/assistant_tools.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/domain/permissions.dart';
import 'package:lilygobox/features/assistant/state/provider.dart';

import 'assistant_test_scope.dart';

// 进程只由测试显式结束，不依赖机器速度、真实命令或本机审批配置。
class _ProcessTools extends AssistantTools {
  final waiting = Completer<String>();
  final exit = Completer<void>();
  final calls = <AiPreparedTool>[];

  @override
  Future<AiPreparedTool> prepare(
    String name,
    Map<String, Object?> arguments,
  ) async => AiPreparedTool(name, arguments);

  @override
  Future<List<AiPermissionCategory>> requiredApprovals(
    AiPreparedTool tool,
    AiPermissions permissions,
  ) async => const [];

  @override
  Future<String> execute(
    AiPreparedTool tool, {
    Future<void>? abort,
    bool Function()? isCancelled,
    bool commandSafetyApproved = false,
    bool allowAllPermissions = false,
  }) async {
    calls.add(tool);
    return jsonEncode({
      'process_id': 'process-fixture',
      'running': !exit.isCompleted,
      'output_cursor': 0,
      'output': exit.isCompleted ? 'job-finished' : '',
      'exit_code': exit.isCompleted ? 0 : null,
      'timed_out': false,
      'stopped': false,
    });
  }

  @override
  Future<void> waitForProcessExit(String id) {
    if (!waiting.isCompleted) waiting.complete(id);
    return exit.future;
  }
}

void main() {
  const tools = ['get_agent_topology', 'list_agents'];
  late AiAssistantProvider provider;
  late Completer<void> secondStarted;
  late Completer<void> finishSecond;
  late String originalId;
  late bool independent;
  late _ProcessTools process;
  late bool runProcess;
  var failQuestion = false;
  var interruptAgain = false;
  final requests = <Map<String, dynamic>>[];
  final executed = <String>[];

  List<Map> history(int index) =>
      (requests[index]['messages'] as List).cast<Map>();
  AiMessage reply(String id) =>
      provider.messages.singleWhere((m) => m.id == id);

  AiMessage expectContinuation(String id, String answer) {
    final previous = reply(id);
    final next = provider.messages.last;
    expect(previous.status, AiResponseStatus.completed);
    expect(previous.flowInputId, provider.messages.first.id);
    expect(previous.nextReplyId, next.id);
    expect(next.id, isNot(id));
    expect(next.role, 'assistant');
    expect(next.flowInputId, previous.flowInputId);
    expect(next.previousReplyId, id);
    expect(next.nextReplyId, isNull);
    expect(next.status, AiResponseStatus.completed);
    expect(next.content, answer);
    expect(previous.content, isNot(contains(answer)));
    return next;
  }

  Map<String, Object?> call(
    String name, [
    Map<String, Object?> args = const {},
  ]) => {
    'id': 'call-$name',
    'type': 'function',
    'function': {'name': name, 'arguments': jsonEncode(args)},
  };

  setUp(() async {
    final theme = ThemeProvider();
    final language = LanguageProvider();
    final shell = AppShellProvider();
    final split = SplitViewProvider();
    secondStarted = Completer<void>();
    finishSecond = Completer<void>();
    independent = true;
    runProcess = false;
    failQuestion = false;
    interruptAgain = false;
    process = _ProcessTools();
    requests.clear();
    executed.clear();
    final scope = await createAssistantTestScope(
      theme: theme,
      language: language,
      shell: shell,
      splitView: split,
      tools: process,
      client: MockClient((request) async {
        requests.add(
          jsonDecode(utf8.decode(request.bodyBytes)) as Map<String, dynamic>,
        );
        final index = requests.length;
        // 在第二次请求已发出、模型尚未回答时检查挂起状态，避免依赖定时器。
        if (index == 2) {
          secondStarted.complete();
          await finishSecond.future;
          if (failQuestion) return http.Response('{}', 400);
        }
        final message = switch ((runProcess, index)) {
          (true, 1) => {
            'tool_calls': [
              call('run_command', {
                'executable': 'fixture',
                'arguments': <String>[],
                'working_directory': Directory.current.path,
                'reason': 'Wait for completion',
                'yield_ms': 0,
                'wait_for_exit': true,
              }),
            ],
          },
          (true, 3) => {
            'tool_calls': [
              call('read_process', {
                'process_id': 'process-fixture',
                'cursor': 0,
              }),
            ],
          },
          (false, 1) => {
            'tool_calls': [for (final name in tools) call(name)],
          },
          (false, 3) when interruptAgain => {
            'tool_calls': [
              {...call(tools.last), 'id': 'call-again'},
            ],
          },
          (false, 4) when interruptAgain => {'content': 'Fourth response'},
          (false, 5) when interruptAgain => {'content': 'Final response'},
          (_, 2) => {'content': 'Second response'},
          _ => {'content': runProcess ? 'Process answer' : 'Third response'},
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
      if (!finishSecond.isCompleted) finishSecond.complete();
      scope.dispose();
      if (!process.exit.isCompleted) process.exit.complete();
      theme.dispose();
      language.dispose();
      shell.dispose();
      split.dispose();
    });
    provider = scope.provider;
    await provider.initialized;
    await provider.saveService(
      name: 'Fixture',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['shared-model'],
      apiKey: 'test-key',
    );
    provider.autoSaveMemory = false;
    provider.workspaceToolDefinitions = [
      for (final name in tools)
        {
          'type': 'function',
          'function': {'name': name},
        },
    ];
    provider.workspaceToolHandler = (name, _) async {
      executed.add(name);
      if (name == tools.first) {
        originalId = provider.messages.last.id;
        if (independent) {
          await provider.sendMessage('新问题', independent: true);
        } else {
          await provider.sendMessage('新问题');
        }
      }
      if (interruptAgain && executed.length == 3) {
        await provider.sendMessage('再次打断', independent: true);
      }
      return {'result': name};
    };
  });

  test(
    'independent input waits for the batch and appends a linked reply',
    () async {
      final turn = provider.sendMessage('原任务');
      await secondStarted.future.timeout(const Duration(seconds: 5));
      expect(executed, tools);
      expect(provider.parkedTaskCount, 1);
      expect(provider.isParkedReply(originalId), isTrue);
      final newId = provider.messages.last.id;
      expect(newId, isNot(originalId));
      expect(provider.isParkedReply(newId), isFalse);
      expect(provider.messages.map((m) => m.role), [
        'user',
        'assistant',
        'user',
        'assistant',
      ]);
      expect(provider.messages[1].id, originalId);
      expect(provider.messages[2].content, '新问题');
      final parked = reply(originalId);
      expect(parked.status, isNot(AiResponseStatus.completed));
      final closed = provider.chatSegment(parked);
      expect(closed.status, isNot(AiResponseStatus.completed));
      expect(closed.finishedAt, isNotNull);
      expect(provider.taskFlows.singleWhere((f) => f.parked).reply.finishedAt, isNull);
      expect(parked.previousReplyId, isNull);
      expect(parked.nextReplyId, isNull);
      expect(parked.processEvents, isNotEmpty);

      // 两个工具的结果都要先进入共享历史，不能拆开批次或另起空白会话。
      final second = history(1);
      final question = second.indexWhere(
        (m) => m['role'] == 'user' && m['content'] == '新问题',
      );
      expect(question, greaterThan(0));
      final prefix = second.take(question);
      expect(
        prefix.any((m) => m['role'] == 'user' && m['content'] == '原任务'),
        isTrue,
      );
      expect(
        prefix.where((m) => m['role'] == 'tool').map((m) => m['tool_call_id']),
        tools.map((name) => 'call-$name'),
      );
      finishSecond.complete();
      await turn;

      expect(requests, hasLength(3));
      expect(requests.map((r) => r['model']), everyElement('shared-model'));
      expect(executed, tools);
      final resumed = history(2);
      expect(
        resumed.any(
          (m) => m['role'] == 'assistant' && m['content'] == 'Second response',
        ),
        isTrue,
      );
      expect(resumed.where((m) => m['role'] == 'tool'), hasLength(2));
      expect(provider.messages, hasLength(5));
      expect(provider.messages[1].id, originalId);
      expect(provider.messages[3].id, newId);
      expect(reply(originalId).content, parked.content);
      expect(reply(originalId).createdAt, parked.createdAt);
      expect(reply(originalId).elapsed, closed.elapsed);
      expect(reply(originalId).finishedAt, closed.finishedAt);
      expect(reply(originalId).processEvents, parked.processEvents);
      final tail = expectContinuation(originalId, 'Third response');
      expect(provider.currentFlowReply?.id, tail.id);
      expect(reply(newId).previousReplyId, isNull);
      expect(reply(newId).nextReplyId, isNull);
      expect(reply(newId).content, 'Second response');
      expect(reply(originalId).status, AiResponseStatus.completed);
      expect(reply(newId).status, AiResponseStatus.completed);
      expect(provider.isParkedReply(originalId), isFalse);
      expect(provider.parkedTaskCount, 0);
      expect(provider.pendingGuidance, isEmpty);
      expect(provider.busy, isFalse);
    },
  );

  test(
    'two resumptions chain three segments without replaying history',
    () async {
      interruptAgain = true;
      final turn = provider.sendMessage('原任务');
      await secondStarted.future.timeout(const Duration(seconds: 5));
      // 固定一小段已知的挂起时间，不以等待时长猜测任务是否完成。
      await Future<void>.delayed(const Duration(milliseconds: 60));
      finishSecond.complete();
      await turn.timeout(const Duration(seconds: 5));
      expect(requests, hasLength(5));
      expect(executed, [...tools, tools.last]);
      expect(provider.messages, hasLength(8));
      final first = provider.messages[1];
      final middle = provider.messages[4];
      final last = expectContinuation(middle.id, 'Final response');
      expect(first.id, originalId);
      expect(first.flowInputId, provider.messages.first.id);
      expect(first.previousReplyId, isNull);
      expect(first.nextReplyId, middle.id);
      expect(first.status, AiResponseStatus.completed);
      expect(middle.previousReplyId, first.id);
      expect(provider.messages[3].content, 'Second response');
      expect(provider.messages[6].content, 'Fourth response');
      expect(provider.currentFlowReply?.id, last.id);
      expect(provider.parkedTaskCount, 0);
      var active = Duration.zero;
      for (final segment in [first, middle, last]) {
        active += segment.elapsed!;
        // 允许读取不同计时快照时的微小误差，不允许计入已知的暂挂间隔。
        expect(
          segment.flowElapsed!.inMicroseconds,
          closeTo(active.inMicroseconds, 2000),
        );
      }
      expect(
        last.flowWallElapsed! - last.flowElapsed!,
        greaterThan(const Duration(milliseconds: 35)),
      );

      // 接续提醒不应变成重复的用户输入，也不能重放历史调用或结果。
      final context = history(4);
      expect(
        context.where((m) => m['role'] == 'user').map((m) => m['content']),
        ['原任务', '新问题', '再次打断'],
      );
      final ids = [for (final name in tools) 'call-$name', 'call-again'];
      expect(
        context.where((m) => m['role'] == 'tool').map((m) => m['tool_call_id']),
        ids,
      );
      expect([
        for (final message in context)
          for (final call in (message['tool_calls'] as List? ?? const []))
            call['id'],
      ], ids);
      for (final text in ['Second response', 'Fourth response']) {
        expect(
          context.where(
            (m) => m['role'] == 'assistant' && m['content'] == text,
          ),
          hasLength(1),
        );
      }
    },
  );

  test(
    'ordinary input still waits until the original reply is complete',
    () async {
      independent = false;
      final turn = provider.sendMessage('原任务');
      await secondStarted.future.timeout(const Duration(seconds: 5));
      expect(executed, tools);
      expect(provider.parkedTaskCount, 0);
      expect(provider.isParkedReply(originalId), isFalse);
      expect(provider.pendingGuidance.single.content, '新问题');
      expect(provider.messages, hasLength(2));
      expect(history(1).any((m) => m['content'] == '新问题'), isFalse);
      finishSecond.complete();
      await turn;
      expect(requests, hasLength(3));
      expect(history(2).last['content'], '新问题');
      expect(reply(originalId).content, 'Second response');
      expect(provider.messages.last.content, 'Third response');
      expect(provider.pendingGuidance, isEmpty);
      expect(provider.parkedTaskCount, 0);
    },
  );

  test('process exit wakes the original task without polling during independent work', () async {
    runProcess = true;
    const limit = Duration(seconds: 5);
    final turn = provider.sendMessage('运行后台任务');
    expect(await process.waiting.future.timeout(limit), 'process-fixture');
    final taskId = provider.messages
        .firstWhere((m) => m.role == 'assistant')
        .id;
    await Future<void>.delayed(Duration.zero);
    expect(requests, hasLength(1));
    expect(process.calls.single.name, 'run_command');
    expect(process.calls.single.arguments['yield_ms'], 0);
    expect(process.calls.single.arguments['wait_for_exit'], isTrue);

    final question = provider.sendMessage('新问题', independent: true);
    await secondStarted.future.timeout(limit);
    expect(provider.isParkedReply(taskId), isTrue);
    expect(provider.parkedTaskCount, 1);
    final questionId = provider.messages.last.id;
    expect(questionId, isNot(taskId));
    expect(history(1).any((m) => m['content'] == '新问题'), isTrue);

    // 新问题回答完毕后，进程仍未退出，不能向模型索取下一次轮询。
    final answered = Completer<void>();
    void observe() {
      if (!answered.isCompleted &&
          reply(questionId).status == AiResponseStatus.completed) {
        answered.complete();
      }
    }

    provider.addListener(observe);
    addTearDown(() => provider.removeListener(observe));
    finishSecond.complete();
    await answered.future.timeout(limit);
    await Future<void>.delayed(Duration.zero);
    expect(reply(questionId).content, 'Second response');
    expect(requests, hasLength(2));
    expect(process.calls, hasLength(1));

    process.exit.complete();
    await Future.wait([turn, question]).timeout(limit);
    expect(requests, hasLength(4));
    final wake = history(2)
        .where((m) => m['role'] == 'system')
        .map((m) => m['content'])
        .join('\n');
    expect(wake, contains('process-fixture'));
    expect(wake, contains('read_process'));
    expect(process.calls.map((tool) => tool.name), [
      'run_command',
      'read_process',
    ]);
    expect(
      history(3).any(
        (m) =>
            m['role'] == 'tool' &&
            m['content'].toString().contains('job-finished'),
      ),
      isTrue,
    );
    expect(reply(taskId).status, AiResponseStatus.completed);
    expectContinuation(taskId, 'Process answer');
    expect(reply(questionId).content, 'Second response');
    expect(provider.parkedTaskCount, 0);
    expect(provider.isParkedReply(taskId), isFalse);
  });

  test(
    'continuous questions keep the same model and final task ownership',
    () async {
      final turn = provider.sendMessage('原任务');
      await secondStarted.future.timeout(const Duration(seconds: 5));
      await provider.sendMessage('另一个问题', independent: true);
      finishSecond.complete();
      await turn;
      expect(requests, hasLength(4));
      expect(
        history(2).lastWhere((m) => m['role'] == 'user')['content'],
        '另一个问题',
      );
      expect(history(3).where((m) => m['role'] == 'tool'), hasLength(2));
      expect(
        provider.messages
            .where((m) => m.role == 'assistant')
            .every((m) => m.status == AiResponseStatus.completed),
        isTrue,
      );
      final tail = expectContinuation(originalId, 'Third response');
      expect(provider.currentFlowReply?.id, tail.id);
      expect(provider.parkedTaskCount, 0);
    },
  );

  test(
    'stop during process sleep does not issue a late model request',
    () async {
      runProcess = true;
      final turn = provider.sendMessage('执行命令');
      await process.waiting.future.timeout(const Duration(seconds: 5));
      await Future<void>.delayed(Duration.zero);
      provider.stopGeneration();
      await turn.timeout(const Duration(seconds: 2));
      process.exit.complete();
      await Future<void>.delayed(Duration.zero);
      expect(requests, hasLength(1));
      expect(provider.currentFlowReply?.status, AiResponseStatus.stopped);
      expect(provider.messages, hasLength(2));
      expect(provider.messages.last.nextReplyId, isNull);
    },
  );

  test(
    'an independent request failure does not lose the original task',
    () async {
      failQuestion = true;
      final turn = provider.sendMessage('原任务');
      await secondStarted.future.timeout(const Duration(seconds: 5));
      final questionId = provider.messages.last.id;
      finishSecond.complete();
      await turn;
      expect(requests, hasLength(3));
      expect(reply(questionId).status, AiResponseStatus.failed);
      expect(reply(questionId).requestError, isNotNull);
      expect(reply(originalId).status, AiResponseStatus.completed);
      expectContinuation(originalId, 'Third response');
      expect(provider.error, isNull);
      expect(executed, tools);
    },
  );

  test('pause one flow and resume after the independent reply', () async {
    final turn = provider.sendMessage('原任务');
    await secondStarted.future.timeout(const Duration(seconds: 5));
    final first = provider.taskFlows.singleWhere((f) => f.parked);
    provider.setFlowPaused(first.input.id, true);
    finishSecond.complete();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(requests, hasLength(2));
    expect(provider.isFlowPaused(first.reply.id), isTrue);
    expect(provider.messages, hasLength(4));
    expect(reply(originalId).nextReplyId, isNull);
    provider.setFlowPaused(first.input.id, false);
    await turn.timeout(const Duration(seconds: 5));
    expect(requests, hasLength(3));
    expectContinuation(originalId, 'Third response');
  });

  test(
    'stopping the only live flow still delivers queued human input',
    () async {
      independent = false;
      final turn = provider.sendMessage('原任务');
      await secondStarted.future.timeout(const Duration(seconds: 5));
      expect(provider.pendingGuidance.single.content, '新问题');
      provider.stopFlow(provider.taskFlows.single.input.id);
      finishSecond.complete();
      await turn.timeout(const Duration(seconds: 5));
      expect(reply(originalId).status, AiResponseStatus.stopped);
      expect(provider.messages.last.content, 'Third response');
      expect(provider.pendingGuidance, isEmpty);
    },
  );

  test('stop only the parked task', () async {
    final turn = provider.sendMessage('原任务');
    await secondStarted.future.timeout(const Duration(seconds: 5));
    provider.stopFlow(provider.taskFlows.singleWhere((f) => f.parked).input.id);
    finishSecond.complete();
    await turn.timeout(const Duration(seconds: 5));
    expect(requests, hasLength(2));
    expect(reply(originalId).status, AiResponseStatus.stopped);
    expect(provider.messages.last.content, 'Second response');
    expect(provider.messages, hasLength(4));
    expect(reply(originalId).nextReplyId, isNull);
    expect(provider.manuallyPaused, isFalse);
  });

  test('stop only foreground task resumes parked work', () async {
    final turn = provider.sendMessage('原任务');
    await secondStarted.future.timeout(const Duration(seconds: 5));
    provider.stopFlow(
      provider.taskFlows.singleWhere((f) => !f.parked).input.id,
    );
    finishSecond.complete();
    await turn.timeout(const Duration(seconds: 5));
    expect(requests, hasLength(3));
    expect(reply(originalId).status, AiResponseStatus.completed);
    expect(provider.messages[3].status, AiResponseStatus.stopped);
    expectContinuation(originalId, 'Third response');
  });

  test('stop clears parked work and late output cannot restart it', () async {
    final turn = provider.sendMessage('原任务');
    await secondStarted.future.timeout(const Duration(seconds: 5));
    expect(provider.isParkedReply(originalId), isTrue);
    expect(provider.parkedTaskCount, 1);
    final newId = provider.messages.last.id;
    provider.stopGeneration();
    finishSecond.complete();
    await turn;
    expect(requests, hasLength(2));
    expect(executed, tools);
    expect(provider.parkedTaskCount, 0);
    expect(provider.isParkedReply(originalId), isFalse);
    expect(provider.busy, isFalse);
    expect(provider.manuallyPaused, isTrue);
    expect(reply(originalId).status, AiResponseStatus.stopped);
    expect(provider.messages, hasLength(4));
    expect(reply(originalId).nextReplyId, isNull);
    expect(reply(newId).status, AiResponseStatus.stopped);
    expect(reply(newId).content, isNot(contains('Second response')));
  });
}
