import 'dart:async';

import 'package:lilygobox/features/devices/domain/ble_provisioning_service.dart';

const bleDevice = BleDeviceAdvertisement(
  address: '01:23:45:67:89:AB',
  name: 'LilygoBox Lab',
  rssi: -51,
);

const secureWifi = BleWifiAccessPoint(
  ssid: 'Lab Wi-Fi',
  rssi: -53,
  secure: true,
);
const openWifi = BleWifiAccessPoint(
  ssid: 'Guest Wi-Fi',
  rssi: -70,
  secure: false,
);

class FakeBleProvisioningService implements BleProvisioningService {
  final _events = StreamController<BleProvisioningEvent>.broadcast(sync: true);
  final connections = <String>[];
  final credentials = <(String, String)>[];
  final appIdentities = <(String?, String?)>[];
  final submittedPins = <String>[];
  bool available = true;
  int scans = 0;
  int stoppedScans = 0;
  int wifiScans = 0;
  int disconnects = 0;
  Future<BleDeviceInfo>? pendingInfo;
  Future<void>? pendingDisconnect;
  Future<void>? pendingPairing;

  @override
  Stream<BleProvisioningEvent> get events => _events.stream;

  void emit(BleProvisioningEvent event) => _events.add(event);

  Future<void> close() => _events.close();

  @override
  Future<bool> checkAvailability() async => available;

  @override
  Future<void> startScan() async => scans++;

  @override
  Future<void> stopScan() async => stoppedScans++;

  @override
  Future<void> scanWifi() async => wifiScans++;

  @override
  Future<void> submitPairingPin(String pin) async {
    submittedPins.add(pin);
    await pendingPairing;
  }

  @override
  Future<void> disconnect() async {
    disconnects++;
    await pendingDisconnect;
  }

  @override
  Future<void> provisionWifi(
    String ssid,
    String password, {
    String? appId,
    String? appName,
  }) async {
    credentials.add((ssid, password));
    appIdentities.add((appId, appName));
  }

  @override
  Future<BleDeviceInfo> connectAndReadInfo(String address) async {
    connections.add(address);
    return pendingInfo ??
        const BleDeviceInfo(
          id: 'lgb-0123456789ab',
          name: 'Provisioned LilygoBox',
          model: 'T-Display-P4',
          modelVersion: 'v2',
        );
  }
}
