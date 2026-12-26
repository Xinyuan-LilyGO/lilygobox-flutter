/*
 * @Description: 统一管理快捷键与多选修饰键状态，屏蔽 Windows 徽标键误触并清理失焦残留键态。
 */

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 全局快捷键与多选修饰键状态源。
///
/// 解决 Windows 桌面端两个系统级问题：
/// 1. `Win`（`metaLeft` / `metaRight`）属于系统键，按下打开开始菜单后窗口立即失焦，
///    Windows 端不应把 `Meta` 当作应用内主修饰键（仅非 Windows 平台将 `Meta` 视为 `Ctrl` 等价键）。
/// 2. 经由 `Win+Shift+S`、`Alt+Tab`、`Ctrl+Esc` 等切走窗口时，系统不会补发 `WM_KEYUP`，
///    导致 Flutter 的 [HardwareKeyboard] 长期残留修饰键按下态；窗口失焦/回焦时自动抑制并
///    对照物理按键状态校准，避免鼠标点击意外触发多选或改写滚轮/回车行为。
class AppShortcutModifiers extends ChangeNotifier {
  static final AppShortcutModifiers instance = AppShortcutModifiers._();

  AppShortcutModifiers._();

  static const _focusChannel = MethodChannel('lilygobox/window_focus');

  bool _handlerRegistered = false;
  bool _staleControl = false;
  bool _staleShift = false;
  bool _staleAlt = false;
  bool _staleMeta = false;
  int _syncGeneration = 0;

  void _ensureHandler() {
    if (_handlerRegistered) return;
    _handlerRegistered = true;
    HardwareKeyboard.instance.addHandler(_onKeyEvent);
  }

  /// 当前有效的 `Ctrl` 状态（过滤失焦残留）。
  bool get isControlPressed =>
      HardwareKeyboard.instance.isControlPressed && !_staleControl;

  /// 当前有效的 `Shift` 状态（过滤失焦残留）。
  bool get isShiftPressed =>
      HardwareKeyboard.instance.isShiftPressed && !_staleShift;

  /// 当前有效的 `Alt` 状态（过滤失焦残留）。
  bool get isAltPressed =>
      HardwareKeyboard.instance.isAltPressed && !_staleAlt;

  /// 当前有效的 `Meta` 状态（过滤失焦残留）。
  bool get isMetaPressed =>
      HardwareKeyboard.instance.isMetaPressed && !_staleMeta;

  /// 应用内主快捷键／加选修饰键：Windows 仅认 `Ctrl`，其余平台认 `Ctrl` 或 `Meta`（macOS `Cmd`）。
  bool get isPrimaryPressed =>
      isControlPressed ||
      (defaultTargetPlatform != TargetPlatform.windows && isMetaPressed);

  /// 卡片点击进入多选／范围选的修饰键组合。
  bool get isSelectionModifierPressed => isPrimaryPressed || isShiftPressed;

