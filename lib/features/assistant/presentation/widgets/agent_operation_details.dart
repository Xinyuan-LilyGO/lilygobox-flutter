import 'dart:convert';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/provider.dart';
import '../../../../generated/l10n/app_localizations.dart';
import '../../domain/models.dart';
import '../../domain/reasoning.dart';
import 'agent_message_source.dart';
import 'ai_duration.dart';
import 'reasoning_effort_label.dart';
import 'tool_label.dart';

Widget operationDetailTitle(String title, AppTheme theme) => Padding(
  padding: const EdgeInsets.only(bottom: 4),
  child: Text(
    title,
    style: TextStyle(fontSize: 11, color: theme.textColorTertiary),
  ),
);

Widget agentDeliveryLine(
  AppLocalizations l,
  AppTheme theme,
  Object? mode, {
  IconData? icon,
  String? status,
}) {
  final label = [
    if (mode != 'queue' || status != l.aiAgentDetailQueued)
      ?agentMessageOperation(l, mode),
    ?status,
  ].join(' · ');
  if (label.isEmpty) return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      children: [
        Icon(
          icon ??
              switch (mode) {
                'guide' => Symbols.alt_route_rounded,
                'insert' => Symbols.quickreply_rounded,
                'edit' => Symbols.edit_rounded,
                'cancel' => Symbols.cancel_rounded,
                _ => Symbols.schedule_send_rounded,
              },
          size: 12,
          fill: 0,
          color: theme.textColorTertiary,
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              color: theme.textColorSecondary,
            ),
          ),
        ),
      ],
    ),
  );
}

const agentDetailTools = {
  'spawn_agent',
  'send_agent_message',
  'resume_agent',
  'rename_agent',
  'configure_agent',
  'configure_agents',
  'stop_agent',
  'stop_agents',
  'delete_agent',
  'delete_agents',
  'wait_agents',
  'list_agents',
  'read_agent_history',
  'open_agent',
};

// 发送结果已有目标角色；同一条记录只解析一次，不缓存目标的回复正文。
final _sendTargets = Expando<Map>();
Map _sendTarget(AiProcessingStep action) =>
    _sendTargets[action] ??= _decodeTarget(action);
Map _decodeTarget(AiProcessingStep action) {
  try {
    final result = jsonDecode(action.output);
    if (result is Map) {
      result.remove('result');
      return result;
    }
  } on FormatException {
    // 旧记录可能没有结构化结果。
  }
  return const {};
}

String? _messageOutcome(AppLocalizations l, Map result, Object? mode) {
  final zh = l.localeName.startsWith('zh');
  if (result['duplicate'] == true) return l.aiAgentDetailDuplicate;
  if (result['cancelled'] == true) return l.aiCompactionCancelledStatus;
  if (result['delivered'] == false) {
    return switch (mode) {
      'edit' ||
      'cancel' ||
      'insert' ||
      'guide' => zh ? '操作失败' : 'Operation failed',
      _ => l.aiAgentDetailFailed,
    };
  }
  return switch (result['delivery_status']) {
    'queued' => l.aiAgentDetailQueued,
    'inserted' => zh ? '已插入' : 'Inserted',
    'edited' => zh ? '已编辑' : 'Edited',
    'cancelled' => zh ? '已取消' : 'Cancelled',
    'guided' => zh ? '已引导' : 'Guided',
    _ => null,
  };
}

String agentSendResultLabel(AppLocalizations l, AiProcessingStep action) {
  final result = _sendTarget(action);
  final mode = result['mode'] ?? action.arguments['mode'];
  final outcome = _messageOutcome(l, result, mode);
  if (outcome != null) {
    if (result['duplicate'] == true || result['cancelled'] == true) {
      return outcome;
    }
    final zh = l.localeName.startsWith('zh');
    if (result['delivered'] != false) {
      switch (result['delivery_status']) {
        case 'queued':
          return zh ? '智能体消息已排队' : 'Agent message queued';
        case 'inserted':
          return zh ? '已插入智能体任务' : 'Agent task inserted';
        case 'edited':
          return zh ? '已编辑排队消息' : 'Queued message edited';
        case 'cancelled':
          return zh ? '已取消排队消息' : 'Queued message cancelled';
        case 'guided':
          return zh ? '已引导智能体任务' : 'Agent task guided';
      }
    }
    final operation = agentMessageOperation(l, mode ?? 'queue');
    return operation == null ? outcome : '$operation · $outcome';
  }
  if (mode == 'cancel' || mode == 'edit' || mode == 'insert') {
    return agentMessageOperation(l, mode)!;
  }
  return switch (result['kind']) {
    'primary' => l.aiAgentSendMain,
    'permanent' => l.aiAgentSendChild,
    _ => l.aiAgentSent,
  };
}

