/*
 * @Description: 桥接局域网已连接设备的双向 16kHz PCM 语音流与本地 AEC3。
 */

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../../devices/state/lan_connection.dart';
import '../../devices/state/lan_connection_manager.dart';
import '../../devices/state/manager_provider.dart';
import '../domain/speech_model.dart';
import 'speech_aec3.dart';

const lanDeviceAudioPrefix = 'lan-device:';

String lanDeviceAudioId(String deviceId) => '$lanDeviceAudioPrefix$deviceId';

String? parseLanDeviceAudioId(String? hardwareId) {
  if (hardwareId == null || !hardwareId.startsWith(lanDeviceAudioPrefix)) {
    return null;
  }
  final id = hardwareId.substring(lanDeviceAudioPrefix.length);
  return id.isEmpty ? null : id;
}

class LanDeviceAudioBridge extends ChangeNotifier {
  LanDeviceAudioBridge._(this._now, this._createAec3);

  @visibleForTesting
  factory LanDeviceAudioBridge.forTesting({
    required DateTime Function() now,
    required WebRtcAec3StreamProcessor? Function() createAec3,
  }) => LanDeviceAudioBridge._(now, createAec3);

  static final instance = LanDeviceAudioBridge._(
    DateTime.now,
    WebRtcAec3StreamProcessor.create,
  );

  static const _renderTailWindow = Duration(milliseconds: 1000);
  static const _renderResetIdleGap = Duration(seconds: 30);

  final DateTime Function() _now;
  final WebRtcAec3StreamProcessor? Function() _createAec3;

  LanConnection? _connection;
  LanConnectionManager? _manager;
  DeviceManagerProvider? _deviceManager;
  final Map<String?, _LanAudioEchoState> _echoStates = {};
  final Map<LanConnection, int> _voiceSessionUsers = {};

  void attachManager(
    LanConnectionManager manager,
    DeviceManagerProvider devices,
  ) {
    if (identical(_manager, manager) && identical(_deviceManager, devices)) {
      return;
    }
    _detach();
    _manager = manager;
    _deviceManager = devices;
    manager.addListener(notifyListeners);
    devices.addListener(notifyListeners);
    notifyListeners();
  }

  void attach(
    LanConnection connection, [
    DeviceManagerProvider? deviceManager,
  ]) {
    final devices = deviceManager ?? _deviceManager;
    if (_manager == null &&
        identical(_connection, connection) &&
        identical(_deviceManager, devices)) {
      return;
    }
    _detach();
    _connection = connection;
    _deviceManager = devices;
    connection.addListener(notifyListeners);
    devices?.addListener(notifyListeners);
    notifyListeners();
  }

  void _detach() {
    _manager?.removeListener(notifyListeners);
    _connection?.removeListener(notifyListeners);
    _deviceManager?.removeListener(notifyListeners);
    _manager = null;
    _connection = null;
    _deviceManager = null;
  }

  LanConnection? activeConnectionFor(String? hardwareId) {
    final targetId = parseLanDeviceAudioId(hardwareId);
    if (targetId == null || hardwareId == null) return null;
    final manager = _manager;
    final conn = manager == null
        ? _connection
        : manager.findByAudioHardwareId(hardwareId);
    if (conn == null || !conn.connected) return null;
    return conn.device?.id == targetId ? conn : null;
  }

  bool isDeviceOnline(String? hardwareId) =>
      activeConnectionFor(hardwareId) != null;

  bool isLanDeviceAvailable(String? hardwareId) => isDeviceOnline(hardwareId);

  /// 按连接引用计数启动局域网语音会话，避免单次朗读或采集结束后占用设备音频焦点。
  Future<LanConnection> acquireVoiceSession(
    String hardwareId, {
    String state = 'listening',
  }) async {
    final connection = activeConnectionFor(hardwareId);
    if (connection == null) throw const SpeechFailure(.deviceOffline);
    _voiceSessionUsers[connection] = (_voiceSessionUsers[connection] ?? 0) + 1;
    try {
      final error = await connection.startVoiceSession(
        agentName: connection.device!.name,
        state: state,
      );
      if (error != null ||
          !identical(activeConnectionFor(hardwareId), connection)) {
        throw const SpeechFailure(.deviceOffline);
      }
      return connection;
    } catch (_) {
      releaseVoiceSession(connection);
      rethrow;
    }
  }

  /// 释放局域网语音会话引用；当双工与播放均结束时发送 `voice.session.stop`。
  void releaseVoiceSession(LanConnection connection) {
    final users = _voiceSessionUsers[connection];
    if (users == null) return;
    if (users > 1) {
      _voiceSessionUsers[connection] = users - 1;
      return;
    }
    _voiceSessionUsers.remove(connection);
    connection.stopVoiceSession();
  }

  Future<Stream<Uint8List>> openCapture(String hardwareId) async {
    final connection = await acquireVoiceSession(hardwareId);
    return connection.voiceUplinkPcm.where(
      (_) => identical(activeConnectionFor(hardwareId), connection),
    );
  }

