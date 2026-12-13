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
  final _ids = Expando<String>();
  List<_TerminalRecord> _records = const [];
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    _records = _collect();
    widget.assistant.addListener(_changed);
  }

  @override
  void didUpdateWidget(WorkspaceTerminals oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.assistant != oldWidget.assistant) {
      oldWidget.assistant.removeListener(_changed);
      _refresh?.cancel();
      _records = _collect();
      widget.assistant.addListener(_changed);
    }
  }

  @override
  void dispose() {
    _refresh?.cancel();
    widget.assistant.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (_refresh?.isActive == true) return;
    _refresh = Timer(const Duration(milliseconds: 250), () {
      final next = _collect();
      if (next.length == _records.length &&
          next.indexed.every((e) => e.$2.matches(_records[e.$1]))) {
        return;
      }
      setState(() => _records = next);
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
        final id = _ids[step] ??= _terminalId(step);
        if (id.isEmpty) continue;
        // 旧版本每次启动都从 process-0 开始；遇到下一条同名启动记录必须另起一组。
        var record = records[id];
        if (record == null || step.name == 'run_command') {
          record = _TerminalRecord(
            id,
            step,
            record == null ? id : '$id@${message.id}:${ordered.length}',
          );
          records[id] = record;
          ordered.add(record);
        }
        record.steps.add(step);
      }
    }
    return ordered.reversed.toList(growable: false);
  }

  String _terminalId(AiProcessingStep step) {
    final result = _decodeTerminal(step);
    if (result == null) return '';
    final id = result['process_id'] ?? step.arguments['process_id'];
    return id is String ? id : '';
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
      final accent = Theme.of(context).colorScheme.primary;
      final errorColor = Theme.of(context).colorScheme.error;

      Color statusDot(_TerminalRecord entry) {
        final state = entry.latestMeta;
        if (state == null) return errorColor;
        final code = state['exit_code'];
        if (state['timed_out'] == true || (code is int && code != 0)) {
          return errorColor;
        }
        if (state['running'] == true) return accent;
        return const Color(0xFF3FB950);
      }

      Widget buildTerminal() => ProcessTerminal(
        key: ValueKey((widget.assistant, chosen.key, chosen.command)),
        id: chosen.id,
        initial: chosen.initial,
        read: widget.assistant.processSnapshot,
        theme: theme,
        large: true,
        embedded: true,
        workingDirectory: directory is String ? directory : null,
      );

      return LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 560 && _records.length > 1;
          if (!wide) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_records.length > 1)
                  Container(
                    height: 36,
                    color: theme.tertiary,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _records.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (context, index) {
                        final entry = _records[index];
                        final active = chosen.key == entry.key;
                        return Center(
                          child: InkWell(
                            key: ValueKey('workspace-command-${entry.key}'),
                            mouseCursor: SystemMouseCursors.click,
                            onTap: () => widget.selected.value = entry.key,
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: active
                                    ? accent.withValues(alpha: 0.14)
                                    : theme.secondary,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: active
                                      ? accent.withValues(alpha: 0.45)
                                      : theme.dividerColor,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: statusDot(entry),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 180,
                                    ),
                                    child: Text(
                                      entry.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: active
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                        color: active
                                            ? theme.textColorPrimary
                                            : theme.textColorSecondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                Expanded(child: buildTerminal()),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 204,
                decoration: BoxDecoration(
                  color: theme.tertiary,
                  border: Border(
                    right: BorderSide(color: theme.dividerColor),
                  ),
                ),
                child: ListView.separated(
                  primary: false,
                  padding: const EdgeInsets.all(6),
                  itemCount: _records.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 2),
                  itemBuilder: (context, index) {
                    final entry = _records[index];
                    final active = chosen.key == entry.key;
                    return Material(
                      color: active
                          ? accent.withValues(alpha: 0.12)
                          : const Color(0x00000000),
                      borderRadius: BorderRadius.circular(6),
                      child: InkWell(
                        key: ValueKey('workspace-command-${entry.key}'),
                        mouseCursor: SystemMouseCursors.click,
                        onTap: () => widget.selected.value = entry.key,
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 7,
                          ),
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
                                    fontFamily: 'monospace',
                                    fontSize: 11.5,
                                    fontWeight: active
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    color: active
                                        ? theme.textColorPrimary
                                        : theme.textColorSecondary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '#${_records.length - index}',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: theme.textColorTertiary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              Expanded(child: buildTerminal()),
            ],
          );
        },
      );
    },
  );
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
  _TerminalRecord(this.id, this.command, this.key);
  final String key;
  final String id;
  final AiProcessingStep command;
  final steps = <AiProcessingStep>[];
  late final label =
      command.name == 'run_command' && command.arguments['executable'] is String
      ? formatAiCommand(command.arguments).replaceAll(RegExp(r'\s+'), ' ')
      : id;
  late final Map<String, Object?>? latestMeta = _decodeTerminal(steps.last);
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
