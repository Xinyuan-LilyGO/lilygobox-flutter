import 'dart:convert';

import 'models.dart';

/// 展示条目保留稳定标识，使执行状态更新后仍保持用户的展开选择。
class AiProcessEntry {
  const AiProcessEntry(
    this.id,
    this.event, {
    this.events = const [],
    this.reasoningEnd,
  });

  final Duration? reasoningEnd;
  final String id;
  final AiProcessEvent event;
  final List<AiProcessEvent> events;
}

/// Older inline compactions stored operation-relative timestamps. Recover a
/// best-effort segment position from the preceding recorded event; the exact
/// original start is unavailable. The stored operation duration remains intact.
List<AiProcessEvent> normalizeAiProcessEventTimes(List<AiProcessEvent> events) {
  if (!events.any((event) =>
      event.toolName == 'compact_context' &&
      event.operationId != null &&
      event.toolArguments?['trigger'] != null &&
      event.toolArguments?['segmentTime'] != true)) {
    return events;
  }
  final offsets = <String, Duration>{};
  var previous = Duration.zero;
  final result = <AiProcessEvent>[];
  for (final event in events) {
    final id = event.operationId;
    if (id != null && event.toolName == 'compact_context' &&
        event.toolArguments?['trigger'] != null &&
        event.toolArguments?['segmentTime'] != true) {
      offsets.putIfAbsent(id, () => previous);
    }
    final offset = offsets[id];
    final normalized = offset == null || event.toolArguments?['segmentTime'] == true
        ? event
        : AiProcessEvent(
            type: event.type,
            elapsed: offset + event.elapsed,
            status: event.status,
            toolName: event.toolName,
            operationId: id,
            toolArguments: {...?event.toolArguments, 'segmentTime': true},
            model: event.model,
            reasoningEffort: event.reasoningEffort,
            processingSpeed: event.processingSpeed,
            text: event.text,
            action: event.action,
            retry: event.retry,
          );
    result.add(normalized);
    if (normalized.elapsed > previous) previous = normalized.elapsed;
  }
  return result;
}

/// 将同次调用的准备、批准、执行与结果归为一个操作，保留完整过程。
List<AiProcessEntry> buildAiProcessTimeline(List<AiProcessEvent> events) {
  events = normalizeAiProcessEventTimes(events);
  final reasoningEnds = <String, Duration>{};
  final groups = <String, List<AiProcessEvent>>{};
  for (final (index, event) in events.indexed) {
    final operationId = event.operationId;
    final id = operationId == null ? 'event-$index' : 'operation-$operationId';
    // 过滤前记录紧随推理的阶段边界，避免把下一次工具耗时计入思考。
    if (event.type == AiProcessEventType.reasoning &&
        index + 1 < events.length) {
      reasoningEnds[id] = events[index + 1].elapsed;
    }
    (groups[id] ??= []).add(event);
  }
  return List.unmodifiable([
    for (final group in groups.entries)
      AiProcessEntry(
        group.key,
        group.value.last,
        reasoningEnd: reasoningEnds[group.key],
        events: group.value.last.operationId == null
            ? const []
            : List.unmodifiable(group.value),
      ),
  ]);
}

/// 状态栏负责实时连接、准备与收尾；详情只呈现有内容的操作、推理、失败和重试。
/// 保留原始索引作为键，避免过滤后展开状态跳到下一行。
List<AiProcessEntry> visibleAiProcessTimeline(List<AiProcessEvent> events) {
  final waiting = <String>{};
  return buildAiProcessTimeline(events)
      .where((entry) {
        final event = entry.event;
        final action = event.action;
        // 同一进程连续空读只保留一次。输出、异常、审批和最终退出结果不能折掉。
        if (action != null && action.name == 'read_process') {
          final id = action.arguments['process_id'];
          if (id is String) {
            var idle = false;
            if (action.succeeded &&
                entry.events.every(
                  (e) =>
                      e == event || e.status == AiResponseStatus.executingTools,
                )) {
              try {
                final data = jsonDecode(action.output);
                idle =
                    data is Map &&
                    data['running'] == true &&
                    data['output'] == '' &&
                    data['output_truncated'] != true;
              } on FormatException {
                // 旧会话可能只有文本摘要，保留原行。
              }
            }
            if (idle && !waiting.add(id)) return false;
            if (!idle) waiting.remove(id);
          }
        }
        if (event.type == AiProcessEventType.reasoning) {
          return event.text.trim().isNotEmpty;
        }
        if (event.type != AiProcessEventType.status ||
            event.operationId != null) {
          return true;
        }
        return !const {
          AiResponseStatus.connecting,
          AiResponseStatus.awaitingReply,
          AiResponseStatus.thinking,
          AiResponseStatus.streaming,
          AiResponseStatus.preparingTools,
          AiResponseStatus.completed,
        }.contains(event.status);
      })
      .toList(growable: false);
}
