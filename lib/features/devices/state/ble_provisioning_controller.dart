import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/lan_discovery.dart';
import '../domain/ble_provisioning_service.dart';

enum BleProvisioningPhase {
  discovering,
  devices,
  connectingBle,
  scanningWifi,
  networks,
  provisioning,
  done,
}

enum BleProvisioningError {
  unavailable,
  discovery,
  connection,
  scan,
  wifi,
  rejected,
}

class BleProvisioningController extends ChangeNotifier {
  BleProvisioningController({
    required BleProvisioningService service,
    this.appIdentity,
    this.discoveryTimeout = const Duration(seconds: 12),
    this.operationTimeout = const Duration(seconds: 30),
    this.provisioningTimeout = const Duration(seconds: 45),
  }) : _service = service {
    _subscription = service.events.listen(_handleEvent);
  }

  final BleProvisioningService _service;
  final Future<({String? id, String name})> Function()? appIdentity;
  final Duration discoveryTimeout;
  final Duration operationTimeout;
  final Duration provisioningTimeout;
  late final StreamSubscription<BleProvisioningEvent> _subscription;
  final _devices = <String, BleDeviceAdvertisement>{};
  final _networks = <(String, bool), BleWifiAccessPoint>{};
  Timer? _deadline;
  int _operation = 0;
  bool _disposed = false;
  Future<void>? _disconnecting;
  BleDeviceAdvertisement? _selected;
  BleDeviceInfo? _info;
  String? _requestedSsid;
  ({LanDevice device, String? pairingToken})? _lanHandoff;
  BleProvisioningPhase _phase = BleProvisioningPhase.discovering;
  BleProvisioningError? _error;
  bool _awaitingApproval = false;
  bool _invalidPin = false;
  bool _submittingPin = false;

  BleProvisioningPhase get phase => _phase;
  BleProvisioningError? get error => _error;
  bool get awaitingApproval => _awaitingApproval;
  bool get invalidPin => _invalidPin;
  bool get submittingPin => _submittingPin;
  BleDeviceAdvertisement? get selected => _selected;
  BleDeviceInfo? get info => _info;
  LanDevice? get lanDevice => _lanHandoff?.device;
  List<BleDeviceAdvertisement> get devices =>
      List.unmodifiable(_devices.values);
  List<BleWifiAccessPoint> get networks => List.unmodifiable(
    _networks.values.toList()..sort((first, second) {
      final signal = second.rssi.compareTo(first.rssi);
      return signal == 0 ? first.ssid.compareTo(second.ssid) : signal;
    }),
  );

  bool _current(int operation) => !_disposed && operation == _operation;

  int _transition(BleProvisioningPhase phase, [BleProvisioningError? error]) {
    _deadline?.cancel();
    final operation = ++_operation;
    _phase = phase;
    _error = error;
    _awaitingApproval = false;
    _invalidPin = false;
    _submittingPin = false;
    notifyListeners();
    return operation;
  }

  Future<void> discover() async {
    if (_disposed) return;
    _selected = null;
    _info = null;
    _lanHandoff = null;
    _devices.clear();
    _networks.clear();
    final operation = _transition(BleProvisioningPhase.discovering);
    try {
      await _disconnect();
      if (!_current(operation)) return;
      final available = await _service.checkAvailability().timeout(
        operationTimeout,
      );
      if (!_current(operation)) return;
      if (!available) {
        _transition(
          BleProvisioningPhase.devices,
          BleProvisioningError.unavailable,
        );
        return;
      }
      await _service.startScan().timeout(operationTimeout);
      if (!_current(operation)) return;
      _deadline = Timer(discoveryTimeout, () async {
        _transition(BleProvisioningPhase.devices);
        await _ignoreCleanup(_service.stopScan);
      });
    } catch (_) {
      if (!_current(operation)) return;
      _transition(BleProvisioningPhase.devices, BleProvisioningError.discovery);
      await _ignoreCleanup(_service.stopScan);
    }
  }

