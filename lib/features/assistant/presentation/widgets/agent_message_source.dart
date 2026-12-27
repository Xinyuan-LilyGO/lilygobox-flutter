import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/widgets/menu_item_surface.dart';
import '../../domain/models.dart';
import 'task_navigation_scope.dart';

class AgentMessageSource extends StatelessWidget {
  const AgentMessageSource({
    super.key,
    required this.message,
    required this.theme,
    this.linkToAgent = false,
  });

  final AiMessage message;
  final AppTheme theme;
  final bool linkToAgent;

  @override
  Widget build(BuildContext context) {
    if (message.toolName != 'agent_message') return const SizedBox.shrink();
    final arguments = message.toolArguments;
    final sourceId = arguments?['source_agent_id'] as String?;
    final title = arguments?['source_agent_title'] as String? ?? sourceId;
    if (title == null) return const SizedBox.shrink();
    if (linkToAgent) {
      return AgentIdentityLine(
        id: sourceId,
        title: title,
        kind: arguments?['source_agent_kind'],
        theme: theme,
        messageId: message.id,
      );
    }
    final l10n = context.l10n;
    final (label, icon) = switch (arguments?['source_agent_kind']) {
      'primary' => (l10n.aiTopologyMessageFromMain(title), Symbols.hub_rounded),
      'permanent' => (
        l10n.aiTopologyMessageFromChild(title),
        Symbols.account_tree_rounded,
      ),
      _ => (l10n.aiTopologyMessageFrom(title), null),
    };
    final style = TextStyle(
      fontSize: 11,
      color: theme.textColorTertiary,
      fontWeight: FontWeight.normal,
    );
    final heading = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, fill: 0, color: style.color),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(
            label,
            key: ValueKey('agent-message-source-${message.id}'),
            style: style,
          ),
        ),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading,
        if (sourceId != null && sourceId.isNotEmpty)
          Text(
            l10n.aiAgentIdValue(sourceId),
            key: ValueKey('agent-message-source-id-${message.id}'),
            style: style,
          ),
        const SizedBox(height: 4),
      ],
    );
  }
}

// 执行详情保留完整标识，窄窗口允许自然换行；待发送预览仍保留来源说明。
class AgentIdentityLine extends StatelessWidget {
  const AgentIdentityLine({
    super.key,
    required this.theme,
    required this.id,
    required this.title,
    this.kind,
    this.messageId,
    this.link = true,
  });
  final AppTheme theme;
  final String? id, title, messageId;
  final Object? kind;
  final bool link;
  @override
  Widget build(BuildContext context) {
    final identity = [
      if (id?.isNotEmpty == true) id,
      if (title?.isNotEmpty == true && title != id) title,
    ].join(' · ');
    if (identity.isEmpty) return const SizedBox.shrink();
    final l = context.l10n;
    final label = switch (kind) {
      'primary' => l.aiAgentIdentityLine(identity, l.aiTopologyPrimary),
      'permanent' => l.aiAgentIdentityLine(identity, l.aiTopologyPermanent),
      _ => identity,
    };
    final navigation = link && id?.isNotEmpty == true
        ? TaskNavigationScope.maybeOf(context)
        : null;
    final heading = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            switch (kind) {
              'primary' => Symbols.hub_rounded,
              'permanent' => Symbols.account_tree_rounded,
              _ => Symbols.forum_rounded,
            },
            size: 12,
            fill: 0,
            color: theme.textColorTertiary,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            key: messageId == null
                ? null
                : ValueKey('agent-message-source-$messageId'),
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              color: theme.textColorSecondary,
            ),
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: navigation == null
          ? heading
          : Align(
              alignment: AlignmentDirectional.centerStart,
              child: MenuItemSurface(
                theme: theme,
                backgroundColor: Colors.transparent,
                surfaceColor: theme.primary,
                hoverColor: theme.interactionHoverColor(theme.primary),
                borderRadius: AppCornerRadius.settingsPanel,
                onPressed: () => navigation.openTask(id!),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: heading,
                ),
              ),
            ),
    );
  }
}
