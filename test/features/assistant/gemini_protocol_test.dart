import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lilygobox/features/assistant/data/chat_completion_client.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';

const _configuration = AiServiceConfiguration(
  protocol: AiApiProtocol.googleGemini,
  baseUrl: 'https://gemini.test/v1beta',
  model: 'gemini-4-neon',
);

const _call = {
  'functionCall': {
    'name': 'lookup',
    'id': 'native-1',
    'args': {'city': 'Oslo'},
  },
  'thoughtSignature': 'opaque-1',
};

Map<String, Object?> _candidate({
  List<Object?>? parts,
  String? reason,
  Map<String, Object?> extra = const {},
}) => {
  'candidates': [
    {
      if (parts != null) 'content': {'role': 'model', 'parts': parts},
      'finishReason': ?reason,
      ...extra,
    },
  ],
};

http.Response _reply(bool stream, List<Map<String, Object?>> frames) =>
    http.Response(
      stream
          ? frames.map((e) => 'data: ${jsonEncode(e)}\r\n\r\n').join()
          : jsonEncode(frames.single),
      200,
      headers: {
        'content-type': stream ? 'text/event-stream' : 'application/json',
      },
    );

Future<AiCompletion> _complete(
  bool stream,
  List<Map<String, Object?>> frames, {
  void Function(Map<String, dynamic>)? inspect,
  List<Map<String, Object?>> messages = const [],
  void Function(String)? text,
  void Function(String)? reasoning,
}) {
  final client = ChatCompletionClient(
    client: MockClient((request) async {
      inspect?.call(jsonDecode(request.body) as Map<String, dynamic>);
      return _reply(stream, frames);
    }),
  );
  addTearDown(client.close);
  return client.complete(
    configuration: _configuration,
    apiKey: 'mock',
    messages: messages,
    tools: const [
      {
        'type': 'function',
        'function': {'name': 'lookup'},
      },
    ],
    onTextDelta: text,
    onReasoningDelta: reasoning,
  );
}

