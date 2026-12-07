import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/features/devices/domain/ble_provisioning_service.dart';
import 'package:lilygobox/features/devices/state/ble_provisioning_controller.dart';

import '../fake_ble_provisioning_service.dart';

void main() {
  late FakeBleProvisioningService service;
  late BleProvisioningController controller;

  setUp(() {
    service = FakeBleProvisioningService();
    controller = BleProvisioningController(service: service);
  });

  tearDown(() async {
    controller.dispose();
    await service.close();
  });

  test('reports unavailable Bluetooth and lets the user scan again', () async {
    service.available = false;
    await controller.discover();
    expect(controller.phase, BleProvisioningPhase.devices);
    expect(controller.error, BleProvisioningError.unavailable);
    expect(service.scans, 0);

    service.available = true;
    await controller.discover();
    expect(controller.phase, BleProvisioningPhase.discovering);
    expect(controller.error, isNull);
    expect(service.scans, 1);
  });

  test('merges repeated advertisements and retains every device', () async {
    await controller.discover();
    service.emit(bleDevice);
    service.emit(
      const BleDeviceAdvertisement(
        address: '12:34:56:78:9A:BC',
        name: '',
        rssi: -69,
      ),
    );
    service.emit(
      const BleDeviceAdvertisement(
        address: '01:23:45:67:89:AB',
        name: '',
        rssi: -59,
      ),
    );
    expect(controller.devices.map((device) => device.name), [
      bleDevice.name,
      '',
    ]);
    expect(controller.devices.first.rssi, -59);
    service.emit(const BleScanStopped());
    expect(controller.phase, BleProvisioningPhase.devices);
    expect(controller.error, BleProvisioningError.discovery);
    expect(controller.devices, hasLength(2));
  });

  test('scans, sorts, deduplicates and refreshes Wi-Fi networks', () async {
    await controller.connect(bleDevice);
    expect(service.connections, [bleDevice.address]);
    expect(service.stoppedScans, 1);
    expect(controller.info?.model, 'T-Display-P4');
    expect(controller.phase, BleProvisioningPhase.scanningWifi);
    service.emit(const BleWifiStatus(state: BleWifiState.awaitingApproval));
    expect(controller.awaitingApproval, isTrue);
    expect(controller.error, isNull);
    service.emit(const BleWifiStatus(state: BleWifiState.scanning));
    expect(controller.awaitingApproval, isFalse);
    service.emit(openWifi);
    service.emit(secureWifi);
    service.emit(
      const BleWifiAccessPoint(ssid: 'Lab Wi-Fi', rssi: -67, secure: true),
    );
    service.emit(const BleWifiScanDone(3));
    expect(controller.phase, BleProvisioningPhase.networks);
    expect(controller.networks, [secureWifi, openWifi]);

    await controller.refreshWifi();
    expect(controller.networks, isEmpty);
    expect(service.wifiScans, 2);
    service.emit(const BleWifiScanDone(0));
    expect(controller.phase, BleProvisioningPhase.networks);
  });

  test(
    'retries failed Wi-Fi and hands off only the selected network',
    () async {
      await controller.connect(bleDevice);
      service.emit(openWifi);
      service.emit(secureWifi);
      service.emit(const BleWifiScanDone(2));

      await controller.provision(secureWifi, '');
      expect(service.credentials, isEmpty);
      await controller.provision(secureWifi, 'incorrect');
      expect(controller.phase, BleProvisioningPhase.provisioning);
      service.emit(
        const BleWifiStatus(state: BleWifiState.connecting, ssid: 'Lab Wi-Fi'),
      );
      service.emit(
        const BleWifiStatus(state: BleWifiState.failed, ssid: 'Lab Wi-Fi'),
      );
      expect(controller.error, BleProvisioningError.wifi);
      expect(controller.networks, [secureWifi, openWifi]);

      await controller.provision(openWifi, 'unused');
      expect(service.credentials, [
        ('Lab Wi-Fi', 'incorrect'),
        ('Guest Wi-Fi', ''),
      ]);
      service.emit(
        const BleWifiStatus(
          state: BleWifiState.connected,
          ssid: 'Lab Wi-Fi',
          ip: '192.168.0.80',
        ),
      );
      service.emit(
        const BleWifiStatus(state: BleWifiState.connected, ssid: 'Guest Wi-Fi'),
      );
      expect(controller.lanDevice, isNull);
      service.emit(const BleWifiStatus(state: BleWifiState.awaitingApproval));
      expect(controller.awaitingApproval, isTrue);
      service.emit(
        const BleWifiStatus(
          state: BleWifiState.connected,
          ssid: 'Guest Wi-Fi',
          ip: '192.168.0.81',
        ),
      );
      expect(controller.phase, BleProvisioningPhase.done);
      expect(controller.awaitingApproval, isFalse);
      expect(controller.lanDevice?.id, '0123456789ab');
      expect(controller.lanDevice?.protocolId, 'lgb-0123456789ab');
      expect(controller.lanDevice?.address, '192.168.0.81');
      expect(controller.lanDevice?.port, 18464);
    },
  );

  test('pairing accepts retries and clears invalid PIN on approval', () async {
    await controller.submitPairingPin('123456');
    expect(service.submittedPins, isEmpty);
    await controller.connect(bleDevice);
    service.emit(const BleWifiStatus(state: BleWifiState.awaitingApproval));
    expect(controller.invalidPin, isFalse);
    await controller.submitPairingPin(' 012345 ');
    expect(service.submittedPins, ['012345']);
    expect(controller.awaitingApproval, isTrue);
    service.emit(
      const BleWifiStatus(
        state: BleWifiState.awaitingApproval,
        error: 'invalid_pin',
      ),
    );
    expect(controller.invalidPin, isTrue);
    expect(controller.error, isNull);
    await controller.submitPairingPin('654321');
    expect(service.submittedPins, ['012345', '654321']);
    expect(controller.invalidPin, isFalse);
    service.emit(
      const BleWifiStatus(
        state: BleWifiState.awaitingApproval,
        error: 'invalid_pin',
      ),
    );
    service.emit(const BleWifiStatus(state: BleWifiState.scanning));
    expect(controller.awaitingApproval, isFalse);
    expect(controller.invalidPin, isFalse);
    await controller.submitPairingPin('111111');
    expect(service.submittedPins, hasLength(2));
  });

  test(
    'leaving pairing clears invalid PIN and ignores late write errors',
    () async {
      await controller.connect(bleDevice);
      service.emit(
        const BleWifiStatus(
          state: BleWifiState.awaitingApproval,
          error: 'invalid_pin',
        ),
      );
      final pairing = Completer<void>();
      service.pendingPairing = pairing.future;
      final submission = controller.submitPairingPin('123456');
      await controller.leaveDevice();
      pairing.completeError(StateError('Disconnected'));
      await submission;
      expect(controller.awaitingApproval, isFalse);
      expect(controller.invalidPin, isFalse);
      expect(controller.error, isNull);
    },
  );

  test(
    'a pairing write failure reports a recoverable connection error',
    () async {
      await controller.connect(bleDevice);
      service.emit(const BleWifiStatus(state: BleWifiState.awaitingApproval));
      service.pendingPairing = Future<void>.error(StateError('Write failed'));
      await controller.submitPairingPin('123456');
      expect(controller.phase, BleProvisioningPhase.devices);
      expect(controller.error, BleProvisioningError.connection);
      expect(controller.awaitingApproval, isFalse);
      expect(controller.invalidPin, isFalse);
    },
  );

  test('a rejected scan clears approval and can be retried', () async {
    await controller.connect(bleDevice);
    service.emit(const BleWifiStatus(state: BleWifiState.awaitingApproval));
    service.emit(
      const BleWifiStatus(state: BleWifiState.failed, error: 'rejected'),
    );
    expect(controller.phase, BleProvisioningPhase.networks);
    expect(controller.awaitingApproval, isFalse);
    expect(controller.error, BleProvisioningError.rejected);

    await controller.refreshWifi();
    expect(service.wifiScans, 2);
    expect(controller.phase, BleProvisioningPhase.scanningWifi);
    expect(controller.error, isNull);
  });

  test('a late BLE connection cannot change a refreshed discovery', () async {
    final pending = Completer<BleDeviceInfo>();
    service.pendingInfo = pending.future;
    final connecting = controller.connect(bleDevice);
    await Future<void>.delayed(Duration.zero);
    await controller.discover();
    pending.complete(
      const BleDeviceInfo(id: 'obsolete', name: 'Old', model: 'P4'),
    );
    await connecting;
    expect(controller.info, isNull);
    expect(controller.phase, BleProvisioningPhase.discovering);
    expect(service.wifiScans, 0);
  });

  test('leaving during BLE disconnect cancels LAN handoff', () async {
    await controller.discover();
    service.emit(bleDevice);
    await controller.connect(bleDevice);
    service.emit(openWifi);
    service.emit(const BleWifiScanDone(1));
    await controller.provision(openWifi, '');
    service.emit(
      BleWifiStatus(
        state: BleWifiState.connected,
        ssid: openWifi.ssid,
        ip: '192.168.0.81',
      ),
    );

    final disconnect = Completer<void>();
    service.pendingDisconnect = disconnect.future;
    final handoff = controller.takeLanHandoff();
    final leaving = controller.leaveDevice();
    expect(controller.selected, isNull);
    expect(controller.devices.single.address, bleDevice.address);
    disconnect.complete();
    await leaving;
    expect(await handoff, isNull);
    expect(controller.phase, BleProvisioningPhase.devices);
    expect(service.disconnects, 2);
  });
}
