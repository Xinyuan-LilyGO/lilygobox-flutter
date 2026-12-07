import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/app/device_connection_coordinator.dart';
import 'package:lilygobox/app/navigation/provider.dart';
import 'package:lilygobox/features/devices/data/lan_discovery.dart';
import 'package:lilygobox/features/devices/domain/discovery_service.dart';
import 'package:lilygobox/features/devices/state/lan_connection.dart';
import 'package:lilygobox/features/devices/state/lan_connection_manager.dart';
import 'package:lilygobox/features/devices/state/manager_provider.dart';
import 'package:lilygobox/features/speech/data/lan_device_audio_bridge.dart';

import 'lan_connection_test.dart'
    show MemoryPairingStore, TestLanDiscovery, deviceTlsContext, waitFor;

const _first = LanDevice(
  id: '001122334455',
  name: 'Desk',
  address: '192.0.2.1',
  port: 18464,
  model: 'T-Display-P4',
);

const _second = LanDevice(
  id: '001122334466',
  name: 'Studio',
  address: '192.0.2.2',
  port: 18464,
  model: 'T-Display-P4',
);

class _TestConnection extends LanConnection {
  final restoreGate = Completer<void>();
  final restoredDevices = <LanDevice>[];
  final forgottenIds = <String>[];
  int disconnectCount = 0;
  bool disposed = false;

  @override
  Future<void> restorePairings(Iterable<LanDevice> devices) async {
    restoredDevices.addAll(devices);
    await restoreGate.future;
    await connect(devices.single);
  }

  @override
  Future<bool> connect(DiscoveredDevice target) async {
    device = target as LanDevice;
    phase = LanConnectionPhase.connected;
    notifyListeners();
    return true;
  }

  @override
  void disconnect() {
    disconnectCount++;
    super.disconnect();
  }

  @override
  Future<bool> forgetDevice(String deviceId) {
    forgottenIds.add(deviceId);
    return super.forgetDevice(deviceId);
  }

  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }
}

