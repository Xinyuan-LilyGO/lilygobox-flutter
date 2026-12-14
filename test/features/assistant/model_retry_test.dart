import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lilygobox/features/assistant/data/chat_completion_client.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';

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
                ? '{"type":"response.failed","response":{"error":{"type":"api_error","message":"$busy"}}}'
                : '{"error":{"message":"$busy"}}';
            return http.Response(
              'data: $frame\n\n',
              200,
              headers: {
                'content-type': 'text/event-stream',
                'retry-after': '95',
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
      expect(retries.single.delay, const Duration(seconds: 95));
      await tester.pump(const Duration(seconds: 94));
      expect(requests, 1);
      await tester.pump(const Duration(seconds: 1));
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
  test('wrapped errors explain why retry stopped', () async {
    for (final (response, reason) in [
      (
        http.Response(
          'data: {"choices":[{"delta":{"content":"partial"}}]}\n\ndata: {"error":{"message":"$busy"}}\n\n',
          200,
          headers: {'content-type': 'text/event-stream'},
        ),
        AiRetryStop.output,
      ),
      (
        http.Response(
          '{"error":{"message":"$busy"}}',
          200,
          headers: {'retry-after': '301'},
        ),
        AiRetryStop.serverDelay,
      ),
      (
        http.Response(
          '{"error":{"code":"api_error","type":"insufficient_quota","message":"$busy"}}',
          503,
        ),
        AiRetryStop.notTransient,
      ),
      (
        http.Response('{"error":{"message":"$busy"}}', 403),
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

  testWidgets('nine jittered backoffs cap at 30s and reset after recovery', (
    tester,
  ) async {
    var requests = 0;
    final client = ChatCompletionClient(
      client: MockClient((_) async {
        requests++;
        if (requests == 10 || requests == 12) return _ok();
        return http.Response('busy', requests.isOdd ? 503 : 429);
      }),
    );
    addTearDown(client.close);
    final retries = <AiRequestRetry>[];
    final first = _send(client, retries);
    await tester.pump();
    for (final seconds in [1, 2, 4, 8, 16, 30, 30, 30, 30]) {
      final retry = retries.last;
      expect(retry.total, 9);
      expect(retry.attempt, requests);
      expect(
        retry.delay!.inMicroseconds,
        inInclusiveRange(800000 * seconds, 1000000 * seconds),
      );
      final before = requests;
      final early = retry.delay! - const Duration(milliseconds: 1);
      await tester.pump(early);
      expect(requests, before);
      await tester.pump(const Duration(milliseconds: 1));
      expect(requests, before + 1);
    }
    expect((await first).text, 'OK');
    final second = _send(client, retries);
    await tester.pump();
    expect(retries.last.attempt, 1);
    await tester.pump(const Duration(seconds: 1));
    expect((await second).text, 'OK');
    expect(requests, 12);
  });

  for (final value in ['75', 'date', 'invalid']) {
    testWidgets('Retry-After $value respects server minimum and stop', (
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
          inInclusiveRange(800, 1000),
        );
      } else {
        expect(
          retries.single.delay!.inMilliseconds,
          inInclusiveRange(73000, 75000),
        );
        await tester.pump(const Duration(seconds: 31));
      }
      abort.complete();
      await tester.pump();
      await result;
      await tester.pump(const Duration(minutes: 2));
      expect(requests, 1);
    });
  }

  test(
    'do not spin on excessive Retry-After, permanent failures or quota',
    () async {
      for (final response in [
        http.Response('busy', 503, headers: {'retry-after': '301'}),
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
    },
  );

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
