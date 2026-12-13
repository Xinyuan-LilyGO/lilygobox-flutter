import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/features/assistant/data/context_compaction.dart';
import 'package:lilygobox/features/assistant/domain/reasoning.dart';

void main() {
  test('mid-turn compaction keeps the original request and complete tool exchanges', () {
    final history = <Map<String, Object?>>[
      {'role': 'user', 'content': 'Keep this exact request'},
      {'role': 'assistant', 'content': 'Earlier current-turn work. ' * 256},
      {
        'role': 'assistant',
        'tool_calls': [
          {
            'id': 'first',
            'function': {'name': 'test_tool', 'arguments': '{}'},
          },
          {
            'id': 'second',
            'function': {'name': 'test_tool', 'arguments': '{}'},
          },
        ],
      },
      {'role': 'tool', 'tool_call_id': 'first', 'content': 'First result'},
      {'role': 'tool', 'tool_call_id': 'second', 'content': 'Second result'},
      {'role': 'assistant', 'content': 'Current checkpoint'},
    ];
    final plan = planContextCompaction(
      history,
      1000,
      threshold: 850,
      underPressure: true,
      previousSummary: 'Prior summary',
    )!;
    expect(plan.retainedUserIndex, 0);
    expect(plan.cut, 2);
    expect(plan.assistantTail, isNull);
    final records = plan.batches.expand((batch) => batch).join('\n');
    expect(records, contains('Prior summary'));
    expect(records, contains('Earlier current-turn work.'));
    expect(records, isNot(contains('Keep this exact request')));
    expect(records, isNot(contains('First result')));

    final tight = planContextCompaction(
      history,
      1000,
      threshold: 160,
      underPressure: true,
      previousSummary: '',
    )!;
    expect(tight.cut, 5);
    final tightRecords = tight.batches.expand((batch) => batch).join('\n');
    expect(tightRecords, contains('First result'));
    expect(tightRecords, contains('Second result'));
  });

  test('a lone oversized user request is never replaced with a summary', () {
    expect(
      planContextCompaction(
        [
          {'role': 'user', 'content': 'Keep this exact request. ' * 1000},
        ],
        1000,
        threshold: 850,
        underPressure: true,
        previousSummary: '',
      ),
      isNull,
    );
  });

  test('fits many records in one budgeted batch and deterministically splits tight budgets', () {
    final history = <Map<String, Object?>>[
      for (var i = 0; i < 60; i++)
        {
          'role': i.isEven ? 'user' : 'assistant',
          'content': 'context $i ${'x' * 300}',
        },
      {'role': 'user', 'content': 'latest'},
    ];
    ContextCompactionPlan plan(int budget) => planContextCompaction(
      history,
      budget,
      underPressure: true,
      threshold: 2000,
      previousSummary: 'Earlier decisions',
    )!;
    final ample = plan(100000).batches.toList();
    final tight = plan(4000).batches.toList();
    expect(ample, hasLength(1));
    expect(tight.length, greaterThan(1));
    expect(plan(4000).batches.toList(), tight);
    expect(tight.expand((batch) => batch), ample.single);
    expect(ample.single.first, contains('Earlier decisions'));
  });

  test('batching retains tool excerpts and image omission', () {
    final history = <Map<String, Object?>>[
      {'role': 'user', 'content': 'original'},
      {'role': 'tool', 'content': 'a' * 5000},
      {
        'role': 'assistant',
        'content': [
          {'type': 'image_url', 'image_url': 'secret'},
        ],
      },
      {'role': 'user', 'content': 'latest'},
    ];
    final plan = planContextCompaction(
      history,
      4000,
      underPressure: true,
      threshold: 1000,
      previousSummary: '',
    )!;
    final records = plan.batches.expand((batch) => batch).join();
    expect(records, contains('[excerpt shortened; original retained]'));
    expect(records, contains('[image omitted]'));
    expect(records, isNot(contains('secret')));
  });
  test('oversized escaped records split within a small token budget', () {
    final text = '🌱多\n\u0001' * 300;
    final plan = planContextCompaction(
      [
        {'role': 'user', 'content': text},
        {'role': 'assistant', 'content': 'done'},
        {'role': 'user', 'content': 'latest'},
      ],
      1000,
      underPressure: true,
      threshold: 500,
      previousSummary: '',
    )!;
    final batches = plan.batches.toList();
    expect(batches.length, greaterThan(1));
    final recovered = StringBuffer();
    for (final batch in batches) {
      expect(
        estimateContextTokens(compactionPayload('', batch)),
        lessThan(500),
      );
      for (final record in batch) {
        final decoded = jsonDecode(record) as Map;
        if (decoded['role'] == 'user') recovered.write(decoded['content']);
      }
    }
    expect(recovered.toString(), text);
  });
  test('summary and tool fragments fit small estimated batch budget', () {
    final plan = planContextCompaction(
      [
        {'role': 'user', 'content': 'old'},
        {
          'role': 'assistant',
          'tool_calls': [
            {
              'id': 'call',
              'function': {'name': 'lookup', 'arguments': '参\n' * 200},
            },
          ],
        },
        {'role': 'tool', 'tool_call_id': 'call', 'content': '工具\n' * 500},
        {'role': 'user', 'content': 'latest'},
      ],
      1000,
      underPressure: true,
      threshold: 500,
      previousSummary: '摘要🌱\n' * 300,
    )!;
    final records = <Map>[];
    for (final batch in plan.batches) {
      expect(
        estimateContextTokens(compactionPayload('', batch)),
        lessThan(491),
      );
      records.addAll(batch.map((record) => jsonDecode(record) as Map));
    }
    expect(
      records.where((r) => r['role'] == 'previous_summary').length,
      greaterThan(1),
    );
    expect(records.where((r) => r['arguments'] != null).length, greaterThan(1));
    expect(records.where((r) => r['role'] == 'tool'), isNotEmpty);
  });

  test(
    'insufficient fixed overhead and oversized metadata fail explicitly',
    () {
      expect(
        () => planContextCompaction(
          [
            {'role': 'user', 'content': 'old'},
            {'role': 'user', 'content': 'latest'},
          ],
          100,
          underPressure: true,
          threshold: 80,
          previousSummary: '',
        ),
        throwsStateError,
      );
      final plan = planContextCompaction(
        [
          {'role': 'user', 'content': 'old'},
          {
            'role': 'assistant',
            'tool_calls': [
              {
                'id': '工' * 64,
                'function': {'name': '具' * 64, 'arguments': 'x'},
              },
            ],
          },
          {'role': 'user', 'content': 'latest'},
        ],
        550,
        underPressure: true,
        threshold: 500,
        previousSummary: '',
      )!;
      expect(() => plan.batches.toList(), throwsStateError);
    },
  );
  test(
    'dynamic cursor budgets each request using its actual rolling summary',
    () {
      final raw = [
        for (var i = 0; i < 10; i++)
          jsonEncode({'role': 'user', 'content': '消息🌱' * 60}),
      ];
      final start = ContextCompactionCursor(raw);
      final first = nextContextCompactionBatch(
        start,
        requestBudget: 1000,
        summary: '',
        outputTokens: 100,
        instruction: 'instruction',
      )!;
      final again = nextContextCompactionBatch(
        start,
        requestBudget: 1000,
        summary: '',
        outputTokens: 100,
        instruction: 'instruction',
      )!;
      expect(again.records, first.records);
      final next = nextContextCompactionBatch(
        first.next,
        requestBudget: 1000,
        summary: '摘要' * 200,
        outputTokens: 100,
        instruction: 'instruction',
      )!;
      expect(next.estimatedInputTokens, lessThanOrEqualTo(900));
      expect(next.records.length, lessThanOrEqualTo(first.records.length));
    },
  );

  test('dynamic retry refragments without loss or advancing its cursor', () {
    final text = '多🌱\n\u0001' * 300;
    final start = ContextCompactionCursor([
      jsonEncode({
        'role': 'assistant',
        'name': 'tool',
        'id': '1',
        'arguments': text,
      }),
    ]);
    DynamicCompactionBatch? get(ContextCompactionCursor c, int limit) =>
        nextContextCompactionBatch(
          c,
          requestBudget: 1500,
          summary: 'prior',
          outputTokens: 100,
          instruction: 'system',
          inputLimit: limit,
        );
    final wide = get(start, 900)!;
    final retried = get(start, 350)!;
    expect(retried.records.single.length, lessThan(wide.records.single.length));
    final recovered = StringBuffer();
    var cursor = start;
    while (cursor.hasMore) {
      final batch = get(cursor, 350)!;
      expect(batch.estimatedInputTokens, lessThanOrEqualTo(350));
      for (final raw in batch.records) {
        final record = jsonDecode(raw) as Map;
        expect(record['name'], 'tool');
        recovered.write(record['arguments']);
      }
      cursor = batch.next;
    }
    expect(recovered.toString(), text);
  });

  test('dynamic budget rejects excessive summary and metadata', () {
    final cursor = ContextCompactionCursor([
      jsonEncode({'role': 'user', 'content': 'text'}),
    ]);
    expect(
      () => nextContextCompactionBatch(
        cursor,
        requestBudget: 200,
        summary: '摘要' * 200,
        outputTokens: 50,
        instruction: 'system',
      ),
      throwsStateError,
    );
    final metadata = ContextCompactionCursor([
      jsonEncode({'role': 'assistant', 'id': 'id' * 500}),
    ]);
    expect(
      () => nextContextCompactionBatch(
        metadata,
        requestBudget: 250,
        summary: '',
        outputTokens: 20,
        instruction: 'system',
      ),
      throwsStateError,
    );
  });

  test('compactionThinkingOutputLimit scales with reasoning effort', () {
    const budget = 100000;
    expect(compactionThinkingOutputLimit(budget), 4096);
    expect(
      compactionThinkingOutputLimit(
        budget,
        reasoningEffort: AiReasoningEffort.none,
      ),
      4096,
    );
    expect(
      compactionThinkingOutputLimit(
        budget,
        reasoningEffort: AiReasoningEffort.low,
      ),
      8192,
    );
    expect(
      compactionThinkingOutputLimit(
        budget,
        reasoningEffort: AiReasoningEffort.medium,
      ),
      12288,
    );
    expect(
      compactionThinkingOutputLimit(
        budget,
        reasoningEffort: AiReasoningEffort.max,
      ),
      16384,
    );
  });
}
