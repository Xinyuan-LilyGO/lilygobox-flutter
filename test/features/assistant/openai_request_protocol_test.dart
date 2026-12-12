import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lilygobox/features/assistant/data/chat_completion_client.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/domain/reasoning.dart';

const _tools = <Map<String, Object?>>[
  {
    'type': 'function',
    'function': {
      'name': 'read_status',
      'parameters': {'type': 'object'},
    },
  },
];
const _call = {
  'id': 'call_a',
  'type': 'function',
  'function': {'name': 'read_status', 'arguments': '{}'},
};
const _result = {'role': 'tool', 'tool_call_id': 'call_a', 'content': 'ready'};
const _history = <Map<String, Object?>>[
  {'role': 'user', 'content': 'First'},
  {'role': 'assistant', 'content': 'Yes', 'reasoning_content': '  previous  '},
  {'role': 'user', 'content': 'Status?'},
  {
    'role': 'assistant',
    'content': null,
    'reasoning_content': 'tool reasoning',
    'tool_calls': [_call],
  },
  _result,
];

Future<Map<String, dynamic>> _request(
  String model, {
  bool responses = false,
  String base = 'https://gateway.test/v1',
  AiReasoningEffort? effort,
  AiProcessingSpeed speed = AiProcessingSpeed.standard,
  List<String>? tiers,
  int? limit,
  List<Map<String, Object?>> messages = const [
    {'role': 'user', 'content': 'Hi'},
  ],
  List<Map<String, Object?>> tools = const [],
}) async {
  late Map<String, dynamic> body;
  final client = ChatCompletionClient(
    client: MockClient((request) async {
      body = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        responses
            ? '{"status":"completed","output":[{"type":"message","role":"assistant","content":[{"type":"output_text","text":"ok"}]}]}'
            : '{"choices":[{"message":{"role":"assistant","content":"ok"},"finish_reason":"stop"}]}',
        200,
        headers: {'content-type': 'application/json'},
      );
    }),
  );
  addTearDown(client.close);
  await client.complete(
    configuration: AiServiceConfiguration(
      baseUrl: base,
      protocol: responses
          ? AiApiProtocol.openAiResponses
          : AiApiProtocol.openAiChatCompletions,
      model: model,
      reasoningEffort: effort,
      processingSpeed: speed,
      serviceTiers: tiers,
    ),
    apiKey: 'mock',
    messages: messages,
    tools: tools,
    maxTokens: limit,
  );
  expect(body['model'], model);
  expect(body['stream'], isTrue);
  return body;
}

