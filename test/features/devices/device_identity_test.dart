/*
 * @Description: 验证 MAC 协议标识、当前设备记录恢复和安全存储授权。
 */
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/core/storage/preferences.dart';
import 'package:lilygobox/features/devices/data/lan_discovery.dart';
import 'package:lilygobox/features/devices/data/pairing_store.dart';
import 'package:lilygobox/features/devices/state/manager_provider.dart';

import '../../core/storage/preferences_test.dart' show MemoryPreferencesStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const id = 'aabbccddeeff';
  const legacyId = 'lgb-$id';
  const record = {
    'id': legacyId,
    'name': 'Desk P4',
    'address': '192.168.1.8',
    'port': 18464,
    'model': 'T-Display-P4',
  };

  test(
    'application identity survives device deletion and store recreation',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final store = SecureDevicePairingStore();
      final ids = await Future.wait([
        store.getClientId(),
        SecureDevicePairingStore().getClientId(),
      ]);
      expect(ids.first, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(ids.last, ids.first);
      await store.write(id, 'pairing-token');
      await store.writeFingerprint(id, 'fingerprint');
      await store.delete(id);
      await store.deleteFingerprint(id);
      expect(await SecureDevicePairingStore().getClientId(), ids.first);
      expect(await store.read(id), isNull);
      expect(await store.readFingerprint(id), isNull);
      // 独立安装生成不同标识，不使用可能重复的电脑名称作为身份。
      FlutterSecureStorage.setMockInitialValues({});
      expect(await SecureDevicePairingStore().getClientId(), isNot(ids.first));
    },
  );

  test('corrupt application identity is not silently replaced', () async {
    FlutterSecureStorage.setMockInitialValues({
      'lilygobox.app.client-id.v1': 'invalid',
    });
    await expectLater(
      SecureDevicePairingStore().getClientId(),
      throwsFormatException,
    );
  });

  test('legacy and new IDs share MAC but retain exact wire identity', () {
    final old = LanDevice.fromJson(record)!;
    final current = LanDevice.fromJson({...record, 'id': id})!;
    expect(old.id, current.id);
    expect(old.macAddress, 'AA:BB:CC:DD:EE:FF');
    expect(current.macAddress, old.macAddress);
    expect(old.protocolId, legacyId);
    expect(current.protocolId, id);
    expect(LanDevice.fromJson(old.toJson())!.protocolId, legacyId);
    expect(LanDevice.fromJson({...record, 'id': 'not-a-mac'}), isNull);
    expect(
      LanDevice.fromJson({...record, 'protocolId': '001122334455'}),
      isNull,
    );
  });

  test('LAN model and hardware version survive discovery and storage', () {
    for (final model in ['T-Display-P4', 'T-Display-P4-Air', 'T-Glasses-P4']) {
      final device = LanDevice.fromJson({
        ...record,
        'model': model,
        'modelVersion': 'v1.0',
      })!;
      expect(device.model, model);
      expect(device.modelVersion, '1.0');
      expect(device.modelLabel, '$model v1.0');
      final restored = LanDevice.fromJson(device.toJson())!;
      expect(restored.model, device.model);
      expect(restored.modelLabel, device.modelLabel);
    }
  });

  test(
    'current device records restore without rewriting unrelated preferences',
    () async {
      final storage = MemoryPreferencesStorage()
        ..value = jsonEncode({
          'devices': [id],
          'devices.lan.v1': jsonEncode([
            {...record, 'id': id, 'protocolId': legacyId},
          ]),
          'language': 'zh',
        });
      final preferences = await AppPreferences.load(storage: storage);
      addTearDown(preferences.dispose);
      final manager = DeviceManagerProvider(preferences: preferences);
      addTearDown(manager.dispose);
      expect(manager.addedDevices, [id]);
      expect(manager.lanDevice(id)!.protocolId, legacyId);
      await preferences.flush();
      final saved = jsonDecode(storage.value!);
      expect(saved['devices'], [id]);
      expect(saved['language'], 'zh');
      expect(jsonDecode(saved['devices.lan.v1'])[0]['id'], id);

      // 同一块板升级固件后，更新协议 ID，不能新增一张重复设备卡片。
      manager.addLanDevice(LanDevice.fromJson({...record, 'id': id})!);
      expect(manager.addedDevices, [id]);
      expect(manager.lanDevice(id)!.protocolId, id);
      await preferences.flush();
      final restoredPreferences = await AppPreferences.load(storage: storage);
      addTearDown(restoredPreferences.dispose);
      final restored = DeviceManagerProvider(preferences: restoredPreferences);
      addTearDown(restored.dispose);
      expect(restored.addedDevices, manager.addedDevices);
      expect(restored.lanDevice(id)!.protocolId, id);
    },
  );

  test(
    'pairing uses only the current key and leaves obsolete keys untouched',
    () async {
      const oldKey = 'lilygobox.device.$legacyId.pairing.v1';
      const newKey = 'lilygobox.device.$id.pairing.v1';
      FlutterSecureStorage.setMockInitialValues({oldKey: 'existing-token'});
      final store = SecureDevicePairingStore();
      const storage = FlutterSecureStorage();
      await store.writeFingerprint(id, 'certificate-fingerprint');
      expect(
        await SecureDevicePairingStore().readFingerprint(id),
        'certificate-fingerprint',
      );
      expect(await store.read(id), isNull);
      expect(await storage.read(key: newKey), isNull);
      expect(await storage.read(key: oldKey), 'existing-token');
      await store.write(id, 'current-token');
      expect(await store.read(id), 'current-token');
      expect(await storage.read(key: oldKey), 'existing-token');
      await store.delete(id);
      expect(await store.read(id), isNull);
      expect(await storage.read(key: oldKey), 'existing-token');
      expect(await storage.read(key: newKey), isNull);
      // 撤销授权保留设备身份，重新配对时才单独清除。
      expect(await store.readFingerprint(id), 'certificate-fingerprint');
      await store.deleteFingerprint(id);
      expect(await store.readFingerprint(id), isNull);
    },
  );
}
