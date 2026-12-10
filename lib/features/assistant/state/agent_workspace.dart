/*
 * @Description: 定义独立子智能体工作空间及模型会话信息。
 */
import '../domain/agent_link.dart';
import '../domain/models.dart';
import '../domain/permissions.dart';
import '../domain/reasoning.dart';
import 'provider.dart';

enum AiWorkspaceKind { primary, permanent }

/// A visible undirected task link; hierarchy links retain the child task ID.
class AiTaskConnection {
  const AiTaskConnection({
    required this.id,
    required this.fromId,
    required this.toId,
    required this.isHierarchy,
  });
  final String id;
  final String fromId;
  final String toId;
  final bool isHierarchy;
}

class AiAgentWorkspace {
  AiAgentWorkspace({
    required this.id,
    required this.title,
    required this.task,
    required this.assistant,
    required this.createdAt,
    this.parentId,
    this.firstAutoName = false,
    this.firstDialogueSeen = false,
    this.kind = AiWorkspaceKind.permanent,
  });
  final String id;
  String title;
  bool firstAutoName;
  bool firstDialogueSeen;
  final String task;
  String? parentId;
  AiWorkspaceKind kind;
  bool closed = false;
  AiResponseStatus? unreadTurnResult;
  String get model =>
      assistant.selectedModel ?? assistant.workspaceSavedModel ?? '';
  String get serviceId =>
      assistant.selectedService?.id ?? assistant.workspaceSavedServiceId ?? '';
  final DateTime createdAt;
  final AiAssistantProvider assistant;
  bool get busy => !closed && assistant.busy;
  bool get needsAttention =>
      !closed &&
      (assistant.pendingApproval != null || assistant.pendingUserInput != null);

  AiMessage? get latestProcessMessage {
    AiMessage? compaction;
    for (final message in assistant.messages.reversed) {
      if (compaction != null && message.role == 'user') break;
      if (message.status == null) continue;
      if (message.role == 'compaction') {
        compaction ??= message;
        if (assistant.compacting.value) return compaction;
      } else if (message.role == 'assistant') {
        if (compaction == null || assistant.isActiveReply(message.id)) {
          return message;
        }
        final replyEnd = message.finishedAt;
        final compactionEnd = compaction.finishedAt;
        if (replyEnd != null &&
            compactionEnd != null &&
            replyEnd.isAfter(compactionEnd)) {
          return message;
        }
        break;
      }
    }
    return compaction;
  }

  String get status => closed
      ? 'closed'
      : assistant.workspaceSelectionUnavailable
      ? 'unavailable'
      : assistant.stopRequested
      ? 'stopped'
      : needsAttention
      ? 'waiting'
      : busy
      ? 'running'
      : assistant.error != null
      ? 'failed'
      : assistant.messages.reversed
                .where((message) => message.role != 'compaction')
                .firstOrNull
                ?.status
                ?.name ==
            'stopped'
      ? 'stopped'
      : assistant.messages.isEmpty
      ? 'ready'
      : 'completed';
  String get result {
    final parts = <String>[];
    for (final message in assistant.messages.reversed) {
      if (message.role == 'user' && parts.isNotEmpty) break;
      if (message.role != 'assistant' ||
          (parts.isEmpty && message.content.isEmpty)) {
        continue;
      }
      if (parts.isEmpty && !message.continuesReply) return message.content;
      if (message.content.isNotEmpty) parts.add(message.content);
      if (!message.continuesReply) break;
    }
    return parts.reversed.join();
  }

  static const maximumResultCharacters = 16000;
  Map<String, Object?> toToolResult() {
    final reply = result;
    return {
      'agent_id': id,
      'url': agentLink(id),
      'kind': kind.name,
      'parent_id': parentId,
      'title': title,
      'status': status,
      'model': model,
      'reasoning_effort': assistant.reasoningEffort?.name,
      'processing_speed': assistant.processingSpeed.name,
      'service_id': serviceId,
      'service_name': assistant.selectedService?.name,
      'result': reply.length > maximumResultCharacters
          ? reply.substring(0, maximumResultCharacters)
          : reply,
      'result_truncated': reply.length > maximumResultCharacters,
    };
  }
}

/// Independent conversation and configuration snapshot, excluding credentials.
class AiTaskCardCopy {
  AiTaskCardCopy(
    AiAgentWorkspace source, {
    Iterable<String> connectedSourceIds = const [],
  }) : sourceId = source.id,
       title = source.title,
       firstAutoName = source.firstAutoName,
       firstDialogueSeen = source.firstDialogueSeen,
       kind = source.kind,
       task = source.task,
       parentId = source.parentId,
       serviceId = source.serviceId,
       model = source.model,
       modelSelectionUnavailable =
           source.assistant.workspaceSelectionUnavailable,
       permissions = source.assistant.permissions,
       effort = source.assistant.reasoningEffort,
       processingSpeed = source.assistant.processingSpeed,
       conversation = source.assistant.snapshotConversationFork(),
       connectedSourceIds = List.unmodifiable(connectedSourceIds);
  final AiWorkspaceKind kind;
  final String sourceId;
  final String title;
  final bool firstAutoName;
  final bool firstDialogueSeen;
  final String task;
  final String? parentId;
  final String serviceId;
  final String model;
  final bool modelSelectionUnavailable;
  final AiPermissions permissions;
  final AiReasoningEffort? effort;
  final AiProcessingSpeed processingSpeed;
  final AiConversationFork conversation;
  final List<String> connectedSourceIds;
}
