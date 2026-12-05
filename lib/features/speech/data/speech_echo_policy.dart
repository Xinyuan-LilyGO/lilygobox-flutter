import 'lan_device_audio_bridge.dart';
import 'speech_aec3.dart';

class SpeechEchoPolicy {
  const SpeechEchoPolicy._({
    required this.hasLanAudio,
    required this.hasLocalAec3,
  });

  factory SpeechEchoPolicy.forDevices({
    required String? captureDeviceId,
    required String? playbackDeviceId,
    required bool echoCancellation,
    bool? aec3Available,
  }) {
    final hasLanAudio =
        parseLanDeviceAudioId(captureDeviceId) != null ||
        parseLanDeviceAudioId(playbackDeviceId) != null;
    return SpeechEchoPolicy._(
      hasLanAudio: hasLanAudio,
      hasLocalAec3:
          !hasLanAudio &&
          echoCancellation &&
          (aec3Available ?? WebRtcAec3Library.tryLoad() != null),
    );
  }

  final bool hasLanAudio;
  final bool hasLocalAec3;

  Duration get playbackCooldown => switch ((hasLanAudio, hasLocalAec3)) {
    (true, _) => const Duration(milliseconds: 1200),
    (_, true) => const Duration(milliseconds: 200),
    _ => const Duration(milliseconds: 1500),
  };

  Duration get recentTextWindow =>
      hasLocalAec3 ? const Duration(seconds: 2) : const Duration(seconds: 12);
}