void main() {
  late LanConnectionManager manager;
  late List<_TestConnection> children;

  setUp(() {
    children = [];
    manager = LanConnectionManager(
      connectionFactory: () {
        final connection = _TestConnection();
        children.add(connection);
        return connection;
      },
    );
    addTearDown(manager.dispose);
  });

  test(
    'restores remembered devices in parallel on separate sessions',
    () async {
      final restoring = manager.restorePairings([_first, _second]);
      expect(children.map((child) => child.restoredDevices), [
        [_first],
        [_second],
      ]);

      children.last.restoreGate.complete();
      await Future<void>.delayed(Duration.zero);
      expect(manager.connectedConnections, [children.last]);

      children.first.restoreGate.complete();
      await restoring;
      expect(manager.connectedConnections, children);
      expect(children.map((child) => child.disconnectCount), [0, 0]);
    },
  );

  test(
    'real remembered sessions stay online together with heartbeats',
    () async {
      final store = MemoryPairingStore();
      final liveDevices = <LanDevice>[];
      final sockets = <WebSocket>[];
      final pings = <String, int>{};
      const challenge =
          'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc';
      const token =
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
      for (final target in [_first, _second]) {
        final server = await HttpServer.bindSecure(
          InternetAddress.loopbackIPv4,
          0,
          deviceTlsContext(),
        );
        addTearDown(() => server.close(force: true));
        final liveDevice = LanDevice(
          id: target.id,
          name: target.name,
          address: '127.0.0.1',
          port: server.port,
          model: target.model,
        );
        liveDevices.add(liveDevice);
        store.tokens[target.id] = token;
        pings[target.id] = 0;
        server.listen((request) async {
          final socket = await WebSocketTransformer.upgrade(request);
          sockets.add(socket);
          socket.listen((message) {
            final data = jsonDecode(message as String) as Map<String, dynamic>;
            String proof(String role) => Hmac(
              sha256,
              utf8.encode(token),
            ).convert(utf8.encode('$role|${target.id}|$challenge')).toString();
            final response = {
              'v': 1,
              'deviceId': target.id,
              'model': target.model,
              'firmware': 'test-1.0',
              'uptimeMs': 12345,
            };
            switch (data['type']) {
              case 'hello':
                expect(data['resume'], isTrue);
                socket.add(
                  jsonEncode({
                    ...response,
                    'type': 'challenge',
                    'challenge': challenge,
                    'proof': proof('server'),
                  }),
                );
              case 'authenticate':
                expect(data['proof'], proof('client'));
                socket.add(jsonEncode({...response, 'type': 'ready'}));
              case 'ping':
                pings[target.id] = pings[target.id]! + 1;
                socket.add(jsonEncode({...response, 'type': 'pong'}));
            }
          });
        });
      }
      addTearDown(() async {
        for (final socket in sockets) {
          await socket.close();
        }
      });
      final discovery = TestLanDiscovery(liveDevices.first)
        ..additionalDevices.add(liveDevices.last);
      final pool = LanConnectionManager(
        connectionFactory: () => LanConnection(
          discovery: discovery,
          pairingStore: store,
          reconnectDelay: const Duration(milliseconds: 10),
          heartbeatInterval: const Duration(milliseconds: 30),
          heartbeatTimeout: const Duration(seconds: 2),
        ),
      );
      addTearDown(pool.dispose);

      await pool.restorePairings(liveDevices);
      await waitFor(() => pool.connectedConnections.length == 2);
      await waitFor(() => pings.values.every((count) => count >= 3));
      expect(
        pool.connectedConnections.map((connection) => connection.device!.id),
        [_first.id, _second.id],
      );

      await pool.disconnectDevice(_first.id);
      final secondPings = pings[_second.id]!;
      await waitFor(() => pings[_second.id]! > secondPings);
      expect(pool.connectedConnections.single.device!.id, _second.id);

      await pool.connectTo(liveDevices.first);
      expect(pool.connectedConnections, hasLength(2));
      await pool.forgetDevice(_first.id);
      expect(store.tokens.containsKey(_first.id), isFalse);
      expect(store.tokens.containsKey(_second.id), isTrue);
      expect(pool.connectedConnections.single.device!.id, _second.id);
    },
  );

  test('forwards child changes and disposes every managed session', () async {
    var notifications = 0;
    manager.addListener(() => notifications++);
    final first = manager.ensureConnectionFor(_first.id);
    expect(notifications, 1);
    expect(manager.ensureConnectionFor(_first.id), same(first));
    expect(notifications, 1);
    await first.connect(_first);
    expect(notifications, 2);

    final ownedPool = LanConnectionManager(
      connectionFactory: _TestConnection.new,
    );
    final ownedFirst =
        ownedPool.ensureConnectionFor(_first.id) as _TestConnection;
    final ownedSecond =
        ownedPool.ensureConnectionFor(_second.id) as _TestConnection;
    ownedPool.dispose();
    expect(ownedFirst.disposed, isTrue);
    expect(ownedSecond.disposed, isTrue);
  });

  test(
    'reset, disconnect, and forget affect only the targeted device',
    () async {
      await manager.connectTo(_first);
      await manager.connectTo(_second);
      final [first, second] = children;
      manager.setActiveDevice(_first.id);

      await manager.connectTo(_first, reset: true);
      expect(manager.connectedConnections, [first, second]);
      expect(first.disconnectCount, 1);

      await manager.disconnectDevice(_first.id);
      expect(manager.connectedConnections, [second]);
      expect(manager.connectionFor(_first.id), same(first));

      await manager.connectTo(_first);
      await manager.forgetDevice(_first.id);
      expect(first.forgottenIds, [_first.id]);
      expect(first.disposed, isTrue);
      expect(manager.connectionFor(_first.id), isNull);
      expect(manager.activeConnection, isNull);
      expect(manager.connectedConnections, [second]);
      expect(second.disconnectCount, 0);
      expect(second.forgottenIds, isEmpty);
    },
  );

  test(
    'looks up sessions by device and prefers connected audio matches',
    () async {
      final legacy = manager.ensureConnectionFor('__default__');
      await legacy.connect(_first);
      await manager.connectTo(_first);
      await manager.connectTo(_second);
      final [_, first, second] = children;
      legacy.disconnect();

      expect(manager.connectionFor(null), isNull);
      expect(manager.connectionFor('unknown'), isNull);
      expect(manager.connectionFor('lgb-${_first.id}'), same(first));
      expect(manager.ensureConnectionFor(_second.id), same(second));
      expect(() => manager.connections.clear(), throwsUnsupportedError);

      manager.setActiveDevice(_second.id);
      expect(manager.activeDeviceId, _second.id);
      expect(manager.activeConnection, same(second));
      expect(
        manager.findByAudioHardwareId(lanDeviceAudioId(_first.id)),
        same(first),
      );
      expect(
        manager.findByAudioHardwareId(lanDeviceAudioId(_second.id)),
        same(second),
      );
      expect(
        manager.findByAudioHardwareId(lanDeviceAudioId('unknown')),
        isNull,
      );

      await manager.disconnectDevice(_first.id);
      expect(
        manager.findByAudioHardwareId(lanDeviceAudioId(_first.id)),
        same(legacy),
      );
    },
  );

  test(
    'coordinator records connections from all children of the pool',
    () async {
      final devices = DeviceManagerProvider();
      final navigation = AppNavigationProvider();
      final coordinator = DeviceConnectionCoordinator(
        manager: manager,
        devices: devices,
        navigation: navigation,
      );
      addTearDown(devices.dispose);
      addTearDown(navigation.dispose);
      addTearDown(coordinator.dispose);

      await manager.connectTo(_first);
      expect(devices.lanDevice(_first.id), same(_first));
      expect(navigation.addedDeviceId, isNull);

      navigation.setPage(AppPage.addDevice);
      manager.setActiveDevice(_first.id);
      expect(navigation.addedDeviceId, isNull);
      await manager.connectTo(_second);
      expect(devices.lanDevice(_second.id), same(_second));
      expect(devices.addedDevices, [_first.id, _second.id]);
      expect(navigation.addedDeviceId, _second.id);

      navigation.goHome();
      navigation.setPage(AppPage.addDevice);
      await manager.connectTo(_second);
      expect(navigation.addedDeviceId, isNull);
    },
  );
}
