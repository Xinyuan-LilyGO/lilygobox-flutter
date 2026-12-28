/*
 * @Description: 为图片提供统一的右键复制、另存为菜单和原图预览入口。
 */

import 'dart:developer' as developer;
import 'dart:io';
import 'dart:typed_data';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../clipboard/image_clipboard.dart';
import '../context_menu/right_click_menu.dart';
import '../files/image_file_service.dart';
import '../l10n/language_provider.dart';
import '../theme/definition.dart';
import 'app_notice.dart';
import 'image_viewer.dart';

class ImageClipboardMenu extends StatefulWidget {
  const ImageClipboardMenu({
    super.key,
    required this.bytes,
    required this.theme,
    required this.child,
    this.resolveFilePath,
  });

  final Uint8List bytes;
  final AppTheme theme;
  final Widget child;

  /// 若图片有本地落盘文件，返回其绝对路径以显示「打开文件位置」菜单项。
  final Future<String?> Function()? resolveFilePath;

  @override
  State<ImageClipboardMenu> createState() => _ImageClipboardMenuState();
}

class _ImageClipboardMenuState extends State<ImageClipboardMenu> {
  final _menu = RightClickMenuController();

  void _viewOriginal() {
    _menu.close();
    showAppImageViewer(
      context: context,
      bytes: widget.bytes,
      theme: widget.theme,
    );
  }

  Future<void> _openFileLocation() async {
    final messenger = ScaffoldMessenger.of(context);
    final zh = context.l10n.localeName.startsWith('zh');
    final failure = zh ? '无法打开文件位置。' : 'Unable to open file location.';
    final resolver = widget.resolveFilePath;
    _menu.close();
    if (resolver == null) return;
    try {
      final rawPath = (await resolver())?.trim() ?? '';
      if (rawPath.isEmpty) {
        if (messenger.mounted) showAppNotice(messenger, failure);
        return;
      }
      final file = File(rawPath);
      if (!await file.exists()) {
        if (messenger.mounted) showAppNotice(messenger, failure);
        return;
      }
      if (Platform.isWindows) {
        final winPath = file.path.replaceAll('/', '\\');
        await Process.run('explorer.exe', ['/select,$winPath']);
      } else if (Platform.isMacOS) {
        await Process.run('open', ['-R', file.path]);
      } else {
        await launchUrl(
          Uri.directory(file.parent.path),
          mode: LaunchMode.externalApplication,
        );
      }
    } catch (error, stack) {
      developer.log(
        'Open image file location failed',
        name: 'ImageFileService',
        error: error,
        stackTrace: stack,
      );
      if (messenger.mounted) showAppNotice(messenger, failure);
    }
  }

  @override
  Widget build(BuildContext context) => RightClickMenuBuilder.buildMenuAnchor(
    context: context,
    controller: _menu,
    theme: widget.theme,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: _viewOriginal,
        child: widget.child,
      ),
    ),
    onSecondaryTap: () {},
    exclusiveSecondaryTap: true,
    menuItems: [
      RightClickMenuItem(
        label: context.l10n.aiViewOriginal,
        icon: Symbols.open_in_full_rounded,
        onTap: _viewOriginal,
      ),
      RightClickMenuItem(
        label: context.l10n.aiCopyImage,
        icon: Symbols.content_copy,
        onTap: () async {
          final messenger = ScaffoldMessenger.of(context);
          final failure = context.l10n.aiCopyImageFailed;
          _menu.close();
          try {
            await ImageClipboard.writeImage(widget.bytes);
          } catch (error, stack) {
            developer.log(
              'Image clipboard write failed',
              name: 'ImageClipboard',
              error: error,
              stackTrace: stack,
            );
            showAppNotice(messenger, failure);
          }
        },
      ),
      RightClickMenuItem(
        label: context.l10n.aiSaveImageAs,
        icon: Symbols.save_alt,
        onTap: () async {
          final messenger = ScaffoldMessenger.of(context);
          final failure = context.l10n.aiSaveImageFailed;
          final label = context.l10n.aiSaveImageAs;
          final bytes = widget.bytes;
          _menu.close();
          try {
            await ImageFileService.saveAs(bytes, label: label);
          } catch (error, stack) {
            developer.log(
              'Image save failed',
              name: 'ImageFileService',
              error: error,
              stackTrace: stack,
            );
            if (messenger.mounted) showAppNotice(messenger, failure);
          }
        },
      ),
      if (widget.resolveFilePath != null)
        RightClickMenuItem(
          label: context.l10n.localeName.startsWith('zh')
              ? '打开文件位置'
              : 'Open file location',
          icon: Symbols.folder_open_rounded,
          onTap: _openFileLocation,
        ),
    ],
  );
}
