import 'dart:convert';

import 'package:flutter/rendering.dart' show Selectable, SelectionRegistrar;
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/provider.dart';
import '../../../../core/widgets/interaction_decoration.dart';
import '../../../../core/widgets/menu_item_surface.dart';
import '../../../../generated/l10n/app_localizations.dart';
import '../../domain/chat_history_search.dart';
import '../../domain/models.dart';
import 'agent_message_source.dart';
import 'agent_operation_details.dart';
import 'ai_duration.dart';
import 'code_block.dart';
import 'command_display.dart';
import 'command_policy_text.dart';
import 'error_text.dart';
import 'process_terminal.dart';
import 'reasoning_effort_label.dart';
import 'tool_label.dart';

String? aiResponseStatusLabel(
  BuildContext context,
  AiResponseStatus? status, {
  String? toolName,
  Map<String, Object?>? toolArguments,
}) {
  final l10n = context.l10n;
  return switch (status) {
    AiResponseStatus.connecting => l10n.aiConnecting,
    AiResponseStatus.awaitingReply => l10n.aiAwaitingReply,
    AiResponseStatus.thinking => l10n.aiAssistantThinking,
    AiResponseStatus.streaming => l10n.aiStreaming,
    AiResponseStatus.preparingTools => l10n.aiPreparingTools,
    AiResponseStatus.executingTools => toolLabel(
      l10n,
      toolName,
      toolArguments: toolArguments,
    ),
    AiResponseStatus.accessingWeb => l10n.aiAccessingWeb,
    AiResponseStatus.awaitingApproval => l10n.aiAwaitingApproval,
    AiResponseStatus.manualApprovalGranted => l10n.aiManualApprovalGranted,
    AiResponseStatus.manualApprovalDenied => l10n.aiManualApprovalDenied,
    AiResponseStatus.manualApprovalCancelled => l10n.aiManualApprovalCancelled,
    AiResponseStatus.manualApprovalTimedOut => l10n.aiManualApprovalTimedOut,
    AiResponseStatus.customApprovalGranted => l10n.aiCustomApprovalGranted,
    AiResponseStatus.customApprovalNotGranted =>
      l10n.aiCustomApprovalNotGranted,
    AiResponseStatus.reviewingPermission => l10n.aiPermissionReviewing,
    AiResponseStatus.permissionReviewApproved =>
      l10n.aiPermissionReviewApproved,
    AiResponseStatus.permissionReviewDenied => l10n.aiPermissionReviewDenied,
    AiResponseStatus.permissionReviewFailed => l10n.aiPermissionReviewFailed,
    AiResponseStatus.permissionReviewSkipped => l10n.aiPermissionReviewSkipped,
    AiResponseStatus.permissionReviewCancelled =>
      l10n.aiPermissionReviewCancelled,
    AiResponseStatus.awaitingUserInput => l10n.aiAwaitingUserInput,
    AiResponseStatus.retrying => l10n.aiRetryingRequest,
    AiResponseStatus.failed => l10n.aiResponseFailed,
    AiResponseStatus.stopped => l10n.aiResponseStopped,
    AiResponseStatus.completed || null => null,
  };
}

/// 时间线条目、回复标题与任务卡片共用的展示逻辑。
({String label, IconData icon, double fill}) aiProcessEventSummary(
  BuildContext context,
  AiProcessEvent event, {
  bool isThinking = false,
  bool includeTarget = true,
  bool inlineCompaction = true,
}) {
  final l10n = context.l10n;
  final action = event.action;
  final toolName = action?.name ?? event.toolName;
  final retry = event.retry;
  final isWeb =
      action?.name == 'read_webpage' ||
      action?.name == 'web_search' ||
      event.status == AiResponseStatus.accessingWeb;
  final failed = _processEventFailed(event);
  final label = switch (event.type) {
    AiProcessEventType.status
        when inlineCompaction &&
            toolName == 'compact_context' &&
            event.toolArguments?['trigger'] != null =>
      '${event.toolArguments?['trigger'] == 'auto' ? l10n.aiAutoCompaction : l10n.aiManualCompaction} · '
          '${aiResponseStatusLabel(context, event.status) ?? l10n.aiProcessCompleted}',
    AiProcessEventType.status =>
      aiResponseStatusLabel(
            context,
            event.status,
            toolName: toolName,
            toolArguments: event.toolArguments,
          ) ??
          l10n.aiProcessCompleted,
    AiProcessEventType.reasoning =>
      isThinking ? l10n.aiAssistantThinking : l10n.aiProcessReasoning,
    AiProcessEventType.action when toolName == 'agent_message' =>
      switch (event.toolArguments?['source_agent_kind']) {
        'primary' => l10n.aiAgentReceivedMain,
        'permanent' => l10n.aiAgentReceivedChild,
        _ => l10n.aiAgentReceivedOther,
      },
    AiProcessEventType.action when toolName == 'agent_reports' =>
      l10n.aiAgentReports(_agentReports(event).length),
    AiProcessEventType.action => _operationResultLabel(
      context,
      event,
      inlineCompaction: inlineCompaction,
    ),
    AiProcessEventType.retry => _retryLabel(l10n, retry!),
  };
  final batchIndex = event.toolArguments?['batchIndex'];
  final batchTotal = event.toolArguments?['batchTotal'];
  final batchLabel = batchIndex is int && batchTotal is int && batchTotal > 1
      ? (event.toolArguments?['batchTotalEstimated'] == true)
            ? l10n.aiCompactionBatchEstimated(batchIndex, batchTotal)
            : l10n.aiCompactionBatch(batchIndex, batchTotal)
      : batchIndex is int && batchIndex > 1 && batchTotal == null
      ? l10n.aiCompactionBatchCurrent(batchIndex)
      : null;
  final displayLabel =
      batchLabel == null ||
          event.type != AiProcessEventType.status ||
          event.status != AiResponseStatus.streaming
      ? label
      : '$label · $batchLabel';
  final modelNote = event.type == AiProcessEventType.reasoning;
  final statusIcon = switch (event.status) {
    AiResponseStatus.connecting => Symbols.cloud_sync_rounded,
    AiResponseStatus.awaitingReply => Symbols.hourglass_top_rounded,
    AiResponseStatus.thinking => Symbols.neurology_rounded,
    AiResponseStatus.streaming => Symbols.edit_note_rounded,
    AiResponseStatus.preparingTools => Symbols.pending_actions_rounded,
    AiResponseStatus.executingTools => Symbols.play_circle_rounded,
    AiResponseStatus.accessingWeb => Symbols.language_rounded,
    AiResponseStatus.awaitingApproval ||
    AiResponseStatus.reviewingPermission => Symbols.safety_check_rounded,
    AiResponseStatus.permissionReviewApproved ||
    AiResponseStatus.manualApprovalGranted ||
    AiResponseStatus.customApprovalGranted => Symbols.check_circle_rounded,
    AiResponseStatus.permissionReviewDenied ||
    AiResponseStatus.manualApprovalDenied => Symbols.block_rounded,
    AiResponseStatus.permissionReviewFailed => Symbols.error_outline_rounded,
    AiResponseStatus.permissionReviewSkipped ||
    AiResponseStatus.customApprovalNotGranted =>
      Symbols.remove_circle_outline_rounded,
    AiResponseStatus.permissionReviewCancelled ||
    AiResponseStatus.manualApprovalCancelled => Symbols.stop_circle_rounded,
    AiResponseStatus.manualApprovalTimedOut => Symbols.timer_off_rounded,
    AiResponseStatus.awaitingUserInput => Symbols.help_rounded,
    AiResponseStatus.retrying => Symbols.refresh_rounded,
    AiResponseStatus.completed => Symbols.check_circle_rounded,
    AiResponseStatus.failed => Symbols.error_outline_rounded,
    AiResponseStatus.stopped => Symbols.stop_circle_rounded,
    null => Symbols.circle_rounded,
  };

  final args =
      action?.arguments ?? event.toolArguments ?? const <String, Object?>{};
  final target =
      args['path'] ??
      args['url'] ??
      args['query'] ??
      args['executable'] ??
      args['process_id'];
  final title =
      includeTarget &&
          event.type == AiProcessEventType.status &&
          target is String
      ? '$displayLabel · ${_shortOperationTarget(target, web: toolName == 'read_webpage')}'
      : displayLabel;
  return (
    label: title,
    icon: failed
        ? Symbols.error_outline_rounded
        : switch (event.status) {
            AiResponseStatus.awaitingUserInput ||
            AiResponseStatus.awaitingApproval ||
            AiResponseStatus.manualApprovalGranted ||
            AiResponseStatus.manualApprovalDenied ||
            AiResponseStatus.manualApprovalCancelled ||
            AiResponseStatus.manualApprovalTimedOut ||
            AiResponseStatus.customApprovalGranted ||
            AiResponseStatus.customApprovalNotGranted ||
            AiResponseStatus.reviewingPermission ||
            AiResponseStatus.permissionReviewApproved ||
            AiResponseStatus.permissionReviewDenied ||
            AiResponseStatus.permissionReviewSkipped ||
            AiResponseStatus.permissionReviewCancelled ||
            AiResponseStatus.preparingTools => true,
            _ => false,
          }
        ? statusIcon
        : event.type == AiProcessEventType.retry
        ? Symbols.refresh_rounded
        : isWeb
        ? Symbols.language_rounded
        : !inlineCompaction &&
              toolName == 'compact_context' &&
              event.type == AiProcessEventType.status
        ? statusIcon
        : toolName != null
        ? _toolIcon(toolName)
        : modelNote
        ? Symbols.neurology_rounded
        : statusIcon,
    fill: 0,
  );
}

