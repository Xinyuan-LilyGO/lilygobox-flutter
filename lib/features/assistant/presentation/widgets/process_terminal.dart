import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/rendering.dart'
    show RenderAbstractViewport, RenderIgnorePointer, ScrollDirection;
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/theme/provider.dart';
import '../../../../core/widgets/app_scroll_behavior.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../data/local_process_runner.dart';
import '../../domain/models.dart';
import '../../state/provider.dart';
import 'command_display.dart';

part 'workspace_terminals.dart';

/// Flutter 的通知派发不返回处理结果，工作区接收后需标记已接管。
class WorkspaceOpenTerminal extends Notification {
  WorkspaceOpenTerminal(this.terminalId);
  final String terminalId;
  bool _accepted = false;
  void accept() => _accepted = true;
}

typedef ProcessSnapshotReader = Map<String, Object?>? Function(
  String id,
  int cursor,
);

/// 游标对应原始输出；显示缓冲独立处理跨快照的转义序列和覆盖式进度行。
class ProcessTerminalBuffer {
  static const _limit = LocalProcessRunner.maxOutputCharacters;
  final _lines = ListQueue<String>();
  final _line = ListQueue<int>();
  int _size = 0;
  bool truncated = false;
  bool _return = false;
  int _escape = 0;

  int get length => _lines.length + (_line.isEmpty ? 0 : 1);
  String operator [](int i) =>
      i < _lines.length ? _lines.elementAt(i) : String.fromCharCodes(_line);
  String get text => [..._lines, String.fromCharCodes(_line)].join('\n');

  void add(String chunk, {bool reset = false}) {
    if (reset) {
      _lines.clear();
      _line.clear();
      _size = _escape = 0;
      _return = false;
      truncated = true;
    }
    for (final c in chunk.runes) {
      if (_escape != 0) {
        // CSI、OSC 及其字符串终止符可能分散在多次读取中。
        switch (_escape) {
          case 1:
            _escape = switch (c) {
              91 => 2,
              93 || 80 || 94 || 95 => 3,
              40 || 41 => 5,
              _ => 0,
            };
          case 2:
            if (c >= 64 && c <= 126) {
              if (c == 75 && _return) _clearLine();
              _escape = 0;
            }
          case 3:
          case 4:
            _escape = c == 7 || (_escape == 4 && c == 92)
                ? 0
                : c == 27
                ? 4
                : 3;
          default:
            _escape = 0;
        }
        continue;
      }
      if (c == 27) {
        _escape = 1;
      } else if (c == 13) {
        _return = true;
      } else if (c == 10) {
        _lines.add(String.fromCharCodes(_line));
        _line.clear();
        _return = false;
        _size++;
      } else if (c == 8 && _line.isNotEmpty) {
        _size -= _line.removeLast() > 65535 ? 2 : 1;
      } else if (c == 9 || (c >= 32 && c != 127)) {
        if (_return) _clearLine();
        _line.add(c);
        _size += c > 65535 ? 2 : 1;
      }
      while (_size > _limit) {
        truncated = true;
        if (_lines.isNotEmpty) {
          _size -= _lines.removeFirst().length + 1;
        } else {
          _size -= _line.removeFirst() > 65535 ? 2 : 1;
        }
      }
    }
  }

  void _clearLine() {
    _size -= _line.fold<int>(0, (size, c) => size + (c > 65535 ? 2 : 1));
    _line.clear();
    _return = false;
  }
}

class ProcessTerminal extends StatefulWidget {
  const ProcessTerminal({
    super.key,
    required this.id,
    required this.initial,
    required this.read,
    required this.theme,
    this.large = false,
    this.embedded = false,
    this.workingDirectory,
  });
  final String id;
  final Map<String, Object?> initial;
  final ProcessSnapshotReader read;
  final AppTheme theme;
  final bool large;
  final bool embedded;
  final String? workingDirectory;

  @override
  State<ProcessTerminal> createState() => _ProcessTerminalState();
}

