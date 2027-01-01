import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/rendering.dart'
    show RenderAbstractViewport, RenderIgnorePointer, ScrollDirection;
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../core/storage/preferences.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/theme/provider.dart';
import '../../../../core/widgets/app_scroll_behavior.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/menu_item_surface.dart';
import '../../../../core/widgets/title_bar_icon_button.dart';
import '../../data/local_process_runner.dart';
import '../../domain/models.dart';
import '../../state/provider.dart';
import 'chat_bottom_fade.dart';
import 'command_display.dart';
import 'terminal_directory.dart';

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
typedef ProcessStopper = Future<void> Function(String id);

/// 游标对应原始输出；显示缓冲独立处理跨快照的转义序列和覆盖式进度行。
class ProcessTerminalBuffer {
  static const _limit = LocalProcessRunner.maxOutputCharacters;
  final _lines = ListQueue<String>();
  final _line = ListQueue<int>();
  final _rawLines = ListQueue<String?>();
  final _rawLine = ListQueue<int>();
  final _csi = <int>[];
  bool _hasAnsiInLine = false;
  int _size = 0;
  bool truncated = false;
  bool _return = false;
  int _escape = 0;

  int get length => _lines.length + (_line.isEmpty ? 0 : 1);
  String operator [](int i) =>
      i < _lines.length ? _lines.elementAt(i) : String.fromCharCodes(_line);
  String? rawLine(int i) => i < _rawLines.length
      ? _rawLines.elementAt(i)
      : (_hasAnsiInLine ? String.fromCharCodes(_rawLine) : null);
  String get text => [..._lines, String.fromCharCodes(_line)].join('\n');

  void add(String chunk, {bool reset = false}) {
    if (reset) {
      _lines.clear();
      _line.clear();
      _rawLines.clear();
      _rawLine.clear();
      _csi.clear();
      _hasAnsiInLine = false;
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
            if (_escape == 2) _csi.clear();
          case 2:
            _csi.add(c);
            if (c >= 64 && c <= 126) {
              if (c == 75 && _return) _clearLine();
              if (c == 109) {
                if (!_hasAnsiInLine) {
                  _rawLine.addAll(_line);
                  _hasAnsiInLine = true;
                }
                _rawLine.add(27);
                _rawLine.add(91);
                _rawLine.addAll(_csi);
              }
              _csi.clear();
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
        _rawLines.add(_hasAnsiInLine ? String.fromCharCodes(_rawLine) : null);
        _line.clear();
        _rawLine.clear();
        _hasAnsiInLine = false;
        _return = false;
        _size++;
      } else if (c == 8 && _line.isNotEmpty) {
        _size -= _line.removeLast() > 65535 ? 2 : 1;
        if (_hasAnsiInLine && _rawLine.isNotEmpty) _rawLine.removeLast();
      } else if (c == 9 || (c >= 32 && c != 127)) {
        if (_return) _clearLine();
        _line.add(c);
        if (_hasAnsiInLine) _rawLine.add(c);
        _size += c > 65535 ? 2 : 1;
      }
      while (_size > _limit) {
        truncated = true;
        if (_lines.isNotEmpty) {
          _size -= _lines.removeFirst().length + 1;
          _rawLines.removeFirst();
        } else {
          _size -= _line.removeFirst() > 65535 ? 2 : 1;
        }
      }
    }
  }

  void _clearLine() {
    _size -= _line.fold<int>(0, (size, c) => size + (c > 65535 ? 2 : 1));
    _line.clear();
    _rawLine.clear();
    _hasAnsiInLine = false;
    _return = false;
  }
}

/// 终端正文和工作区命令列表共用状态判定。启动记录不能证明进程仍在运行。
class _TerminalMeta {
  _TerminalMeta(Map<String, Object?> data, {Object? fallbackId})
    : id = switch (data['process_id'] ?? fallbackId) {
        String id => id,
        _ => '',
      },
      running = data['running'] == true,
      timedOut = data['timed_out'] == true,
      stopped = data['stopped'] == true,
      exitCode = switch (data['exit_code']) {
        int code => code,
        _ => null,
      };