String _retryLabel(
  AppLocalizations l10n,
  AiRequestRetry retry, {
  int seconds = 0,
}) {
  final total = retry.total;
  // 旧记录可能只保存了当次序号，不能用当前策略的上限补写历史。
  final status = total == null || total < retry.attempt
      ? l10n.aiRequestRetryRecord(retry.attempt)
      : seconds > 0
      ? l10n.aiRetryCountdown(seconds, retry.attempt, total)
      : l10n.aiRetryAttempt(retry.attempt, total);
  return l10n.aiRetryWithReason(status, aiRetryReason(l10n, retry.error));
}

bool aiMessageShowsModelRetry(AiMessage message) {
  if (message.finishedAt != null) return false;
  if (message.status == AiResponseStatus.retrying) return true;
  final event = message.processEvents.lastOrNull;
  return event != null &&
      message.status == event.status &&
      _isRetryHeader(event);
}

bool _isRetryHeader(AiProcessEvent event) {
  final attempt = event.toolArguments?['headerRetryAttempt'];
  return (event.status == AiResponseStatus.connecting ||
          event.status == AiResponseStatus.awaitingReply) &&
      attempt is int &&
      attempt > 0;
}

// 只有当前消息标题和任务卡显示动态时间，时间线始终按事件发生时的记录展示。
String? _activeRetryLabel(
  AppLocalizations l10n,
  AiMessage message,
  AiProcessEvent event,
) {
  final startUs = event.toolArguments?['retryStartUs'];
  final start = startUs is int
      ? Duration(microseconds: startUs)
      : event.elapsed;
  final delta = (message.elapsed ?? start) - start;
  final elapsed = delta.isNegative ? Duration.zero : delta;
  if (event.retry case final retry?) {
    return _retryLabel(l10n, retry, seconds: retry.remainingSeconds(elapsed));
  }
  final wait = event.toolArguments?['headerWaitSeconds'];
  final attempt = event.toolArguments?['headerRetryAttempt'];
  final total = event.toolArguments?['headerRetryTotal'];
  if (wait is! int || wait <= 0 || attempt is! int || total is! int) {
    return null;
  }
  // The transport owns timeout/retry decisions. Don't keep displaying a
  // zero countdown or the previous error while awaiting its next callback.
  final remaining = wait - elapsed.inSeconds;
  if (remaining <= 0) return l10n.aiAwaitingReply;
  if (attempt <= 0) return null;
  return l10n.aiWaitingForModelHeaders(
    remaining,
    attempt,
    total,
  );
}

({String label, IconData icon, double fill, bool highlight})?
aiMessageProcessSummary(BuildContext context, AiMessage message) {
  final terminal =
      message.status == AiResponseStatus.completed ||
      message.status == AiResponseStatus.failed ||
      message.status == AiResponseStatus.stopped;
  final latest = message.processEvents.lastOrNull;
  final event = terminal || latest == null
      ? (message.status == null
            ? null
            : AiProcessEvent(
                type: AiProcessEventType.status,
                elapsed: message.elapsed ?? Duration.zero,
                status: message.status,
              ))
      : latest;
  if (event == null) return null;
  final summary = aiProcessEventSummary(
    context,
    event,
    isThinking: message.status == AiResponseStatus.thinking,
  );
  final l10n = context.l10n;
  final retrying = aiMessageShowsModelRetry(message);
  final label = message.interrupted
      ? l10n.aiTopologyRunInterrupted
      : retrying
      ? _activeRetryLabel(l10n, message, event) ?? summary.label
      : summary.label;
  final highlight = _processEventFailed(event) || retrying;
  if (message.role != 'compaction') {
    return (
      label: label,
      icon: summary.icon,
      fill: summary.fill,
      highlight: highlight,
    );
  }
  final trigger = message.toolArguments?['trigger'] == 'auto'
      ? l10n.aiAutoCompaction
      : l10n.aiManualCompaction;
  final state =
      switch (message.processingSteps.lastOrNull?.arguments['outcome']) {
        'unchanged' => l10n.aiCompactionUnchanged,
        'cancelled' => l10n.aiCompactionCancelledStatus,
        'failed' => l10n.aiCompactionFailed,
        _ => label,
      };
  return (
    label:
        message.toolArguments?['trigger'] == 'auto' &&
            message.status == AiResponseStatus.completed &&
            message.processingSteps.lastOrNull?.arguments['outcome'] ==
                'compacted'
        ? l10n.aiAutoCompactionCompleted
        : '$trigger · $state',
    icon: summary.icon,
    fill: summary.fill,
    highlight: highlight,
  );
}

/// 收起时只禁用交互和刷新，直到动画结束才卸载详情，保留终端快照、输出和滚动位置。
class ProcessDetailsInteraction extends StatelessWidget {
  const ProcessDetailsInteraction({
    super.key,
    required this.enabled,
    required this.child,
  });

  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final registrar = SelectionContainer.maybeOf(context);
    return IgnorePointer(
      ignoring: !enabled,
      child: ExcludeFocus(
        excluding: !enabled,
        child: ExcludeSemantics(
          excluding: !enabled,
          child: TickerMode(
            enabled: enabled,
            child: registrar == null
                ? child
                : SelectionRegistrarScope(
                    registrar: enabled ? registrar : const _InactiveRegistrar(),
                    child: child,
                  ),
          ),
        ),
      ),
    );
  }
}

// 淡出内容不参与外层全选。切换注册器而非临时插入 SelectionContainer，保持子树结构不变。
class _InactiveRegistrar implements SelectionRegistrar {
  const _InactiveRegistrar();

  @override
  void add(Selectable selectable) {}

  @override
  void remove(Selectable selectable) {}
}

