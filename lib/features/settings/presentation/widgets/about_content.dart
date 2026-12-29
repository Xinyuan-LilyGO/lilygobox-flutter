/*
 * @Description: 展示应用版本、版权等关于信息。
 */

import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../core/app_info/app_update_provider.dart';
import '../../../../core/app_info/app_update_service.dart';
import '../../../../core/app_info/package_info_provider.dart';
import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/widgets/action_button.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/confirmation_dialog.dart';
import '../../../../core/widgets/menu_item_surface.dart';
import '../../../../core/window/provider.dart';
import '../../../../generated/l10n/app_localizations.dart';
import 'content_layout.dart';

class AboutContent extends StatefulWidget {
  const AboutContent({super.key, required this.theme});

  final AppTheme theme;

  @override
  State<AboutContent> createState() => _AboutContentState();
}

class _AboutContentState extends State<AboutContent> {
  @override
  Widget build(BuildContext context) {
    final packageInfoProvider = context.watch<PackageInfoProvider>();
    final updates = context.watch<AppUpdateProvider>();
    final version = appReleaseVersion(packageInfoProvider.version)
        .replaceFirst(RegExp(r'^[vV]'), '');

    final copyrightYear = DateTime.now().year;
    final theme = widget.theme;

    return SettingsContentLayout(
      theme: theme,
      title: context.l10n.about,
      description: context.l10n.aboutSettingsDescription,
      children: [
        SettingsSection(
          theme: theme,
          title: context.l10n.version,
          description: version,
          trailing: _UpdateStatusButton(
            theme: theme,
            checking: updates.checking,
            available: updates.update != null,
            downloading: updates.downloading,
            downloadProgress: updates.downloadProgress,
            downloadPercent: updates.downloadPercent,
            readyToInstall: updates.readyToInstall,
            failed: updates.failure != null,
            onPressed: () {
              // 与标题栏下载按钮保持一致：优先展示后台检查/下载结果，
              // 没有缓存结果时由公共提示框显示检查状态并完成检查。
              showDialog<void>(
                context: context,
                builder: (dialogContext) => AppUpdateDialog(
                  theme: theme,
                  currentVersion: version,
                  initialUpdate: updates.update,
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        SettingsSection(
          theme: theme,
          title: context.l10n.copyright,
          description:
              '${packageInfoProvider.appName} $copyrightYear LILYGO Corporation',
        ),
      ],
    );
  }
}

class AppUpdateDialog extends StatefulWidget {
  const AppUpdateDialog({
    super.key,
    required this.theme,
    required this.currentVersion,
    this.initialUpdate,
    this.initialFailure,
  });

  final AppTheme theme;
  final String currentVersion;
  final AppUpdate? initialUpdate;
  final AppUpdateFailureKind? initialFailure;

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> {
  AppUpdate? _localUpdate;
  AppUpdateFailureKind? _localFailure;
  File? _localInstaller;
  bool _localChecking = true;
  bool _localDownloading = false;
  http.Client? _localDownloadClient;
  bool _localDownloadCancelled = false;
  bool _installing = false;
  int _localDownloadedBytes = 0;

  AppUpdateProvider? get _provider =>
      mounted ? context.read<AppUpdateProvider?>() : null;

  @override
  void dispose() {
    // 仅在无全局 AppUpdateProvider 的独立模式下关闭本地下载客户端；
    // 正常应用内下载由 AppUpdateProvider 托管，关闭弹窗后在后台继续运行。
    _localDownloadClient?.close();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _localUpdate = widget.initialUpdate;
    _localFailure = widget.initialUpdate == null ? null : widget.initialFailure;
    _localChecking = widget.initialUpdate == null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = _provider;
      if (provider != null) {
        if (!provider.checking &&
            !provider.downloading &&
            provider.update == null) {
          provider.check();
        } else if (provider.update != null &&
            !provider.downloading &&
            provider.installer == null) {
          provider.syncCachedInstaller();
        }
        return;
      }
      if (_localChecking) {
        _checkLocal();
      } else if (widget.initialUpdate case final update?) {
        _loadCachedInstallerLocal(update);
      }
    });
  }

  Future<void> _loadCachedInstallerLocal(AppUpdate update) async {
    final installer = await const AppUpdateService().findCachedInstaller(
      update,
    );
    if (mounted && _localUpdate?.version == update.version) {
      setState(() => _localInstaller = installer);
    }
  }

  Future<void> _checkLocal() async {
    if (!mounted) return;
    setState(() {
      _localChecking = true;
      _localFailure = null;
      _localUpdate = null;
    });
    try {
      const service = AppUpdateService();
      final update = await service.check(currentVersion: widget.currentVersion);
      final cachedInstaller = update == null
          ? null
          : await service.findCachedInstaller(update);
      if (!mounted) return;
      setState(() {
        _localUpdate = update;
        _localInstaller = cachedInstaller;
        _localChecking = false;
      });
    } on AppUpdateException catch (error) {
      if (!mounted) return;
      setState(() {
        _localFailure = error.kind;
        _localChecking = false;
      });
    } catch (error, stackTrace) {
      debugPrint('App update check failed unexpectedly: $error\n$stackTrace');
      if (!mounted) return;
      setState(() {
        _localFailure = AppUpdateFailureKind.unknown;
        _localChecking = false;
      });
    }
  }

  Future<void> _download() async {
    final provider = _provider;
    if (provider != null) {
      await provider.startDownload(target: provider.update ?? widget.initialUpdate);
      return;
    }
    final update = _localUpdate;
    if (update == null || _localDownloading) return;
    setState(() {
      _localDownloading = true;
      _localDownloadedBytes = 0;
      _localFailure = null;
    });
    final client = http.Client();
    _localDownloadCancelled = false;
    _localDownloadClient = client;
    try {
      final installer = await AppUpdateService(client: client)
          .downloadInstaller(
            update,
            isCancelled: () => _localDownloadCancelled || !mounted,
            onProgress: (received, _) {
              if (mounted && !_localDownloadCancelled) {
                setState(() => _localDownloadedBytes = received);
              }
            },
          );
      if (mounted && !_localDownloadCancelled) {
        setState(() => _localInstaller = installer);
      }
    } on AppUpdateException catch (error) {
      if (mounted && !_localDownloadCancelled) {
        setState(() => _localFailure = error.kind);
      }
    } catch (_) {
      if (mounted && !_localDownloadCancelled) {
        setState(() => _localFailure = AppUpdateFailureKind.download);
      }
    } finally {
      client.close();
      if (identical(_localDownloadClient, client)) _localDownloadClient = null;
      if (mounted && !_localDownloadCancelled) {
        setState(() => _localDownloading = false);
      }
    }
  }

  Future<void> _install(File? installer) async {
    if (installer == null || _installing) return;
    final windowProvider = context.read<WindowProvider>();
    final languageCode = Localizations.localeOf(context).languageCode;
    final provider = _provider;
    setState(() => _installing = true);
    Future<void> Function()? cancelLaunch;
    try {
      final closing = await windowProvider.exit(
        beforeNativeClose: () async {
          if (!mounted) {
            throw const AppUpdateException(
              AppUpdateFailureKind.installerLaunch,
            );
          }
          cancelLaunch = await const AppUpdateService()
              .launchInstallerAfterExit(installer, languageCode: languageCode);
          if (!mounted) {
            throw const AppUpdateException(
              AppUpdateFailureKind.installerLaunch,
            );
          }
        },
      );
      if (!closing) {
        throw const AppUpdateException(AppUpdateFailureKind.installerLaunch);
      }
    } catch (error, stackTrace) {
      debugPrint('App update handoff failed: $error\n$stackTrace');
      try {
        await cancelLaunch?.call();
      } on FileSystemException catch (cancelError) {
        debugPrint('Cannot cancel installer handoff: $cancelError');
      }
      final kind = error is AppUpdateException
          ? error.kind
          : AppUpdateFailureKind.installerLaunch;
      if (provider != null) {
        provider.markInstallFailure(kind);
      } else if (mounted) {
        setState(() {
          _localFailure = kind;
          if (_localFailure == AppUpdateFailureKind.download) {
            _localInstaller = null;
          }
        });
      }
    } finally {
      if (mounted) setState(() => _installing = false);
    }
  }

  Future<void> _retry(
    AppUpdate? update,
    AppUpdateFailureKind? failure,
    File? installer,
  ) async {
    final provider = _provider;
    if (failure == AppUpdateFailureKind.installerLaunch && installer != null) {
      if (provider != null) {
        provider.clearFailure();
      } else {
        setState(() => _localFailure = null);
      }
      await _install(installer);
    } else if (update != null) {
      await _download();
    } else if (provider != null) {
      await provider.check();
    } else {
      await _checkLocal();
    }
  }

  void _cancelDownloadAndClose() {
    final provider = _provider;
    if (provider != null) {
      provider.cancelDownload();
    } else {
      _localDownloadCancelled = true;
      _localDownloadClient?.close();
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final provider = context.watch<AppUpdateProvider?>();
    final update = provider != null ? provider.update : _localUpdate;
    final failure = provider != null ? provider.failure : _localFailure;
    final installer = provider != null ? provider.installer : _localInstaller;
    final checking = provider != null ? provider.checking : _localChecking;
    final downloading =
        provider != null ? provider.downloading : _localDownloading;
    final downloadedBytes =
        provider != null ? provider.downloadedBytes : _localDownloadedBytes;

    final content = checking
        ? Row(
            children: [
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(l10n.checkingForUpdates)),
            ],
          )
        : downloading && update != null
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.downloadingAppUpdate),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: update.sizeBytes > 0
                    ? (downloadedBytes / update.sizeBytes).clamp(0, 1)
                    : null,
              ),
              const SizedBox(height: 8),
              Text(
                l10n.appUpdateDownloadProgress(
                  (downloadedBytes / 1024 / 1024).toStringAsFixed(1),
                  (update.sizeBytes / 1024 / 1024).toStringAsFixed(1),
                ),
                textAlign: TextAlign.end,
              ),
            ],
          )
        : failure != null
        ? Text(
            _failureMessage(l10n, failure),
            style: TextStyle(
              fontSize: 13,
              height: 1.5,
              color: widget.theme.textColorSecondary,
            ),
          )
        : update == null
        ? Text(
            l10n.upToDate,
            style: TextStyle(
              fontSize: 13,
              height: 1.5,
              color: widget.theme.textColorSecondary,
            ),
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.appVersion,
                style: TextStyle(
                  fontSize: 13,
                  color: widget.theme.textColorSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Text(widget.currentVersion),
                  const SizedBox(width: 10),
                  const Text('→'),
                  const SizedBox(width: 10),
                  Text(update.version),
                ],
              ),
              if (installer != null) ...[
                const SizedBox(height: 12),
                Text(l10n.appUpdateDownloaded),
              ],
            ],
          );
    return AppDialog(
      theme: widget.theme,
      title: l10n.appUpdateTitle,
      titleFontSize: 18,
      titleFontWeight: FontWeight.w600,
      content: SizedBox(width: 390, child: content),
      actions: [
        AppActionButton(
          theme: widget.theme,
          label: downloading
              ? l10n.cancelDownload
              : checking
              ? l10n.settingsCancel
              : l10n.close,
          settingBackground: true,
          onPressed: _installing
              ? null
              : () {
                  if (downloading) {
                    _cancelDownloadAndClose();
                    return;
                  }
                  Navigator.of(context).pop();
                },
          fontSize: 12,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        ),
        if (downloading && provider != null)
          AppActionButton(
            theme: widget.theme,
            label: l10n.downloadInBackground,
            primary: true,
            settingBackground: true,
            onPressed: () => Navigator.of(context).pop(),
            fontSize: 12,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          ),
        if (failure != null)
          AppActionButton(
            theme: widget.theme,
            label: failure == AppUpdateFailureKind.integrity
                ? l10n.redownloadUpdate
                : l10n.retry,
            primary: true,
            settingBackground: true,
            onPressed: _installing
                ? null
                : () => _retry(update, failure, installer),
            fontSize: 12,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          ),
        if (update != null && failure == null && !checking && !downloading)
          AppActionButton(
            theme: widget.theme,
            label: _installing
                ? l10n.preparingAppUpdate
                : installer == null
                ? l10n.downloadAppUpdate
                : l10n.installAppUpdate,
            primary: true,
            settingBackground: true,
            onPressed: _installing
                ? null
                : installer == null
                ? _download
                : () => _install(installer),
            fontSize: 12,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          ),
      ],
    );
  }

  String _failureMessage(
    AppLocalizations l10n,
    AppUpdateFailureKind failure,
  ) => switch (failure) {
    AppUpdateFailureKind.network => l10n.updateCheckNetworkFailure,
    AppUpdateFailureKind.timeout => l10n.updateCheckTimeout,
    AppUpdateFailureKind.manifestNotFound => l10n.updateCheckManifestMissing(
      switch (appReleaseChannel) {
        AppReleaseChannel.alpha => l10n.updateChannelAlpha,
        AppReleaseChannel.beta => l10n.updateChannelBeta,
        AppReleaseChannel.stable => l10n.updateChannelStable,
      },
    ),
    AppUpdateFailureKind.server => l10n.updateCheckServerFailure,
    AppUpdateFailureKind.http => l10n.updateCheckHttpFailure,
    AppUpdateFailureKind.invalidManifest => l10n.updateCheckInvalidManifest,
    AppUpdateFailureKind.installerNotFound => l10n.appUpdateInstallerNotFound,
    AppUpdateFailureKind.download => l10n.appUpdateDownloadFailure,
    AppUpdateFailureKind.integrity => l10n.appUpdateIntegrityFailure,
    AppUpdateFailureKind.installerLaunch =>
      l10n.appUpdateInstallerLaunchFailure,
    AppUpdateFailureKind.unknown => l10n.updateCheckUnknownFailure,
  };
}

