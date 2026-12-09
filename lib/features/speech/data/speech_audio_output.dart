/*
 * @Description: 使用 Windows 默认输出设备播放内存中的语音。
 */

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

import '../../devices/state/lan_connection.dart';
import '../domain/speech_model.dart';
import 'lan_device_audio_bridge.dart';
import 'speech_aec3.dart';

abstract interface class SpeechAudioOutput {
  Future<void> play(
    Uint8List wav,
    Future<void> cancellation, {
    String? deviceId,
  });

  Future<void> playStream(
    Stream<Uint8List> wavChunks,
    Future<void> cancellation, {
    String? deviceId,
  });
}

class WindowsSpeechAudioOutput implements SpeechAudioOutput {
  const WindowsSpeechAudioOutput();

  @override
  Future<void> play(
    Uint8List wav,
    Future<void> cancellation, {
    String? deviceId,
  }) => playStream(Stream.value(wav), cancellation, deviceId: deviceId);

  @override
  Future<void> playStream(
    Stream<Uint8List> wavChunks,
    Future<void> cancellation, {
    String? deviceId,
  }) async {
    if (deviceId != null && deviceId.isNotEmpty) {
      if (parseLanDeviceAudioId(deviceId) != null) {
        await _playToLanDevice(wavChunks, cancellation, deviceId);
        return;
      }
      await _playToTargetDevice(wavChunks, cancellation, deviceId);
      return;
    }
    final queue = StreamIterator(wavChunks);
    AudioPlayer? active;
    var cancelled = false;
    var disposed = false;
    Completer<void>? activeCompleted;
    StreamSubscription<void>? subscription;

    final stopping = cancellation.then((_) {
      cancelled = true;
      if (disposed) return;
      if (active case final player?) {
        unawaited(player.setVolume(0));
        unawaited(player.stop());
      }
      if (activeCompleted case final done? when !done.isCompleted) {
        done.complete();
      }
    });
    try {
      var hasCurrent = await queue.moveNext();
      while (hasCurrent && !cancelled) {
        final currentWav = queue.current;
        final player = AudioPlayer();
        active = player;
        final done = Completer<void>();
        activeCompleted = done;
        subscription = player.onPlayerComplete.listen(
          (_) {
            if (!done.isCompleted) done.complete();
          },
          onError: (Object error, StackTrace stack) {
            if (!done.isCompleted) done.completeError(error, stack);
          },
        );
        // 在播放当前句的同时预拉取并合成下一句，避免句间停顿，
        // 同时每句使用全新 AudioPlayer 并直接 play，规避 Windows 复用播放器状态异常。
        final nextChunk = queue.moveNext();
        final playing = player.play(
          BytesSource(currentWav, mimeType: 'audio/wav'),
        );
        final renderFeed = LanDeviceAudioBridge.instance.isAec3Active
            ? _feedCrossDeviceRenderWav(currentWav, () => cancelled || done.isCompleted)
            : null;
        await Future.any<void>([
          stopping,
          Future.wait([playing, done.future]),
        ]);
        await renderFeed;
        await subscription.cancel();
        subscription = null;
        if (cancelled) {
          await player.setVolume(0);
          await player.stop();
          await playing;
          await player.dispose();
          active = null;
          break;
        }
        await player.dispose();
        active = null;
        hasCurrent = await nextChunk;
      }
    } finally {
      disposed = true;
      await queue.cancel();
      await subscription?.cancel();
      await active?.dispose();
    }
  }