// 其他工具仅在展开期间解析，不展示目标的回复正文。

class AgentOperationDetails extends StatefulWidget {
  const AgentOperationDetails({
    super.key,
    required this.action,
    required this.resultTime,
    required this.snapshot,
    required this.theme,
  });
  final AiProcessingStep action;
  // 本轮收到操作结果的时间点，不是目标智能体自身的耗时。
  final String resultTime;
  final Map<String, Object?>? snapshot;
  final AppTheme theme;

  @override
  State<AgentOperationDetails> createState() => _AgentOperationDetailsState();
}

class _AgentOperationDetailsState extends State<AgentOperationDetails> {
  late Map result = _decode();

  Map _decode() {
    final action = widget.action;
    if (action.succeeded && action.output.isNotEmpty) {
      if (action.name == 'send_agent_message') return _sendTarget(action);
      try {
        final data = jsonDecode(action.output);
        if (data is Map) return data;
      } on FormatException {
        // 旧记录没有结构化结果时，仍展示原始任务或消息。
      }
    }
    return const {};
  }

  @override
  void didUpdateWidget(AgentOperationDetails oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.action != widget.action) result = _decode();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final action = widget.action;
    final args = action.arguments;
    final name = action.name;
    final batch = result['agents'] ?? result['results'];
    final rows = batch is List
        ? batch.whereType<Map>()
        : args['agent_ids'] is List
        ? [
            for (final id in args['agent_ids'] as List) {'agent_id': id},
          ]
        : [result];
    final deleted = widget.snapshot?['deleted_titles'];
    final lines = <Widget>[];
    final text = TextStyle(
      fontSize: 12,
      height: 1.5,
      color: widget.theme.textColorSecondary,
    );
    void line(String value) => lines.add(Text(value, style: text));
    void resultLine(Widget child) {
      lines.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: child),
            const SizedBox(width: 10),
            Text(
              widget.resultTime,
              style: TextStyle(
                color: widget.theme.textColorTertiary,
                fontFeatures: aiTimeFigures,
                fontSize: 11,
                height: 1.5,
              ),
            ),
          ],
        ),
      );
    }

    if (batch is List && batch.length != 1) {
      line(l.aiReturnedAgents(batch.length));
    }
    for (final row in rows) {
      final id = row['agent_id'] ?? args['agent_id'];
      final title =
          row['title'] ??
          (deleted is Map ? deleted[id] : null) ??
          args['title'];
      if (lines.isNotEmpty) lines.add(const SizedBox(height: 8));
      final previous = row['previous_title'];
      final identity = AgentIdentityLine(
        theme: widget.theme,
        id: id is String ? id : null,
        title: previous is String && title is String
            ? '$previous → $title'
            : title is String
            ? title
            : null,
        kind: row['kind'],
        link: row['status'] != 'deleted',
      );
      lines.add(identity);
      if (row['conflict'] == true) {
        resultLine(Text(l.aiAgentDetailConflict, style: text));
      }
      if (row['configured'] case final bool applied) {
        resultLine(
          Text(
            applied ? l.aiAgentDetailApplied : l.aiAgentDetailUnchanged,
            style: text,
          ),
        );
      }
      if (name == 'spawn_agent' ||
          name == 'configure_agent' ||
          name == 'configure_agents') {
        if (row['model'] case final String model) {
          line('${l.aiTopologyModel} · $model');
        }
        final effort = AiReasoningEffort.values
            .where((e) => e.name == row['reasoning_effort'])
            .firstOrNull;
        if (effort != null) {
          line(l.aiResponseReasoningEffort(reasoningEffortLabel(l, effort)));
        }
        final speed = switch (row['processing_speed']) {
          'standard' => l.aiProcessingSpeedStandard,
          'fast' => l.aiProcessingSpeedFast,
          'ultrafast' => l.aiProcessingSpeedUltra,
          _ => null,
        };
        if (speed != null) line('${l.aiProcessingSpeed} · $speed');
      }
      if (name != 'send_agent_message' && name != 'resume_agent') {
        if (_status(l, row['status']) case final status?) {
          resultLine(
            Row(
              children: [
                Icon(
                  status.$1,
                  size: 12,
                  fill: 0,
                  color: widget.theme.textColorTertiary,
                ),
                const SizedBox(width: 8),
                Flexible(child: Text(status.$2, style: text)),
              ],
            ),
          );
        }
      }
    }
    if (name == 'read_agent_history') {
      if (result['messages'] case final List messages) {
        final more = result['next_cursor'] != null;
        line(
          '${l.aiReturnedMessages(messages.length)}${more ? ' · ${l.aiMoreAvailable}' : ''}',
        );
      }
      line(
        '${l.aiAgentDetailCursor} · ${args['message_index'] ?? 0} / ${args['character_offset'] ?? 0}',
      );
    }
    if (name == 'send_agent_message') {
      final mode = result['mode'] ?? args['mode'] ?? 'queue';
      final messageId = result['message_id'] ?? args['message_id'];
      if (messageId is String && messageId.isNotEmpty) {
        final label = l.localeName.startsWith('zh') ? '消息 ID' : 'Message ID';
        line('$label · $messageId');
      }
      final failed = !action.succeeded || result['delivered'] == false;
      final status =
          _messageOutcome(
            l,
            action.succeeded ? result : const {'delivered': false},
            mode,
          ) ??
          (result['delivered'] == true ||
                  result['delivery_status'] == 'accepted'
              ? l.aiAgentDetailDelivered
              : null);
      final icon = switch (result) {
        {'cancelled': true} => Symbols.cancel_rounded,
        {'duplicate': true} => Symbols.content_copy_rounded,
        _ when failed => Symbols.error_rounded,
        {'delivery_status': 'queued'} => Symbols.schedule_rounded,
        {'delivery_status': 'cancelled'} => Symbols.cancel_rounded,
        _ when status != null => Symbols.check_circle_rounded,
        _ => null,
      };
      final delivery = agentDeliveryLine(
        l,
        widget.theme,
        mode,
        icon: icon,
        status: status,
      );
      if (status == null) {
        lines.add(delivery);
      } else {
        resultLine(delivery);
      }
    }
    final body = switch (name) {
      'spawn_agent' => args['task'],
      'resume_agent' || 'send_agent_message' => args['message'],
      _ => null,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...lines,
          if (body is String) ...[
            if (name != 'send_agent_message') const SizedBox(height: 4),
            if (name != 'spawn_agent' && body.trim().isNotEmpty)
              operationDetailTitle(l.aiAgentMessageContent, widget.theme),
            Text(body, style: text),
          ],
        ],
      ),
    );
  }
}

(IconData, String)? _status(AppLocalizations l, Object? status) =>
    switch (status) {
      'running' => (Symbols.progress_activity_rounded, l.aiWorkspaceRunning),
      'completed' => (Symbols.check_circle_rounded, l.aiWorkspaceCompleted),
      'waiting' => (Symbols.hourglass_top_rounded, l.aiAgentDetailWaiting),
      'failed' => (Symbols.error_rounded, l.aiWorkspaceFailed),
      'ready' => (Symbols.schedule_rounded, l.aiWorkspaceIdle),
      'stopped' => (Symbols.stop_circle_rounded, l.aiWorkspaceStopped),
      'closed' => (Symbols.cancel_rounded, l.aiTopologyClosed),
      'deleted' => (Symbols.delete_rounded, l.aiAgentDetailDeleted),
      'unavailable' => (Symbols.block_rounded, l.aiAgentDetailUnavailable),
      _ => null,
    };
