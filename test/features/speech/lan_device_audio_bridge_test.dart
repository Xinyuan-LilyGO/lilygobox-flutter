import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/features/speech/data/lan_device_audio_bridge.dart';
import 'package:lilygobox/features/speech/data/speech_aec3.dart';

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
