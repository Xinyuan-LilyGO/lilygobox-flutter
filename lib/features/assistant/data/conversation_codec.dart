import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../domain/models.dart';
import '../domain/reasoning.dart';
import '../domain/web_failure.dart';
import 'chat_completion_client.dart' show AiRequestException;

/// 在存储 isolate 解码后只传回一份正文，不再携带原始消息快照。
typedef DecodedConversation = ({
  Map<String, dynamic> metadata,
  List<AiMessage> messages,
  List<Map<String, Object?>> history,
});

abstract final class ConversationCodec {
  static DecodedConversation decodeSnapshot(Map snapshot) {
    if (snapshot['messages'] is! List || snapshot['history'] is! List) {
      throw const FormatException('Invalid conversation snapshot');
    }
    final ids = <String>{};
    for (final raw in snapshot['messages'] as List) {
      if (raw is! Map ||
          raw['id'] is! String ||
          (raw['id'] as String).isEmpty ||
          !ids.add(raw['id'] as String)) {
        throw const FormatException('Invalid conversation message ID');
      }
    }
    final messages = [
      for (final raw in snapshot['messages'] as List) read(raw as Map),
    ];
    final history = [
      for (final raw in snapshot['history'] as List)
        Map<String, Object?>.from(raw as Map),
    ];
    final metadata = Map<String, dynamic>.from(snapshot)
      ..remove('messages')
      ..remove('history');
    return (metadata: metadata, messages: messages, history: history);
  }

  static Map<String, Object?> step(AiProcessingStep s) => {
    'name': s.name,
    'arguments': s.arguments,
    'succeeded': s.succeeded,
    'output': s.output,
    'webFailure': s.webFailure?.toJson(),
  };
  static AiProcessingStep readStep(Map s) => AiProcessingStep(
    name: s['name'] as String,
    arguments: Map<String, Object?>.from(s['arguments'] as Map),
    succeeded: s['succeeded'] == true,
    output: s['output'] as String? ?? '',
    webFailure: s['webFailure'] is Map
        ? AiWebFailure(
            AiWebProblem.values.singleWhere(
              (p) => p.name == s['webFailure']['error_code'],
            ),
            url: Uri.tryParse(s['webFailure']['url'] as String? ?? ''),
            statusCode: s['webFailure']['status_code'] as int?,
          )
        : null,
  );
  static String? _requestProblem(Object? error) => switch (error) {
    AiConfigurationException(:final problem) => problem.name,
    TimeoutException() => AiProblem.timeout.name,
    http.RequestAbortedException() => null,
    http.ClientException() => AiProblem.connection.name,
    _ => null,
  };

  static Map<String, Object?> _writeRetry(AiRequestRetry retry) => {
    'attempt': retry.attempt,
    'total': ?retry.total,
    'delayUs': ?retry.delay?.inMicroseconds,
    'error': _requestProblem(retry.error) ?? retry.error.toString(),
    'errorProblem': ?_requestProblem(retry.error),
    if (retry.error case AiRequestException(statusCode: final int code))
      'errorHttpStatus': code,
    if (retry.error case AiCompactionException(:final issue))
      'compactionIssue': issue.name,
  };

  static Map<String, Object?> message(AiMessage m) => {
    'id': m.id,
    'role': m.role,
    'content': m.content,
    if (m.continuesReply) 'continuesReply': true,
    if (m.isRoleplayOpening) 'isRoleplayOpening': true,
    'createdAt': m.createdAt?.toIso8601String(),
    'finishedAt': m.finishedAt?.toIso8601String(),
    'toolName': m.toolName,
    'toolArguments': m.toolArguments,
    'toolDecision': m.toolDecision,
    'elapsed': m.elapsed?.inMicroseconds,
    'flowInputId': ?m.flowInputId,
    'previousReplyId': ?m.previousReplyId,
    'nextReplyId': ?m.nextReplyId,
    'flowElapsed': ?m.flowElapsed?.inMicroseconds,
    'flowWallElapsed': ?m.flowWallElapsed?.inMicroseconds,
    'model': m.model,
    'effort': m.reasoningEffort?.name,
    'processingSpeed': ?m.processingSpeed?.name,
    'protocol': m.protocol?.name,
    'status': m.status?.name,
    if (m.interrupted) 'interrupted': true,
    'error': _requestProblem(m.requestError) ?? m.requestError?.toString(),
    'errorProblem': ?_requestProblem(m.requestError),
    if (m.requestError case AiRequestException(statusCode: final int code))
      'errorHttpStatus': code,
    'steps': m.processingSteps.map(step).toList(),
    'retries': m.retries.map(_writeRetry).toList(),
    'attachments': [
      for (final a in m.attachments)
        if (a.isStoredLocally)
          {'name': a.name, 'mime': a.mimeType, 'mediaFile': a.mediaFile}
        else
          {'name': a.name, 'mime': a.mimeType, 'bytes': base64Encode(a.bytes)},
    ],
    'events': [
      for (final e in m.processEvents)
        {
          'type': e.type.name,
          'elapsed': e.elapsed.inMicroseconds,
          'status': e.status?.name,
          'toolName': e.toolName,
          'operationId': e.operationId,
          'arguments': e.toolArguments,
          if (e.model != null) 'model': e.model,
          if (e.reasoningEffort case final effort?) 'effort': effort.name,
          'processingSpeed': ?e.processingSpeed?.name,
          'text': e.text,
          'action': e.action == null ? null : step(e.action!),
          'retry': e.retry == null ? null : _writeRetry(e.retry!),
        },
    ],
  };
  static T? value<T extends Enum>(List<T> values, Object? name) =>
      values.where((v) => v.name == name).firstOrNull;
  static AiResponseStatus? status(Object? name) {
    final s = value(AiResponseStatus.values, name);
    return s == null
        ? null
        : [
            AiResponseStatus.completed,
            AiResponseStatus.failed,
            AiResponseStatus.stopped,
          ].contains(s)
        ? s
        : AiResponseStatus.stopped;
  }

