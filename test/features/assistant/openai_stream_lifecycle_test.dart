import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lilygobox/features/assistant/data/chat_completion_client.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';

const _chat = AiApiProtocol.openAiChatCompletions;
const _responses = AiApiProtocol.openAiResponses;

// A gateway can keep the connection open indefinitely after its last event.
// Test the protocol result independently of transport EOF and wall-clock time.
class _Gateway {
  _Gateway({String contentType = 'text/event-stream'}) {
    client = ChatCompletionClient(
      retryDelay: Duration.zero,
      client: MockClient.streaming((request, body) async {
        await body.drain<void>();
        final input = StreamController<List<int>>.broadcast();
        streams.add(input);
        return http.StreamedResponse(
          input.stream,
          200,
          headers: {'content-type': contentType},
        );
      }),
    );
    addTearDown(() async {
      await client.close();
      for (final stream in streams) {
        await stream.close();
      }
    });
  }

  final streams = <StreamController<List<int>>>[];
  late final ChatCompletionClient client;

  void send(String event, {int? index}) =>
      streams[index ?? streams.length - 1].add(utf8.encode(event));

  _Result start(AiApiProtocol protocol) {
    final result = _Result();
    unawaited(
      client
          .complete(
            configuration: AiServiceConfiguration(
              protocol: protocol,
              baseUrl: 'https://example.test/v1',
              model: 'gpt-6.3-astra',
            ),
            apiKey: 'test',
            messages: const [],
            tools: const [],
            onTextDelta: result.text.write,
            onStatus: result.statuses.add,
          )
          .then<void>(
            (value) {
              result.reply = value;
            },
            onError: (Object error) {
              result.error = error;
            },
          ),
    );
    return result;
  }
}

class _Result {
  final statuses = <AiResponseStatus>[];
  final text = StringBuffer();
  AiCompletion? reply;
  Object? error;
}

