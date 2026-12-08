import 'package:flutter/foundation.dart';

import '../../speech/data/lan_device_audio_bridge.dart' show lanDeviceAudioId;
import '../data/lan_discovery.dart';
import '../data/pairing_store.dart';
import 'lan_connection.dart';

class LanConnectionManager extends ChangeNotifier {
  LanConnectionManager({
    LanDiscovery discovery = const LanDiscovery(),
    DevicePairingStore? pairingStore,
    Future<String> Function()? clientIdProvider,
    LanConnection Function()? connectionFactory,
  }) : _clientIdProvider = clientIdProvider,
       _connectionFactory =
           connectionFactory ??
           (() => LanConnection(
             discovery: discovery,
             pairingStore: pairingStore,
             clientIdProvider: clientIdProvider,
           ));

  final Future<String> Function()? _clientIdProvider;
  final LanConnection Function() _connectionFactory;
  final Map<String, LanConnection> _connections = {};
  String? _activeDeviceId;

  List<LanConnection> get connections => List.unmodifiable(_connections.values);

  List<LanConnection> get connectedConnections => List.unmodifiable(
    _connections.values.where((connection) => connection.connected),
  );

  Future<({String? id, String name})> appIdentity() =>
      LanConnection.resolveAppIdentity(_clientIdProvider);

  LanConnection? connectionFor(String? deviceId) =>
      deviceId == null ? null : _connections[LanDevice.normalizeId(deviceId)];

  LanConnection ensureConnectionFor(String deviceId) {
    final id = LanDevice.normalizeId(deviceId);
    if (_connections[id] case final existing?) return existing;
    final connection = _connectionFactory();
    _connections[id] = connection;
    connection.addListener(notifyListeners);
    notifyListeners();
    return connection;
  }

  LanConnection? get activeConnection => connectionFor(_activeDeviceId);
  String? get activeDeviceId => _activeDeviceId;

  void setActiveDevice(String? deviceId) {
    final id = deviceId == null ? null : LanDevice.normalizeId(deviceId);
    if (_activeDeviceId == id) return;
    _activeDeviceId = id;
    notifyListeners();
  }

  LanConnection? findByAudioHardwareId(String hardwareId) {
    LanConnection? offlineMatch;
    for (final connection in _connections.values) {
      if (lanDeviceAudioId(connection.device?.id ?? '') != hardwareId) continue;
      if (connection.connected) return connection;
      offlineMatch ??= connection;
    }
    return offlineMatch;
  }

  Future<void> restorePairings(Iterable<LanDevice> devices) async {
    await Future.wait([
      for (final device in devices)
        ensureConnectionFor(device.id).restorePairings([device]),
    ]);
  }

  Future<void> connectTo(
    LanDevice device, {
    bool reset = false,
    String? pairingToken,
  }) async {
    final connection = ensureConnectionFor(device.id);
    if (reset) connection.disconnect();
    if (pairingToken == null) {
      await connection.connect(device);
    } else {
      await connection.connectProvisioned(device, pairingToken);
    }
  }

  Future<void> disconnectDevice(String deviceId) async {
    connectionFor(deviceId)?.disconnect();
  }

  Future<void> forgetDevice(String deviceId) async {
    final id = LanDevice.normalizeId(deviceId);
    final connection = ensureConnectionFor(id);
    if (!await connection.forgetDevice(id) ||
        !identical(_connections[id], connection)) {
      return;
    }
    _connections.remove(id);
    connection.removeListener(notifyListeners);
    connection.dispose();
    if (_activeDeviceId == id) _activeDeviceId = null;
    notifyListeners();
  }

  @override
  void dispose() {
    for (final connection in _connections.values) {
      connection.removeListener(notifyListeners);
      connection.dispose();
    }
    _connections.clear();
    super.dispose();
  }
}
