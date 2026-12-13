import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// 所有智能体共享本机进程容量；超出 CPU 并行度的命令按 FIFO 排队。
class LocalProcessPool {
  LocalProcessPool({int? maximumRunning})
    : maximumRunning = maximumRunning ?? Platform.numberOfProcessors {
    if (this.maximumRunning < 1) throw ArgumentError.value(this.maximumRunning);
  }

  static final shared = LocalProcessPool();
  final int maximumRunning;
  final Queue<_ProcessSlot> _waiting = Queue();
  int _running = 0;

  _ProcessSlot _enqueue() {
    final slot = _ProcessSlot();
    _waiting.add(slot);
    _drain();
    return slot;
  }

  void _cancel(_ProcessSlot slot) {
    if (slot.active || slot.released) return;
    _waiting.remove(slot);
    slot.released = true;
    slot.ready.complete(false);
  }

  void _release(_ProcessSlot slot) {
    if (!slot.active || slot.released) return;
    slot.released = true;
    _running--;
    _drain();
  }

  void _drain() {
    while (_running < maximumRunning && _waiting.isNotEmpty) {
      final slot = _waiting.removeFirst();
      slot.active = true;
      _running++;
      slot.ready.complete(true);
    }
  }
}

class _ProcessSlot {
  final ready = Completer<bool>();
  bool active = false;
  bool released = false;
}

/// 管理 AI 启动的进程；不把命令参数检查当作操作系统沙箱。
class LocalProcessRunner {
  LocalProcessRunner({LocalProcessPool? pool})
    : _pool = pool ?? LocalProcessPool.shared;

  final LocalProcessPool _pool;
  final Set<_ProcessSlot> _waiting = {};
  static const maxOutputCharacters = 65536;
  final Map<String, _LocalSession> _sessions = {};
  // 每个运行器使用独立的随机命名空间，重启或切换智能体后旧记录不会复用新句柄。
  static final _random = Random.secure();
  final _namespace = base64Url.encode(
    List.generate(15, (_) => _random.nextInt(256)),
  );
  int _nextId = 0;
  int _generation = 0;
  bool _disposed = false;

  Future<Map<String, Object?>> start(
    Map<String, Object?> args, {
    bool Function()? isCancelled,
    Future<void>? abort,
    Future<void> Function()? beforeStart,
  }) async {
    if (_disposed || isCancelled?.call() == true) {
      throw StateError('Command cancelled before launch');
    }
    final generation = _generation;
    final slot = _pool._enqueue();
    _waiting.add(slot);
    var aborted = false;
    final cancellation = abort?.asStream().listen((_) {
      aborted = true;
      _pool._cancel(slot);
    });
    var handedOff = false;
    try {
      final acquired = await slot.ready.future;
      _waiting.remove(slot);
      if (!acquired ||
          aborted ||
          _disposed ||
          generation != _generation ||
          isCancelled?.call() == true) {
        throw StateError('Command cancelled while waiting to launch');
      }
      await beforeStart?.call();
      if (aborted ||
          _disposed ||
          generation != _generation ||
          isCancelled?.call() == true) {
        throw StateError('Command cancelled before launch');
      }
      while (_sessions.length >= 32 &&
          _sessions.values.any((session) => session.finished)) {
        _sessions.remove(
          _sessions.entries.firstWhere((entry) => entry.value.finished).key,
        );
      }
      final process = await Process.start(
        args['executable'] as String,
        (args['arguments'] as List).cast<String>(),
        workingDirectory: args['working_directory'] as String,
        runInShell: false,
      );
      final id = 'process-$_namespace-${_nextId++}';
      final session = _LocalSession(
        process,
        args['timeout_seconds'] as int,
        () => _pool._release(slot),
      );
      handedOff = true;
      _sessions[id] = session;
      if (aborted ||
          _disposed ||
          generation != _generation ||
          isCancelled?.call() == true) {
        await session.stop();
        _sessions.remove(id);
        throw StateError('Command cancelled during launch');
      }
      await session.wait(args['yield_ms'] as int);
      return session.snapshot(id, 0);
    } finally {
      await cancellation?.cancel();
      _waiting.remove(slot);
      if (!handedOff) _pool._release(slot);
    }
  }

  /// 界面只读快照，不等待进程，也不消耗工具调用的输出游标。
  Map<String, Object?>? processSnapshot(String id, int cursor) =>
      _sessions[id]?.snapshot(id, cursor < 0 ? 0 : cursor);

  /// 仅订阅会话结束，不读取输出。已清理或不存在的句柄无需等待。
  Future<void> waitForProcessExit(String id) =>
      _sessions[id]?._finished.future ?? Future<void>.value();

  Future<Map<String, Object?>> read(Map<String, Object?> args) async {
    final id = args['process_id'] as String;
    final session = _find(id);
    await session.wait(args['wait_ms'] as int);
    return session.snapshot(id, args['cursor'] as int);
  }

  Future<Map<String, Object?>> input(Map<String, Object?> args) async {
    final id = args['process_id'] as String;
    final session = _find(id);
    if (session.exitCode != null) throw StateError('Process has exited');
    session.process.stdin.write(args['input'] as String);
    await session.process.stdin.flush().timeout(const Duration(seconds: 5));
    return {'ok': true, 'process_id': id};
  }

