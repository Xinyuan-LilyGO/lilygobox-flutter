import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'models.dart';

/// 绘图协议类型。新增第三方协议时，先在此增加枚举值，
/// 再实现 [ImageGenerationProvider] 并注册到 [ImageGenerationClient]。
enum AiImageGenerationProtocol {
  openAiImages,
  googleGemini;

  static AiImageGenerationProtocol fromServiceProtocol(AiApiProtocol p) =>
      switch (p) {
        AiApiProtocol.googleGemini => AiImageGenerationProtocol.googleGemini,
        AiApiProtocol.openAiChatCompletions ||
        AiApiProtocol.openAiResponses =>
          AiImageGenerationProtocol.openAiImages,
      };
}

class AiImageGenerationConfig {
  const AiImageGenerationConfig({
    this.enabled = false,
    this.serviceId,
    this.model = '',
    this.protocol,
    this.defaultSize = '1024x1024',
    this.defaultAspectRatio = '1:1',
  });

  final bool enabled;
  final String? serviceId;
  final String model;
  final AiImageGenerationProtocol? protocol;
  final String defaultSize;
  final String defaultAspectRatio;

  bool get isConfigured =>
      enabled &&
      serviceId != null &&
      serviceId!.trim().isNotEmpty &&
      model.trim().isNotEmpty;

  AiImageGenerationProtocol resolveProtocol(AiApiProtocol serviceProtocol) =>
      protocol ?? AiImageGenerationProtocol.fromServiceProtocol(serviceProtocol);

  AiImageGenerationConfig copyWith({
    bool? enabled,
    String? serviceId,
    bool clearServiceId = false,
    String? model,
    AiImageGenerationProtocol? protocol,
    bool clearProtocol = false,
    String? defaultSize,
    String? defaultAspectRatio,
  }) => AiImageGenerationConfig(
    enabled: enabled ?? this.enabled,
    serviceId: clearServiceId ? null : serviceId ?? this.serviceId,
    model: model ?? this.model,
    protocol: clearProtocol ? null : protocol ?? this.protocol,
    defaultSize: defaultSize ?? this.defaultSize,
    defaultAspectRatio: defaultAspectRatio ?? this.defaultAspectRatio,
  );

  @override
  bool operator ==(Object other) =>
      other is AiImageGenerationConfig &&
      other.enabled == enabled &&
      other.serviceId == serviceId &&
      other.model == model &&
      other.protocol == protocol &&
      other.defaultSize == defaultSize &&
      other.defaultAspectRatio == defaultAspectRatio;

  @override
  int get hashCode => Object.hash(
    enabled,
    serviceId,
    model,
    protocol,
    defaultSize,
    defaultAspectRatio,
  );
}

class AiImageGenerationRequest {
  const AiImageGenerationRequest({
    required this.prompt,
    required this.model,
    this.size,
    this.aspectRatio,
    this.count = 1,
  });

  final String prompt;
  final String model;
  final String? size;
  final String? aspectRatio;
  final int count;
}

class AiGeneratedImage {
  const AiGeneratedImage({
    required this.bytes,
    required this.mimeType,
    this.revisedPrompt,
    this.suggestedName,
  });

  final Uint8List bytes;
  final String mimeType;
  final String? revisedPrompt;
  final String? suggestedName;
}

class AiImageGenerationResult {
  const AiImageGenerationResult({
    required this.images,
    required this.model,
    required this.protocol,
  });

  final List<AiGeneratedImage> images;
  final String model;
  final AiImageGenerationProtocol protocol;
}

class ImageGenerationException implements Exception {
  const ImageGenerationException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => statusCode == null
      ? message
      : 'HTTP $statusCode: $message';
}

/// 可扩展的绘图服务提供方接口。
/// 后续接入 ComfyUI、SD WebUI 或自定义端点时实现此接口即可。
abstract interface class ImageGenerationProvider {
  bool supports(AiImageGenerationProtocol protocol);

  Future<AiImageGenerationResult> generate({
    required AiImageGenerationProtocol protocol,
    required AiImageGenerationRequest request,
    required String baseUrl,
    required String apiKey,
    http.Client? client,
    Future<void>? abort,
  });
}

/// 暴露给聊天模型的绘图工具定义；仅在已启用并配置绘图模型时注入。
const Map<String, Object?> imageGenerationToolDefinition = {
  'type': 'function',
  'function': {
    'name': 'generate_image',
    'description':
        'Generate one or more images from a detailed text prompt using the configured image generation model. Generated images are saved locally and displayed directly in the chat.',
    'parameters': {
      'type': 'object',
      'properties': {
        'prompt': {
          'type': 'string',
          'description':
              'Detailed visual prompt describing subject, style, composition, lighting, and colors.',
        },
        'size': {
          'type': 'string',
          'description':
              'Optional image size for OpenAI-compatible models, e.g. 1024x1024, 1536x1024, 1024x1536.',
        },
        'aspect_ratio': {
          'type': 'string',
          'description':
              'Optional aspect ratio for Gemini models, e.g. 1:1, 16:9, 9:16, 4:3, 3:4.',
        },
        'count': {
          'type': 'integer',
          'minimum': 1,
          'maximum': 4,
          'description': 'Number of images to generate (default 1).',
        },
      },
      'required': ['prompt'],
      'additionalProperties': false,
    },
  },
};
