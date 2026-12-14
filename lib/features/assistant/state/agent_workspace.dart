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

/// 布局只依赖节点身份和归属，不要求已成功加载对话。
abstract interface class AiCanvasNode {
  String get id;
  String? get parentId;
  AiWorkspaceKind get kind;
}

/// 故障卡仅用于画布选取、移动和回收，不持有可运行的助手。
class AiUnavailableAgent implements AiCanvasNode {
  const AiUnavailableAgent({
    required this.id,
    required this.title,
    required this.parentId,
    required this.kind,
    required this.waitingForParent,
    required this.retrying,
    required this.retryFailed,
  });

  @override
  final String id;
  final String title;
  @override
  final String? parentId;
  @override
  final AiWorkspaceKind kind;
  final bool waitingForParent;
  final bool retrying;
  final bool retryFailed;
}

class AiAgentWorkspace implements AiCanvasNode {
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
    this.conversationLoaded = true,
    this.lazyLastProcessMessage,
  });
  @override
  final String id;
  String title;
  bool firstAutoName;
  bool firstDialogueSeen;
  final String task;
  @override
  String? parentId;
  @override
  AiWorkspaceKind kind;
  bool closed = false;
  bool conversationLoaded;
  AiMessage? lazyLastProcessMessage;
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
    if (!conversationLoaded) return lazyLastProcessMessage;
    final active = assistant.currentFlowReply;
    if (busy && active != null && !assistant.compacting.value) return active;
    AiMessage? compaction;
    for (final message in assistant.messages.reversed) {
      if (compaction != null && message.role == 'user') break;
      if (message.status == null) continue;
      if (message.role == 'compaction') {
        compaction ??= message;
        if (assistant.compacting.value) return compaction;
      } else if (message.role == 'assistant') {
        if (compaction == null && active?.finishedAt != null &&
            message.finishedAt != null && active!.finishedAt!.isAfter(message.finishedAt!)) {
          return active;
        }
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
      : (assistant.currentFlowReply ?? assistant.messages.reversed
                .where((message) => message.role != 'compaction')
                .firstOrNull)?.status == AiResponseStatus.stopped
      ? 'stopped'
      : assistant.messages.isEmpty
      ? 'ready'
      : 'completed';
  String get result {
    final current = assistant.currentFlowReply;
    if (current != null && current.content.isNotEmpty && !current.continuesReply) {
      return current.content;
    }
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
