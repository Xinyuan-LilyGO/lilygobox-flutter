part of 'provider.dart';

/// 下级汇报不参与用户排队、引导或授权。只有模型成功处理后才从收件箱确认移除。
class _AgentReportInbox {
  final _unread = <String, AiMessage>{};
  final _claimed = <String>{};
  final _consumed = <String>{};
  final _cancelled = <String>{};
  final _waitCalls = <String, String>{};

  bool get hasHistory => _consumed.isNotEmpty;
  bool get isNotEmpty => _unread.isNotEmpty;
  bool has(String id) =>
      _unread.containsKey(id) ||
      _consumed.contains(id) ||
      _cancelled.contains(id);
  Iterable<AiMessage> get pending =>
      _unread.values.where((m) => !_claimed.contains(m.id));

  bool add(AiMessage report) {
    if (has(report.id)) return false;
    _unread[report.id] = report;
    return true;
  }

  List<AiMessage> takeForWait(Set<String> sources) {
    final selected = pending
        .where((m) => sources.contains(m.toolArguments?['source_agent_id']))
        .toList();
    _claimed.addAll(selected.map((m) => m.id));
    return selected;
  }

  // 工具结果已经带有正文时，下一次请求不应再追加同一条汇报。
  void recordWait(String callId, Object? reports) {
    if (reports is! List) return;
    for (final item in reports.whereType<Map>()) {
      final id = item['message_id'];
      if (id is String && _claimed.contains(id)) _waitCalls[id] = callId;
    }
  }

  _ReportBatch? begin(List<Map<String, Object?>> context) {
    if (_unread.isEmpty) return null;
    final batch = _unread.values.toList(growable: false);
    _claimed.addAll(_unread.keys);
    final reports = batch.map(_encode).toList(growable: false);
    final extra = reports.where((report) {
      final id = report['message_id'] as String;
      final call = _waitCalls[id];
      if (call == null) return true;
      // 压缩可能已移除原工具结果，此时仍需携带未确认的原文。
      return !context.any(
        (entry) =>
            entry['role'] == 'tool' &&
            entry['tool_call_id'] == call &&
            entry['content'].toString().contains(jsonEncode(id)),
      );
    }).toList();
    return _ReportBatch(
      batch,
      reports,
      extra.isEmpty
          ? null
          : {
              'role': 'user',
              'content': jsonEncode({
                'type': 'agent_reports',
                'reports': extra,
              }),
            },
    );
  }

  static Map<String, Object?> _encode(AiMessage message) => {
    ...?message.toolArguments,
    'message_id': message.id,
    'created_at': message.createdAt?.toIso8601String(),
    'message': message.content,
  };

  void acknowledge(_ReportBatch batch) {
    for (final message in batch.messages) {
      _unread.remove(message.id);
      _claimed.remove(message.id);
      _waitCalls.remove(message.id);
      _consumed.add(message.id);
    }
  }

  void release() => _claimed.clear();

  void cancel(String id) {
    if (_claimed.contains(id) || _unread.remove(id) == null) return;
    _waitCalls.remove(id);
    _cancelled.add(id);
  }

  void clear() {
    _unread.clear();
    _claimed.clear();
    _waitCalls.clear();
    _consumed.clear();
    _cancelled.clear();
  }

  // 在途批次也落盘；重启后按未确认处理，不恢复旧连接或主动发起请求。
  Map<String, Object?> snapshot() => {
    if (_unread.isNotEmpty)
      'pending': _unread.values.map(ConversationCodec.message).toList(),
    if (_waitCalls.isNotEmpty) 'waitCalls': Map.of(_waitCalls),
    if (_consumed.isNotEmpty) 'consumed': _consumed.toList(),
    if (_cancelled.isNotEmpty) 'cancelled': _cancelled.toList(),
  };

  void restore(Object? data) {
    if (data is! Map) return;
    for (final raw in (data['pending'] as List? ?? const [])) {
      final message = ConversationCodec.read(raw as Map);
      if (message.toolName != 'agent_message' ||
          message.toolArguments?['source_agent_id'] is! String ||
          message.id.isEmpty) {
        throw const FormatException('Invalid agent report');
      }
      add(message);
    }
    _consumed.addAll((data['consumed'] as List? ?? const []).cast<String>());
    _cancelled.addAll((data['cancelled'] as List? ?? const []).cast<String>());
    if (data['waitCalls'] case final Map calls) {
      _waitCalls.addAll(Map<String, String>.from(calls));
    }
  }
}

class _ReportBatch {
  const _ReportBatch(this.messages, this.reports, this.input);
  final List<AiMessage> messages;
  final List<Map<String, Object?>> reports;
  final Map<String, Object?>? input;
}
