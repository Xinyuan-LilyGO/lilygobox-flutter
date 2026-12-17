import 'dart:async';
import 'dart:collection' show ListQueue;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:http/http.dart' as http;

enum ModelRequestPriority { foreground, background }

// 同一服务配置共享容量；未指定服务作用域时按键中的端点维度共享。
typedef _Endpoint = (String, String, int, String, String);

_Endpoint _key(Uri base, [String? scope]) => (
  base.scheme,
  base.host,
  base.port,
  base.path.replaceFirst(RegExp(r'/+$'), ''),
  scope ?? '',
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
  ModelRequestScheduler({
    int globalLimit = 4,
    int defaultLimit = 4,
    DateTime Function()? clock,
  }) : _globalLimit = _validate(globalLimit),
       _defaultLimit = _validate(defaultLimit),
       _now = clock ?? DateTime.now;

  ModelRequestScheduler.adaptive({DateTime Function()? clock})
    : _globalLimit = 16,
      _defaultLimit = 4,
      _autoGlobal = true,
      _autoEndpoints = true,
      _now = clock ?? DateTime.now;
  static final shared = ModelRequestScheduler.adaptive();
  static const _rpmWindow = Duration(minutes: 1);
  final DateTime Function() _now;
  bool _autoGlobal = false, _autoEndpoints = false;
  final _windows = <_Endpoint, _Window>{};
  Timer? _tick;
  int _slow = 0;
  final _clock = Stopwatch();
  int limitFor(Uri uri, {String? scope}) => _capacity(_key(uri, scope));
  int? rpmLimitFor(Uri uri, {String? scope}) => _rpmLimits[_key(uri, scope)];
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
    for (final timer in _rpmTimers.values) {
      timer.cancel();
    }
    _rpmTimers.clear();
    super.dispose();
  }

  static final _priority = Object();

  /// 优先级随异步调用链传播，不修改共享客户端，也不抢占正在传输的流。
  static T runWithPriority<T>(
    ModelRequestPriority priority,
    T Function() body,
  ) => runZoned(body, zoneValues: {_priority: priority});

  final _limits = <_Endpoint, int>{};
  final _rpmLimits = <_Endpoint, int>{};
  final _rpmStarts = <_Endpoint, ListQueue<DateTime>>{};
  final _rpmTimers = <_Endpoint, Timer>{};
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
  void setLimit(Uri endpoint, int? limit, {String? scope}) {
    final key = _key(endpoint, scope);
    final next = limit == null ? null : _validate(limit);
    if (_limits[key] == next) return;
    if (next == null) {
      _limits.remove(key);
    } else {
      _limits[key] = next;
      if (_autoGlobal && next > _globalLimit) {
        _globalLimit = next;
      }
    }
    _drain();
  }

  /// 同时更新并发与 RPM 上限；均为 null 时表示不限制（并发回退调度器默认值）。
  void setLimits(
    Uri endpoint, {
    String? scope,
    int? maxConcurrency,
    int? rpmLimit,
  }) {
    final key = _key(endpoint, scope);
    final nextConcurrency = maxConcurrency == null
        ? null
        : _validate(maxConcurrency);
    final nextRpm = rpmLimit == null ? null : _validate(rpmLimit);
    var changed = false;
    if (_limits[key] != nextConcurrency) {
      changed = true;
      if (nextConcurrency == null) {
        _limits.remove(key);
      } else {
        _limits[key] = nextConcurrency;
        if (_autoGlobal && nextConcurrency > _globalLimit) {
          _globalLimit = nextConcurrency;
        }
      }
    }
    if (_rpmLimits[key] != nextRpm) {
      changed = true;
      _rpmTimers.remove(key)?.cancel();
      if (nextRpm == null) {
        _rpmLimits.remove(key);
        _rpmStarts.remove(key);
      } else {
        _rpmLimits[key] = nextRpm;
      }
    }
    if (changed) {
      _drain();
    }
  }

  /// 排队时取消会直接移除；开始后由传输层响应同一个取消信号并清理订阅。
  Future<T> run<T>(
    Uri endpoint,
    Completer<void> abort,
    Future<T> Function() attempt, {
    String? scope,
    int? maxConcurrency,
    int? rpmLimit,
  }) async {
    if (abort.isCompleted) throw http.RequestAbortedException(endpoint);
    final key = _key(endpoint, scope);
    if (maxConcurrency != null) {
      final next = _validate(maxConcurrency);
      _limits[key] = next;
      if (_autoGlobal && next > _globalLimit) {
        _globalLimit = next;
      }
    }
    if (rpmLimit != null) {
      final next = _validate(rpmLimit);
      if (_rpmLimits[key] != next) {
        _rpmTimers.remove(key)?.cancel();
        _rpmLimits[key] = next;
      }
    }
    final now = _now();
    if (_active < _globalLimit && _available(key, now)) {
      _reserve(key, now);
      notifyListeners();
    } else {
      final lane = Zone.current[_priority] == ModelRequestPriority.background
          ? _background
          : _foreground;
      final pending = _Pending(key);
      lane.add(pending);
      _syncRpmTimers(now);
      unawaited(
        abort.future.then((_) {
          if (lane.remove(pending)) {
            pending.ready.completeError(http.RequestAbortedException(endpoint));
            _syncRpmTimers(_now());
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

  ListQueue<DateTime>? _pruneRpm(_Endpoint key, DateTime now) {
    final history = _rpmStarts[key];
    if (history == null) return null;
    final cutoff = now.subtract(_rpmWindow);
    while (history.isNotEmpty && !history.first.isAfter(cutoff)) {
      history.removeFirst();
    }
    if (history.isEmpty) {
      _rpmStarts.remove(key);
      return null;
    }
    return history;
  }

  bool _rpmReady(_Endpoint key, DateTime now) {
    final rpmLimit = _rpmLimits[key];
    if (rpmLimit == null) return true;
    final history = _pruneRpm(key, now);
    return history == null || history.length < rpmLimit;
  }

  bool _available(_Endpoint key, [DateTime? now]) =>
      (_running[key] ?? 0) < _capacity(key) &&
      (!_autoEndpoints ||
          _limits.containsKey(key) ||
          _windows[key]?.cooldown == null) &&
      _rpmReady(key, now ?? _now());

  void _reserve(_Endpoint key, [DateTime? now]) {
    _sample();
    _active++;
    _running[key] = (_running[key] ?? 0) + 1;
    if (_rpmLimits.containsKey(key)) {
      final currentNow = now ?? _now();
      final history = _rpmStarts.putIfAbsent(key, ListQueue<DateTime>.new);
      final cutoff = currentNow.subtract(_rpmWindow);
      while (history.isNotEmpty && !history.first.isAfter(cutoff)) {
        history.removeFirst();
      }
      history.addLast(currentNow);
    }
  }

  // 同级按到达顺序，已满端点不能阻塞另一个仍有额度的端点。
  _Pending? _eligible(Set<_Pending> lane, DateTime now) {
    for (final pending in lane) {
      if (_available(pending.key, now)) return pending;
    }
    return null;
  }

  void _syncRpmTimers(DateTime now) {
    if (_rpmTimers.isEmpty && waitingCount == 0) return;
    final waitingKeys = <_Endpoint>{
      for (final p in _foreground) p.key,
      for (final p in _background) p.key,
    };
    for (final key in _rpmTimers.keys.toList()) {
      final rpmLimit = _rpmLimits[key];
      final history = _pruneRpm(key, now);
      if (!waitingKeys.contains(key) ||
          rpmLimit == null ||
          history == null ||
          history.length < rpmLimit) {
        _rpmTimers.remove(key)?.cancel();
      }
    }
    for (final key in waitingKeys) {
      final rpmLimit = _rpmLimits[key];
      if (rpmLimit == null || _rpmTimers.containsKey(key)) continue;
      final history = _pruneRpm(key, now);
      if (history == null || history.length < rpmLimit) continue;
      final releaseIndex = history.length - rpmLimit;
      final target = history.elementAt(releaseIndex).add(_rpmWindow);
      var wait = target.difference(now);
      if (wait <= Duration.zero) {
        wait = const Duration(milliseconds: 1);
      }
      _rpmTimers[key] = Timer(wait, () {
        _rpmTimers.remove(key);
        _drain();
      });
    }
  }

  void _drain() {
    final now = _now();
    while (_active < _globalLimit && waitingCount != 0) {
      final foreground = _eligible(_foreground, now);
      final background = _eligible(_background, now);
      if (foreground == null && background == null) break;
      // 两级均可执行时，最多连续接受三个前台请求。
      final serveBackground =
          foreground == null || (background != null && _streak >= 3);
      final next = serveBackground ? background! : foreground;
      (serveBackground ? _background : _foreground).remove(next);
      _streak = serveBackground || background == null ? 0 : _streak + 1;
      _reserve(next.key, now);
      next.ready.complete();
    }
    _syncRpmTimers(now);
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
