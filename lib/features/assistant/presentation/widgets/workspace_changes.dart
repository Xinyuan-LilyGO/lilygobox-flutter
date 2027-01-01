import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/context_menu/right_click_menu.dart';
import '../../../../core/context_menu/text_selection_menu.dart';
import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/widgets/app_lazy_list_view.dart';
import '../../../../core/widgets/app_scroll_behavior.dart';
import '../../../../core/widgets/interaction_decoration.dart';
import '../../../../core/widgets/menu_item_surface.dart';
import '../../../../core/widgets/settings/search_field.dart';
import '../../domain/models.dart';
import '../../state/provider.dart';
import 'task_plan_card.dart';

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
  String? messageId,
});

String _changePathKey(String path) {
  final normalized = path.replaceAll('\\', '/');
  return Platform.isWindows ? normalized.toLowerCase() : normalized;
}

List<_FileChange> _collectMessageChanges(Iterable<AiMessage> messages) {
  final ordered = <String>[];
  final displayPath = <String, String>{};
  final firstBefore = <String, String?>{};
  final latestAfter = <String, String>{};
  final latestMessageId = <String, String>{};
  final isCreated = <String, bool>{};
  final hasFullContent = <String, bool>{};

  void touch(String key, String path) {
    ordered.remove(key);
    ordered.add(key);
    displayPath[key] = path;
  }

  for (final message in messages) {
    final steps = message.processingSteps.isNotEmpty
        ? message.processingSteps
        : message.processEvents
              .where((e) => e.type == AiProcessEventType.action)
              .map((e) => e.action)
              .whereType<AiProcessingStep>();
    for (final step in steps) {
      if (!step.succeeded) continue;
      if (step.name == 'write_file') {
        final path = step.arguments['path'];
        final after = step.arguments['content'];
        if (path is! String || path.isEmpty || after is! String) continue;
        final key = _changePathKey(path);
        final hasExpected = step.arguments.containsKey('expected_content');
        final before = step.arguments['expected_content'];
        if (!latestAfter.containsKey(key)) {
          firstBefore[key] = before is String ? before : null;
          isCreated[key] = hasExpected && before == null;
          hasFullContent[key] = true;
        } else if (hasFullContent[key] != true && before is String) {
          // 之前仅记录了 edit_file 片段；整文件写入时切回真实整文件基线，避免片段对比整文件导致 diff 虚高。
          firstBefore[key] = before;
          hasFullContent[key] = true;
        }
        touch(key, path);
        latestAfter[key] = after;
        latestMessageId[key] = message.id;
      } else if (step.name == 'edit_file') {
        final path = step.arguments['path'];
        final oldStr = step.arguments['old_string'];
        final newStr = step.arguments['new_string'];
        if (path is! String ||
            path.isEmpty ||
            oldStr is! String ||
            newStr is! String) {
          continue;
        }
        final key = _changePathKey(path);
        final replaceAll = step.arguments['replace_all'] == true;
        if (!latestAfter.containsKey(key)) {
          firstBefore[key] = oldStr;
          latestAfter[key] = newStr;
          isCreated[key] = false;
          hasFullContent[key] = false;
        } else {
          final current = latestAfter[key]!;
          if (current.contains(oldStr)) {
            latestAfter[key] = replaceAll
                ? current.replaceAll(oldStr, newStr)
                : current.replaceFirst(oldStr, newStr);
          } else {
            firstBefore[key] = '${firstBefore[key] ?? ''}\n$oldStr';
            latestAfter[key] = '$current\n$newStr';
          }
        }
        touch(key, path);
        latestMessageId[key] = message.id;
      }
    }
  }

  final changes = <_FileChange>[];
  for (final key in ordered.reversed) {
    final before = firstBefore[key] ?? '';
    final after = latestAfter[key]!;
    final diff = _computeLineDiff(before, after);
    var added = 0;
    var removed = 0;
    for (final line in diff) {
      if (line.kind == _DiffKind.added) added++;
      if (line.kind == _DiffKind.removed) removed++;
    }
    changes.add((
      path: displayPath[key]!,
      created: isCreated[key] == true,
      before: before,
      after: after,
      added: added,
      removed: removed,
      lines: diff,
      messageId: latestMessageId[key],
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
  bool _expanded = false;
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
            padding: const EdgeInsetsDirectional.fromSTEB(4, 7, 12, 7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                MouseRegion(
                  onEnter: (_) => setState(() => _hovered = true),
                  onExit: (_) => setState(() => _hovered = false),
                  child: MenuItemSurface(
                    key: ValueKey('message-changes-toggle-${widget.message.id}'),
                    theme: theme,
                    backgroundColor: Colors.transparent,
                    surfaceColor: theme.primary,
                    hoverColor: theme.interactionHoverColor(theme.primary),
                    borderRadius: AppCornerRadius.settingsPanel,
                    onPressed: () => setState(() => _expanded = !_expanded),
                    child: InteractionDecoration.color(
                    palette: theme,
                    color: _hovered
                        ? theme.textColorPrimary
                        : theme.textColorTertiary,
                    builder: (context, color) => Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedRotation(
                            turns: _expanded ? .25 : 0,
                            duration: const Duration(milliseconds: 150),
                            child: Icon(
                              Symbols.chevron_right_rounded,
                              size: 16,
                              color: color,
                            ),
                          ),
                          const SizedBox(width: 4),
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
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: theme.successColor,
                              ),
                            ),
                          ],
                          if (totalRemoved > 0) ...[
                            const SizedBox(width: 5),
                            Text(
                              '-$totalRemoved',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: theme.errorColor,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                ),
                const Spacer(),
                MenuItemSurface(
                  key: ValueKey('message-review-${widget.message.id}'),
                  theme: theme,
                  backgroundColor: theme.secondary,
                  surfaceColor: theme.secondary,
                  hoverColor: theme.interactionHoverColor(theme.secondary),
                  borderRadius: AppCornerRadius.full,
                  onPressed: () => WorkspaceOpenReview(
                    messageId: widget.message.id,
                  ).dispatch(context),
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
                          zh ? '审阅' : 'Review',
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
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: theme.successColor,
                ),
              ),
            if (change.added > 0 && change.removed > 0)
              const SizedBox(width: 5),
            if (change.removed > 0)
              Text(
                '-${change.removed}',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: theme.errorColor,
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
    this.onJumpToMessage,
    this.onClearFilter,
  });

  final AiAssistantProvider assistant;
  final AppTheme theme;
  final String? filterMessageId;
  final String? initialFilePath;
  final bool showAll;
  final ValueChanged<String>? onJumpToMessage;
  final VoidCallback? onClearFilter;

  @override
  State<WorkspaceChanges> createState() => _WorkspaceChangesState();
}

class _ReviewViewState {
  final Set<String> expandedPaths = <String>{};
  String query = '';
  int filter = 0;
}

class _WorkspaceChangesState extends State<WorkspaceChanges> {
  final _searchController = TextEditingController();
  final _reviewScroll = ScrollController();
  late final _ReviewViewState _view;
  Set<String> get _expandedPaths => _view.expandedPaths;

  @override
  void initState() {
    super.initState();
    final bucket = PageStorage.maybeOf(context);
    final id = (WorkspaceChanges, widget.assistant);
    _view =
        bucket?.readState(context, identifier: id) as _ReviewViewState? ??
        _ReviewViewState();
    bucket?.writeState(context, _view, identifier: id);
    _searchController.text = _view.query;
    if (widget.initialFilePath case final path?) {
      _expandedPaths.add(path);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _reviewScroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(WorkspaceChanges oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialFilePath != null &&
        widget.initialFilePath != oldWidget.initialFilePath) {
      _expandedPaths.add(widget.initialFilePath!);
    } else if (widget.filterMessageId != null &&
        widget.filterMessageId != oldWidget.filterMessageId) {
      _expandedPaths.clear();
      if (widget.initialFilePath case final path?) {
        _expandedPaths.add(path);
      }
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
      final allChanges = _collectMessageChanges(messages);
      final q = _view.query.trim().toLowerCase();
      final searched = q.isEmpty
          ? allChanges
          : allChanges
                .where((c) => c.path.toLowerCase().contains(q))
                .toList();
      final createdCount = searched.where((c) => c.created).length;
      final editedCount = searched.length - createdCount;
      final filter = _view.filter;
      final changes = switch (filter) {
        1 => searched.where((c) => c.created).toList(),
        2 => searched.where((c) => !c.created).toList(),
        _ => searched,
      };

      var totalAdded = 0;
      var totalRemoved = 0;
      for (final c in changes) {
        totalAdded += c.added;
        totalRemoved += c.removed;
      }

      final cardColor = theme.adaptiveColor(
        dark: theme.secondary,
        light: theme.popupSurfaceColor,
      );
      final tabBarBg = Color.alphaBlend(
        theme.secondary.withValues(alpha: .6),
        theme.primary,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (turn != null) ...[
            Container(
              padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: AppCornerRadius.full,
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: tabBarBg,
                      borderRadius: AppCornerRadius.full,
                    ),
                    child: Text(
                      zh ? '当前任务' : 'Current Task',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: theme.textColorSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      turn.promptTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w400,
                        color: theme.textColorPrimary,
                      ),
                    ),
                  ),
                  taskActionButton(
                    theme,
                    zh ? '查看全部修改' : 'Show all edits',
                    Symbols.close_rounded,
                    widget.onClearFilter,
                    key: const ValueKey('review-clear-turn'),
                  ),
                ],
              ),
            ),
          ],
          Padding(
            padding: EdgeInsets.only(
              bottom: searched.isNotEmpty || filter != 0 ? 8 : 0,
            ),
            child: SettingSearchField(
              theme: theme,
              controller: _searchController,
              backgroundColor: cardColor,
              hintText: zh ? '搜索文件名或路径' : 'Search file name or path',
              onChanged: (v) => setState(() => _view.query = v),
              onClear: () => setState(() {
                _searchController.clear();
                _view.query = '';
              }),
            ),
          ),
          if (searched.isNotEmpty || filter != 0)
          Row(
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (id, label, count) in [
                    (0, zh ? '全部' : 'All', searched.length),
                    if (createdCount > 0 && editedCount > 0 || filter == 1)
                      (1, zh ? '新建' : 'Added', createdCount),
                    if (createdCount > 0 && editedCount > 0 || filter == 2)
                      (2, zh ? '修改' : 'Modified', editedCount),
                  ])
                    _ReviewFilterPill(
                      inkKey: ValueKey('review-filter-$id'),
                      theme: theme,
                      cardColor: cardColor,
                      selected: filter == id,
                      label: '$label $count',
                      onTap: () => setState(() => _view.filter = id),
                    ),
                ],
              ),
              if (totalAdded > 0 || totalRemoved > 0) ...[
                const Spacer(),
                if (totalAdded > 0)
                  Text(
                    '+$totalAdded',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: theme.successColor,
                    ),
                  ),
                if (totalAdded > 0 && totalRemoved > 0)
                  const SizedBox(width: 6),
                if (totalRemoved > 0)
                  Text(
                    '-$totalRemoved',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: theme.errorColor,
                    ),
                  ),
              ],
            ],
          ),
              ],
            ),
          ),
          Expanded(
            child: changes.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Symbols.difference_rounded,
                          size: 30,
                          color: theme.textColorTertiary,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          q.isNotEmpty
                              ? (zh ? '无匹配结果' : 'No matching results')
                              : (zh ? '暂无文件修改' : 'No file edits'),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: theme.textColorTertiary,
                          ),
                        ),
                      ],
                    ),
                  )
                : AppLazyListView(
                    listKey: PageStorageKey((
                      'review-list',
                      widget.assistant,
                      widget.filterMessageId,
                      widget.showAll,
                    )),
                    controller: _reviewScroll,
                    primary: false,
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
                    itemCount: changes.length,
                    itemBuilder: (context, index) {
                      final change = changes[index];
                      return _ReviewFileCard(
                        key: ValueKey('review-file-${change.path}'),
                        diffListKey: PageStorageKey((
                          'review-diff',
                          widget.assistant,
                          change.path,
                          widget.filterMessageId,
                          widget.showAll,
                        )),
                        change: change,
                        expanded: _expandedPaths.contains(change.path),
                        theme: theme,
                        zh: zh,
                        onJumpToMessage: widget.onJumpToMessage,
                        onToggle: () => setState(() {
                          if (!_expandedPaths.remove(change.path)) {
                            _expandedPaths.add(change.path);
                          }
                        }),
                      );
                    },
                  ),
          ),
        ],
      );
    },
  );
}

