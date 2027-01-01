part of 'process_terminal.dart';

/// 只展示当前智能体的命令，不因切换历史记录重新启动进程。
class WorkspaceTerminals extends StatefulWidget {
  const WorkspaceTerminals({
    super.key,
    required this.assistant,
    required this.theme,
    required this.selected,
  });

  final AiAssistantProvider assistant;
  final ThemeProvider theme;
  final ValueNotifier<String?> selected;

  @override
  State<WorkspaceTerminals> createState() => _WorkspaceTerminalsState();
}

class _WorkspaceTerminalsState extends State<WorkspaceTerminals> {
  static const _listHeightKey = 'assistantTerminalListHeight';
  static const _defaultListHeight = 160.0;

  final _metas = Expando<_TerminalMeta>();
  final _listScroll = ScrollController();
  List<_TerminalRecord> _records = const [];
  Timer? _refresh;
  Timer? _liveTimer;
  bool _visible = false;
  final Map<String, (bool, bool, bool, int?)> _liveStatuses = {};
  double? _listHeight;
  double _dragOrigin = 0;
  bool _draggingSplitter = false;

  @override
  void initState() {
    super.initState();
    final saved =
        context.read<AppPreferences?>()?.doubleValue(
          _listHeightKey,
          0,
          0,
          4096,
        ) ??
        0;
    if (saved > 0) _listHeight = saved;
    _records = _collect();
    _refreshLiveStatuses(notify: false);
    widget.assistant.addListener(_changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible == _visible) return;
    _visible = visible;
    if (visible) {
      _refreshLiveStatuses(notify: true);
      _scheduleLivePoll();
    } else {
      _liveTimer?.cancel();
      _liveTimer = null;
    }
  }

  void _saveListHeight() => context.read<AppPreferences?>()?.setValue(
    _listHeightKey,
    _listHeight ?? 0,
    notify: false,
  );

