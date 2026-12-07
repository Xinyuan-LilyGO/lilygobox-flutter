/*
 * @Description: 同步应用级设备连接，保存设备资料并记录本轮添加结果。
 */

import 'package:flutter/foundation.dart';

import '../features/devices/state/lan_connection.dart';
import '../features/devices/state/lan_connection_manager.dart';
import '../features/devices/state/manager_provider.dart';
import 'navigation/provider.dart';

class DeviceConnectionCoordinator {
  DeviceConnectionCoordinator({
    LanConnectionManager? manager,
    LanConnection? connection,
    required this.devices,
    required this.navigation,
  }) : assert((manager == null) != (connection == null)),
       _source = manager ?? connection!,
       _manager = manager,
       _legacyConnection = connection {
    _connectedDeviceIds = {
      for (final connection in _connectedConnections)
        if (connection.device case final device?) device.id,
    };
    _source.addListener(_connectionChanged);
  }

  final Listenable _source;
  final LanConnectionManager? _manager;
  final LanConnection? _legacyConnection;
  final DeviceManagerProvider devices;
  final AppNavigationProvider navigation;
  late Set<String> _connectedDeviceIds;

  Iterable<LanConnection> get _connectedConnections =>
      _manager?.connectedConnections ??
      [
        if (_legacyConnection case final connection? when connection.connected)
          connection,
      ];

  // 记录本轮成功结果，页面尚未构建时也不会漏掉；旧连接心跳不算新添加。
  void _connectionChanged() {
    final connectedDevices = {
      for (final connection in _connectedConnections)
        ?connection.device?.id: ?connection.device,
    };
    final previouslyConnected = _connectedDeviceIds;
    _connectedDeviceIds = connectedDevices.keys.toSet();
    for (final device in connectedDevices.values) {
      devices.addLanDevice(device);
      if (!previouslyConnected.contains(device.id) &&
          navigation.contentPage == AppPage.addDevice) {
        navigation.reportDeviceAdded(device.id);
      }
    }
  }

  void dispose() {
    _source.removeListener(_connectionChanged);
  }
}
