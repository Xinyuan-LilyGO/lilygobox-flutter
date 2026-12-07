/*
 * @Description: 复用公共确认弹窗处理设备证书变化后的重新配对。
 */
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language_provider.dart';
import '../../../core/theme/provider.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/confirmation_dialog.dart';
import '../state/lan_connection.dart';
import '../state/lan_connection_manager.dart';

Future<bool> confirmDeviceRepair(
  BuildContext context,
  LanConnection session,
  String deviceId,
) async {
  final manager = context.read<LanConnectionManager?>();
  final target = manager == null ? session : manager.connectionFor(deviceId);
  if (target == null) return false;
  final l10n = context.l10n;
  final confirmed = await showAppConfirmation(
    context: context,
    theme: context.read<ThemeProvider>().themeData,
    actionKey: 'device-repair',
    destructive: true,
    title: l10n.lanRepair,
    description: l10n.lanRepairDescription,
    confirmLabel: l10n.lanRepair,
  );
  if (!confirmed || !context.mounted) return false;
  manager?.setActiveDevice(deviceId);
  final cleared = await target.resetDeviceTrust(deviceId);
  if (!cleared && context.mounted) {
    showAppNotice(ScaffoldMessenger.of(context), l10n.deviceConnectionFailed);
  }
  return cleared;
}
