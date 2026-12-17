import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../core/storage/preferences.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/theme/provider.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/menu_item_surface.dart';
import '../../../../core/widgets/title_bar_icon_button.dart';
import '../../../../core/widgets/workspace_toggle.dart';
import '../../state/provider.dart';
import 'chat_bottom_fade.dart';
import 'process_terminal.dart';
import 'task_flow_dialog.dart';
import 'workspace_changes.dart';
import 'workspace_outline.dart';

/// 从底部计划栏或快捷入口通知右侧工作区展开「计划」标签页。
class WorkspaceOpenTasks extends Notification {
  bool handled = false;
  void accept() => handled = true;
}

/// 聊天与工作区共享数据：主画布左侧为微缩对话刻度轨，右侧为按需展开的「审阅 / 终端 + 后台与最新任务」面板。
class ChatWorkspace extends StatefulWidget {
  const ChatWorkspace({
    super.key,
    required this.assistant,
    required this.theme,
    this.header,
    this.onJumpToMessage,
    this.onJumpToChanges,
    this.onEditQueued,
    this.activeTurnId,
    required this.child,
  });

  final AiAssistantProvider assistant;
  final AppTheme theme;
  final Widget? header;
  final ValueChanged<String>? onJumpToMessage;
  final ValueChanged<String>? onJumpToChanges;
  final ValueChanged<String>? onEditQueued;
  final ValueListenable<String?>? activeTurnId;
  final Widget child;

  @override
  State<ChatWorkspace> createState() => _ChatWorkspaceState();
}

class _ChatWorkspaceState extends State<ChatWorkspace> {
  static const _widthKey = 'assistantWorkspaceWidth';

  final _selected = ValueNotifier<String?>(null);
  final _bucket = PageStorageBucket();
  WorkspaceToggle? _host;
  bool _visible = false;
  bool _open = false;

  void _toggle() {
    if (!mounted || !_visible) return;
    if (_open) {
      _close();
    } else {
      setState(() => _open = true);
      _syncButton(_host);
    }
  }

  void _syncButton(WorkspaceToggle? host) {
    if (host == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _visible && _host == host) {
        host.value = (open: _open, toggle: _toggle);
      } else if (host.value?.toggle == _toggle) {
        host.value = null;
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final previous = _host;
    _host = context.read<WorkspaceToggle?>();
    _visible = TickerMode.valuesOf(context).enabled;
    if (previous != _host) _syncButton(previous);
    _syncButton(_host);
  }

  bool _full = false;
  int _tab = 2; // 0: 审阅, 1: 终端, 2: 任务, 3: 计划
  String? _focusPlanId;
  int _planRequest = 0;

  void _selectTab(int tab, {String? planId}) {
    _tab = tab;
    _focusPlanId = planId;
    if (planId != null) _planRequest++;
  }

  void _openPlan(String id) => setState(() => _selectTab(3, planId: id));

  double _width = 0;
  double _dragOrigin = 0;
  double? _dragWidth;
  bool _snap = false;

  void _finishDrag() {
    setState(() => _dragWidth = null);
    _saveWidth();
  }

  void _resize(double x, double limit) {
    // 和左栏一样，以未钳制的总位移判断折叠，方向相反。
    final raw = _dragOrigin - x;
    final show = raw >= 120;
    setState(() {
      if (show) _width = raw.clamp(320.0, limit);
      _dragWidth = show ? _width : 0;
      if (_open != show) {
        _open = show;
        if (!show) _focusPlanId = null;
        _snap = true;
        _syncButton(_host);
      } else if (show) {
        _snap = false;
      }
    });
  }

  String? _reviewMessageId;
  String? _reviewFilePath;
  bool _showAllReview = true;

  bool get _zh => Localizations.localeOf(context).languageCode == 'zh';

  @override
  void initState() {
    super.initState();
    _width =
        context.read<AppPreferences?>()?.doubleValue(_widthKey, 0, 0, 4096) ??
        0;
  }

  @override
  void didUpdateWidget(ChatWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assistant != widget.assistant) {
      _selected.value = null;
      _focusPlanId = null;
      _reviewMessageId = null;
      _reviewFilePath = null;
      _showAllReview = true;
    }
  }

  @override
  void dispose() {
    _syncButton(_host);
    _selected.dispose();
    super.dispose();
  }

  void _saveWidth() => context.read<AppPreferences?>()?.setValue(
    _widthKey,
    _width,
    notify: false,
  );

