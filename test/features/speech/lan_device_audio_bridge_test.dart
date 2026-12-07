import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/features/devices/data/lan_discovery.dart';
import 'package:lilygobox/features/devices/domain/discovery_service.dart';
import 'package:lilygobox/features/devices/state/lan_connection.dart';
import 'package:lilygobox/features/devices/state/lan_connection_manager.dart';
import 'package:lilygobox/features/devices/state/manager_provider.dart';
import 'package:lilygobox/features/speech/data/lan_device_audio_bridge.dart';
import 'package:lilygobox/features/speech/data/speech_aec3.dart';
import 'package:lilygobox/features/speech/data/speech_audio_input.dart';
import 'package:lilygobox/features/speech/domain/speech_model.dart';

const _desk = LanDevice(
  id: '001122334455',
  name: 'Desk',
  address: '192.0.2.1',
  port: 18464,
  model: 'T-Display-P4',
);

const _studio = LanDevice(
  id: '001122334466',
  name: 'Studio',
  address: '192.0.2.2',
  port: 18464,
  model: 'T-Display-P4',
);

class _AudioConnection extends LanConnection {
  final uplink = StreamController<Uint8List>.broadcast(sync: true);
  final downlink = <Uint8List>[];
  final voiceStates = <String>[];

  @override
  Future<bool> connect(DiscoveredDevice target) async {
    device = target as LanDevice;
    phase = LanConnectionPhase.connected;
    notifyListeners();
    return true;
  }

  @override
  Future<String?> startVoiceSession({
    required String agentName,
    String state = 'listening',
  }) async {
    voiceStates.add(state);
    return null;
  }

  @override
  Stream<Uint8List> get voiceUplinkPcm => uplink.stream;

  @override
  void sendVoiceDownlinkPcm(Uint8List pcmBytes) => downlink.add(pcmBytes);

  @override
  void dispose() {
    unawaited(uplink.close());
    super.dispose();
  }
}

class _StreamProcessor implements WebRtcAec3StreamProcessor {
  int renderChunks = 0;
  bool disposed = false;

  @override
  void feedRenderPcm16Bytes(Uint8List pcmBytes) => renderChunks++;

  @override
  Uint8List processCapturePcm16Bytes(Uint8List pcmBytes, {int delayMs = 40}) =>
      Uint8List.fromList(pcmBytes);

  @override
  void dispose() => disposed = true;
}

