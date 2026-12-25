/*
 * @Description: 初始化桌面无边框窗口，配置尺寸、显示状态和焦点。
 */

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/window/desktop_window.dart';

Future<void> configureDesktopWindow() async {
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.windows &&
          defaultTargetPlatform != TargetPlatform.linux &&
          defaultTargetPlatform != TargetPlatform.macOS)) {
    return;
  }
  final window = await initializeDesktopWindow();
  if (window == null) throw StateError('Desktop window is unavailable');
  await window.configure(
    size: const Size(1280, 850),
    minimumSize: const Size(500, 400),
    frameless: true,
    visibleInTaskbar: true,
    // 窗口阴影由 AppWindowFrame 绘制，禁用原生阴影，避免重复叠加。
    hasShadow: false,
    transparent: true,
    center: true,
  );
  if (defaultTargetPlatform != TargetPlatform.windows) {
    window.show();
    window.focus();
  }
}
