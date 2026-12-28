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
  });

  final bool enabled;
  final String? serviceId;
  final String model;
  final AiImageGenerationProtocol? protocol;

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
  }) => AiImageGenerationConfig(
    enabled: enabled ?? this.enabled,
    serviceId: clearServiceId ? null : serviceId ?? this.serviceId,
    model: model ?? this.model,
    protocol: clearProtocol ? null : protocol ?? this.protocol,
  );

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    if (serviceId != null && serviceId!.trim().isNotEmpty)
      'serviceId': serviceId!.trim(),
    if (model.trim().isNotEmpty) 'model': model.trim(),
    if (protocol != null) 'protocol': protocol!.name,
  };

  static AiImageGenerationConfig? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final rawService = raw['serviceId'];
    final serviceId = rawService is String && rawService.trim().isNotEmpty
        ? rawService.trim()
        : null;
    final rawModel = raw['model'];
    final model = rawModel is String ? rawModel.trim() : '';
    final rawProtocol = raw['protocol'];
    AiImageGenerationProtocol? protocol;
    if (rawProtocol is String) {
      for (final value in AiImageGenerationProtocol.values) {
        if (value.name == rawProtocol.trim()) {
          protocol = value;
          break;
        }
      }
    }
    return AiImageGenerationConfig(
      enabled: raw['enabled'] == true,
      serviceId: serviceId,
      model: model,
      protocol: protocol,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AiImageGenerationConfig &&
      other.enabled == enabled &&
      other.serviceId == serviceId &&
      other.model == model &&
      other.protocol == protocol;

  @override
  int get hashCode => Object.hash(
    enabled,
    serviceId,
    model,
    protocol,
  );
}

class AiReferenceImage {
  const AiReferenceImage({
    required this.bytes,
    required this.mimeType,
    this.fileName,
  });

  final Uint8List bytes;
  final String mimeType;
  final String? fileName;
}

class AiImageGenerationRequest {
  const AiImageGenerationRequest({
    required this.prompt,
    required this.model,
    this.size,
    this.aspectRatio,
    this.background,
    this.quality,
    this.count = 1,
    this.referenceImages = const [],
  });

