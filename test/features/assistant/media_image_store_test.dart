import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/features/assistant/data/conversation_codec.dart';
import 'package:lilygobox/features/assistant/data/media_image_store.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';

void main() {
  group('MediaImageStore', () {
    late Directory tempDir;
    late MediaImageStore store;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('lilygobox_media_test_');
      store = MediaImageStore.directory(tempDir);
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('saves, deduplicates by SHA-256, reads back, and reports stats', () async {
      final pngBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3, 4]);
      final first = await store.saveBytes(
        pngBytes,
        mimeType: 'image/png',
        displayName: 'sample.png',
      );
      final second = await store.saveBytes(pngBytes, mimeType: 'image/png');

      expect(first.isStoredLocally, isTrue);
      expect(first.mediaFile, equals(second.mediaFile));
      expect(first.mediaFile, endsWith('.png'));

      final loaded = await store.readBytes(first.mediaFile!);
      expect(loaded, equals(pngBytes));

      final stats = await store.stats();
      expect(stats.count, 1);
      expect(stats.bytes, pngBytes.length);
    });

    test('rejects invalid / path-traversal media filenames', () async {
      expect(MediaImageStore.isValidFileName('../secret.png'), isFalse);
      expect(MediaImageStore.isValidFileName('a/b.png'), isFalse);
      expect(await store.readBytes('../secret.png'), isNull);
    });

    test('prunes only unreferenced image files', () async {
      final keep = await store.saveBytes(
        Uint8List.fromList([1, 2, 3, 4, 5]),
        mimeType: 'image/png',
      );
      final drop = await store.saveBytes(
        Uint8List.fromList([9, 8, 7, 6, 5]),
        mimeType: 'image/jpeg',
      );

      final result = await store.pruneUnreferenced({keep.mediaFile!});
      expect(result.filesRemoved, 1);
      expect(result.bytesFreed, 5);
      expect(await store.readBytes(keep.mediaFile!), isNotNull);
      expect(await store.readBytes(drop.mediaFile!), isNull);
    });

    test('ConversationCodec serializes local media references without base64', () async {
      final saved = await store.saveBytes(
        Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 42, 43]),
        mimeType: 'image/png',
        displayName: 'gen.png',
      );
      final message = AiMessage(
        id: 'm1',
        role: 'assistant',
        content: 'Here is your image.',
        attachments: [saved],
        createdAt: DateTime.utc(2026, 12, 27, 12, 0),
      );
      final encoded = ConversationCodec.message(message);
      final attachments = encoded['attachments'] as List;
      final first = attachments.single as Map;
      expect(first['mediaFile'], saved.mediaFile);
      expect(first.containsKey('bytes'), isFalse);

      final decoded = ConversationCodec.read(encoded);
      expect(decoded.attachments.single.isStoredLocally, isTrue);
      expect(decoded.attachments.single.mediaFile, saved.mediaFile);
      expect(decoded.attachments.single.bytes, isEmpty);
    });
  });
}