  @override
  void didUpdateWidget(WorkspaceTerminals oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.assistant != oldWidget.assistant) {
      oldWidget.assistant.removeListener(_changed);
      _refresh?.cancel();
      _liveTimer?.cancel();
      _liveTimer = null;
      _liveStatuses.clear();
      _records = _collect();
      _refreshLiveStatuses(notify: false);
      _scheduleLivePoll();
      widget.assistant.addListener(_changed);
    }
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _liveTimer?.cancel();
    _listScroll.dispose();
    widget.assistant.removeListener(_changed);
    super.dispose();
  }

  _TerminalMeta? _liveMetaFor(_TerminalRecord entry) {
    final state = entry.latestMeta;
    if (state == null || !state.running || state.stopped || state.failed) {
      return null;
    }
    final snapshot = widget.assistant.processSnapshot(entry.id, 0);
    if (snapshot == null || snapshot['process_id'] != entry.id) return null;
    return _TerminalMeta(snapshot);
  }

  bool _refreshLiveStatuses({required bool notify}) {
    final next = <String, (bool, bool, bool, int?)>{};
    var hasRunning = false;
    for (final entry in _records) {
      final live = _liveMetaFor(entry);
      if (live == null) continue;
      if (live.running) hasRunning = true;
      next[entry.key] = (live.running, live.stopped, live.timedOut, live.exitCode);
    }
    var changed = next.length != _liveStatuses.length;
    if (!changed) {
      for (final item in next.entries) {
        if (_liveStatuses[item.key] != item.value) {
          changed = true;
          break;
        }
      }
    }
    if (changed) {
      _liveStatuses
        ..clear()
        ..addAll(next);
      if (notify && mounted) setState(() {});
    }
    if (!hasRunning) {
      _liveTimer?.cancel();
      _liveTimer = null;
    }
    return hasRunning;
  }

  void _scheduleLivePoll() {
    if (!_visible || _liveTimer?.isActive == true) return;
    if (!_liveStatuses.values.any((status) => status.$1)) return;
    // 仅在存在实时运行中命令时轮询快照，避免退出后列表圆点滞留绿色。
    _liveTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted || !_visible) {
        _liveTimer?.cancel();
        _liveTimer = null;
        return;
      }
      _refreshLiveStatuses(notify: true);
    });
  }

  void _changed() {
    if (_refresh?.isActive == true) return;
    _refresh = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      final next = _collect();
      final recordsChanged =
          next.length != _records.length ||
          next.indexed.any((e) => !e.$2.matches(_records[e.$1]));
      if (recordsChanged) {
        _records = next;
        _refreshLiveStatuses(notify: false);
        _scheduleLivePoll();
        setState(() {});
        return;
      }
      _refreshLiveStatuses(notify: true);
      _scheduleLivePoll();
    });
  }

  // 仅索引句柄。流式正文和用时频繁刷新时，不重复解析完整的进程输出。
  List<_TerminalRecord> _collect() {
    final records = <String, _TerminalRecord>{};
    final ordered = <_TerminalRecord>[];
    for (final message in widget.assistant.messages) {
      final steps = message.processingSteps.isNotEmpty
          ? message.processingSteps
          : message.processEvents
                .map((e) => e.action)
                .whereType<AiProcessingStep>();
      for (final step in steps) {
        if (!const {
          'run_command',
          'read_process',
          'stop_process',
        }.contains(step.name)) {
          continue;
        }
        final meta = _metaFor(step);
        final id = meta?.id ?? '';
        if (id.isEmpty) continue;
        // 旧版本每次启动都从 process-0 开始；遇到下一条同名启动记录必须另起一组。
        var record = records[id];
        if (record == null || step.name == 'run_command') {
          record = _TerminalRecord(
            id,
            step,
            record == null ? id : '$id@${message.id}:${ordered.length}',
            _metaFor,
          );
          records[id] = record;
          ordered.add(record);
        }
        record.steps.add(step);
      }
    }
    return ordered.reversed.toList(growable: false);
  }

  static final _invalidMeta = _TerminalMeta(const {});

  _TerminalMeta? _metaFor(AiProcessingStep step) {
    final cached = _metas[step];
    if (cached != null) {
      return identical(cached, _invalidMeta) ? null : cached;
    }
    final parsed = _decodeTerminalMeta(step);
    _metas[step] = parsed ?? _invalidMeta;
    return parsed;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.selected, widget.theme]),
    builder: (context, _) {
      final theme = widget.theme.themeData;
      final zh = Localizations.localeOf(context).languageCode == 'zh';
      if (_records.isEmpty) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Symbols.terminal_rounded,
                size: 32,
                color: theme.textColorTertiary,
              ),
              const SizedBox(height: 10),
              Text(
                zh ? '暂无命令记录' : 'No commands yet',
                style: TextStyle(color: theme.textColorSecondary, fontSize: 13),
              ),
            ],
          ),
        );
      }
      final chosen =
          _records.where((e) => e.key == widget.selected.value).firstOrNull ??
          _records.first;
      final directory = chosen.command.arguments['working_directory'];
      final errorColor = Theme.of(context).colorScheme.error;

      Color statusDot(_TerminalRecord entry) {
        final state = entry.latestMeta;
        if (state == null) return errorColor;
        // 进程退出后仍可能保留快照，句柄存在不代表进程还在运行。
        final live = _liveMetaFor(entry);
        if (live != null) {
          return live.dotColor(theme, errorColor, live: true);
        }
        return state.dotColor(theme, errorColor, live: false);
      }

      Widget buildCommandList(EdgeInsetsGeometry padding) => ListView.builder(
        controller: _listScroll,
        primary: false,
        padding: padding,
        itemCount: _records.length,
        itemExtent: AppCornerRadius.selectRowHeight + 4,
        itemBuilder: (context, index) {
          final entry = _records[index];
          final active = chosen.key == entry.key;
          return Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: MenuItemSurface(
              key: ValueKey('workspace-command-${entry.key}'),
              theme: theme,
              isSelected: active,
              onPressed: () =>
                  widget.selected.value = index == 0 ? null : entry.key,
              backgroundColor: theme.primary,
              surfaceColor: theme.primary,
              selectedColor: theme.basePrimary,
              selectedHoverColor: theme.baseTertiary,
              hoverColor: theme.interactionHoverColor(theme.primary),
              foregroundColor: active
                  ? theme.materialColors.onPrimary
                  : theme.textColorSecondary,
              hoverForegroundColor: theme.textColorPrimary,
              borderRadius: AppCornerRadius.selectRow,
              child: Builder(
                builder: (context) {
                  final hovered = MenuItemSurface.isHoveredOf(context);
                  final onHover = hovered && !active;
                  final fg = active
                      ? theme.materialColors.onPrimary
                      : onHover
                      ? theme.textColorPrimary
                      : theme.textColorSecondary;
                  final idFg = active
                      ? theme.materialColors.onPrimary.withValues(alpha: 0.85)
                      : theme.textColorTertiary;
                  return SizedBox(
                    height: AppCornerRadius.selectRowHeight,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: statusDot(entry),
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              entry.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w400,
                                color: fg,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '#${_records.length - index}',
                            style: TextStyle(fontSize: 10.5, color: idFg),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        },
      );

      Widget buildTerminal({required EdgeInsetsGeometry padding}) => Padding(
        padding: padding,
        child: ProcessTerminal(
          key: ValueKey((widget.assistant, chosen.key, chosen.command)),
          id: chosen.id,
          initial: chosen.initial,
          read: widget.assistant.processSnapshot,
          onStop: widget.assistant.stopProcess,
          theme: theme,
          large: true,
          embedded: true,
          surfaceColor: theme.adaptiveColor(
            dark: theme.secondary,
            light: theme.popupSurfaceColor,
          ),
          command: chosen.fullCommand,
          workingDirectory: directory is String ? directory : null,
        ),
      );

      return LayoutBuilder(
        builder: (context, constraints) {
          // 分割线两侧各留 7px 拖动热区，沿用原来的终端起始位置。
          const hitHalf = 7.0;
          final naturalListHeight =
              8.0 +
              _records.length * AppCornerRadius.selectRowHeight +
              (_records.length - 1) * 4.0 +
              12.0;
          final maxH = (constraints.maxHeight * 0.65).clamp(120.0, 10000.0);
          final upperBound =
              naturalListHeight < maxH ? naturalListHeight : maxH;
          final lowerBound = upperBound < 72.0 ? upperBound : 72.0;
          final listHeight = (_listHeight ?? _defaultListHeight).clamp(
            lowerBound,
            upperBound,
          );
          final canResize = upperBound > lowerBound + 0.5;
          final pixel = 1 / MediaQuery.devicePixelRatioOf(context);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: listHeight - hitHalf,
                child: IgnorePointer(
                  ignoring: _draggingSplitter,
                  child: Stack(
                    fit: StackFit.expand,
                    clipBehavior: Clip.none,
                    children: [
                      AppScrollbar(
                        controller: _listScroll,
                        interactive: true,
                        child: ChatBottomFade(
                          backgroundColor: theme.primary,
                          fadeHeight: 16,
                          child: buildCommandList(
                            const EdgeInsets.fromLTRB(
                              12,
                              8,
                              12,
                              12 - hitHalf - 4,
                            ),
                          ),
                        ),
                      ),
                      // 跨过列表裁剪边界各一个物理像素，盖住分数缩放时露出的选中色。
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: -pixel,
                        height: 2 * pixel,
                        child: IgnorePointer(
                          child: ColoredBox(color: theme.primary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(
                height: hitHalf * 2,
                child: MouseRegion(
                  cursor: canResize
                      ? SystemMouseCursors.resizeUpDown
                      : SystemMouseCursors.basic,
                  child: GestureDetector(
                    key: const ValueKey('workspace-terminal-splitter'),
                    behavior: HitTestBehavior.opaque,
                    onDoubleTap: canResize
                        ? () {
                            setState(() => _listHeight = null);
                            _saveListHeight();
                          }
                        : null,
                    onVerticalDragDown: canResize
                        ? (event) {
                            _dragOrigin = listHeight - event.globalPosition.dy;
                            setState(() => _draggingSplitter = true);
                          }
                        : null,
                    onVerticalDragUpdate: canResize
                        ? (event) => setState(() {
                            _listHeight = (_dragOrigin + event.globalPosition.dy)
                                .clamp(lowerBound, upperBound);
                          })
                        : null,
                    onVerticalDragEnd: canResize
                        ? (_) {
                            setState(() => _draggingSplitter = false);
                            _saveListHeight();
                          }
                        : null,
                    onVerticalDragCancel: canResize
                        ? () {
                            setState(() => _draggingSplitter = false);
                            _saveListHeight();
                          }
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Center(
                        child: Divider(
                          height: 1,
                          thickness: 1,
                          color: theme.dividerColor,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: IgnorePointer(
                  ignoring: _draggingSplitter,
                  child: buildTerminal(
                    padding: const EdgeInsets.fromLTRB(
                      12,
                      12 - hitHalf,
                      12,
                      12,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
    },
  );
}

/// 跳过大段 "output" 字符串字面量后只解析精简元数据，避免滚动 2k+ 条命令时在 UI 线程解压长输出。
String _stripJsonOutputField(String source) {
  var depth = 0;
  var inString = false;
  var escaped = false;
  var i = 0;
  while (i < source.length) {
    final ch = source.codeUnitAt(i);
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (ch == 0x5C /* \ */) {
        escaped = true;
      } else if (ch == 0x22 /* " */) {
        inString = false;
      }
      i++;
      continue;
    }
    if (ch == 0x7B /* { */) {
      depth++;
      i++;
      continue;
    }
    if (ch == 0x7D /* } */) {
      depth--;
      i++;
      continue;
    }
    if (ch == 0x22 /* " */) {
      if (depth == 1 && source.startsWith('"output"', i)) {
        var j = i + 8;
        while (j < source.length) {
          final ws = source.codeUnitAt(j);
          if (ws != 0x20 && ws != 0x09 && ws != 0x0A && ws != 0x0D) break;
          j++;
        }
        if (j < source.length && source.codeUnitAt(j) == 0x3A /* : */) {
          j++;
          while (j < source.length) {
            final ws = source.codeUnitAt(j);
            if (ws != 0x20 && ws != 0x09 && ws != 0x0A && ws != 0x0D) break;
            j++;
          }
          if (j < source.length && source.codeUnitAt(j) == 0x22 /* " */) {
            final valueStart = j;
            j++;
            var valueEscaped = false;
            while (j < source.length) {
              final vc = source.codeUnitAt(j);
              if (valueEscaped) {
                valueEscaped = false;
              } else if (vc == 0x5C /* \ */) {
                valueEscaped = true;
              } else if (vc == 0x22 /* " */) {
                return '${source.substring(0, valueStart)}""${source.substring(j + 1)}';
              }
              j++;
            }
          }
        }
      }
      inString = true;
    }
    i++;
  }
  return source;
}

_TerminalMeta? _decodeTerminalMeta(AiProcessingStep step) {
  final raw = step.output;
  final compact = raw.length > 512 ? _stripJsonOutputField(raw) : raw;
  try {
    final data = jsonDecode(compact);
    if (data is Map<String, Object?> &&
        data['running'] is bool &&
        (data['output'] == null || data['output'] is String) &&
        (data['output_cursor'] == null || data['output_cursor'] is int)) {
      return _TerminalMeta(data, fallbackId: step.arguments['process_id']);
    }
  } on FormatException {
    // 权限拒绝、启动失败和旧版纯文本错误不具有进程句柄。
  }
  return null;
}

Map<String, Object?>? _decodeTerminal(AiProcessingStep step) {
  try {
    final data = jsonDecode(step.output);
    if (data is Map<String, Object?> &&
        data['running'] is bool &&
        (data['output'] == null || data['output'] is String) &&
        (data['output_cursor'] == null || data['output_cursor'] is int)) {
      return data;
    }
  } on FormatException {
    // 权限拒绝、启动失败和旧版纯文本错误不具有进程句柄。
  }
  return null;
}

class _TerminalRecord {
  _TerminalRecord(this.id, this.command, this.key, this._readMeta);
  static final _whitespace = RegExp(r'\s+');

  final String key;
  final String id;
  final AiProcessingStep command;
  final _TerminalMeta? Function(AiProcessingStep) _readMeta;
  final steps = <AiProcessingStep>[];
  late final String? fullCommand =
      command.name == 'run_command' && command.arguments['executable'] is String
      ? formatAiCommand(command.arguments)
      : null;
  late final label = fullCommand?.replaceAll(_whitespace, ' ') ?? id;
  late final _TerminalMeta? latestMeta = _readMeta(steps.last);
  late final initial = _restore();

  bool matches(_TerminalRecord other) =>
      command == other.command &&
      steps.length == other.steps.length &&
      steps.last == other.steps.last;

  // 历史读取可能从上个游标继续，也可能重复读取整段。只拼接未覆盖部分。
  Map<String, Object?> _restore() {
    var output = '';
    var cursor = 0;
    var truncated = false;
    late Map<String, Object?> latest;
    for (final step in steps) {
      latest = _decodeTerminal(step)!;
      final text = latest['output'] as String? ?? '';
      final end = latest['output_cursor'] as int? ?? text.length;
      final start = end - text.length;
      if (start > cursor) {
        output = text;
        truncated = true;
      } else if (end > cursor) {
        output += text.substring(cursor - start);
      }
      if (end > cursor) cursor = end;
      if (output.length > LocalProcessRunner.maxOutputCharacters) {
        output = output.substring(
          output.length - LocalProcessRunner.maxOutputCharacters,
        );
        truncated = true;
      }
      if (latest['output_truncated'] == true) truncated = true;
    }
    return {
      ...latest,
      'output': output,
      'output_cursor': cursor,
      'output_truncated': truncated,
    };
  }
}