  void _close() => setState(() {
    _open = false;
    _focusPlanId = null;
    _syncButton(_host);
    _full = false;
  });

  bool _onOpenTerminal(WorkspaceOpenTerminal event) {
    event.accept();
    _selected.value = event.terminalId;
    setState(() {
      _open = true;
      _syncButton(_host);
      _selectTab(1);
    });
    return true;
  }

  bool _onOpenReview(WorkspaceOpenReview event) {
    event.accept();
    setState(() {
      _open = true;
      _syncButton(_host);
      _selectTab(0);
      _reviewMessageId = event.messageId;
      _reviewFilePath = event.filePath;
      _showAllReview = true;
    });
    return true;
  }

  bool _onOpenTasks(WorkspaceOpenTasks event) {
    event.accept();
    setState(() {
      _open = true;
      _syncButton(_host);
      _selectTab(3);
    });
    return true;
  }

  Widget _button(String id, String label, IconData icon, VoidCallback action) =>
      AppTooltip(
        message: label,
        child: Semantics(
          label: label,
          button: true,
          child: TitleBarIconButton(
            key: ValueKey('workspace-$id'),
            theme: widget.theme,
            isFocused: true,
            surfaceColor: widget.theme.primary,
            backgroundColor: id == 'open'
                ? Colors.transparent
                : widget.theme.primary,
            hoverColor: id == 'open' ? widget.theme.primary : null,
            size: 28,
            iconSize: 18,
            icon: icon,
            onPressed: action,
          ),
        ),
      );