  Future<void> playPcm(String hardwareId, Uint8List mono16kPcm) async {
    final connection = await acquireVoiceSession(hardwareId, state: 'speaking');
    if (_echoStates[hardwareId] case final state?) {
      _feedRenderPcm(state, mono16kPcm, _now());
    }
    connection.sendVoiceDownlinkPcm(mono16kPcm);
  }

  List<({String id, String name})> availableDevices() {
    final devices = <String, ({String id, String name})>{};
    final connections = _manager?.connectedConnections ?? [?_connection];
    for (final conn in connections) {
      final dev = conn.device;
      if (!conn.connected || dev == null) continue;
      final audioId = lanDeviceAudioId(dev.id);
      devices[audioId] = (id: audioId, name: dev.name);
    }
    final manager = _deviceManager;
    if (manager != null) {
      for (final id in manager.addedDevices) {
        final audioId = lanDeviceAudioId(id);
        devices.putIfAbsent(
          audioId,
          () => (id: audioId, name: manager.displayName(id)),
        );
      }
    }
    return devices.values.toList();
  }

  bool get isAec3Active =>
      _echoStates.values.any((state) => state.processor != null);

  WebRtcAec3StreamProcessor? acquireAec3([String? hardwareId]) {
    final state = _echoStates.putIfAbsent(hardwareId, _LanAudioEchoState.new);
    state.activeUsers++;
    return state.processor ??= _createAec3();
  }

  void releaseAec3([String? hardwareId]) {
    final state = _echoStates[hardwareId];
    if (state == null) return;
    if (state.activeUsers > 0) state.activeUsers--;
    if (state.activeUsers == 0) {
      state.processor?.dispose();
      _echoStates.remove(hardwareId);
    }
  }

  void feedRenderPcm(Uint8List mono16kPcm) {
    final now = _now();
    for (final state in _echoStates.values) {
      _feedRenderPcm(state, mono16kPcm, now);
    }
  }

  void _feedRenderPcm(
    _LanAudioEchoState state,
    Uint8List mono16kPcm,
    DateTime now,
  ) {
    final processor = state.processor;
    if (processor == null) return;
    final lastRenderAt = state.lastRenderAt;
    if (lastRenderAt != null &&
        now.difference(lastRenderAt) > _renderResetIdleGap) {
      final replacement = _createAec3();
      if (replacement != null) {
        state.processor = replacement;
        processor.dispose();
      }
    }
    state.lastRenderAt = now;
    state.processor?.feedRenderPcm16Bytes(mono16kPcm);
  }

  Uint8List processCapturePcm(Uint8List mono16kPcm, {String? hardwareId}) {
    final state = _echoStates[hardwareId];
    final aec3 = state?.processor;
    final lastRenderAt = state?.lastRenderAt;
    if (aec3 == null ||
        lastRenderAt == null ||
        _now().difference(lastRenderAt) > _renderTailWindow) {
      return mono16kPcm;
    }
    return aec3.processCapturePcm16Bytes(mono16kPcm);
  }

  @override
  void dispose() {
    _detach();
    for (final state in _echoStates.values) {
      state.processor?.dispose();
    }
    _echoStates.clear();
    super.dispose();
  }

  /// 将任意采样率/声道的 16-bit PCM 重采样为 16 kHz 单声道 16-bit PCM。
  static Uint8List resampleToMono16k(
    Uint8List pcmBytes,
    int sampleRateHz,
    int channels,
  ) {
    if (pcmBytes.length < 2 || channels < 1 || sampleRateHz <= 0) {
      return Uint8List(0);
    }
    final frameBytes = channels * 2;
    final srcFrames = pcmBytes.length ~/ frameBytes;
    if (srcFrames == 0) return Uint8List(0);
    final data = ByteData.sublistView(pcmBytes);
    if (sampleRateHz == 16000 && channels == 1) {
      return pcmBytes;
    }
    final mono = Int16List(srcFrames);
    for (var i = 0; i < srcFrames; i++) {
      if (channels == 1) {
        mono[i] = data.getInt16(i * 2, Endian.little);
      } else {
        var sum = 0;
        for (var ch = 0; ch < channels; ch++) {
          sum += data.getInt16(i * frameBytes + ch * 2, Endian.little);
        }
        mono[i] = (sum ~/ channels).clamp(-32768, 32767);
      }
    }
    if (sampleRateHz == 16000) {
      return Uint8List.view(mono.buffer);
    }
    final dstFrames = math.max(1, (srcFrames * 16000 / sampleRateHz).round());
    final out = Int16List(dstFrames);
    final step = srcFrames / dstFrames;
    for (var i = 0; i < dstFrames; i++) {
      final pos = i * step;
      final idx = pos.floor().clamp(0, srcFrames - 1);
      final next = math.min(idx + 1, srcFrames - 1);
      final frac = pos - idx;
      final sample = mono[idx] * (1.0 - frac) + mono[next] * frac;
      out[i] = sample.round().clamp(-32768, 32767);
    }
    return Uint8List.view(out.buffer);
  }
}

class _LanAudioEchoState {
  WebRtcAec3StreamProcessor? processor;
  int activeUsers = 0;
  DateTime? lastRenderAt;
}