  Future<Map<String, Object?>> stop(String id) async {
    final session = _find(id);
    await session.stop();
    return {...session.snapshot(id, 0), 'ok': session.finished};
  }

  _LocalSession _find(String id) =>
      _sessions[id] ?? (throw StateError('Unknown or expired process id'));

  Future<void> cancelAll({bool forget = false}) async {
    _generation++;
    for (final slot in _waiting.toList()) {
      _pool._cancel(slot);
    }
    final sessions = _sessions.values.toList();
    if (forget) _sessions.clear();
    await Future.wait(sessions.map((session) => session.stop()));
  }

  Future<void> dispose() async {
    _disposed = true;
    await cancelAll(forget: true);
  }
}

class _LocalSession {
  _LocalSession(this.process, int timeoutSeconds, this._release) {
    final outputDone = Future.wait([
      _capture(process.stdout),
      _capture(process.stderr),
    ]);
    _exited = process.exitCode.then((code) {
      exitCode = code;
      return code;
    });
    _done = Future.wait<Object?>([_exited, outputDone]);
    // 后代进程可能持有输出管道，退出后仍需允许取消它们。
    unawaited(
      _done.then((_) {
        _finish();
      }),
    );
    _timeout = Timer(Duration(seconds: timeoutSeconds), () {
      timedOut = true;
      unawaited(stop());
    });
  }

  final Process process;
  final void Function() _release;

  void _finish() {
    if (finished) return;
    _finished.complete();
    _timeout.cancel();
    _release();
  }

  late final Timer _timeout;
  late final Future<int> _exited;
  late final Future<List<Object?>> _done;
  Future<void>? _stopping;
  int? exitCode;
  bool timedOut = false;
  bool stopped = false;
  final _finished = Completer<void>();
  bool get finished => _finished.isCompleted;
  final _output = _ProcessOutput();

  Future<void> _capture(Stream<List<int>> source) async {
    try {
      await for (final text in source.transform(
        const Utf8Decoder(allowMalformed: true),
      )) {
        _output.add(text);
      }
    } catch (_) {
      // 结束进程时管道可能关闭；已收集的输出仍保留给模型。
    }
  }

  Future<void> wait(int milliseconds) async {
    if (milliseconds == 0 || finished) return;
    // 等待结束或指定时间，输出增长不会制造新的模型请求。
    await _finished.future.timeout(
      Duration(milliseconds: milliseconds),
      onTimeout: () {},
    );
  }

  Map<String, Object?> snapshot(String id, int cursor) {
    return {
      'ok': !timedOut && !stopped && (exitCode == null || exitCode == 0),
      'process_id': id,
      'running': !finished,
      'exit_code': exitCode,
      'timed_out': timedOut,
      'stopped': stopped,
      'output': _output.read(cursor),
      'output_cursor': _output.end,
      'output_truncated': cursor < _output.start,
    };
  }

  Future<void> stop() => _stopping ??= _stop();

  Future<void> _stop() async {
    if (finished) return;
    stopped = true;
    _timeout.cancel();
    if (exitCode == null) {
      if (Platform.isWindows) {
        // 参数分开传递，不经 shell 拼接；终止本次进程及其子进程。
        try {
          final killed = await Process.run('taskkill.exe', [
            '/PID',
            '${process.pid}',
            '/T',
            '/F',
          ]).timeout(const Duration(seconds: 5));
          if (killed.exitCode != 0) process.kill(ProcessSignal.sigkill);
        } on Object {
          process.kill(ProcessSignal.sigkill);
        }
      } else {
        process.kill(ProcessSignal.sigkill);
      }
    }
    await _done.timeout(
      const Duration(seconds: 3),
      onTimeout: () => <Object?>[],
    );
    _finish();
  }
}

/// 游标始终按已解码字符串的 UTF-16 码元计数，读取不会消费内容。
class _ProcessOutput {
  static const _limit = LocalProcessRunner.maxOutputCharacters;
  final _chunks = Queue<String>();
  int _first = 0;
  int end = 0;
  int get start => end > _limit ? end - _limit : 0;

  void add(String text) {
    if (text.isEmpty) return;
    end += text.length;
    if (text.length >= _limit) {
      _chunks.clear();
      _first = start;
      _chunks.add(text.substring(text.length - _limit));
      return;
    }
    _chunks.add(text);
    // 只淘汰整块，首块过期的前缀在读取时跳过，不随每次追加复制。
    while (_first + _chunks.first.length <= start) {
      _first += _chunks.removeFirst().length;
    }
  }

  String read(int cursor) {
    if (cursor >= end) return '';
    var skip = (cursor < start ? start : cursor) - _first;
    final result = StringBuffer();
    for (final chunk in _chunks) {
      if (skip >= chunk.length) {
        skip -= chunk.length;
        continue;
      }
      result.write(skip == 0 ? chunk : chunk.substring(skip));
      skip = 0;
    }
    return result.toString();
  }
}
