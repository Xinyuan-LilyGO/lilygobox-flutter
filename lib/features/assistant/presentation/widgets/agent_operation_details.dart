import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/provider.dart';
import '../../../../generated/l10n/app_localizations.dart';
import '../../domain/models.dart';
import '../../domain/reasoning.dart';
import 'agent_message_source.dart';
import 'chat_selection_text.dart';
import 'reasoning_effort_label.dart';

Widget operationDetailTitle(String title, AppTheme theme) => Padding(
  padding: const EdgeInsets.only(bottom: 4),
  child: ChatSelectionText(
    title,
    style: TextStyle(fontSize: 11, color: theme.textColorTertiary),
  ),
);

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

// 仅在展开期间解析工具结果，不展示其他智能体的历史、最终回答或内部投递标识。
class AgentOperationDetails extends StatefulWidget {
  const AgentOperationDetails({
    super.key,
    required this.action,
    required this.snapshot,
    required this.theme,
  });
  final AiProcessingStep action;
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
    for (final row in rows) {
      final id = row['agent_id'] ?? args['agent_id'];
      final title =
          row['title'] ??
          (deleted is Map ? deleted[id] : null) ??
          args['title'];
      if (lines.isNotEmpty) lines.add(const SizedBox(height: 8));
      final previous = row['previous_title'];
      lines.add(
        AgentIdentityLine(
          theme: widget.theme,
          id: id is String ? id : null,
          title: previous is String && title is String
              ? '$previous → $title'
              : title is String
              ? title
              : null,
          kind: row['kind'],
          link: row['status'] != 'deleted',
        ),
      );
      if (row['conflict'] == true) line(l.aiAgentDetailConflict);
      if (row['configured'] case final bool applied) {
        line(applied ? l.aiAgentDetailApplied : l.aiAgentDetailUnchanged);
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
        if (_status(l, row['status']) case final String status) {
          line(status);
        }
      }
    }
    if (batch is List && batch.isEmpty) {
      line('${l.aiWorkspaceListAction} · 0');
    }
    if (name == 'read_agent_history') {
      line(
        '${l.aiAgentDetailCursor} · ${args['message_index'] ?? 0} / ${args['character_offset'] ?? 0}',
      );
    }
    if (name == 'send_agent_message') {
      final mode = result['mode'] ?? args['mode'] ?? 'queue';
      if (mode == 'guide') line(l.aiSendPendingGuidance);
      if (mode == 'queue') line(l.aiGuideTurn);
      final delivery = switch (result) {
        {'cancelled': true} => l.aiCompactionCancelledStatus,
        {'duplicate': true} => l.aiAgentDetailDuplicate,
        {'delivered': false} => l.aiAgentDetailFailed,
        {'delivery_status': 'queued'} => l.aiAgentDetailQueued,
        {'delivered': true} ||
        {'delivery_status': 'accepted'} => l.aiAgentDetailDelivered,
        _ => action.succeeded ? null : l.aiAgentDetailFailed,
      };
      if (delivery != null) line(delivery);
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
            const SizedBox(height: 4),
            if (name != 'spawn_agent' && body.trim().isNotEmpty)
              operationDetailTitle(l.aiAgentMessageContent, widget.theme),
            ChatSelectionText(body, style: text),
          ],
        ],
      ),
    );
  }
}

String? _status(AppLocalizations l, Object? status) => switch (status) {
  'running' => l.aiWorkspaceRunning,
  'completed' => l.aiWorkspaceCompleted,
  'waiting' => l.aiAgentDetailWaiting,
  'failed' => l.aiWorkspaceFailed,
  'ready' => l.aiWorkspaceIdle,
  'stopped' => l.aiWorkspaceStopped,
  'closed' => l.aiTopologyClosed,
  'deleted' => l.aiAgentDetailDeleted,
  'unavailable' => l.aiAgentDetailUnavailable,
  _ => null,
};
