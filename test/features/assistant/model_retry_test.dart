import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lilygobox/features/assistant/data/chat_completion_client.dart';
import 'package:lilygobox/features/assistant/data/model_request_scheduler.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/error_text.dart';
import 'package:lilygobox/generated/l10n/app_localizations_zh.dart';

Future<AiCompletion> _send(
  ChatCompletionClient client,
  List<AiRequestRetry> retries, {
  Future<void>? abort,
}) => client.complete(
  configuration: const AiServiceConfiguration(),
  apiKey: 'test',
  messages: const [],
  tools: const [],
  onRetry: retries.add,
  abortTrigger: abort,
);

http.Response _ok() =>
    http.Response('{"choices":[{"message":{"content":"OK"}}]}', 200);

void main() {
  test('show only the original error for permanent failures', () {
    expect(
      aiErrorText(
        AppLocalizationsZh(),
        const AiRequestException(
          'Invalid request',
          statusCode: 400,
          retryStop: AiRetryStop.notTransient,
        ),
      ),
      'HTTP 400: Invalid request',
    );
  });
  testWidgets('header budgets grow without delay, cap and cancel', (
    tester,
  ) async {
    final abort = Completer<void>();
    final budgets = <int>[];
    final client = ChatCompletionClient(
      client: MockClient((_) => Completer<http.Response>().future),
    );
    addTearDown(client.close);
    final done = expectLater(
      client.complete(
        configuration: const AiServiceConfiguration(),
        apiKey: 'test',
        messages: const [],
        tools: const [],
        abortTrigger: abort.future,
        onHeaderWait: (d, n) {
          if (d != null) budgets.add(d.inSeconds);
        },
        onRetry: (r) => expectSync(r.delay, Duration.zero),
      ),
      throwsA(isA<http.RequestAbortedException>()),
    );
    await tester.pump();
    for (final seconds in [60, 15, 20, 25, 30, 35, 40, 45, 50]) {
      expect(budgets.last, seconds);
      await tester.pump(Duration(seconds: seconds));
    }
    expect(budgets, [60, 15, 20, 25, 30, 35, 40, 45, 50, 60]);
    abort.complete();
    await tester.pump();
    await done;
    await tester.pump(const Duration(minutes: 2));
    expect(budgets, hasLength(10));
  });

  test(
    'fast or unknown endpoints retain 60s first and 15s retry minimum',
    () async {
      var failNext = false;
      final client = ChatCompletionClient(
        retryDelay: Duration.zero,
        client: MockClient((_) async {
          if (failNext) {
            failNext = false;
            return http.Response('busy', 503);
          }
          return _ok();
        }),
      );
      addTearDown(client.close);
      final fork = client.fork();
      addTearDown(fork.close);
      final budgets = <int?>[];
      for (final (c, host, model) in [
        (client, 'a', 'x'),
        (fork, 'a', 'x'),
        (fork, 'b', 'x'),
        (fork, 'a', 'y'),
      ]) {
        failNext = c == fork;
        await c.complete(
          configuration: AiServiceConfiguration(
            baseUrl: 'https://$host.test/v1',
            model: model,
          ),
          apiKey: 'test',
          messages: const [],
          tools: const [],
          onHeaderWait: (d, n) => budgets.add(d?.inSeconds),
        );
      }
      expect(budgets, [
        60,
        null,
        60,
        null,
        15,
        null,
        60,
        null,
        15,
        null,
        60,
        null,
        15,
        null,
      ]);
    },
  );

  const busy =
      'gs sub2: Our servers are currently overloaded. Please try again later. (HTTP 503, server_error, request id example)';
  for (final protocol in [
    AiApiProtocol.openAiChatCompletions,
    AiApiProtocol.openAiResponses,
  ]) {
    testWidgets('wrapped 503 schedules 1/9 immediately: $protocol', (
      tester,
    ) async {
      var requests = 0;
      final retries = <AiRequestRetry>[];
      final responses = protocol == AiApiProtocol.openAiResponses;
      final client = ChatCompletionClient(
        client: MockClient((_) async {
          if (++requests == 1) {
            final frame = responses
                ? '{"type":"response.failed","response":{"error":{"type":"proxy_failure","message":"$busy"}}}'
                : '{"error":{"code":"gateway_failure","message":"$busy"}}';
            return http.Response(
              'data: $frame\n\n',
              200,
              headers: {
                'content-type': 'text/event-stream',
                'retry-after': '208',
              },
            );
          }
          return responses
              ? http.Response(
                  '{"status":"completed","output":[{"type":"message","role":"assistant","content":[{"type":"output_text","text":"OK"}]}]}',
                  200,
                )
              : _ok();
        }),
      );
      addTearDown(client.close);
      final result = client.complete(
        configuration: AiServiceConfiguration(protocol: protocol),
        apiKey: 'test',
        messages: const [],
        tools: const [],
        onRetry: retries.add,
      );
      await tester.pump();
      expect(retries.single.attempt, 1);
      expect(retries.single.total, 9);
      final delay = retries.single.delay!;
      expect(delay.inMicroseconds, inInclusiveRange(450000, 500000));
      await tester.pump(delay - const Duration(milliseconds: 1));
      expect(requests, 1);
      await tester.pump(const Duration(milliseconds: 1));
      expect((await result).text, 'OK');
      expect(requests, 2);
    });
  }
  test('generic overload without HTTP code recovers on first retry', () async {
    var requests = 0;
    final client = ChatCompletionClient(
      retryDelay: Duration.zero,
      client: MockClient(
        (_) async => ++requests == 1
            ? http.Response(
                '{"error":{"type":"api_error","message":"Our servers are currently overloaded."}}',
                200,
              )
            : _ok(),
      ),
    );
    addTearDown(client.close);
    final retries = <AiRequestRetry>[];
    expect((await _send(client, retries)).text, 'OK');
    expect(retries.single.attempt, 1);
  });
  for (final delta in [
    '{"reasoning_content":"draft"}',
    '{"content":"<think>draft</think>"}',
    '{"role":"assistant"}',
  ]) {
    test(
      'reasoning-only interruption preserves tool history: $delta',
      () async {
        final bodies = <String>[];
        final retries = <AiRequestRetry>[];
        final text = <String>[];
        final thoughts = <String>[];
        final client = ChatCompletionClient(
          retryDelay: Duration.zero,
          client: MockClient((request) async {
            bodies.add(request.body);
            if (bodies.length > 1) return _ok();
            return http.Response(
              'data: {"choices":[{"delta":$delta}]}\n\n'
              'data: {"error":{"code":"gateway_failure","message":"Upstream response stream was interrupted"}}\n\n',
              200,
              headers: {'content-type': 'text/event-stream'},
            );
          }),
        );
        addTearDown(client.close);
        final result = await client.complete(
          configuration: const AiServiceConfiguration(),
          apiKey: 'test',
          messages: const [
            {
              'role': 'assistant',
              'tool_calls': [
                {
                  'id': 'a',
                  'type': 'function',
                  'function': {'name': 'read_process', 'arguments': '{}'},
                },
              ],
            },
            {'role': 'tool', 'tool_call_id': 'a', 'content': 'saved-result'},
          ],
          tools: const [],
          onRetry: retries.add,
          onTextDelta: text.add,
          onReasoningDelta: thoughts.add,
        );
        expect(bodies, hasLength(2));
        expect(bodies.first, contains('saved-result'));
        expect(bodies.last, bodies.first);
        expect(retries.single.attempt, 1);
        expect(thoughts.join(), delta.contains('draft') ? 'draft' : '');
        expect(text.join(), 'OK');
        expect(result.reasoning, isEmpty);
        expect(result.toolCalls, isEmpty);
      },
    );
  }
  test('wrapped errors explain why retry stopped', () async {
    for (final (response, reason) in [
      (
        http.Response(
          'data: {"choices":[{"delta":{"content":"partial"}}]}\n\ndata: {"error":{"code":"gateway_failure","message":"$busy"}}\n\n',
          200,
          headers: {'content-type': 'text/event-stream'},
        ),
        AiRetryStop.output,
      ),
      (
        http.Response(
          'data: {"choices":[{"delta":{"tool_calls":[{"index":0,"id":"a","type":"function","function":{"name":"example","arguments":"{}"}}]}}]}\n\ndata: {"error":{"code":"gateway_failure","message":"$busy"}}\n\n',
          200,
          headers: {'content-type': 'text/event-stream'},
        ),
        AiRetryStop.output,
      ),
      (
        http.Response(
          '{"error":{"code":"api_error","type":"insufficient_quota","message":"$busy"}}',
          503,
        ),
        AiRetryStop.notTransient,
      ),
      (
        http.Response(
          '{"error":{"code":"gateway_failure","message":"$busy"}}',
          403,
        ),
        AiRetryStop.notTransient,
      ),
    ]) {
      final client = ChatCompletionClient(
        retryDelay: Duration.zero,
        client: MockClient((_) async => response),
      );
      addTearDown(client.close);
      final retries = <AiRequestRetry>[];
      await expectLater(
        _send(client, retries),
        throwsA(
          isA<AiRequestException>().having(
            (e) => e.retryStop,
            'retry stop',
            reason,
          ),
        ),
      );
      expect(retries, isEmpty);
    }
  });

  testWidgets('nine jittered backoffs cap at 10s and reset after recovery', (
    tester,
  ) async {
    var requests = 0;
    final client = ChatCompletionClient(
      client: MockClient((_) async {
        requests++;
        if (requests == 10 || requests == 12) return _ok();
        return http.Response(
          'busy',
          requests.isOdd ? 503 : 429,
          headers: requests.isOdd ? {'retry-after': '208'} : {},
        );
      }),
    );
    addTearDown(client.close);
    final retries = <AiRequestRetry>[];
    final first = _send(client, retries);
    await tester.pump();
    for (final ms in [
      500,
      1000,
      2000,
      4000,
      8000,
      10000,
      10000,
      10000,
      10000,
    ]) {
      final retry = retries.last;
      expect(retry.total, 9);
      expect(retry.attempt, requests);
      expect(
        retry.delay!.inMicroseconds,
        inInclusiveRange(900 * ms, 1000 * ms),
      );
      final before = requests;
      final early = retry.delay! - const Duration(milliseconds: 1);
      await tester.pump(early);
      expect(requests, before);
      await tester.pump(const Duration(milliseconds: 1));
      expect(requests, before + 1);
      expect(ModelRequestScheduler.shared.waitingCount, 0);
    }
    expect((await first).text, 'OK');
    final second = _send(client, retries);
    await tester.pump();
    expect(retries.last.attempt, 1);
    await tester.pump(const Duration(seconds: 1));
    expect((await second).text, 'OK');
    expect(requests, 12);
  });

  for (final value in ['75', '301', 'date', 'invalid']) {
    testWidgets('Retry-After $value caps backoff and respects cancellation', (
      tester,
    ) async {
      final abort = Completer<void>();
      var requests = 0;
      final client = ChatCompletionClient(
        client: MockClient((_) async {
          requests++;
          final header = value == 'date'
              ? HttpDate.format(
                  DateTime.now().toUtc().add(const Duration(seconds: 75)),
                )
              : value;
          return http.Response('busy', 429, headers: {'retry-after': header});
        }),
      );
      addTearDown(client.close);
      final retries = <AiRequestRetry>[];
      final result = expectLater(
        _send(client, retries, abort: abort.future),
        throwsA(isA<http.RequestAbortedException>()),
      );
      await tester.pump();
      if (value == 'invalid') {
        expect(
          retries.single.delay!.inMilliseconds,
          inInclusiveRange(450, 500),
        );
      } else {
        expect(retries.single.delay!.inMilliseconds, 30000);
        await tester.pump(const Duration(seconds: 29));
      }
      abort.complete();
      await tester.pump();
      await result;
      await tester.pump(const Duration(minutes: 2));
      expect(requests, 1);
    });
  }

  test('do not spin on permanent failures or quota', () async {
    for (final response in [
      http.Response('unsupported', 501),
      http.Response(
        '{"error":{"message":"maximum context length exceeded"}}',
        500,
      ),
      http.Response('{"error":{"type":"insufficient_quota"}}', 429),
      http.Response('{"error":{"code":"billing_hard_limit_reached"}}', 503),
      http.Response('{"error":{"code":"context_length_exceeded"}}', 500),
      http.Response('{"error":{"code":"server_error"}}', 403),
    ]) {
      final client = ChatCompletionClient(
        retryDelay: Duration.zero,
        client: MockClient((_) async => response),
      );
      addTearDown(client.close);
      final retries = <AiRequestRetry>[];
      await expectLater(
        _send(client, retries),
        throwsA(isA<AiRequestException>()),
      );
      expect(retries, isEmpty);
    }
  });

  test(
    'transient SSE errors before output exhaust the shared retry limit',
    () async {
      const limit = ChatCompletionClient.maxRetries;
      final retries = <AiRequestRetry>[];
      var requests = 0;
      final client = ChatCompletionClient(
        retryDelay: Duration.zero,
        client: MockClient((_) async {
          requests++;
          return http.Response(
            r'data: {"error":{"code":"server_error"}}'
            '\n\n',
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }),
      );
      addTearDown(client.close);
      await expectLater(
        _send(client, retries),
        throwsA(isA<AiRequestException>()),
      );
      expect(requests, limit + 1);
      expect(retries.map((r) => r.total), List.filled(limit, limit));
    },
  );

  test(
    'catalog shares nine retries across pages without replaying earlier pages',
    () async {
      final pages = <String?>[];
      final client = ChatCompletionClient(
        retryDelay: Duration.zero,
        client: MockClient((request) async {
          final token = request.url.queryParameters['pageToken'];
          pages.add(token);
          if (token == null) {
            return http.Response('{"models":[],"nextPageToken":"second"}', 200);
          }
          if (pages.length == 3) {
            return http.Response('{"models":[],"nextPageToken":"third"}', 200);
          }
          return http.Response('Busy', 503);
        }),
      );
      addTearDown(client.close);
      await expectLater(
        client.listModels(
          baseUrl: 'https://example.test/v1',
          apiKey: 'test',
          protocol: AiApiProtocol.googleGemini,
        ),
        throwsA(isA<AiRequestException>()),
      );
      expect(pages, [null, 'second', 'second', ...List.filled(9, 'third')]);
    },
  );
}
