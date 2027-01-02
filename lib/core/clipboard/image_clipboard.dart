/*
 * @Description: 提供跨平台图片剪贴板的读取和写入能力。
 */

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:super_clipboard/super_clipboard.dart';

class ImageClipboard {
  const ImageClipboard._();

  static const _windows = MethodChannel('lilygobox/image_clipboard');
  static final StreamController<List<String>> _droppedFilesController =
      StreamController<List<String>>.broadcast();
  static final StreamController<({bool active, double x, double y})>
  _dragHoverController =
      StreamController<({bool active, double x, double y})>.broadcast();
  static bool _dropHandlerRegistered = false;

  static void _ensureDropHandler() {
    if (_dropHandlerRegistered || !_isWindows) return;
    _dropHandlerRegistered = true;
    _windows.setMethodCallHandler((call) async {
      if (call.method == 'filesDropped' && call.arguments is List) {
        final paths = [
          for (final item in call.arguments as List)
            if (item is String && item.isNotEmpty) item,
        ];
        if (paths.isNotEmpty) {
          _droppedFilesController.add(paths);
        }
      } else if (call.method == 'dragHover' && call.arguments is List) {
        final args = call.arguments as List;
        if (args.length >= 3 &&
            args[0] is bool &&
            args[1] is num &&
            args[2] is num) {
          _dragHoverController.add((
            active: args[0] as bool,
            x: (args[1] as num).toDouble(),
            y: (args[2] as num).toDouble(),
          ));
        }
      }
    });
  }

  /// Windows 原生拖放悬停坐标（物理像素）广播流。
  static Stream<({bool active, double x, double y})> get dragHoverStream {
    _ensureDropHandler();
    return _dragHoverController.stream;
  }

  /// Windows 原生拖入的文件路径广播流。
  static Stream<List<String>> get droppedFilesStream {
    _ensureDropHandler();
    return _droppedFilesController.stream;
  }

  static bool get _isWindows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  static Future<T?> _invokeWindows<T>(
    String method, [
    Object? arguments,
  ]) async {
    for (var attempt = 0; ; attempt++) {
      try {
        return await _windows.invokeMethod<T>(method, arguments);
      } on PlatformException catch (error) {
        if (error.code != 'clipboard_busy' || attempt >= 3) rethrow;
        // 系统历史面板可能短暂持有剪贴板锁；异步退让，不阻塞窗口线程。
        await Future<void>.delayed(Duration(milliseconds: 40 * (attempt + 1)));
      }
    }
  }

  static const _imageFormats = <FileFormat>[
    Formats.png,
    Formats.jpeg,
    Formats.gif,
    Formats.webp,
    Formats.bmp,
    Formats.tiff,
  ];

  static FileFormat? _formatForPath(String path) =>
      switch (path.toLowerCase().split('.').last) {
        'png' => Formats.png,
        'jpg' || 'jpeg' || 'jfif' => Formats.jpeg,
        'gif' => Formats.gif,
        'webp' => Formats.webp,
        'bmp' => Formats.bmp,
        'tif' || 'tiff' => Formats.tiff,
        _ => null,
      };

  static String? _mimeTypeForPath(String path) =>
      switch (path.toLowerCase().split('.').last) {
        'png' => 'image/png',
        'jpg' || 'jpeg' || 'jfif' => 'image/jpeg',
        'gif' => 'image/gif',
        'webp' => 'image/webp',
        _ => null,
      };

  static String _fileNameFromPath(String path, {required bool keepExtension}) {
    final normalized = path.replaceAll('\\', '/');
    final slash = normalized.lastIndexOf('/');
    final name = slash >= 0 ? normalized.substring(slash + 1) : normalized;
    if (name.isEmpty) return 'image.png';
    if (keepExtension) return name;
    final dot = name.lastIndexOf('.');
    return dot > 0 ? '${name.substring(0, dot)}.png' : '$name.png';
  }

  static bool isSupportedImagePath(String path) => _formatForPath(path) != null;

  static Future<({String name, Uint8List bytes, String mimeType})>
  readImageAttachment(String pathOrName, Uint8List bytes) =>
      _attachmentFromBytes(pathOrName, bytes);

