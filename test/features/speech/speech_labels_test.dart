import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/features/speech/domain/speech_model.dart';
import 'package:lilygobox/features/speech/presentation/speech_labels.dart';
import 'package:lilygobox/generated/l10n/app_localizations_zh.dart';

void main() {
  test('speechVoiceLabel uses uniform numbered labels for all synthesis models', () {
    final l10n = AppLocalizationsZh();
    const vits = SpeechModel(
      id: 'vits-model',
      format: .chineseVits,
      name: 'vits-zh',
      voiceCount: 5,
    );
    const supertonic = SpeechModel(
      id: 'supertonic-model',
      format: .supertonic,
      name: 'sherpa-onnx-supertonic-3-tts-int8-2026-05-11',
      voiceCount: 10,
    );

    expect(speechVoiceLabel(l10n, vits, 0), l10n.speechVoiceNumber(1));
    expect(speechVoiceLabel(l10n, supertonic, 3), l10n.speechVoiceNumber(4));
  });
}