void main() {
  late DateTime now;
  late LanDeviceAudioBridge bridge;
  late List<_StreamProcessor> processors;
  final pcm = Uint8List(320);

  setUp(() {
    now = DateTime.utc(2026);
    processors = [];
    bridge = LanDeviceAudioBridge.forTesting(
      now: () => now,
      createAec3: () {
        final processor = _StreamProcessor();
        processors.add(processor);
        return processor;
      },
    );
    addTearDown(bridge.dispose);
  });

  group('LAN audio routing', () {
    final deskId = lanDeviceAudioId(_desk.id);
    final studioId = lanDeviceAudioId(_studio.id);
    late LanConnectionManager manager;
    late DeviceManagerProvider devices;

    setUp(() {
      manager = LanConnectionManager(connectionFactory: _AudioConnection.new);
      devices = DeviceManagerProvider();
      addTearDown(manager.dispose);
      addTearDown(devices.dispose);
    });

    test('keeps two live microphones and speakers independent', () async {
      bridge.attachManager(manager, devices);
      await Future.wait([manager.connectTo(_desk), manager.connectTo(_studio)]);
      manager.setActiveDevice(_desk.id);
      final desk = manager.connectionFor(_desk.id) as _AudioConnection;
      final studio = manager.connectionFor(_studio.id) as _AudioConnection;
      final input = WindowsSpeechAudioInput(bridge: bridge);
      final deskStarted = Completer<void>();
      final studioStarted = Completer<void>();
      final deskStop = Completer<bool>();
      final studioStop = Completer<bool>();
      final deskCapture = <Uint8List>[];
      final studioCapture = <Uint8List>[];
      final deskPcm = Uint8List.fromList([1, 0]);
      final studioPcm = Uint8List.fromList([2, 0]);
      final deskRecording = input.record(
        stop: deskStop.future,
        started: deskStarted.complete,
        onAudio: (chunk) => deskCapture.add(chunk.pcm),
        continuous: true,
        captureDeviceId: deskId,
        playbackDeviceId: deskId,
      );
      final studioRecording = input.record(
        stop: studioStop.future,
        started: studioStarted.complete,
        onAudio: (chunk) => studioCapture.add(chunk.pcm),
        continuous: true,
        captureDeviceId: studioId,
        playbackDeviceId: studioId,
      );
      addTearDown(() {
        if (!deskStop.isCompleted) deskStop.complete(false);
        if (!studioStop.isCompleted) studioStop.complete(false);
      });
      await Future.any([
        Future.wait([deskStarted.future, studioStarted.future]),
        deskRecording,
        studioRecording,
      ]);
      expect(deskStarted.isCompleted && studioStarted.isCompleted, isTrue);
      expect(manager.connectedConnections, [desk, studio]);
      expect(processors, hasLength(2));

      await Future.wait([
        bridge.playPcm(deskId, deskPcm),
        bridge.playPcm(studioId, studioPcm),
      ]);
      desk.uplink.add(deskPcm);
      studio.uplink.add(studioPcm);

      expect(desk.voiceStates, ['listening', 'speaking']);
      expect(studio.voiceStates, ['listening', 'speaking']);
      expect(desk.downlink, [deskPcm]);
      expect(studio.downlink, [studioPcm]);
      expect(deskCapture, [deskPcm]);
      expect(studioCapture, [studioPcm]);
      expect(processors.map((processor) => processor.renderChunks), [1, 1]);

      final deskDisconnected = expectLater(
        deskRecording,
        throwsA(
          isA<SpeechFailure>().having(
            (failure) => failure.reason,
            'reason',
            SpeechFailureReason.deviceOffline,
          ),
        ),
      );
      await manager.disconnectDevice(_desk.id);
      await deskDisconnected;
      expect(processors.first.disposed, isTrue);
      expect(processors.last.disposed, isFalse);
      expect(bridge.isLanDeviceAvailable(deskId), isFalse);
      expect(bridge.isLanDeviceAvailable(studioId), isTrue);
      await bridge.playPcm(studioId, studioPcm);
      studio.uplink.add(studioPcm);
      expect(studio.downlink, [studioPcm, studioPcm]);
      expect(studioCapture, [studioPcm, studioPcm]);

      studioStop.complete(true);
      await studioRecording;
    });

    test(
      'forwards device changes and can switch to a legacy connection',
      () async {
        var notifications = 0;
        bridge.addListener(() => notifications++);
        bridge.attachManager(manager, devices);
        bridge.attachManager(manager, devices);
        expect(notifications, 1);
        await manager.connectTo(_desk);
        final afterDeskConnected = notifications;
        await manager.connectTo(_studio);
        expect(notifications, greaterThan(afterDeskConnected));
        expect(bridge.availableDevices(), [
          (id: deskId, name: _desk.name),
          (id: studioId, name: _studio.name),
        ]);

        devices.addLanDevice(_desk);
        final beforeDisconnect = notifications;
        await manager.disconnectDevice(_desk.id);
        expect(notifications, greaterThan(beforeDisconnect));
        expect(
          bridge.availableDevices(),
          contains((id: deskId, name: _desk.name)),
        );

        final legacy = _AudioConnection();
        addTearDown(legacy.dispose);
        await legacy.connect(_desk);
        bridge.attach(legacy, devices);
        final afterLegacyAttached = notifications;
        await manager.disconnectDevice(_studio.id);
        expect(notifications, afterLegacyAttached);
        expect(bridge.activeConnectionFor(deskId), same(legacy));
        expect(bridge.isLanDeviceAvailable(studioId), isFalse);
      },
    );
  });

  test('resumes render on the same AEC3 after the capture tail expires', () {
    final processor = bridge.acquireAec3() as _StreamProcessor;
    addTearDown(bridge.releaseAec3);
    bridge.feedRenderPcm(pcm);
    expect(bridge.processCapturePcm(pcm), isNot(same(pcm)));

    now = now.add(const Duration(milliseconds: 1100));
    expect(bridge.processCapturePcm(pcm), same(pcm));
    bridge.feedRenderPcm(pcm);

    expect(processors, [processor]);
    expect(processor.disposed, isFalse);
    expect(processor.renderChunks, 2);
    expect(bridge.processCapturePcm(pcm), isNot(same(pcm)));
  });

  test('recreates AEC3 when render resumes after a long idle gap', () {
    final processor = bridge.acquireAec3() as _StreamProcessor;
    addTearDown(bridge.releaseAec3);
    bridge.feedRenderPcm(pcm);

    now = now.add(const Duration(seconds: 31));
    bridge.feedRenderPcm(pcm);

    expect(processors, hasLength(2));
    expect(processor.disposed, isTrue);
    expect(processors.last.renderChunks, 1);
  });

  test('recreates AEC3 on acquire after the last user releases it', () {
    final processor = bridge.acquireAec3() as _StreamProcessor;
    expect(bridge.acquireAec3(), same(processor));
    bridge.releaseAec3();
    expect(processor.disposed, isFalse);

    bridge.releaseAec3();
    expect(processor.disposed, isTrue);
    expect(bridge.isAec3Active, isFalse);

    final replacement = bridge.acquireAec3();
    addTearDown(bridge.releaseAec3);
    expect(replacement, same(processors.last));
    expect(replacement, isNot(same(processor)));
  });
}