  static Future<({String name, Uint8List bytes, String mimeType})>
  _attachmentFromBytes(String pathOrName, Uint8List bytes) async {
    final directMime = _mimeTypeForPath(pathOrName);
    if (directMime != null) {
      return (
        name: _fileNameFromPath(pathOrName, keepExtension: true),
        bytes: bytes,
        mimeType: directMime,
      );
    }
    return (
      name: _fileNameFromPath(pathOrName, keepExtension: false),
      bytes: await _toPng(bytes),
      mimeType: 'image/png',
    );
  }

  /// 从本地文件路径列表读取图片，并把非图片文件或目录保留为绝对路径。
  static Future<
    ({
      List<({String name, Uint8List bytes, String mimeType})> images,
      List<String> paths,
    })
  >
  readImagesAndPathsFromFilePaths(Iterable<String> paths) async {
    final images = <({String name, Uint8List bytes, String mimeType})>[];
    final otherPaths = <String>[];
    for (final path in paths) {
      if (path.isEmpty) continue;
      if (_formatForPath(path) != null) {
        final file = File(path);
        if (await file.exists()) {
          images.add(await _attachmentFromBytes(path, await file.readAsBytes()));
          continue;
        }
      }
      otherPaths.add(path);
    }
    return (images: images, paths: otherPaths);
  }

  /// 从本地文件路径列表读取图片；主流格式直接保留原字节与 MIME，避免大图转码卡顿。
  static Future<List<({String name, Uint8List bytes, String mimeType})>>
  readImagesFromFilePaths(Iterable<String> paths) async =>
      (await readImagesAndPathsFromFilePaths(paths)).images;

  /// 读取剪贴板项中的图片与非图片本地文件路径。
  static Future<
    ({
      List<({String name, Uint8List bytes, String mimeType})> images,
      List<String> paths,
    })
  >
  readItems(Iterable<DataReader> items) async {
    final images = <({String name, Uint8List bytes, String mimeType})>[];
    final otherPaths = <String>[];
    for (final item in items) {
      if (item.canProvide(Formats.fileUri)) {
        final uri = await _readUri(item);
        if (uri != null) {
          if (uri.isScheme('file') && await Directory.fromUri(uri).exists()) {
            otherPaths.add(Directory.fromUri(uri).path);
            continue;
          }
          if (_formatForPath(uri.path) != null) {
            if (uri.isScheme('file')) {
              final file = File.fromUri(uri);
              if (await file.exists()) {
                images.add(
                  await _attachmentFromBytes(uri.path, await file.readAsBytes()),
                );
                continue;
              }
            }
            final format = _formatForPath(uri.path)!;
            if (item.canProvide(format)) {
              final bytes = await _readFile(item, format);
              if (bytes != null) {
                images.add(await _attachmentFromBytes(uri.path, bytes));
                continue;
              }
            }
          }
          if (uri.isScheme('file')) {
            otherPaths.add(File.fromUri(uri).path);
            // 资源管理器可能同时附带缩略图位图，非图片文件只插入本地路径。
            continue;
          }
        }
      }
      for (final format in _imageFormats) {
        if (!item.canProvide(format)) continue;
        final bytes = await _readFile(item, format);
        if (bytes != null) {
          final directMime = switch (format) {
            Formats.png => 'image/png',
            Formats.jpeg => 'image/jpeg',
            Formats.gif => 'image/gif',
            Formats.webp => 'image/webp',
            _ => null,
          };
          if (directMime != null) {
            images.add((
              name: 'clipboard.${directMime.split('/').last}',
              bytes: bytes,
              mimeType: directMime,
            ));
          } else {
            images.add((
              name: 'clipboard.png',
              bytes: await _toPng(bytes),
              mimeType: 'image/png',
            ));
          }
          break;
        }
      }
    }
    return (images: images, paths: otherPaths);
  }

  /// 读取剪贴板项中的所有图片；主流格式保留原字节与 MIME，避免粘贴大图重编码卡顿。
  static Future<List<({String name, Uint8List bytes, String mimeType})>>
  readImagesFromItems(Iterable<DataReader> items) async =>
      (await readItems(items)).images;

