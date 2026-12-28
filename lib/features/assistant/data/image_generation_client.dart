import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../domain/image_generation.dart';

String _normalizeBaseUrl(String raw) {
  var value = raw.trim();
  while (value.endsWith('/')) {
    value = value.substring(0, value.length - 1);
  }
  return value;
}

String _detectImageMime(Uint8List bytes, String? headerMime) {
  final normalized = headerMime?.split(';').first.trim().toLowerCase();
  if (normalized != null && normalized.startsWith('image/')) {
    return normalized;
  }
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return 'image/png';
  }
  if (bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF) {
    return 'image/jpeg';
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return 'image/webp';
  }
  if (bytes.length >= 6 &&
      bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46) {
    return 'image/gif';
  }
  return 'image/png';
}

Future<T> _raceAbort<T>(Future<T> task, Future<void>? abort) {
  if (abort == null) return task;
  final completer = Completer<T>();
  var cancelled = false;
  abort.then((_) {
    if (!completer.isCompleted) {
      cancelled = true;
      completer.completeError(
        const ImageGenerationException('Image generation cancelled'),
      );
    }
  });
  task.then(
    (value) {
      if (!cancelled && !completer.isCompleted) completer.complete(value);
    },
    onError: (Object error, StackTrace stack) {
      if (!cancelled && !completer.isCompleted) {
        completer.completeError(error, stack);
      }
    },
  );
  return completer.future;
}

String _extractErrorMessage(String body, int statusCode) {
  try {
    final decoded = jsonDecode(body);
    if (decoded is Map) {
      final error = decoded['error'];
      if (error is Map && error['message'] is String) {
        return error['message'] as String;
      }
      if (error is String && error.isNotEmpty) return error;
      if (decoded['message'] is String) return decoded['message'] as String;
    }
  } on FormatException {
    // 保留原始文本摘要。
  }
  final trimmed = body.trim();
  if (trimmed.isEmpty) return 'Request failed (HTTP $statusCode)';
  return trimmed.length > 240 ? '${trimmed.substring(0, 240)}...' : trimmed;
}

String _extensionForMime(String mimeType) => switch (mimeType.toLowerCase()) {
  'image/jpeg' || 'image/jpg' => 'jpg',
  'image/webp' => 'webp',
  'image/gif' => 'gif',
  'image/bmp' => 'bmp',
  _ => 'png',
};

/// 构造 RFC 7578 multipart/form-data 请求体（无需直接依赖传递包 http_parser）。
({Uint8List body, String contentType}) _encodeMultipart({
  required Map<String, String> fields,
  required List<AiReferenceImage> images,
}) {
  final boundary =
      '----LilygoBoxImg${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}';
  final builder = BytesBuilder(copy: false);
  void writeText(String s) => builder.add(utf8.encode(s));

  fields.forEach((key, value) {
    writeText('--$boundary\r\n');
    writeText('Content-Disposition: form-data; name="$key"\r\n\r\n');
    writeText('$value\r\n');
  });

  final fieldName = images.length > 1 ? 'image[]' : 'image';
  for (var i = 0; i < images.length; i++) {
    final img = images[i];
    final mime = _detectImageMime(img.bytes, img.mimeType);
    final rawName = img.fileName?.trim() ?? '';
    final safeName = rawName.isEmpty
        ? 'reference_${i + 1}.${_extensionForMime(mime)}'
        : rawName.replaceAll(RegExp(r'["\r\n\\/]'), '_');
    writeText('--$boundary\r\n');
    writeText(
      'Content-Disposition: form-data; name="$fieldName"; filename="$safeName"\r\n',
    );
    writeText('Content-Type: $mime\r\n\r\n');
    builder.add(img.bytes);
    writeText('\r\n');
  }
  writeText('--$boundary--\r\n');
  return (
    body: builder.takeBytes(),
    contentType: 'multipart/form-data; boundary=$boundary',
  );
}

/// OpenAI `/v1/images/generations` 与 `/v1/images/edits` 兼容协议实现。
/// 同时支持 `b64_json` 与临时 `url`（自动下载为本地字节）。
class OpenAiImageGenerationProvider implements ImageGenerationProvider {
  const OpenAiImageGenerationProvider({
    this.timeout = const Duration(minutes: 10),
  });

  /// 对齐官方 OpenAI SDK 默认超时（10 分钟 / 600 秒）。
  final Duration timeout;

  @override
  bool supports(AiImageGenerationProtocol protocol) =>
      protocol == AiImageGenerationProtocol.openAiImages;