  /// 由窗口焦点变化回调触发：失焦时立即抑制当前已按下的修饰键，回焦时向原生端核对真实物理按键。
  void onWindowFocusChanged(bool focused) {
    _ensureHandler();
    final kb = HardwareKeyboard.instance;
    if (!focused) {
      var changed = false;
      if (kb.isControlPressed && !_staleControl) {
        _staleControl = true;
        changed = true;
      }
      if (kb.isShiftPressed && !_staleShift) {
        _staleShift = true;
        changed = true;
      }
      if (kb.isAltPressed && !_staleAlt) {
        _staleAlt = true;
        changed = true;
      }
      if (kb.isMetaPressed && !_staleMeta) {
        _staleMeta = true;
        changed = true;
      }
      if (changed) notifyListeners();
      return;
    }

    // 窗口重新获焦时，若无任何待校准按键则清理残留标记；否则先保持抑制再异步核对物理键。
    var changed = false;
    if (!kb.isControlPressed && _staleControl) {
      _staleControl = false;
      changed = true;
    }
    if (!kb.isShiftPressed && _staleShift) {
      _staleShift = false;
      changed = true;
    }
    if (!kb.isAltPressed && _staleAlt) {
      _staleAlt = false;
      changed = true;
    }
    if (!kb.isMetaPressed && _staleMeta) {
      _staleMeta = false;
      changed = true;
    }
    final needsSync =
        kb.isControlPressed ||
        kb.isShiftPressed ||
        kb.isAltPressed ||
        kb.isMetaPressed;
    if (needsSync) {
      if (kb.isControlPressed && !_staleControl) {
        _staleControl = true;
        changed = true;
      }
      if (kb.isShiftPressed && !_staleShift) {
        _staleShift = true;
        changed = true;
      }
      if (kb.isAltPressed && !_staleAlt) {
        _staleAlt = true;
        changed = true;
      }
      if (kb.isMetaPressed && !_staleMeta) {
        _staleMeta = true;
        changed = true;
      }
    }
    if (changed) notifyListeners();
    if (needsSync && !kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
      unawaited(_syncWindowsPhysicalModifiers());
    }
  }

  Future<void> _syncWindowsPhysicalModifiers() async {
    final generation = ++_syncGeneration;
    try {
      final raw = await _focusChannel.invokeMapMethod<String, bool>(
        'physicalModifiers',
      );
      if (raw == null || generation != _syncGeneration) return;
      final kb = HardwareKeyboard.instance;
      final nextControl = kb.isControlPressed && !(raw['control'] ?? false);
      final nextShift = kb.isShiftPressed && !(raw['shift'] ?? false);
      final nextAlt = kb.isAltPressed && !(raw['alt'] ?? false);
      final nextMeta = kb.isMetaPressed && !(raw['meta'] ?? false);
      if (_staleControl != nextControl ||
          _staleShift != nextShift ||
          _staleAlt != nextAlt ||
          _staleMeta != nextMeta) {
        _staleControl = nextControl;
        _staleShift = nextShift;
        _staleAlt = nextAlt;
        _staleMeta = nextMeta;
        notifyListeners();
      }
    } on MissingPluginException {
      // 测试环境或非 Windows 宿主无此原生通道。
    } on PlatformException {
      // 无法读取原生按键状态时保持保守抑制。
    }
  }

  bool _onKeyEvent(KeyEvent event) {
    final key = event.logicalKey;
    final kb = HardwareKeyboard.instance;
    final isControl =
        key == LogicalKeyboardKey.controlLeft ||
        key == LogicalKeyboardKey.controlRight;
    final isShift =
        key == LogicalKeyboardKey.shiftLeft ||
        key == LogicalKeyboardKey.shiftRight;
    final isAlt =
        key == LogicalKeyboardKey.altLeft ||
        key == LogicalKeyboardKey.altRight;
    final isMeta =
        key == LogicalKeyboardKey.metaLeft ||
        key == LogicalKeyboardKey.metaRight;

    if (event is KeyDownEvent && !event.synthesized) {
      if (isControl) _staleControl = false;
      if (isShift) _staleShift = false;
      if (isAlt) _staleAlt = false;
      if (isMeta) _staleMeta = false;
    } else if (event is KeyUpEvent) {
      if (!kb.isControlPressed) _staleControl = false;
      if (!kb.isShiftPressed) _staleShift = false;
      if (!kb.isAltPressed) _staleAlt = false;
      if (!kb.isMetaPressed) _staleMeta = false;
    }

    if (isControl ||
        isShift ||
        (isMeta && defaultTargetPlatform != TargetPlatform.windows)) {
      notifyListeners();
    }
    return false;
  }

  @override
  void addListener(VoidCallback listener) {
    _ensureHandler();
    super.addListener(listener);
  }

  @visibleForTesting
  void resetForTesting() {
    _syncGeneration++;
    _staleControl = false;
    _staleShift = false;
    _staleAlt = false;
    _staleMeta = false;
  }
}
