import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/theme/provider.dart';
import '../../../../core/widgets/action_button.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/card_shadow.dart';
import '../../../../core/widgets/title_bar_icon_button.dart';
import '../../state/agent_workspace_provider.dart';
import 'task_topology_card.dart';

/// 故障卡只开放画布操作和重读，不提供打开对话或运行入口。
class UnavailableAgentCard extends StatelessWidget {
  const UnavailableAgentCard({
    super.key,
    required this.card,
    required this.selected,
    required this.kind,
    required this.icon,
    required this.onRetry,
  });

  final AiUnavailableAgent card;
  final bool selected;
  final String kind;
  final IconData icon;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>().themeData;
    final l = context.l10n;
    final waiting = card.waitingForParent;
    final failed = !waiting && !card.retrying;
    final color = failed
        ? Theme.of(context).colorScheme.error
        : theme.textColorSecondary;
    final status = waiting
        ? l.workspaceCardWaiting
        : card.retrying
        ? l.workspaceCardReloading
        : card.retryFailed
        ? l.workspaceCardRetryFailed
        : l.workspaceCardLoadFailed;
    return TaskCardStyle.frame(
      context,
      key: ValueKey('topology-unavailable-${card.id}'),
      theme: theme,
      selected: selected,
      idleColor: failed ? color : theme.dividerColor,
      child: CardShadow(
        theme: theme,
        borderRadius: AppCornerRadius.mediumCard,
        child: Material(
          color: theme.primary,
          borderRadius: AppCornerRadius.mediumCard,
          child: Padding(
            padding: TaskCardStyle.padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      icon,
                      fill: 0,
                      size: TaskCardStyle.kindIconSize,
                      color: theme.textColorTertiary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        kind,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TaskCardStyle.kindTitle.copyWith(
                          color: theme.textColorTertiary,
                        ),
                      ),
                    ),
                    AppTooltip(
                      message: l.workspaceCardProtected,
                      child: Icon(
                        Symbols.lock_outline_rounded,
                        size: 15,
                        color: theme.textColorTertiary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                AppTooltip(
                  message: card.title,
                  child: Text(
                    card.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TaskCardStyle.title.copyWith(
                      color: theme.textColorPrimary,
                    ),
                  ),
                ),
                const Spacer(),
                AppTooltip(
                  message: card.id,
                  child: Text(
                    l.aiAgentIdValue(card.id),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      color: theme.textColorTertiary,
                    ),
                  ),
                ),
                const SizedBox(height: 7),
                TaskCardStatusRow(
                  theme: theme,
                  icon: waiting
                      ? Symbols.schedule_rounded
                      : card.retrying
                      ? Symbols.refresh_rounded
                      : Symbols.error_rounded,
                  label: status,
                  color: color,
                  liveRegion: !waiting,
                  action: failed
                      ? (
                          key: ValueKey('topology-reload-${card.id}'),
                          tooltip: l.workspaceCardReload,
                          icon: Symbols.refresh_rounded,
                          onPressed: onRetry,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _retry(AiWorkspaceProvider workspaces) async {
  try {
    await workspaces.retryPersistence();
  } on StateError {
    // 刷新未成功时保留原有提示，保存队列会继续重试。
  }
}

/// 只有工作流本身无法读取且没有可展示的卡片时，才使用画布空态。
class WorkspaceRestoreError extends StatelessWidget {
  const WorkspaceRestoreError({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>().themeData;
    final l = context.l10n;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l.aiTopologyRestoreFailed,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: theme.textColorPrimary),
          ),
          const SizedBox(height: 6),
          Text(
            l.workspaceReadError,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: theme.textColorSecondary),
          ),
          const SizedBox(height: 12),
          AppActionButton(
            key: const ValueKey('workspace-persistence-retry'),
            theme: theme,
            label: l.workspaceRetryRestore,
            onPressed: () => _retry(context.read<AiWorkspaceProvider>()),
          ),
        ],
      ),
    );
  }
}

/// 只在工作流或对话标题内标识持续性故障，不占用额外的一行。
class WorkspaceSaveStatus extends StatelessWidget {
  const WorkspaceSaveStatus({super.key});

  @override
  Widget build(BuildContext context) {
    final (read, delayed, busy) = context.select(
      (AiWorkspaceProvider w) =>
          (w.restoreFailed, w.saveDelayed, w.isRestoring || w.recycleBusy),
    );
    if (!read && !delayed) return const SizedBox.shrink();
    final l = context.l10n;
    final theme = context.watch<ThemeProvider>().themeData;
    final message = read ? l.workspaceReadError : l.workspaceWriteError;
    final action = read ? l.workspaceRetryRestore : l.workspaceRetrySave;
    return AppTooltip(
      message: '$message\n$action',
      child: Semantics(
        label: '$message $action',
        button: true,
        liveRegion: true,
        child: TitleBarIconButton(
          key: const ValueKey('workspace-persistence-retry'),
          theme: theme,
          isFocused: true,
          icon: Symbols.error_outline_rounded,
          iconColor: theme.materialColors.error,
          backgroundColor: Colors.transparent,
          size: 24,
          iconSize: 18,
          onPressed: busy
              ? null
              : () => _retry(context.read<AiWorkspaceProvider>()),
        ),
      ),
    );
  }
}
