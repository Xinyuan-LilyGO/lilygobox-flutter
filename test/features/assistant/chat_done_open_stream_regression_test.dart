import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lilygobox/features/assistant/data/chat_completion_client.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';

void main() {
  for (final heartbeat in [false, true]) {
    test('DONE completes without transport EOF (heartbeat=$heartbeat)', () async {
      final stream = StreamController<List<int>>();
      final connected = Completer<void>();
      final client = ChatCompletionClient(
        client: MockClient.streaming((request, body) async {
          connected.complete();
          return http.StreamedResponse(
            stream.stream,
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }),
      );
      final result = client.complete(
        configuration: const AiServiceConfiguration(),
        apiKey: 'test',
        messages: const [],
        tools: const [],
      );
      await connected.future;
      stream.add(
        utf8.encode('data: {"choices":[{"delta":{"content":"Hello"}}]}\n\n'),
      );
      var heartbeatCount = 0;
      final timer = heartbeat
          ? Timer.periodic(const Duration(milliseconds: 20), (_) {
              heartbeatCount++;
              stream.add(utf8.encode(': keep-alive\n\n'));
            })
          : null;
      if (heartbeat) {
        await Future<void>.delayed(const Duration(milliseconds: 60));
        expect(heartbeatCount, greaterThan(0));
      }
      stream.add(
        utf8.encode(
          'data: ${jsonEncode({
            'choices': [
              {
                'delta': {
                  'tool_calls': [
                    {
                      'index': 0,
                      'id': 'call-1',
                      'function': {'name': 'set_theme', 'arguments': '{\"theme\":\"light\"}'},
                    },
                  ],
                },
                'finish_reason': 'tool_calls',
              },
            ],
          })}\n\n'
          'data: ${jsonEncode({
            'choices': [],
            'usage': {'prompt_tokens': 12, 'completion_tokens': 8},
          })}\n\n'
          'data: [DONE]\n\n'
          'data: ${jsonEncode({
            'choices': [
              {
                'delta': {'content': ' ignored'},
              },
            ],
          })}\n\n',
        ),
      );
      try {
        final completion = await result.timeout(
          const Duration(milliseconds: 250),
        );
        expect(completion.text, 'Hello');
        expect(completion.finishReason, 'tool_calls');
        expect(completion.usage?.inputTokens, 12);
        expect(completion.usage?.outputTokens, 8);
        expect(completion.toolCalls.single.id, 'call-1');
        expect(completion.toolCalls.single.name, 'set_theme');
        expect(completion.toolCalls.single.arguments, {'theme': 'light'});
      } finally {
        timer?.cancel();
        await stream.close();
        await client.close();
      }
    });
  }
  for (final protocol in [
    AiApiProtocol.openAiResponses,
    AiApiProtocol.googleGemini,
  ]) {
    test('DONE does not terminate other protocol $protocol', () async {
      final payload = protocol == AiApiProtocol.openAiResponses
          ? {'type': 'response.completed', 'response': {'output': [{'type': 'message', 'content': [{'type': 'output_text', 'text': 'after'}]}]}}
          : {
              'candidates': [
                {
                  'finishReason': 'STOP',
                  'content': {
                    'parts': [
                      {'text': 'after'},
                    ],
                  },
                },
              ],
            };
      final client = ChatCompletionClient(
        client: MockClient.streaming(
          (request, body) async => http.StreamedResponse(
            Stream.value(
              utf8.encode('data: [DONE]\n\ndata: ${jsonEncode(payload)}\n\n'),
            ),
            200,
          ),
        ),
      );
      final result = await client.complete(
        configuration: AiServiceConfiguration(protocol: protocol),
        apiKey: 'test',
        messages: const [],
        tools: const [],
      );
      expect(result.text, 'after');
      await client.close();
    });
  }
}
