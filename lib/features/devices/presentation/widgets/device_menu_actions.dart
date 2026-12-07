/*
 * @Description: 主页与设备详情菜单共用连接操作及删除确认。
 */
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../app/shell/state/provider.dart';
import '../../../../core/context_menu/right_click_menu.dart';
import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/provider.dart';
import '../../../../core/widgets/app_notice.dart';
import '../../../../core/widgets/confirmation_dialog.dart';
import '../../state/lan_connection.dart';
import '../../state/lan_connection_manager.dart';
import '../../state/manager_provider.dart';
import '../confirm_repair.dart';

/// 两处菜单共用状态判定，关闭菜单后执行连接或断开确认。
RightClickMenuItem deviceConnectionMenuItem(
  BuildContext context,
  String id,
  VoidCallback closeMenu, {
  bool showDivider = false,
}) {
  final connections = context.watch<LanConnectionManager?>();
  final session = connections == null
      ? context.watch<LanConnection?>()
      : connections.connectionFor(id);
  final device = context.watch<DeviceManagerProvider>().lanDevice(id);
  final selected = session != null && session.device?.id == id;
  final online = selected && session.connected;
  final busy = selected && session.busy;
  final identityChanged = selected && session.identityChanged;
  return RightClickMenuItem(
    showDivider: showDivider,
    // 身份变化后点击会先清空本地授权，名称随实际动作显示，避免显示成普通重连。
    label: online
        ? context.l10n.lanDisconnect
        : busy
        ? context.l10n.cancelConnection
        : identityChanged
        ? context.l10n.lanRepair
        : context.l10n.retryConnection,
    icon: online ? Symbols.link_off : Symbols.link,
    isEnabled:
        online ||
        busy ||
        (device != null && session?.busy != true && session?.connected != true),
    onTap: () async {
      closeMenu();
      connections?.setActiveDevice(id);
      final target = connections?.ensureConnectionFor(id) ?? session;
      if (target == null) return;
      if (online) {
        final confirmed = await showAppConfirmation(
          context: context,
          theme: context.read<ThemeProvider>().themeData,
          actionKey: 'device-disconnect',
          title: context.l10n.lanDisconnectConfirmTitle,
          description: context.l10n.lanDisconnectDescription,
          confirmLabel: context.l10n.lanDisconnect,
        );
        if (confirmed &&
            context.mounted &&
            target.device?.id == id &&
            target.connected) {
          target.disconnect();
        }
      } else if (busy) {
        target.disconnect();
      } else if (device != null) {
        if (selected &&
            target.identityChanged &&
            !await confirmDeviceRepair(context, target, id)) {
          return;
        }
        if (context.mounted && !target.busy && !target.connected) {
          await target.connect(device);
        }
      }
    },
  );
}

/// 删除前确认，先清除本机凭证，再删除配置并返回主页。
Future<void> deleteDeviceFromDetail(BuildContext context, String id) async {
  final manager = context.read<DeviceManagerProvider>();
  final connections = context.read<LanConnectionManager?>();
  final session = connections == null ? context.read<LanConnection?>() : null;
  final shell = context.read<AppShellProvider>();
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  final confirmed = await showAppConfirmation(
    context: context,
    theme: context.read<ThemeProvider>().themeData,
    actionKey: 'delete-device',
    destructive: true,
    title: l10n.deleteDeviceConfirmTitle,
    description: l10n.deleteDeviceConfirmDescription(manager.displayName(id)),
    confirmLabel: l10n.delete,
  );
  if (!confirmed || !context.mounted || !manager.addedDevices.contains(id)) {
    return;
  }
  var deleted = false;
  try {
    connections?.setActiveDevice(id);
    final saved = manager.lanDevice(id);
    if (saved != null && connections != null) {
      await connections.forgetDevice(id);
    }
    final cleared =
        saved == null ||
        (connections != null
            ? connections.connectionFor(id) == null
            : await session?.forgetDevice(id) == true);
    if (cleared) {
      deleted = await manager.removeDeviceAndSave(id);
      if (deleted) shell.updateSelectedIndex(0);
    }
  } catch (_) {
    deleted = false;
  }
  if (messenger.mounted) {
    showAppNotice(
      messenger,
      deleted ? l10n.deleteDeviceSucceeded : l10n.deleteDeviceFailed,
    );
  }
}