void main() {
  testWidgets(
    'Chat heartbeats, usage and empty choices cannot extend the deadline',
    (tester) async {
      final gateway = _Gateway();
      final result = gateway.start(_chat);
      await tester.pump();
      expect(result.statuses.last, AiResponseStatus.awaitingReply);
      for (var attempt = 1; attempt <= 10; attempt++) {
        expect(gateway.streams.length, attempt);
        for (var i = 0; i < 3; i++) {
          await tester.pump(const Duration(seconds: 99));
          gateway.send(
            ': ping\n\ndata: {"choices":[],"usage":{"prompt_tokens":1}}\n\n'
            'data: {"choices":[{"delta":{"role":"assistant","content":""}}]}\n\n',
          );
          await tester.pump();
        }
        await tester.pump(const Duration(seconds: 3));
        await tester.pump();
      }
      expect(result.error, isA<TimeoutException>());
      expect(gateway.streams, hasLength(10));
      expect(gateway.streams.any((stream) => stream.hasListener), isFalse);
    },
  );

  testWidgets(
    'Chat progress renews the deadline but pings after finish do not delay the result',
    (tester) async {
      final gateway = _Gateway();
      final result = gateway.start(_chat);
      await tester.pump();
      await tester.pump(const Duration(seconds: 280));
      gateway.send('data: {"choices":[{"delta":{"content":"ok"}}]}\n\n');
      await tester.pump();
      await tester.pump(const Duration(seconds: 280));
      gateway.send(
        'data: {"choices":[{"delta":{},"finish_reason":"stop"}]}\n\n',
      );
      await tester.pump();
      expect(
        result.reply,
        isNull,
        reason: 'Leave time for the usage-only chunk',
      );
      await tester.pump(const Duration(milliseconds: 300));
      gateway.send(
        'data: {"choices":[],"usage":{"completion_tokens":9}}\n\n: ping\n\n',
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(result.error, isNull);
      expect(result.reply?.text, 'ok');
      expect(result.reply?.finishReason, 'stop');
      expect(result.reply?.usage?.outputTokens, 9);
      expect(gateway.streams.single.hasListener, isFalse);
    },
  );

  testWidgets(
    'one request finishing cannot cancel a sibling on the same client',
    (tester) async {
      final gateway = _Gateway();
      final first = gateway.start(_responses);
      await tester.pump();
      final second = gateway.start(_chat);
      await tester.pump();
      gateway.send(
        'data: {"type":"response.completed","response":{"output":[]}}\n\n',
        index: 0,
      );
      await tester.pump();
      expect(first.reply, isNotNull);
      expect(gateway.streams[0].hasListener, isFalse);
      expect(gateway.streams[1].hasListener, isTrue);
      gateway.send(
        'data: {"choices":[{"delta":{"content":"second"}}]}\n\ndata: [DONE]\n\n',
      );
      await tester.pump();
      expect(second.reply?.text, 'second');
    },
  );

  testWidgets(
    'closing a client releases all active streams, not just the last one',
    (tester) async {
      final gateway = _Gateway();
      final a = gateway.start(_chat);
      final b = gateway.start(_responses);
      await tester.pump();
      await gateway.client.close();
      await tester.pump();
      expect(a.error, isA<http.RequestAbortedException>());
      expect(b.error, isA<http.RequestAbortedException>());
      expect(gateway.streams.any((s) => s.hasListener), isFalse);
    },
  );

  for (final protocol in [_chat, _responses]) {
    final responses = protocol == _responses;
    testWidgets(
      '$protocol: reasoning-only stalls fail without replaying the reasoning',
      (tester) async {
        final gateway = _Gateway();
        final result = gateway.start(protocol);
        await tester.pump();
        gateway.send(
          responses
              ? 'data: {"type":"response.reasoning_summary_text.delta","delta":"Working"}\n\n'
              : 'data: {"choices":[{"delta":{"reasoning_content":"Working"}}]}\n\n',
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 300));
        await tester.pump();
        expect(result.error, isA<TimeoutException>());
        expect(gateway.streams, hasLength(1));
      },
    );

    testWidgets('$protocol: event-only errors interrupt an open stream', (
      tester,
    ) async {
      final gateway = _Gateway();
      final result = gateway.start(protocol);
      await tester.pump();
      gateway.send(
        'event: error\r\ndata: {"code":"bad_input","message":"Invalid"}\r\n\r\n',
      );
      await tester.pump();
      expect(
        result.error,
        isA<AiRequestException>().having((e) => e.code, 'code', 'bad_input'),
      );
      expect(gateway.streams.single.hasListener, isFalse);
    });

    testWidgets(
      '$protocol: refusal is visible across CR frames, split CRLF and split UTF-8',
      (tester) async {
        final gateway = _Gateway();
        final result = gateway.start(protocol);
        await tester.pump();
        final first = responses
            ? '{"type":"response.refusal.delta","delta":"不能"}'
            : '{"choices":[{"delta":{"content":null,"refusal":"不能"}}]}';
        for (final byte in utf8.encode(': ping\r\n\r\ndata: $first\r\r')) {
          gateway.streams.single.add([byte]);
        }
        await tester.pump();
        expect(result.text.toString(), '不能');
        expect(result.statuses.last, AiResponseStatus.streaming);
        gateway.send(
          responses
              ? 'event: response.completed\r\ndata: {"response":{"output":[\r\ndata: {"type":"message","content":[{"type":"refusal","refusal":"不能"}]}]}}\r\n\r\n'
              : 'data: [DONE]  \r\n\r\n',
        );
        await tester.pump();
        expect(result.reply?.text, '不能');
        expect(result.text.toString(), '不能');
        expect(result.error, isNull);
      },
    );

    testWidgets(
      '$protocol: whitespace cannot keep an unfinished JSON body alive',
      (tester) async {
        final gateway = _Gateway(contentType: 'application/json');
        final result = gateway.start(protocol);
        await tester.pump();
        await tester.pump(const Duration(seconds: 60));
        gateway.send('  \n');
        await tester.pump();
        await tester.pump(const Duration(seconds: 239));
        expect(gateway.streams.length, 1);
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        expect(gateway.streams.length, 2);
        await gateway.client.close();
        await tester.pump();
        expect(result.error, isA<http.RequestAbortedException>());
      },
    );
  }

  testWidgets('Responses: a stray DONE does not succeed or wait five minutes', (
    tester,
  ) async {
    final gateway = _Gateway();
    final result = gateway.start(_responses);
    await tester.pump();
    gateway.send(
      'data: {"type":"response.output_text.delta","delta":"partial"}\n\ndata: [DONE]\n\n',
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(result.text.toString(), 'partial');
    expect(
      result.error,
      isA<AiConfigurationException>().having(
        (e) => e.problem,
        'problem',
        AiProblem.streamInterrupted,
      ),
    );
    expect(gateway.streams.length, 1);
  });

  testWidgets(
    'Responses: contradictory event and payload cannot release tools',
    (tester) async {
      final gateway = _Gateway();
      final result = gateway.start(_responses);
      await tester.pump();
      gateway.send(
        'event: response.failed\ndata: {"type":"response.completed","response":{"output":[{"type":"function_call","name":"lookup","call_id":"call-1","arguments":"{}"}]}}\n\n',
      );
      await tester.pump();
      expect(result.reply, isNull);
      expect(result.error, isA<AiConfigurationException>());
      expect(gateway.streams.single.hasListener, isFalse);
    },
  );

  for (final frame in [
    '{"type":"response.completed"}',
    '{"type":"response.completed","response":{"status":"failed","output":[]}}',
    '{"type":"response.cancelled","response":{"status":"cancelled"}}',
    '{"type":"response.incomplete","response":{"status":"incomplete","incomplete_details":{"reason":"max_output_tokens"}}}',
  ]) {
    testWidgets(
      'Responses: terminate an invalid or unsuccessful final frame: $frame',
      (tester) async {
        final gateway = _Gateway();
        final result = gateway.start(_responses);
        await tester.pump();
        gateway.send('data: $frame\n\n');
        await tester.pump();
        expect(result.error, isNotNull);
        expect(result.reply, isNull);
        expect(gateway.streams.single.hasListener, isFalse);
      },
    );
  }
}
