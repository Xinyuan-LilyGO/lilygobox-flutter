import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../../core/storage/media_directories.dart';
import '../domain/models.dart';

typedef MediaImageStats = ({int count, int bytes});
typedef MediaPruneResult = ({int filesRemoved, int bytesFreed});

/// 基于内容哈希（SHA-256）的本地媒体图片存储。
///
/// 会话记录仅保存裸文件名（`mediaFile`），避免把大体积 base64 写入 SQLite。
class MediaImageStore {
  MediaImageStore({Future<Directory> Function()? directoryProvider})
    : _directoryProvider = directoryProvider ?? AppMediaDirectories.images;

  MediaImageStore.directory(Directory directory)
    : _directoryProvider = (() async => directory);

  static final MediaImageStore instance = MediaImageStore();

  final Future<Directory> Function() _directoryProvider;

  static final RegExp _safeFileName = RegExp(r'^[a-f0-9]{16,64}\.[a-z0-9]{2,5}$');

  static bool isValidFileName(String fileName) =>
      _safeFileName.hasMatch(fileName);

  static String extensionForMime(String mimeType) {
    final normalized = mimeType.split(';').first.trim().toLowerCase();
    return switch (normalized) {
      'image/jpeg' || 'image/jpg' => 'jpg',
      'image/webp' => 'webp',
      'image/gif' => 'gif',
      'image/bmp' => 'bmp',
      _ => 'png',
    };
  }

  static String mimeForFileName(String fileName) {
    return switch (p.extension(fileName).toLowerCase()) {
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.webp' => 'image/webp',
      '.gif' => 'image/gif',
      '.bmp' => 'image/bmp',
      _ => 'image/png',
    };
  }

  Future<Directory> directory() => _directoryProvider();

  Future<File> fileFor(String fileName) async {
    if (!isValidFileName(fileName)) {
      throw ArgumentError.value(fileName, 'fileName', 'Invalid media filename');
    }
    final dir = await _directoryProvider();
    return File(p.join(dir.path, fileName));
  }

  /// 保存图片字节并返回携带 `mediaFile` 引用的附件对象（自动按内容哈希去重）。
  Future<AiImageAttachment> saveBytes(
    Uint8List bytes, {
    required String mimeType,
    String? displayName,
  }) async {
    if (bytes.isEmpty) {
      throw ArgumentError.value(bytes.length, 'bytes', 'Image bytes are empty');
    }
    final normalizedMime = mimeType.split(';').first.trim().toLowerCase();
    final ext = extensionForMime(normalizedMime);
    final hash = sha256.convert(bytes).toString().substring(0, 32);
    final fileName = '$hash.$ext';

    final dir = await _directoryProvider();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final target = File(p.join(dir.path, fileName));
    if (!await target.exists()) {
      final temp = File('${target.path}.$pid.tmp');
      await temp.writeAsBytes(bytes, flush: true);
      try {
        await temp.rename(target.path);
      } on FileSystemException {
        if (await target.exists()) {
          if (await temp.exists()) await temp.delete();
        } else {
          rethrow;
        }
      }
    }
    return AiImageAttachment(
      name: (displayName == null || displayName.trim().isEmpty)
          ? fileName
          : displayName.trim(),
      bytes: bytes,
      mimeType: normalizedMime.isEmpty ? mimeForFileName(fileName) : normalizedMime,
      mediaFile: fileName,
    );
  }

  Future<Uint8List?> readBytes(String fileName) async {
    if (!isValidFileName(fileName)) return null;
    final file = await fileFor(fileName);
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  Future<MediaImageStats> stats() async {
    final dir = await _directoryProvider();
    if (!await dir.exists()) return (count: 0, bytes: 0);
    var count = 0;
    var totalBytes = 0;
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (!isValidFileName(name)) continue;
      count++;
      totalBytes += await entity.length();
    }
    return (count: count, bytes: totalBytes);
  }

  /// 清理未被任何活跃/回收站会话引用的孤立媒体文件。
  Future<MediaPruneResult> pruneUnreferenced(
    Set<String> referencedFileNames,
  ) async {
    final dir = await _directoryProvider();
    if (!await dir.exists()) return (filesRemoved: 0, bytesFreed: 0);
    var removed = 0;
    var freed = 0;
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (!isValidFileName(name)) continue;
      if (referencedFileNames.contains(name)) continue;
      try {
        final size = await entity.length();
        await entity.delete();
        removed++;
        freed += size;
      } on FileSystemException {
        // 忽略并发删除或占用中的文件。
      }
    }
    return (filesRemoved: removed, bytesFreed: freed);
  }
}