void main() {
  testWidgets('empty Gemini parts never renew the stream idle deadline', (
    tester,
  ) async {
    final input = StreamController<List<int>>.broadcast();
    final client = ChatCompletionClient(
      client: MockClient.streaming((request, body) async {
        await body.drain<void>();
        return http.StreamedResponse(input.stream, 200);
      }),
    );
    addTearDown(client.close);
    addTearDown(input.close);
    final text = <String>[];
    Object? failure;
    final pending = client
        .complete(
          configuration: _configuration,
          apiKey: 'mock',
          messages: const [],
          tools: const [],
          onTextDelta: text.add,
        )
        .then<void>(
          (_) {},
          onError: (Object error) {
            failure = error;
          },
        );
    void send(List<Object?> parts) {
      final event = _candidate(parts: parts);
      input.add(utf8.encode('data: ${jsonEncode(event)}\n\n'));
    }

    await tester.pump();
    expect(input.hasListener, isTrue);
    send(const [
      {'text': 'First'},
    ]);
    await tester.pump();
    expect(text, ['First']);
    for (var i = 0; i < 2; i++) {
      await tester.pump(const Duration(seconds: 149));
      send(const [
        {},
        {'text': ''},
        {'thought': true, 'text': ''},
        {'text': '', 'thoughtSignature': 'opaque'},
      ]);
      await tester.pump();
    }
    expect(failure, isNull);
    await tester.pump(const Duration(seconds: 2));
    expect(failure, isA<TimeoutException>());
    await pending;
  });

  test(
    'empty signature parts are replayable but not output progress',
    () async {
      const signature = {'text': '', 'thoughtSignature': 'opaque'};
      final result = await _complete(true, [
        _candidate(parts: [signature]),
        _candidate(parts: [signature], reason: 'STOP'),
      ]);
      expect(result.responseItems, [signature, signature]);
      expect(result.streamedOutputChunks, 0);
      expect(result.text, isEmpty);
      expect(result.reasoning, isEmpty);
    },
  );

  for (final stream in [false, true]) {
    group(stream ? 'Gemini SSE' : 'Gemini JSON', () {
      test(
        'replays ordered native parts and pairs parallel results by id',
        () async {
          const parts = [
            {'thought': true, 'text': 'Summary'},
            {'text': 'Answer'},
            {'text': '', 'thoughtSignature': 'opaque-0'},
            {
              'executableCode': {'language': 'PYTHON', 'code': '1 + 1'},
            },
            {
              'codeExecutionResult': {'outcome': 'OUTCOME_OK', 'output': '2'},
            },
            _call,
            {
              'functionCall': {'name': 'lookup', 'id': 'native-2'},
            },
            {
              'functionCall': {'name': 'lookup'},
            },
          ];
          final text = <String>[];
          final reasoning = <String>[];
          final result = await _complete(
            stream,
            [
              if (stream) _candidate(parts: parts.take(3).toList()),
              _candidate(
                parts: stream ? parts.skip(3).toList() : parts,
                reason: 'STOP',
              ),
            ],
            text: text.add,
            reasoning: reasoning.add,
          );
          expect(text, ['Answer']);
          expect(reasoning, ['Summary']);
          expect(result.responseItems, parts);
          expect(result.toolCalls.map((c) => c.id), [
            'native-1',
            'native-2',
            'call_2_lookup',
          ]);
          expect(result.toolCalls.first.arguments, {'city': 'Oslo'});
          late Map request;
          await _complete(
            stream,
            [
              _candidate(
                reason: 'STOP',
                parts: const [
                  {'text': 'ok'},
                ],
              ),
            ],
            inspect: (body) => request = body,
            messages: [
              {
                'role': 'assistant',
                'response_items': result.responseItems,
                'tool_calls': [
                  for (final call in result.toolCalls)
                    {
                      'id': call.id,
                      'function': {'name': call.name},
                    },
                ],
              },
              for (final call in result.toolCalls)
                {'role': 'tool', 'tool_call_id': call.id, 'content': call.id},
            ],
          );
          final contents = request['contents'] as List;
          expect(contents.first, {'role': 'model', 'parts': parts});
          expect(contents.last, {
            'role': 'user',
            'parts': [
              for (final call in result.toolCalls)
                {
                  'functionResponse': {
                    'name': 'lookup',
                    if (call.id.startsWith('native-')) 'id': call.id,
                    'response': {'result': call.id},
                  },
                },
            ],
          });
        },
      );

      test(
        'accepts a tool-only STOP without a thought summary or text',
        () async {
          final result = await _complete(stream, [
            _candidate(parts: [_call], reason: 'STOP'),
          ]);
          expect(result.text, isEmpty);
          expect(result.toolCalls.single.id, 'native-1');
          expect(result.finishReason, 'stop');
        },
      );

      test(
        'prompt blocking is an explicit error even without candidates',
        () async {
          await expectLater(
            _complete(stream, const [
              {
                'promptFeedback': {'blockReason': 'PROHIBITED_CONTENT'},
              },
            ]),
            throwsA(
              isA<AiRequestException>().having(
                (e) => e.code,
                'code',
                'PROHIBITED_CONTENT',
              ),
            ),
          );
        },
      );

      for (final reason in [
        'SAFETY',
        'MISSING_THOUGHT_SIGNATURE',
        'MALFORMED_FUNCTION_CALL',
        'UNEXPECTED_TOOL_CALL',
        'OTHER',
      ]) {
        test('$reason never releases a tool call', () async {
          await expectLater(
            _complete(stream, [
              if (stream) _candidate(parts: [_call]),
              _candidate(
                parts: stream ? null : [_call],
                reason: reason,
                extra: const {'finishMessage': 'Stopped'},
              ),
            ]),
            throwsA(
              isA<AiRequestException>()
                  .having((e) => e.code, 'code', reason)
                  .having((e) => e.message, 'detail', contains('Stopped')),
            ),
          );
        });
      }

      test('blocked safety ratings take precedence over STOP', () async {
        await expectLater(
          _complete(stream, [
            _candidate(
              parts: [_call],
              reason: 'STOP',
              extra: const {
                'safetyRatings': [
                  {'blocked': true, 'category': 'HARM_CATEGORY_HARASSMENT'},
                ],
              },
            ),
          ]),
          throwsA(
            isA<AiRequestException>()
                .having((e) => e.code, 'code', 'SAFETY')
                .having(
                  (e) => e.message,
                  'category',
                  contains('HARM_CATEGORY_HARASSMENT'),
                ),
          ),
        );
      });

      for (final reason in ['MAX_TOKENS', 'CONTINUATION']) {
        test('$reason preserves usage and fails before dispatch', () async {
          await expectLater(
            _complete(stream, [
              if (stream) _candidate(parts: [_call]),
              {
                ..._candidate(reason: reason, parts: stream ? null : [_call]),
                'usageMetadata': {
                  'thoughtsTokenCount': 12,
                  'candidatesTokenCount': 3,
                },
              },
            ]),
            throwsA(
              isA<AiIncompleteResponseException>()
                  .having(
                    (e) => e.finishReason,
                    'reason',
                    reason == 'MAX_TOKENS' ? 'length' : reason,
                  )
                  .having((e) => e.usage?.outputTokens, 'usage', 15),
            ),
          );
        });
      }

      test(
        'invalid arguments or reused ids fail the entire call batch',
        () async {
          for (final invalid in [
            _call,
            {
              'functionCall': {'name': 'lookup', 'args': 'not an object'},
            },
          ]) {
            await expectLater(
              _complete(stream, [
                _candidate(parts: [_call, invalid], reason: 'STOP'),
              ]),
              throwsA(
                isA<AiRequestException>().having(
                  (e) => e.code,
                  'code',
                  'MALFORMED_FUNCTION_CALL',
                ),
              ),
            );
          }
        },
      );
    });
  }

  test(
    'SSE combines partial usage snapshots and accepts usage after STOP',
    () async {
      final result = await _complete(true, [
        {
          ..._candidate(
            parts: const [
              {'text': 'One'},
            ],
            reason: 'FINISH_REASON_UNSPECIFIED',
          ),
          'usageMetadata': {
            'promptTokenCount': 7,
            'cachedContentTokenCount': 0,
            'thoughtsTokenCount': 4,
          },
        },
        _candidate(
          parts: const [
            {'text': ' two'},
          ],
          reason: 'STOP',
        ),
        {
          'usageMetadata': {'candidatesTokenCount': 3},
        },
      ]);
      expect(result.text, 'One two');
      expect(result.usage?.inputTokens, 7);
      expect(result.usage?.cachedTokens, 0);
      expect(result.usage?.outputTokens, 7);
    },
  );

  test(
    'JSON tool batches require an explicit successful terminal reason',
    () async {
      await expectLater(
        _complete(false, [
          _candidate(parts: [_call]),
        ]),
        throwsA(
          isA<AiConfigurationException>().having(
            (e) => e.problem,
            'problem',
            AiProblem.invalidResponse,
          ),
        ),
      );
    },
  );

  test(
    'user and tool media remain media, not text URLs or stringified objects',
    () async {
      late Map body;
      await _complete(
        false,
        [
          _candidate(
            parts: const [
              {'text': 'ok'},
            ],
            reason: 'STOP',
          ),
        ],
        inspect: (request) => body = request,
        messages: const [
          {
            'role': 'user',
            'content': [
              {
                'type': 'image_url',
                'image_url': {'url': 'https://cdn.test/a.png'},
                'mimeType': 'image/png',
              },
            ],
          },
          {
            'role': 'assistant',
            'response_items': [_call],
          },
          {
            'role': 'tool',
            'tool_call_id': 'native-1',
            'content': [
              {'type': 'text', 'text': 'see image'},
              {
                'type': 'image_url',
                'image_url': {'url': 'data:image/png;base64,AQID'},
              },
            ],
          },
        ],
      );
      final contents = body['contents'] as List;
      expect(contents.first['parts'].single, {
        'fileData': {
          'fileUri': 'https://cdn.test/a.png',
          'mimeType': 'image/png',
        },
      });
      expect(contents.last['parts'].single['functionResponse'], {
        'id': 'native-1',
        'name': 'lookup',
        'response': {'result': 'see image'},
        'parts': [
          {
            'inlineData': {'mimeType': 'image/png', 'data': 'AQID'},
          },
        ],
      });
    },
  );
}
