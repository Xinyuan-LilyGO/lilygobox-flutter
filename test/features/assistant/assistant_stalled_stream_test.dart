import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/features/assistant/data/chat_completion_client.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/state/agent_workspace_provider.dart';

import 'assistant_test_scope.dart';

void main() {
  test('Responses EOF does not dispatch an unterminated completed event', () async {
    var requests = 0;
    final retries = <int>[];
    final client = ChatCompletionClient(
      retryDelay: Duration.zero,
      client: MockClient.streaming((request, body) async {
        requests++;
        return http.StreamedResponse(
          Stream.value(
            utf8.encode(
              'data: {"type":"response.completed","response":{"output":[]}}\n',
            ),
          ),
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      }),
    );
    addTearDown(client.close);
    await expectLater(
      client.complete(
        configuration: const AiServiceConfiguration(
          protocol: AiApiProtocol.openAiResponses,
        ),
        apiKey: 'test',
        messages: const [],
        tools: const [],
        onRetry: (retry) => retries.add(retry.attempt),
      ),
      throwsA(isA<AiConfigurationException>()),
    );
    expect(requests, 10);
    expect(retries, [for (var i = 1; i <= 9; i++) i]);
  });

  testWidgets('Responses idle timeout follows only meaningful progress', (
    tester,
  ) async {
    final stream = StreamController<List<int>>();
    addTearDown(() => stream.close());
    var requests = 0;
    final client = ChatCompletionClient(
      client: MockClient.streaming((request, body) async {
        requests++;
        return http.StreamedResponse(
          stream.stream,
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      }),
    );
    addTearDown(client.close);
    final text = StringBuffer();
    Object? failure;
    final result = client.complete(
      configuration: const AiServiceConfiguration(
        protocol: AiApiProtocol.openAiResponses,
      ),
      apiKey: 'test',
      messages: const [],
      tools: const [],
      onTextDelta: text.write,
    );
    unawaited(
      result.then<void>(
        (_) {},
        onError: (Object error) {
          failure = error;
        },
      ),
    );
    await tester.pump();
    stream.add(
      utf8.encode(
        'data: {"type":"response.output_text.delta","delta":"hello"}\n\n',
      ),
    );
    await tester.pump();
    expect(text.toString(), 'hello');

    await tester.pump(const Duration(minutes: 4));
    expect(failure, isNull);
    stream.add(
      utf8.encode(
        'data: {"type":"response.reasoning_summary_text.delta","delta":"reasoning"}\n\n',
      ),
    );
    await tester.pump();
    // 新增推理文本续时；重复进行中事件、注释心跳和空增量不续时。
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(minutes: 1));
      stream.add(
        utf8.encode(
          ': keepalive\n\ndata: {"type":"response.in_progress"}\n\ndata: {"type":"response.output_text.delta","delta":""}\n\n',
        ),
      );
      await tester.pump();
      expect(failure, isNull);
    }
    await tester.pump(const Duration(seconds: 59));
    expect(failure, isNull);
    await tester.pump(const Duration(seconds: 1));
    expect(failure, isA<TimeoutException>());
    expect(requests, 1, reason: 'Do not replay a stream after visible output');
  });

  test(
    'child stops awaiting a stalled stream and can reply again',
    () async {
      var requests = 0;
      var heartbeats = 0;
      final stalled = StreamController<List<int>>.broadcast();
      final recovering = StreamController<List<int>>();
      final slowCleanup = Completer<void>();
      recovering.onCancel = () => slowCleanup.future;
      final timer = Timer.periodic(const Duration(milliseconds: 5), (_) {
        if (stalled.hasListener) {
          heartbeats++;
          stalled.add(utf8.encode(': keepalive\n\n'));
        }
      });
      addTearDown(() async {
        timer.cancel();
        slowCleanup.complete();
        unawaited(stalled.close());
        unawaited(recovering.close());
      });
      final theme = ThemeProvider();
      final language = LanguageProvider();
      final shell = AppShellProvider();
      final splitView = SplitViewProvider();
      addTearDown(() {
        theme.dispose();
        language.dispose();
        shell.dispose();
        splitView.dispose();
      });
      final scope = await createAssistantTestScope(
        theme: theme,
        language: language,
        shell: shell,
        splitView: splitView,
        completionClient: ChatCompletionClient(
          responsesStreamIdleTimeout: const Duration(milliseconds: 100),
          retryDelay: Duration.zero,
          client: MockClient.streaming((request, body) async {
            expect(request.url.path, endsWith('/responses'));
            requests++;
            return http.StreamedResponse(
              requests <= 10 ? stalled.stream : recovering.stream,
              200,
              headers: {'content-type': 'text/event-stream'},
            );
          }),
        ),
      );
      addTearDown(scope.dispose);
      await scope.provider.initialized;
      await scope.provider.saveService(
        name: 'Test Responses',
        protocol: AiApiProtocol.openAiResponses,
        baseUrl: 'https://example.test/v1',
        models: ['gpt-5'],
        apiKey: 'test',
      );
      final workspaces = AiWorkspaceProvider(scope.provider);
      addTearDown(workspaces.dispose);
      final parent = await workspaces.create(
        title: 'Parent',
        task: 'Coordinate',
        startImmediately: false,
      );
      final child = await workspaces.create(
        title: 'Child',
        task: 'Work',
        parentId: parent.id,
        startImmediately: false,
      );
      child.assistant.autoSaveMemory = false;
      final statuses = <AiResponseStatus?>[];
      child.assistant.addListener(() {
        statuses.add(child.assistant.messages.lastOrNull?.status);
      });

      await child.assistant
          .sendMessage('Start')
          .timeout(const Duration(seconds: 3));
      expect(statuses, contains(AiResponseStatus.awaitingReply));
      expect(statuses, isNot(contains(AiResponseStatus.thinking)));
      expect(heartbeats, greaterThan(1));
      expect(requests, 10);
      expect(child.assistant.busy, isFalse);
      expect(child.assistant.messages.last.status, AiResponseStatus.failed);
      expect(
        child.assistant.messages.last.requestError,
        isA<TimeoutException>(),
      );
      expect(parent.assistant.busy, isFalse);

      recovering.add(
        utf8.encode(
          'data: ${jsonEncode({
            'type': 'response.completed',
            'response': {
              'output': [
                {
                  'type': 'message',
                  'content': [
                    {'type': 'output_text', 'text': 'Recovered'},
                  ],
                },
              ],
            },
          })}\n\ndata: {"type":"error","message":"late event"}\n\n',
        ),
      );
      await child.assistant
          .sendMessage('Try again')
          .timeout(const Duration(seconds: 3));
      expect(child.assistant.busy, isFalse);
      expect(child.assistant.messages.last.status, AiResponseStatus.completed);
      expect(child.assistant.messages.last.content, 'Recovered');
      expect(slowCleanup.isCompleted, isFalse);
    },
  );
}