  static Object? _readRequestError(Map data) {
    final problem = value(AiProblem.values, data['errorProblem']);
    if (problem != null) return AiConfigurationException(problem);
    return switch ((data['error'], data['errorHttpStatus'])) {
      (final String description, final int code) => AiRequestException(
        description,
        statusCode: code,
      ),
      _ => data['error'],
    };
  }

  static AiRequestRetry retry(Map r) {
    final issue = value(AiCompactionIssue.values, r['compactionIssue']);
    return AiRequestRetry(
      r['attempt'] as int,
      issue == null ? _readRequestError(r) ?? '' : AiCompactionException(issue),
      total: r['total'] as int?,
      delay: switch (r['delayUs']) {
        final int delay => Duration(microseconds: delay),
        _ => null,
      },
    );
  }

  // 耗时仅用于展示。缺失时沿用上一事件的时间，首条缺失则从零开始，保留事件原顺序。
  static Duration? _elapsed(Object? value) =>
      value is int && value >= 0 ? Duration(microseconds: value) : null;

  static List<AiProcessEvent> _events(List events) {
    var elapsed = Duration.zero;
    final result = <AiProcessEvent>[];
    for (final e in events) {
      final type = value(AiProcessEventType.values, e['type']);
      if (type == null) throw const FormatException('Unknown process event');
      elapsed = _elapsed(e['elapsed']) ?? elapsed;
      result.add(
        AiProcessEvent(
          type: type,
          elapsed: elapsed,
          status: value(AiResponseStatus.values, e['status']),
          toolName: e['toolName'] as String?,
          operationId: e['operationId'] as String?,
          toolArguments: e['arguments'] == null
              ? null
              : Map<String, Object?>.from(e['arguments'] as Map),
          model: e['model'] as String?,
          reasoningEffort: value(AiReasoningEffort.values, e['effort']),
          processingSpeed: value(AiProcessingSpeed.values, e['processingSpeed']),
          text: e['text'] as String? ?? '',
          action: e['action'] == null ? null : readStep(e['action'] as Map),
          retry: e['retry'] == null ? null : retry(e['retry'] as Map),
        ),
      );
    }
    return result;
  }

  static AiMessage read(Map m) {
    if (!m.keys.toSet().containsAll({
          'createdAt',
          'finishedAt',
          'steps',
          'retries',
          'attachments',
          'events',
        }) ||
        m['steps'] is! List ||
        m['retries'] is! List ||
        m['attachments'] is! List ||
        m['events'] is! List) {
      throw const FormatException('Invalid current conversation message');
    }
    final savedStatus = value(AiResponseStatus.values, m['status']);
    final restoredStatus = status(m['status']);
    return AiMessage(
      id: m['id'] as String,
      role: m['role'] as String,
      content: m['content'] as String,
      continuesReply: m['continuesReply'] == true,
      isRoleplayOpening: m['isRoleplayOpening'] == true,
      createdAt: DateTime.tryParse(m['createdAt'] as String? ?? ''),
      finishedAt: DateTime.tryParse(m['finishedAt'] as String? ?? ''),
      toolName: m['toolName'] as String?,
      toolArguments: m['toolArguments'] == null
          ? null
          : Map<String, Object?>.from(m['toolArguments'] as Map),
      toolDecision: m['toolDecision'] as bool?,
      elapsed: _elapsed(m['elapsed']),
      flowInputId: m['flowInputId'] as String?,
      previousReplyId: m['previousReplyId'] as String?,
      nextReplyId: m['nextReplyId'] as String?,
      flowElapsed: _elapsed(m['flowElapsed']),
      flowWallElapsed: _elapsed(m['flowWallElapsed']),
      model: m['model'] as String?,
      reasoningEffort: value(AiReasoningEffort.values, m['effort']),
      processingSpeed: value(AiProcessingSpeed.values, m['processingSpeed']),
      protocol: value(AiApiProtocol.values, m['protocol']),
      status: restoredStatus,
      interrupted: restoredStatus == AiResponseStatus.stopped &&
          (savedStatus != restoredStatus || m['interrupted'] == true),
      requestError: _readRequestError(m),
      processingSteps: [for (final s in m['steps'] as List) readStep(s as Map)],
      retries: [for (final r in m['retries'] as List) retry(r as Map)],
      attachments: [
        for (final a in m['attachments'] as List)
          if (a is Map && a['mediaFile'] is String && (a['mediaFile'] as String).isNotEmpty)
            AiImageAttachment(
              name: a['name'] as String,
              bytes: Uint8List(0),
              mimeType: a['mime'] as String,
              mediaFile: a['mediaFile'] as String,
            )
          else
            AiImageAttachment(
              name: a['name'] as String,
              bytes: base64Decode(a['bytes'] as String),
              mimeType: a['mime'] as String,
            ),
      ],
      processEvents: _events(m['events'] as List),
    );
  }
}
