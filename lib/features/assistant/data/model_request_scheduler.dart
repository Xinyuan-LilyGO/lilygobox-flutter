import 'dart:async';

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

/// 所有端点共享总额度，单端点还受独立上限约束。仅在 HTTP 尝试期间占用额度。
class ModelRequestScheduler extends ChangeNotifier {
  ModelRequestScheduler({int globalLimit = 4, int defaultLimit = 4})
    : _globalLimit = _validate(globalLimit),
      _defaultLimit = _validate(defaultLimit);

  static final shared = ModelRequestScheduler();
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
    if (value == _globalLimit) return;
    _globalLimit = _validate(value);
    _drain();
  }

  static int _validate(int value) {
    if (value < 1) throw RangeError.value(value, 'limit', 'Must be positive');
    return value;
  }

  int get defaultLimit => _defaultLimit;
  set defaultLimit(int value) {
    if (value == _defaultLimit) return;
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
    // 从队列移出时已预留名额；即使唤醒与取消同时发生也必须归还一次。
    try {
      if (abort.isCompleted) throw http.RequestAbortedException(endpoint);
      return await attempt();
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
      (_running[key] ?? 0) < (_limits[key] ?? _defaultLimit);

  void _reserve(_Endpoint key) {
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
    notifyListeners();
  }
}

class _Pending {
  _Pending(this.key);
  final _Endpoint key;
  final ready = Completer<void>();
}
