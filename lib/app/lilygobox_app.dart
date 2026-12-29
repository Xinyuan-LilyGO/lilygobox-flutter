/*
 * @Description: 配置应用根组件、本地化资源和主窗口内容。
 */

import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/app_info/app_update_provider.dart';
import '../core/app_info/app_update_service.dart';
import '../core/app_info/package_info_provider.dart';
import '../core/l10n/delegates.dart';
import '../core/l10n/language_provider.dart';
import '../core/theme/app_corner_radius.dart';
import '../core/theme/material_palette.dart';
import '../core/theme/provider.dart';
import '../core/widgets/app_scroll_behavior.dart';
import '../core/widgets/app_tooltip.dart';
import '../core/widgets/workspace_toggle.dart';
import '../core/window/provider.dart';
import '../features/settings/presentation/widgets/about_content.dart';
import '../generated/l10n/app_localizations.dart';
import 'bootstrap/startup.dart';
import 'bootstrap/startup_presentation.dart';
import 'keyboard_shortcuts.dart';
import 'navigation/dialog_observer.dart';
import 'widgets/chat_notification_sync.dart';
import 'widgets/preferences_notice.dart';
import 'widgets/title_bar.dart';
import 'widgets/tray_sync.dart';
import 'widgets/window_frame.dart';
import 'widgets/window_page_stack.dart';
import 'widgets/window_resize_overlay.dart';

class LilygoBoxApp extends StatefulWidget {
  const LilygoBoxApp({super.key});

  @override
  State<LilygoBoxApp> createState() => _LilygoBoxAppState();
}

class _LilygoBoxAppState extends State<LilygoBoxApp> {
  final _dialogs = AppDialogObserver();
  final _navigatorKey = GlobalKey<NavigatorState>();
  // 仅在目标基础主题或强调色变化时重建 ThemeData，不在渐变帧内重建控件默认主题。
  (ThemeType, ThemeAccent, Color?)? _cachedMaterialKey;
  ThemeData? _cachedMaterialTheme;

