/*
 * @Description: 原生 Win32/DWM 桌面窗口封装与通道桥接，替代 window_manager 插件。
 */

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

typedef ListenerId = int;

enum ResizeEdge {
  left,
  right,
  top,
  bottom,
  topLeft,
  topRight,
  bottomLeft,
  bottomRight,
}

class EventRequest {
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  bool cancel() {
    _cancelled = true;
    return true;
  }
}

sealed class WindowEvent {
  const WindowEvent({required this.windowId});

  final int windowId;
}

class WindowMaximizedEvent extends WindowEvent {
  const WindowMaximizedEvent({required super.windowId});
}

class WindowRestoredEvent extends WindowEvent {
  const WindowRestoredEvent({required super.windowId});
}

class WindowFocusedEvent extends WindowEvent {
  const WindowFocusedEvent({required super.windowId});
}

class WindowBlurredEvent extends WindowEvent {
  const WindowBlurredEvent({required super.windowId});
}

class WindowMovedEvent extends WindowEvent {
  const WindowMovedEvent({required super.windowId, this.newPosition});

  final Offset? newPosition;
}

class WindowResizedEvent extends WindowEvent {
  const WindowResizedEvent({required super.windowId, this.newSize});

  final Size? newSize;
}

class WindowCloseRequestedEvent extends WindowEvent {
  const WindowCloseRequestedEvent({
    required super.windowId,
    required this.request,
  });

  final EventRequest request;
}

/// 桌面窗口抽象接口；Windows 端由 runner 原生 Win32/DWM 通道实现。
abstract class Window {
  bool get isMaximized;
  bool get isMinimized;
  bool get isFocused;
  bool get hasShadow;

  set minimumSize(Size size);
  set backgroundColor(Color color);
  set isVisibleInTaskbar(bool value);
  set hasShadow(bool value);

  Future<void> configure({
    required Size size,
    required Size minimumSize,
    bool frameless = true,
    bool visibleInTaskbar = true,
    bool hasShadow = false,
    bool transparent = true,
    bool center = true,
  });

  void setSize(Size size, [bool animate = false]);
  void setFrameless(bool frameless);
  void center();
  void show();
  void focus();
  void minimize();
  void maximize();
  void unmaximize();
  void restore();
  bool close();
  void startDragging();
  void startResizing(ResizeEdge edge);

  ListenerId addListener(FutureOr<void> Function(WindowEvent) callback);
  bool removeListener(ListenerId id);
}