class _ReviewFileCard extends StatefulWidget {
  const _ReviewFileCard({
    super.key,
    required this.diffListKey,
    required this.change,
    required this.expanded,
    required this.theme,
    required this.zh,
    required this.onToggle,
    this.onJumpToMessage,
  });

  final Key diffListKey;
  final _FileChange change;
  final bool expanded;
  final AppTheme theme;
  final bool zh;
  final VoidCallback onToggle;
  final ValueChanged<String>? onJumpToMessage;

  @override
  State<_ReviewFileCard> createState() => _ReviewFileCardState();
}

class _ReviewFileCardState extends State<_ReviewFileCard> {
  final _menuController = RightClickMenuController();
  ScrollPosition? _outerScroll;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Scrollable.maybeOf(context)?.position;
    if (next != _outerScroll) {
      _outerScroll?.removeListener(_closeMenu);
      _outerScroll = next;
      _outerScroll?.addListener(_closeMenu);
    }
  }

  void _closeMenu() {
    if (_menuController.isOpen) _menuController.close();
  }

  @override
  void dispose() {
    _outerScroll?.removeListener(_closeMenu);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final change = widget.change;
    final expanded = widget.expanded;
    final theme = widget.theme;
    final zh = widget.zh;
    final onToggle = widget.onToggle;
    final onJumpToMessage = widget.onJumpToMessage;

    final parts = change.path
        .split(RegExp(r'[/\\]'))
        .where((s) => s.isNotEmpty)
        .toList();
    final fileName = parts.isNotEmpty ? parts.last : change.path;
    final dirPath = parts.length > 1
        ? parts.sublist(0, parts.length - 1).join('/')
        : '';

    final cardColor = theme.adaptiveColor(
      dark: theme.secondary,
      light: theme.popupSurfaceColor,
    );
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
    const curve = Curves.easeInOutCubic;
    final canJump = change.messageId != null && onJumpToMessage != null;

    final menuItems = <RightClickMenuItem>[
      if (canJump)
        RightClickMenuItem(
          label: zh ? '定位到聊天消息' : 'Show in chat',
          icon: Symbols.north_east_rounded,
          onTap: () => onJumpToMessage(change.messageId!),
        ),
      RightClickMenuItem(
        label: zh ? '复制文件路径' : 'Copy file path',
        icon: Symbols.content_copy_rounded,
        onTap: () => Clipboard.setData(ClipboardData(text: change.path)),
      ),
      RightClickMenuItem(
        label: zh ? '复制修改后内容' : 'Copy updated content',
        icon: Symbols.file_copy_rounded,
        onTap: () => Clipboard.setData(ClipboardData(text: change.after)),
      ),
      RightClickMenuItem(
        label: zh ? '打开所在目录' : 'Open folder',
        icon: Symbols.folder_open_rounded,
        onTap: () async {
          final file = File(change.path);
          if (Platform.isWindows && file.existsSync()) {
            final winPath = file.path.replaceAll('/', '\\');
            await Process.run('explorer.exe', ['/select,$winPath']);
            return;
          }
          if (Platform.isMacOS && file.existsSync()) {
            await Process.run('/usr/bin/open', ['-R', file.path]);
            return;
          }
          final dir = file.parent;
          if (dir.existsSync()) {
            await launchUrl(
              Uri.directory(dir.path),
              mode: LaunchMode.externalApplication,
            );
          }
        },
      ),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: AppCornerRadius.settingsPanel,
        ),
        // 隔离卡片内部墨水层，防止滚动后 InkWell 透出到上方筛选标签背景。
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RightClickMenuBuilder.buildMenuAnchor(
                context: context,
                controller: _menuController,
                menuItems: [
                  for (final item in menuItems)
                    RightClickMenuItem(
                      key: item.key,
                      label: item.label,
                      labelWidget: item.labelWidget,
                      icon: item.icon,
                      isEnabled: item.isEnabled,
                      showDivider: item.showDivider,
                      isSelected: item.isSelected,
                      children: item.children,
                      onTap: item.onTap == null
                          ? null
                          : () {
                              _menuController.close();
                              item.onTap!();
                            },
                    ),
                ],
                theme: theme,
                onSecondaryTap: () => Tooltip.dismissAllToolTips(),
                fitHeightToWindow: true,
                fitWidthToItems: true,
                child: MenuItemSurface(
                  theme: theme,
                  backgroundColor: Colors.transparent,
                  surfaceColor: cardColor,
                  hoverColor: theme.interactionHoverColor(cardColor),
                  borderRadius: AppCornerRadius.settingsPanel,
                  onPressed: onToggle,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      AnimatedRotation(
                        turns: expanded ? 0.25 : 0,
                        duration: duration,
                        curve: curve,
                        child: Icon(
                          Symbols.chevron_right_rounded,
                          size: 18,
                          color: theme.textColorSecondary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: change.created
                              ? theme.successColor
                              : theme.basePrimary,
                        ),
                      ),
                      const SizedBox(width: 8),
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
                                fontWeight: FontWeight.w400,
                                color: theme.textColorPrimary,
                              ),
                            ),
                            if (dirPath.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                dirPath,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: theme.textColorTertiary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (change.added > 0)
                        Text(
                          '+${change.added}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: theme.successColor,
                          ),
                        ),
                      if (change.added > 0 && change.removed > 0)
                        const SizedBox(width: 4),
                      if (change.removed > 0)
                        Text(
                          '-${change.removed}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: theme.errorColor,
                          ),
                        ),
                      if (canJump) ...[
                        const SizedBox(width: 4),
                        taskActionButton(
                          theme,
                          zh ? '定位到聊天消息' : 'Show in chat',
                          Symbols.north_east_rounded,
                          () => onJumpToMessage(change.messageId!),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
              TweenAnimationBuilder<double>(
                tween: Tween(end: expanded ? 1.0 : 0.0),
                duration: duration,
                curve: curve,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                  child: _DiffPreview(
                    listKey: widget.diffListKey,
                    lines: change.lines,
                    theme: theme,
                    zh: zh,
                  ),
                ),
                builder: (_, progress, child) {
                  if (progress == 0) return const SizedBox.shrink();
                  return ClipRect(
                    child: Align(
                      alignment: Alignment.topCenter,
                      heightFactor: progress,
                      child: IgnorePointer(ignoring: !expanded, child: child),
                    ),
                  );
                },
              ),
              ],
            ),
          ),
        ),
      );
  }
}