  Widget _panel(bool narrow) {
    final theme = widget.theme;
    final labels = _zh
        ? ['审阅', '终端', '任务', '计划']
        : ['Review', 'Terminal', 'Tasks', 'Plans'];
    const order = [2, 3, 0, 1];
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
    const labelStyle = TextStyle(fontSize: 13, fontWeight: FontWeight.w500);
    // Reserve the selected weight so switching tabs never shifts the row.
    double tabWidth(String label) {
      final painter = TextPainter(
        text: TextSpan(
          text: label,
          style: DefaultTextStyle.of(context).style.merge(labelStyle),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final width = painter.width.ceilToDouble();
      painter.dispose();
      return width;
    }

    final textWidths = labels.map(tabWidth).toList();
    final background = Color.alphaBlend(
      theme.secondary.withValues(alpha: .6),
      theme.primary,
    );
    return Material(
      key: const ValueKey('workspace-panel'),
      color: theme.primary,
      child: Column(
        children: [
          SizedBox(
            height: 48,
            child: Row(
              children: [
                const SizedBox(width: 12),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final normal = textWidths
                          .map((w) => math.max(50.0, w + 20))
                          .toList();
                      final compact = textWidths
                          .map((w) => math.max(38.0, w + 12))
                          .toList();
                      double total(List<double> sizes, double gap) =>
                          6 +
                          gap * (sizes.length - 1) +
                          sizes.reduce((a, b) => a + b);
                      final full = total(normal, 4);
                      final squeeze =
                          ((full - constraints.maxWidth) /
                                  (full - total(compact, 2)))
                              .clamp(0.0, 1.0);
                      final gap = 4 - 2 * squeeze;
                      final widths = [
                        for (final i in normal.indexed)
                          i.$2 + (compact[i.$1] - i.$2) * squeeze,
                      ];
                      final start = order
                          .takeWhile((i) => i != _tab)
                          .fold<double>(
                            0,
                            (offset, i) => offset + widths[i] + gap,
                          );
                      return Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Container(
                            key: const ValueKey('workspace-tabs'),
                            height: 38,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: background,
                              borderRadius: AppCornerRadius.settingsPanel,
                            ),
                            child: Stack(
                              children: [
                                AnimatedPositionedDirectional(
                                  start: start,
                                  top: 0,
                                  bottom: 0,
                                  width: widths[_tab],
                                  duration: duration,
                                  curve: Curves.easeInOutCubic,
                                  child: DecoratedBox(
                                    key: const ValueKey(
                                      'workspace-tab-indicator',
                                    ),
                                    decoration: BoxDecoration(
                                      color: theme.adaptiveColor(
                                        dark: theme.primary,
                                        light: theme.popupSurfaceColor,
                                      ),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Color(0x14000000),
                                          blurRadius: 3,
                                          offset: Offset(0, 1),
                                        ),
                                      ],
                                      borderRadius:
                                          AppCornerRadius.actionButton,
                                    ),
                                  ),
                                ),
                                Row(
                                  spacing: gap,
                                  children: [
                                    for (final i in order)
                                      MenuItemSurface(
                                        key: ValueKey('workspace-tab-$i'),
                                        theme: theme,
                                        isSelected: _tab == i,
                                        onPressed: () =>
                                            setState(() => _selectTab(i)),
                                        backgroundColor: Colors.transparent,
                                        hoverColor: Colors.transparent,
                                        highlightColor: Colors.transparent,
                                        splashColor: Colors.transparent,
                                        selectedColor: Colors.transparent,
                                        borderRadius:
                                            AppCornerRadius.actionButton,
                                        child: Semantics(
                                          selected: _tab == i,
                                          button: true,
                                          child: Container(
                                            width: widths[i],
                                            alignment: Alignment.center,
                                            child: Builder(
                                              builder: (context) {
                                                final hovered =
                                                    MenuItemSurface.isHoveredOf(
                                                      context,
                                                    );
                                                // Animate interaction only; theme colors must follow the current frame even when tickers were muted.
                                                return TweenAnimationBuilder<
                                                  double
                                                >(
                                                  tween: Tween(
                                                    end: _tab == i || hovered
                                                        ? 1.0
                                                        : 0.0,
                                                  ),
                                                  duration: duration,
                                                  curve: Curves.easeInOutCubic,
                                                  builder:
                                                      (
                                                        context,
                                                        emphasis,
                                                        child,
                                                      ) => DefaultTextStyle.merge(
                                                        style: labelStyle.copyWith(
                                                          fontWeight: _tab == i
                                                              ? FontWeight.w500
                                                              : FontWeight.w400,
                                                          color: Color.lerp(
                                                            theme
                                                                .textColorSecondary,
                                                            theme
                                                                .textColorPrimary,
                                                            emphasis,
                                                          ),
                                                        ),
                                                        child: child!,
                                                      ),
                                                  child: Text(
                                                    labels[i],
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 6),
                if (!narrow) ...[
                  _button(
                    'maximize',
                    _full
                        ? (_zh ? '还原工作区' : 'Restore workspace')
                        : (_zh ? '最大化工作区' : 'Maximize workspace'),
                    _full
                        ? Symbols.close_fullscreen_rounded
                        : Symbols.open_in_full_rounded,
                    () => setState(() => _full = !_full),
                  ),
                  const SizedBox(width: 6),
                ],
                _button(
                  'close',
                  _zh ? '收起工作区' : 'Close workspace',
                  Symbols.close_rounded,
                  _close,
                ),
                const SizedBox(width: 6),
              ],
            ),
          ),
          Expanded(
            child: ChatBottomFade(
              backgroundColor: theme.primary,
              topFadeHeight: chatTopFadeHeight,
              fadeHeight: 0,
              child: PageStorage(
                bucket: _bucket,
                child: AnimatedSwitcher(
                  key: const ValueKey('workspace-page-switcher'),
                  duration: duration,
                  layoutBuilder: (current, previous) => Stack(
                    fit: StackFit.expand,
                    children: [
                      for (final page in previous)
                        IgnorePointer(key: page.key, child: page),
                      if (current != null)
                        IgnorePointer(
                          key: current.key,
                          ignoring: false,
                          child: current,
                        ),
                    ],
                  ),
                  child: KeyedSubtree(
                    key: PageStorageKey((widget.assistant, _tab)),
                    child: switch (_tab) {
                      1 => WorkspaceTerminals(
                        assistant: widget.assistant,
                        theme: context.read<ThemeProvider>(),
                        selected: _selected,
                      ),
                      2 || 3 => WorkspaceTasks(
                        // Do not restore an earlier scroll offset for a new jump.
                        key: _focusPlanId == null
                            ? null
                            : PageStorageKey(_planRequest),
                        plansOnly: _tab == 3,
                        onOpenPlan: _openPlan,
                        focusPlanId: _focusPlanId,
                        onJumpToMessage: widget.onJumpToMessage,
                        onEditQueued: widget.onEditQueued,
                        assistant: widget.assistant,
                        theme: theme,
                      ),
                      _ => WorkspaceChanges(
                        assistant: widget.assistant,
                        theme: theme,
                        filterMessageId: _reviewMessageId,
                        initialFilePath: _reviewFilePath,
                        showAll: _showAllReview,
                        onJumpToMessage:
                            widget.onJumpToChanges ?? widget.onJumpToMessage,
                        onClearFilter: () => setState(() {
                          _reviewMessageId = null;
                          _reviewFilePath = null;
                          _showAllReview = true;
                        }),
                      ),
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(
    BuildContext context,
  ) => NotificationListener<WorkspaceOpenTerminal>(
    onNotification: _onOpenTerminal,
    child: NotificationListener<WorkspaceOpenReview>(
      onNotification: _onOpenReview,
      child: NotificationListener<WorkspaceOpenTasks>(
        onNotification: _onOpenTasks,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final total = constraints.maxWidth;
            final narrow = total < 680;
            final limit = math.max(320.0, math.min(total - 360, total * .7));
            final width = (_width == 0 ? total * .38 : _width).clamp(
              320.0,
              limit,
            );
            final overlay = _full || narrow;
            final direct = _dragWidth != null && !_snap && !overlay;
            final target = direct
                ? _dragWidth!.clamp(0.0, limit)
                : !_open
                ? 0.0
                : overlay
                ? total
                : width;
            return TweenAnimationBuilder<double>(
              tween: Tween(begin: target, end: target),
              duration: direct || MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : Duration(milliseconds: _snap ? 160 : 220),
              curve: Curves.easeInOutCubic,
              onEnd: () {
                if (_snap) setState(() => _snap = false);
              },
              builder: (context, extent, _) {
                final shown = math.min(total, extent);
                final inset = overlay ? 0.0 : math.min(shown, limit);
                final contentWidth = overlay ? total : math.max(width, shown);
                return ColoredBox(
                  color: widget.theme.primary,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Positioned.fill(
                        right: inset,
                        child: ClipRRect(
                          borderRadius: inset > 0
                              ? const BorderRadius.only(
                                  topRight: Radius.circular(10),
                                )
                              : BorderRadius.zero,
                          child: ColoredBox(
                            color: widget.theme.secondary,
                            child: ExcludeFocus(
                              excluding: _open && overlay,
                              child: TickerMode(
                                enabled: !(_open && overlay),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    ?widget.header,
                                    Expanded(
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          widget.child,
                                          Positioned(
                                            top: 48,
                                            bottom: 84,
                                            left: 4,
                                            child: Center(
                                              child: ConversationTurnRail(
                                                assistant: widget.assistant,
                                                theme: widget.theme,
                                                activeTurnId:
                                                    widget.activeTurnId,
                                                onJumpToMessage: (id) => widget
                                                    .onJumpToMessage
                                                    ?.call(id),
                                              ),
                                            ),
                                          ),
                                          if (_host == null && !_open)
                                            Positioned(
                                              top: 6,
                                              right: 8,
                                              child: _button(
                                                'open',
                                                _zh
                                                    ? '展开工作区'
                                                    : 'Open workspace',
                                                Symbols.dock_to_left,
                                                () => setState(
                                                  () => _open = true,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (shown > 0 || _open)
                        Positioned(
                          top: 0,
                          bottom: 0,
                          right: 0,
                          width: shown,
                          child: ClipRect(
                            key: const ValueKey('workspace-viewport'),
                            child: OverflowBox(
                              alignment: Alignment.centerRight,
                              minWidth: contentWidth,
                              maxWidth: contentWidth,
                              child: IgnorePointer(
                                ignoring: !_open,
                                child: ExcludeFocus(
                                  excluding: !_open,
                                  child: _panel(narrow),
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (!overlay)
                        Positioned(
                          key: const ValueKey('workspace-handle'),
                          top: 0,
                          bottom: 0,
                          right: math.max(0.0, shown - 3),
                          width: 6,
                          child: MouseRegion(
                            cursor: SystemMouseCursors.resizeLeftRight,
                            child: GestureDetector(
                              key: const ValueKey('workspace-divider'),
                              behavior: HitTestBehavior.translucent,
                              onDoubleTap: () {
                                setState(() => _width = 0);
                                _saveWidth();
                              },
                              onHorizontalDragDown: (event) {
                                _dragOrigin = shown + event.globalPosition.dx;
                                setState(() {
                                  _dragWidth = shown;
                                  _snap = false;
                                });
                              },
                              onHorizontalDragUpdate: (event) =>
                                  _resize(event.globalPosition.dx, limit),
                              onHorizontalDragEnd: (_) => _finishDrag(),
                              onHorizontalDragCancel: _finishDrag,
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    ),
  );
}
