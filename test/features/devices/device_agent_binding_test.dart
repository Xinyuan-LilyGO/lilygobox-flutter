import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/storage/preferences.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/features/assistant/data/agent_storage.dart';
import 'package:lilygobox/features/assistant/data/credential_store.dart';
import 'package:lilygobox/features/assistant/data/settings_tool_handler.dart';
import 'package:lilygobox/features/assistant/state/agent_workspace_provider.dart';
import 'package:lilygobox/features/assistant/state/provider.dart';
import 'package:lilygobox/features/devices/data/lan_discovery.dart';
import 'package:lilygobox/features/devices/data/pairing_store.dart';
import 'package:lilygobox/features/devices/state/lan_connection.dart';
import 'package:lilygobox/features/devices/state/manager_provider.dart';
import 'package:lilygobox/features/speech/data/lan_device_audio_bridge.dart';

class _FakePreferences implements AppPreferences {
  final Map<String, Object?> _data = {};

  @override
  String stringValue(String key, [String defaultValue = '']) {
    final value = _data[key];
    return value is String ? value : defaultValue;
  }

  @override
  double doubleValue(
    String key,
    double fallback,
    double min,
    double max,
  ) {
    final value = _data[key];
    return value is double ? value.clamp(min, max) : fallback;
  }

  @override
  bool boolValue(String key, [bool defaultValue = false]) {
    final value = _data[key];
    return value is bool ? value : defaultValue;
  }

  @override
  int intValue(String key, [int defaultValue = 0]) {
    final value = _data[key];
    return value is int ? value : defaultValue;
  }

  @override
  List<String> stringList(String key, [List<String> defaultValue = const []]) {
    final value = _data[key];
    return value is List<String> ? value : defaultValue;
  }

  @override
  void setValue(String key, Object value, {bool notify = true}) {
    _data[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MemoryCredentialStore implements AiCredentialStore {
  @override
  Future<void> clear({required String serviceId}) async {}

  @override
  Future<String?> read({required String serviceId}) async => null;

  @override
  Future<void> write(String value, {required String serviceId}) async {}
}

class _StubStorage implements AgentStorage {
  @override
  Future<Object?> request(
    String action, [
    Map<String, Object?>? payload,
  ]) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakePairingStore implements DevicePairingStore {
  @override
  Future<void> delete(String deviceId) async {}

  @override
  Future<void> deleteFingerprint(String deviceId) async {}

  @override
  Future<String?> read(String deviceId) async => null;

  @override
  Future<String?> readFingerprint(String deviceId) async => null;

  @override
  Future<void> write(String deviceId, String token) async {}

  @override
  Future<void> writeFingerprint(String deviceId, String fingerprint) async {}
}

void main() {
  test(
    'LanDeviceAudioBridge.resampleToMono16k handles 16k passthrough and 48k stereo',
    () {
      final mono16 = Uint8List.fromList([1, 0, 2, 0, 3, 0, 4, 0]);
      expect(
        LanDeviceAudioBridge.resampleToMono16k(mono16, 16000, 1),
        same(mono16),
      );

      final stereo48 = ByteData(3 * 2 * 2);
      for (var i = 0; i < 3; i++) {
        stereo48.setInt16(i * 4, 1000, Endian.little);
        stereo48.setInt16(i * 4 + 2, 2000, Endian.little);
      }
      final out = LanDeviceAudioBridge.resampleToMono16k(
        stereo48.buffer.asUint8List(),
        48000,
        2,
      );
      expect(out.length, 2);
      expect(ByteData.sublistView(out).getInt16(0, Endian.little), 1500);
    },
  );

  test(
    'AiWorkspaceProvider exposes device tools by default and reports paired devices via get_device_state',
    () async {
      final prefs = _FakePreferences();
      final theme = ThemeProvider(preferences: prefs);
      final language = LanguageProvider(preferences: prefs);
      final shell = AppShellProvider(preferences: prefs);
      final splitView = SplitViewProvider(preferences: prefs);
      final mainAgent = AiAssistantProvider(
        preferences: prefs,
        storage: _StubStorage(),
        credentialStore: _MemoryCredentialStore(),
        settings: SettingsToolHandler(
          preferences: prefs,
          theme: theme,
          language: language,
          shell: shell,
          splitView: splitView,
        ),
      );
      final workspaces = AiWorkspaceProvider(mainAgent);
      await workspaces.initialized;
      final devices = DeviceManagerProvider(preferences: prefs);
      devices.addLanDevice(
        const LanDevice(
          id: 'p4-v1',
          name: 'T-Display-P4',
          address: '192.168.1.50',
          port: 443,
          model: 't-display-p4',
          modelVersion: '1.0',
          protocolId: '1',
        ),
      );
      final conn = LanConnection(
        pairingStore: _FakePairingStore(),
        clientIdProvider: () async => 'client-1',
      );
      workspaces.attachDeviceConnection(conn, devices);
      addTearDown(() {
        workspaces.dispose();
        conn.dispose();
        devices.dispose();
        mainAgent.dispose();
      });

      expect(
        mainAgent.workspaceToolDefinitions.any((t) {
          final fn = t['function'] as Map?;
          return fn?['name'] == 'get_device_state';
        }),
        isTrue,
      );

      final result = await workspaces.executeTool('get_device_state', const {});
      expect(result['ok'], isTrue);
      expect(result['connected'], isFalse);
      final paired = result['pairedDevices'] as List;
      expect(paired.length, 1);
      expect((paired.first as Map)['name'], 'T-Display-P4');
      expect((paired.first as Map)['connected'], isFalse);
    },
  );
}
