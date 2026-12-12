import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lilygobox/features/assistant/data/chat_completion_client.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';

// Exercise the public HTTP path, including UTF-8 decoding and SSE framing.
class _Chat {
  final text = StringBuffer();
  final reasoning = StringBuffer();
  final cache = <AiTokenUsage>[];
  final statuses = <AiResponseStatus>[];
  int requests = 0;

  Future<AiCompletion> read(
    String payload, {
    bool sse = true,
    bool splitBytes = false,
    bool deepSeek = true,
  }) {
    final client = ChatCompletionClient(
      client: MockClient.streaming((request, body) async {
        await body.drain<void>();
        requests++;
        final bytes = utf8.encode(payload);
        return http.StreamedResponse(
          splitBytes
              ? Stream<List<int>>.fromIterable(bytes.map((b) => [b]))
              : Stream<List<int>>.value(bytes),
          200,
          headers: {
            'content-type': sse ? 'text/event-stream' : 'application/json',
          },
        );
      }),
    );
    addTearDown(client.close);
    return client.complete(
      configuration: AiServiceConfiguration(
        baseUrl: 'https://gateway.test/v1',
        model: deepSeek ? 'deepseek-flash' : 'gpt-5.4',
      ),
      apiKey: 'mock',
      messages: const [
        {'role': 'user', 'content': 'Status?'},
      ],
      tools: const [
        {
          'type': 'function',
          'function': {'name': 'read_status'},
        },
        {
          'type': 'function',
          'function': {'name': 'read_clock'},
        },
      ],
      onTextDelta: text.write,
      onReasoningDelta: reasoning.write,
      onCacheUsage: cache.add,
      onStatus: statuses.add,
    );
  }
}

Map<String, Object?> _call(
  int index,
  String arguments, {
  String? id,
  String? name,
}) => {
  'index': index,
  if (id != null) 'type': 'function',
  'id': ?id,
  'function': {'name': ?name, 'arguments': arguments},
};

String _chunk(Map<String, Object?> delta, {String? finish}) =>
    'data: ${jsonEncode({
      'choices': [
        {'delta': delta, 'finish_reason': finish},
      ],
    })}\n\n';

const _done = 'data: [DONE]\n\n';

String _response(
  bool sse,
  Map<String, Object?> message,
  String finish, {
  Map<String, int>? usage,
}) {
  final json = jsonEncode({
    'choices': [
      {
        'index': 0,
        (sse ? 'delta' : 'message'): message,
        'finish_reason': finish,
      },
    ],
    'usage': ?usage,
  });
  return sse ? 'data: $json\n\n$_done' : json;
}

