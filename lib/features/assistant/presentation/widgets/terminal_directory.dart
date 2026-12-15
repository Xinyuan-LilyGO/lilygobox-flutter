import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/context_menu/right_click_menu.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/theme/provider.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/menu_item_surface.dart';

class TerminalDirectory extends StatefulWidget {
  const TerminalDirectory({
    super.key,
    required this.directory,
    required this.theme,
  });
  final String directory;
  final AppTheme theme;

  @override
  State<TerminalDirectory> createState() => _TerminalDirectoryState();
}

class _TerminalDirectoryState extends State<TerminalDirectory> {
  final _menu = RightClickMenuController();

  @override
  void dispose() {
    _menu.close();
    super.dispose();
  }

  void _feedback(String message) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copy(String value, bool zh) async {
    try {
      await Clipboard.setData(ClipboardData(text: value));
      _feedback(zh ? '已复制' : 'Copied');
    } on PlatformException {
      _feedback(zh ? '复制失败' : 'Could not copy');
    }
  }

  Future<void> _open(bool zh, {bool terminal = false}) async {
    final dir = widget.directory;
    try {
      if (!path.isAbsolute(dir) || !await Directory(dir).exists()) {
        _feedback(zh ? '工作目录不存在或无法访问' : 'Working directory unavailable');
        return;
      }
      if (!terminal) {
        if (!await launchUrl(
          Uri.directory(dir),
          mode: LaunchMode.externalApplication,
        )) {
          _feedback(zh ? '无法打开工作目录' : 'Cannot open working directory');
        }
        return;
      }
      // Never pass the displayed command to a shell. Use the directory as data only.
      if (Platform.isWindows) {
        final root = Platform.environment['SystemRoot']!;
        final shell = path.join(
          root,
          'System32',
          'WindowsPowerShell',
          'v1.0',
          'powershell.exe',
        );
        // Detached console processes may have no visible window on Windows.
        // Start a fresh window with a fixed script; never interpolate the path.
        final result = await Process.run(
          shell,
          [
            '-NoLogo',
            '-NoProfile',
            '-NonInteractive',
            '-Command',
            r"$ErrorActionPreference = 'Stop'; Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -WorkingDirectory $env:LILY_TERMINAL_DIR -ArgumentList '-NoLogo','-NoProfile' -WindowStyle Normal",
          ],
          environment: {'LILY_TERMINAL_DIR': dir},
        );
        if (result.exitCode != 0) throw StateError('Terminal launch failed');
      } else if (Platform.isMacOS) {
        await Process.start('/usr/bin/open', [
          '-a',
          'Terminal',
          dir,
        ], mode: ProcessStartMode.detached);
      } else if (Platform.isLinux) {
        await Process.start(
          '/usr/bin/x-terminal-emulator',
          [],
          workingDirectory: dir,
          mode: ProcessStartMode.detached,
        );
      } else {
        throw UnsupportedError('Desktop only');
      }
    } catch (_) {
      _feedback(
        terminal
            ? (zh ? '无法打开系统终端' : 'Cannot open system terminal')
            : (zh ? '无法打开工作目录' : 'Cannot open working directory'),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final dir = widget.directory;
    final name =
        dir.split(RegExp(r'[/\\]')).where((s) => s.isNotEmpty).lastOrNull ??
        dir;
    final theme = widget.theme;
    RightClickMenuItem item(
      String title,
      IconData icon,
      VoidCallback action, {
      bool divider = false,
    }) => RightClickMenuItem(
      label: title,
      icon: icon,
      showDivider: divider,
      onTap: () {
        _menu.close();
        action();
      },
    );
    return RightClickMenuBuilder.buildMenuAnchor(
      context: context,
      controller: _menu,
      theme: theme,
      fitWidthToItems: true,
      exclusiveSecondaryTap: true,
      onSecondaryTap: () => Tooltip.dismissAllToolTips(),
      menuItems: [
        item(
          zh ? '打开工作目录' : 'Open working directory',
          Symbols.folder_open_rounded,
          () => _open(zh),
        ),
        item(
          zh ? '复制完整路径' : 'Copy full path',
          Symbols.content_copy_rounded,
          () => _copy(dir, zh),
          divider: true,
        ),
        item(
          zh ? '在系统终端中打开' : 'Open in system terminal',
          Symbols.terminal_rounded,
          () => _open(zh, terminal: true),
        ),
      ],
      child: AppTooltip(
        message:
            '$dir\n${zh ? '左键打开目录，右键查看更多操作' : 'Click to open, right-click for more actions'}',
        child: MenuItemSurface(
          key: const ValueKey('terminal-directory'),
          theme: theme,
          surfaceColor: theme.primary,
          backgroundColor: Colors.transparent,
          hoverColor: theme.interactionHoverColor(theme.primary),
          foregroundColor: theme.textColorSecondary,
          borderRadius: AppCornerRadius.full,
          onPressed: () => _open(zh),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 24),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Symbols.folder_rounded, size: 14),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