  ThemeData _materialThemeFor(
    ThemeType type,
    ThemeAccent accent,
    Color? customAccent,
  ) {
    final key = (type, accent, customAccent);
    if (_cachedMaterialKey == key && _cachedMaterialTheme != null) {
      return _cachedMaterialTheme!;
    }
    final palette = MaterialPalette.create(
      type,
      accent: accent,
      customAccent: customAccent,
    );
    final colors = palette.materialColors;
    final inkBase = switch (type) {
      ThemeType.dark => Colors.white,
      ThemeType.paper => const Color(0xFF5C4D35),
      ThemeType.light => const Color(0xFF18181B),
    };
    final data = ThemeData(
      useMaterial3: true,
      highlightColor: inkBase.withValues(
        alpha: type == ThemeType.dark ? 0.12 : 0.10,
      ),
      splashColor: inkBase.withValues(
        alpha: type == ThemeType.dark ? 0.12 : 0.10,
      ),
      hoverColor: inkBase.withValues(
        alpha: type == ThemeType.dark ? 0.08 : 0.06,
      ),
      focusColor: inkBase.withValues(
        alpha: type == ThemeType.dark ? 0.12 : 0.10,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        borderRadius: AppCornerRadius.linearProgress,
      ),
      scrollbarTheme: const ScrollbarThemeData(
        crossAxisMargin: AppScrollBehavior.scrollbarEdgeInset,
        mainAxisMargin: AppScrollBehavior.scrollbarEdgeInset,
      ),
      colorScheme: colors,
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: palette.noticeBackgroundColor.withValues(alpha: .88),
          borderRadius: appTooltipRadius(defaultTargetPlatform),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: palette.noticeBackgroundColor.withValues(alpha: .88),
        contentTextStyle: TextStyle(color: colors.onInverseSurface),
      ),
    );
    _cachedMaterialKey = key;
    _cachedMaterialTheme = data;
    return data;
  }

  @override
  void dispose() {
    _dialogs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(context.read<PackageInfoProvider>().initializePackageInfo());
    });

    // 根组件只监听目标主题与强调色；中间配色帧由实际需要变色的组件监听。
    final themeType = context.select<ThemeProvider, ThemeType>(
      (provider) => provider.currentTheme,
    );
    final accent = context.select<ThemeProvider, ThemeAccent>(
      (provider) => provider.accent,
    );
    final customAccent = context.select<ThemeProvider, Color?>(
      (provider) => provider.customAccent,
    );
    final fontFamily = context.select<ThemeProvider, String?>(
      (provider) => provider.fontFamily,
    );
    return ChangeNotifierProvider(
      create: (_) => WorkspaceToggle(),
      child: _window(fontFamily, themeType, accent, customAccent),
    );
  }

  Widget _window(
    String? fontFamily,
    ThemeType themeType,
    ThemeAccent accent,
    Color? customAccent,
  ) {
    final materialTheme = _materialThemeFor(themeType, accent, customAccent);
    final startup = StartupPresentation.of(context);
    return Consumer2<WindowProvider, LanguageProvider>(
      builder: (context, windowProvider, languageProvider, child) {
        return MaterialApp(
          navigatorKey: _navigatorKey,
          shortcuts: appKeyboardShortcuts,
          scrollBehavior: const AppScrollBehavior(),
          theme: fontFamily == null
              ? materialTheme
              : materialTheme.copyWith(
                  textTheme: materialTheme.textTheme.apply(
                    fontFamily: fontFamily,
                  ),
                  primaryTextTheme: materialTheme.primaryTextTheme.apply(
                    fontFamily: fontFamily,
                  ),
                ),
          // 内置控件与自定义配色采用相同的时间和曲线。
          themeAnimationDuration: ThemeProvider.transitionDuration,
          themeAnimationCurve: Curves.easeInOut,
          debugShowCheckedModeBanner: false,
          locale: languageProvider.locale,
          localizationsDelegates: appLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          navigatorObservers: [_dialogs],
          // 标题栏位于 Navigator 上方，弹窗只覆盖下方内容区。
          builder: (context, navigator) => TraySync(
            child: ChatNotificationSync(
              child: Scaffold(
              backgroundColor: Colors.transparent,
              body: Column(
                children: [
                  Expanded(
                    child: Consumer<ThemeProvider>(
                      // 渐变只更新窗口底色，内部导航树保留为稳定 child。
                      builder: (context, theme, child) => AppWindowFrame(
                        theme: theme.themeData,
                        isMaximized: windowProvider.isMaximized,
                        child: child!,
                      ),
                      child: Overlay.wrap(
                        // 独立 Overlay 为标题栏悬停提示提供显示空间。
                        child: Stack(
                          children: [
                            // 路由遮罩不能将仍可见的标题栏
                            // 悬停提示锚点从无障碍树中移除。
                            Column(
                              children: [
                                Semantics(
                                  container: true,
                                  explicitChildNodes: true,
                                  child: ValueListenableBuilder<bool>(
                                    valueListenable: _dialogs.hasDialog,
                                    builder: (context, blocked, _) =>
                                        AppTitleBar(
                                          navigationEnabled:
                                              !blocked &&
                                              !(startup?.visible ?? false),
                                          onUpdatePressed: () {
                                            final navigatorContext =
                                                _navigatorKey
                                                    .currentState
                                                    ?.overlay
                                                    ?.context;
                                            if (navigatorContext == null) {
                                              return;
                                            }

                                            final updates = context
                                                .read<AppUpdateProvider>();
                                            final currentVersion =
                                                appReleaseVersion(
                                                  context
                                                      .read<
                                                        PackageInfoProvider
                                                      >()
                                                      .version,
                                                );
                                            showDialog<void>(
                                              context: navigatorContext,
                                              builder: (dialogContext) =>
                                                  AppUpdateDialog(
                                                    theme: context
                                                        .read<ThemeProvider>()
                                                        .themeData,
                                                    currentVersion:
                                                        currentVersion,
                                                    initialUpdate:
                                                        updates.update,
                                                  ),
                                            );
                                          },
                                        ),
                                  ),
                                ),
                                Expanded(
                                  child: Semantics(
                                    container: true,
                                    explicitChildNodes: true,
                                    child: ClipRect(
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          IgnorePointer(
                                            ignoring: startup?.visible ?? false,
                                            child: ExcludeFocus(
                                              excluding:
                                                  startup?.visible ?? false,
                                              child: ExcludeSemantics(
                                                excluding:
                                                    startup?.visible ?? false,
                                                child: ScaffoldMessenger(
                                                  child: Scaffold(
                                                    backgroundColor:
                                                        Colors.transparent,
                                                    // 将通知绘制在 Navigator 及其对话框遮罩上方。
                                                    body: navigator!,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                          if (startup?.visible ?? false)
                                            FadeTransition(
                                              opacity: startup!.opacity,
                                              child: Consumer<ThemeProvider>(
                                                builder: (context, theme, _) =>
                                                    StartupScreen(
                                                      themeType:
                                                          theme.currentTheme,
                                                      framed: false,
                                                    ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const WindowResizeOverlay(),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const PreferencesNotice(),
                ],
              ),
            ),
          ),
          ),
          home: const Column(children: [WindowPageStack()]),
        );
      },
    );
  }
}
