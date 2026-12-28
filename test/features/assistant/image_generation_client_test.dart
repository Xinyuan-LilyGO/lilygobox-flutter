import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lilygobox/features/assistant/data/image_generation_client.dart';
import 'package:lilygobox/features/assistant/domain/image_generation.dart';

class _StubProvider implements ImageGenerationProvider {
  _StubProvider(this.protocol);
  final AiImageGenerationProtocol protocol;

  @override
  bool supports(AiImageGenerationProtocol p) => p == protocol;

  @override
  Future<AiImageGenerationResult> generate({
    required AiImageGenerationProtocol protocol,
    required AiImageGenerationRequest request,
    required String baseUrl,
    required String apiKey,
    http.Client? client,
    Future<void>? abort,
  }) async => AiImageGenerationResult(
    images: [
      AiGeneratedImage(
        bytes: Uint8List.fromList([1, 2, 3]),
        mimeType: 'image/png',
      ),
    ],
    model: request.model,
    protocol: protocol,
  );
}

void main() {
  group('ImageGenerationClient', () {
    test('OpenAI provider parses b64_json responses', () async {
      final expectedBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2]);
      final client = MockClient((request) async {
        expect(request.url.toString(), 'https://example.com/v1/images/generations');
        expect(request.headers['Authorization'], 'Bearer sk-test');
        final body = jsonDecode(request.body) as Map;
        expect(body['model'], 'gpt-image-1');
        expect(body['prompt'], 'a calm purple aurora');
        expect(body['size'], '1024x1024');
        return http.Response(
          jsonEncode({
            'data': [
              {
                'b64_json': base64Encode(expectedBytes),
                'revised_prompt': 'A calm purple aurora over mountains.',
              },
            ],
          }),
          200,
        );
      });

      final result = await ImageGenerationClient.standard().generate(
        protocol: AiImageGenerationProtocol.openAiImages,
        request: const AiImageGenerationRequest(
          prompt: 'a calm purple aurora',
          model: 'gpt-image-1',
          size: '1024x1024',
        ),
        baseUrl: 'https://example.com/v1',
        apiKey: 'sk-test',
        client: client,
      );

      expect(result.images, hasLength(1));
      expect(result.images.single.bytes, equals(expectedBytes));
      expect(result.images.single.mimeType, 'image/png');
      expect(
        result.images.single.revisedPrompt,
        'A calm purple aurora over mountains.',
      );
    });

    test('OpenAI provider downloads URL responses into local bytes', () async {
      final downloadedBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 9]);
      final client = MockClient((request) async {
        if (request.method == 'POST') {
          return http.Response(
            jsonEncode({
              'data': [
                {'url': 'https://cdn.example.com/temp.jpg'},
              ],
            }),
            200,
          );
        }
        expect(request.url.toString(), 'https://cdn.example.com/temp.jpg');
        return http.Response.bytes(
          downloadedBytes,
          200,
          headers: {'content-type': 'image/jpeg'},
        );
      });

      final result = await ImageGenerationClient.standard().generate(
        protocol: AiImageGenerationProtocol.openAiImages,
        request: const AiImageGenerationRequest(
          prompt: 'minimalist desk',
          model: 'dall-e-3',
        ),
        baseUrl: 'https://example.com/v1',
        apiKey: 'sk-test',
        client: client,
      );

      expect(result.images.single.bytes, equals(downloadedBytes));
      expect(result.images.single.mimeType, 'image/jpeg');
    });

    test('Gemini provider parses inlineData images and text note', () async {
      final imageBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 7, 8]);
      final client = MockClient((request) async {
        expect(
          request.url.toString(),
          'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash-image:generateContent',
        );
        expect(request.headers['x-goog-api-key'], 'gm-key');
        final body = jsonDecode(request.body) as Map;
        final cfg = body['generationConfig'] as Map;
        expect(cfg['responseModalities'], ['TEXT', 'IMAGE']);
        expect((cfg['imageConfig'] as Map)['aspectRatio'], '16:9');
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': 'Generated illustration.'},
                    {
                      'inlineData': {
                        'mimeType': 'image/png',
                        'data': base64Encode(imageBytes),
                      },
                    },
                  ],
                },
              },
            ],
          }),
          200,
        );
      });

      final result = await ImageGenerationClient.standard().generate(
        protocol: AiImageGenerationProtocol.googleGemini,
        request: const AiImageGenerationRequest(
          prompt: 'paper texture notebook',
          model: 'models/gemini-2.5-flash-image',
          aspectRatio: '16:9',
        ),
        baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
        apiKey: 'gm-key',
        client: client,
      );

      expect(result.images, hasLength(1));
      expect(result.images.single.bytes, equals(imageBytes));
      expect(result.images.single.revisedPrompt, 'Generated illustration.');
    });

    test('supports registering custom extensible providers', () async {
      final registry = ImageGenerationClient();
      expect(registry.supports(AiImageGenerationProtocol.openAiImages), isFalse);
      registry.register(_StubProvider(AiImageGenerationProtocol.openAiImages));
      expect(registry.supports(AiImageGenerationProtocol.openAiImages), isTrue);
    });

    test('OpenAI provider uses /images/edits multipart when referenceImages provided', () async {
      final refBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3, 4]);
      final outBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 9, 8, 7, 6]);
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.toString(), 'https://api.example.test/v1/images/edits');
        expect(request.headers['content-type'], startsWith('multipart/form-data; boundary='));
        final bodyText = latin1.decode(request.bodyBytes);
        expect(bodyText, contains('name="model"'));
        expect(bodyText, contains('gpt-image-1'));
        expect(bodyText, contains('name="prompt"'));
        expect(bodyText, contains('make the hair gold'));
        expect(bodyText, contains('name="image"; filename="source.png"'));
        expect(bodyText, contains('Content-Type: image/png'));
        return http.Response(
          jsonEncode({
            'data': [
              {'b64_json': base64Encode(outBytes)},
            ],
          }),
          200,
        );
      });

      final result = await ImageGenerationClient.standard().generate(
        protocol: AiImageGenerationProtocol.openAiImages,
        request: AiImageGenerationRequest(
          prompt: 'make the hair gold',
          model: 'gpt-image-1',
          referenceImages: [
            AiReferenceImage(
              bytes: refBytes,
              mimeType: 'image/png',
              fileName: 'source.png',
            ),
          ],
        ),
        baseUrl: 'https://api.example.test/v1',
        apiKey: 'sk-test',
        client: client,
      );

      expect(result.images, hasLength(1));
      expect(result.images.single.bytes, equals(outBytes));
    });

    test('Gemini provider sends referenceImages as inlineData parts', () async {
      final refBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]);
      final outBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 5, 6, 7]);
      final client = MockClient((request) async {
        final decoded = jsonDecode(request.body) as Map<String, Object?>;
        final contents = decoded['contents'] as List;
        final parts = (contents.first as Map)['parts'] as List;
        expect(parts, hasLength(2));
        expect((parts[0] as Map)['text'], 'turn into watercolor');
        final inline = (parts[1] as Map)['inlineData'] as Map;
        expect(inline['mimeType'], 'image/jpeg');
        expect(inline['data'], base64Encode(refBytes));
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {
                      'inlineData': {
                        'mimeType': 'image/png',
                        'data': base64Encode(outBytes),
                      },
                    },
                  ],
                },
              },
            ],
          }),
          200,
        );
      });

      final result = await ImageGenerationClient.standard().generate(
        protocol: AiImageGenerationProtocol.googleGemini,
        request: AiImageGenerationRequest(
          prompt: 'turn into watercolor',
          model: 'gemini-2.5-flash-image',
          referenceImages: [
            AiReferenceImage(
              bytes: refBytes,
              mimeType: 'image/jpeg',
              fileName: 'ref.jpg',
            ),
          ],
        ),
        baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
        apiKey: 'gm-key',
        client: client,
      );

      expect(result.images, hasLength(1));
      expect(result.images.single.bytes, equals(outBytes));
    });

    test('OpenAI provider forwards background and quality when specified', () async {
      final outBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3]);
      final client = MockClient((request) async {
        final decoded = jsonDecode(request.body) as Map<String, Object?>;
        expect(decoded['background'], 'transparent');
        expect(decoded['quality'], 'high');
        return http.Response(
          jsonEncode({
            'data': [
              {'b64_json': base64Encode(outBytes)},
            ],
          }),
          200,
        );
      });

      await ImageGenerationClient.standard().generate(
        protocol: AiImageGenerationProtocol.openAiImages,
        request: const AiImageGenerationRequest(
          prompt: 'cute sticker',
          model: 'gpt-image-1',
          background: 'transparent',
          quality: 'high',
        ),
        baseUrl: 'https://api.example.test/v1',
        apiKey: 'sk-test',
        client: client,
      );
    });

    test('default timeouts follow official SDK standards', () {
      expect(
        const OpenAiImageGenerationProvider().timeout,
        const Duration(minutes: 10),
      );
      expect(const GeminiImageGenerationProvider().timeout, isNull);
    });
  });
}