  final String id;
  final bool running;
  final bool timedOut;
  final bool stopped;
  final int? exitCode;

  bool get failed => timedOut || (exitCode != null && exitCode != 0);

  Color dotColor(AppTheme theme, Color errorColor, {required bool live}) {
    if (failed) return errorColor;
    // 等待首次读取与历史快照均为中性色，不把尚未确认的状态画成警告或运行中。
    if (stopped || (running && !live)) return theme.textColorTertiary;
    return running ? theme.successColor : theme.basePrimary;
  }
}

class ProcessTerminal extends StatefulWidget {
  const ProcessTerminal({
    super.key,
    required this.id,
    required this.initial,
    required this.read,
    this.onStop,
    required this.theme,
    this.large = false,
    this.embedded = false,
    this.surfaceColor,
    this.workingDirectory,
    this.command,
  });
  final String id;
  final Map<String, Object?> initial;
  final ProcessSnapshotReader read;
  final ProcessStopper? onStop;
  final AppTheme theme;
  final bool large;
  final bool embedded;
  final Color? surfaceColor;
  final String? workingDirectory;
  final String? command;

  @override
  State<ProcessTerminal> createState() => _ProcessTerminalState();
}

class _ProcessTerminalState extends State<ProcessTerminal> {
  final _scroll = ScrollController(keepScrollOffset: false);
  final _commandScroll = ScrollController(keepScrollOffset: false);
  final _buffer = ProcessTerminalBuffer();
  Timer? _timer;
  int _cursor = 0;
  bool _paused = false;
  bool _dialog = false;
  bool _visible = false;
  bool _history = false;
  bool _copied = false;
  bool _commandCopied = false;
  bool _softWrap = false;
  bool _stopping = false;
  Timer? _copyReset;
  Timer? _commandReset;
  Map<String, Object?>? _snapshot;
  bool get _live => !_history && _snapshot?['running'] == true;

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
    _copyReset?.cancel();
    _commandReset?.cancel();
    _commandScroll.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _schedule() {
    _timer?.cancel();
    if (!_visible || _paused || _dialog || (_snapshot != null && !_live)) {
      return;
    }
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
      if (_live) _follow();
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

  Future<void> _stop() async {
    final stop = widget.onStop;
    if (stop == null || _stopping || !_live) return;
    setState(() => _stopping = true);
    try {
      final pending = stop(widget.id);
      if (mounted && _read()) setState(() {});
      await pending;
    } finally {
      if (mounted) {
        _read();
        setState(() => _stopping = false);
      }
    }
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
              onStop: source.onStop,
              theme: source.theme,
              workingDirectory: source.workingDirectory,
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
    final state = _TerminalMeta(_snapshot ?? widget.initial);
    final code = state.exitCode;
    final running = state.running;
    final status = switch (state) {
      _TerminalMeta(timedOut: true) => zh ? '已超时' : 'Timed out',
      _TerminalMeta(stopped: true) =>
        running ? (zh ? '正在停止' : 'Stopping') : (zh ? '已停止' : 'Stopped'),
      _ when running && _snapshot == null => '…',
      _ when _history && running => zh ? '历史快照' : 'Saved snapshot',
      _ when _paused => zh ? '已暂停刷新' : 'Updates paused',
      _ when running => zh ? '运行中' : 'Running',
      _ => zh ? '已退出' : 'Exited',
    };
    final surface = widget.surfaceColor ?? theme.primary;
    final fgPrimary = theme.textColorPrimary;
    final fgSecondary = theme.textColorSecondary;
    final errorFg = Theme.of(context).colorScheme.error;
    final dir = widget.workingDirectory;
    final command = widget.command;
    final hasCommand = command != null && command.isNotEmpty;
    Widget button(
      String key,
      String label,
      IconData icon,
      VoidCallback? tap, {
      bool? toggled,
    }) => AppTooltip(
      message: label,
      child: Semantics(
        label: label,
        button: true,
        toggled: toggled,
        child: TitleBarIconButton(
          key: ValueKey('terminal-$key'),
          theme: theme,
          isFocused: true,
          onPressed: tap,
          icon: icon,
          size: 25,
          iconSize: 15,
          surfaceColor: surface,
          backgroundColor: toggled == true
              ? theme.interactionHoverColor(surface)
              : surface,
          hoverColor: toggled == null
              ? theme.interactionHoverColor(surface)
              : theme.interactionSelectedColor(surface),
          iconColor: toggled == true ? fgPrimary : fgSecondary,
        ),
      ),
    );
    Widget copyButton({required bool output}) {
      final copied = output ? _copied : _commandCopied;
      return button(
        output ? 'copy' : 'copy-command',
        copied
            ? (zh ? '已复制' : 'Copied')
            : output
            ? (zh ? '复制输出' : 'Copy output')
            : (zh ? '复制命令' : 'Copy command'),
        copied ? Symbols.check_rounded : Symbols.content_copy_rounded,
        output && _buffer.length == 0
            ? null
            : () async {
                final cursor = _cursor;
                try {
                  await Clipboard.setData(
                    ClipboardData(text: output ? _buffer.text : command!),
                  );
                  if (!mounted || (output && cursor != _cursor)) return;
                  void mark(bool value) => setState(() {
                    if (output) {
                      _copied = value;
                    } else {
                      _commandCopied = value;
                    }
                  });
                  mark(true);
                  final reset = Timer(
                    const Duration(seconds: 2),
                    () => mark(false),
                  );
                  if (output) {
                    _copyReset?.cancel();
                    _copyReset = reset;
                  } else {
                    _commandReset?.cancel();
                    _commandReset = reset;
                  }
                } on PlatformException {
                  if (context.mounted) {
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                      SnackBar(content: Text(zh ? '复制失败' : 'Could not copy')),
                    );
                  }
                }
              },
      );
    }

    final style = TextStyle(
      fontFamily: 'monospace',
      fontSize: 13,
      height: 1.5,
      color: fgPrimary,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: AppCornerRadius.chatCodePanel,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Container(
                  key: const ValueKey('terminal-status-dot'),
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: state.dotColor(theme, errorFg, live: _live),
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
                              zh ? '退出码 $code' : 'Exit code $code',
                            if (_buffer.truncated) zh ? '已截断' : 'Truncated',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: state.failed ? errorFg : fgSecondary,
                          ),
                        ),
                      ),
                      if (dir != null && dir.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: TerminalDirectory(
                            directory: dir,
                            theme: theme,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (_live && !state.stopped && widget.onStop != null)
                  button(
                    'stop',
                    _stopping
                        ? (zh ? '正在停止' : 'Stopping')
                        : (zh ? '停止命令' : 'Stop command'),
                    Symbols.stop_rounded,
                    _stopping ? null : _stop,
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
                  'wrap',
                  _softWrap
                      ? (zh ? '关闭自动换行' : 'Disable word wrap')
                      : (zh ? '开启自动换行' : 'Enable word wrap'),
                  Symbols.wrap_text_rounded,
                  () {
                    setState(() => _softWrap = !_softWrap);
                    if (_live) _follow();
                  },
                  toggled: _softWrap,
                ),
                if (!widget.large || !widget.embedded) ...[
                  const SizedBox(width: 4),
                  if (widget.large)
                    button(
                      'close',
                      MaterialLocalizations.of(context).closeButtonTooltip,
                      Symbols.close_rounded,
                      () => Navigator.pop(context),
                    )
                  else
                    button(
                      'expand',
                      zh ? '在终端面板中查看' : 'View in terminal panel',
                      Symbols.dock_to_left,
                      _expand,
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (hasCommand) ...[
            _TerminalPane(
              name: 'command',
              vertical: _commandScroll,
              copy: copyButton(output: false),
              style: style,
              softWrap: _softWrap,
              text: () => command,
              maxHeight: 160,
              child: SingleChildScrollView(
                controller: _commandScroll,
                primary: false,
                child: Text(command, style: style, softWrap: _softWrap),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Divider(
                key: const ValueKey('terminal-divider'),
                height: 1,
                thickness: 1,
                color: theme.dividerColor,
              ),
            ),
          ],
          Flexible(
            fit: widget.large ? FlexFit.tight : FlexFit.loose,
            child: _TerminalPane(
              name: 'output',
              onSelected: () => _pause(true),
              vertical: _scroll,
              copy: copyButton(output: true),
              style: style,
              softWrap: _softWrap,
              text: () => _buffer.text,
              maxHeight: widget.large ? double.infinity : 160,
              child: NotificationListener<UserScrollNotification>(
                onNotification: (event) {
                  if (event.metrics.axis == Axis.vertical &&
                      event.direction == ScrollDirection.forward) {
                    _pause(true);
                  }
                  return false;
                },
                child: ListView.builder(
                  key: const ValueKey('terminal-output'),
                  controller: _scroll,
                  primary: false,
                  shrinkWrap: !widget.large,
                  padding: EdgeInsets.zero,
                  itemCount: _buffer.length == 0 ? 1 : _buffer.length,
                  itemBuilder: (_, index) {
                    if (_buffer.length == 0) {
                      return Text(
                        zh ? '暂无输出' : 'No output yet',
                        softWrap: _softWrap,
                        style: style,
                      );
                    }
                    final raw = _buffer.rawLine(index);
                    if (raw == null) {
                      return Text(
                        _buffer[index],
                        softWrap: _softWrap,
                        style: style,
                      );
                    }
                    return Text.rich(
                      _parseAnsiSpan(
                        raw,
                        style,
                        dark: theme.isDark,
                      ),
                      softWrap: _softWrap,
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// The copy button is outside the scrollable region in both panes.
class _TerminalPane extends StatefulWidget {
  const _TerminalPane({
    required this.name,
    required this.vertical,
    required this.copy,
    required this.style,
    required this.softWrap,
    required this.text,
    required this.maxHeight,
    this.onSelected,
    required this.child,
  });
  final String name;
  final ScrollController vertical;
  final Widget copy;
  final TextStyle style;
  final bool softWrap;
  final String Function() text;
  final double maxHeight;
  final VoidCallback? onSelected;
  final Widget child;
  @override
  State<_TerminalPane> createState() => _TerminalPaneState();
}

class _TerminalPaneState extends State<_TerminalPane> {
  final _horizontal = ScrollController(keepScrollOffset: false);
  @override
  void dispose() {
    _horizontal.dispose();
    super.dispose();
  }

  Widget _body(BuildContext context, BoxConstraints constraints) {
    if (widget.softWrap) return widget.child;
    // Keep the output list lazy and scroll all lines together horizontally.
    final painter = TextPainter(
      text: TextSpan(text: widget.text(), style: widget.style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width.ceilToDouble();
    painter.dispose();
    if (width <= constraints.maxWidth) return widget.child;
    return SingleChildScrollView(
      controller: _horizontal,
      primary: false,
      scrollDirection: Axis.horizontal,
      child: SizedBox(width: width, child: widget.child),
    );
  }

  @override
  Widget build(BuildContext context) {
    const inset = AppScrollBehavior.scrollbarEdgeInset;
    // Align the horizontal track with the viewport, not the outer row.
    Widget body = Padding(
      padding: EdgeInsets.only(bottom: widget.name == 'output' ? 12 : 8),
      // Both scrollables must be descendants of the selection registrar for
      // Flutter to auto-scroll when a drag crosses either viewport edge.
      child: SelectionArea(
        onSelectionChanged: (selection) {
          if (selection != null && selection.plainText.isNotEmpty) {
            widget.onSelected?.call();
          }
        },
        child: LayoutBuilder(builder: _body),
      ),
    );
    if (!widget.softWrap) {
      body = AppScrollbar(
        scrollbarKey: ValueKey('terminal-${widget.name}-horizontal'),
        controller: _horizontal,
        crossAxisMargin: inset,
        mainAxisMargin: 0,
        interactive: true,
        notificationPredicate: (event) =>
            event.metrics.axis == Axis.horizontal,
        child: body,
      );
    }
    body = AppScrollbar(
      scrollbarKey: ValueKey('terminal-${widget.name}-vertical'),
      controller: widget.vertical,
      crossAxisMargin: inset,
      mainAxisMargin: inset,
      interactive: true,
      notificationPredicate: (event) => event.metrics.axis == Axis.vertical,
      child: Padding(
        padding: const EdgeInsets.only(left: 12, right: 16),
        child: body,
      ),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: widget.maxHeight),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: body),
          widget.copy,
          const SizedBox(width: 12),
        ],
      ),
    );
  }
}

final _sgrPattern = RegExp(r'\x1B\[([0-9;]*)m');

TextSpan _parseAnsiSpan(
  String raw,
  TextStyle base, {
  required bool dark,
}) {
  final spans = <TextSpan>[];
  Color? fg;
  var bold = false;
  var dim = false;
  var pos = 0;

  Color? palette(int code, {required bool bright}) {
    const darkPalette = [
      Color(0xFF4F545C),
      Color(0xFFF85149),
      Color(0xFF3FB950),
      Color(0xFFD29922),
      Color(0xFF58A6FF),
      Color(0xFFBC8CFF),
      Color(0xFF39C5CF),
      Color(0xFFE6EDF3),
    ];
    const lightPalette = [
      Color(0xFF24292F),
      Color(0xFFCF222E),
      Color(0xFF1A7F37),
      Color(0xFF9A6700),
      Color(0xFF0969DA),
      Color(0xFF8250DF),
      Color(0xFF1B7C83),
      Color(0xFF57606A),
    ];
    final colors = dark ? darkPalette : lightPalette;
    final c = colors[code.clamp(0, 7)];
    return bright && dark ? Color.lerp(c, Colors.white, 0.2) : c;
  }

  TextStyle currentStyle() {
    var s = base;
    final color = fg ?? base.color;
    if (color != null) {
      s = s.copyWith(color: dim ? color.withValues(alpha: 0.65) : color);
    }
    if (bold) s = s.copyWith(fontWeight: FontWeight.w600);
    return s;
  }

  for (final m in _sgrPattern.allMatches(raw)) {
    if (m.start > pos) {
      spans.add(
        TextSpan(text: raw.substring(pos, m.start), style: currentStyle()),
      );
    }
    final params = (m.group(1) ?? '').split(';');
    for (var i = 0; i < params.length; i++) {
      final code = int.tryParse(params[i]) ?? 0;
      if (code == 0) {
        fg = null;
        bold = false;
        dim = false;
      } else if (code == 1) {
        bold = true;
      } else if (code == 2) {
        dim = true;
      } else if (code == 22) {
        bold = false;
        dim = false;
      } else if (code == 39) {
        fg = null;
      } else if (code >= 30 && code <= 37) {
        fg = palette(code - 30, bright: false);
      } else if (code >= 90 && code <= 97) {
        fg = palette(code - 90, bright: true);
      }
    }
    pos = m.end;
  }
  if (pos < raw.length) {
    spans.add(TextSpan(text: raw.substring(pos), style: currentStyle()));
  }
  return TextSpan(style: base, children: spans);
}
