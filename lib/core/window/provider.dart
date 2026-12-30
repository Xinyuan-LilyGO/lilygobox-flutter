/*
 * @Description: 管理桌面窗口状态、托盘后台运行及保存配置后的完整退出。
 */

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../keyboard/shortcut_modifiers.dart';
import 'desktop_window.dart';
import 'tray.dart';

/// 桌面窗口状态和窗口操作入口。
///
/// 这里只处理最大化、焦点、最小化、关闭等系统窗口行为；应用内页面切换放在 AppNavigationProvider。
class WindowProvider with ChangeNotifier {
  Window? _window;
  ListenerId? _listener;
  bool _isMaximized = false;
  bool _isFocused = true;
  bool _isHidden = false;

  bool get isMaximized => _isMaximized;
  bool get isFocused => _isFocused;
  bool get isHidden => _isHidden;
  bool get isInBackground =>
      !_isFocused || _isHidden || (_window?.isMinimized ?? false);

  void Function(String tag)? onNotificationClicked;

  WindowProvider({this.beforeClose, Window? window})
    : _useNativeMaximize =
          window == null &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.windows {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
      _tray = WindowTray(
        onShow: show,
        onExit: exit,
        onNotificationClicked: _handleNotificationClicked,
      );
    }
    if (_desktop) {
      _window = window ?? currentDesktopWindow();
      _listener = _window?.addListener(_onWindowEvent);
      if (_useNativeFocus) {
        _focusChannel.setMethodCallHandler((call) async {
          if (call.method == 'focusChanged' && call.arguments is bool) {
            _focusRevision++;
            _nativeFocusAvailable = true;
            _setFocused(call.arguments as bool);
          }
        });
      }
      unawaited(_init());
    }
  }

  final Future<bool> Function()? beforeClose;
  final bool _useNativeMaximize;
  static const _layoutChannel = MethodChannel('lilygobox/window_layout');
  static const _focusChannel = MethodChannel('lilygobox/window_focus');
  int _focusRevision = 0;
  bool _nativeFocusAvailable = false;
  bool get _useNativeFocus =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  void _setFocused(bool focused) {
    if (_disposed || _isFocused == focused) return;
    _isFocused = focused;
    if (focused) {
      _isHidden = false;
      unawaited(stopFlashTaskbar());
    }
    AppShortcutModifiers.instance.onWindowFocusChanged(focused);
    notifyListeners();
  }

  Future<void> _handleNotificationClicked(String tag) async {
    await show();
    onNotificationClicked?.call(tag);
  }

  Future<bool> showNotification({
    required String title,
    required String body,
    String tag = '',
  }) async {
    final tray = _tray;
    if (tray == null || _disposed) return false;
    try {
      return await tray.showNotification(title: title, body: body, tag: tag);
    } on MissingPluginException {
      return false;
    } on PlatformException catch (error) {
      debugPrint('Notification failed: ${error.code}');
      return false;
    }
  }

  Future<void> clearNotification(String tag) async {
    final tray = _tray;
    if (tray == null || _disposed || tag.isEmpty) return;
    try {
      await tray.clearNotification(tag);
    } on MissingPluginException {
      // 非 Windows 原生宿主忽略清除通知请求。
    } on PlatformException catch (error) {
      debugPrint('Clear notification failed: ${error.code}');
    }
  }

  Future<void> flashTaskbar() async {
    final tray = _tray;
    if (tray == null || _disposed) return;
    try {
      await tray.flashTaskbar();
    } on MissingPluginException {
      // 非 Windows 原生宿主忽略闪烁请求。
    } on PlatformException catch (error) {
      debugPrint('Taskbar flash failed: ${error.code}');
    }
  }

  Future<void> stopFlashTaskbar() async {
    final tray = _tray;
    if (tray == null || _disposed) return;
    try {
      await tray.stopFlashTaskbar();
    } on MissingPluginException {
      // 非 Windows 原生宿主忽略停止闪烁请求。
    } on PlatformException catch (error) {
      debugPrint('Stop taskbar flash failed: ${error.code}');
    }
  }

  bool _closing = false;
  bool _nativeCloseAllowed = false;
  WindowTray? _tray;
  bool _hiding = false;
  bool _disposed = false;
  Map<String, Object>? _trayAppearance;

  Future<void> configureTray(Map<String, Object> appearance) async {
    if (_tray == null || mapEquals(_trayAppearance, appearance)) return;
    try {
      if (await _tray!.configure(appearance)) _trayAppearance = appearance;
    } catch (error) {
      debugPrint('Tray configuration failed: $error');
    }
  }

  bool get _desktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS);

  @override
  void dispose() {
    _disposed = true;
    if (_useNativeFocus) _focusChannel.setMethodCallHandler(null);
    _tray?.dispose();
    if (_listener case final listener?) _window?.removeListener(listener);
    super.dispose();
  }

  Future<void> _init() async {
    _isMaximized = _window?.isMaximized ?? false;
    _isFocused = _window?.isFocused ?? true;
    if (!_disposed) notifyListeners();
    if (_useNativeFocus) {
      final revision = _focusRevision;
      try {
        final focused = await _focusChannel.invokeMethod<bool>('isFocused');
        _nativeFocusAvailable = true;
        if (revision == _focusRevision && focused != null) _setFocused(focused);
      } on MissingPluginException {
        // 组件测试或其他宿主仍使用窗口库事件。
      } on PlatformException catch (error) {
        debugPrint('Cannot read window focus: ${error.code}');
      }
    }
  }

  void _onWindowEvent(WindowEvent event) {
    switch (event) {
      case WindowMaximizedEvent():
        _isMaximized = true;
      case WindowRestoredEvent():
        // 从最小化恢复也会发送此事件，读取窗口实际状态以保留最大化外观。
        _isMaximized = _window?.isMaximized ?? false;
      case WindowFocusedEvent():
        if (_nativeFocusAvailable) return;
        _isFocused = true;
        AppShortcutModifiers.instance.onWindowFocusChanged(true);
      case WindowBlurredEvent():
        if (_nativeFocusAvailable) return;
        _isFocused = false;
        AppShortcutModifiers.instance.onWindowFocusChanged(false);
      case WindowCloseRequestedEvent():
        if (!_nativeCloseAllowed) {
          event.request.cancel();
          if (!_closing) unawaited(close());
        }
      default:
        return;
    }
    if (!_disposed) notifyListeners();
  }

  // 处理窗口最大化/还原操作
  Future<void> handleMaximizeRestore() async {
    final window = _window;
    if (_disposed || window == null) return;
    if (_useNativeMaximize) {
      try {
        await _layoutChannel.invokeMethod<void>('toggleMaximize');
        return;
      } on MissingPluginException {
        // 其他宿主和测试运行器继续使用跨平台窗口 API。
      }
    }
    // 原生状态同步改变，而 nativeapi 会稍后发送事件。
    // 查询实际状态，避免连续点击重复执行同一操作。
    if (window.isMaximized) {
      window.unmaximize();
    } else {
      window.maximize();
    }
  }

  // 最小化窗口
  Future<void> minimize() async {
    _window?.minimize();
  }

  // Windows 关闭只隐藏窗口，保留页面、设备任务和登录状态。
  Future<void> close({bool discardUnsaved = false}) async {
    if (discardUnsaved || _tray == null) {
      await exit(discardUnsaved: discardUnsaved);
      return;
    }
    if (_closing || _hiding) return;
    _hiding = true;
    try {
      final hidden = await _tray!.hide();
      if (hidden) {
        _isHidden = true;
      } else {
        await minimize();
      }
    } catch (error) {
      debugPrint('Tray unavailable, minimizing instead: $error');
      await minimize();
    } finally {
      _hiding = false;
    }
  }

  Future<void> show() async {
    if (_closing || _disposed) return;
    _isHidden = false;
    if (_window?.isMinimized == true) _window?.restore();
    _window?.show();
    _window?.focus();
    unawaited(stopFlashTaskbar());
  }

  // 仅显式退出才等待配置保存，并进入原有系统关闭流程。
  Future<bool> exit({
    bool discardUnsaved = false,
    Future<void> Function()? beforeNativeClose,
  }) async {
    final window = _window;
    if (_closing || _disposed || window == null) return false;
    _closing = true;
    try {
      if (!discardUnsaved && beforeClose != null && !await beforeClose!()) {
        _closing = false;
        await show();
        return false;
      }
      if (beforeNativeClose != null) await beforeNativeClose();
      // 保存完成后走系统正常关闭流程，避免直接退出消息循环时窗口
      // 仍停留在屏幕上等待引擎释放；保持关闭标记以忽略二次关闭事件。
      _nativeCloseAllowed = true;
      if (!window.close()) {
        throw StateError('Window close was cancelled');
      }
      return true;
    } catch (_) {
      _nativeCloseAllowed = false;
      _closing = false;
      await show();
      rethrow;
    }
  }
}