  Future<void> _playToTargetDevice(
    Stream<Uint8List> wavChunks,
    Future<void> cancellation,
    String deviceId,
  ) async {
    if (!WebRtcAec3Library.listAudioDevices(
      isCapture: false,
    ).any((device) => device.id == deviceId)) {
      throw const SpeechFailure(.deviceOffline);
    }
    var cancelled = false;
    unawaited(cancellation.then((_) => cancelled = true));
    WebRtcAec3Playback? playback;
    Stopwatch? playbackClock;
    var writtenBytes = 0;
    try {
      await for (final wav in wavChunks) {
        if (cancelled) break;
        final parsed = _parseWavPcm16(wav);
        if (parsed == null) continue;
        playback ??= WebRtcAec3Playback.start(
          playbackDeviceId: deviceId,
          sampleRateHz: parsed.sampleRate,
          channels: parsed.channels,
        );
        if (playback == null) throw const SpeechFailure(.deviceOffline);
        playbackClock ??= Stopwatch()..start();
        final bytesPerSecond = parsed.sampleRate * parsed.channels * 2;
        final maxBufferedBytes = bytesPerSecond * 3;
        final sliceBytes = math.max(2, (bytesPerSecond ~/ 2) & ~1);
        for (
          var offset = 0;
          offset < parsed.pcm.length && !cancelled;
          offset += sliceBytes
        ) {
          final end = math.min(offset + sliceBytes, parsed.pcm.length);
          while (!cancelled) {
            final playedBytes =
                (playbackClock.elapsedMilliseconds * bytesPerSecond) ~/ 1000;
            if (writtenBytes - playedBytes <= maxBufferedBytes) break;
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
          if (cancelled) break;
          final slice = Uint8List.sublistView(parsed.pcm, offset, end);
          playback.writePcm16Bytes(slice);
          if (LanDeviceAudioBridge.instance.isAec3Active) {
            LanDeviceAudioBridge.instance.feedRenderPcm(
              LanDeviceAudioBridge.resampleToMono16k(
                slice,
                parsed.sampleRate,
                parsed.channels,
              ),
            );
          }
          writtenBytes += slice.length;
        }
      }
      if (playback == null || cancelled) return;
      playback.finish();
      while (!cancelled && !playback.isFinished) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    } finally {
      playback?.stop();
    }
  }

  Future<void> _playToLanDevice(
    Stream<Uint8List> wavChunks,
    Future<void> cancellation,
    String deviceId,
  ) async {
    var cancelled = false;
    unawaited(
      cancellation.then((_) {
        cancelled = true;
      }),
    );
    LanConnection? lanConn;
    var sentBytes = 0;
    final watch = Stopwatch();
    try {
      lanConn = await LanDeviceAudioBridge.instance.acquireVoiceSession(
        deviceId,
        state: 'speaking',
      );
      if (cancelled || !lanConn.connected) {
        if (!cancelled) throw const SpeechFailure(.deviceOffline);
        return;
      }
      watch.start();
      await for (final wav in wavChunks) {
        if (cancelled) break;
        if (!lanConn.connected) throw const SpeechFailure(.deviceOffline);
        final parsed = _parseWavPcm16(wav);
        if (parsed == null || parsed.pcm.isEmpty) continue;
        final mono16k = LanDeviceAudioBridge.resampleToMono16k(
          parsed.pcm,
          parsed.sampleRate,
          parsed.channels,
        );
        const chunkBytes = 1280; // 40ms @ 16kHz mono 16-bit
        for (
          var offset = 0;
          offset < mono16k.length && !cancelled;
          offset += chunkBytes
        ) {
          if (!lanConn.connected) throw const SpeechFailure(.deviceOffline);
          final end = math.min(offset + chunkBytes, mono16k.length);
          final slice = Uint8List.sublistView(mono16k, offset, end);
          if ((sentBytes * 1000) ~/ 32000 < watch.elapsedMilliseconds) {
            // 句间合成停顿后重置节拍基准，避免突发灌满设备下行缓冲丢帧。
            sentBytes = 0;
            watch
              ..reset()
              ..start();
          }
          LanDeviceAudioBridge.instance.feedRenderPcm(slice);
          lanConn.sendVoiceDownlinkPcm(slice);
          sentBytes += slice.length;
          final targetMs = (sentBytes * 1000) ~/ 32000;
          final aheadMs = targetMs - watch.elapsedMilliseconds;
          if (aheadMs > 360) {
            await Future<void>.delayed(
              Duration(milliseconds: math.min(aheadMs - 320, 40)),
            );
          }
        }
      }
      if (!cancelled && !lanConn.connected) {
        throw const SpeechFailure(.deviceOffline);
      }
      final tailMs = (sentBytes * 1000) ~/ 32000 - watch.elapsedMilliseconds;
      if (!cancelled && tailMs > 0) {
        await Future.any([
          cancellation,
          Future<void>.delayed(Duration(milliseconds: tailMs)),
        ]);
      }
    } finally {
      if (lanConn != null) {
        LanDeviceAudioBridge.instance.releaseVoiceSession(lanConn);
      }
    }
  }

  Future<void> _feedCrossDeviceRenderWav(
    Uint8List wav,
    bool Function() isStopped,
  ) async {
    final parsed = _parseWavPcm16(wav);
    if (parsed == null || parsed.pcm.isEmpty) return;
    final mono16k = LanDeviceAudioBridge.resampleToMono16k(
      parsed.pcm,
      parsed.sampleRate,
      parsed.channels,
    );
    const chunkBytes = 640; // 20ms @ 16kHz mono 16-bit
    final watch = Stopwatch()..start();
    var sentBytes = 0;
    for (
      var offset = 0;
      offset < mono16k.length && !isStopped();
      offset += chunkBytes
    ) {
      final end = math.min(offset + chunkBytes, mono16k.length);
      final slice = Uint8List.sublistView(mono16k, offset, end);
      LanDeviceAudioBridge.instance.feedRenderPcm(slice);
      sentBytes += slice.length;
      final targetMs = (sentBytes * 1000) ~/ 32000;
      final aheadMs = targetMs - watch.elapsedMilliseconds;
      if (aheadMs > 20) {
        await Future<void>.delayed(Duration(milliseconds: aheadMs - 10));
      }
    }
  }

  static ({int sampleRate, int channels, Uint8List pcm})? _parseWavPcm16(
    Uint8List wav,
  ) {
    if (wav.length < 44) return null;
    final data = ByteData.sublistView(wav);
    final channels = data.getUint16(22, Endian.little);
    final sampleRate = data.getUint32(24, Endian.little);
    var offset = 12;
    while (offset + 8 <= wav.length) {
      final chunkId = String.fromCharCodes(wav, offset, offset + 4);
      final chunkSize = data.getUint32(offset + 4, Endian.little);
      final payloadStart = offset + 8;
      if (chunkId == 'data' && payloadStart <= wav.length) {
        final end = (payloadStart + chunkSize).clamp(payloadStart, wav.length);
        return (
          sampleRate: sampleRate,
          channels: channels,
          pcm: Uint8List.sublistView(wav, payloadStart, end),
        );
      }
      offset = payloadStart + chunkSize + (chunkSize.isOdd ? 1 : 0);
    }
    return null;
  }
}
