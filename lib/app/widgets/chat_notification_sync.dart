/*
 * @Description: 监听后台智能体完成、失败及待审批/提问事件，触发 Windows 通知与任务栏闪烁。
 */

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/language_provider.dart';
import '../../core/storage/preferences.dart';
import '../../core/window/provider.dart';
import '../../features/assistant/domain/models.dart';
import '../../features/assistant/state/agent_workspace_provider.dart';
import '../../features/assistant/state/provider.dart';
import '../../features/settings/presentation/widgets/general_content.dart';
import '../navigation/provider.dart';
import '../shell/state/provider.dart';

class _AgentSnapshot {
  _AgentSnapshot({
    required this.busy,
    required this.approvalId,
    required this.userInputId,
  });

  bool busy;
  String? approvalId;
  String? userInputId;
}

/// 在应用根部挂载的无视觉监听组件；仅当窗口不在前台且通知开关开启时提醒。
class ChatNotificationSync extends StatefulWidget {
  const ChatNotificationSync({super.key, required this.child});

  final Widget child;

  @override
  State<ChatNotificationSync> createState() => _ChatNotificationSyncState();
}

class _ChatNotificationSyncState extends State<ChatNotificationSync> {
  AiWorkspaceProvider? _workspaces;
  WindowProvider? _window;
  final Map<String, AiAssistantProvider> _watchedAssistants = {};
  final Map<String, _AgentSnapshot> _snapshots = {};
  final Map<String, VoidCallback> _listeners = {};
  final Set<String> _notifiedIds = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextWorkspaces = context.read<AiWorkspaceProvider?>();
    if (!identical(_workspaces, nextWorkspaces)) {
      _workspaces?.removeListener(_syncSessions);
      _workspaces?.activeConversation.removeListener(_clearActiveIfVisible);
      _workspaces = nextWorkspaces;
      _workspaces?.addListener(_syncSessions);
      _workspaces?.activeConversation.addListener(_clearActiveIfVisible);
      _syncSessions();
    }
    final nextWindow = context.read<WindowProvider?>();
    if (!identical(_window, nextWindow)) {
      _window?.removeListener(_clearActiveIfVisible);
      if (_window?.onNotificationClicked == _handleNotificationClick) {
        _window?.onNotificationClicked = null;
      }
      _window = nextWindow;
      _window?.addListener(_clearActiveIfVisible);
      _window?.onNotificationClicked = _handleNotificationClick;
    }
  }

  @override
  void dispose() {
    _workspaces?.removeListener(_syncSessions);
    _workspaces?.activeConversation.removeListener(_clearActiveIfVisible);
    _window?.removeListener(_clearActiveIfVisible);
    for (final entry in _listeners.entries) {
      _watchedAssistants[entry.key]?.removeListener(entry.value);
    }
    _listeners.clear();
    _watchedAssistants.clear();
    _snapshots.clear();
    if (_window?.onNotificationClicked == _handleNotificationClick) {
      _window?.onNotificationClicked = null;
    }
    super.dispose();
  }

  void _clearActiveIfVisible() {
    final activeId = _workspaces?.activeConversationId;
    if (activeId != null &&
        _window?.isInBackground == false &&
        _notifiedIds.remove(activeId)) {
      unawaited(_window?.clearNotification(activeId));
    }
  }

  void _syncSessions() {
    final workspaces = _workspaces;
    if (workspaces == null || !mounted) return;
    _clearActiveIfVisible();
    final activeIds = <String>{};
    for (final session in workspaces.sessions) {
      if (session.closed) continue;
      activeIds.add(session.id);
      final assistant = session.assistant;
      if (identical(_watchedAssistants[session.id], assistant)) continue;
      final previousListener = _listeners.remove(session.id);
      if (previousListener != null) {
        _watchedAssistants[session.id]?.removeListener(previousListener);
      }
      _watchedAssistants[session.id] = assistant;
      _snapshots[session.id] = _capture(session);
      void listener() => _onSessionChanged(session.id);
      _listeners[session.id] = listener;
      assistant.addListener(listener);
    }
    final removedIds = _watchedAssistants.keys
        .where((id) => !activeIds.contains(id))
        .toList();
    for (final id in removedIds) {
      final listener = _listeners.remove(id);
      if (listener != null) {
        _watchedAssistants[id]?.removeListener(listener);
      }
      _watchedAssistants.remove(id);
      _snapshots.remove(id);
    }
  }

  _AgentSnapshot _capture(AiAgentWorkspace session) => _AgentSnapshot(
    busy: session.busy,
    approvalId: session.assistant.pendingApproval?.id,
    userInputId: session.assistant.pendingUserInput?.id,
  );

  void _onSessionChanged(String sessionId) {
    if (!mounted) return;
    final workspaces = _workspaces;
    final session = workspaces?.find(sessionId);
    if (session == null || session.closed) return;
    final previous = _snapshots[sessionId];
    final current = _capture(session);
    _snapshots[sessionId] = current;
    if (previous == null) return;

    final window = _window;
    if (window == null) return;
    final preferences = context.read<AppPreferences?>();
    final enabled =
        preferences?.boolValue(
          GeneralSettingsContent.chatNotificationsPreferenceKey,
          true,
        ) ??
        true;
    if (!enabled) return;

    final inBackground = window.isInBackground;
    final nav = context.read<AppNavigationProvider>();
    final shell = context.read<AppShellProvider>();
    final viewingThisChat =
        !inBackground &&
        nav.currentPage == AppPage.home &&
        !shell.deviceManagementSelected &&
        shell.selectedIndex == 0 &&
        workspaces?.activeConversationId == sessionId;
    if (viewingThisChat) return;

    final l10n = context.l10n;
    final title = session.title.trim().isEmpty
        ? 'LilygoBox'
        : session.title.trim();

    if (previous.approvalId == null && current.approvalId != null) {
      _alert(
        window: window,
        flash: inBackground,
        title: title,
        body: l10n.chatNotificationApprovalNeeded,
        tag: session.id,
      );
      return;
    }
    if (previous.userInputId == null && current.userInputId != null) {
      _alert(
        window: window,
        flash: inBackground,
        title: title,
        body: l10n.chatNotificationInputNeeded,
        tag: session.id,
      );
      return;
    }
    if (previous.busy && !current.busy) {
      final latest = session.latestProcessMessage;
      final status = latest?.status;
      if (status == AiResponseStatus.stopped) return;
      if (status == AiResponseStatus.failed) {
        _alert(
          window: window,
          flash: inBackground,
          title: title,
          body: l10n.chatNotificationReplyFailed,
          tag: session.id,
        );
        return;
      }
      final preview = _compactPreview(latest?.content ?? '');
      _alert(
        window: window,
        flash: inBackground,
        title: title,
        body: preview.isEmpty
            ? l10n.chatNotificationReplyCompleted
            : '${l10n.chatNotificationReplyCompleted}: $preview',
        tag: session.id,
      );
    }
  }

  void _alert({
    required WindowProvider window,
    required bool flash,
    required String title,
    required String body,
    required String tag,
  }) {
    if (tag.isNotEmpty) _notifiedIds.add(tag);
    if (flash) unawaited(window.flashTaskbar());
    unawaited(window.showNotification(title: title, body: body, tag: tag));
  }

  String _compactPreview(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.length <= 80) return cleaned;
    return '${cleaned.substring(0, 80)}…';
  }

  void _handleNotificationClick(String tag) {
    if (!mounted) return;
    context.read<AppNavigationProvider>().goHome();
    context.read<AppShellProvider>().openAssistant();
    if (tag.isNotEmpty) {
      _notifiedIds.remove(tag);
      unawaited(_window?.clearNotification(tag));
      _workspaces?.requestOpenConversation(tag);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
