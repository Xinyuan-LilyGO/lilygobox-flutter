import 'dart:math' as math;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/widgets/app_lazy_list_view.dart';
import '../../../../core/widgets/interaction_decoration.dart';
import '../../../../core/widgets/menu_item_surface.dart';
import '../../../../core/widgets/title_bar_icon_button.dart';
import '../../domain/models.dart';
import '../../state/provider.dart';

/// 从对话回复末尾的 Review 卡片通知工作区展开对应轮次/文件的 Diff。
class WorkspaceOpenReview extends Notification {
  WorkspaceOpenReview({this.messageId, this.filePath});

  final String? messageId;
  final String? filePath;
  void accept() {}
}

enum _DiffKind { context, added, removed }

typedef _DiffLine = ({
  _DiffKind kind,
  int? oldLine,
  int? newLine,
  String text,
});

typedef _FileChange = ({
  String path,
  bool created,
  String before,
  String after,
  int added,
  int removed,
  List<_DiffLine> lines,
});

List<_FileChange> _collectMessageChanges(Iterable<AiMessage> messages) {
  final ordered = <String>[];
  final firstBefore = <String, String?>{};
  final latestAfter = <String, String>{};
  final isCreated = <String, bool>{};

  for (final message in messages) {
    final steps = message.processingSteps.isNotEmpty
        ? message.processingSteps
        : message.processEvents
              .where((e) => e.type == AiProcessEventType.action)
              .map((e) => e.action)
              .whereType<AiProcessingStep>();
    for (final step in steps) {
      if (step.name != 'write_file' || !step.succeeded) continue;
      final path = step.arguments['path'];
      final after = step.arguments['content'];
      if (path is! String || path.isEmpty || after is! String) continue;
      final hasExpected = step.arguments.containsKey('expected_content');
      final before = step.arguments['expected_content'];
      if (!latestAfter.containsKey(path)) {
        ordered.add(path);
        firstBefore[path] = before is String ? before : null;
        isCreated[path] = hasExpected && before == null;
      }
      latestAfter[path] = after;
    }
  }

  final changes = <_FileChange>[];
  for (final path in ordered.reversed) {
    final before = firstBefore[path] ?? '';
    final after = latestAfter[path]!;
    final diff = _computeLineDiff(before, after);
    var added = 0;
    var removed = 0;
    for (final line in diff) {
      if (line.kind == _DiffKind.added) added++;
      if (line.kind == _DiffKind.removed) removed++;
    }
    changes.add((
      path: path,
      created: isCreated[path] == true,
      before: before,
      after: after,
      added: added,
      removed: removed,
      lines: diff,
    ));
  }
  return changes;
}

/// 放在单条 AI 回复末尾的修改汇总卡，点击 Review 或文件名在右侧审阅区查看 Diff。
class MessageChangesCard extends StatefulWidget {
  const MessageChangesCard({
    super.key,
    required this.message,
    required this.theme,
    this.topSpacing = 4,
  });

  final AiMessage message;
  final AppTheme theme;
  final double topSpacing;

  @override
  State<MessageChangesCard> createState() => _MessageChangesCardState();
}

class _MessageChangesCardState extends State<MessageChangesCard> {
  bool _expanded = true;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final changes = _collectMessageChanges([widget.message]);
    if (changes.isEmpty) return const SizedBox.shrink();

    final theme = widget.theme;
    final zh = context.l10n.localeName.startsWith('zh');
    var totalAdded = 0;
    var totalRemoved = 0;
    for (final c in changes) {
      totalAdded += c.added;
      totalRemoved += c.removed;
    }