  Future<void> connect(BleDeviceAdvertisement device) async {
    if (phase != BleProvisioningPhase.discovering &&
        phase != BleProvisioningPhase.devices) {
      return;
    }
    _selected = device;
    _info = null;
    _networks.clear();
    final operation = _transition(BleProvisioningPhase.connectingBle);
    try {
      await _disconnecting;
      if (!_current(operation)) return;
      await _service.stopScan().timeout(operationTimeout);
      if (!_current(operation)) return;
      final info = await _service
          .connectAndReadInfo(device.address)
          .timeout(operationTimeout);
      if (!_current(operation)) return;
      _info = info;
      await _scanWifi();
    } catch (_) {
      if (_current(operation)) _loseConnection();
    }
  }

  Future<void> refreshWifi() async {
    if (phase == BleProvisioningPhase.networks) await _scanWifi();
  }

  Future<void> _scanWifi() async {
    _networks.clear();
    final operation = _transition(BleProvisioningPhase.scanningWifi);
    _startWifiDeadline();
    try {
      await _service.scanWifi();
    } catch (_) {
      if (_current(operation)) {
        _transition(BleProvisioningPhase.networks, BleProvisioningError.scan);
      }
    }
  }

  Future<void> provision(BleWifiAccessPoint network, String password) async {
    if (phase != BleProvisioningPhase.networks ||
        !_networks.containsKey((network.ssid, network.secure)) ||
        (network.secure && password.isEmpty)) {
      return;
    }
    await _provisionWifi(network.ssid, network.secure ? password : '');
  }

  Future<void> provisionSsid(String ssid, String password) async {
    if (phase != BleProvisioningPhase.networks || ssid.trim().isEmpty) {
      return;
    }
    await _provisionWifi(ssid, password);
  }

  Future<void> _provisionWifi(String ssid, String password) async {
    _requestedSsid = ssid;
    final operation = _transition(BleProvisioningPhase.provisioning);
    _startWifiDeadline();
    try {
      final identity = await appIdentity?.call();
      if (!_current(operation)) return;
      await _service.provisionWifi(
        ssid,
        password,
        appId: identity?.id,
        appName: identity?.name,
      );
    } catch (_) {
      if (_current(operation)) {
        _transition(BleProvisioningPhase.networks, BleProvisioningError.wifi);
      }
    }
  }

  void _startWifiDeadline() {
    final scanning = phase == BleProvisioningPhase.scanningWifi;
    _deadline = Timer(
      scanning ? operationTimeout : provisioningTimeout,
      () => _loseConnection(
        scanning ? BleProvisioningError.scan : BleProvisioningError.wifi,
      ),
    );
  }

  void _resumeAfterApproval() {
    if (!_awaitingApproval) {
      _invalidPin = false;
      _submittingPin = false;
      return;
    }
    _awaitingApproval = false;
    _invalidPin = false;
    _submittingPin = false;
    _startWifiDeadline();
    notifyListeners();
  }

  Future<void> submitPairingPin(String pin) async {
    if (_disposed || !_awaitingApproval || _submittingPin) return;
    final operation = _operation;
    _submittingPin = true;
    _invalidPin = false;
    notifyListeners();
    try {
      await _service.submitPairingPin(pin.trim()).timeout(operationTimeout);
    } catch (_) {
      _submittingPin = false;
      if (_current(operation)) _loseConnection();
    }
  }

  Future<void> retryDevice() async {
    if (phase == BleProvisioningPhase.devices && _selected != null) {
      await connect(_selected!);
    } else if (phase == BleProvisioningPhase.devices) {
      await discover();
    }
  }

  Future<void> leaveDevice() {
    final cleanup = _disconnect();
    _resetSession();
    return cleanup;
  }

  void _resetSession() {
    _selected = null;
    _info = null;
    _lanHandoff = null;
    _requestedSsid = null;
    _networks.clear();
    _transition(BleProvisioningPhase.devices);
  }

