import 'dart:typed_data';

abstract interface class BleProvisioningService {
  Stream<BleProvisioningEvent> get events;

  Future<bool> checkAvailability();
  Future<void> startScan();
  Future<void> stopScan();
  Future<BleDeviceInfo> connectAndReadInfo(String address);
  Future<void> scanWifi();
  Future<void> submitPairingPin(String pin);
  Future<void> provisionWifi(
    String ssid,
    String password, {
    String? appId,
    String? appName,
  });
  Future<void> disconnect();
}

sealed class BleProvisioningEvent {
  const BleProvisioningEvent();
}

final class BleDeviceAdvertisement extends BleProvisioningEvent {
  const BleDeviceAdvertisement({
    required this.address,
    required this.name,
    required this.rssi,
    this.serviceData,
  });

  final String address;
  final String name;
  final int rssi;
  final Uint8List? serviceData;
}

final class BleScanStopped extends BleProvisioningEvent {
  const BleScanStopped();
}

final class BleDisconnected extends BleProvisioningEvent {
  const BleDisconnected();
}

final class BleWifiAccessPoint extends BleProvisioningEvent {
  const BleWifiAccessPoint({
    required this.ssid,
    required this.rssi,
    required this.secure,
  });

  final String ssid;
  final int rssi;
  final bool secure;
}

final class BleWifiScanDone extends BleProvisioningEvent {
  const BleWifiScanDone(this.count);

  final int count;
}

enum BleWifiState {
  idle,
  scanning,
  awaitingApproval,
  connecting,
  connected,
  failed,
}

final class BleWifiStatus extends BleProvisioningEvent {
  const BleWifiStatus({
    required this.state,
    this.ssid = '',
    this.ip = '',
    this.error = '',
    this.pairingToken,
  });

  final BleWifiState state;
  final String ssid;
  final String ip;
  final String error;
  final String? pairingToken;
}

final class BleDeviceInfo {
  const BleDeviceInfo({
    required this.id,
    required this.name,
    required this.model,
    this.modelVersion = '',
    this.wifiConnected = false,
    this.ssid = '',
    this.ip = '',
  });

  final String id;
  final String name;
  final String model;
  final String modelVersion;
  final bool wifiConnected;
  final String ssid;
  final String ip;
}
