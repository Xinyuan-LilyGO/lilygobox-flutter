import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

import '../../../../core/context_menu/right_click_menu.dart';
import '../../../../core/keyboard/shortcut_modifiers.dart';
import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/widgets/action_button.dart';
import '../../../../core/widgets/app_notice.dart';
import '../../../../core/widgets/app_scroll_behavior.dart';
import '../../../../core/widgets/card_selection.dart';
import '../../../../core/widgets/confirmation_dialog.dart';
import '../../../../core/widgets/desktop_card_selection.dart';
import '../../../../core/widgets/dialog_style.dart';
import '../../../../core/widgets/settings/search_field.dart';
import '../../../../core/widgets/settings/select.dart';
import '../../state/agent_workspace_provider.dart';
import 'storage_pinned_toolbar.dart';

Future<void> showAgentRecycleBin(BuildContext context, AppTheme theme) async {
  final workspace = context.read<AiWorkspaceProvider>();
  Future<void>? pendingOperation;
  await showDialog<void>(
    context: context,
    builder: (_) => _RecycleBin(
      theme: theme,
      onOperation: (operation) => pendingOperation = operation,
    ),
  );
  await pendingOperation;
  if (workspace.pendingRecycleRestore case final restore?) await restore;
}

class _RecycleBin extends StatefulWidget {
  const _RecycleBin({required this.theme, required this.onOperation});
  final AppTheme theme;
  final ValueChanged<Future<void>> onOperation;
  @override
  State<_RecycleBin> createState() => _RecycleBinState();
}

class _RecycleBinState extends State<_RecycleBin> {
  final search = TextEditingController();
  final searchFieldKey = GlobalKey();
  final selection = DesktopCardSelection();
  final multi = CardSelection<String>();

  @override
  void initState() {
    super.initState();
    multi.addListener(_changed);
  }

  void _changed() => setState(() {});

  void _startSelection(String id) {
    selection.clear();
    multi.start(id);
  }

  final selectionFocus = FocusNode(debugLabel: 'recycle-card-selection');
  List<AiRecycledAgent>? _sourceEntries;
  List<AiRecycledAgent> _filteredEntries = const [];
  List<String> _visibleIds = const [];
  String? _query;
  Object? _cardEnvironment;
  final _cardViews = DesktopCardViewCache();
  bool busy = false;
  Object? error;
  @override
  void dispose() {
    search.dispose();
    selectionFocus.dispose();
    multi.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() action, {String? failureMessage}) {
    if (busy) return Future.value();
    final pending = _run(action, failureMessage);
    widget.onOperation(pending);
    return pending;
  }

