import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import '../domain/ble_provisioning_service.dart';

final class WindowsBleProvisioningService implements BleProvisioningService {
  WindowsBleProvisioningService._() {
    _channel.setMethodCallHandler(_handleEvent);
  }

  static final instance = WindowsBleProvisioningService._();
  static const _channel = MethodChannel('lilygobox/ble_provisioning');
  final _events = StreamController<BleProvisioningEvent>.broadcast();

  @override
  Stream<BleProvisioningEvent> get events => _events.stream;

  @override
  Future<bool> checkAvailability() async =>
      await _channel.invokeMethod<bool>('checkAvailability') ?? false;

  @override
  Future<void> startScan() => _channel.invokeMethod<void>('startScan');

  @override
  Future<void> stopScan() => _channel.invokeMethod<void>('stopScan');

  @override
  Future<void> disconnect() => _channel.invokeMethod<void>('disconnect');

  @override
  Future<void> scanWifi() => _channel.invokeMethod<void>('scanWifi');

  @override
  Future<void> submitPairingPin(String pin) => _channel.invokeMethod<void>(
    'pair',
    jsonEncode({'cmd': 'pair', 'pin': pin}),
  );

  @override
  Future<void> provisionWifi(
    String ssid,
    String password, {
    String? appId,
    String? appName,
  }) => _channel.invokeMethod<void>(
    'provisionWifi',
    jsonEncode({
      'cmd': 'connect',
      'ssid': ssid,
      'password': password,
      'appId': ?appId,
      'appName': ?appName,
    }),
  );

  @override
  Future<BleDeviceInfo> connectAndReadInfo(String address) async {
    final value = _decode(
      await _channel.invokeMethod<String>('connectAndReadInfo', address),
    );
    if (value
        case {
          'id': final String id,
          'name': final String name,
          'model': final String model,
        }
        when id.isNotEmpty && name.isNotEmpty && model.isNotEmpty) {
      return BleDeviceInfo(
        id: id,
        name: name,
        model: model,
        modelVersion: _string(value['modelVersion']),
        wifiConnected: value['wifiConnected'] == true,
        ssid: _string(value['ssid']),
        ip: _string(value['ip']),
      );
    }
    throw const FormatException('Invalid BLE device info');
  }

  Future<void> _handleEvent(MethodCall call) async {
    final event = switch ((call.method, call.arguments)) {
      (
        'device',
        {
          'address': final String address,
          'name': final String name,
          'rssi': final int rssi,
          'serviceData': final Uint8List serviceData,
        },
      ) =>
        BleDeviceAdvertisement(
          address: address,
          name: name,
          rssi: rssi,
          serviceData: serviceData.asUnmodifiableView(),
        ),
      ('scanStopped', _) => const BleScanStopped(),
      ('disconnected', _) => const BleDisconnected(),
      ('wifi', final String text) => switch (_decode(text)) {
        {
          'type': 'ap',
          'ssid': final String ssid,
          'rssi': final int rssi,
          'secure': final bool secure,
        }
            when ssid.isNotEmpty =>
          BleWifiAccessPoint(ssid: ssid, rssi: rssi, secure: secure),
        {'type': 'scan_done', 'count': final int count} => BleWifiScanDone(
          count,
        ),
        _ => null,
      },
      ('status', final String text) => _status(_decode(text)),
      _ => null,
    };
    if (event != null) _events.add(event);
  }

  static BleWifiStatus? _status(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    for (final state in BleWifiState.values) {
      final wireName = state == BleWifiState.awaitingApproval
          ? 'awaiting_approval'
          : state.name;
      if (value['state'] == wireName) {
        return BleWifiStatus(
          state: state,
          ssid: _string(value['ssid']),
          ip: _string(value['ip']),
          error: _string(value['error']),
          pairingToken: switch (value['pairingToken']) {
            final String token when token.isNotEmpty => token,
            _ => null,
          },
        );
      }
    }
    return null;
  }

  static Object? _decode(String? text) {
    if (text == null) return null;
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }

  static String _string(Object? value) => value is String ? value : '';
}
