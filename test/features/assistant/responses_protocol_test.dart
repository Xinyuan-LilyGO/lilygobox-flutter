import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lilygobox/features/assistant/data/chat_completion_client.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';

void main() {
  const reasoning = {
    'type': 'reasoning',
    'id': 'r',
    'encrypted_content': 'opaque',
    'content': [
      {'type': 'reasoning_text', 'text': 'Plan'},
    ],
    'summary': [
      {'type': 'summary_text', 'text': 'Summary'},
    ],
  };
  const refusal = {'type': 'refusal', 'refusal': 'No.'};
  const message = {
    'type': 'message',
    'id': 'm',
    'phase': 'final_answer',
    'content': [refusal],
  };
  const call = {
    'type': 'function_call',
    'call_id': 'cid',
    'id': 'fc',
    'status': 'completed',
    'name': 'set_theme',
    'arguments': '{"theme":"light"}',
  };
  const completed = {
    'status': 'completed',
    'output': [reasoning, message, call],
  };
  String frames(List<Map<String, Object?>> events) =>
      events.map((e) => 'data: ${jsonEncode(e)}\n\n').join();
  Future<AiCompletion> request(
    String wire, {
    bool stream = true,
    StringBuffer? text,
    StringBuffer? thinking,
  }) {
    final client = ChatCompletionClient(
      client: MockClient(
        (_) async => http.Response(
          wire,
          200,
          headers: {
            'content-type': stream ? 'text/event-stream' : 'application/json',
          },
        ),
      ),
    );
    addTearDown(client.close);
    return client.complete(
      configuration: const AiServiceConfiguration(
        protocol: AiApiProtocol.openAiResponses,
      ),
      apiKey: 'unused',
      messages: const [],
      tools: const [],
      onTextDelta: text?.write,
      onReasoningDelta: thinking?.write,
    );
  }

  for (final streamed in [false, true]) {
    test(
      'Responses preserves public reasoning, refusal, phase and raw tool history (stream=$streamed)',
      () async {
        final text = StringBuffer(), thinking = StringBuffer();
        final wire = streamed
            ? frames([
                {
                  'type': 'response.reasoning_summary_text.delta',
                  'output_index': 0,
                  'delta': 'Sum',
                },
                {
                  'type': 'response.reasoning_summary_part.done',
                  'output_index': 0,
                  'part': {'type': 'summary_text', 'text': 'Summary'},
                },
                {
                  'type': 'response.output_item.done',
                  'output_index': 0,
                  'item': reasoning,
                },
                {
                  'type': 'response.refusal.delta',
                  'output_index': 1,
                  'delta': 'N',
                },
                {
                  'type': 'response.refusal.done',
                  'output_index': 1,
                  'refusal': 'No.',
                },
                {
                  'type': 'response.content_part.done',
                  'output_index': 1,
                  'part': refusal,
                },
                {
                  'type': 'response.output_item.done',
                  'output_index': 1,
                  'item': message,
                },
                {
                  'type': 'response.output_item.done',
                  'output_index': 2,
                  'item': call,
                },
                {'type': 'response.completed', 'response': completed},
              ])
            : jsonEncode(completed);
        final result = await request(
          wire,
          stream: streamed,
          text: text,
          thinking: thinking,
        );
        expect(text.toString(), 'No.');
        expect(thinking.toString(), 'SummaryPlan');
        expect(result.text, text.toString());
        expect(result.reasoning, thinking.toString());
        expect(result.responseItems, completed['output']);
        expect(result.toolCalls.single.id, 'cid');
        expect(result.toolCalls.single.arguments, {'theme': 'light'});
      },
    );
  }

  test(
    'item.done without response.completed never yields a tool call',
    () async {
      await expectLater(
        request(
          frames([
            {'type': 'response.output_item.done', 'item': call},
          ]),
        ),
        throwsA(isA<AiConfigurationException>()),
      );
    },
  );

  for (final status in ['incomplete', 'failed', 'cancelled', 'in_progress']) {
    for (final streamed in [false, true]) {
      test(
        'reject contradictory/nonfinal $status snapshot (stream=$streamed)',
        () async {
          final response = {...completed, 'status': status};
          final wire = streamed
              ? frames([
                  {'type': 'response.completed', 'response': response},
                ])
              : jsonEncode(response);
          await expectLater(
            request(wire, stream: streamed),
            throwsA(
              anyOf(isA<AiRequestException>(), isA<AiConfigurationException>()),
            ),
          );
        },
      );
    }
  }

  test(
    'completed envelope cannot authorize unfinished or malformed tools',
    () async {
      for (final item in [
        {...call, 'status': 'in_progress'},
        {...call, 'arguments': '{'},
      ]) {
        await expectLater(
          request(
            jsonEncode({
              'status': 'completed',
              'output': [item],
            }),
            stream: false,
          ),
          throwsA(isA<AiConfigurationException>()),
        );
      }
    },
  );

  const emptyFinal = {
    'type': 'response.completed',
    'response': {'status': 'completed', 'output': []},
  };
  Map<String, Object?> itemDone(int i, Object item) => {
    'type': 'response.output_item.done',
    'output_index': i,
    'item': item,
  };
  const argumentDelta = {
    'type': 'response.function_call_arguments.delta',
    'item_id': 'fc',
    'output_index': 2,
    'delta': '{"theme":',
  };
  const argumentDone = {
    'type': 'response.function_call_arguments.done',
    'item_id': 'fc',
    'output_index': 2,
    'arguments': '{"theme":"light"}',
  };
  final withoutCallId = Map<String, Object?>.of(call)..remove('call_id');

  test('empty terminal output replays only ordered item.done snapshots', () async {
    final text = StringBuffer(), thinking = StringBuffer();
    final result = await request(
      frames([
        // First seen by id only; bind that same item to its output index later.
        {
          'type': 'response.content_part.added',
          'item_id': 'm',
          'part': {'type': 'refusal', 'refusal': 'N'},
        },
        {
          'type': 'response.reasoning_summary_part.added',
          'item_id': 'r',
          'part': {'type': 'summary_text', 'text': 'Sum'},
        },
        argumentDelta, argumentDone, argumentDone,
        itemDone(2, call),
        itemDone(2, call),
        itemDone(1, message),
        itemDone(0, reasoning),
        emptyFinal,
      ]),
      text: text,
      thinking: thinking,
    );
    expect(result.responseItems, [reasoning, message, call]);
    expect(result.toolCalls.single.id, 'cid');
    expect(result.toolCalls.single.arguments, {'theme': 'light'});
    expect(text.toString(), 'No.');
    expect(thinking.toString(), 'SummaryPlan');
  });

  test('nonempty terminal output supersedes staged tool snapshots', () async {
    final result = await request(
      frames([
        itemDone(2, withoutCallId),
        {
          'type': 'response.completed',
          'response': {
            'output': [message],
          },
        },
      ]),
    );
    expect(result.toolCalls, isEmpty);
    expect(result.responseItems, [message]);
  });

  test(
    'argument done is not a tool snapshot and cannot authorize a mixed batch',
    () async {
      for (final events in [
        [argumentDelta],
        [argumentDone],
        [itemDone(1, message), argumentDelta, argumentDone],
        [
          {
            'type': 'response.output_item.added',
            'output_index': 2,
            'item': call,
          },
          argumentDone,
        ],
        [
          itemDone(0, {...call, 'id': 'other'}),
          argumentDone,
        ],
      ]) {
        await expectLater(
          request(frames([...events, emptyFinal])),
          throwsA(isA<AiConfigurationException>()),
        );
      }
    },
  );

  test('reject missing or duplicate call_id and malformed arguments regardless of transport', () async {
    for (final items in [
      [withoutCallId],
      [
        {...call, 'call_id': '  '},
      ],
      [
        call,
        {...call, 'id': 'other'},
      ],
      [
        {...call, 'status': 'in_progress'},
      ],
      [
        {...call, 'arguments': '{}[]'},
      ],
    ]) {
      final response = {'status': 'completed', 'output': items};
      for (final result in [
        () => request(jsonEncode(response), stream: false),
        () => request(
          frames([
            {'type': 'response.completed', 'response': response},
          ]),
        ),
        () => request(
          frames([
            for (var i = 0; i < items.length; i++) itemDone(i, items[i]),
            emptyFinal,
          ]),
        ),
      ]) {
        await expectLater(result(), throwsA(isA<AiConfigurationException>()));
      }
    }
  });

  test(
    'metadata-only part snapshots cannot insert or duplicate visible text',
    () async {
      final text = StringBuffer();
      final result = await request(
        frames([
          {
            'type': 'response.content_part.added',
            'item_id': 'm',
            'part': {'type': 'output_text', 'text': ''},
          },
          {
            'type': 'response.content_part.added',
            'item_id': 'm',
            'part': refusal,
          },
          {
            'type': 'response.content_part.done',
            'item_id': 'm',
            'output_index': 1,
            'part': refusal,
          },
          itemDone(1, message),
          emptyFinal,
        ]),
        text: text,
      );
      expect(result.text, 'No.');
      expect(text.toString(), 'No.');
    },
  );
}
