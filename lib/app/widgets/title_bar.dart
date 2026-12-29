/*
 * @Description: 构建主窗口标题栏，提供标题淡入淡出、侧栏开关及窗口控制。
 */

import 'dart:async';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_info/app_update_provider.dart';
import '../../core/app_info/package_info_provider.dart';
import '../../core/l10n/language_provider.dart';
import '../../core/theme/material_palette.dart';
import '../../core/theme/provider.dart';
import '../../core/widgets/app_tooltip.dart';
import '../../core/widgets/interaction_decoration.dart';
import '../../core/widgets/title_bar_icon_button.dart';
import '../../core/widgets/workspace_toggle.dart';
import '../../core/window/desktop_window.dart';
import '../../core/window/provider.dart';
import '../navigation/provider.dart';
import '../shell/state/provider.dart';
import 'title_bar_control_button.dart';

class AppTitleBar extends StatelessWidget {
  const AppTitleBar({
    super.key,
    this.navigationEnabled = true,
    this.onUpdatePressed,
  });

  final bool navigationEnabled;
  final VoidCallback? onUpdatePressed;

  static const double height = 30.0;

  @override
  Widget build(BuildContext context) {
    final windowProvider = context.watch<WindowProvider>();
    final navigationProvider = context.read<AppNavigationProvider>();
    final themeProvider = context.watch<ThemeProvider>();
    final packageInfoProvider = context.watch<PackageInfoProvider>();
    final theme = themeProvider.themeData;
    final isFocused = windowProvider.isFocused;
    final appName = packageInfoProvider.appName == 'Unknown'
        ? 'LilygoBox'
        : packageInfoProvider.appName;
    final isSidebarVisible = context.select<AppShellProvider, bool>(
      (provider) => provider.isSidebarVisible,
    );
    final showSidebarToggle = context.select<AppNavigationProvider, bool>(
      (provider) =>
          provider.currentPage == AppPage.home ||
          provider.currentPage == AppPage.addDevice,
    );
    final isSettingsPage = context.select<AppNavigationProvider, bool>(
      (provider) => provider.currentPage == AppPage.settings,
    );
    final workspace = context.watch<WorkspaceToggle?>()?.value;
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final fadeDuration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);

    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    // 底边对齐完整物理像素，避免非整数缩放下悬停背景露出浅色细线。
    final alignedHeight = (height * pixelRatio).ceilToDouble() / pixelRatio;
    final sidebarHover = theme.buttonColorsForSurface(theme.sidebar).hover;
    return Container(
      height: alignedHeight,
      color: theme.sidebar,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                DragToMoveArea(
                  child: Container(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.only(left: 12),
                    child: AnimatedOpacity(
                      opacity: showSidebarToggle ? 0 : 1,
                      duration: fadeDuration,
                      curve: Curves.easeInOut,
                      child: InteractionDecoration.color(
                        palette: theme,
                        color: isFocused
                            ? theme.appTitleTextColor
                            : theme.inactiveTextColor,
                        builder: (context, color) => Text(
                          appName,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                            color: color,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // 固定两者的位置，切换时只改变透明度，避免标题横向跳动。
                Positioned(
                  left: 10,
                  top: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    ignoring: !showSidebarToggle,
                    child: ExcludeFocus(
                      excluding: !showSidebarToggle,
                      child: ExcludeSemantics(
                        excluding: !showSidebarToggle,
                        child: AnimatedOpacity(
                          opacity: showSidebarToggle ? 1 : 0,
                          duration: fadeDuration,
                          curve: Curves.easeInOut,
                          child: Center(
                            child: AppTooltip(
                              message: isSidebarVisible
                                  ? context.l10n.hideSidebar
                                  : context.l10n.showSidebar,
                              child: TitleBarIconButton(
                                key: const ValueKey('toggle-sidebar'),
                                icon: Symbols.dock_to_right,
                                size: 22,
                                isActive: isSidebarVisible,
                                onPressed: navigationEnabled
                                    ? context
                                          .read<AppShellProvider>()
                                          .toggleSidebar
                                    : null,
                                isFocused: isFocused,
                                theme: theme,
                                backgroundColor: theme.sidebar,
                                hoverColor: sidebarHover,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (context.watch<AppUpdateProvider>()
                    case final updates when updates.update != null)
                  AppTooltip(
                    message: updates.downloading
                        ? (updates.downloadPercent != null
                              ? context.l10n.appUpdateDownloadingPercent(
                                  updates.downloadPercent!,
                                )
                              : context.l10n.downloadingAppUpdate)
                        : updates.readyToInstall
                        ? context.l10n.appUpdateReadyToInstall
                        : updates.failure != null
                        ? context.l10n.appUpdateDownloadFailedTooltip
                        : context.l10n.appUpdateTitle,
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: Center(
                        child: TitleBarIconButton(
                          key: const ValueKey('titlebar-update'),
                          icon: updates.readyToInstall
                              ? Symbols.download_done_rounded
                              : Symbols.download_rounded,
                          size: 18,
                          iconSize: updates.downloading ? 10 : 12,
                          onPressed: navigationEnabled ? onUpdatePressed : null,
                          isFocused: isFocused,
                          theme: theme,
                          backgroundColor: const Color(0xFF4B9AF5),
                          hoverColor: const Color(0xFF367FCF),
                          iconColor: Colors.white,
                          progress: updates.downloading
                              ? updates.downloadProgress
                              : null,
                          progressIndeterminate:
                              updates.downloading &&
                              updates.downloadProgress == null,
                          progressStrokeWidth: 1.6,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: 6),
                AppTooltip(
                  message: context.l10n.settings,
                  child: TitleBarIconButton(
                    key: const ValueKey('titlebar-settings'),
                    icon: Symbols.settings,
                    size: 22,
                    isActive: isSettingsPage,
                    onPressed: navigationEnabled
                        ? () => navigationProvider.setPage(AppPage.settings)
                        : null,
                    isFocused: isFocused,
                    theme: theme,
                    backgroundColor: theme.sidebar,
                    hoverColor: sidebarHover,
                  ),
                ),
                ClipRect(
                  child: AnimatedAlign(
                    alignment: Alignment.centerRight,
                    widthFactor: workspace == null ? 0 : 1,
                    heightFactor: 1,
                    duration: fadeDuration,
                    curve: Curves.easeInOut,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: IgnorePointer(
                        ignoring: workspace == null,
                        child: ExcludeFocus(
                          excluding: workspace == null,
                          child: ExcludeSemantics(
                            excluding: workspace == null,
                            child: AnimatedOpacity(
                              opacity: workspace == null ? 0 : 1,
                              duration: fadeDuration,
                              curve: Curves.easeInOut,
                              child: AppTooltip(
                                message: workspace?.open == true
                                    ? (zh ? '收起工作区' : 'Close workspace')
                                    : (zh ? '展开工作区' : 'Open workspace'),
                                child: TitleBarIconButton(
                                  key: const ValueKey('titlebar-workspace'),
                                  icon: Symbols.dock_to_left,
                                  size: 22,
                                  isActive: workspace?.open == true,
                                  onPressed: navigationEnabled
                                      ? workspace?.toggle
                                      : null,
                                  isFocused: isFocused,
                                  theme: theme,
                                  backgroundColor: theme.sidebar,
                                  hoverColor: sidebarHover,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 5.0),
          const AppTitleBarControls(),
        ],
      ),
    );
  }
}

class AppTitleBarControls extends StatelessWidget {
  const AppTitleBarControls({super.key});

  @override
  Widget build(BuildContext context) {
    final windowProvider = context.watch<WindowProvider>();
    final themeProvider = context.watch<ThemeProvider>();
    final theme = themeProvider.themeData;
    final colors = theme.materialColors;
    final isFocused = windowProvider.isFocused;
    final isMaximized = windowProvider.isMaximized;
    final iconColor = isFocused ? theme.iconColor : theme.inactiveIconColor;

    return Row(
      // 窗口按钮随标题栏填满高度，不在底部留下未覆盖的像素。
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTooltip(
          message: context.l10n.minimizeWindow,
          child: AppTitleBarControlsButtonTemplate(
            theme: theme,
            icon: Symbols.remove_rounded,
            onPressed: () => unawaited(windowProvider.minimize()),
            iconColor: iconColor,
          ),
        ),
        AppTooltip(
          message: isMaximized
              ? context.l10n.restoreWindow
              : context.l10n.maximizeWindow,
          child: AppTitleBarControlsButtonTemplate(
            theme: theme,
            icon: isMaximized
                ? Symbols.filter_none
                : Symbols.crop_square_rounded,
            onPressed: () => unawaited(windowProvider.handleMaximizeRestore()),
            iconSize: isMaximized ? 13.5 : 14,
            iconWeight: 510.0,
            rotateAngle: isMaximized ? 180 : 0,
            iconColor: iconColor,
          ),
        ),
        AppTooltip(
          message: context.l10n.closeWindow,
          child: AppTitleBarControlsButtonTemplate(
            theme: theme,
            icon: Symbols.close_rounded,
            onPressed: () => unawaited(windowProvider.close()),
            hoverColor: colors.error,
            hoverIconColor: colors.onError,
            iconColor: iconColor,
          ),
        ),
      ],
    );
  }
}
