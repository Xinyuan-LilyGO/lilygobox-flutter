import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'assistant_tools.dart';

/// 同一应用内的智能体按实际资源排队，审批和进程控制均不占用资源。
class ToolResourceCoordinator {
  static final shared = ToolResourceCoordinator();
  final _queues = <String, Queue<Completer<bool>>>{};

  Future<String> execute(
    AssistantTools tools,
    AiPreparedTool tool, {
    Future<void>? abort,
    bool Function()? isCancelled,
    bool commandSafetyApproved = false,
    bool allowAllPermissions = false,
  }) async {
    Future<String> run() => tools.execute(
      tool,
      abort: abort,
      isCancelled: isCancelled,
      commandSafetyApproved: commandSafetyApproved,
      allowAllPermissions: allowAllPermissions,
    );

    final target = tool.target;
    if (target == null) return run();
    final project = tool.name == 'run_command' && _usesFlutterProject(tool);
    if (!tool.writesFile && !project) return run();
    if (isCancelled?.call() == true) throw StateError('Tool cancelled');
    final path = project ? await _projectRoot(target) : target;
    final key =
        '${project ? 'project' : 'file'}:${Platform.isWindows ? path.toLowerCase() : path}';
    final queue = _queues.putIfAbsent(key, Queue.new);
    final ready = Completer<bool>();
    queue.add(ready);
    if (queue.length == 1) ready.complete(true);

    void release() {
      queue.removeFirst();
      if (queue.isEmpty) {
        _queues.remove(key);
      } else {
        queue.first.complete(true);
      }
    }

    var cancelled = false;
    final cancellation = abort?.asStream().listen((_) {
      cancelled = true;
      if (!ready.isCompleted) {
        queue.remove(ready);
        ready.complete(false);
      }
    });
    var held = false;
    try {
      held = await ready.future;
      await cancellation?.cancel();
      if (!held || cancelled || isCancelled?.call() == true) {
        throw StateError('Tool cancelled while waiting for resource');
      }
      // 必须在获得锁后才调用 execute，由它重新比对真实路径和 expected_content。
      final result = await run();
      if (project) {
        final snapshot = jsonDecode(result) as Map;
        if (snapshot['running'] == true) {
          // 工具可以先返回句柄；即使当前回合不再等待，也只能在进程结束后交接。
          final exit = tools.waitForProcessExit(
            snapshot['process_id'] as String,
          );
          held = false;
          unawaited(exit.whenComplete(release));
        }
      }
      return result;
    } finally {
      if (held) release();
    }
  }
}

Future<String> _projectRoot(String directory) async {
  var current = Directory(directory);
  while (true) {
    if (await File('${current.path}${Platform.pathSeparator}pubspec.yaml')
        .exists()) {
      return current.path;
    }
    final parent = current.parent;
    if (parent.path == current.path) return directory;
    current = parent;
  }
}

// 仅识别直接调用和常见命令解释器中的 Flutter 项目操作，不把普通搜索词当成命令。
final _flutterCommand = RegExp(
  r'(?:^|[;&|\r\n(])\s*(?:(?:call|exec|fvm)\s+)?'
  r'''(?:["'][^"'\r\n]*[\\/]|[^\s;&|"']*[\\/]|["']?)'''
  r'''flutter(?:\.(?:bat|exe|cmd))?["']?\s+(?:-\S+\s+)*'''
  r'(?:build|test|run|drive|clean|pub|analyze|gen-l10n|assemble|install|create)\b',
  caseSensitive: false,
);

bool _usesFlutterProject(AiPreparedTool tool) {
  final executable = (tool.arguments['executable'] as String)
      .split(RegExp(r'[\\/]'))
      .last
      .toLowerCase()
      .replaceFirst(RegExp(r'\.(exe|cmd|bat)$'), '');
  final args = (tool.arguments['arguments'] as List).cast<String>();
  if (executable == 'flutter' || executable == 'fvm') {
    return _flutterCommand.hasMatch('$executable ${args.join(' ')}');
  }
  if (!const {
    'sh',
    'bash',
    'dash',
    'ksh',
    'zsh',
    'cmd',
    'pwsh',
    'powershell',
    'env',
  }.contains(executable)) {
    return false;
  }
  // cmd /c、PowerShell -Command 可以把命令名和参数分开放在多个 argv 中。
  if (executable == 'env') {
    return _flutterCommand.hasMatch(
      args
          .skipWhile((arg) => arg.contains('=') || arg.startsWith('-'))
          .join(' '),
    );
  }
  final index = args.indexWhere(
    (arg) => switch (executable) {
      'cmd' => const {'/c', '/k'}.contains(arg.toLowerCase()),
      'pwsh' || 'powershell' => const {
        '-command',
        '-c',
        '-commandwithargs',
      }.contains(arg.toLowerCase()),
      _ => arg.startsWith('-') && arg.contains('c'),
    },
  );
  if (index < 0 || index + 1 == args.length) return false;
  final script = args[index + 1];
  if (_flutterCommand.hasMatch(script)) return true;
  if (!const {'cmd', 'pwsh', 'powershell'}.contains(executable)) return false;
  return _flutterCommand.hasMatch(args.skip(index + 1).join(' '));
}
