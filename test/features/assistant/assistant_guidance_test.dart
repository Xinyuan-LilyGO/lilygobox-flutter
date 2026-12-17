/*
 * @Description: 验证运行中引导的顺序、上下文、取消和失败保留行为。
 */

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/delegates.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';

import 'package:lilygobox/features/assistant/presentation/widgets/task_flow_dialog.dart';
import 'package:lilygobox/generated/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

import 'assistant_test_scope.dart';

void main() {
  late AssistantTestScope scope;
  late ThemeProvider theme;
  late LanguageProvider language;
  late AppShellProvider shell;
  late SplitViewProvider split;
  late Completer<void> started;
  late Completer<void> release;
  late List<Map<String, dynamic>> requests;
  late bool fail;
  late bool tool;
  late bool multipleTools;

  setUp(() async {
    theme = ThemeProvider();
    language = LanguageProvider();
    shell = AppShellProvider();
    split = SplitViewProvider();
    started = Completer<void>();
    release = Completer<void>();
    requests = [];
    fail = false;
    tool = false;
    multipleTools = false;
    scope = await createAssistantTestScope(
      theme: theme,
      language: language,
      shell: shell,
      splitView: split,
      client: MockClient((request) async {
        requests.add(jsonDecode(request.body) as Map<String, dynamic>);
        final first = requests.length == 1;
        if (first) {
          started.complete();
          await release.future;
        }
        if (fail) return http.Response('Invalid key', 401);
        if (request.url.path.endsWith('/responses')) {
          return http.Response(
            jsonEncode({
              'output': [
                {
                  'type': 'message',
                  'role': 'assistant',
                  'content': [
                    {
                      'type': 'output_text',
                      'text': first ? 'Initial answer.' : 'Updated answer.',
                    },
                  ],
                },
              ],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': first && tool
                    ? {
                        'content': 'I will change the theme.',
                        'tool_calls': [
                          {
                            'id': 'theme',
                            'type': 'function',
                            'function': {
                              'name': 'set_theme',
                              'arguments': '{"theme":"dark"}',
                            },
                          },
                          if (multipleTools)
                            {
                              'id': 'second-theme',
                              'type': 'function',
                              'function': {
                                'name': 'set_theme',
                                'arguments': '{"theme":"light"}',
                              },
                            },
                        ],
                      }
                    : {
                        'content': first
                            ? 'Initial answer.'
                            : 'Updated answer.',
                      },
              },
            ],
          }),
          200,
        );
      }),
    );
    await scope.provider.initialized;
    await scope.provider.saveService(
      name: 'Test',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['vision-model'],
      apiKey: 'key',
    );
  });

  tearDown(() {
    scope.dispose();
    theme.dispose();
    language.dispose();
    shell.dispose();
    split.dispose();
  });

  testWidgets('reorder from task records and hide single queue handle', (
    tester,
  ) async {
    final a = scope.provider;
    late Future<void> send;
    await tester.runAsync(() async {
      send = a.sendMessage('Start');
      await started.future;
      await a.sendMessage('First');
      await a.sendMessage('Second');
    });
    final [first, second] = a.pendingGuidance;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: WorkspaceTasks(
            assistant: a,
            theme: theme.themeData,
            plansOnly: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Finder handle(String id) => find.byKey(ValueKey('record-drag-$id'));
    expect(find.text('Queued · #2'), findsOneWidget);
    final origin = tester.getCenter(handle(first.id));
    final target = tester.getCenter(handle(second.id));
    final drag = await tester.startGesture(origin);
    await tester.pump();
    for (var i = 1; i <= 12; i++) {
      await drag.moveTo(Offset.lerp(origin, target, i / 10)!);
      await tester.pump(const Duration(milliseconds: 40));
    }
    await drag.up();
    await tester.pumpAndSettle();
    expect(a.pendingGuidance, [second, first]);
    expect(tester.getTopLeft(handle(second.id)).dy,
        lessThan(tester.getTopLeft(handle(first.id)).dy));
    a.removePendingGuidance(first.id);
    await tester.pump(const Duration(milliseconds: 200));
    expect(handle(second.id), findsNothing);
    expect(find.text('Queued · #1'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      release.complete();
      await send;
    });
  });

  test('reorder updates both queue views and actual send order', () async {
    final a = scope.provider;
    final send = a.sendMessage('Start');
    await started.future;
    for (final text in ['A', 'B', 'C']) {
      await a.sendMessage(text);
    }
    final [first, middle, last] = a.pendingGuidance;
    final visible = <List<String>>[];
    final queue = <List<String>>[];
    void composer() => visible.add(a.pendingGuidance.map((m) => m.content).toList());
    void dialog() => queue.add(a.queuedTasks.map((m) => m.content).toList());
    a.addListener(composer);
    a.addListener(dialog);
    a.reorderPendingGuidance(first.id, last.id);
    a.reorderPendingGuidance(last.id, middle.id);
    a.reorderPendingGuidance(first.id, first.id);
    a.reorderPendingGuidance(first.id, 'stale');
    a.removeListener(composer);
    a.removeListener(dialog);
    expect(visible, [
      ['B', 'C', 'A'],
      ['C', 'B', 'A'],
    ]);
    expect(queue, visible);
    release.complete();
    await send;
    expect(requests.map((r) => (r['messages'] as List).last['content']), [
      'Start', 'C', 'B', 'A',
    ]);
  });

  test('priority and confirmed items keep their scheduler slots', () async {
    final a = scope.provider;
    final send = a.sendMessage('Start');
    await started.future;
    await a.sendMessage('A');
    await a.sendMessage('Priority', independent: true);
    await a.sendMessage('Confirmed');
    a.queueIndependent(a.pendingGuidance.last.id);
    await a.sendMessage('B');
    final [first, priority, confirmed, last] = a.queuedTasks.toList();
    a.reorderPendingGuidance(priority.id, first.id);
    a.reorderPendingGuidance(last.id, confirmed.id);
    a.reorderPendingGuidance(last.id, first.id);
    expect(a.queuedTasks, [last, priority, confirmed, first]);
    expect(a.pendingGuidance, [last, first]);
    release.complete();
    await send;
    expect(requests.map((r) => (r['messages'] as List).last['content']), [
      'Start', 'Priority', 'B', 'Confirmed', 'A',
    ]);
  });

  test('an automatic steering handoff cannot be moved or targeted', () async {
    final a = scope.provider;
    final send = a.sendMessage('Start');
    await started.future;
    await a.sendMessage('A');
    await a.sendMessage('B');
    final handoff = a.sendMessage('Guide', steer: true);
    final [first, second, guide] = a.pendingGuidance;
    expect(a.pendingTurnSteerId, guide.id);
    a.reorderPendingGuidance(guide.id, first.id);
    a.reorderPendingGuidance(first.id, guide.id);
    expect(a.pendingGuidance, [first, second, guide]);
    a.reorderPendingGuidance(second.id, first.id);
    expect(a.pendingGuidance, [second, first, guide]);
    release.complete();
    await handoff;
    await send;
  });

  test(
    'automatically sends queued messages as separate turns in order',
    () async {
      final send = scope.provider.sendMessage('Start');
      await started.future;
      await scope.provider.sendMessage('Use Chinese');
      await scope.provider.sendMessage('Keep it short');
      final image = AiImageAttachment(
        name: 'test.png',
        bytes: Uint8List.fromList([1, 2, 3]),
        mimeType: 'image/png',
      );
      await scope.provider.sendMessage('', attachments: [image]);
      expect(requests, hasLength(1));
      expect(
        (requests.first['messages'] as List).where(
          (item) => item['role'] == 'user',
        ),
        hasLength(1),
      );
      expect(scope.provider.pendingGuidance, hasLength(3));
      expect(scope.provider.messages, hasLength(2));
      release.complete();
      await send;
      expect(requests, hasLength(4));
      expect((requests[1]['messages'] as List).last['content'], 'Use Chinese');
      expect(
        (requests[2]['messages'] as List).last['content'],
        'Keep it short',
      );
      final users = (requests.last['messages'] as List)
          .where((item) => item['role'] == 'user')
          .toList();
      expect(users.map((item) => item['content']).take(3), [
        'Start',
        'Use Chinese',
        'Keep it short',
      ]);
      expect(
        users.last['content'][0]['image_url']['url'],
        'data:image/png;base64,AQID',
      );
      final reply = scope.provider.messages.last;
      expect(reply.content, 'Updated answer.');
      expect(reply.status, AiResponseStatus.completed);
      expect(scope.provider.pendingGuidance, isEmpty);
      expect(scope.provider.messages, hasLength(8));
      expect(
        scope.provider.messages
            .where((item) => item.role == 'user')
            .map((item) => item.content),
        ['Start', 'Use Chinese', 'Keep it short', ''],
      );
      final replies = scope.provider.messages
          .where((item) => item.role == 'assistant')
          .toList();
      expect(replies.first.content, 'Initial answer.');
      expect(replies.map((item) => item.id).toSet(), hasLength(4));
      for (final response in replies) {
        expect(response.status, AiResponseStatus.completed);
      }
    },
  );

  test('manual stop queues agent traffic until a human resumes', () async {
    scope.provider.stopGeneration();
    await scope.provider.receiveAgentMessage(
      sourceId: 'peer',
      sourceTitle: 'Peer',
      content: 'New work',
    );
    expect(scope.provider.manuallyPaused, isTrue);
    expect(requests, isEmpty);
    expect(scope.provider.busy, isFalse);
    release.complete();
    await scope.provider.sendMessage('Resume work');
    expect(scope.provider.manuallyPaused, isFalse);
    expect(requests, isNotEmpty);
  });

  test('reply completion records actual time and survives a fork', () async {
    final pending = scope.provider.sendMessage('Hello');
    await started.future;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    release.complete();
    await pending;
    final reply = scope.provider.messages.last;
    expect(reply.finishedAt, isNotNull);
    expect(reply.finishedAt!.isAfter(reply.createdAt!), isTrue);
    final fork = scope.provider.forkForWorkspace();
    fork.restoreConversationFork(scope.provider.snapshotConversationFork());
    expect(fork.messages.last.finishedAt, reply.finishedAt);
    fork.dispose();
  });

  test('Responses preserves previous output and replays image guidance as input_image', () async {
    await scope.provider.saveService(
      id: scope.provider.selectedService!.id,
      name: 'Responses',
      protocol: AiApiProtocol.openAiResponses,
      baseUrl: 'https://example.test/v1',
      models: ['vision-model'],
      apiKey: 'key',
    );
    final send = scope.provider.sendMessage('Start');
    await started.future;
    await scope.provider.sendMessage(
      'Look here',
      attachments: [
        AiImageAttachment(
          name: 'test.png',
          bytes: Uint8List.fromList([1]),
          mimeType: 'image/png',
        ),
      ],
    );
    release.complete();
    await send;
    expect(requests, hasLength(2));
    final input = requests.last['input'] as List;
    expect(input.map((item) => item['role']), ['user', 'assistant', 'user']);
    expect(input.last['content'], [
      {'type': 'input_text', 'text': 'Look here'},
      {'type': 'input_image', 'image_url': 'data:image/png;base64,AQ=='},
    ]);
    expect(scope.provider.messages.last.content, 'Updated answer.');
    expect(scope.provider.messages.last.status, AiResponseStatus.completed);
    expect(scope.provider.pendingGuidance, isEmpty);
  });

  test(
    'stop between tools skips later actions and closes their history entries',
    () async {
      tool = true;
      multipleTools = true;
      void stopAfterFirstAction() {
        if (scope.provider.busy &&
            scope.provider.messages.last.processingSteps.length == 1) {
          scope.provider.stopGeneration();
        }
      }

      scope.provider.addListener(stopAfterFirstAction);
      final send = scope.provider.sendMessage('Change theme');
      await started.future;
      release.complete();
      await send;
      scope.provider.removeListener(stopAfterFirstAction);
      expect(requests, hasLength(1));
      expect(theme.currentTheme, ThemeType.dark);
      expect(scope.provider.messages.last.status, AiResponseStatus.stopped);
      expect(scope.provider.messages.last.processingSteps, hasLength(1));
      await scope.provider.sendMessage('Explain');
      final history = requests.last['messages'] as List;
      final tools = history.where((item) => item['role'] == 'tool').toList();
      expect(tools, hasLength(2));
      expect(tools.last['tool_call_id'], 'second-theme');
      expect(tools.last['content'], contains('Cancelled'));
    },
  );

  test('removing pending input prevents it from reaching the model', () async {
    final send = scope.provider.sendMessage('Start');
    await started.future;
    await scope.provider.sendMessage('Discard this');
    scope.provider.removePendingGuidance(
      scope.provider.pendingGuidance.single.id,
    );
    release.complete();
    await send;
    expect(requests, hasLength(1));
    expect(
      scope.provider.messages
          .where((m) => m.role == 'user')
          .any((m) => m.content == 'Discard this'),
      isFalse,
    );
  });

  test(
    'stop finishes before a pending server response and ignores late output',
    () async {
      final send = scope.provider.sendMessage('Start');
      await started.future;
      scope.provider.stopGeneration();
      await send.timeout(const Duration(seconds: 1));
      expect(scope.provider.busy, isFalse);
      expect(scope.provider.messages.last.status, AiResponseStatus.stopped);
      expect(scope.provider.error, isNull);
      expect(release.isCompleted, isFalse);
      release.complete();
      await Future<void>.delayed(Duration.zero);
      expect(scope.provider.messages.last.content, isEmpty);
      expect(requests, hasLength(1));
    },
  );

  test('continue after stopping before output reuses the turn and requests continuation', () async {
    final send = scope.provider.sendMessage('Start');
    await started.future;
    scope.provider.stopGeneration();
    release.complete();
    await send;
    expect(scope.provider.canContinue, isTrue);
    final requestCount = requests.length;
    final continuation = scope.provider.continueGeneration();
    await scope.provider.continueGeneration();
    await continuation;
    expect(requests, hasLength(requestCount + 1));
    expect(
      (requests.last['messages'] as List).where((m) => m['role'] == 'user'),
      hasLength(1),
    );
    expect(
      scope.provider.messages.where((item) => item.role == 'user'),
      hasLength(1),
    );
    expect(scope.provider.messages.last.content, 'Updated answer.');
    expect(
      scope.provider.messages.last.processEvents.any(
        (event) => event.status == AiResponseStatus.stopped,
      ),
      isTrue,
    );
    expect(scope.provider.canContinue, isFalse);
  });

  test('tool replies precede guidance and the original request configuration is retained', () async {
    tool = true;
    final send = scope.provider.sendMessage('Change theme');
    await started.future;
    await scope.provider.sendMessage('Then explain it');
    await scope.provider.saveService(
      name: 'Other',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://other.test/v1',
      models: ['other'],
      apiKey: 'other',
    );
    release.complete();
    await send;
    expect(requests, hasLength(3));
    expect((requests[1]['messages'] as List).last['role'], 'tool');
    final history = requests.last['messages'] as List;
    expect(history.map((item) => item['role']), [
      'system',
      'user',
      'assistant',
      'tool',
      'assistant',
      'user',
    ]);
    expect(history.last['content'], 'Then explain it');
    expect(requests.last['model'], 'vision-model');
    expect(theme.currentTheme, ThemeType.dark);
    expect(scope.provider.messages.last.status, AiResponseStatus.completed);
  });

  test(
    'taking a queued message returns text and images without sending it',
    () async {
      final send = scope.provider.sendMessage('Start');
      await started.future;
      final image = AiImageAttachment(
        name: 'test.png',
        bytes: Uint8List(1),
        mimeType: 'image/png',
      );
      await scope.provider.sendMessage('Original', attachments: [image]);
      await scope.provider.sendMessage('Second');
      final queued = scope.provider.pendingGuidance.first;
      final taken = scope.provider.takePendingGuidance(queued.id)!;
      expect(taken.id, queued.id);
      expect(taken.content, 'Original');
      expect(taken.attachments.single, same(image));
      expect(scope.provider.pendingGuidance.single.content, 'Second');
      expect(scope.provider.takePendingGuidance(queued.id), isNull);
      release.complete();
      await send;
      expect(requests, hasLength(2));
      expect((requests.last['messages'] as List).last['content'], 'Second');
      expect(scope.provider.canSendMessage, isTrue);
    },
  );

  test('stop during pending same-turn guidance retains the queue and prevents restart', () async {
    final send = scope.provider.sendMessage('Start');
    await started.future;
    await scope.provider.sendMessage('Keep this');
    await scope.provider.steerPendingMessage(
      scope.provider.pendingGuidance.single.id,
    );
    scope.provider.stopGeneration();
    release.complete();
    await send;
    expect(requests, hasLength(1));
    expect(scope.provider.messages.any((m) => m.content == 'Keep this'), isFalse);
    expect(scope.provider.pendingGuidance.single.content, 'Keep this');
    expect(scope.provider.pendingTurnSteerId, isNull);
    expect(scope.provider.error, isNull);
    expect(scope.provider.canContinue, isTrue);
  });

  test(
    'manual steer lets the active tool batch finish without replaying it',
    () async {
      tool = true;
      multipleTools = true;
      final provider = scope.provider;
      final toolStarted = Completer<void>();
      final finishTool = Completer<void>();
      var toolCount = 0;
      provider.workspaceToolDefinitions = [
        {
          'function': {'name': 'set_theme'},
        },
      ];
      provider.workspaceToolHandler = (_, _) async {
        if (++toolCount == 1) {
          toolStarted.complete();
          await finishTool.future;
        }
        return {'ok': true};
      };
      final send = provider.sendMessage('Start');
      await started.future;
      final firstId = provider.messages.last.id;
      release.complete();
      await toolStarted.future.timeout(const Duration(seconds: 3));
      final toolSegment = provider.messages.last.id;
      await provider.sendMessage('Wait for later');
      await provider.sendMessage('Guide this turn');
      final selected = provider.pendingGuidance.last;
      await provider.steerPendingMessage(selected.id);
      expect(provider.pendingTurnSteerId, selected.id);
      expect(provider.messages.last.id, selected.id);
      expect(provider.pendingGuidance.single.content, 'Wait for later');
      expect(provider.takePendingGuidance(selected.id), isNull);
      expect(provider.messages[provider.messages.length - 2].id, toolSegment);
      expect(provider.messages[provider.messages.length - 2].finishedAt, isNull);
      expect(requests, hasLength(1));
      var wentIdleEarly = false;
      provider.addListener(() {
        if (!provider.busy && requests.length < 2) wentIdleEarly = true;
      });
      await Future<void>.delayed(const Duration(milliseconds: 60));
      finishTool.complete();
      await send;
      expect(wentIdleEarly, isFalse);
      expect(requests, hasLength(3));
      final history = requests[1]['messages'] as List;
      expect(history.last['content'], 'Guide this turn');
      expect(
        history.any((item) => item['content'] == 'Wait for later'),
        isFalse,
      );
      expect(toolCount, 2);
      expect(
        history
            .where((item) => item['role'] == 'tool')
            .map((item) => item['tool_call_id']),
        ['theme', 'second-theme'],
      );
      final before = provider.messages.firstWhere(
        (message) => message.id == firstId,
      );
      final guidedIndex = provider.messages.indexWhere(
        (message) => message.id == selected.id,
      );
      expect(provider.messages.where((m) => m.id == selected.id), hasLength(1));
      final after = provider.messages[guidedIndex + 1];
      expect(before.status, AiResponseStatus.completed);
      expect(before.content, 'I will change the theme.');
      expect(
        provider.messages
            .firstWhere((message) => message.id == toolSegment)
            .elapsed,
        greaterThanOrEqualTo(const Duration(milliseconds: 50)),
      );
      expect(after.id, isNot(before.id));
      expect(after.processEvents.first.status, AiResponseStatus.awaitingReply);
      expect(after.processEvents[1].status, isNot(AiResponseStatus.awaitingReply));
      expect(
        after.processEvents.first.elapsed,
        lessThan(const Duration(milliseconds: 50)),
      );
      expect(provider.pendingTurnSteerId, isNull);
      expect(provider.pendingGuidance, isEmpty);
    },
  );

  for (final (protocol, manual) in [
    for (final protocol in AiApiProtocol.values) ...[
      (protocol, true),
      (protocol, false),
    ],
  ]) {
    test(
      'steer cancels streaming and selects only that item: ${protocol.name}, manual=$manual',
      () async {
        final cancelled = Completer<void>();
        final stream = StreamController<List<int>>(
          onCancel: () => cancelled.complete(),
        );
        final secondStarted = Completer<void>();
        final secondRelease = Completer<void>();
        final payloads = <Map<String, dynamic>>[];
        final running = await createAssistantTestScope(
          theme: theme,
          language: language,
          shell: shell,
          splitView: split,
          client: MockClient.streaming((request, body) async {
            payloads.add(
              jsonDecode(utf8.decode(await body.toBytes()))
                  as Map<String, dynamic>,
            );
            if (payloads.length == 1) {
              return http.StreamedResponse(stream.stream, 200);
            }
            if (payloads.length == 2) {
              expect(cancelled.isCompleted, isTrue);
              secondStarted.complete();
              await secondRelease.future;
            }
            final result = protocol == AiApiProtocol.googleGemini
                ? {
                    'candidates': [
                      {'content': {'parts': [{'text': 'Done'}]}}
                    ],
                  }
                : protocol == AiApiProtocol.openAiResponses
                ? {
                    'output': [
                      {
                        'type': 'message',
                        'role': 'assistant',
                        'content': [
                          {'type': 'output_text', 'text': 'Done'},
                        ],
                      },
                    ],
                  }
                : {
                    'choices': [
                      {
                        'message': {'content': 'Done'},
                      },
                    ],
                  };
            return http.StreamedResponse(
              Stream.value(utf8.encode(jsonEncode(result))),
              200,
            );
          }),
        );
        addTearDown(running.dispose);
        addTearDown(stream.close);
        await running.provider.initialized;
        await running.provider.saveService(
          name: 'Test',
          protocol: protocol,
          baseUrl: 'https://test.example/v1',
          models: ['test'],
          apiKey: 'key',
        );
        final provider = running.provider;
        final send = provider.sendMessage('Start');
        while (payloads.isEmpty) {
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
        stream.add(
          utf8.encode(
            protocol == AiApiProtocol.googleGemini
                ? 'data: {"candidates":[{"content":{"parts":[{"text":"Partial"}]}}]}\n\n'
                : protocol == AiApiProtocol.openAiResponses
                ? 'event: response.output_text.delta\ndata: {"type":"response.output_text.delta","delta":"Partial"}\n\n'
                : 'data: {"choices":[{"delta":{"content":"Partial"}}]}\n\n',
          ),
        );
        for (
          var i = 0;
          i < 100 && running.provider.messages.last.content.isEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
        expect(running.provider.messages.last.content, 'Partial');
        await running.provider.sendMessage('Wait for later');
        var wentIdleBeforeContinuation = false;
        provider.addListener(() {
          if (!provider.busy && payloads.length < 2) {
            wentIdleBeforeContinuation = true;
          }
        });
        if (manual) {
          await provider.sendMessage('Guide now');
          await provider.steerPendingMessage(provider.pendingGuidance.last.id);
        } else {
          await provider.receiveAgentMessage(
            sourceId: 'parent-id',
            sourceTitle: 'Parent',
            sourceKind: 'primary',
            content: 'Guide now',
            steer: true,
          );
        }
        await secondStarted.future.timeout(const Duration(seconds: 3));
        expect(wentIdleBeforeContinuation, isFalse);
        expect(provider.messages[1].status, AiResponseStatus.stopped);
        expect(provider.messages[1].finishedAt, isNotNull);
        final continuation = provider.messages.last;
        expect(
          continuation.processEvents.first.status,
          AiResponseStatus.awaitingReply,
        );
        expect(
          continuation.processEvents.first.elapsed,
          lessThan(const Duration(milliseconds: 50)),
        );
        expect(
          running.provider.pendingGuidance.single.content,
          'Wait for later',
        );
        expect(payloads, hasLength(2));
        final history =
            (payloads[1][protocol == AiApiProtocol.googleGemini
                    ? 'contents'
                    : protocol == AiApiProtocol.openAiResponses
                    ? 'input'
                    : 'messages']
                as List);
        expect(jsonEncode(history.last), contains('Guide now'));
        if (!manual) {
          expect(jsonEncode(history.last), contains('parent-id'));
        }
        expect(jsonEncode(history), contains('Partial'));
        expect(jsonEncode(history), isNot(contains('Wait for later')));
        expect(running.provider.error, isNull);
        secondRelease.complete();
        await send;
        expect(payloads, hasLength(3));
        expect(running.provider.pendingGuidance, isEmpty);
        expect(
          running.provider.messages
              .where((message) => message.role == 'user')
              .map((message) => message.content),
          ['Start', 'Guide now', 'Wait for later'],
        );
        expect(running.provider.messages[1].content, 'Partial');
        expect(
          running.provider.messages.last.status,
          AiResponseStatus.completed,
        );
      },
    );
  }

  test('failed requests retain pending input for explicit resend', () async {
    fail = true;
    final send = scope.provider.sendMessage('Start');
    await started.future;
    await scope.provider.sendMessage('Still needed');
    release.complete();
    await send;
    expect(requests, hasLength(1));
    expect(scope.provider.pendingGuidance.single.content, 'Still needed');
    expect(scope.provider.messages.last.status, AiResponseStatus.failed);
    fail = false;
    await scope.provider.sendMessage('');
    expect(scope.provider.pendingGuidance, isEmpty);
    expect((requests.last['messages'] as List).last['content'], 'Still needed');
    expect(scope.provider.messages[2].content, 'Still needed');
    expect(
      scope.provider.messages.where(
        (m) => m.role == 'user' && m.content == 'Still needed',
      ),
      hasLength(1),
    );
  });

  test(
    'stopping preserves unconsumed guidance without an automatic follow-up',
    () async {
      final send = scope.provider.sendMessage('Start');
      await started.future;
      await scope.provider.sendMessage('Keep this');
      scope.provider.stopGeneration();
      release.complete();
      await send;
      expect(scope.provider.busy, isFalse);
      expect(scope.provider.pendingGuidance.single.content, 'Keep this');
      expect(requests, hasLength(1));
      scope.provider.clearConversation();
      expect(scope.provider.pendingGuidance, isEmpty);
    },
  );

  test('queued image is retained when the next model cannot accept it', () async {
    final send = scope.provider.sendMessage('Start');
    await started.future;
    await scope.provider.sendMessage('Look', attachments: [
      AiImageAttachment(name: 'test.png', bytes: Uint8List(1), mimeType: 'image/png'),
    ]);
    expect(scope.provider.pendingGuidance, hasLength(1));
    await scope.provider.saveService(
      id: scope.provider.selectedService!.id,
      name: 'Text only',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://other.test/v1',
      models: ['vision-model'],
      apiKey: 'key',
      imageInputs: {'vision-model': AiImageInput.unsupported},
    );
    // The active vision model still accepts images despite the new selection.
    await scope.provider.sendMessage('Look again', attachments: [
      AiImageAttachment(name: 'test2.png', bytes: Uint8List(1), mimeType: 'image/png'),
    ]);
    expect(scope.provider.pendingGuidance, hasLength(2));
    release.complete();
    await send;
    expect(scope.provider.pendingGuidance, hasLength(2));
    expect(scope.provider.error, isA<AiConfigurationException>());
    expect(requests, hasLength(1));
  });

  test('image guidance checks the running model instead of the next selected model', () async {
    final serviceId = scope.provider.selectedService!.id;
    await scope.provider.saveService(
      id: serviceId,
      name: 'Text only',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['vision-model'],
      apiKey: 'key',
      imageInputs: {'vision-model': AiImageInput.unsupported},
    );
    final send = scope.provider.sendMessage('Start');
    await started.future;
    await scope.provider.saveService(
      id: serviceId,
      name: 'Vision',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://other.test/v1',
      models: ['vision-model'],
      apiKey: 'other',
    );
    await scope.provider.sendMessage(
      'Look',
      attachments: [
        AiImageAttachment(
          name: 'test.png',
          bytes: Uint8List(1),
          mimeType: 'image/png',
        ),
      ],
    );
    expect(scope.provider.pendingGuidance, isEmpty);
    expect(scope.provider.error, isA<AiConfigurationException>());
    release.complete();
    await send;
    expect(requests, hasLength(1));
  });
}
