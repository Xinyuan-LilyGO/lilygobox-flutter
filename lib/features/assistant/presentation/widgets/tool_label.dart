/*
 * @Description: 工具名称仅在展示时本地化，保留原始调用标识。
 */
import '../../../../generated/l10n/app_localizations.dart';
import '../../domain/chat_history_search.dart';

String? planToolLabel(
  AppLocalizations l10n,
  String? name, {
  bool? succeeded,
  Map<String, Object?>? args,
}) {
  final zh = l10n.localeName.startsWith('zh');
  final activating = switch (args?['operations']) {
    [{'op': 'activate'}] => true,
    _ => false,
  };
  final labels = switch (name) {
    'manage_tasks' when activating =>
      zh
          ? ('正在接续任务计划', '已接续任务计划', '无法接续任务计划')
          : (
              'Activating task plan',
              'Task plan activated',
              'Could not activate task plan',
            ),
    'manage_tasks'
        when args?['newGroupTitle'] != null ||
            (args?['revision'] == 0 && args?['operations'] is List) =>
      zh
          ? ('正在创建任务计划', '已创建任务计划', '任务计划创建失败')
          : (
              'Creating task plan',
              'Task plan created',
              'Failed to create task plan',
            ),
    'manage_tasks' =>
      zh
          ? ('正在更新任务计划', '已更新任务计划', '任务计划更新失败')
          : (
              'Updating task plan',
              'Task plan updated',
              'Failed to update task plan',
            ),
    'list_tasks' =>
      zh
          ? ('正在读取任务计划', '已读取任务计划', '任务计划读取失败')
          : ('Reading task plan', 'Task plan read', 'Failed to read task plan'),
    'control_task_flow' =>
      zh
          ? ('正在调整任务流', '已调整任务流', '任务流调整失败')
          : (
              'Adjusting task flow',
              'Task flow adjusted',
              'Failed to adjust task flow',
            ),
    _ => null,
  };
  if (labels == null) return null;
  return switch (succeeded) {
    null => labels.$1,
    true => labels.$2,
    false => labels.$3,
  };
}

String? agentMessageOperation(AppLocalizations l, Object? mode) {
  final zh = l.localeName.startsWith('zh');
  return switch (mode) {
    'insert' => l.aiIndependentTurn,
    'edit' => l.aiEditQueuedMessage,
    'cancel' => zh ? '取消排队消息' : 'Cancel queued message',
    'guide' => l.aiGuideTask,
    'queue' => l.aiGuideTurn,
    _ => null,
  };
}

String toolLabel(
  AppLocalizations l10n,
  String? toolName, {
  Map<String, Object?>? toolArguments,
}) => switch (toolName) {
  ChatHistorySearch.searchTool => l10n.aiSearchChatHistory,
  ChatHistorySearch.readTool => l10n.aiReadChatHistory,
  'search_memory' => l10n.agentStorageRetrieving,
  'save_memory' => l10n.agentStorageSaving,
  'delete_memory' => l10n.agentStorageDeleting,
  'first_auto_name' => l10n.aiTopologyFirstAutoName,
  'rename_agent' => l10n.aiTopologyRename,
  'compact_context' => l10n.agentStorageCompact,
  'consolidate_memory' => l10n.agentStorageOrganizing,
  'list_directory' || 'glob' => l10n.aiExecutingListDirectory,
  'read_file' || 'grep' => l10n.aiExecutingReadFile,
  'write_file' || 'edit_file' => l10n.aiExecutingWriteFile,
  'run_command' => l10n.aiToolCommand,
  'read_process' => l10n.aiToolProcessRead,
  'write_process_input' => l10n.aiToolProcessInput,
  'stop_process' => l10n.aiToolProcessStop,
  'get_execution_environment' => l10n.aiToolEnvironment,
  'get_current_time' => l10n.aiExecutingReadTime,
  'resume_agent' => l10n.aiAgentDetailResume,
  'read_agent_history' => l10n.aiAgentDetailHistory,
  'spawn_agent' => l10n.aiWorkspaceSpawnAction,
  'configure_agent' || 'configure_agents' => l10n.aiWorkspaceConfigureAction,
  'reparent_agent' => l10n.aiTopologyChooseParent,
  'layout_workflow' => l10n.aiTopologyAutoLayout,
  'send_agent_message' =>
    agentMessageOperation(l10n, toolArguments?['mode']) ??
        l10n.aiWorkspaceSendAction,
  'connect_agents' => l10n.aiWorkspaceConnectAction,
  'disconnect_agents' => l10n.aiWorkspaceDisconnectAction,
  'wait_agents' => l10n.aiWorkspaceWaitAction,
  'list_agents' => l10n.aiWorkspaceListAction,
  'get_agent_topology' => l10n.aiAgentTopologyQuery,
  'start_timer' => l10n.aiTimerStart,
  'get_timer' => l10n.aiTimerQuery,
  'wait_timer' => l10n.aiTimerWait,
  'cancel_timer' => l10n.aiTimerCancel,
  'transfer_leadership' => l10n.aiLeadershipTransfer,
  'undo_leadership_transfer' => l10n.aiLeadershipUndo,
  'stop_agent' || 'stop_agents' => l10n.aiWorkspaceStopAction,
  'delete_agent' || 'delete_agents' => l10n.aiWorkspaceDeleteAction,
  'request_user_input' => l10n.aiAskUser,
  'read_webpage' || 'web_search' => l10n.aiAccessingWeb,
  'set_theme' => l10n.aiExecutingSetTheme,
  'set_language' => l10n.aiExecutingSetLanguage,
  'set_font' => l10n.aiExecutingSetFont,
  'set_sidebar_visibility' => l10n.aiExecutingSetSidebarVisibility,
  'set_sidebar_width' ||
  'set_settings_sidebar_width' => l10n.aiExecutingSetSidebarWidth,
  'set_content_split_width' => l10n.aiExecutingSetContentSplitWidth,
  'get_device_state' => l10n.aiToolDeviceState,
  'open_device_page' => l10n.aiToolDevicePage,
  'set_device_screen' => l10n.aiToolDeviceScreen,
  'set_device_audio' => l10n.aiToolDeviceAudio,
  'set_device_haptic' => l10n.aiToolDeviceHaptic,
  'capture_device_camera' => l10n.aiToolDeviceCamera,
  'set_voice_listening_mode' => l10n.aiToolVoiceListening,
  'list_agent_models' => l10n.aiToolAgentModels,
  'generate_image' =>
    l10n.localeName.startsWith('zh') ? '生成图片' : 'Generate image',
  null => l10n.aiExecutingTools,
  _ =>
    planToolLabel(l10n, toolName, args: toolArguments) ??
        _readableName(l10n, toolName),
};

String _readableName(AppLocalizations l10n, String name) {
  final text = name.replaceAll(RegExp(r'_+'), ' ').trim();
  if (text.isEmpty) return l10n.aiActionUnknown;
  return text[0].toUpperCase() + text.substring(1);
}
