import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:http/http.dart' as http;

enum ModelRequestPriority { foreground, background }

// 同一服务的模型、协议和密钥共享容量；键中不保存用户信息、查询参数或片段。
typedef _Endpoint = (String, String, int, String);

_Endpoint _key(Uri base) => (
  base.scheme,
  base.host,
  base.port,
  base.path.replaceFirst(RegExp(r'/+$'), ''),
);

const maxModelRetryDelay = Duration(seconds: 30);

Duration capModelRetryDelay(Duration delay) =>
    delay > maxModelRetryDelay ? maxModelRetryDelay : delay;

abstract interface class RequestPressure {
  int? get pressureStatus;
  Duration? get retryAfter;
}

class _Window {
  _Window(this.limit);
  int limit;
  int successes = 0, failures = 0;
  Timer? cooldown;
  DateTime? until;
  bool recovering = false;
  bool reduced = false;
  void grow(int ceiling) {
    limit = math.min(ceiling, limit + (recovering ? 1 : (limit / 2).ceil()));
  }
}

/// 所有端点共享总额度，单端点还受独立上限约束。仅在 HTTP 尝试期间占用额度。
class ModelRequestScheduler extends ChangeNotifier {
  ModelRequestScheduler({int globalLimit = 4, int defaultLimit = 4})
    : _globalLimit = _validate(globalLimit),
      _defaultLimit = _validate(defaultLimit);

  ModelRequestScheduler.adaptive()
    : _globalLimit = 16,
      _defaultLimit = 4,
      _autoGlobal = true,
      _autoEndpoints = true;
  static final shared = ModelRequestScheduler.adaptive();
  bool _autoGlobal = false, _autoEndpoints = false;
  final _windows = <_Endpoint, _Window>{};
  Timer? _tick;
  int _slow = 0;
  final _clock = Stopwatch();
  int limitFor(Uri uri) => _capacity(_key(uri));
  int _capacity(_Endpoint k) =>
      _limits[k] ??
      (!_autoEndpoints
          ? _defaultLimit
          : _windows
                .putIfAbsent(
                  k,
                  () => _Window(
                    const {'localhost', '127.0.0.1', '::1'}.contains(k.$2)
                        ? 1
                        : 4,
                  ),
                )
                .limit);

  // 仅在有工作时采样；定时器持续迟到表示主 isolate 忙碌。
  void _sample() {
    if (_tick != null || (!_autoGlobal && !_autoEndpoints)) return;
    const period = Duration(seconds: 10);
    _clock
      ..reset()
      ..start();
    _tick = Timer(period, () {
      _tick = null;
      final delayed =
          _clock.elapsed > period + const Duration(milliseconds: 250);
      _slow = delayed ? _slow + 1 : 0;
      final demand = {
        for (final p in _foreground) p.key,
        for (final p in _background) p.key,
      };
      if (_autoGlobal) {
        if (_slow >= 2) {
          _globalLimit = math.max(1, _globalLimit * 4 ~/ 5);
          _slow = 0;
        } else if (!delayed &&
            _active >= _globalLimit &&
            demand.any(_available) &&
            _completed > 0) {
          _globalLimit = math.min(128, (_globalLimit * 1.5).ceil());
        }
      }
      _completed = 0;
      for (final entry in _windows.entries) {
        final w = entry.value;
        if (!delayed &&
            _autoEndpoints &&
            !_limits.containsKey(entry.key) &&
            demand.contains(entry.key) &&
            (_running[entry.key] ?? 0) >= w.limit &&
            w.cooldown == null &&
            w.failures == 0 &&
            w.successes >= w.limit) {
          w.grow(64);
        }
        w.successes = 0;
      }
      _drain();
    });
  }

