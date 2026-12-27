import '../../../core/storage/preferences.dart';
import '../domain/image_generation.dart';

/// 绘图模型全局配置在 [AppPreferences] 中的持久化助手。
abstract final class ImageGenerationPreferences {
  static const keyEnabled = 'assistant.imageGeneration.enabled';
  static const keyServiceId = 'assistant.imageGeneration.serviceId';
  static const keyModel = 'assistant.imageGeneration.model';
  static const keyProtocol = 'assistant.imageGeneration.protocol';
  static const keyDefaultSize = 'assistant.imageGeneration.defaultSize';
  static const keyDefaultAspectRatio =
      'assistant.imageGeneration.defaultAspectRatio';

  static AiImageGenerationConfig load(AppPreferences? prefs) {
    if (prefs == null) return const AiImageGenerationConfig();
    final serviceId = prefs.stringValue(keyServiceId, '').trim();
    final protocolName = prefs.stringValue(keyProtocol, '').trim();
    AiImageGenerationProtocol? protocol;
    for (final value in AiImageGenerationProtocol.values) {
      if (value.name == protocolName) {
        protocol = value;
        break;
      }
    }
    return AiImageGenerationConfig(
      enabled: prefs.boolValue(keyEnabled, false),
      serviceId: serviceId.isEmpty ? null : serviceId,
      model: prefs.stringValue(keyModel, '').trim(),
      protocol: protocol,
      defaultSize: prefs.stringValue(keyDefaultSize, '1024x1024'),
      defaultAspectRatio: prefs.stringValue(keyDefaultAspectRatio, '1:1'),
    );
  }

  static void save(AppPreferences? prefs, AiImageGenerationConfig config) {
    if (prefs == null) return;
    prefs.setValue(keyEnabled, config.enabled);
    prefs.setValue(keyServiceId, config.serviceId ?? '');
    prefs.setValue(keyModel, config.model.trim());
    prefs.setValue(keyProtocol, config.protocol?.name ?? '');
    prefs.setValue(keyDefaultSize, config.defaultSize);
    prefs.setValue(keyDefaultAspectRatio, config.defaultAspectRatio);
  }
}
