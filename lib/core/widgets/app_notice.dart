/*
 * @Description: 统一应用底部操作提示入口。
 */

import 'package:material_ui/material_ui.dart';

/// 显示操作结果提示，适用于所有构建模式。
void showAppNotice(ScaffoldMessengerState messenger, String message) {
  if (!messenger.mounted) return;
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));
}