  final String prompt;
  final String model;
  final String? size;
  final String? aspectRatio;
  final String? background;
  final String? quality;
  final int count;
  final List<AiReferenceImage> referenceImages;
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

/// 仅解析图片文件头读取真实像素宽高（PNG / JPEG / WebP / GIF / BMP），零整图解码开销、零 token。
({int width, int height})? readImageDimensions(Uint8List bytes) {
  if (bytes.length < 10) return null;
  final data = ByteData.sublistView(bytes);

  // PNG: 8-byte signature + IHDR chunk (width/height at offset 16/20, big-endian).
  if (bytes.length >= 24 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0D &&
      bytes[5] == 0x0A &&
      bytes[6] == 0x1A &&
      bytes[7] == 0x0A) {
    final w = data.getUint32(16, Endian.big);
    final h = data.getUint32(20, Endian.big);
    if (w > 0 && h > 0) return (width: w, height: h);
    return null;
  }

  // GIF: GIF87a / GIF89a (width/height at offset 6/8, little-endian).
  if (bytes.length >= 10 &&
      bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x38) {
    final w = data.getUint16(6, Endian.little);
    final h = data.getUint16(8, Endian.little);
    if (w > 0 && h > 0) return (width: w, height: h);
    return null;
  }

  // BMP: 'BM' header (width/height at offset 18/22, little-endian).
  if (bytes.length >= 26 && bytes[0] == 0x42 && bytes[1] == 0x4D) {
    final w = data.getInt32(18, Endian.little).abs();
    final h = data.getInt32(22, Endian.little).abs();
    if (w > 0 && h > 0) return (width: w, height: h);
    return null;
  }

  // WebP: RIFF....WEBP (VP8X / VP8L / VP8 ).
  if (bytes.length >= 30 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    final c0 = bytes[12], c1 = bytes[13], c2 = bytes[14], c3 = bytes[15];
    // VP8X (extended)
    if (c0 == 0x56 && c1 == 0x50 && c2 == 0x38 && c3 == 0x58) {
      final w = 1 + (bytes[24] | (bytes[25] << 8) | (bytes[26] << 16));
      final h = 1 + (bytes[27] | (bytes[28] << 8) | (bytes[29] << 16));
      if (w > 0 && h > 0) return (width: w, height: h);
    }
    // VP8L (lossless)
    if (c0 == 0x56 && c1 == 0x50 && c2 == 0x38 && c3 == 0x4C && bytes[20] == 0x2F) {
      final b = data.getUint32(21, Endian.little);
      final w = (b & 0x3FFF) + 1;
      final h = ((b >> 14) & 0x3FFF) + 1;
      if (w > 0 && h > 0) return (width: w, height: h);
    }
    // VP8  (lossy)
    if (c0 == 0x56 && c1 == 0x50 && c2 == 0x38 && c3 == 0x20 &&
        bytes[23] == 0x9D && bytes[24] == 0x01 && bytes[25] == 0x2A) {
      final w = data.getUint16(26, Endian.little) & 0x3FFF;
      final h = data.getUint16(28, Endian.little) & 0x3FFF;
      if (w > 0 && h > 0) return (width: w, height: h);
    }
    return null;
  }

  // JPEG: scan markers for SOF0..SOF15 (excluding DHT 0xC4, JPG 0xC8, DAC 0xCC).
  if (bytes[0] == 0xFF && bytes[1] == 0xD8) {
    var i = 2;
    while (i + 8 < bytes.length) {
      if (bytes[i] != 0xFF) return null;
      while (i < bytes.length && bytes[i] == 0xFF) {
        i++;
      }
      if (i >= bytes.length) return null;
      final marker = bytes[i++];
      if (marker == 0xD9 || marker == 0xDA) return null; // EOI / SOS
      if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) continue;
      if (i + 2 > bytes.length) return null;
      final segLen = data.getUint16(i, Endian.big);
      if (segLen < 2 || i + segLen > bytes.length) return null;
      final isSof = marker >= 0xC0 &&
          marker <= 0xCF &&
          marker != 0xC4 &&
          marker != 0xC8 &&
          marker != 0xCC;
      if (isSof && segLen >= 7) {
        final h = data.getUint16(i + 3, Endian.big);
        final w = data.getUint16(i + 5, Endian.big);
        if (w > 0 && h > 0) return (width: w, height: h);
        return null;
      }
      i += segLen;
    }
  }
  return null;
}

/// 暴露给聊天模型的绘图工具定义；仅在已启用并配置绘图模型时注入。
const Map<String, Object?> imageGenerationToolDefinition = {
  'type': 'function',
  'function': {
    'name': 'generate_image',
    'description':
        'Generate or edit one or more images using the configured image generation model. For image-to-image/editing, pass `reference_images` (local paths / file:// URLs) and/or set `use_user_images: true` to use images uploaded by the user in chat. Images are saved locally and NOT shown automatically — in this app, Markdown `![alt](file:///path)` renders a local image directly in chat. After generating (and any post-processing), include only the final image(s) you want the user to see using `![alt](url)`.',
    'parameters': {
      'type': 'object',
      'properties': {
        'prompt': {
          'type': 'string',
          'description':
              'Detailed visual prompt describing subject, style, composition, lighting, colors, or requested edits.',
        },
        'reference_images': {
          'type': 'array',
          'items': {'type': 'string'},
          'maxItems': 16,
          'description':
              'Optional local image file paths or file:// URLs to use as reference/source images for image-to-image editing.',
        },
        'use_user_images': {
          'type': 'boolean',
          'description':
              'Optional. Set true to include the image(s) attached in the current or most recent user message as reference images.',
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
        'background': {
          'type': 'string',
          'enum': ['auto', 'transparent', 'opaque'],
          'description':
              'Optional background mode for OpenAI-compatible image models. Only pass when the user asks for a transparent or opaque background.',
        },
        'quality': {
          'type': 'string',
          'enum': ['auto', 'low', 'medium', 'high'],
          'description':
              'Optional output quality for OpenAI-compatible image models. Only pass when the user specifies quality/draft/HD preferences.',
        },
        'count': {
          'type': 'integer',
          'minimum': 1,
          'maximum': 10,
          'description': 'Number of images to generate (default 1).',
        },
      },
      'required': ['prompt'],
      'additionalProperties': false,
    },
  },
};
