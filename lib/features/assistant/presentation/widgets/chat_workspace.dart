import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../core/storage/preferences.dart';
import '../../../../core/theme/provider.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/title_bar_icon_button.dart';
import '../../state/provider.dart';
import 'process_terminal.dart';
import 'workspace_changes.dart';
import 'workspace_outline.dart';

/// 聊天与工作区共享数据：主画布左侧为微缩对话刻度轨，右侧为按需展开的「审阅 / 终端 + 后台与最新任务」面板。
class ChatWorkspace extends StatefulWidget {
  const ChatWorkspace({
    super.key,
    required this.assistant,
    required this.theme,
    this.header,
    this.onJumpToMessage,
    this.activeTurnId,
    required this.child,
  });

  final AiAssistantProvider assistant;
  final AppTheme theme;
  final Widget? header;
  final ValueChanged<String>? onJumpToMessage;
  final ValueListenable<String?>? activeTurnId;
  final Widget child;

  @override
  State<ChatWorkspace> createState() => _ChatWorkspaceState();
}

class _ChatWorkspaceState extends State<ChatWorkspace> {
  static const _widthKey = 'assistantWorkspaceWidth';

  final _selected = ValueNotifier<String?>(null);
  final _bucket = PageStorageBucket();
  bool _open = false;
  bool _full = false;
  int _tab = 0; // 0: 审阅, 1: 终端
  double _width = 0;
  String? _reviewMessageId;
  String? _reviewFilePath;
  bool _showAllReview = false;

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
      _reviewMessageId = null;
      _reviewFilePath = null;
      _showAllReview = false;
    }
  }

  @override
  void dispose() {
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
    _full = false;
  });

  bool _onOpenTerminal(WorkspaceOpenTerminal event) {
    event.accept();
    _selected.value = event.terminalId;
    setState(() {
      _open = true;
      _tab = 1;
    });
    return true;
  }

  bool _onOpenReview(WorkspaceOpenReview event) {
    event.accept();
    setState(() {
      _open = true;
      _tab = 0;
      _reviewMessageId = event.messageId;
      _reviewFilePath = event.filePath;
      _showAllReview = false;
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
            surfaceColor: id == 'open'
                ? widget.theme.secondary
                : widget.theme.tertiary,
            backgroundColor: id == 'open'
                ? widget.theme.secondary
                : widget.theme.tertiary,
            size: 30,
            iconSize: 18,
            icon: icon,
            onPressed: action,
          ),
        ),
      );

  Widget _panel(bool narrow) {
    final theme = widget.theme;
    final labels = _zh ? ['审阅', '终端'] : ['Review', 'Terminal'];
    final accent = Theme.of(context).colorScheme.primary;
    return Material(
      key: const ValueKey('workspace-panel'),
      color: theme.tertiary,
      child: Column(
        children: [
          SizedBox(
            height: 42,
            child: Row(
              children: [
                const SizedBox(width: 6),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (var i = 0; i < labels.length; i++)
                          Semantics(
                            selected: _tab == i,
                            button: true,
                            child: InkWell(
                              key: ValueKey('workspace-tab-$i'),
                              mouseCursor: SystemMouseCursors.click,
                              onTap: () => setState(() => _tab = i),
                              child: Container(
                                height: 42,
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      width: 2,
                                      color: _tab == i
                                          ? accent
                                          : const Color(0x00000000),
                                    ),
                                  ),
                                ),
                                child: Text(
                                  labels[i],
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: _tab == i
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    color: _tab == i
                                        ? accent
                                        : theme.textColorSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (!narrow)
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
          ColoredBox(
            color: theme.dividerColor,
            child: const SizedBox(height: 1, width: double.infinity),
          ),
          Expanded(
            child: PageStorage(
              bucket: _bucket,
              child: KeyedSubtree(
                key: PageStorageKey((widget.assistant, _tab)),
                child: _tab == 1
                    ? WorkspaceTerminals(
                        assistant: widget.assistant,
                        theme: context.read<ThemeProvider>(),
                        selected: _selected,
                      )
                    : WorkspaceChanges(
                        assistant: widget.assistant,
                        theme: theme,
                        filterMessageId: _reviewMessageId,
                        initialFilePath: _reviewFilePath,
                        showAll: _showAllReview,
                        onClearFilter: () => setState(() {
                          _reviewMessageId = null;
                          _reviewFilePath = null;
                          _showAllReview = true;
                        }),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<WorkspaceOpenTerminal>(
        onNotification: _onOpenTerminal,
        child: NotificationListener<WorkspaceOpenReview>(
          onNotification: _onOpenReview,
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
              final inset = _open && !overlay ? width : 0.0;
              return Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    right: inset,
                    child: ExcludeFocus(
                      excluding: _open && overlay,
                      child: TickerMode(
                        enabled: !(_open && overlay),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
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
                                        activeTurnId: widget.activeTurnId,
                                        onJumpToMessage: (id) =>
                                            widget.onJumpToMessage?.call(id),
                                      ),
                                    ),
                                  ),
                                  if (!_open)
                                    Positioned(
                                      top: 6,
                                      right: 8,
                                      child: _button(
                                        'open',
                                        _zh ? '展开工作区' : 'Open workspace',
                                        Symbols.right_panel_open_rounded,
                                        () => setState(() => _open = true),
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
                  if (_open)
                    Positioned(
                      top: 0,
                      bottom: 0,
                      right: 0,
                      width: overlay ? total : width,
                      child: _panel(narrow),
                    ),
                  if (inset > 0)
                    Positioned(
                      top: 0,
                      bottom: 0,
                      right: inset - 4,
                      width: 8,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.resizeColumn,
                        child: GestureDetector(
                          key: const ValueKey('workspace-divider'),
                          behavior: HitTestBehavior.opaque,
                          onDoubleTap: () {
                            setState(() => _width = 0);
                            _saveWidth();
                          },
                          onHorizontalDragUpdate: (event) => setState(
                            () => _width =
                                ((_width == 0
                                            ? width
                                            : _width.clamp(320.0, limit)) -
                                        event.delta.dx)
                                    .clamp(320.0, limit),
                          ),
                          onHorizontalDragEnd: (_) => _saveWidth(),
                          child: Center(
                            child: ColoredBox(
                              color: widget.theme.dividerColor,
                              child: const SizedBox(
                                width: 1,
                                height: double.infinity,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      );
}