  Future<void> _run(
    Future<void> Function() action,
    String? failureMessage,
  ) async {
    final route = ModalRoute.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final notice = failureMessage ?? context.l10n.agentStorageFailure;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted && route?.isCurrent == true) {
        setState(() => error = failureMessage ?? e);
      } else {
        showAppNotice(messenger, notice);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> delete(
    AiWorkspaceProvider workspace,
    Iterable<String> ids,
  ) async {
    final deleting = ids.toSet();
    if (busy || workspace.recycleBusy || deleting.isEmpty) return;
    final l = context.l10n;
    if (await showAppConfirmation(
          constraints: const BoxConstraints(maxWidth: 440),
          context: context,
          theme: widget.theme,
          actionKey: 'recycle-delete',
          destructive: true,
          title: l.agentRecycleDelete,
          description: deleting.length > 1
              ? l.agentRecycleDeleteSelectedHint(deleting.length)
              : l.agentRecycleDeleteHint,
          confirmLabel: l.agentRecycleDelete,
        ) &&
        mounted && !workspace.recycleBusy) {
      await run(() async {
        await workspace.permanentlyDeleteRecycledAgents(deleting);
        if (mounted) multi.exit();
        selection.retain(workspace.recycledAgents.map((entry) => entry.id));
      });
    }
  }

  Future<void> restore(
    AiWorkspaceProvider workspace,
    Set<String> ids, {
    bool all = false,
  }) async {
    if (busy || workspace.recycleBusy || ids.isEmpty) return;
    final l = context.l10n;
    if (all) {
      final confirmed = await showAppConfirmation(
        context: context,
        theme: widget.theme,
        actionKey: 'recycle-restore',
        title: l.agentRecycleRestoreAll,
        description: l.agentRecycleRestoreAllConfirm(ids.length),
        confirmLabel: l.agentRecycleRestoreAll,
      );
      if (!confirmed || !mounted || workspace.recycleBusy) return;
    }
    await run(
      () async {
        await workspace.restoreRecycledAgents(ids);
        if (mounted) multi.exit();
      },
      failureMessage: l.agentRecycleRestoreFailed,
    );
  }

  Future<void> empty(AiWorkspaceProvider workspace) async {
    final l = context.l10n;
    if (await showAppConfirmation(
          constraints: const BoxConstraints(maxWidth: 440),
          context: context,
          theme: widget.theme,
          actionKey: 'recycle-empty',
          destructive: true,
          title: l.agentRecycleEmptyAction,
          description: l.agentRecycleDeleteHint,
          confirmLabel: l.agentRecycleEmptyAction,
        ) &&
        mounted) {
      await run(
        () => workspace.permanentlyDeleteRecycledAgents(
          workspace.recycledAgents.map((e) => e.id),
        ),
      );
    }
  }

  String remainingTime(DateTime? expiry) {
    final l = context.l10n;
    if (expiry == null) return l.agentRecycleNever;
    final remaining = expiry.difference(DateTime.now());
    if (remaining <= Duration.zero) return l.agentRecyclePendingDeletion;
    if (remaining.inHours >= 24) {
      return l.agentRecycleRemainingDays((remaining.inHours / 24).ceil());
    }
    if (remaining.inMinutes >= 60) {
      return l.agentRecycleRemainingHours((remaining.inMinutes / 60).ceil());
    }
    return l.agentRecycleRemainingMinutes(
      (remaining.inSeconds / 60).ceil().clamp(1, 60),
    );
  }

  @override
  Widget build(BuildContext context) {
    final workspace = context.read<AiWorkspaceProvider>();
    final snapshot = context
        .select<
          AiWorkspaceProvider,
          ({List<AiRecycledAgent> entries, bool busy, int retention})
        >(
          (value) => (
            entries: value.recycledAgents,
            busy: value.recycleBusy,
            retention: value.recycleRetentionDays,
          ),
        );
    final theme = widget.theme;
    final cardSurface = theme.adaptiveColor(
      dark: theme.secondary,
      light: theme.card,
    );
    final restoreBackground = theme
        .buttonColorsForSurface(cardSurface)
        .background;
    final l = context.l10n;
    final disabled = busy || snapshot.busy;
    final query = search.text.trim().toLowerCase();
    final sourceChanged = !identical(_sourceEntries, snapshot.entries);
    if (sourceChanged) {
      selection.retain(snapshot.entries.map((entry) => entry.id));
      _cardViews.clear();
    }
    if (sourceChanged || _query != query) {
      _sourceEntries = snapshot.entries;
      _query = query;
      _filteredEntries = query.isEmpty
          ? snapshot.entries
          : snapshot.entries
                .where(
                  (e) => '${e.title} ${e.id}'.toLowerCase().contains(query),
                )
                .toList();
      _visibleIds = _filteredEntries.map((entry) => entry.id).toList();
      multi.sync(
      _visibleIds,
      allIds: snapshot.entries.map((entry) => entry.id),
    );
    }
    final entries = _filteredEntries;
    final environment = (
      theme,
      l,
      disabled,
      multi.active,
      snapshot.retention,
      DateTime.now().millisecondsSinceEpoch ~/ 60000,
    );
    if (_cardEnvironment != environment) {
      _cardEnvironment = environment;
      _cardViews.clear();
    }
    final viewport = MediaQuery.sizeOf(context);
    const dialogWidth = 540.0;
    const contentInset = EdgeInsets.symmetric(horizontal: 24);
    final compactHeader =
        viewport.width < 520 || MediaQuery.textScalerOf(context).scale(14) > 16;

    // 搜索和选区操作共用吸顶栏，高度跟随控件实际尺寸。
    Widget buildContent({
      required List<Widget> controls,
      required Widget toolbar,
      required Widget cards,
    }) => CustomScrollView(
      key: const ValueKey('recycle-agent-list-scroll'),
      primary: false,
      shrinkWrap: true,
      semanticChildCount: entries.length,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: contentInset,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: controls,
            ),
          ),
        ),
        StoragePinnedToolbar(theme: theme, child: toolbar),
        SliverPadding(padding: contentInset, sliver: cards),
      ],
    );

    final searchField = CardSelectionTarget<String>(
      selection: multi,
      child: DesktopCardSelectionTarget(
        child: SettingSearchField(
          key: searchFieldKey,
          theme: theme,
          controller: search,
          // 与弹窗底色分层：浅色/纸张使用 control，深色使用 secondary。
          backgroundColor: theme.adaptiveColor(
            dark: theme.secondary,
            light: theme.control,
          ),
          hintText: l.agentRecycleSearch,
          onChanged: (_) => setState(() {}),
          onClear: () => setState(search.clear),
        ),
      ),
    );
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final allVisibleSelected =
        _visibleIds.isNotEmpty &&
        _visibleIds.every(selection.selected.contains);
    final canRangeSelect = selection.canSelectRange(_visibleIds);
    final batchActions = DesktopCardSelectionTarget(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppActionButton.compact(
            theme: theme,
            label: zh ? '取消' : 'Cancel',
            onPressed: () => setState(selection.clear),
          ),
          const SizedBox(width: 6),
          AppActionButton.compact(
            theme: theme,
            label: zh ? '区间选择' : 'Select range',
            onPressed: canRangeSelect
                ? () => setState(() => selection.selectRange(_visibleIds))
                : null,
          ),
          const SizedBox(width: 6),
          AppActionButton.compact(
            theme: theme,
            label: allVisibleSelected
                ? (zh ? '取消全选' : 'Deselect all')
                : (zh ? '全选' : 'Select all'),
            onPressed: _visibleIds.isEmpty
                ? null
                : () => setState(() {
                    if (allVisibleSelected) {
                      selection.clear();
                    } else {
                      selection.selectAll(_visibleIds);
                    }
                  }),
          ),
          const SizedBox(width: 6),
          AppActionButton.compact(
            key: const ValueKey('recycle-restore-selected'),
            theme: theme,
            label: '${l.agentRecycleRestore} (${selection.selected.length})',
            onPressed: disabled
                ? null
                : () => restore(workspace, selection.selected.toSet()),
          ),
          const SizedBox(width: 6),
          AppActionButton.compact(
            key: const ValueKey('recycle-delete-selected'),
            theme: theme,
            label: '${l.agentRecycleDelete} (${selection.selected.length})',
            destructive: true,
            onPressed: disabled
                ? null
                : () => delete(workspace, selection.selected),
          ),
        ],
      ),
    );
    final bulkActionsDisabled = disabled || multi.active || snapshot.entries.isEmpty;
    final bulkActions = DesktopCardSelectionTarget(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppActionButton(
            key: const ValueKey('recycle-restore-all'),
            theme: theme,
            label: l.agentRecycleRestoreAll,
            surfaceColor: theme.primary,
            fontSize: 12,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            onPressed: bulkActionsDisabled
                ? null
                : () => restore(workspace, {
                    for (final entry in snapshot.entries) entry.id,
                  }, all: true),
          ),
          const SizedBox(width: 8),
          AppActionButton(
            key: const ValueKey('recycle-empty-all'),
            theme: theme,
            label: l.agentRecycleEmptyAction,
            destructive: true,
            fontSize: 12,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            onPressed: bulkActionsDisabled ? null : () => empty(workspace),
          ),
        ],
      ),
    );
    return DesktopCardSelectionRegion(
      focusNode: selectionFocus,
      selection: selection,
      ids: _visibleIds,
      enabled: !disabled && !multi.active,
      onChanged: () => setState(() {}),
      onDelete: disabled ? null : () => delete(workspace, selection.selected),
      child: AppDialog(
        constraints: const BoxConstraints(maxWidth: dialogWidth),
        theme: theme,
        title: l.agentRecycleBin,
        titleTrailing: compactHeader ? null : bulkActions,
        contentPadding: const EdgeInsets.fromLTRB(0, 20, 0, 24),
        content: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: dialogWidth,
            maxWidth: dialogWidth,
            maxHeight: (viewport.height * .65).clamp(180.0, 640.0),
          ),
          child: ScrollbarTheme(
            data: ScrollbarTheme.of(context).copyWith(
              crossAxisMargin: AppScrollBehavior.scrollbarEdgeInset,
              mainAxisMargin: AppScrollBehavior.scrollbarEdgeInset,
            ),
            child: buildContent(
              controls: [
                if (compactHeader) ...[
                  Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(fit: BoxFit.scaleDown, child: bulkActions),
                  ),
                  const SizedBox(height: 12),
                ],
                Text(
                  l.agentRecycleRestoreHint,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: theme.textColorSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  l.agentRecycleRetention,
                  style: TextStyle(fontSize: 13, color: theme.textColorPrimary),
                ),
                const SizedBox(height: 8),
                SettingSelect<int>(
                  theme: theme,
                  surfaceColor: AppDialogStyle.backgroundColor(theme),
                  value: workspace.recycleRetentionDays,
                  items: [
                    for (final pair in [
                      (7, l.agentRecycleDays7),
                      (30, l.agentRecycleDays30),
                      (90, l.agentRecycleDays90),
                      (0, l.agentRecycleNever),
                    ])
                      DropdownMenuItem(value: pair.$1, child: Text(pair.$2)),
                  ],
                  onChanged: disabled
                      ? null
                      : (days) async {
                          if (days == null ||
                              days == workspace.recycleRetentionDays) {
                            return;
                          }
                          final expires =
                              days != 0 &&
                              workspace.recycledAgents.any(
                                (e) => !e.deletedAt
                                    .add(Duration(days: days))
                                    .isAfter(DateTime.now()),
                              );
                          if (expires &&
                              !await showAppConfirmation(
                                constraints: const BoxConstraints(
                                  maxWidth: 440,
                                ),
                                context: context,
                                theme: theme,
                                actionKey: 'recycle-retention',
                                destructive: true,
                                title: l.agentRecycleRetention,
                                description: l.agentRecycleRetentionConfirm,
                                confirmLabel: l.agentRecycleDelete,
                              )) {
                            return;
                          }
                          if (mounted) {
                            await run(
                              () => workspace.setRecycleRetentionDays(days),
                            );
                          }
                        },
                ),
                if (error != null)
                  Text(
                    '$error',
                    style: TextStyle(color: theme.textColorSecondary),
                  ),
                const SizedBox(height: 8),
              ],
              toolbar: multi.active
                  ? LayoutBuilder(
                      builder: (context, constraints) {
                        final bar = CardSelectionBar<String>(
                          selection: multi,
                          theme: theme,
                          inline: true,
                          deleteLabel: l.agentRecycleDelete,
                          onDelete: disabled
                              ? null
                              : () => delete(workspace, multi.selected),
                          onRestore: disabled
                              ? null
                              : () => restore(workspace, multi.selected),
                        );
                        if (constraints.maxWidth < 700) {
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              searchField,
                              const SizedBox(height: 6),
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: bar,
                              ),
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: searchField),
                            const SizedBox(width: 8),
                            bar,
                          ],
                        );
                      },
                    )
                  : selection.selected.isEmpty
                  ? searchField
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        searchField,
                        const SizedBox(height: 6),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: batchActions,
                          ),
                        ),
                      ],
                    ),
              cards: SuperSliverList.builder(
                delayPopulatingCacheArea: false,
                itemCount: entries.isEmpty ? 1 : entries.length,
                itemBuilder: (context, index) {
                  if (entries.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        l.agentRecycleEmpty,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.5,
                          color: theme.textColorSecondary,
                        ),
                      ),
                    );
                  }
                  final entry = entries[index];
                  final item = DesktopCardSelectionMenu(
                      key: ValueKey(entry.id),
                      id: entry.id,
                      theme: theme,
                      extraItems: disabled
                          ? null
                          : (close) => [
                              RightClickMenuItem(
                                key: ValueKey('recycle-restore-${entry.id}'),
                                label: l.agentRecycleRestore,
                                icon: Symbols.restore_from_trash,
                                onTap: () {
                                  close();
                                  restore(workspace, {entry.id});
                                },
                              ),
                              RightClickMenuItem(
                                key: ValueKey('recycle-multi-${entry.id}'),
                                showDivider: true,
                                label: Localizations.localeOf(context).languageCode == 'zh' ? '多选' : 'Multi-select',
                                icon: Symbols.select_all_rounded,
                                onTap: () { close(); _startSelection(entry.id); },
                              ),
                              RightClickMenuItem(
                                key: ValueKey('recycle-delete-${entry.id}'),
                                label: l.agentRecycleDelete,
                                icon: Symbols.delete,
                                onTap: () { close(); delete(workspace, [entry.id]); },
                              ),
                            ],
                      child: Semantics(
                        selected: selection.selected.contains(entry.id),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onLongPress: disabled ? null : () => _startSelection(entry.id),
                          onTap: disabled
                              ? null
                              : () {
                                  final modifiers =
                                      AppShortcutModifiers.instance;
                                  final focused =
                                      FocusManager.instance.primaryFocus != null;
                                  final control =
                                      focused && modifiers.isPrimaryPressed;
                                  final shift =
                                      focused && modifiers.isShiftPressed;
                                  if (!control &&
                                      !shift &&
                                      selection.selected.isEmpty) {
                                    return;
                                  }
                                  selectionFocus.requestFocus();
                                  setState(
                                    () => selection.select(
                                      entry.id,
                                      _visibleIds,
                                      control: control,
                                      shift: shift,
                                    ),
                                  );
                                },
                          child: _RecycleCardSurface(
                            cardKey: ValueKey('recycle-agent-card-${entry.id}'),
                            theme: theme,
                            baseColor: cardSurface,
                            selected: selection.selected.contains(entry.id),
                            enabled: !disabled,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          entry.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: theme.textColorPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '${l.aiTopologyTaskId}: ${entry.id} · ${remainingTime(workspace.recycleExpiry(entry))}',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: theme.textColorTertiary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  AppActionButton(
                                    theme: theme,
                                    label: l.agentRecycleRestore,
                                    surfaceColor: cardSurface,
                                    backgroundColor: restoreBackground,
                                    fontSize: 12,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 7,
                                    ),
                                    onPressed: disabled
                                        ? null
                                        : () => restore(workspace, {entry.id}),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: multi.active
                        ? SelectableCard<String>(
                            selection: multi,
                            id: entry.id,
                            theme: theme,
                            enabled: !disabled,
                            child: item,
                          )
                        : item,
                  );
                },
              ),
            ),
          ),
        ),
        actions: [
          DesktopCardSelectionTarget(
            child: AppActionButton.dialog(
              theme: theme,
              label: l.close,
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecycleCardSurface extends StatefulWidget {
  const _RecycleCardSurface({
    required this.cardKey,
    required this.theme,
    required this.baseColor,
    required this.selected,
    required this.enabled,
    required this.child,
  });

  final Key cardKey;
  final AppTheme theme;
  final Color baseColor;
  final bool selected;
  final bool enabled;
  final Widget child;

  @override
  State<_RecycleCardSurface> createState() => _RecycleCardSurfaceState();
}

class _RecycleCardSurfaceState extends State<_RecycleCardSurface> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 167),
        curve: Curves.fastOutSlowIn,
        key: widget.cardKey,
        decoration: BoxDecoration(
          color: _hovered && widget.enabled
              ? widget.theme.interactionHoverColor(widget.baseColor)
              : widget.baseColor,
          border: Border.all(
            color: widget.selected
                ? widget.theme.basePrimary
                : Colors.transparent,
            width: 1,
          ),
          borderRadius: AppCornerRadius.mediumCard,
        ),
        child: widget.child,
      ),
    );
  }
}