class _DiffPreview extends StatefulWidget {
  const _DiffPreview({
    required this.listKey,
    required this.lines,
    required this.theme,
    required this.zh,
  });

  final Key listKey;
  final List<_DiffLine> lines;
  final AppTheme theme;
  final bool zh;

  @override
  State<_DiffPreview> createState() => _DiffPreviewState();
}

class _DiffPreviewState extends State<_DiffPreview> {
  final _scrollController = ScrollController();
  final _selectionFocus = FocusNode(debugLabel: 'review diff selection');
  ScrollPosition? _outerScroll;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_dismissContextMenu);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Scrollable.maybeOf(context)?.position;
    if (next != _outerScroll) {
      _outerScroll?.removeListener(_dismissContextMenu);
      _outerScroll = next;
      _outerScroll?.addListener(_dismissContextMenu);
    }
  }

  void _dismissContextMenu() {
    ContextMenuController.removeAny();
  }

  @override
  void dispose() {
    _outerScroll?.removeListener(_dismissContextMenu);
    _scrollController.removeListener(_dismissContextMenu);
    _scrollController.dispose();
    _selectionFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final zh = widget.zh;
    final visible = _collapseContext(widget.lines);
    if (visible.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(10),
        child: Text(
          zh ? '内容无变化' : 'No line changes',
          style: TextStyle(fontSize: 11.5, color: theme.textColorTertiary),
        ),
      );
    }

    final lineNoStyle = TextStyle(
      fontFamily: 'monospace',
      fontSize: 12,
      height: 1.55,
      color: theme.textColorTertiary,
    );
    var maxDigits = 1;
    for (final entry in visible) {
      final line = entry.line;
      if (line == null) continue;
      final number = line.newLine ?? line.oldLine ?? 0;
      if (number > 0) {
        maxDigits = math.max(maxDigits, number.toString().length);
      }
    }
    final painter = TextPainter(
      text: TextSpan(text: '8' * maxDigits, style: lineNoStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final gutterWidth = painter.width.ceilToDouble() + 8;
    painter.dispose();

    Widget buildEntry(({int collapsedCount, _DiffLine? line}) entry) {
      if (entry.collapsedCount > 0) {
        return SelectionContainer.disabled(
          child: Container(
            color: theme.secondary.withValues(alpha: 0.65),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            child: Text(
              zh
                  ? '⋯ 省略 ${entry.collapsedCount} 行未修改内容'
                  : '⋯ ${entry.collapsedCount} unchanged lines',
              style: TextStyle(fontSize: 11, color: theme.textColorTertiary),
            ),
          ),
        );
      }
      return _buildLine(entry.line!, theme, gutterWidth, lineNoStyle);
    }

    final maxHeight = math.max(560.0, MediaQuery.sizeOf(context).height * 0.68);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: AppScrollbar(
        controller: _scrollController,
        interactive: true,
        child: SelectionArea(
          focusNode: _selectionFocus,
          contextMenuBuilder: AppTextSelectionMenu.buildRegion,
          child: visible.length <= 400
              ? SingleChildScrollView(
                  key: widget.listKey,
                  controller: _scrollController,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final entry in visible) buildEntry(entry),
                    ],
                  ),
                )
              : AppLazyListView(
                  listKey: widget.listKey,
                  controller: _scrollController,
                  showScrollbar: false,
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemCount: visible.length,
                  itemBuilder: (context, index) => buildEntry(visible[index]),
                ),
        ),
      ),
    );
  }

  Widget _buildLine(
    _DiffLine line,
    AppTheme theme,
    double gutterWidth,
    TextStyle lineNoStyle,
  ) {
    final bg = switch (line.kind) {
      _DiffKind.added => theme.successColor.withValues(alpha: 0.065),
      _DiffKind.removed => theme.errorColor.withValues(alpha: 0.075),
      _DiffKind.context => const Color(0x00000000),
    };
    final accentColor = switch (line.kind) {
      _DiffKind.added => theme.successColor,
      _DiffKind.removed => theme.errorColor,
      _DiffKind.context => theme.textColorTertiary,
    };
    final lineNo = '${line.newLine ?? line.oldLine ?? ''}';
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SelectionContainer.disabled(
            child: SizedBox(
              width: gutterWidth,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 1, 8, 1),
                child: Text(
                  lineNo,
                  maxLines: 1,
                  softWrap: false,
                  textAlign: TextAlign.right,
                  style: lineNoStyle,
                ),
              ),
            ),
          ),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: bg,
                border: Border(
                  left: BorderSide(
                    width: 2,
                    color: line.kind == _DiffKind.context
                        ? Colors.transparent
                        : accentColor,
                  ),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(10, 1, 12, 1),
              child: Text(
                line.text,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  height: 1.55,
                  color: theme.textColorPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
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

class _ReviewFilterPill extends StatefulWidget {
  const _ReviewFilterPill({
    required this.inkKey,
    required this.theme,
    required this.cardColor,
    required this.selected,
    required this.label,
    required this.onTap,
  });

  final Key inkKey;
  final AppTheme theme;
  final Color cardColor;
  final bool selected;
  final String label;
  final VoidCallback onTap;

  @override
  State<_ReviewFilterPill> createState() => _ReviewFilterPillState();
}

class _ReviewFilterPillState extends State<_ReviewFilterPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final disabled = MediaQuery.disableAnimationsOf(context);
    final selectDuration = disabled
        ? Duration.zero
        : const Duration(milliseconds: 200);
    final hoverDuration = disabled
        ? Duration.zero
        : MenuItemSurface.animationDuration;
    final stateColors = widget.theme.buttonColorsForSurface(widget.cardColor);
    return Material(
      type: MaterialType.transparency,
      borderRadius: AppCornerRadius.full,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: widget.inkKey,
        mouseCursor: SystemMouseCursors.click,
        borderRadius: AppCornerRadius.full,
        hoverColor: Colors.transparent,
        highlightColor: stateColors.pressed.withValues(alpha: .38),
        splashColor: stateColors.pressed.withValues(alpha: .5),
        splashFactory: InkRipple.splashFactory,
        onHover: (value) {
          if (_hovered != value) setState(() => _hovered = value);
        },
        onTap: widget.onTap,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: widget.selected ? 1.0 : 0.0),
          duration: selectDuration,
          curve: Curves.easeInOutCubic,
          builder: (context, selectProgress, child) =>
              TweenAnimationBuilder<double>(
                tween: Tween(end: _hovered && !widget.selected ? 1.0 : 0.0),
                duration: hoverDuration,
                curve: MenuItemSurface.animationCurve,
                builder: (context, hoverProgress, child) {
                  final idleColor = Color.lerp(
                    widget.cardColor,
                    widget.theme.interactionHoverColor(widget.cardColor),
                    hoverProgress,
                  )!;
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    height: 30,
                    decoration: BoxDecoration(
                      color: Color.lerp(
                        idleColor,
                        widget.theme.basePrimary,
                        selectProgress,
                      ),
                      borderRadius: AppCornerRadius.full,
                    ),
                    child: DefaultTextStyle.merge(
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.lerp(
                          FontWeight.w400,
                          FontWeight.w500,
                          selectProgress,
                        ),
                        color: Color.lerp(
                          widget.theme.textColorSecondary,
                          widget.theme.materialColors.onPrimary,
                          selectProgress,
                        ),
                      ),
                      child: child!,
                    ),
                  );
                },
                child: child,
              ),
          child: Center(
            widthFactor: 1,
            child: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }
}