    return Container(
      key: ValueKey('message-changes-${widget.message.id}'),
      margin: EdgeInsets.only(top: widget.topSpacing, bottom: 10),
      decoration: BoxDecoration(
        color: theme.primary,
        borderRadius: AppCornerRadius.settingsPanel,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                InkWell(
                  key: ValueKey('message-changes-toggle-${widget.message.id}'),
                  mouseCursor: SystemMouseCursors.click,
                  onTap: () => setState(() => _expanded = !_expanded),
                  onHover: (hovered) => setState(() => _hovered = hovered),
                  hoverColor: Colors.transparent,
                  splashColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                  child: InteractionDecoration.color(
                    palette: theme,
                    color: _hovered
                        ? theme.textColorPrimary
                        : theme.textColorTertiary,
                    builder: (context, color) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            zh
                                ? '${changes.length} 个文件已修改'
                                : '${changes.length} ${changes.length == 1 ? 'file' : 'files'} changed',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: color,
                            ),
                          ),
                          if (totalAdded > 0) ...[
                            const SizedBox(width: 8),
                            Text(
                              '+$totalAdded',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF3FB950),
                              ),
                            ),
                          ],
                          if (totalRemoved > 0) ...[
                            const SizedBox(width: 5),
                            Text(
                              '-$totalRemoved',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFF85149),
                              ),
                            ),
                          ],
                          const SizedBox(width: 4),
                          AnimatedRotation(
                            turns: _expanded ? .25 : 0,
                            duration: const Duration(milliseconds: 150),
                            child: Icon(
                              Symbols.chevron_right_rounded,
                              size: 16,
                              color: color,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                Material(
                  color: theme.secondary,
                  borderRadius: AppCornerRadius.full,
                  child: InkWell(
                    key: ValueKey('message-review-${widget.message.id}'),
                    mouseCursor: SystemMouseCursors.click,
                    onTap: () => WorkspaceOpenReview(
                      messageId: widget.message.id,
                    ).dispatch(context),
                    borderRadius: AppCornerRadius.full,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Symbols.difference_rounded,
                            size: 14,
                            color: theme.textColorPrimary,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Review',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: theme.textColorPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _expanded
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Divider(
                        height: 1,
                        indent: 12,
                        endIndent: 12,
                        color: theme.dividerColor,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final change in changes)
                              _MessageFileRow(
                                change: change,
                                theme: theme,
                                onTap: () => WorkspaceOpenReview(
                                  messageId: widget.message.id,
                                  filePath: change.path,
                                ).dispatch(context),
                              ),
                          ],
                        ),
                      ),
                    ],
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _MessageFileRow extends StatelessWidget {
  const _MessageFileRow({
    required this.change,
    required this.theme,
    required this.onTap,
  });

  final _FileChange change;
  final AppTheme theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final parts = change.path
        .split(RegExp(r'[/\\]'))
        .where((s) => s.isNotEmpty)
        .toList();
    final fileName = parts.isNotEmpty ? parts.last : change.path;
    final dirPath = parts.length > 1
        ? parts.sublist(0, parts.length - 1).join('/')
        : '';
    return MenuItemSurface(
      theme: theme,
      onPressed: onTap,
      backgroundColor: theme.primary,
      surfaceColor: theme.primary,
      hoverColor: theme.secondary,
      borderRadius: AppCornerRadius.full,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            Icon(
              change.created
                  ? Symbols.note_add_rounded
                  : Symbols.edit_document_rounded,
              size: 14,
              color: theme.textColorSecondary,
            ),
            const SizedBox(width: 7),
            Text(
              fileName,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: theme.textColorPrimary,
              ),
            ),
            if (dirPath.isNotEmpty) ...[
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  dirPath,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: theme.textColorTertiary,
                  ),
                ),
              ),
            ] else
              const Spacer(),
            if (change.added > 0)
              Text(
                '+${change.added}',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF3FB950),
                ),
              ),
            if (change.added > 0 && change.removed > 0)
              const SizedBox(width: 5),
            if (change.removed > 0)
              Text(
                '-${change.removed}',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFF85149),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 右侧 Review 面板：默认聚焦指定轮次（或最近一次有修改的轮次），展示 For Turn 标题与行级 Diff。
