import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 持久化媒体文件目录（不能重新下载的用户/生成内容）。
/// 与可重建的 [AppCacheDirectories] 分离，位于应用数据目录 `data/media/` 下。
abstract final class AppMediaDirectories {
  static Future<Directory> root() async {
    if (Platform.isWindows) {
      final base =
          Platform.environment['LOCALAPPDATA'] ?? Directory.systemTemp.path;
      return Directory(p.join(base, 'LILYGO', 'LilygoBox', 'data', 'media'));
    }
    final support = await getApplicationSupportDirectory();
    return Directory(p.join(support.path, 'data', 'media'));
  }

  static Future<Directory> images() async =>
      Directory(p.join((await root()).path, 'images'));
}