class _ProcessTerminalState extends State<ProcessTerminal> {
  final _scroll = ScrollController();
  final _buffer = ProcessTerminalBuffer();
  Timer? _timer;
  int _cursor = 0;
  bool _paused = false;
  bool _dialog = false;
  bool _visible = false;
  bool _history = false;
  bool _copied = false;
  Map<String, Object?>? _snapshot;
  bool get _live =>
      !_history && (_snapshot == null || _snapshot!['running'] == true);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible == _visible) return;
    _visible = visible;
    _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _schedule() {
    _timer?.cancel();
    if (!_visible || _paused || _dialog || !_live) return;
    // 先完成布局，再检查过程详情和聊天记录两层视口；离屏时不读快照、不触发重建。
    void refresh() {
      if (!_inViewport()) return;
      if (_read()) setState(() {});
      if (!_live) _timer?.cancel();
    }

    final timer = _timer = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => refresh(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (timer.isActive) refresh();
    });
  }

  bool _inViewport() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    var bounds = box.paintBounds;
    for (var node = box.parent; node != null; node = node.parent) {
      if (node is RenderIgnorePointer && node.ignoring) return false;
      if (node is RenderAbstractViewport) {
        final transform = box.getTransformTo(node);
        if (transform.determinant() == 0) return false;
        bounds = bounds.intersect(
          MatrixUtils.inverseTransformRect(transform, node.paintBounds),
        );
        if (bounds.isEmpty) return false;
      }
    }
    return !bounds.isEmpty;
  }

  bool _read() {
    final previous = _snapshot;
    final data = widget.read(widget.id, _cursor);
    if (data == null || data['process_id'] != widget.id) {
      _history = true;
      if (previous != null) return true;
    }
    final current = _history ? widget.initial : data!;
    final output = current['output'] as String? ?? '';
    _cursor = current['output_cursor'] as int? ?? _cursor + output.length;
    _snapshot = current;
    if (output.isNotEmpty || current['output_truncated'] == true) {
      _buffer.add(output, reset: current['output_truncated'] == true);
      _copied = false;
      _follow();
      return true;
    }
    return previous == null ||
        [
          'running',
          'exit_code',
          'timed_out',
          'stopped',
        ].any((key) => previous[key] != current[key]);
  }

  void _follow() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_paused && _scroll.hasClients) {
        if (_scroll.position.extentAfter > 0) {
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
        }
      }
    });
  }

  void _pause(bool paused) {
    if (_paused == paused || !_live) return;
    setState(() => _paused = paused);
    _schedule();
    if (!paused) _follow();
  }

  Future<void> _expand() async {
    final request = WorkspaceOpenTerminal(widget.id)..dispatch(context);
    if (request._accepted || !mounted) return;
    _dialog = true;
    _schedule();
    final source = widget;
    try {
      await showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          backgroundColor: source.theme.primary,
          insetPadding: const EdgeInsets.all(20),
          child: SizedBox.expand(
            child: ProcessTerminal(
              id: source.id,
              initial: source.initial,
              read: source.read,
              theme: source.theme,
              large: true,
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _dialog = false);
        _schedule();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final state = _snapshot ?? widget.initial;
    final code = state['exit_code'];
    final running = state['running'] == true;
    final status = switch (state) {
      {'timed_out': true} => zh ? '已超时' : 'Timed out',
      {'stopped': true} =>
        running ? (zh ? '正在停止' : 'Stopping') : (zh ? '已停止' : 'Stopped'),
      _ when _history && running => zh ? '历史快照' : 'Saved snapshot',
      _ when _paused => zh ? '已暂停刷新' : 'Updates paused',
      _ when running => zh ? '运行中' : 'Running',
      _ => zh ? '已退出' : 'Exited',
    };
    final error = state['timed_out'] == true || (code is int && code != 0);
    final embedded = widget.embedded;
    final surface = embedded ? theme.primary : theme.secondary;
    final fgPrimary = theme.textColorPrimary;
    final fgSecondary = theme.textColorSecondary;
    final border = theme.dividerColor;
    final errorFg = Theme.of(context).colorScheme.error;
    final dir = widget.workingDirectory;
    final dirBase = dir != null && dir.isNotEmpty
        ? dir.split(RegExp(r'[/\\]')).where((s) => s.isNotEmpty).lastOrNull ?? dir
        : null;

    Widget button(String key, String label, IconData icon, VoidCallback? tap) =>
        AppTooltip(
          message: label,
          child: IconButton(
            key: ValueKey('terminal-$key'),
            constraints: const BoxConstraints.tightFor(width: 28, height: 28),
            padding: EdgeInsets.zero,
            onPressed: tap,
            color: fgSecondary,
            icon: Icon(icon, size: 15, semanticLabel: label),
          ),
        );
    final style = TextStyle(
      fontFamily: 'monospace',
      fontSize: embedded ? 13 : (widget.large ? 14 : 12),
      height: embedded ? 1.55 : 1.4,
      color: fgPrimary,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: embedded
            ? AppCornerRadius.settingsPanel
            : BorderRadius.circular(10),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: embedded ? 40 : null,
            padding: embedded
                ? const EdgeInsets.symmetric(horizontal: 12)
                : const EdgeInsets.fromLTRB(10, 4, 6, 4),
            child: Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: error
                        ? errorFg
                        : running
                        ? Theme.of(context).colorScheme.primary
                        : MaterialPalette.terminalIndicatorGreen,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          [
                            status,
                            if (code is int && !running)
                              zh ? '退出码 $code' : 'Exit $code',
                            if (_buffer.truncated) zh ? '已截断' : 'Truncated',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: embedded ? FontWeight.w500 : FontWeight.w400,
                            color: error ? errorFg : fgSecondary,
                          ),
                        ),
                      ),
                      if (embedded && dirBase != null) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: AppTooltip(
                            message: dir!,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: theme.tertiary,
                                borderRadius: AppCornerRadius.full,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Symbols.folder_rounded,
                                    size: 12,
                                    color: fgSecondary,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      dirBase,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: fgSecondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (_live)
                  button(
                    'pause',
                    _paused
                        ? (zh ? '恢复刷新' : 'Resume updates')
                        : (zh ? '暂停刷新' : 'Pause updates'),
                    _paused
                        ? Symbols.play_arrow_rounded
                        : Symbols.pause_rounded,
                    () => _pause(!_paused),
                  ),
                button(
                  'copy',
                  zh ? '复制输出' : 'Copy output',
                  _copied
                      ? Symbols.check_rounded
                      : Symbols.content_copy_rounded,
                  _buffer.length == 0
                      ? null
                      : () async {
                          final cursor = _cursor;
                          try {
                            await Clipboard.setData(
                              ClipboardData(text: _buffer.text),
                            );
                            if (mounted && cursor == _cursor) {
                              setState(() => _copied = true);
                            }
                          } on PlatformException {
                            if (context.mounted) {
                              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    zh ? '无法复制输出' : 'Could not copy output',
                                  ),
                                ),
                              );
                            }
                          }
                        },
                ),
                if (widget.large && !widget.embedded)
                  button(
                    'close',
                    MaterialLocalizations.of(context).closeButtonTooltip,
                    Symbols.close_rounded,
                    () => Navigator.pop(context),
                  )
                else if (!widget.large)
                  button(
                    'expand',
                    zh ? '展开终端' : 'Expand terminal',
                    Symbols.terminal_rounded,
                    _expand,
                  ),
              ],
            ),
          ),
          if (!embedded) Divider(height: 1, color: border),
          Flexible(
            fit: widget.large ? FlexFit.tight : FlexFit.loose,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: widget.large ? double.infinity : 160,
              ),
              child: NotificationListener<UserScrollNotification>(
                onNotification: (event) {
                  if (event.direction == ScrollDirection.forward) _pause(true);
                  return false;
                },
                child: SelectionArea(
                  onSelectionChanged: (selection) {
                    if (selection != null && selection.plainText.isNotEmpty) {
                      _pause(true);
                    }
                  },
                  child: Scrollbar(
                    controller: _scroll,
                    child: ScrollConfiguration(
                      behavior: const AppScrollBehavior(scrollbars: false),
                      child: ListView.builder(
                        key: const ValueKey('terminal-output'),
                        controller: _scroll,
                        primary: false,
                        shrinkWrap: !widget.large,
                        padding: EdgeInsets.fromLTRB(
                          embedded ? 12 : 10,
                          embedded ? 10 : 10,
                          embedded ? 12 : 10,
                          embedded ? 12 : 10,
                        ),
                        itemCount: _buffer.length == 0 ? 1 : _buffer.length,
                        itemBuilder: (_, index) => Text(
                          _buffer.length == 0
                              ? (zh ? '暂无输出' : 'No output yet')
                              : _buffer[index],
                          style: style,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
