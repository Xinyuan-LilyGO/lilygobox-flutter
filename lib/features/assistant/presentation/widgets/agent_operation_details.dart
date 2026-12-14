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
import 'chat_selection_text.dart';
import 'reasoning_effort_label.dart';

Widget operationDetailTitle(String title, AppTheme theme) => Padding(
  padding: const EdgeInsets.only(bottom: 4),
  child: ChatSelectionText(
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
    if (mode == 'guide') l.aiSendPendingGuidance,
    if (mode == 'queue' && status != l.aiAgentDetailQueued) l.aiGuideTurn,
    ?status,
  ].join(' · ');
  if (label.isEmpty) return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      children: [
        Icon(
          icon ??
              (mode == 'guide'
                  ? Symbols.alt_route_rounded
                  : Symbols.schedule_send_rounded),
          size: 12,
          fill: 0,
          color: theme.textColorTertiary,
        ),
        const SizedBox(width: 8),
        Flexible(
          child: ChatSelectionText(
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

String agentSendResultLabel(AppLocalizations l, AiProcessingStep action) =>
    switch (_sendTarget(action)) {
      {'cancelled': true} => l.aiCompactionCancelledStatus,
      {'duplicate': true} => l.aiAgentDetailDuplicate,
      {'delivered': false} => l.aiAgentDetailFailed,
      {'kind': 'primary'} => l.aiAgentSendMain,
      {'kind': 'permanent'} => l.aiAgentSendChild,
      _ => l.aiAgentSent,
    };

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
    void line(String value) => lines.add(ChatSelectionText(value, style: text));
    void resultLine(Widget child) {
      lines.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: child),
            const SizedBox(width: 10),
            ChatSelectionText(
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
        resultLine(ChatSelectionText(l.aiAgentDetailConflict, style: text));
      }
      if (row['configured'] case final bool applied) {
        resultLine(
          ChatSelectionText(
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
                Flexible(child: ChatSelectionText(status.$2, style: text)),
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
      final (icon, status) = switch (result) {
        {'cancelled': true} => (
          Symbols.cancel_rounded,
          l.aiCompactionCancelledStatus,
        ),
        {'duplicate': true} => (
          Symbols.content_copy_rounded,
          l.aiAgentDetailDuplicate,
        ),
        {'delivered': false} => (Symbols.error_rounded, l.aiAgentDetailFailed),
        {'delivery_status': 'queued'} => (
          Symbols.schedule_rounded,
          l.aiAgentDetailQueued,
        ),
        {'delivered': true} || {'delivery_status': 'accepted'} => (
          Symbols.check_circle_rounded,
          l.aiAgentDetailDelivered,
        ),
        _ when !action.succeeded => (
          Symbols.error_rounded,
          l.aiAgentDetailFailed,
        ),
        _ => (null, null),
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
            ChatSelectionText(body, style: text),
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