class WorkspaceChanges extends StatefulWidget {
  const WorkspaceChanges({
    super.key,
    required this.assistant,
    required this.theme,
    this.filterMessageId,
    this.initialFilePath,
    this.showAll = false,
    this.onClearFilter,
  });

  final AiAssistantProvider assistant;
  final AppTheme theme;
  final String? filterMessageId;
  final String? initialFilePath;
  final bool showAll;
  final VoidCallback? onClearFilter;

  @override
  State<WorkspaceChanges> createState() => _WorkspaceChangesState();
}

class _WorkspaceChangesState extends State<WorkspaceChanges> {
  String? _expandedPath;

  @override
  void initState() {
    super.initState();
    _expandedPath = widget.initialFilePath;
  }

  @override
  void didUpdateWidget(WorkspaceChanges oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialFilePath != null &&
        widget.initialFilePath != oldWidget.initialFilePath) {
      _expandedPath = widget.initialFilePath;
    } else if (widget.filterMessageId != null &&
        widget.filterMessageId != oldWidget.filterMessageId) {
      _expandedPath = widget.initialFilePath;
    }
  }

  ({AiMessage reply, String promptTitle})? _targetTurn() {
    final history = widget.assistant.messages;
    if (widget.filterMessageId case final id?) {
      final idx = history.indexWhere((m) => m.id == id);
      if (idx >= 0) {
        return (reply: history[idx], promptTitle: _promptForReply(history, idx));
      }
      return null;
    }
    if (widget.showAll) return null;
    for (var i = history.length - 1; i >= 0; i--) {
      final m = history[i];
      if (m.role == 'assistant' && _collectMessageChanges([m]).isNotEmpty) {
        return (reply: m, promptTitle: _promptForReply(history, i));
      }
    }
    return null;
  }

  String _promptForReply(List<AiMessage> history, int replyIndex) {
    final reply = history[replyIndex];
    final inputId = reply.flowInputId;
    for (var j = replyIndex - 1; j >= 0; j--) {
      final m = history[j];
      if (inputId != null ? m.id == inputId : m.role == 'user') {
        final text = m.content.trim().replaceAll(RegExp(r'\s+'), ' ');
        if (text.isNotEmpty) return text;
      }
    }
    return reply.content.trim().replaceAll(RegExp(r'\s+'), ' ');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.assistant,
    builder: (context, _) {
      final theme = widget.theme;
      final zh = context.l10n.localeName.startsWith('zh');
      final turn = _targetTurn();
      final messages = turn != null ? [turn.reply] : widget.assistant.messages;
      final changes = _collectMessageChanges(messages);

      var totalAdded = 0;
      var totalRemoved = 0;
      for (final c in changes) {
        totalAdded += c.added;
        totalRemoved += c.removed;
      }

      // 刚点开指定轮次时默认展开第一个文件，减少一次点击。
      final effectiveExpanded = _expandedPath ??
          (turn != null && changes.isNotEmpty ? changes.first.path : null);

      final cardColor = theme.adaptiveColor(
        dark: theme.secondary,
        light: theme.popupSurfaceColor,
      );
      return ListView(
        primary: false,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        children: [
          if (turn != null) ...[
            Container(
              padding: const EdgeInsets.fromLTRB(8, 5, 6, 5),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: AppCornerRadius.settingsPanel,
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: theme.secondary,
                      borderRadius: AppCornerRadius.full,
                    ),
                    child: Text(
                      zh ? '本轮' : 'For Turn',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: theme.textColorSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      turn.promptTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.textColorPrimary,
                      ),
                    ),
                  ),
                  TitleBarIconButton(
                    key: const ValueKey('review-clear-turn'),
                    theme: theme,
                    isFocused: true,
                    size: 24,
                    iconSize: 15,
                    backgroundColor: Colors.transparent,
                    surfaceColor: cardColor,
                    hoverColor: cardColor,
                    icon: Symbols.close_rounded,
                    onPressed: widget.onClearFilter,
                  ),
                ],
              ),
            ),
          ],
          Row(
            children: [
              Text(
                zh ? '修改文件' : 'Agent Edits',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: theme.textColorSecondary,
                ),
              ),
              const SizedBox(width: 6),
              if (changes.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: theme.secondary,
                    borderRadius: AppCornerRadius.full,
                  ),
                  child: Text(
                    '${changes.length}',
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.textColorSecondary,
                    ),
                  ),
                ),
              const Spacer(),
              if (totalAdded > 0)
                Text(
                  '+$totalAdded',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF3FB950),
                  ),
                ),
              if (totalAdded > 0 && totalRemoved > 0) const SizedBox(width: 6),
              if (totalRemoved > 0)
                Text(
                  '-$totalRemoved',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFF85149),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (changes.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: AppCornerRadius.settingsPanel,
              ),
              child: Text(
                zh
                    ? '当前对话暂无文件修改记录。'
                    : 'No file edits recorded in this conversation.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: theme.textColorTertiary),
              ),
            )
          else
            for (final change in changes)
              _ReviewFileCard(
                key: ValueKey('review-file-${change.path}'),
                change: change,
                expanded: effectiveExpanded == change.path,
                theme: theme,
                zh: zh,
                onToggle: () => setState(() {
                  _expandedPath = effectiveExpanded == change.path
                      ? ''
                      : change.path;
                }),
              ),
        ],
      );
    },
  );
}