  Future<({LanDevice device, String? pairingToken})?> takeLanHandoff() async {
    final handoff = _lanHandoff;
    if (handoff == null) return null;
    final operation = _operation;
    await _disconnect();
    if (!_current(operation)) return null;
    _resetSession();
    return handoff;
  }

  Future<void> _disconnect() => _disconnecting ??= _ignoreCleanup(
    () => _service.disconnect().timeout(operationTimeout),
  ).whenComplete(() => _disconnecting = null);

  void _loseConnection([
    BleProvisioningError error = BleProvisioningError.connection,
  ]) {
    _info = null;
    _networks.clear();
    _transition(BleProvisioningPhase.devices, error);
    unawaited(_disconnect());
  }

  void _handleEvent(BleProvisioningEvent event) {
    switch (event) {
      case BleDeviceAdvertisement()
          when phase == BleProvisioningPhase.discovering:
        final previous = _devices[event.address];
        final data = event.serviceData;
        _devices[event.address] = BleDeviceAdvertisement(
          address: event.address,
          name: event.name.isEmpty ? previous?.name ?? '' : event.name,
          rssi: event.rssi,
          serviceData: data == null || data.isEmpty
              ? previous?.serviceData
              : data,
        );
        notifyListeners();
      case BleScanStopped() when phase == BleProvisioningPhase.discovering:
        _transition(
          BleProvisioningPhase.devices,
          BleProvisioningError.discovery,
        );
      case BleWifiAccessPoint() when phase == BleProvisioningPhase.scanningWifi:
        _resumeAfterApproval();
        final key = (event.ssid, event.secure);
        final previous = _networks[key];
        if (previous == null || previous.rssi < event.rssi) {
          _networks[key] = event;
          notifyListeners();
        }
      case BleWifiScanDone() when phase == BleProvisioningPhase.scanningWifi:
        _transition(BleProvisioningPhase.networks);
      case BleWifiStatus()
          when phase == BleProvisioningPhase.scanningWifi ||
              phase == BleProvisioningPhase.provisioning:
        _handleStatus(event);
      case BleDisconnected()
          when _info != null && phase != BleProvisioningPhase.done:
        _loseConnection();
      default:
        break;
    }
  }

  void _handleStatus(BleWifiStatus status) {
    final scanning = phase == BleProvisioningPhase.scanningWifi;
    if (!scanning && status.ssid.isNotEmpty && status.ssid != _requestedSsid) {
      return;
    }
    if (status.state == BleWifiState.awaitingApproval) {
      _invalidPin = status.error == 'invalid_pin';
      if (_invalidPin) {
        _submittingPin = false;
      }
      _deadline?.cancel();
      _awaitingApproval = true;
      notifyListeners();
    } else if (status.state == BleWifiState.failed) {
      _transition(
        BleProvisioningPhase.networks,
        status.error == 'rejected'
            ? BleProvisioningError.rejected
            : scanning
            ? BleProvisioningError.scan
            : BleProvisioningError.wifi,
      );
    } else if (status.state ==
        (scanning ? BleWifiState.scanning : BleWifiState.connecting)) {
      _resumeAfterApproval();
    } else if (!scanning &&
        status.state == BleWifiState.connected &&
        status.ip.isNotEmpty) {
      final info = _info!;
      final target = LanDevice.fromJson({
        'id': info.id,
        'name': info.name,
        'model': info.model,
        'modelVersion': info.modelVersion,
        'address': status.ip,
        'port': 18464,
      });
      if (target == null) {
        _transition(BleProvisioningPhase.networks, BleProvisioningError.wifi);
        return;
      }
      _lanHandoff = (device: target, pairingToken: status.pairingToken);
      _transition(BleProvisioningPhase.done);
    }
  }

  Future<void> _ignoreCleanup(Future<void> Function() cleanup) async {
    try {
      await cleanup();
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    _deadline?.cancel();
    unawaited(_subscription.cancel());
    unawaited(_disconnect());
    super.dispose();
  }
}