class _UpdateStatusButton extends StatelessWidget {
  const _UpdateStatusButton({
    required this.theme,
    required this.checking,
    required this.available,
    required this.downloading,
    required this.downloadProgress,
    required this.downloadPercent,
    required this.readyToInstall,
    required this.failed,
    required this.onPressed,
  });

  final AppTheme theme;
  final bool checking;
  final bool available;
  final bool downloading;
  final double? downloadProgress;
  final int? downloadPercent;
  final bool readyToInstall;
  final bool failed;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tooltip = checking
        ? l10n.checkingForUpdates
        : downloading
        ? (downloadPercent != null
              ? l10n.appUpdateDownloadingPercent(downloadPercent!)
              : l10n.downloadingAppUpdate)
        : readyToInstall
        ? l10n.appUpdateReadyToInstall
        : available
        ? l10n.appUpdateTitle
        : l10n.checkForAppUpdates;
    final badgeText = downloading
        ? (downloadPercent != null
              ? '$downloadPercent%'
              : l10n.downloadingAppUpdate)
        : readyToInstall
        ? l10n.installAppUpdate
        : available
        ? l10n.otaNewVersion
        : l10n.checkForUpdates;
    return Semantics(
      button: true,
      label: l10n.appUpdateTitle,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppTooltip(
            message: tooltip,
            child: SizedBox(
              width: 28,
              height: 28,
              child: MenuItemSurface(
                theme: theme,
                onPressed: checking ? null : onPressed,
                borderRadius: BorderRadius.circular(14),
                backgroundColor: available
                    ? const Color(0xFF4B9AF5)
                    : Color.alphaBlend(
                        theme.secondary.withValues(alpha: .6),
                        theme.primary,
                      ),
                foregroundColor: available
                    ? Colors.white
                    : theme.textColorSecondary,
                hoverColor: available
                    ? const Color(0xFF367FCF)
                    : theme.secondaryTextHoverColor,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Center(
                      child: checking
                          ? SizedBox(
                              width: 13,
                              height: 13,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  available
                                      ? Colors.white
                                      : theme.textColorSecondary,
                                ),
                              ),
                            )
                          : Icon(
                              readyToInstall
                                  ? Symbols.download_done_rounded
                                  : available
                                  ? Symbols.download
                                  : Symbols.refresh,
                              size: downloading ? 14 : 18,
                            ),
                    ),
                    if (downloading)
                      IgnorePointer(
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: CircularProgressIndicator(
                            value: downloadProgress,
                            strokeWidth: 2,
                            strokeCap: StrokeCap.round,
                            backgroundColor: Colors.white.withValues(
                              alpha: .28,
                            ),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              Colors.white,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: available
                  ? theme.adaptiveSurface(
                      dark: const Color(0xFF1F3147),
                      light: const Color(0xFFE8F1FF),
                      paper: const Color(0xFFE3EBF5),
                    )
                  : theme.control,
              borderRadius: AppCornerRadius.full,
            ),
            child: Text(
              badgeText,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: available
                    ? theme.adaptiveSurface(
                        dark: const Color(0xFF7CB8FF),
                        light: const Color(0xFF2878D4),
                        paper: const Color(0xFF1F63B5),
                      )
                    : theme.textColorSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