  int _completed = 0;
  void _pressure(_Window w, Object error) {
    final status = error is RequestPressure ? error.pressureStatus : null;
    if (status != 429 && status != 503 && error is! TimeoutException) return;
    w.failures++;
    if (w.failures < 2 && status != 429) return;
    // 降低并发不阻塞队列；连续失败期间只降一次，成功后重新计数。
    if (!w.reduced) {
      w.reduced = true;
      w.limit = math.max(1, w.limit ~/ 2);
    }
    w.recovering = true;
    w.successes = 0;
    if (status != 429 || error is! RequestPressure) return;
    final delay = error.retryAfter;
    if (delay == null || delay <= Duration.zero) return;
    final wait = capModelRetryDelay(delay);
    // 同端点只共享明确的限流窗口，不叠加固定等待。
    final until = DateTime.now().add(wait);
    if (w.cooldown != null && !until.isAfter(w.until!)) return;
    w.until = until;
    w.cooldown?.cancel();
    w.cooldown = Timer(wait, () {
      w.cooldown = null;
      w.failures = 0;
      w.reduced = false;
      _drain();
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    for (final w in _windows.values) {
      w.cooldown?.cancel();
    }
    super.dispose();
  }

  static final _priority = Object();

  /// 优先级随异步调用链传播，不修改共享客户端，也不抢占正在传输的流。
  static T runWithPriority<T>(
    ModelRequestPriority priority,
    T Function() body,
  ) => runZoned(body, zoneValues: {_priority: priority});

  final _limits = <_Endpoint, int>{};
  final _running = <_Endpoint, int>{};
  final _foreground = <_Pending>{};
  final _background = <_Pending>{};
  int _globalLimit;
  int _defaultLimit;
  int _active = 0;
  int _streak = 0;

  int get runningCount => _active;
  int get waitingCount => _foreground.length + _background.length;

  int get globalLimit => _globalLimit;
  set globalLimit(int value) {
    _validate(value);
    _autoGlobal = false;
    _globalLimit = _validate(value);
    _drain();
  }

  static int _validate(int value) {
    if (value < 1) throw RangeError.value(value, 'limit', 'Must be positive');
    return value;
  }

  int get defaultLimit => _defaultLimit;
  set defaultLimit(int value) {
    _validate(value);
    _autoEndpoints = false;
    _defaultLimit = _validate(value);
    _drain();
  }

  /// null 恢复默认值。扩容立即唤醒排队请求，缩容不打断已经开始的请求。
  void setLimit(Uri endpoint, int? limit) {
    final key = _key(endpoint);
    if (limit == null) {
      _limits.remove(key);
    } else {
      _limits[key] = _validate(limit);
    }
    _drain();
  }

  /// 排队时取消会直接移除；开始后由传输层响应同一个取消信号并清理订阅。
  Future<T> run<T>(
    Uri endpoint,
    Completer<void> abort,
    Future<T> Function() attempt,
  ) async {
    if (abort.isCompleted) throw http.RequestAbortedException(endpoint);
    final key = _key(endpoint);
    if (_active < _globalLimit && _available(key)) {
      _reserve(key);
      notifyListeners();
    } else {
      final lane = Zone.current[_priority] == ModelRequestPriority.background
          ? _background
          : _foreground;
      final pending = _Pending(key);
      lane.add(pending);
      unawaited(
        abort.future.then((_) {
          if (lane.remove(pending)) {
            pending.ready.completeError(http.RequestAbortedException(endpoint));
            notifyListeners();
          }
        }),
      );
      notifyListeners();
      await pending.ready.future;
    }
    final window = _autoEndpoints && !_limits.containsKey(key)
        ? _windows[key]
        : null;
    // 从队列移出时已预留名额；即使唤醒与取消同时发生也必须归还一次。
    try {
      if (abort.isCompleted) throw http.RequestAbortedException(endpoint);
      final result = await attempt();
      if (!abort.isCompleted) {
        _completed++;
        if (window != null && window.cooldown == null) {
          window.successes++;
          window.failures = 0;
          window.reduced = false;
        }
      }
      return result;
    } catch (error) {
      if (window != null && !abort.isCompleted) _pressure(window, error);
      rethrow;
    } finally {
      _active--;
      final count = _running[key]! - 1;
      if (count == 0) {
        _running.remove(key);
      } else {
        _running[key] = count;
      }
      _drain();
    }
  }

  bool _available(_Endpoint key) =>
      (_running[key] ?? 0) < _capacity(key) &&
      (!_autoEndpoints ||
          _limits.containsKey(key) ||
          _windows[key]?.cooldown == null);

  void _reserve(_Endpoint key) {
    _sample();
    _active++;
    _running[key] = (_running[key] ?? 0) + 1;
  }

  // 同级按到达顺序，已满端点不能阻塞另一个仍有额度的端点。
  _Pending? _eligible(Set<_Pending> lane) {
    for (final pending in lane) {
      if (_available(pending.key)) return pending;
    }
    return null;
  }

  void _drain() {
    while (_active < _globalLimit && waitingCount != 0) {
      final foreground = _eligible(_foreground);
      final background = _eligible(_background);
      if (foreground == null && background == null) break;
      // 两级均可执行时，最多连续接受三个前台请求。
      final serveBackground =
          foreground == null || (background != null && _streak >= 3);
      final next = serveBackground ? background! : foreground;
      (serveBackground ? _background : _foreground).remove(next);
      _streak = serveBackground || background == null ? 0 : _streak + 1;
      _reserve(next.key);
      next.ready.complete();
    }
    if (_active == 0 && waitingCount == 0) {
      _tick?.cancel();
      _tick = null;
      _slow = 0;
      _completed = 0;
      for (final w in _windows.values) {
        w.successes = 0;
      }
    } else {
      _sample();
    }
    notifyListeners();
  }
}

class _Pending {
  _Pending(this.key);
  final _Endpoint key;
  final ready = Completer<void>();
}