  /// 支持多选文件复制粘贴：图片作为附件，非图片保留为本地路径，未命中文件时回退单张位图。
  static Future<
    ({
      List<({String name, Uint8List bytes, String mimeType})> images,
      List<String> paths,
    })
  >
  readImagesAndPaths() async {
    final clipboard = SystemClipboard.instance;
    if (clipboard != null) {
      final reader = await clipboard.read();
      final result = await readItems(reader.items);
      if (result.images.isNotEmpty || result.paths.isNotEmpty) return result;
    }
    final single = await readPng();
    if (single == null) {
      return (
        images: const <({String name, Uint8List bytes, String mimeType})>[],
        paths: const <String>[],
      );
    }
    return (
      images: [(name: 'clipboard.png', bytes: single, mimeType: 'image/png')],
      paths: const <String>[],
    );
  }

  /// 支持多选图片文件复制粘贴，未命中文件列表时回退读取单张位图。
  static Future<List<({String name, Uint8List bytes, String mimeType})>>
  readPngs() async => (await readImagesAndPaths()).images;

  static Future<Uint8List?> readPng() async {
    if (_isWindows) {
      final bytes = await _invokeWindows<Uint8List>('readImage');
      if (bytes != null) return _toPng(bytes);
    }
    final clipboard = SystemClipboard.instance;
    if (clipboard == null) throw StateError('Image clipboard unavailable');
    final reader = await clipboard.read();
    // 文件管理器复制的图片通过文件 URI 提供，而不是 PNG 剪贴板格式。
    final fromItems = await readImagesFromItems(reader.items);
    if (fromItems.isNotEmpty) return fromItems.first.bytes;
    for (final format in _imageFormats) {
      if (!reader.canProvide(format)) continue;
      final bytes = await _readFile(reader, format);
      if (bytes != null) return _toPng(bytes);
    }
    return null;
  }

  static Future<Uri?> _readUri(DataReader reader) {
    final result = Completer<Uri?>();
    final progress = reader.getValue(
      Formats.fileUri,
      (value) {
        if (!result.isCompleted) result.complete(value);
      },
      onError: (error) {
        if (!result.isCompleted) result.completeError(error);
      },
    );
    if (progress == null) return Future.value(null);
    return result.future.timeout(const Duration(seconds: 5));
  }

  static Future<Uint8List?> _readFile(
    DataReader reader,
    FileFormat format,
  ) async {
    final result = Completer<Uint8List?>();
    final progress = reader.getFile(
      format,
      (file) async {
        try {
          final bytes = await file.readAll();
          if (!result.isCompleted) result.complete(bytes);
        } catch (error, stack) {
          if (!result.isCompleted) result.completeError(error, stack);
        }
      },
      onError: (error) {
        if (!result.isCompleted) result.completeError(error);
      },
    );
    if (progress == null) return null;
    return result.future.timeout(const Duration(seconds: 10));
  }

  static Future<Uint8List> _toPng(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      try {
        final png = await frame.image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (png == null) throw StateError('PNG encoding failed');
        return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  static Future<void> writeImage(Uint8List bytes) async {
    if (_isWindows) {
      final codec = await ui.instantiateImageCodec(bytes);
      try {
        final frame = await codec.getNextFrame();
        try {
          final png = await frame.image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          final rgba = await frame.image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          if (png == null || rgba == null) {
            throw StateError('Image encoding failed');
          }
          await _invokeWindows<void>('writeImage', {
            'png': png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
            'rgba': rgba.buffer.asUint8List(
              rgba.offsetInBytes,
              rgba.lengthInBytes,
            ),
            'width': frame.image.width,
            'height': frame.image.height,
          });
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
      return;
    }
    final clipboard = SystemClipboard.instance;
    if (clipboard == null) throw StateError('Image clipboard unavailable');
    final png = await _toPng(bytes);
    final item = DataWriterItem()..add(Formats.png(png));
    await clipboard.write([item]);
  }
}