void main() {
  test('Chat decodes multiline data byte by byte, then reads usage after stop', () async {
    final chat = _Chat();
    final result = await chat.read(
      ': ping\r\n\r\n'
      'data: {"choices":[\r\n'
      'data: {"index":1,"delta":{"content":"ignore"}},\r\n'
      'data:{"index":0,"delta":{"content":"你好🌏"}}]}\r\n\r\n'
      'data: {"choices":[{"delta":{"content":"！"},"finish_reason":"stop"}]}\r\r'
      'data: {"choices":[],"usage":{"prompt_tokens":32,"completion_tokens":3,\n'
      'data: "prompt_tokens_details":{"cached_tokens":8}}}\n\n'
      '$_done',
      splitBytes: true,
      deepSeek: false,
    );
    expect(result.text, '你好🌏！');
    expect(chat.text.toString(), result.text);
    expect(result.finishReason, 'stop');
    expect(result.usage?.outputTokens, 3);
    expect(result.usage?.uncachedTokens, 24);
    expect(chat.cache.single.cachedTokens, 8);
  });

  test(
    'JSON refusal with null content is delivered once as visible text',
    () async {
      final chat = _Chat();
      final result = await chat.read(
        _response(false, {'content': null, 'refusal': '无法回答🛑'}, 'stop'),
        sse: false,
        splitBytes: true,
        deepSeek: false,
      );
      expect(result.text, '无法回答🛑');
      expect(chat.text.toString(), result.text);
      expect(result.toolCalls, isEmpty);
      expect(result.reasoning, isEmpty);
    },
  );

  test(
    'interleaved function fragments are assembled by index, not arrival order',
    () async {
      final chat = _Chat();
      final payload = [
        _chunk({'reasoning_content': '并行查询'}),
        _chunk({
          'tool_calls': [
            _call(1, '{"zone":', id: 'b', name: 'read_clock'),
            _call(0, '{"city":"杭', id: 'a', name: 'read_status'),
          ],
        }),
        _chunk({
          'tool_calls': [_call(0, '州🌧️"}'), _call(1, '"Asia/')],
        }),
        _chunk({
          'tool_calls': [_call(1, 'Shanghai"}')],
        }, finish: 'tool_calls'),
        _done,
      ].join();
      final result = await chat.read(payload, splitBytes: true);
      expect(result.finishReason, 'tool_calls');
      expect(result.toolCalls.map((call) => call.id), ['a', 'b']);
      expect(result.toolCalls.map((call) => call.name), [
        'read_status',
        'read_clock',
      ]);
      expect(result.toolCalls.first.arguments, {'city': '杭州🌧️'});
      expect(result.toolCalls.last.arguments, {'zone': 'Asia/Shanghai'});
      expect(result.reasoning, '并行查询');
      expect(chat.reasoning.toString(), result.reasoning);
      expect(chat.text.toString(), isEmpty);
      expect(
        chat.statuses.where((s) => s == AiResponseStatus.preparingTools),
        hasLength(1),
      );
    },
  );

  for (final sse in [false, true]) {
    group(sse ? 'SSE' : 'JSON', () {
      test('DeepSeek finish usage infers input from hits plus misses, including zero hits', () async {
        for (final hits in [0, 64]) {
          final chat = _Chat();
          final result = await chat.read(
            _response(
              sse,
              {'content': '完成'},
              'stop',
              usage: {
                'prompt_cache_hit_tokens': hits,
                'prompt_cache_miss_tokens': 16,
                'completion_tokens': 7,
              },
            ),
            sse: sse,
          );
          expect(chat.cache.single.inputTokens, hits + 16);
          expect(chat.cache.single.cachedTokens, hits);
          expect(result.usage?.uncachedTokens, 16);
          expect(result.usage?.cacheHitRatio, hits / (hits + 16));
          expect(result.usage?.outputTokens, 7);
        }
      });

      for (final (id, arguments) in const [
        ('a', '{}'),
        ('b', '{"key":'),
        ('b', '[1]'),
      ]) {
        test(
          'rejects the whole batch for second call id=$id arguments=$arguments',
          () async {
            final chat = _Chat();
            final message = {
              'tool_calls': [
                _call(0, '{}', id: 'a', name: 'read_status'),
                _call(1, arguments, id: id, name: 'read_clock'),
              ],
            };
            await expectLater(
              chat.read(_response(sse, message, 'tool_calls'), sse: sse),
              throwsA(
                isA<AiConfigurationException>().having(
                  (e) => e.problem,
                  'problem',
                  AiProblem.invalidResponse,
                ),
              ),
            );
            expect(chat.requests, 1);
          },
        );
      }

      for (final finish in [
        'insufficient_system_resource',
        'aborted',
        'length',
        'content_filter',
      ]) {
        test(
          '$finish blocks a complete function call but preserves usage',
          () async {
            final chat = _Chat();
            final payload = _response(
              sse,
              {
                'content': null,
                'tool_calls': [_call(0, '{}', id: 'a', name: 'read_status')],
              },
              finish,
              usage: {'completion_tokens': 9},
            );
            await expectLater(
              chat.read(payload, sse: sse),
              throwsA(
                isA<AiIncompleteResponseException>()
                    .having((e) => e.finishReason, 'finishReason', finish)
                    .having((e) => e.usage?.outputTokens, 'outputTokens', 9),
              ),
            );
            expect(chat.requests, 1);
          },
        );
      }
    });
  }

  for (final reasoningOnly in [true, false]) {
    final kind = reasoningOnly
        ? 'reasoning'
        : 'a complete tool argument object';
    test(
      'EOF after $kind without finish_reason or DONE fails without retry',
      () async {
        final chat = _Chat();
        final fragment = reasoningOnly
            ? _chunk({'reasoning_content': '正在检查'})
            : _chunk({
                'tool_calls': [_call(0, '{}', id: 'a', name: 'read_status')],
              });
        await expectLater(
          chat.read(fragment),
          throwsA(
            isA<AiConfigurationException>().having(
              (e) => e.problem,
              'problem',
              AiProblem.streamInterrupted,
            ),
          ),
        );
        expect(chat.requests, 1);
        expect(chat.statuses, isNot(contains(AiResponseStatus.retrying)));
        expect(chat.reasoning.toString(), reasoningOnly ? '正在检查' : '');
        expect(chat.text.toString(), isEmpty);
      },
    );
  }
}