class _ReviewFileCard extends StatelessWidget {
  const _ReviewFileCard({
    super.key,
    required this.change,
    required this.expanded,
    required this.theme,
    required this.zh,
    required this.onToggle,
  });

  final _FileChange change;
  final bool expanded;
  final AppTheme theme;
  final bool zh;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final parts = change.path
        .split(RegExp(r'[/\\]'))
        .where((s) => s.isNotEmpty)
        .toList();
    final fileName = parts.isNotEmpty ? parts.last : change.path;
    final dirPath = parts.length > 1
        ? parts.sublist(0, parts.length - 1).join('/')
        : '';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: theme.primary,
        borderRadius: AppCornerRadius.settingsPanel,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            mouseCursor: SystemMouseCursors.click,
            onTap: onToggle,
            borderRadius: AppCornerRadius.settingsPanel,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(
                    change.created
                        ? Symbols.note_add_rounded
                        : Symbols.edit_document_rounded,
                    size: 15,
                    color: theme.textColorSecondary,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: theme.textColorPrimary,
                          ),
                        ),
                        if (dirPath.isNotEmpty)
                          Text(
                            dirPath,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: theme.textColorTertiary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (change.added > 0)
                    Text(
                      '+${change.added}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF3FB950),
                      ),
                    ),
                  if (change.added > 0 && change.removed > 0)
                    const SizedBox(width: 4),
                  if (change.removed > 0)
                    Text(
                      '-${change.removed}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFF85149),
                      ),
                    ),
                  const SizedBox(width: 4),
                  Icon(
                    expanded
                        ? Symbols.expand_less_rounded
                        : Symbols.expand_more_rounded,
                    size: 16,
                    color: theme.textColorSecondary,
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            _DiffPreview(lines: change.lines, theme: theme, zh: zh),
          ],
        ],
      ),
    );
  }
}

class _DiffPreview extends StatelessWidget {
  const _DiffPreview({
    required this.lines,
    required this.theme,
    required this.zh,
  });

  final List<_DiffLine> lines;
  final AppTheme theme;
  final bool zh;