/// 用时中的单条记录：简短阶段直接展示，思考和操作详情按需展开。
class AiProcessEventView extends StatefulWidget {
  const AiProcessEventView({
    super.key,
    required this.event,
    required this.theme,
    this.processSnapshot,
    this.onStopProcess,
    this.isThinking = false,
    this.liveElapsed,
    this.reasoningEnd,
    this.operationEvents = const [],
    this.detailsEnabled = true,
    this.inlineCompaction = true,
    this.interrupted = false,
  }) : input = null,
       standalone = false;

  AiProcessEventView.incoming(
    AiMessage message,
    this.theme, {
    this.standalone = false,
  }) : input = message,
       processSnapshot = null,
       onStopProcess = null,
       isThinking = false,
       liveElapsed = null,
       reasoningEnd = null,
       operationEvents = const [],
       detailsEnabled = true,
       inlineCompaction = true,
       interrupted = false,
       event = AiProcessEvent(
         type: AiProcessEventType.action,
         elapsed: Duration.zero,
         toolName: 'agent_message',
         toolArguments: message.toolArguments,
       ),
       super(key: ValueKey('agent-incoming-${message.id}'));

  final ProcessSnapshotReader? processSnapshot;
  final ProcessStopper? onStopProcess;
  final AiMessage? input;
  final bool standalone;

  final AiProcessEvent event;
  final AppTheme theme;
  final bool isThinking;
  final Duration? liveElapsed;
  final Duration? reasoningEnd;
  final List<AiProcessEvent> operationEvents;
  final bool detailsEnabled;
  final bool inlineCompaction;
  final bool interrupted;

  @override
  State<AiProcessEventView> createState() => _AiProcessEventViewState();
}

