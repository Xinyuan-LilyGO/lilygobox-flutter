import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/features/assistant/domain/model_brand.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/model_brand_icon.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('GPT Image 2 uses the shared OpenAI artwork', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(child: ModelBrandIcon(model: 'gpt-image-2')),
      ),
    );
    await tester.pumpAndSettle();
    final icon = find.byKey(const ValueKey('ai-model-brand-openai'));
    expect(icon, findsOneWidget);
    expect(tester.getSize(icon), const Size.square(14));
  });

  test('only complete known model IDs determine the icon, not route names', () {
    for (final id in [
      'gpt-image-2',
      'gpt-image-2-2026-04-21',
      'group/GPT-6.2-SOL',
      'codex-auto-review',
      'gpt-image-2.6-flare',
    ]) {
      expect(modelBrandForId(id), 'openai', reason: id);
    }
    expect(modelBrandForId('openai/gemini-4-neon'), 'gemini');
    expect(modelBrandForId('group/deepseek-flash'), 'deepseek');
    for (final id in [
      null,
      '',
      'openai/custom-model',
      'custom-gpt-image-2',
      'gpt-image-2-2099-01-01',
      'gpt-image-2-fast',
      'gpt-6.2-sol-custom',
      'codex-custom',
      'gemini-custom',
      'deepseek-custom',
    ]) {
      expect(modelBrandForId(id), isNull, reason: id);
    }
  });
}