  @override
  Widget build(BuildContext context) {
    final visible = _collapseContext(lines);
    if (visible.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(10),
        child: Text(
          zh ? '内容无变化' : 'No line changes',
          style: TextStyle(fontSize: 11.5, color: theme.textColorTertiary),
        ),
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 320),
      child: SelectionArea(
        child: AppLazyListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 12),
          itemCount: visible.length,
          itemBuilder: (context, index) {
            final entry = visible[index];
            if (entry.collapsedCount > 0) {
              return Container(
                color: theme.secondary.withValues(alpha: 0.65),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                child: Text(
                  zh
                      ? '⋯ 省略 ${entry.collapsedCount} 行未修改内容'
                      : '⋯ ${entry.collapsedCount} unchanged lines',
                  style: TextStyle(
                    fontSize: 11,
                    color: theme.textColorTertiary,
                  ),
                ),
              );
            }
            return _buildLine(entry.line!);
          },
        ),
      ),
    );
  }

  Widget _buildLine(_DiffLine line) {
    final bg = switch (line.kind) {
      _DiffKind.added => const Color(0x103FB950),
      _DiffKind.removed => const Color(0x12F85149),
      _DiffKind.context => const Color(0x00000000),
    };
    final prefix = switch (line.kind) {
      _DiffKind.added => '+',
      _DiffKind.removed => '-',
      _DiffKind.context => ' ',
    };
    final prefixColor = switch (line.kind) {
      _DiffKind.added => const Color(0xFF3FB950),
      _DiffKind.removed => const Color(0xFFF85149),
      _DiffKind.context => theme.textColorTertiary,
    };
    final lineNo = '${line.newLine ?? line.oldLine ?? ''}';
    return Container(
      decoration: BoxDecoration(
        color: bg,
        border: Border(left: BorderSide(
          width: 2,
          color: line.kind == _DiffKind.context ? Colors.transparent : prefixColor,
        )),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 36,
            child: Text(
              lineNo,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                height: 1.55,
                color: theme.textColorTertiary,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            prefix,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 12,
              height: 1.55,
              fontWeight: FontWeight.w600,
              color: prefixColor,
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _DiffCode(
              key: ValueKey((line.oldLine, line.newLine, line.text)),
              text: line.text,
              theme: theme,
              zh: zh,
            ),
          ),
        ],
      ),
    );
  }
}

// Keep minified source from occupying the entire review pane.
class _DiffCode extends StatefulWidget {
  const _DiffCode({super.key, required this.text, required this.theme, required this.zh});
  final String text;
  final AppTheme theme;
  final bool zh;

  @override
  State<_DiffCode> createState() => _DiffCodeState();
}

class _DiffCodeState extends State<_DiffCode> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) {
    final long = widget.text.length > 180;
    final code = Text(
      widget.text,
      maxLines: long && !expanded ? 2 : null,
      overflow: long && !expanded ? TextOverflow.ellipsis : null,
      style: TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.55, color: widget.theme.textColorPrimary),
    );
    if (!long) return code;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        code,
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: widget.theme.textColorSecondary, textStyle: const TextStyle(fontSize: 11), visualDensity: VisualDensity.compact),
          onPressed: () => setState(() => expanded = !expanded),
          icon: Icon(expanded ? Symbols.expand_less_rounded : Symbols.expand_more_rounded, size: 14),
          label: Text(expanded ? (widget.zh ? '收起长行' : 'Collapse line') : (widget.zh ? '展开长行' : 'Expand line')),
        ),
      ],
    );
  }
}

List<({int collapsedCount, _DiffLine? line})> _collapseContext(
  List<_DiffLine> lines,
) {
  const contextRadius = 2;
  final keep = List<bool>.filled(lines.length, false);
  for (var i = 0; i < lines.length; i++) {
    if (lines[i].kind != _DiffKind.context) {
      final start = math.max(0, i - contextRadius);
      final end = math.min(lines.length - 1, i + contextRadius);
      for (var j = start; j <= end; j++) {
        keep[j] = true;
      }
    }
  }
  final out = <({int collapsedCount, _DiffLine? line})>[];
  var skipped = 0;
  for (var i = 0; i < lines.length; i++) {
    if (keep[i]) {
      if (skipped > 0) {
        out.add((collapsedCount: skipped, line: null));
        skipped = 0;
      }
      out.add((collapsedCount: 0, line: lines[i]));
    } else {
      skipped++;
    }
  }
  if (skipped > 0) out.add((collapsedCount: skipped, line: null));
  return out;
}