void main() {
  test(
    'official Chat refuses unsupported tools locally without rerouting',
    () async {
      const base = 'https://api.openai.com/v1';
      for (final id in [
        'gpt-6-astra',
        'gpt-6.1-terra',
        'gpt-6.1-sol',
        'gpt-6.2-astra',
        'gpt-6.2-sol',
        'gpt-6-sol',
        'gpt-6-luna',
      ]) {
        await expectLater(
          _request(
            id,
            base: base,
            tools: _tools,
            effort: AiReasoningEffort.high,
          ),
          throwsA(
            isA<AiRequestException>().having(
              (e) => e.code,
              'code',
              'tools_require_responses',
            ),
          ),
        );
        expect((await _request(id, base: base)).containsKey('tools'), isFalse);
        expect((await _request(id, tools: _tools))['tools'], _tools);
        final responses = await _request(
          id,
          base: base,
          responses: true,
          tools: _tools,
        );
        expect(responses['tools'].single['name'], 'read_status');
      }
      for (final id in ['gpt-6-sol', 'gpt-6-luna']) {
        final chat = await _request(
          id,
          base: base,
          tools: _tools,
          effort: AiReasoningEffort.none,
        );
        expect(chat['tools'], _tools);
        expect(chat['reasoning_effort'], 'none');
      }
    },
  );

  test('Ultra stays on supported gateways, never on api.openai.com', () async {
    for (final responses in [false, true]) {
      for (final (base, effort, expected) in const [
        ('https://api.openai.com/v1', AiReasoningEffort.ultra, null),
        ('https://api.openai.com/v1', AiReasoningEffort.max, 'max'),
        ('https://gateway.test', AiReasoningEffort.ultra, 'ultra'),
      ]) {
        final body = await _request(
          'gpt-6-sol',
          base: base,
          responses: responses,
          effort: effort,
        );
        expect(
          responses
              ? ((body['reasoning'] as Map?)?['effort'])
              : body['reasoning_effort'],
          expected,
        );
        if (expected == null) {
          expect(body.containsKey('reasoning'), isFalse);
          expect(body.containsKey('reasoning_effort'), isFalse);
        }
      }
    }
  });

  test(
    'DeepSeek Chat only restores native Responses reasoning, not UI text',
    () async {
      const messages = <Map<String, Object?>>[
        {
          'role': 'assistant',
          'content': 'Gemini',
          'reasoning_content': 'private',
          'response_items': [
            {'thoughtSignature': 'signed', 'thought': true, 'text': 'private'},
          ],
        },
        {
          'role': 'assistant',
          'content': 'Checking',
          'reasoning_content': 'summary',
          'response_items': [
            {
              'type': 'reasoning',
              'encrypted_content': 'opaque',
              'summary': [
                {'type': 'summary_text', 'text': 'summary'},
              ],
              'content': [
                {'type': 'reasoning_text', 'text': 'private'},
              ],
            },
          ],
          'tool_calls': [_call],
        },
        _result,
        {
          'role': 'assistant',
          'content': 'Done',
          'reasoning_content': 'display only',
          'response_items': [
            {
              'type': 'reasoning',
              'summary': [],
              'content': [
                {'type': 'reasoning_text', 'text': ' native '},
                {'type': 'reasoning_text', 'text': 'text '},
              ],
            },
            {'type': 'message', 'role': 'assistant', 'content': 'Done'},
          ],
        },
      ];
      final body = await _request(
        'deepseek-flash',
        messages: messages,
        tools: _tools,
      );
      expect(body['messages'], [
        {'role': 'assistant', 'content': 'Gemini'},
        {
          'role': 'assistant',
          'content': 'Checking',
          'tool_calls': [_call],
        },
        _result,
        {
          'role': 'assistant',
          'content': 'Done',
          'reasoning_content': ' native text ',
        },
      ]);
    },
  );

  test(
    'DeepSeek Chat formats developer instructions, files and argument objects',
    () async {
      final body = await _request(
        'deepseek-flash',
        messages: const [
          {
            'role': 'developer',
            'content': [
              {'type': 'text', 'text': 'Rules'},
            ],
          },
          {
            'role': 'user',
            'content': [
              {
                'type': 'file',
                'file': {'file_id': 'file-1'},
              },
            ],
          },
          {
            'role': 'assistant',
            'content': null,
            'tool_calls': [
              {
                'id': 'call_a',
                'type': 'function',
                'function': {
                  'name': 'read_status',
                  'arguments': <String, Object?>{},
                },
              },
            ],
          },
          _result,
        ],
      );
      expect(body['messages'], [
        {'role': 'system', 'content': 'Rules'},
        {
          'role': 'user',
          'content': [
            {'type': 'file', 'file_id': 'file-1'},
          ],
        },
        {
          'role': 'assistant',
          'content': null,
          'tool_calls': [_call],
        },
        _result,
      ]);
    },
  );

  test(
    'Responses converts nested Chat files and respects DeepSeek input types',
    () async {
      const image = 'data:image/png;base64,YWJj';
      const data = 'data:application/pdf;base64,YWJj';
      for (final model in ['gpt-5.4', 'deepseek-flash']) {
        final body = await _request(
          model,
          responses: true,
          messages: const [
            {
              'role': 'user',
              'content': [
                {'type': 'text', 'text': 'Read'},
                {
                  'type': 'file',
                  'file': {'file_id': 'file-1'},
                },
                {'type': 'file', 'file_id': 'file-2'},
                {
                  'type': 'file',
                  'file': {'file_data': data, 'filename': 'note.pdf'},
                },
                {
                  'type': 'file',
                  'file': {'file_data': image, 'filename': 'icon.png'},
                },
              ],
            },
          ],
        );
        expect(body['input'].single['content'], [
          {'type': 'input_text', 'text': 'Read'},
          {'type': 'input_file', 'file_id': 'file-1'},
          {'type': 'input_file', 'file_id': 'file-2'},
          if (model == 'deepseek-flash')
            {'type': 'input_image', 'image_url': image}
          else ...[
            {'type': 'input_file', 'file_data': data, 'filename': 'note.pdf'},
            {'type': 'input_file', 'file_data': image, 'filename': 'icon.png'},
          ],
        ]);
      }
    },
  );

  test('Chat selects exactly one provider-specific output limit', () async {
    for (final (base, model, modern) in const [
      ('https://api.openai.com/v1', 'deployment', true),
      ('https://api.deepseek.com/beta', 'deployment', false),
      ('https://gateway.test', 'openai/gpt-4o-mini', true),
      ('https://gateway.test', 'group/gpt-6.3-astra', true),
      ('https://gateway.test', 'o3-mini', true),
      ('https://gateway.test', 'deepseek-v4-pro', false),
      ('https://api.openai.com.example.test', 'plain', false),
    ]) {
      final body = await _request(model, base: base, limit: 1024);
      expect(
        body[modern ? 'max_completion_tokens' : 'max_tokens'],
        1024,
        reason: model,
      );
      expect(
        body.containsKey(modern ? 'max_tokens' : 'max_completion_tokens'),
        isFalse,
      );
      expect(body.containsKey('max_output_tokens'), isFalse);
    }
  });

  test(
    'Chat strips internal and foreign data, leaves tool pairs intact',
    () async {
      final messages = [
        ..._history,
        const <String, Object?>{
          'role': 'assistant',
          'phase': 'final_answer',
          'content': 'Done',
          'response_items': [
            {'text': 'private', 'thoughtSignature': 'opaque'},
          ],
        },
      ];
      final original = jsonEncode(messages);
      final body = await _request(
        'gpt-5.4',
        messages: messages,
        tools: _tools,
        effort: AiReasoningEffort.high,
      );
      expect(body['tools'], _tools);
      expect(body['tool_choice'], 'auto');
      expect(body['reasoning_effort'], 'high');
      expect(body.containsKey('max_completion_tokens'), isFalse);
      expect(body.containsKey('reasoning'), isFalse);
      final history = body['messages'] as List;
      expect(history[1], {'role': 'assistant', 'content': 'Yes'});
      expect(history[3], {
        'role': 'assistant',
        'content': null,
        'tool_calls': [_call],
      });
      expect(history[4], _result);
      expect(history.last, {'role': 'assistant', 'content': 'Done'});
      expect(jsonEncode(messages), original);
    },
  );

  test(
    'DeepSeek Chat preserves every reasoning round, even without a call',
    () async {
      for (final (base, model) in const [
        ('https://api.deepseek.com', 'custom'),
        ('https://gateway.test', 'group/deepseek-flash'),
      ]) {
        final body = await _request(
          model,
          base: base,
          effort: AiReasoningEffort.max,
          speed: AiProcessingSpeed.fast,
          tiers: const ['priority'],
          messages: _history,
          tools: _tools,
          limit: 8192,
        );
        expect(body['thinking'], {'type': 'enabled'});
        expect(body['reasoning_effort'], 'max');
        expect(body['messages'], _history);
        expect(body['max_tokens'], 8192);
        expect(body['stream_options'], {'include_usage': true});
        expect(body.containsKey('service_tier'), isFalse);
      }
      final off = await _request(
        'deepseek-v4-pro',
        effort: AiReasoningEffort.none,
      );
      expect(off['thinking'], {'type': 'disabled'});
      expect(off.containsKey('reasoning_effort'), isFalse);
    },
  );

  test(
    'OpenAI Responses preserves encrypted items, phase and call IDs once',
    () async {
      const items = [
        {
          'type': 'reasoning',
          'id': 'rs_1',
          'encrypted_content': 'opaque',
          'summary': [],
        },
        {
          'type': 'message',
          'role': 'assistant',
          'phase': 'commentary',
          'content': 'Checking',
        },
        {
          'type': 'function_call',
          'id': 'fc_a',
          'name': 'read_status',
          'call_id': 'call_a',
          'arguments': '{}',
        },
      ];
      final body = await _request(
        'gpt-5.4',
        responses: true,
        tools: _tools,
        effort: AiReasoningEffort.high,
        speed: AiProcessingSpeed.fast,
        tiers: const ['priority'],
        limit: 2000,
        messages: const [
          {'role': 'system', 'content': 'Stable'},
          {'role': 'user', 'content': 'Status?'},
          {
            'role': 'assistant',
            'response_items': items,
            'content': 'Checking',
            'tool_calls': [_call],
          },
          _result,
        ],
      );
      expect(body['instructions'], 'Stable');
      expect(body['input'], [
        {'role': 'user', 'content': 'Status?'},
        ...items,
        {
          'type': 'function_call_output',
          'call_id': 'call_a',
          'output': 'ready',
        },
      ]);
      expect(body['reasoning'], {'effort': 'high', 'summary': 'auto'});
      expect(body['service_tier'], 'priority');
      expect(body['store'], isFalse);
      expect(body['max_output_tokens'], 2000);
      expect(body.containsKey('stream_options'), isFalse);
      expect(body['tools'], [
        {
          'type': 'function',
          'name': 'read_status',
          'parameters': {'type': 'object'},
          'strict': false,
        },
      ]);
    },
  );

  test(
    'DeepSeek Responses replays native items and omits unsupported options',
    () async {
      const items = [
        {
          'type': 'reasoning',
          'content': [
            {'type': 'reasoning_text', 'text': 'prior'},
          ],
          'summary': [],
        },
        {'type': 'web_search_call', 'kind': 'read_link', 'signature': 'signed'},
        {'type': 'message', 'role': 'assistant', 'content': 'Read'},
      ];
      final body = await _request(
        'deepseek-flash',
        responses: true,
        limit: 512,
        effort: AiReasoningEffort.none,
        tiers: const ['fast'],
        speed: AiProcessingSpeed.fast,
        messages: const [
          {'role': 'assistant', 'response_items': items, 'content': 'Read'},
          {'role': 'user', 'content': 'Next'},
        ],
      );
      expect(body['input'], [
        {'type': 'reasoning', 'content': items.first['content']},
        ...items.skip(1),
        {'role': 'user', 'content': 'Next'},
      ]);
      expect(body['reasoning'], {'effort': 'none'});
      expect(body['max_output_tokens'], 512);
      for (final key in [
        'store',
        'include',
        'service_tier',
        'stream_options',
        'thinking',
        'reasoning_effort',
        'max_tokens',
      ]) {
        expect(body.containsKey(key), isFalse, reason: key);
      }
    },
  );

  test(
    'Gemini parts fall back to canonical text and tools, not raw items',
    () async {
      for (final model in ['deepseek-flash', 'gpt-4.1']) {
        final body = await _request(
          model,
          responses: true,
          messages: const [
            {
              'role': 'assistant',
              'content': 'Checking',
              'tool_calls': [_call],
              'reasoning_content': 'private',
              'response_items': [
                {
                  'functionCall': {'name': 'read_status'},
                  'thoughtSignature': 'opaque',
                },
              ],
            },
            _result,
          ],
        );
        expect(body['input'], [
          {'role': 'assistant', 'content': 'Checking'},
          {
            'type': 'function_call',
            'call_id': 'call_a',
            'name': 'read_status',
            'arguments': '{}',
          },
          {
            'type': 'function_call_output',
            'call_id': 'call_a',
            'output': 'ready',
          },
        ]);
        expect(body.containsKey('reasoning'), isFalse);
      }
    },
  );
  test(
    'Responses does not request summaries on unsupported or disabled models',
    () async {
      for (final (model, effort) in const [
        ('gpt-4o', AiReasoningEffort.high),
        ('o1', AiReasoningEffort.low),
        ('o3-mini', AiReasoningEffort.high),
        ('gpt-5.4', AiReasoningEffort.none),
        ('deepseek-v4-pro', AiReasoningEffort.high),
      ]) {
        final body = await _request(model, responses: true, effort: effort);
        expect(
          (body['reasoning'] as Map?)?.containsKey('summary') ?? false,
          isFalse,
          reason: model,
        );
      }
    },
  );

  test(
    'DeepSeek Responses converts Chat tool history including reasoning',
    () async {
      final body = await _request(
        'deepseek-flash',
        responses: true,
        effort: AiReasoningEffort.high,
        messages: _history,
        tools: _tools,
      );
      final input = body['input'] as List;
      expect(body['tools'], [
        {
          'type': 'function',
          'name': 'read_status',
          'parameters': {'type': 'object'},
        },
      ]);
      expect(input[1].containsKey('summary'), isFalse);
      expect(input[1]['content'].single['text'], '  previous  ');
      expect(input[4]['content'].single['text'], 'tool reasoning');
      expect(input[5]['type'], 'function_call');
      expect(input[6]['call_id'], input[5]['call_id']);
      expect(body['reasoning'], {'effort': 'high'});
    },
  );

  test(
    'Responses never replays foreign reasoning between OpenAI and DeepSeek',
    () async {
      for (final model in ['deepseek-flash', 'gpt-5.4']) {
        final body = await _request(
          model,
          responses: true,
          messages: [
            {
              'role': 'assistant',
              'content': 'Answer',
              'response_items': [
                if (model == 'deepseek-flash')
                  {
                    'type': 'reasoning',
                    'encrypted_content': 'private',
                    'summary': [],
                  }
                else
                  {
                    'type': 'reasoning',
                    'content': [
                      {'type': 'reasoning_text', 'text': 'private'},
                    ],
                  },
                {'type': 'message', 'role': 'assistant', 'content': 'Answer'},
              ],
            },
            {'role': 'user', 'content': 'Next'},
          ],
        );
        expect((body['input'] as List).length, 2);
        expect(jsonEncode(body['input']), isNot(contains('private')));
      }
    },
  );
}