  @override
  Future<AiImageGenerationResult> generate({
    required AiImageGenerationProtocol protocol,
    required AiImageGenerationRequest request,
    required String baseUrl,
    required String apiKey,
    http.Client? client,
    Future<void>? abort,
  }) async {
    final base = _normalizeBaseUrl(baseUrl);
    if (base.isEmpty) {
      throw const ImageGenerationException('Base URL is required');
    }
    final count = request.count.clamp(1, 10);
    final hasRefs = request.referenceImages.isNotEmpty;
    final cleanBase = base.endsWith('/images/generations')
        ? base.substring(0, base.length - '/images/generations'.length)
        : base.endsWith('/images/edits')
        ? base.substring(0, base.length - '/images/edits'.length)
        : base;
    final endpoint = Uri.parse(
      hasRefs ? '$cleanBase/images/edits' : '$cleanBase/images/generations',
    );
    final ownsClient = client == null;
    final httpClient = client ?? http.Client();
    try {
      final http.Response response;
      if (hasRefs) {
        final fields = <String, String>{
          'model': request.model,
          'prompt': request.prompt,
          'n': '$count',
          if (request.size != null && request.size!.trim().isNotEmpty)
            'size': request.size!.trim(),
          if (request.background != null &&
              request.background!.trim().isNotEmpty)
            'background': request.background!.trim(),
          if (request.quality != null && request.quality!.trim().isNotEmpty)
            'quality': request.quality!.trim(),
        };
        final multipart = _encodeMultipart(
          fields: fields,
          images: request.referenceImages,
        );
        response = await _raceAbort(
          httpClient
              .post(
                endpoint,
                headers: {
                  'Content-Type': multipart.contentType,
                  if (apiKey.trim().isNotEmpty)
                    'Authorization': 'Bearer ${apiKey.trim()}',
                },
                body: multipart.body,
              )
              .timeout(timeout),
          abort,
        );
      } else {
        final body = <String, Object?>{
          'model': request.model,
          'prompt': request.prompt,
          'n': count,
          if (request.size != null && request.size!.trim().isNotEmpty)
            'size': request.size!.trim(),
          if (request.background != null &&
              request.background!.trim().isNotEmpty)
            'background': request.background!.trim(),
          if (request.quality != null && request.quality!.trim().isNotEmpty)
            'quality': request.quality!.trim(),
        };
        response = await _raceAbort(
          httpClient
              .post(
                endpoint,
                headers: {
                  'Content-Type': 'application/json',
                  if (apiKey.trim().isNotEmpty)
                    'Authorization': 'Bearer ${apiKey.trim()}',
                },
                body: jsonEncode(body),
              )
              .timeout(timeout),
          abort,
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ImageGenerationException(
          _extractErrorMessage(response.body, response.statusCode),
          statusCode: response.statusCode,
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map || decoded['data'] is! List) {
        throw const ImageGenerationException('Invalid image response format');
      }
      final images = <AiGeneratedImage>[];
      for (final raw in decoded['data'] as List) {
        if (raw is! Map) continue;
        final revisedPrompt = raw['revised_prompt'] as String?;
        final b64 = raw['b64_json'];
        if (b64 is String && b64.isNotEmpty) {
          final bytes = base64Decode(b64);
          images.add(
            AiGeneratedImage(
              bytes: bytes,
              mimeType: _detectImageMime(bytes, null),
              revisedPrompt: revisedPrompt,
            ),
          );
          continue;
        }
        final url = raw['url'];
        if (url is String && url.isNotEmpty) {
          final uri = Uri.tryParse(url);
          if (uri == null ||
              (uri.scheme != 'https' && uri.scheme != 'http')) {
            throw const ImageGenerationException(
              'Unsupported image URL returned by provider',
            );
          }
          final downloaded = await _raceAbort(
            httpClient.get(uri).timeout(timeout),
            abort,
          );
          if (downloaded.statusCode < 200 || downloaded.statusCode >= 300) {
            throw ImageGenerationException(
              'Failed to download generated image',
              statusCode: downloaded.statusCode,
            );
          }
          final bytes = downloaded.bodyBytes;
          images.add(
            AiGeneratedImage(
              bytes: bytes,
              mimeType: _detectImageMime(
                bytes,
                downloaded.headers['content-type'],
              ),
              revisedPrompt: revisedPrompt,
            ),
          );
        }
      }
      if (images.isEmpty) {
        throw const ImageGenerationException('No images returned by provider');
      }
      return AiImageGenerationResult(
        images: images,
        model: request.model,
        protocol: protocol,
      );
    } finally {
      if (ownsClient) httpClient.close();
    }
  }
}

/// Google Gemini 原生 `generateContent` 图片输出协议实现（`inlineData`）。
class GeminiImageGenerationProvider implements ImageGenerationProvider {
  const GeminiImageGenerationProvider({this.timeout});

  /// 对齐官方 google-genai SDK 默认行为（不额外设置硬超时）。
  final Duration? timeout;

  @override
  bool supports(AiImageGenerationProtocol protocol) =>
      protocol == AiImageGenerationProtocol.googleGemini;

  @override
  Future<AiImageGenerationResult> generate({
    required AiImageGenerationProtocol protocol,
    required AiImageGenerationRequest request,
    required String baseUrl,
    required String apiKey,
    http.Client? client,
    Future<void>? abort,
  }) async {
    final base = _normalizeBaseUrl(baseUrl);
    if (base.isEmpty) {
      throw const ImageGenerationException('Base URL is required');
    }
    final cleanModel = request.model.replaceFirst(RegExp(r'^models/'), '');
    final endpoint = Uri.parse(
      '$base/models/${Uri.encodeComponent(cleanModel)}:generateContent',
    );
    final aspectRatio = request.aspectRatio?.trim();
    final generationConfig = <String, Object?>{
      'responseModalities': ['TEXT', 'IMAGE'],
      if (aspectRatio != null && aspectRatio.isNotEmpty)
        'imageConfig': {'aspectRatio': aspectRatio},
    };
    final parts = <Map<String, Object?>>[
      {'text': request.prompt},
      for (final img in request.referenceImages)
        {
          'inlineData': {
            'mimeType': _detectImageMime(img.bytes, img.mimeType),
            'data': base64Encode(img.bytes),
          },
        },
    ];
    final body = <String, Object?>{
      'contents': [
        {
          'role': 'user',
          'parts': parts,
        },
      ],
      'generationConfig': generationConfig,
    };
    final ownsClient = client == null;
    final httpClient = client ?? http.Client();
    try {
      final requestFuture = httpClient.post(
        endpoint,
        headers: {
          'Content-Type': 'application/json',
          if (apiKey.trim().isNotEmpty) 'x-goog-api-key': apiKey.trim(),
        },
        body: jsonEncode(body),
      );
      final response = await _raceAbort(
        timeout == null ? requestFuture : requestFuture.timeout(timeout!),
        abort,
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ImageGenerationException(
          _extractErrorMessage(response.body, response.statusCode),
          statusCode: response.statusCode,
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map || decoded['candidates'] is! List) {
        throw const ImageGenerationException(
          'Invalid Gemini image response format',
        );
      }
      final images = <AiGeneratedImage>[];
      String? revisedPrompt;
      for (final candidate in decoded['candidates'] as List) {
        if (candidate is! Map) continue;
        final content = candidate['content'];
        if (content is! Map || content['parts'] is! List) continue;
        for (final part in content['parts'] as List) {
          if (part is! Map) continue;
          if (part['text'] is String && (part['text'] as String).isNotEmpty) {
            revisedPrompt ??= (part['text'] as String).trim();
          }
          final inline = part['inlineData'] ?? part['inline_data'];
          if (inline is Map && inline['data'] is String) {
            final bytes = base64Decode(inline['data'] as String);
            final rawMime =
                (inline['mimeType'] ?? inline['mime_type']) as String?;
            images.add(
              AiGeneratedImage(
                bytes: bytes,
                mimeType: _detectImageMime(bytes, rawMime),
                revisedPrompt: revisedPrompt,
              ),
            );
          }
        }
      }
      if (images.isEmpty) {
        throw const ImageGenerationException(
          'No images returned by Gemini model',
        );
      }
      return AiImageGenerationResult(
        images: images,
        model: request.model,
        protocol: protocol,
      );
    } finally {
      if (ownsClient) httpClient.close();
    }
  }
}

/// 可扩展的绘图客户端注册表。
/// 默认内置 OpenAI 兼容协议与 Google Gemini 原生协议。
class ImageGenerationClient {
  ImageGenerationClient({List<ImageGenerationProvider>? providers})
    : _providers = [...?providers];

  factory ImageGenerationClient.standard() => ImageGenerationClient(
    providers: const [
      OpenAiImageGenerationProvider(),
      GeminiImageGenerationProvider(),
    ],
  );

  final List<ImageGenerationProvider> _providers;

  void register(ImageGenerationProvider provider) {
    _providers.add(provider);
  }

  bool supports(AiImageGenerationProtocol protocol) =>
      _providers.any((provider) => provider.supports(protocol));

  ImageGenerationProvider _resolve(AiImageGenerationProtocol protocol) {
    for (final provider in _providers) {
      if (provider.supports(protocol)) return provider;
    }
    throw ImageGenerationException(
      'No image generation provider registered for ${protocol.name}',
    );
  }

  Future<AiImageGenerationResult> generate({
    required AiImageGenerationProtocol protocol,
    required AiImageGenerationRequest request,
    required String baseUrl,
    required String apiKey,
    http.Client? client,
    Future<void>? abort,
  }) => _resolve(protocol).generate(
    protocol: protocol,
    request: request,
    baseUrl: baseUrl,
    apiKey: apiKey,
    client: client,
    abort: abort,
  );
}