class NativeDesktopWindow implements Window {
  NativeDesktopWindow(this.handle) {
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  static const MethodChannel _channel = MethodChannel('lilygobox/window');

  final int handle;
  final Map<ListenerId, FutureOr<void> Function(WindowEvent)> _listeners = {};
  ListenerId _nextListenerId = 1;

  bool _isMaximized = false;
  bool _isMinimized = false;
  bool _isFocused = true;
  bool _hasShadow = false;
  Size _minimumSize = const Size(500, 400);
  Color _backgroundColor = Colors.transparent;
  bool _isVisibleInTaskbar = true;

  @override
  bool get isMaximized => _isMaximized;

  @override
  bool get isMinimized => _isMinimized;

  @override
  bool get isFocused => _isFocused;

  @override
  bool get hasShadow => _hasShadow;

  @override
  set minimumSize(Size size) => _minimumSize = size;

  @override
  set backgroundColor(Color color) {
    _backgroundColor = color;
    final argb =
        ((color.a * 255).round() << 24) |
        ((color.r * 255).round() << 16) |
        ((color.g * 255).round() << 8) |
        (color.b * 255).round();
    unawaited(_invokeVoid('setBackgroundColor', argb));
  }

  @override
  set isVisibleInTaskbar(bool value) => _isVisibleInTaskbar = value;

  @override
  set hasShadow(bool value) => _hasShadow = value;

  Future<void> syncState() async {
    try {
      final state = await _channel.invokeMapMethod<String, dynamic>('getState');
      if (state == null) return;
      _isMaximized = state['isMaximized'] == true;
      _isMinimized = state['isMinimized'] == true;
      _isFocused = state['isFocused'] != false;
      if (state['hasShadow'] is bool) _hasShadow = state['hasShadow'] as bool;
    } on MissingPluginException {
      // 测试环境未挂载原生通道时保持默认值。
    } on PlatformException catch (error) {
      debugPrint('Cannot read native window state: ${error.code}');
    }
  }

  @override
  Future<void> configure({
    required Size size,
    required Size minimumSize,
    bool frameless = true,
    bool visibleInTaskbar = true,
    bool hasShadow = false,
    bool transparent = true,
    bool center = true,
  }) async {
    _minimumSize = minimumSize;
    _isVisibleInTaskbar = visibleInTaskbar;
    _hasShadow = hasShadow;
    _backgroundColor = transparent ? Colors.transparent : _backgroundColor;
    try {
      await _channel.invokeMethod<void>('configure', {
        'width': size.width,
        'height': size.height,
        'minimumWidth': _minimumSize.width,
        'minimumHeight': _minimumSize.height,
        'frameless': frameless,
        'visibleInTaskbar': _isVisibleInTaskbar,
        'hasShadow': _hasShadow,
        'transparent': transparent,
        'center': center,
      });
      await syncState();
    } on MissingPluginException {
      // 非 Windows 或测试宿主忽略。
    }
  }

  @override
  void setSize(Size size, [bool animate = false]) {
    unawaited(
      configure(
        size: size,
        minimumSize: _minimumSize,
        visibleInTaskbar: _isVisibleInTaskbar,
        hasShadow: _hasShadow,
        transparent: _backgroundColor.a == 0,
        center: false,
      ),
    );
  }

  @override
  void setFrameless(bool frameless) {}

  @override
  void center() {}

  @override
  void show() {
    _isMinimized = false;
    unawaited(_invokeVoid('show'));
  }

  @override
  void focus() {
    _isFocused = true;
    unawaited(_invokeVoid('focus'));
  }

  @override
  void minimize() {
    _isMinimized = true;
    unawaited(_invokeVoid('minimize'));
  }

  @override
  void maximize() {
    _isMaximized = true;
    _isMinimized = false;
    unawaited(_invokeVoid('maximize'));
  }

  @override
  void unmaximize() {
    _isMaximized = false;
    unawaited(_invokeVoid('unmaximize'));
  }

  @override
  void restore() {
    _isMinimized = false;
    unawaited(_invokeVoid('restore'));
  }

  @override
  bool close() {
    unawaited(_invokeVoid('close'));
    return true;
  }

  @override
  void startDragging() {
    unawaited(_invokeVoid('startDragging'));
  }

  @override
  void startResizing(ResizeEdge edge) {
    unawaited(_invokeVoid('startResizing', edge.name));
  }

  @override
  ListenerId addListener(FutureOr<void> Function(WindowEvent) callback) {
    final id = _nextListenerId++;
    _listeners[id] = callback;
    return id;
  }

  @override
  bool removeListener(ListenerId id) => _listeners.remove(id) != null;

  Future<void> _invokeVoid(String method, [Object? arguments]) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // 测试环境未挂载原生通道时忽略。
    } on PlatformException catch (error) {
      debugPrint('Window action $method failed: ${error.code}');
    }
  }

  Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method != 'windowEvent' || call.arguments is! Map) return;
    final map = call.arguments as Map;
    final type = map['type'];
    if (map['isMaximized'] is bool) _isMaximized = map['isMaximized'] as bool;
    if (map['isMinimized'] is bool) _isMinimized = map['isMinimized'] as bool;

    WindowEvent? event;
    switch (type) {
      case 'maximized':
        _isMaximized = true;
        _isMinimized = false;
        event = WindowMaximizedEvent(windowId: handle);
      case 'restored':
        _isMinimized = false;
        event = WindowRestoredEvent(windowId: handle);
      case 'focused':
        _isFocused = true;
        event = WindowFocusedEvent(windowId: handle);
      case 'blurred':
        _isFocused = false;
        event = WindowBlurredEvent(windowId: handle);
      case 'moved':
        event = WindowMovedEvent(windowId: handle);
      case 'resized':
        event = WindowResizedEvent(windowId: handle);
      case 'closeRequested':
        event = WindowCloseRequestedEvent(
          windowId: handle,
          request: EventRequest(),
        );
    }
    if (event == null) return;
    for (final listener in _listeners.values.toList(growable: false)) {
      await listener(event);
    }
  }
}

/// 当前 Dart isolate 仅保留一个窗口封装，重启后也遵循此规则。
class DesktopWindowBinding {
  DesktopWindowBinding({
    required this.readNativeHandle,
    required this.wrapNativeHandle,
  });

  final Future<int?> Function() readNativeHandle;
  final Window? Function(int) wrapNativeHandle;
  Window? _window;
  Future<Window>? _initializing;

  Window? get window => _window;

  Future<Window> initialize() {
    if (_window case final window?) return Future.value(window);
    return _initializing ??= _bind();
  }

  Future<Window> _bind() async {
    try {
      final handle = await readNativeHandle();
      if (handle == null || handle == 0) {
        throw StateError('The Windows runner did not provide a window handle');
      }
      final window = wrapNativeHandle(handle);
      if (window == null) {
        throw StateError('Unable to bind the Windows runner window');
      }
      return _window = window;
    } finally {
      _initializing = null;
    }
  }
}

const _layoutChannel = MethodChannel('lilygobox/window_layout');
final _windowsBinding = DesktopWindowBinding(
  readNativeHandle: () => _layoutChannel.invokeMethod<int>('getWindowHandle'),
  wrapNativeHandle: NativeDesktopWindow.new,
);

Future<Window?> initializeDesktopWindow() async {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
    final window = await _windowsBinding.initialize();
    if (window is NativeDesktopWindow) await window.syncState();
    return window;
  }
  return _windowsBinding.window;
}

/// 所有控件都使用 runner 的窗口，即使焦点位于其他窗口。
Window? currentDesktopWindow() => _windowsBinding.window;

/// 纯 Flutter 标题栏拖拽区域：拖动移动窗口，双击切换最大化/还原。
class DragToMoveArea extends StatelessWidget {
  const DragToMoveArea({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) => currentDesktopWindow()?.startDragging(),
      onDoubleTap: () {
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
          unawaited(_layoutChannel.invokeMethod<void>('toggleMaximize'));
          return;
        }
        final window = currentDesktopWindow();
        if (window == null) return;
        if (window.isMaximized) {
          window.unmaximize();
        } else {
          window.maximize();
        }
      },
      child: child,
    );
  }
}