List<_DiffLine> _computeLineDiff(String before, String after) {
  final normBefore = before.replaceAll('\r\n', '\n');
  final normAfter = after.replaceAll('\r\n', '\n');
  final oldLines = normBefore.isEmpty ? const <String>[] : normBefore.split('\n');
  final newLines = normAfter.isEmpty ? const <String>[] : normAfter.split('\n');

  var prefix = 0;
  while (prefix < oldLines.length &&
      prefix < newLines.length &&
      oldLines[prefix] == newLines[prefix]) {
    prefix++;
  }
  var suffix = 0;
  while (suffix < oldLines.length - prefix &&
      suffix < newLines.length - prefix &&
      oldLines[oldLines.length - 1 - suffix] ==
          newLines[newLines.length - 1 - suffix]) {
    suffix++;
  }

  final out = <_DiffLine>[];
  for (var i = 0; i < prefix; i++) {
    out.add((
      kind: _DiffKind.context,
      oldLine: i + 1,
      newLine: i + 1,
      text: oldLines[i],
    ));
  }

  final midOld = oldLines.sublist(prefix, oldLines.length - suffix);
  final midNew = newLines.sublist(prefix, newLines.length - suffix);
  final m = midOld.length;
  final n = midNew.length;

  if (m * n <= 250000) {
    final dp = List<int>.filled((m + 1) * (n + 1), 0);
    final cols = n + 1;
    for (var i = m - 1; i >= 0; i--) {
      for (var j = n - 1; j >= 0; j--) {
        if (midOld[i] == midNew[j]) {
          dp[i * cols + j] = dp[(i + 1) * cols + (j + 1)] + 1;
        } else {
          final a = dp[(i + 1) * cols + j];
          final b = dp[i * cols + (j + 1)];
          dp[i * cols + j] = a >= b ? a : b;
        }
      }
    }
    var i = 0;
    var j = 0;
    while (i < m && j < n) {
      if (midOld[i] == midNew[j]) {
        out.add((
          kind: _DiffKind.context,
          oldLine: prefix + i + 1,
          newLine: prefix + j + 1,
          text: midOld[i],
        ));
        i++;
        j++;
      } else if (dp[(i + 1) * cols + j] >= dp[i * cols + (j + 1)]) {
        out.add((
          kind: _DiffKind.removed,
          oldLine: prefix + i + 1,
          newLine: null,
          text: midOld[i],
        ));
        i++;
      } else {
        out.add((
          kind: _DiffKind.added,
          oldLine: null,
          newLine: prefix + j + 1,
          text: midNew[j],
        ));
        j++;
      }
    }
    while (i < m) {
      out.add((
        kind: _DiffKind.removed,
        oldLine: prefix + i + 1,
        newLine: null,
        text: midOld[i],
      ));
      i++;
    }
    while (j < n) {
      out.add((
        kind: _DiffKind.added,
        oldLine: null,
        newLine: prefix + j + 1,
        text: midNew[j],
      ));
      j++;
    }
  } else {
    for (var i = 0; i < m; i++) {
      out.add((
        kind: _DiffKind.removed,
        oldLine: prefix + i + 1,
        newLine: null,
        text: midOld[i],
      ));
    }
    for (var j = 0; j < n; j++) {
      out.add((
        kind: _DiffKind.added,
        oldLine: null,
        newLine: prefix + j + 1,
        text: midNew[j],
      ));
    }
  }

  for (var k = 0; k < suffix; k++) {
    final oldIdx = oldLines.length - suffix + k;
    final newIdx = newLines.length - suffix + k;
    out.add((
      kind: _DiffKind.context,
      oldLine: oldIdx + 1,
      newLine: newIdx + 1,
      text: oldLines[oldIdx],
    ));
  }
  return out;
}
