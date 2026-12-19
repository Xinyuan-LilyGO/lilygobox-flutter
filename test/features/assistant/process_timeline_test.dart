import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/domain/process_timeline.dart';

AiProcessEvent running(String id, {String name = 'read_file'}) =>
    AiProcessEvent(
      type: AiProcessEventType.status,
      elapsed: const Duration(seconds: 1),
      status: AiResponseStatus.executingTools,
      operationId: id,
      toolName: name,
    );

AiProcessEvent completed(String? id, {bool success = true}) => AiProcessEvent(
  type: AiProcessEventType.action,
  elapsed: const Duration(seconds: 2),
  operationId: id,
  action: AiProcessingStep(
    name: 'read_file',
    arguments: {'path': 'a.txt'},
    succeeded: success,
    output: success ? 'file contents' : 'permission denied',
  ),
);

void main() {
  test('only redundant empty reads of the same process collapse', () {
    AiProcessEvent read(String id, String output) => AiProcessEvent(
      type: AiProcessEventType.action,
      elapsed: Duration.zero,
      action: AiProcessingStep(
        name: 'read_process',
        arguments: {'process_id': id},
        succeeded: true,
        output: '{"running":true,"output":"$output"}',
      ),
    );
    final raw = [
      read('p', ''),
      read('p', ''),
      read('q', ''),
      read('p', 'new'),
      read('p', ''),
    ];
    expect(visibleAiProcessTimeline(raw).map((e) => e.id), [
      'event-0',
      'event-2',
      'event-3',
      'event-4',
    ]);
  });
  test(
    'visible history keeps automatic misses, explicit memory calls and errors',
    () {
      AiProcessEvent memory(String? id) => AiProcessEvent(
        type: AiProcessEventType.action,
        elapsed: Duration.zero,
        operationId: id,
        action: AiProcessingStep(
          name: 'search_memory',
          arguments: {'found': 0, 'used': 0},
          succeeded: true,
          output: '',
        ),
      );
      final raw = [
        for (final status in [
          AiResponseStatus.connecting,
          AiResponseStatus.thinking,
          AiResponseStatus.completed,
        ])
          AiProcessEvent(
            type: AiProcessEventType.status,
            elapsed: Duration.zero,
            status: status,
          ),
        memory(null),
        memory('manual'),
        completed('error', success: false),
      ];
      expect(visibleAiProcessTimeline(raw).map((e) => e.id), [
        'event-3',
        'operation-manual',
        'operation-error',
      ]);
      expect(buildAiProcessTimeline(raw), hasLength(6));
    },
  );
  test('legacy compaction keeps its duration on the segment timeline', () {
    const before = AiProcessEvent(type: AiProcessEventType.reasoning,
      elapsed: Duration(seconds: 55), text: 'Reasoning');
    const start = AiProcessEvent(type: AiProcessEventType.status,
      elapsed: Duration.zero, operationId: 'legacy', toolName: 'compact_context',
      status: AiResponseStatus.connecting, toolArguments: {'trigger': 'auto'});
    final finish = AiProcessEvent(type: AiProcessEventType.action,
      elapsed: const Duration(seconds: 17), operationId: 'legacy',
      action: AiProcessingStep(name: 'compact_context', arguments: {'durationMicros': 17000000}, succeeded: true));
    final raw = [before, start, finish];
    final timeline = buildAiProcessTimeline(raw);
    expect(timeline.first.reasoningEnd, const Duration(seconds: 55));
    expect(timeline.last.events.first.elapsed, const Duration(seconds: 55));
    expect(timeline.last.event.elapsed, const Duration(seconds: 72));
    expect(timeline.last.event.action, same(finish.action));
    expect(start.elapsed, Duration.zero);
    expect(finish.elapsed, const Duration(seconds: 17));
  });

  test('compaction retains the operation result between turn statuses', () {
    const operationId = 'compaction-1';
    final events = [
      const AiProcessEvent(
        type: AiProcessEventType.status,
        status: AiResponseStatus.connecting,
        elapsed: Duration.zero,
      ),
      const AiProcessEvent(
        type: AiProcessEventType.status,
        status: AiResponseStatus.thinking,
        elapsed: Duration(seconds: 1),
        operationId: operationId,
      ),
      const AiProcessEvent(
        type: AiProcessEventType.action,
        elapsed: Duration(seconds: 2),
        operationId: operationId,
      ),
      const AiProcessEvent(
        type: AiProcessEventType.status,
        status: AiResponseStatus.completed,
        elapsed: Duration(seconds: 2),
      ),
    ];

    final timeline = buildAiProcessTimeline(events);

    expect(timeline, hasLength(3));
    expect(timeline.first.event.status, AiResponseStatus.connecting);
    expect(timeline[1].id, 'operation-$operationId');
    expect(timeline[1].event.type, AiProcessEventType.action);
    expect(timeline[1].events, hasLength(2));
    expect(timeline.last.event.status, AiResponseStatus.completed);
  });

  test(
    'one call updates one row without changing its identity or raw events',
    () {
      final start = running('one');
      final finish = completed('one');
      final events = [start, finish];
      final before = buildAiProcessTimeline([start]);
      final after = buildAiProcessTimeline(events);
      expect(after, hasLength(1));
      expect(after.single.id, before.single.id);
      expect(after.single.event, same(finish));
      expect(after.single.events, [start, finish]);
      expect(events, [start, finish]);
    },
  );

  test('repeated calls to the same tool stay separate', () {
    final result = buildAiProcessTimeline([
      running('one'),
      completed('one'),
      running('two'),
      completed('two'),
    ]);
    expect(result, hasLength(2));
    expect(result.map((entry) => entry.id).toSet(), hasLength(2));
  });

  test('approval, reasoning and retries remain in chronological order', () {
    const approval = AiProcessEvent(
      type: AiProcessEventType.status,
      elapsed: Duration.zero,
      status: AiResponseStatus.awaitingApproval,
    );
    const thought = AiProcessEvent(
      type: AiProcessEventType.reasoning,
      elapsed: Duration.zero,
      text: 'Inspect the file.',
    );
    const retry = AiProcessEvent(
      type: AiProcessEventType.retry,
      elapsed: Duration(seconds: 3),
      retry: AiRequestRetry(1, 'error'),
    );
    final result = buildAiProcessTimeline([
      thought,
      approval,
      running('one'),
      completed('one', success: false),
      retry,
    ]);
    expect(result, hasLength(4));
    expect(result[0].event, same(thought));
    expect(result[1].event, same(approval));
    expect(result[2].event.action!.succeeded, isFalse);
    expect(result[3].event, same(retry));
  });

  test(
    'independent events without operation IDs are not merged by tool name',
    () {
      const independent = AiProcessEvent(
        type: AiProcessEventType.status,
        elapsed: Duration.zero,
        status: AiResponseStatus.executingTools,
        toolName: 'read_file',
      );
      expect(
        buildAiProcessTimeline([
          independent,
          completed(null),
          independent,
          completed(null),
        ]),
        hasLength(4),
      );
    },
  );

  test('an interrupted operation and its stop record remain visible', () {
    const stop = AiProcessEvent(
      type: AiProcessEventType.status,
      elapsed: Duration(seconds: 2),
      status: AiResponseStatus.stopped,
    );
    final result = buildAiProcessTimeline([running('one'), stop]);
    expect(result, hasLength(2));
    expect(result.last.event, same(stop));
  });

  test('web execution and result use the same grouping rule', () {
    const start = AiProcessEvent(
      type: AiProcessEventType.status,
      elapsed: Duration.zero,
      status: AiResponseStatus.accessingWeb,
      toolName: 'read_webpage',
      operationId: 'web',
    );
    final result = AiProcessEvent(
      type: AiProcessEventType.action,
      elapsed: const Duration(seconds: 2),
      operationId: 'web',
      action: AiProcessingStep(
        name: 'read_webpage',
        arguments: {'url': 'https://example.com'},
        succeeded: true,
        output: 'Page text',
      ),
    );
    expect(buildAiProcessTimeline([start, result]).single.event, same(result));
  });

  test('preparation and approval belong to the same operation, retries stay outside', () {
    const prepare = AiProcessEvent(
      type: AiProcessEventType.status,
      elapsed: Duration.zero,
      operationId: 'one',
      toolName: 'read_file',
      status: AiResponseStatus.preparingTools,
    );
    const approval = AiProcessEvent(
      type: AiProcessEventType.status,
      elapsed: Duration.zero,
      operationId: 'one',
      toolName: 'read_file',
      status: AiResponseStatus.awaitingApproval,
    );
    const retry = AiProcessEvent(
      type: AiProcessEventType.retry,
      elapsed: Duration(seconds: 3),
      retry: AiRequestRetry(1, 'failure'),
    );
    final start = running('one');
    final finish = completed('one');
    final original = [prepare, approval, start, finish, retry];
    final result = buildAiProcessTimeline(original);
    expect(result, hasLength(2));
    expect(result.first.events, [prepare, approval, start, finish]);
    expect(result.first.event, same(finish));
    expect(result.last.event, same(retry));
    expect(original, hasLength(5));
  });
}
