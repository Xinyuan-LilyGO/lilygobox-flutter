/*
 * @Description: 通过 Windows 托盘通道同步菜单配色和语言，接收显示及退出操作。
 */

import 'package:flutter/services.dart';

class WindowTray {
  static const channel = MethodChannel('lilygobox/tray');

  WindowTray({
    required Future<void> Function() onShow,
    required Future<void> Function() onExit,
    Future<void> Function(String tag)? onNotificationClicked,
  }) {
    channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'show':
          await onShow();
        case 'exit':
          await onExit();
        case 'notificationClicked':
          final tag = call.arguments is String ? call.arguments as String : '';
          if (onNotificationClicked != null) {
            await onNotificationClicked(tag);
          } else {
            await onShow();
          }
      }
    });
  }

  Future<bool> configure(Map<String, Object> appearance) async =>
      await channel.invokeMethod<bool>('configure', appearance) ?? false;

  // 原生层再次检查图标是否有效，避免托盘不可用时把窗口隐藏后无法找回。
  Future<bool> hide() async =>
      await channel.invokeMethod<bool>('hide') ?? false;

  Future<bool> showNotification({
    required String title,
    required String body,
    String tag = '',
  }) async =>
      await channel.invokeMethod<bool>('notify', {
        'title': title,
        'body': body,
        'tag': tag,
      }) ??
      false;

  Future<void> clearNotification(String tag) async {
    if (tag.isEmpty) return;
    await channel.invokeMethod<void>('clearNotification', tag);
  }

  Future<void> flashTaskbar() async {
    await channel.invokeMethod<void>('flashTaskbar');
  }

  Future<void> stopFlashTaskbar() async {
    await channel.invokeMethod<void>('stopFlashTaskbar');
  }

  void dispose() => channel.setMethodCallHandler(null);
}
