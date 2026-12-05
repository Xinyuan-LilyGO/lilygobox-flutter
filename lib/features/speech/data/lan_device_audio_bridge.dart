/*
 * @Description: 桥接局域网已连接设备的双向 16kHz PCM 语音流与本地 AEC3。
 */

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../../devices/state/lan_connection.dart';
import '../../devices/state/manager_provider.dart';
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

class LanDeviceAudioBridge {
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
  DeviceManagerProvider? _deviceManager;
  WebRtcAec3StreamProcessor? _aec3;
  int _activeUsers = 0;
  DateTime? _lastRenderAt;

  void attach(
    LanConnection connection, [
    DeviceManagerProvider? deviceManager,
  ]) {
    _connection = connection;
    if (deviceManager != null) _deviceManager = deviceManager;
  }

  LanConnection? activeConnectionFor(String? hardwareId) {
    final targetId = parseLanDeviceAudioId(hardwareId);
    final conn = _connection;
    if (targetId == null || conn == null || !conn.connected) return null;
    return conn.device?.id == targetId ? conn : null;
  }

  bool isDeviceOnline(String? hardwareId) =>
      activeConnectionFor(hardwareId) != null;

  List<({String id, String name})> availableDevices() {
    final devices = <String, ({String id, String name})>{};
    final conn = _connection;
    final dev = conn?.device;
    if (conn != null && conn.connected && dev != null) {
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

  bool get isAec3Active => _aec3 != null;

  WebRtcAec3StreamProcessor? acquireAec3() {
    _activeUsers++;
    return _aec3 ??= _createAec3();
  }

  void releaseAec3() {
    if (_activeUsers > 0) _activeUsers--;
    if (_activeUsers == 0) {
      _aec3?.dispose();
      _aec3 = null;
      _lastRenderAt = null;
    }
  }

  void feedRenderPcm(Uint8List mono16kPcm) {
    final aec3 = _aec3;
    if (aec3 == null) return;
    final now = _now();
    final lastRenderAt = _lastRenderAt;
    if (lastRenderAt != null &&
        now.difference(lastRenderAt) > _renderResetIdleGap) {
      final replacement = _createAec3();
      if (replacement != null) {
        _aec3 = replacement;
        aec3.dispose();
      }
    }
    _lastRenderAt = now;
    _aec3?.feedRenderPcm16Bytes(mono16kPcm);
  }

  Uint8List processCapturePcm(Uint8List mono16kPcm) {
    final aec3 = _aec3;
    final lastRenderAt = _lastRenderAt;
    if (aec3 == null ||
        lastRenderAt == null ||
        _now().difference(lastRenderAt) > _renderTailWindow) {
      return mono16kPcm;
    }
    return aec3.processCapturePcm16Bytes(mono16kPcm);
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
