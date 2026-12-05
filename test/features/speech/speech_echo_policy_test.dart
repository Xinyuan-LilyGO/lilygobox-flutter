import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/features/speech/data/lan_device_audio_bridge.dart';
import 'package:lilygobox/features/speech/data/speech_echo_policy.dart';

void main() {
  final lan = lanDeviceAudioId('remote');
  final lanRoutes = [
    (description: 'LAN capture', capture: lan, playback: 'speaker'),
    (description: 'LAN playback', capture: 'microphone', playback: lan),
    (description: 'LAN capture and playback', capture: lan, playback: lan),
  ];

  for (final route in lanRoutes) {
    test(
      '${route.description} uses longer echo protection with AEC3 loaded',
      () {
        final policy = SpeechEchoPolicy.forDevices(
          captureDeviceId: route.capture,
          playbackDeviceId: route.playback,
          echoCancellation: true,
          aec3Available: true,
        );

        expect(policy.hasLocalAec3, isFalse);
        expect(policy.playbackCooldown, const Duration(milliseconds: 1200));
        expect(policy.recentTextWindow, const Duration(seconds: 12));
      },
    );
  }

  test('local AEC3 keeps the fast cooldown and short text window', () {
    final policy = SpeechEchoPolicy.forDevices(
      captureDeviceId: 'microphone',
      playbackDeviceId: 'speaker',
      echoCancellation: true,
      aec3Available: true,
    );

    expect(policy.hasLocalAec3, isTrue);
    expect(policy.playbackCooldown, const Duration(milliseconds: 200));
    expect(policy.recentTextWindow, const Duration(seconds: 2));
  });

  test('local audio uses fallback timing when echo cancellation is off', () {
    final policy = SpeechEchoPolicy.forDevices(
      captureDeviceId: 'microphone',
      playbackDeviceId: 'speaker',
      echoCancellation: false,
      aec3Available: true,
    );

    expect(policy.hasLocalAec3, isFalse);
    expect(policy.playbackCooldown, const Duration(milliseconds: 1500));
    expect(policy.recentTextWindow, const Duration(seconds: 12));
  });

  test('local audio uses fallback timing when AEC3 cannot load', () {
    final policy = SpeechEchoPolicy.forDevices(
      captureDeviceId: 'microphone',
      playbackDeviceId: 'speaker',
      echoCancellation: true,
      aec3Available: false,
    );

    expect(policy.hasLocalAec3, isFalse);
    expect(policy.playbackCooldown, const Duration(milliseconds: 1500));
    expect(policy.recentTextWindow, const Duration(seconds: 12));
  });
}