class _AiProcessEventViewState extends State<AiProcessEventView>
    with SingleTickerProviderStateMixin {
  final _expandedNotifier = ValueNotifier<bool>(false);
  AnimationController? _expandController;
  Animation<double>? _expandAnimation;
  late final InlineSpan _arrowSpan = WidgetSpan(
    alignment: PlaceholderAlignment.middle,
    child: Padding(
      padding: const EdgeInsetsDirectional.only(start: 4),
      child: ValueListenableBuilder<bool>(
        valueListenable: _expandedNotifier,
        builder: (context, expanded, child) => AnimatedRotation(
          turns: expanded ? .25 : 0,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 150),
          child: child,
        ),
        child: Builder(
          builder: (context) => Icon(
            Symbols.chevron_right_rounded,
            size: 16,
            color: IconTheme.of(context).color,
          ),
        ),
      ),
    ),
  );
  bool _expanded = false;
  bool _hovered = false;
  bool _focused = false;

  @override
  void dispose() {
    _expandController?.dispose();
    _expandedNotifier.dispose();
    super.dispose();
  }

  void _ensureExpandController(Duration duration) {
    if (_expandController != null) {
      _expandController!.duration = duration;
      return;
    }
    final controller = AnimationController(
      vsync: this,
      duration: duration,
      value: 0,
    );
    controller.addStatusListener((status) {
      if (status == AnimationStatus.dismissed && mounted && !_expanded) {
        setState(() {});
      }
    });
    _expandController = controller;
    _expandAnimation = CurvedAnimation(
      parent: controller,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    );
  }

  void _toggle() {
    final selection = context.findAncestorStateOfType<SelectionAreaState>();
    selection?.selectableRegion.clearSelection();
    selection?.selectableRegion.hideToolbar();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 200);
    setState(() {
      _expanded = !_expanded;
      _expandedNotifier.value = _expanded;
      _ensureExpandController(duration);
      if (_expanded) {
        if (disableAnimations) {
          _expandController!.value = 1;
        } else {
          _expandController!.forward();
        }
      } else {
        if (disableAnimations) {
          _expandController!.value = 0;
        } else {
          _expandController!.reverse();
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final event = widget.event;
    final theme = widget.theme;
    final isThinking = widget.isThinking;
    final l10n = context.l10n;
    final action = event.action;
    final toolName = action?.name ?? event.toolName;
    final reports = _agentReports(event);
    final questionCancelled = action != null && _questionWasCancelled(action);
    final failed = _processEventFailed(event);
    final presentation = aiProcessEventSummary(
      context,
      event,
      isThinking: isThinking,
      includeTarget: false,
      inlineCompaction: widget.inlineCompaction,
    );
    final label = widget.interrupted
        ? l10n.aiTopologyRunInterrupted
        : presentation.label;

    final args =
        action?.arguments ?? event.toolArguments ?? const <String, Object?>{};
    final target =
        args['path'] ?? args['url'] ?? args['executable'] ?? args['process_id'];
    var title =
        widget.detailsEnabled &&
            event.type == AiProcessEventType.status &&
            target is String
        ? '$label · ${_shortOperationTarget(target, web: toolName == "read_webpage")}'
        : label;
    final failure = action?.webFailure;
    final requestTimedOut = action != null && _requestTimedOut(action);
    final agentDetails =
        action != null && agentDetailTools.contains(action.name);
    final memoryEntries = _memoryEntries(event);
    final summaryOnly =
        action?.succeeded == true &&
        (toolName == 'search_memory' || toolName == 'consolidate_memory');
    // 复用原本用于操作详情的解析，不为标题额外解码正文。
    final history =
        action != null &&
            action.succeeded &&
            action.name == ChatHistorySearch.readTool
        ? _historyResult(l10n, action)
        : null;
    if (history?.hasMore == true) title = '$title · ${l10n.aiMoreAvailable}';

    final compactionError = action?.name == 'compact_context' && failed
        ? _compactionErrorDetails(context, action!)
        : null;
    final processResult = action == null ? null : _processResult(action);
    final terminalId = processResult?['process_id'] ?? args['process_id'];
    final terminal =
        processResult != null &&
        terminalId is String &&
        terminalId.isNotEmpty &&
        widget.processSnapshot != null;
    final resultSummary =
        action == null ||
            terminal ||
            agentDetails ||
            toolName == ChatHistorySearch.searchTool
        ? null
        : history?.summary ?? _operationSummary(context, action, processResult);
    final approvalError = failed && action != null
        ? _approvalErrorDetails(context, action.output)
        : null;
    final questionDetails = action?.name == 'request_user_input'
        ? _questionAnswerDetails(context, action!)
        : null;
    final approvalStages = widget.operationEvents.where(
      (step) =>
          step.model != null &&
          switch (step.status) {
            AiResponseStatus.reviewingPermission ||
            AiResponseStatus.permissionReviewFailed ||
            AiResponseStatus.permissionReviewSkipped ||
            AiResponseStatus.permissionReviewCancelled => true,
            _ => false,
          },
    );
    final approvalStage =
        approvalStages
            .where(
              (step) => step.status == AiResponseStatus.reviewingPermission,
            )
            .firstOrNull ??
        approvalStages.firstOrNull;
    final compactionStage =
        widget.inlineCompaction && toolName == 'compact_context'
        ? widget.operationEvents
              .where((stage) => stage.model != null)
              .lastOrNull
        : null;
    final memoryStage = toolName == 'consolidate_memory'
        ? (event.model != null
              ? event
              : widget.operationEvents
                    .where((stage) => stage.model != null)
                    .lastOrNull)
        : null;
    final imageGenStage = toolName == 'generate_image'
        ? widget.operationEvents
              .where(
                (stage) =>
                    stage.status == AiResponseStatus.executingTools &&
                    stage.model != null,
              )
              .lastOrNull
        : null;
    final modelStage = compactionStage ?? approvalStage ?? memoryStage;
    // 保留原始事件用于分组和计时；完成后不再为通用进度构建子行。
    final stages = widget.operationEvents.where(
      (step) =>
          !_isRetryHeader(step) &&
          !((action != null || _memoryTools.contains(toolName)) &&
              step.type == AiProcessEventType.status &&
              (step.status == AiResponseStatus.preparingTools ||
                  step.status == AiResponseStatus.executingTools ||
                  step.status == AiResponseStatus.accessingWeb)) &&
          (widget.inlineCompaction ||
              widget.operationEvents.length > 1 ||
              !identical(step, event)) &&
          (step.type == AiProcessEventType.status ||
              step.type == AiProcessEventType.retry),
    );
    // 折叠展示一次操作做了什么，而不是显示工具返回的网页源码、文件正文或 JSON。
    final sections = <({String? title, String text})>[
      if (event.text.isNotEmpty) (title: null, text: event.text),
      if (!terminal && toolName == 'run_command') ...[
        (title: l10n.aiCommandFull, text: formatAiCommand(args)),
        if (args['working_directory'] case final String directory)
          (title: l10n.aiCommandDirectory, text: directory),
      ] else if (!terminal &&
          target is String &&
          target.isNotEmpty &&
          (action == null || !title.contains(target)))
        (title: l10n.aiOperationTarget, text: target),
      if (questionDetails != null)
        (title: l10n.aiQuestionAnswerDetails, text: questionDetails),
      if (resultSummary != null &&
          resultSummary.isNotEmpty &&
          resultSummary != title)
        (title: l10n.aiOperationSummary, text: resultSummary),
      if (failure != null)
        (title: l10n.aiOperationError, text: aiErrorText(l10n, failure))
      else if (compactionError != null)
        (title: l10n.aiOperationError, text: compactionError)
      else if (approvalError != null)
        (title: l10n.aiOperationError, text: approvalError)
      else if (action != null &&
          !terminal &&
          !questionCancelled &&
          !requestTimedOut &&
          !action.succeeded &&
          (processResult == null
              ? action.output.isNotEmpty
              : (processResult['output'] as String? ?? '').isNotEmpty))
        (
          title: l10n.aiOperationError,
          text: processResult != null
              ? processResult['output'] as String
              : action.name == 'run_command'
              ? aiCommandPolicyOutputText(l10n, action.output) ?? action.output
              : action.name == 'manage_tasks'
              ? taskPlanErrorText(l10n, action.output)
              : action.output,
        ),
    ];
    final operation = widget.operationEvents;
    final started = operation.firstOrNull?.elapsed ?? event.elapsed;
    // 只对有明确起止的操作计时；进行中的末项复用回复本身的时钟。
    final live =
        widget.liveElapsed != null &&
        (isThinking ||
            ((event.type == AiProcessEventType.status ||
                event.type == AiProcessEventType.retry) && operation.isNotEmpty));
    final end = live
        ? widget.liveElapsed
        : event.type == AiProcessEventType.reasoning
        ? widget.reasoningEnd
        : operation.length > 1 && event.type == AiProcessEventType.action
        ? operation.last.elapsed
        : null;
    final recordedDuration = action?.arguments['durationMicros'];
    final elapsed = toolName == 'compact_context' &&
            widget.inlineCompaction && recordedDuration is int && recordedDuration >= 0
        ? Duration(microseconds: recordedDuration)
        : end != null && end > started ? end - started : null;
    final timedTitle = elapsed == null
        ? title
        : '$title · ${l10n.aiResponseElapsed(aiDuration(context, elapsed, live: live))}';
    final hasDetails =
        widget.detailsEnabled &&
        !summaryOnly &&
        (widget.input != null ||
            terminal ||
            agentDetails ||
            reports.isNotEmpty ||
            (action != null && sections.isNotEmpty) ||
            memoryEntries.isNotEmpty ||
            approvalStage != null ||
            compactionStage != null ||
            memoryStage != null ||
            imageGenStage != null ||
            event.text.isNotEmpty ||
            (event.operationId != null && stages.isNotEmpty));
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
    final accent = widget.interrupted
        ? theme.warningColor
        : failed ||
            event.type == AiProcessEventType.retry ||
            event.status == AiResponseStatus.retrying ||
            _isRetryHeader(event)
        ? Theme.of(context).colorScheme.error
        : null;
    final labelColor =
        accent ??
        (hasDetails && (_hovered || _focused)
            ? theme.textColorPrimary
            : hasDetails
            ? theme.textColorTertiary
            : theme.textColorSecondary);
    final titleView = InteractionDecoration.color(
      palette: theme,
      color: labelColor,
      // 箭头参与文字排版，换行后紧跟末行，而不是占据独立的右侧列；复用同一 WidgetSpan 避免悬停改色时重排选区。
      builder: (context, color) => IconTheme.merge(
        data: IconThemeData(color: color),
        child: Text.rich(
          TextSpan(text: timedTitle, children: [if (hasDetails) _arrowSpan]),
          style: TextStyle(
            color: color,
            fontSize: 12,
            height: 1.5,
            fontFeatures: aiTimeFigures,
          ),
        ),
      ),
    );
    final summary = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              presentation.icon,
              fill: presentation.fill,
              size: 12,
              color: accent ?? theme.textColorTertiary,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(child: titleView),
        ],
      ),
    );
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            // 点击范围只包含图标、标题和箭头，右侧留白与时间不参与折叠。
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: hasDetails
                  ? Semantics(
                      expanded: _expanded,
                      child: Focus(
                        onFocusChange: (value) =>
                            setState(() => _focused = value),
                        child: MouseRegion(
                          onEnter: (_) => setState(() => _hovered = true),
                          onExit: (_) => setState(() => _hovered = false),
                          child: MenuItemSurface(
                            theme: theme,
                            backgroundColor: Colors.transparent,
                            surfaceColor: theme.primary,
                            hoverColor: theme.secondaryTextHoverColor,
                            borderRadius: AppCornerRadius.settingsPanel,
                            onPressed: _toggle,
                            child: summary,
                          ),
                        ),
                      ),
                    )
                  : summary,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            widget.standalone
                ? (widget.input?.createdAt
                          ?.toIso8601String()
                          .split('T')
                          .last
                          .split('.')
                          .first ??
                      '')
                : formatAiElapsed(started),
            style: TextStyle(
              color: accent ?? theme.textColorTertiary,
              fontFeatures: aiTimeFigures,
              fontSize: 11,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
    if (_expandController != null) {
      _expandController!.duration = duration;
    }
    final showAnimatedDetails =
        hasDetails &&
        _expandAnimation != null &&
        (_expanded || (_expandController?.isDismissed == false));
    final expandedContent = showAnimatedDetails
        ? Padding(
            key: const ValueKey('ai-process-details-expanded'),
            padding: const EdgeInsets.only(left: 20, top: 5, bottom: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (imageGenStage?.model case final imageModel?) ...[
                            Text(
                              l10n.localeName.startsWith('zh')
                                  ? '生图模型：$imageModel'
                                  : 'Image model: $imageModel',
                              style: TextStyle(
                                color: theme.textColorSecondary,
                                fontSize: 12,
                              ),
                            ),
                            if (imageGenStage?.toolArguments?['resolutions']
                                case final List resolutions
                                when resolutions.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  l10n.localeName.startsWith('zh')
                                      ? '生图分辨率：${resolutions.join('、')}'
                                      : 'Image resolution: ${resolutions.join(', ')}',
                                  style: TextStyle(
                                    color: theme.textColorSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 8),
                          ],
                          if (modelStage?.model case final model?) ...[
                            Text(
                              compactionStage != null
                                  ? (compactionStage
                                                .toolArguments?['trigger'] ==
                                            'auto'
                                        ? l10n.aiAutoCompactionModel(model)
                                        : l10n.aiManualCompactionModel(model))
                                  : memoryStage != null
                                  ? l10n.aiMemoryConsolidationModel(model)
                                  : approvalStage?.status ==
                                        AiResponseStatus.reviewingPermission
                                  ? l10n.aiPermissionApprovalModelUsed(model)
                                  : l10n.aiPermissionApprovalModelNotUsed(
                                      model,
                                    ),
                              style: TextStyle(
                                color: theme.textColorSecondary,
                                fontSize: 12,
                              ),
                            ),
                            if (modelStage?.reasoningEffort case final effort?)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  l10n.aiResponseReasoningEffort(
                                    reasoningEffortLabel(l10n, effort),
                                  ),
                                  style: TextStyle(
                                    color: theme.textColorSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            if (modelStage?.processingSpeed case final speed?)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  l10n.aiResponseProcessingSpeed(
                                    processingSpeedLabel(l10n, speed),
                                  ),
                                  style: TextStyle(
                                    color: theme.textColorSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 8),
                          ],
                          for (final stage in stages)
                            AiProcessEventView(
                              event: stage,
                              theme: theme,
                              detailsEnabled: false,
                              inlineCompaction: false,
                            ),
                          if (widget.input case final input?) ...[
                            AgentMessageSource(
                              message: input,
                              theme: theme,
                              linkToAgent: true,
                            ),
                            agentDeliveryLine(
                              l10n,
                              theme,
                              input.toolArguments?['delivery_mode'],
                            ),
                            if (input.content.trim().isNotEmpty)
                              operationDetailTitle(
                                l10n.aiAgentMessageContent,
                                theme,
                              ),
                            Text(
                              input.content,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.6,
                                color: theme.textColorSecondary,
                              ),
                            ),
                          ],
                          if (agentDetails)
                            AgentOperationDetails(
                              action: action,
                              resultTime: formatAiElapsed(event.elapsed),
                              snapshot: event.toolArguments,
                              theme: theme,
                            ),
                          for (final report in reports)
                            _AgentReportDetails(report: report, theme: theme),
                          if (memoryEntries.isNotEmpty)
                            ..._memoryDetails(
                              l10n,
                              theme,
                              toolName!,
                              memoryEntries,
                            ),
                          for (final section in sections) ...[
                            if (section.title case final sectionTitle?)
                              operationDetailTitle(sectionTitle, theme),
                            if ((toolName == 'run_command' &&
                                    section.title == l10n.aiCommandFull) ||
                                section.title == l10n.aiOperationError)
                              ChatCodeBlock(
                                text: section.text,
                                language: section.title == l10n.aiCommandFull
                                    ? aiCommandDisplayLanguage
                                    : 'text',
                                theme: theme,
                                maxBodyHeight: 160,
                              )
                            else
                              Text(
                                section.text,
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.6,
                                  color: theme.textColorSecondary,
                                ),
                              ),
                            const SizedBox(height: 6),
                          ],
                          if (terminal)
                            ProcessTerminal(
                              key: ValueKey(terminalId),
                              id: terminalId,
                              initial: processResult,
                              command: toolName == 'run_command'
                                  ? formatAiCommand(args)
                                  : null,
                              workingDirectory:
                                  args['working_directory'] as String?,
                              read: widget.processSnapshot!,
                              onStop: widget.onStopProcess,
                              theme: theme,
                            ),
                        ],
                      ),
                    )
        : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row,
          if (expandedContent != null)
            ClipRect(
              child: SizeTransition(
                sizeFactor: _expandAnimation!,
                alignment: Alignment.topCenter,
                child: FadeTransition(
                  opacity: _expandAnimation!,
                  child: ProcessDetailsInteraction(
                    enabled: _expanded,
                    child: expandedContent,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// 事件参数是消息快照；历史记录也可能只在操作参数中保存了快照。
List<Map<String, Object?>> _agentReports(AiProcessEvent event) {
  if ((event.action?.name ?? event.toolName) != 'agent_reports') {
    return const [];
  }
  final reports =
      event.toolArguments?['reports'] ?? event.action?.arguments['reports'];
  if (reports is List<Map<String, Object?>>) return reports;
  return reports is List
      ? reports.whereType<Map<String, Object?>>().toList(growable: false)
      : const [];
}

class _AgentReportDetails extends StatelessWidget {
  const _AgentReportDetails({required this.report, required this.theme});

  final Map<String, Object?> report;
  final AppTheme theme;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AgentIdentityLine(
            theme: theme,
            id: report['source_agent_id']?.toString(),
            title: report['source_agent_title']?.toString(),
            kind: report['source_agent_kind'] ?? 'permanent',
          ),
          if (report['message'] case final String message
              when message.trim().isNotEmpty) ...[
            operationDetailTitle(context.l10n.aiAgentMessageContent, theme),
            Text(
              message,
              style: TextStyle(
                fontSize: 12,
                height: 1.6,
                color: theme.textColorSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 以实际操作选择图标，执行阶段和完成记录使用同一套映射。
IconData _toolIcon(String name) => switch (name) {
  'agent_message' || 'agent_reports' => Symbols.forum_rounded,
  ChatHistorySearch.searchTool => Symbols.search_rounded,
  ChatHistorySearch.readTool => Symbols.chat_rounded,
  'search_memory' ||
  'save_memory' ||
  'delete_memory' ||
  'consolidate_memory' => Symbols.memory,
  'compact_context' => Symbols.compress,
  'spawn_agent' || 'list_agents' => Symbols.account_tree_rounded,
  'resume_agent' => Symbols.play_arrow_rounded,
  'read_agent_history' => Symbols.history_rounded,
  'configure_agent' || 'configure_agents' => Symbols.settings_rounded,
  'send_agent_message' => Symbols.chat_rounded,
  'connect_agents' => Symbols.account_tree_rounded,
  'disconnect_agents' => Symbols.link_off_rounded,
  'wait_agents' => Symbols.hourglass_top_rounded,
  'stop_agent' || 'stop_agents' => Symbols.stop_circle_rounded,
  'delete_agent' || 'delete_agents' => Symbols.delete_rounded,
  'read_file' => Symbols.description_rounded,
  'glob' => Symbols.folder_open_rounded,
  'grep' => Symbols.search_rounded,
  'request_user_input' => Symbols.help_rounded,
  'list_directory' => Symbols.folder_open_rounded,
  'write_file' || 'edit_file' => Symbols.edit_document_rounded,
  'get_current_time' => Symbols.schedule_rounded,
  'read_webpage' => Symbols.language_rounded,
  'web_search' => Symbols.search_rounded,
  'generate_image' => Symbols.image_rounded,
  'run_command' => Symbols.terminal_rounded,
  'get_execution_environment' => Symbols.computer_rounded,
  'manage_tasks' => Symbols.checklist_rounded,
  'list_tasks' => Symbols.list_alt_rounded,
  'control_task_flow' => Symbols.account_tree_rounded,
  'read_process' => Symbols.article_rounded,
  'write_process_input' => Symbols.keyboard_rounded,
  'stop_process' => Symbols.stop_circle_rounded,
  'set_theme' => Symbols.palette_rounded,
  'set_language' => Symbols.translate_rounded,
  'set_font' => Symbols.font_download_rounded,
  'set_sidebar_visibility' ||
  'set_sidebar_width' ||
  'set_settings_sidebar_width' => Symbols.side_navigation_rounded,
  'set_content_split_width' => Symbols.view_column_rounded,
  _ => Symbols.play_circle_rounded,
};

String formatAiElapsed(Duration duration) {
  final totalMilliseconds = duration.inMilliseconds;
  final totalSeconds = totalMilliseconds ~/ 1000;
  final totalMinutes = totalSeconds ~/ 60;
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  final seconds = totalSeconds % 60;
  final milliseconds = totalMilliseconds % 1000;
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  String threeDigits(int value) => value.toString().padLeft(3, '0');
  final time =
      '${twoDigits(minutes)}:${twoDigits(seconds)}.${threeDigits(milliseconds)}';
  return hours == 0 ? time : '${twoDigits(hours)}:$time';
}

String taskPlanErrorText(AppLocalizations l10n, String output) {
  // Older conversations stored the raw exception instead of a tool receipt.
  if (!output.startsWith('Tool failed: FormatException: Missing dependency: ')) {
    if (!output.startsWith('{')) return output;
    try {
      final receipt = jsonDecode(output);
      if (receipt is! Map) return output;
      if (receipt['applied'] == false && receipt['requestedGroupId'] is String) {
        return l10n.localeName.startsWith('zh')
            ? '未切换任务组。请核对当前执行的步骤、目标计划的状态和最新版本。'
            : 'No group change. Check the active step, target plan status and latest revision.';
      }
      if (receipt['error'] != 'missing_dependency') return output;
    } on FormatException {
      return output;
    }
  }
  return l10n.localeName.startsWith('zh')
      ? '找不到依赖的任务，本次更改未保存。请检查任务之间的依赖关系。'
      : 'A required task was not found. No changes were saved. Check the task dependencies.';
}

String? _approvalErrorDetails(BuildContext context, String output) {
  if (!output.startsWith('{')) return null;
  final l10n = context.l10n;
  try {
    final value = jsonDecode(output);
    if (value case {
      'error_code': 'automatic_approval_not_granted',
      'reason_code': final String code,
    }) {
      final finishReason = value['finish_reason'];
      final reason = switch (code) {
        'denied_by_reviewer' => switch (value['untrusted_reviewer_reason']) {
          final String reason when reason.isNotEmpty => reason,
          _ => l10n.aiPermissionReviewNoReason,
        },
        'protected_target' => l10n.aiPermissionReviewProtectedTarget,
        'missing_human_authorization' || 'missing_delegated_authorization' =>
          l10n.aiPermissionReviewNoAuthorization,
        'delegated_authorization_expired' =>
          l10n.aiPermissionReviewDelegationExpired,
        'review_evidence_too_large' => l10n.aiPermissionReviewEvidenceTooLarge,
        'review_model_unavailable' => l10n.aiPermissionReviewModelUnavailable,
        'review_image_unsupported' => l10n.aiPermissionReviewImageUnsupported,
        'invalid_review_response' => switch (value['review_response_issue']) {
          'unexpected_tool_calls' => l10n.aiPermissionReviewUnexpectedToolCalls,
          'empty_decision' => l10n.aiPermissionReviewEmptyDecision,
          'decision_format' => l10n.aiPermissionReviewDecisionFormat,
          'invalid_service_response' =>
            l10n.aiPermissionReviewInvalidServiceResponse,
          _ => l10n.aiPermissionReviewInvalidResponse,
        },
        'incomplete_review_response' => switch (finishReason) {
          'length' || 'max_output_tokens' => l10n.aiPermissionReviewOutputLimit,
          _ => l10n.aiPermissionReviewIncompleteResponse,
        },
        'review_timed_out' => l10n.aiPermissionReviewTimedOut,
        'review_service_error' => l10n.aiPermissionReviewServiceError,
        'review_cancelled' => l10n.aiPermissionReviewCancelled,
        _ => l10n.aiPermissionReviewFailed,
      };
      return [
        reason,
        if (value['http_status'] case final int status) 'HTTP $status',
        if (code == 'incomplete_review_response') ...[
          if (finishReason case final String reason)
            l10n.aiModelFinishReason(reason),
          if (value['output_limit'] case final int limit)
            switch (value['output_tokens']) {
              final int used => l10n.aiModelOutputUsage(used, limit),
              _ => l10n.aiModelOutputLimit(limit),
            },
        ],
      ].join('\n');
    }
  } on FormatException {
    return null;
  }
  return null;
}

String _aiActionSummary(
  BuildContext context,
  String? name,
  Map<String, Object?> args,
) {
  final l10n = context.l10n;
  return switch (name) {
    'consolidate_memory' => l10n.agentStorageAutoMemoryAction,
    'get_current_time' => l10n.aiToolTime,
    'spawn_agent' when args['title'] is String && args['title'] != '' =>
      '${l10n.aiWorkspaceSpawnAction}: ${args['title']}',
    'run_command' => '${l10n.aiToolCommand}: ${args['executable']}',
    'get_execution_environment' => l10n.aiToolEnvironment,
    'read_process' => '${l10n.aiToolProcessRead}: ${args['process_id']}',
    'write_process_input' =>
      '${l10n.aiToolProcessInput}: ${args['process_id']}',
    'stop_process' => '${l10n.aiToolProcessStop}: ${args['process_id']}',
    'read_webpage' => '${l10n.aiToolWeb}: ${args['url']}',
    'web_search' => '${l10n.aiToolWebSearch}: ${args['query']}',
    'list_directory' || 'glob' => '${l10n.aiToolList}: ${args['path']}',
    'read_file' || 'grep' => '${l10n.aiToolRead}: ${args['path']}',
    'write_file' || 'edit_file' => '${l10n.aiToolWrite}: ${args['path']}',
    'set_theme' => l10n.aiActionTheme(switch (args['theme']) {
      'dark' => l10n.themeDark,
      'paper' => l10n.themePaper,
      _ => l10n.themeLight,
    }),
    'set_language' => l10n.aiActionLanguage(switch (args['language']) {
      'en' => l10n.languageEnglish,
      'zh' => l10n.languageChinese,
      _ => l10n.languageAutoDetect,
    }),
    'set_font' => l10n.aiActionFont(switch (args['font']) {
      'inter' => l10n.fontInter,
      'googleSansFlex' => l10n.fontGoogleSansFlex,
      'roboto' => l10n.fontRoboto,
      _ => l10n.fontSystem,
    }),
    'set_sidebar_visibility' =>
      args['visible'] == true
          ? l10n.aiActionShowSidebar
          : l10n.aiActionHideSidebar,
    'set_sidebar_width' => l10n.aiActionSidebarWidth(args['width'].toString()),
    'set_content_split_width' => l10n.aiActionSplitWidth(
      args['width'].toString(),
    ),
    'set_settings_sidebar_width' => l10n.aiActionSettingsWidth(
      args['width'].toString(),
    ),
    null => l10n.aiActionUnknown,
    _ => toolLabel(l10n, name, toolArguments: args),
  };
}

String _shortOperationTarget(String target, {required bool web}) {
  if (web) {
    final uri = Uri.tryParse(target);
    return uri != null && uri.host.isNotEmpty ? uri.host : target;
  }
  final parts = target
      .replaceAll('\\', '/')
      .split('/')
      .where((part) => part.isNotEmpty);
  return parts.lastOrNull ?? target;
}

const _memoryTools = {
  'search_memory',
  'consolidate_memory',
  'save_memory',
  'delete_memory',
};
typedef _MemoryEntry = ({String id, String content, String? previous});
// 旧记录只取数量，不拆分自动检索的文本快照。
int? _memoryCount(AiProcessEvent event, AiProcessingStep action) {
  final search = action.name == 'search_memory';
  final count = action.arguments[search ? 'found' : 'saved'];
  if (count is int) return count;
  final rows = event.toolArguments?['memory_entries'];
  if (search && rows is List) return rows.length;
  try {
    final result = jsonDecode(action.output);
    if (search && result is List) return result.length;
    if (!search && result is Map && result['saved'] is int) {
      return result['saved'] as int;
    }
  } on FormatException {
    // 无结构化数量时只显示操作状态。
  }
  return null;
}

final _memoryCache = Expando<List<_MemoryEntry>>();

List<_MemoryEntry> _memoryEntries(AiProcessEvent event) {
  final action = event.action;
  if (action == null ||
      !action.succeeded ||
      (action.name != 'save_memory' && action.name != 'delete_memory')) {
    return const [];
  }
  final rows = event.toolArguments?['memory_entries'];
  if (rows is! List) return const [];
  if (_memoryCache[event] case final entries?) return entries;
  final entries = <_MemoryEntry>[];
  for (final row in rows) {
    if (row case {'content': final String text} when text.trim().isNotEmpty) {
      final id = row['id'];
      final previous = row['previous'];
      entries.add((
        id: id is String ? id : '',
        content: text,
        previous: action.name == 'save_memory' && previous is String
            ? previous
            : null,
      ));
    }
  }
  return _memoryCache[event] = entries;
}

Iterable<Widget> _memoryDetails(
  AppLocalizations l,
  AppTheme theme,
  String tool,
  List<_MemoryEntry> entries,
) sync* {
  final heading = switch (tool) {
    'delete_memory' => l.agentStorageDeletedEntries,
    _ => l.agentStorageAddedEntries,
  };
  for (final updated in [false, true]) {
    final group = entries.where((entry) => (entry.previous != null) == updated);
    if (group.isEmpty) continue;
    yield operationDetailTitle(
      updated ? l.agentStorageUpdatedEntries : heading,
      theme,
    );
    for (final entry in group) {
      yield Text.rich(
        TextSpan(
          children: [
            if (entry.id.isNotEmpty)
              TextSpan(
                text: '${entry.id} · ',
                style: TextStyle(color: theme.textColorSecondary),
              ),
            if (entry.previous case final previous?)
              TextSpan(
                text:
                    '${l.agentStorageOldContent}: $previous\n${l.agentStorageNewContent}: ',
              ),
            TextSpan(text: entry.content),
          ],
        ),
        style: TextStyle(
          fontSize: 12,
          height: 1.6,
          color: theme.textColorPrimary,
        ),
      );
      yield const SizedBox(height: 6);
    }
  }
}

String _operationResultLabel(
  BuildContext context,
  AiProcessEvent event, {
  required bool inlineCompaction,
}) {
  final action = event.action!;
  final l10n = context.l10n;
  if (_requestTimedOut(action)) {
    return action.name == 'request_user_input'
        ? l10n.aiQuestionTimedOut
        : l10n.aiApprovalTimedOut;
  }
  final planLabel = planToolLabel(
    l10n,
    action.name,
    args: action.arguments,
    succeeded: action.succeeded,
  );
  if (planLabel != null) {
    if (action.name == 'control_task_flow' &&
        !action.succeeded &&
        action.output.contains('not_confirmed')) {
      return l10n.localeName.startsWith('zh')
          ? '任务流未更改'
          : 'Task flow unchanged';
    }
    return planLabel;
  }
  final args = action.arguments;
  if (action.name == 'compact_context') {
    if (inlineCompaction && args['trigger'] != null) {
      if (args['trigger'] == 'auto' && args['outcome'] == 'compacted') {
        return l10n.aiAutoCompactionCompleted;
      }
      final trigger = args['trigger'] == 'auto'
          ? l10n.aiAutoCompaction
          : l10n.aiManualCompaction;
      final result = switch (args['outcome']) {
        'cancelled' => l10n.aiCompactionCancelledStatus,
        'failed' => l10n.aiCompactionFailed,
        'unchanged' => l10n.aiCompactionUnchanged,
        _ => l10n.aiProcessCompleted,
      };
      return '$trigger · $result';
    }
    if (args['outcome'] == 'cancelled') return l10n.aiCompactionCancelledStatus;
    if (args['outcome'] == 'unchanged') return l10n.aiCompactionUnchanged;
    if (args['outcome'] == 'failed') return l10n.aiCompactionFailed;
  }
  final rawTarget =
      args['path'] ??
      args['url'] ??
      args['query'] ??
      args['executable'] ??
      args['process_id'];
  final target = rawTarget is String
      ? _shortOperationTarget(rawTarget, web: action.name == 'read_webpage')
      : '';
  if (action.name == 'request_user_input') {
    if (action.succeeded) return l10n.aiQuestionAnswered;
    if (_questionWasCancelled(action)) return l10n.aiQuestionCancelled;
    return l10n.aiProcessActionFailed(l10n.aiAskUser);
  }
  final process = _processResult(action);
  if (action.name == 'run_command') {
    if (process?['timed_out'] == true) return l10n.aiCommandTimedOut(target);
    if (process?['stopped'] == true) {
      return process?['running'] == true
          ? l10n.aiCommandStopping(target)
          : l10n.aiProcessStoppedLabel(target);
    }
    final exitCode = process?['exit_code'];
    if (!action.succeeded || (exitCode is int && exitCode != 0)) {
      return l10n.aiCommandFailed(target);
    }
    if (exitCode is int) return l10n.aiCommandFinished(target);
    if (process?['running'] == true) return l10n.aiCommandStarted(target);
    return l10n.aiActionUnknown;
  }
  if (action.name == 'read_process' && action.succeeded) {
    return l10n.aiProcessOutputRead(target);
  }
  if (!action.succeeded) {
    if (action.name == 'consolidate_memory') {
      return '${l10n.agentStorageAutoMemoryAction} · ${l10n.agentStorageOrganizeFailed}';
    }
    return action.name == 'read_webpage'
        ? l10n.aiWebFailed(target)
        : l10n.aiProcessActionFailed(
            _aiActionSummary(context, action.name, {
              ...args,
              if (args.containsKey('path')) 'path': target,
              if (args.containsKey('executable')) 'executable': target,
            }),
          );
  }
  if (action.name == ChatHistorySearch.searchTool) {
    final summary = _historyResult(l10n, action)?.summary;
    return summary == null
        ? l10n.aiSearchChatHistory
        : '${l10n.aiSearchChatHistory} · $summary';
  }
  if (action.name == 'consolidate_memory') {
    final saved = _memoryCount(event, action);
    if (saved != null) {
      final updated = args['updated'];
      final merged = args['merged'];
      final searches = args['searches'];
      final changes = [
        if (saved > 0) l10n.agentStorageAddedCount(saved),
        if (updated is int && updated > 0)
          l10n.agentStorageUpdatedCount(updated),
        if (merged is int && merged > 0) l10n.agentStorageMergedCount(merged),
      ];
      return [
        l10n.agentStorageAutoMemoryAction,
        if (changes.isEmpty) l10n.agentStorageUnchanged else ...changes,
        if (searches is int && searches > 0)
          l10n.agentStorageSearchCount(searches),
      ].join(' · ');
    }
  }
  if (action.name == 'save_memory') {
    // 仅显式空数组表示去重；旧记录没有快照。
    if (event.toolArguments?['memory_entries'] case []) {
      return l10n.agentStorageUnchanged;
    }
  }
  if (action.name == 'search_memory') {
    final count = _memoryCount(event, action);
    if (count != null) {
      final result = count == 0
          ? l10n.agentStorageNoMatches
          : l10n.agentStorageMatches(count);
      final used = args['used'];
      final returned = args['returned'];
      return [
        if (returned is int)
          (args['offset'] is int && (args['offset'] as int) > 0
              ? l10n.agentStorageReadMore
              : l10n.agentStorageActiveSearch)
        else if (args['continued'] == true)
          l10n.agentStorageContinueSearch
        else
          l10n.agentStorageRetrieving,
        result,
        if (used is int && used >= 0 && used < count)
          l10n.agentStorageUsedCount(used),
        if (returned is int) l10n.agentStorageReturnedCount(returned),
        if (args['more'] == true) l10n.aiMoreAvailable,
      ].join(' · ');
    }
  }
  return switch (action.name) {
    'send_agent_message' => agentSendResultLabel(l10n, action),
    'list_agents' => l10n.aiAgentListed,
    'wait_agents' => l10n.aiAgentWaited,
    'spawn_agent' =>
      args['title'] is String && args['title'] != ''
          ? '${l10n.aiAgentCreated}: ${args['title']}'
          : l10n.aiAgentCreated,
    'resume_agent' => l10n.aiAgentResumed,
    'read_agent_history' => l10n.aiAgentHistoryRead,
    'configure_agent' || 'configure_agents' => l10n.aiAgentConfigured,
    'rename_agent' => l10n.aiAgentRenameDone,
    'stop_agent' || 'stop_agents' => l10n.aiAgentStopRequested,
    'delete_agent' || 'delete_agents' => l10n.aiAgentDeleteDone,
    'connect_agents' => l10n.aiAgentConnected,
    'disconnect_agents' => l10n.aiAgentDisconnected,
    'reparent_agent' => l10n.aiAgentReparented,
    'layout_workflow' => l10n.aiAgentArranged,
    'get_agent_topology' => l10n.aiAgentTopologyRead,
    'list_agent_models' => l10n.aiAgentModelsListed,
    'transfer_leadership' => l10n.aiAgentTransferred,
    'undo_leadership_transfer' => l10n.aiAgentTransferUndone,
    'first_auto_name' => l10n.aiAgentNamed,
    'save_memory' => l10n.agentStorageSavedLabel,
    'delete_memory' => l10n.agentStorageDeletedLabel,
    'read_webpage' => l10n.aiWebSucceeded(target),
    'list_directory' || 'glob' => l10n.aiDirectoryListed(target),
    'read_file' || 'grep' => l10n.aiFileReadCompleted(target),
    'write_file' || 'edit_file' => l10n.aiFileWriteCompleted(target),
    'get_current_time' => l10n.aiTimeReadCompleted,
    _ => _aiActionSummary(context, action.name, args),
  };
}

// 旧记录及非进程结果不猜测状态，也不把“调用成功”当成“进程已完成”。
Map<String, dynamic>? _processResult(AiProcessingStep action) {
  if (!const {
    'run_command',
    'read_process',
    'stop_process',
  }.contains(action.name)) {
    return null;
  }
  try {
    final value = jsonDecode(action.output);
    if (value is Map<String, dynamic> &&
        value['running'] is bool &&
        (value['exit_code'] == null || value['exit_code'] is int) &&
        (value['output'] == null || value['output'] is String)) {
      return value;
    }
  } on FormatException {
    // 工具失败时可能直接返回错误文本，保留实际结果而不要求 JSON。
  }
  return null;
}

({String summary, bool hasMore})? _historyResult(
  AppLocalizations l,
  AiProcessingStep action,
) {
  try {
    final result = jsonDecode(action.output);
    if (action.name == ChatHistorySearch.searchTool) {
      if (result case {'matches': final List matches}) {
        return (summary: l.aiHistoryMatches(matches.length), hasMore: false);
      }
    } else if (result case {'message': final message}) {
      if (message == null) {
        return (summary: l.aiHistoryMessageMissing, hasMore: false);
      }
      if (message case {'message_id': final String id}) {
        return (
          summary: l.aiHistoryMessageRead(id),
          hasMore: message['next_offset'] is int,
        );
      }
    }
  } on FormatException {
    // 旧记录缺少结构化结果时保留原标题。
  }
  return null;
}

String? _operationSummary(
  BuildContext context,
  AiProcessingStep action,
  Map<String, dynamic>? result,
) {
  if (action.name == 'agent_reports' && action.succeeded) return null;
  final l10n = context.l10n;
  if (action.name == 'first_auto_name' && action.succeeded) {
    return action.output;
  }
  if (action.name == 'compact_context') {
    return switch (action.arguments) {
      {'beforeTokens': final int before, 'afterTokens': final int after} =>
        l10n.aiCompactionTokenChange(before, after),
      {'noTokenSavings': true} => l10n.aiCompactionNoTokenSavings,
      {'outcome': 'unchanged'} => l10n.aiCompactionNoRecordedReason,
      _ => null,
    };
  }
  if (result != null) {
    if (result['timed_out'] == true) return l10n.aiProcessTimedOutSummary;
    if (result['stopped'] == true) {
      return result['running'] == true
          ? l10n.aiProcessStoppingSummary
          : l10n.aiProcessStoppedSummary;
    }
    final code = result['exit_code'];
    if (code is int) return l10n.aiProcessExitedSummary(code);
    if (result['running'] == true) return l10n.aiProcessRunningSummary;
    return null;
  }
  return null;
}

String _compactionErrorDetails(BuildContext context, AiProcessingStep action) {
  final l10n = context.l10n;
  final args = action.arguments;
  final summary = aiCompactionFailureText(l10n, action);
  final finishReason = args['finishReason'];
  final providerCode = args['providerCode'];
  final compactionIssue = args['compactionIssue'];
  final showOutputLimit =
      compactionIssue == AiCompactionIssue.outputLimit.name ||
      compactionIssue == AiCompactionIssue.reasoningOnly.name ||
      providerCode == 'max_output_tokens' ||
      finishReason == 'length' ||
      finishReason == 'max_output_tokens' ||
      finishReason == 'MAX_TOKENS';
  return [
    summary,
    if (action.output.isNotEmpty && action.output != summary) action.output,
    if (args['httpStatus'] case final int status
        when action.output != 'HTTP $status')
      'HTTP $status',
    if (providerCode case final String code when !action.output.contains(code))
      l10n.aiCompactionProviderCode(code),
    if (finishReason case final String reason) l10n.aiModelFinishReason(reason),
    if (showOutputLimit)
      if (args['outputLimit'] case final int limit)
        switch (args['outputTokens']) {
          final int used => l10n.aiModelOutputUsage(used, limit),
          _ => l10n.aiModelOutputLimit(limit),
        },
  ].join('\n');
}

/// 只展示用户可读的问题与回答，不把工具协议 JSON 当作错误详情。
String? _questionAnswerDetails(BuildContext context, AiProcessingStep action) {
  final questions = action.arguments['questions'];
  if (questions is! List) return null;
  Map? answers;
  try {
    final result = jsonDecode(action.output);
    if (result is Map && result['answers'] is Map) {
      answers = result['answers'] as Map;
    }
  } on FormatException {
    // 参数无效或工具失败的历史记录仍可显示实际收到的问题。
  }
  final entries = <String>[];
  for (final value in questions) {
    if (value is! Map || value['question'] is! String) continue;
    final answer = answers?[value['id']];
    final items = answer is Map ? answer['answers'] : null;
    final text = items is List ? items.whereType<String>().join('\n') : '';
    entries.add(
      [
        value['question'] as String,
        if (text.isNotEmpty) '${context.l10n.aiQuestionAnswerLabel}: $text',
        if (text.isEmpty && _questionWasCancelled(action))
          _requestTimedOut(action)
              ? context.l10n.aiQuestionTimedOut
              : context.l10n.aiQuestionCancelled,
      ].join('\n'),
    );
  }
  return entries.isEmpty ? null : entries.join('\n\n');
}

bool _processEventFailed(AiProcessEvent event) {
  if (event.status == AiResponseStatus.failed ||
      event.status == AiResponseStatus.permissionReviewFailed) {
    return true;
  }
  final action = event.action;
  if (action == null || action.succeeded) return false;
  if (action.name == 'compact_context') {
    return action.arguments['outcome'] == 'failed';
  }
  return !_questionWasCancelled(action);
}

bool _questionWasCancelled(AiProcessingStep action) {
  if (action.name != 'request_user_input' || action.succeeded) return false;
  try {
    final result = jsonDecode(action.output);
    return result is Map && result['cancelled'] == true;
  } on FormatException {
    return false;
  }
}

bool _requestTimedOut(AiProcessingStep action) {
  if (action.succeeded || !action.output.contains('user_response_timeout')) {
    return false;
  }
  try {
    final result = jsonDecode(action.output);
    return result is Map &&
        result['timed_out'] == true &&
        result['reason'] == 'user_response_timeout';
  } on FormatException {
    return false;
  }
}
