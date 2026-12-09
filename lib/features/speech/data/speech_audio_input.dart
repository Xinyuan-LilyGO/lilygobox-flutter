/*
 * @Description: 在内存中采集 Windows 默认麦克风的 PCM 数据。
 */

import 'dart:async';
import 'dart:typed_data';

import 'package:record/record.dart';

import '../domain/speech_model.dart';
import 'lan_device_audio_bridge.dart';
import 'speech_aec3.dart';
import 'speech_engine.dart';

abstract interface class SpeechAudioInput {
  Future<void> record({
    required Future<bool> stop,
    required void Function() started,
    required void Function(SpeechAudioChunk) onAudio,
    bool continuous = false,
    bool echoCancellation = true,
    String? captureDeviceId,
    String? playbackDeviceId,
  });
}

class WindowsSpeechAudioInput implements SpeechAudioInput {
  const WindowsSpeechAudioInput({this._bridge});

  final LanDeviceAudioBridge? _bridge;
  LanDeviceAudioBridge get _audioBridge =>
      _bridge ?? LanDeviceAudioBridge.instance;

  @override
  Future<void> record({
    required Future<bool> stop,
    required void Function() started,
    required void Function(SpeechAudioChunk) onAudio,
    bool continuous = false,
    bool echoCancellation = true,
    String? captureDeviceId,
    String? playbackDeviceId,
  }) async {
    AudioRecorder? recorder;
    var capturedBytes = 0;
    final closed = Completer<bool>();
    StreamSubscription<Uint8List>? subscription;
    var sampleRate = speechSampleRate;
    var channels = 1;
    Timer? limit;
    var stopping = false;
    try {
      if (captureDeviceId != null &&
          parseLanDeviceAudioId(captureDeviceId) != null) {
        await _recordFromLanDevice(
          captureDeviceId,
          stop: stop,
          continuous: continuous,
          useBridgeAec3: echoCancellation,
          started: started,
          onAudio: onAudio,
        );
        return;
      }
      if (echoCancellation &&
          captureDeviceId != null &&
          captureDeviceId.isNotEmpty &&
          !WebRtcAec3Library.listAudioDevices(isCapture: true)
              .any((device) => device.id == captureDeviceId)) {
        throw const SpeechFailure(.deviceOffline);
      }
      final crossDevicePlaybackIsLan =
          parseLanDeviceAudioId(playbackDeviceId) != null;
      final aec3 = echoCancellation
          ? WebRtcAec3LiveCapture.start(
              speechSampleRate,
              captureDeviceId: captureDeviceId,
              playbackDeviceId: crossDevicePlaybackIsLan
                  ? null
                  : playbackDeviceId,
            )
          : null;
      if (echoCancellation &&
          aec3 == null &&
          captureDeviceId != null &&
          captureDeviceId.isNotEmpty) {
        throw const SpeechFailure(.deviceOffline);
      }
      if (aec3 != null) {
        if (crossDevicePlaybackIsLan) {
          _audioBridge.acquireAec3(captureDeviceId);
        }
        try {
          var running = true;
          final done = Completer<bool>();
          if (!continuous) {
            limit = Timer(
              const Duration(seconds: speechMaxRecordingSeconds),
              () {
                if (!done.isCompleted) done.complete(true);
              },
            );
          }
          unawaited(
            stop.then((value) {
              if (!done.isCompleted) done.complete(value);
            }),
          );
          started();
          while (running && !done.isCompleted) {
            final rawPcm = aec3.readAvailablePcm();
            if (rawPcm == null) {
              throw const SpeechFailure(.microphone);
            }
            final pcm = crossDevicePlaybackIsLan && rawPcm.isNotEmpty
                ? _audioBridge.processCapturePcm(
                    rawPcm,
                    hardwareId: captureDeviceId,
                  )
                : rawPcm;
            if (pcm.isNotEmpty) {
              if (continuous) {
                onAudio((pcm: pcm, sampleRate: speechSampleRate, channels: 1));
              } else {
                const maximum =
                    speechSampleRate * 2 * speechMaxRecordingSeconds;
                final remaining = maximum - capturedBytes;
                if (remaining > 0) {
                  final slice = pcm.length <= remaining
                      ? pcm
                      : Uint8List.sublistView(pcm, 0, remaining);
                  capturedBytes += slice.length;
                  onAudio((
                    pcm: slice,
                    sampleRate: speechSampleRate,
                    channels: 1,
                  ));
                }
              }
            }
            await Future<void>.delayed(const Duration(milliseconds: 10));
            running = !done.isCompleted;
          }
          return;
        } finally {
          if (crossDevicePlaybackIsLan) {
            _audioBridge.releaseAec3(captureDeviceId);
          }
          limit?.cancel();
          aec3.close();
        }
      }
      recorder = AudioRecorder();
      if (!await recorder.hasPermission(request: false)) {
        throw const SpeechFailure(.microphone);
      }
      InputDevice? device;
      if (captureDeviceId != null && captureDeviceId.isNotEmpty) {
        device = (await recorder.listInputDevices())
            .where((input) => input.id == captureDeviceId)
            .firstOrNull;
        if (device == null) throw const SpeechFailure(.deviceOffline);
      }
      await recorder.setOnConfigChanged((config) {
        if (capturedBytes != 0 &&
            (config.sampleRate != sampleRate ||
                config.numChannels != channels)) {
          if (!closed.isCompleted) closed.complete(false);
        }
        sampleRate = config.sampleRate;
        channels = config.numChannels;
      });
      final stream = await recorder.startStream(
        RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: speechSampleRate,
          numChannels: 1,
          device: device,
          echoCancel: echoCancellation,
          noiseSuppress: true,
        ),
      );
      subscription = stream.listen(
        (data) {
          if (closed.isCompleted || data.isEmpty) return;
          if (continuous) {
            onAudio((pcm: data, sampleRate: sampleRate, channels: channels));
            return;
          }
          final maximum = sampleRate * channels * 2 * speechMaxRecordingSeconds;
          final remaining = maximum - capturedBytes;
          if (remaining > 0) {
            final pcm = data.length <= remaining
                ? data
                : Uint8List.sublistView(data, 0, remaining);
            capturedBytes += pcm.length;
            onAudio((pcm: pcm, sampleRate: sampleRate, channels: channels));
          }
        },
        onError: (Object _) {
          if (!closed.isCompleted) closed.complete(false);
        },
        onDone: () {
          if (!closed.isCompleted) closed.complete(stopping);
        },
      );
      final limitReached = Completer<bool>();
      if (!continuous) {
        limit = Timer(
          const Duration(seconds: speechMaxRecordingSeconds),
          () => limitReached.complete(true),
        );
      }
      started();
      final transcribe = await Future.any([
        stop,
        limitReached.future,
        closed.future,
      ]);
      if (closed.isCompleted && !await closed.future) {
        throw const SpeechFailure(.microphone);
      }
      if (!transcribe) return;
      stopping = true;
      await recorder.stop();
      if (!await closed.future) throw const SpeechFailure(.microphone);
    } finally {
      limit?.cancel();
      await subscription?.cancel();
      await recorder?.dispose();
    }
  }

  Future<void> _recordFromLanDevice(
    String hardwareId, {
    required Future<bool> stop,
    required bool continuous,
    required bool useBridgeAec3,
    required void Function() started,
    required void Function(SpeechAudioChunk) onAudio,
  }) async {
    if (useBridgeAec3) {
      _audioBridge.acquireAec3(hardwareId);
    }
    final closed = Completer<bool>();
    final limitReached = Completer<bool>();
    StreamSubscription<Uint8List>? subscription;
    Timer? limit;
    var capturedBytes = 0;
    final connection = _audioBridge.activeConnectionFor(hardwareId);
    void connectionChanged() {
      if (!closed.isCompleted &&
          !identical(
            _audioBridge.activeConnectionFor(hardwareId),
            connection,
          )) {
        closed.complete(false);
      }
    }

    _audioBridge.addListener(connectionChanged);
    var sessionAcquired = false;
    try {
      final stream = await _audioBridge.openCapture(hardwareId);
      sessionAcquired = true;
      if (closed.isCompleted) throw const SpeechFailure(.deviceOffline);
      subscription = stream.listen(
        (pcm) {
          if (closed.isCompleted || pcm.isEmpty) return;
          final cleaned = useBridgeAec3
              ? _audioBridge.processCapturePcm(pcm, hardwareId: hardwareId)
              : pcm;
          if (cleaned.isEmpty) return;
          if (continuous) {
            onAudio((pcm: cleaned, sampleRate: speechSampleRate, channels: 1));
            return;
          }
          final maximum = speechSampleRate * 2 * speechMaxRecordingSeconds;
          final remaining = maximum - capturedBytes;
          if (remaining > 0) {
            final slice = cleaned.length <= remaining
                ? cleaned
                : Uint8List.sublistView(cleaned, 0, remaining);
            capturedBytes += slice.length;
            onAudio((pcm: slice, sampleRate: speechSampleRate, channels: 1));
          }
        },
        onError: (Object _) {
          if (!closed.isCompleted) closed.complete(false);
        },
        onDone: () {
          if (!closed.isCompleted) closed.complete(false);
        },
      );
      if (!continuous) {
        limit = Timer(const Duration(seconds: speechMaxRecordingSeconds), () {
          if (!limitReached.isCompleted) limitReached.complete(true);
        });
      }
      started();
      await Future.any([stop, limitReached.future, closed.future]);
      if (closed.isCompleted && !await closed.future) {
        throw const SpeechFailure(.deviceOffline);
      }
    } finally {
      _audioBridge.removeListener(connectionChanged);
      limit?.cancel();
      await subscription?.cancel();
      if (sessionAcquired && connection != null) {
        _audioBridge.releaseVoiceSession(connection);
      }
      if (useBridgeAec3) {
        _audioBridge.releaseAec3(hardwareId);
      }
    }
  }
}
