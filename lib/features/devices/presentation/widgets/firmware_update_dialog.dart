import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/widgets/action_button.dart';
import '../../../../core/widgets/confirmation_dialog.dart';
import '../../../../generated/l10n/app_localizations.dart';
import '../../data/firmware_update_service.dart';
import '../../state/firmware_update_controller.dart';
import '../../state/lan_connection.dart';
import '../../state/lan_connection_manager.dart';

/// 在同一个提示框中完成手动检测、更新说明和后续更新流程。
class FirmwareUpdateFlowDialog extends StatefulWidget {
  const FirmwareUpdateFlowDialog({
    super.key,
    this.connection,
    this.manager,
    this.deviceId,
    required this.theme,
    required this.checkForUpdate,
  });

  final LanConnection? connection;
  final LanConnectionManager? manager;
  final String? deviceId;
  final AppTheme theme;
  final bool checkForUpdate;

  @override
  State<FirmwareUpdateFlowDialog> createState() =>
      _FirmwareUpdateFlowDialogState();
}

class _FirmwareUpdateFlowDialogState extends State<FirmwareUpdateFlowDialog> {
  FirmwareUpdateController? _controller;
  FirmwareUpdateController? _cancelledController;
  Future<void>? _pendingCancel;
  bool _releaseHostedOnClose = false;
  late final LanConnection? _connection;
  late final String? _deviceId;
  bool _checking = true;
  bool _waitingForBackgroundCheck = false;
  FirmwareUpdateMessage? _error;
  Timer? _timeout;

  bool _sameDevice(LanConnection connection) =>
      connection.connected && connection.device?.id == _deviceId;

  bool get _canRetry {
    final connection = _connection;
    return connection != null && _sameDevice(connection);
  }

  @override
  void initState() {
    super.initState();
    final manager = widget.manager;
    final deviceId = widget.deviceId;
    final connection = _connection = manager == null
        ? widget.connection
        : deviceId == null
        ? manager.activeConnection
        : manager.connectionFor(deviceId);
    _deviceId = deviceId ?? connection?.device?.id;
    if (connection == null || !_sameDevice(connection)) {
      _checking = false;
      _error = (l10n) => l10n.otaCheckDisconnected;
      return;
    }
    connection.addListener(_connectionChanged);
    final hosted = connection.activeFirmwareUpdate;
    if (hosted != null &&
        hosted.step != FirmwareUpdateStep.cancelled &&
        hosted.step != FirmwareUpdateStep.completed &&
        hosted.step != FirmwareUpdateStep.restartRequested) {
      _controller = hosted;
      _checking = false;
    } else if (connection.firmwareTaskActive) {
      _controller = FirmwareUpdateController.observe(connection);
      _checking = false;
    } else if (!widget.checkForUpdate && connection.firmwareRelease != null) {
      _setRelease(connection, connection.firmwareRelease!);
      _checking = false;
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_check());
      });
    }
  }

  Future<void> _check() async {
    final connection = _connection;
    if (connection == null || !_sameDevice(connection)) {
      _finishCheck(error: (l10n) => l10n.otaCheckDisconnected);
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    _timeout?.cancel();
    _timeout = Timer(const Duration(seconds: 45), () {
      _finishCheck(error: (l10n) => l10n.otaCheckTimeout);
    });
    // 自动检测尚未结束时复用其结果，避免重复请求清单。
    _waitingForBackgroundCheck = connection.firmwareUpdateChecking;
    if (_waitingForBackgroundCheck) return;
    try {
      final release = await connection.checkFirmwareUpdate();
      if (mounted && _checking) _finishCheck(release: release);
    } catch (error) {
      if (mounted && _checking) {
        _finishCheck(error: _checkErrorText(error));
      }
    }
  }

  void _connectionChanged() {
    if (_controller != null || !_checking) return;
    final connection = _connection;
    if (connection == null || !_sameDevice(connection)) {
      _finishCheck(error: (l10n) => l10n.otaCheckDisconnected);
    } else if (connection.activeFirmwareUpdate != null &&
        connection.hasHostedFirmwareUpdate) {
      _timeout?.cancel();
      setState(() {
        _checking = false;
        _controller = connection.activeFirmwareUpdate;
      });
    } else if (connection.firmwareTaskActive) {
      _timeout?.cancel();
      setState(() {
        _checking = false;
        _controller = FirmwareUpdateController.observe(connection);
      });
    } else if (_waitingForBackgroundCheck &&
        !connection.firmwareUpdateChecking) {
      _finishCheck(release: connection.firmwareRelease);
    }
  }

  void _finishCheck({FirmwareRelease? release, FirmwareUpdateMessage? error}) {
    _timeout?.cancel();
    _waitingForBackgroundCheck = false;
    final connection = _connection;
    final checkError = connection?.firmwareUpdateError;
    setState(() {
      _checking = false;
      _error =
          error ??
          (connection == null || !_sameDevice(connection)
              ? (l10n) => l10n.otaCheckDisconnected
              : checkError != null
              ? _checkErrorText(checkError)
              : null);
      if (_error == null && connection != null && release != null) {
        _setRelease(connection, release);
      }
    });
  }

  FirmwareUpdateMessage _checkErrorText(Object error) {
    final text = error.toString();
    if (text.contains('HTTP 404')) {
      return (l10n) => l10n.otaManifestMissing;
    }
    if (text.contains('timed out') || text.contains('TimeoutException')) {
      return (l10n) => l10n.otaManifestTimeout;
    }
    if (text.contains('invalid or incompatible')) {
      return (l10n) => l10n.otaManifestIncompatible;
    }
    if (text.contains('network request failed')) {
      return (l10n) => l10n.otaManifestNetwork;
    }
    return (l10n) => l10n.otaCheckError(text);
  }

  void _setRelease(LanConnection connection, FirmwareRelease release) {
    _controller = FirmwareUpdateController(connection, release);
    unawaited(_controller!.prepareCache());
  }

  String _description(
    FirmwareUpdateController controller,
    AppLocalizations l10n,
  ) {
    final connection = controller.connection;
    if (controller.observer) return '';
    final release = controller.release;
    String version(String value) => value.isEmpty
        ? l10n.otaUnknown
        : value.replaceFirst(RegExp(r'^[vV]'), '');
    return [
      if (release.needsMainUpdate(connection.firmware))
        '${l10n.otaMainVersion}\n${version(connection.firmware)}  →  ${version(release.mainVersion)}',
      if (release.needsWirelessUpdate(connection.wirelessFirmware))
        '${l10n.otaWirelessVersion}\n${version(connection.wirelessFirmware)}  →  ${version(release.wirelessVersion)}',
    ].join('\n\n');
  }

  void _hostActiveController(FirmwareUpdateController controller) {
    final connection = _connection;
    if (connection != null && !controller.observer && _sameDevice(connection)) {
      connection.hostFirmwareUpdate(controller);
    }
  }

  void _handleCancel(FirmwareUpdateController controller) {
    _cancelledController = controller;
    _controller = null;
    _connection?.clearHostedFirmwareUpdate(controller, dispose: false);
    _pendingCancel = controller.cancel();
  }

  @override
  void dispose() {
    _timeout?.cancel();
    _connection?.removeListener(_connectionChanged);
    final pendingCancel = _pendingCancel;
    final cancelledController = _cancelledController;
    if (pendingCancel != null && cancelledController != null) {
      unawaited(pendingCancel.whenComplete(cancelledController.dispose));
    } else if (_controller case final controller?) {
      if (controller.observer) {
        controller.dispose();
      } else if (_releaseHostedOnClose ||
          (!controller.shouldStayHosted &&
              controller.step != FirmwareUpdateStep.failed)) {
        _connection?.clearHostedFirmwareUpdate(controller, dispose: false);
        controller.dispose();
      } else {
        _hostActiveController(controller);
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_controller case final controller?) {
      return FirmwareUpdateDialog(
        controller: controller,
        theme: widget.theme,
        description: controller.observer
            ? ''
            : _description(controller, context.l10n),
        onStart: controller.observer
            ? null
            : () => _hostActiveController(controller),
        onCancel: controller.observer ? null : () => _handleCancel(controller),
        onClose: controller.observer
            ? null
            : () => _releaseHostedOnClose = true,
        onRetry: controller.observer
            ? null
            : () {
                final connection = controller.connection;
                if (!_sameDevice(connection) || connection.firmwareTaskActive) {
                  return;
                }
                final release = controller.release;
                connection.clearHostedFirmwareUpdate(controller, dispose: true);
                final next = FirmwareUpdateController(connection, release);
                connection.hostFirmwareUpdate(next);
                setState(() {
                  _releaseHostedOnClose = false;
                  _controller = next;
                });
                unawaited(_retryUpdate(next));
              },
      );
    }
    return AppDialog(
      theme: widget.theme,
      titleFontWeight: FontWeight.w600,
      title: _error == null
          ? context.l10n.otaDeviceTitle
          : context.l10n.otaCheckFailed,
      content: SizedBox(
        width: 438,
        child: Semantics(
          liveRegion: true,
          child: Row(
            children: [
              if (_checking) ...[
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Text(
                  _checking
                      ? context.l10n.otaChecking
                      : _error?.call(context.l10n) ?? context.l10n.otaLatest,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        _checkButton(
          _checking ? context.l10n.otaCancel : context.l10n.otaClose,
          () => Navigator.of(context).pop(),
        ),
        if (_error != null && _canRetry)
          _checkButton(
            context.l10n.otaRetry,
            () => unawaited(_check()),
            primary: true,
          ),
      ],
    );
  }

  Widget _checkButton(
    String label,
    VoidCallback action, {
    bool primary = false,
  }) => AppActionButton(
    theme: widget.theme,
    label: label,
    primary: primary,
    settingBackground: !primary,
    onPressed: action,
    fontSize: 12,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
  );

  Future<void> _retryUpdate(FirmwareUpdateController controller) async {
    await controller.prepareCache();
    if (!mounted ||
        !identical(_controller, controller) ||
        !_sameDevice(controller.connection) ||
        controller.terminal) {
      return;
    }
    if (controller.deviceCacheAvailable) {
      await controller.useDeviceCache();
    } else {
      await controller.download();
    }
  }
}

class FirmwareUpdateDialog extends StatefulWidget {
  const FirmwareUpdateDialog({
    super.key,
    required this.controller,
    required this.theme,
    required this.description,
    this.onRetry,
    this.onStart,
    this.onCancel,
    this.onClose,
  });

  final FirmwareUpdateController controller;
  final AppTheme theme;
  final String description;
  final VoidCallback? onRetry;
  final VoidCallback? onStart;
  final VoidCallback? onCancel;
  final VoidCallback? onClose;

  @override
  State<FirmwareUpdateDialog> createState() => _FirmwareUpdateDialogState();
}

class _FirmwareUpdateDialogState extends State<FirmwareUpdateDialog> {
  bool _cancelling = false;
  bool _dismissed = false;
  FirmwareUpdateController get controller => widget.controller;
  AppTheme get theme => widget.theme;

  Future<void> _cancelAndClose() async {
    if (_cancelling || !controller.canCancel) return;
    setState(() => _cancelling = true);
    // 取消请求在后台等待设备确认，界面立即退出，避免阻塞用户等待超时。
    final onCancel = widget.onCancel;
    if (onCancel != null) {
      onCancel();
    } else {
      unawaited(controller.cancel());
    }
    if (!mounted) return;
    setState(() => _dismissed = true);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      if (_dismissed) return const SizedBox.shrink();
      final step = controller.step;
      final installing = step == FirmwareUpdateStep.installing;
      final awaiting =
          !_cancelling && step == FirmwareUpdateStep.awaitingConfirmation;
      final working =
          _cancelling ||
          !awaiting &&
              !controller.terminal &&
              step != FirmwareUpdateStep.prepared;
      return PopScope(
        canPop: !_cancelling,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) return;
          // 退场动画期间不再绘制状态变化，避免关闭瞬间闪动；点击外部仅隐藏到后台，不取消任务。
          setState(() => _dismissed = true);
        },
        child: AppDialog(
          contentPadding: const EdgeInsets.fromLTRB(0, 20, 0, 24),
          theme: theme,
          titleFontWeight: FontWeight.w600,
          title: context.l10n.otaDeviceTitle,
          content: SizedBox(
            width: 390,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (controller.observer &&
                      !controller.terminal &&
                      !installing) ...[
                    Text(
                      widget.controller.connection.firmwareTaskSource ==
                              'remote'
                          ? context.l10n.otaRemoteSource
                          : context.l10n.otaLocalSource,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (awaiting) ...[
                    Text(widget.description, softWrap: true),
                    if (controller.deviceCacheAvailable) ...[
                      const SizedBox(height: 16),
                      Text(context.l10n.otaDeviceCacheHint),
                    ],
                    if (!controller.deviceCacheAvailable &&
                        controller.cacheChecking) ...[
                      const SizedBox(height: 16),
                      Text(context.l10n.otaCacheChecking),
                    ] else if (!controller.deviceCacheAvailable &&
                        controller.hasCache) ...[
                      const SizedBox(height: 16),
                      Text(
                        context.l10n.otaAppCacheHint(
                          [
                            if (controller.mainCached)
                              context.l10n.otaMainComponent,
                            if (controller.wirelessCached)
                              context.l10n.otaWirelessComponent,
                          ].join(context.l10n.otaComponentsSeparator),
                        ),
                      ),
                    ],
                  ] else
                    Semantics(
                      liveRegion: true,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (working &&
                              (_cancelling || controller.progress == null)) ...[
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 12),
                          ],
                          Expanded(
                            child: Text(
                              _cancelling
                                  ? context.l10n.otaCancelling
                                  : controller.message(context.l10n),
                              softWrap: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (!_cancelling &&
                      working &&
                      controller.progress != null) ...[
                    const SizedBox(height: 16),
                    LinearProgressIndicator(value: controller.progress),
                  ],
                  if (!_cancelling &&
                      working &&
                      controller.progress != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      '${(controller.progress! * 100).floor()}%',
                      textAlign: TextAlign.end,
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            if (!installing &&
                (_cancelling || !controller.terminal) &&
                controller.canCancel)
              _button(
                awaiting
                    ? context.l10n.otaCancel
                    : step == FirmwareUpdateStep.downloading
                    ? context.l10n.cancelDownload
                    : context.l10n.otaCancelUpdate,
                !_cancelling && controller.canCancel
                    ? () => unawaited(_cancelAndClose())
                    : null,
                id: 'cancel',
              ),
            if (!_cancelling &&
                controller.observer &&
                !controller.terminal &&
                !installing)
              _button(
                context.l10n.otaContinueInBackground,
                () => Navigator.of(context).pop(),
                id: 'background',
                primary: !(step == FirmwareUpdateStep.prepared &&
                    controller.canControl),
              ),
            if (!_cancelling && controller.canBackground)
              _button(
                step == FirmwareUpdateStep.downloading
                    ? context.l10n.downloadInBackground
                    : context.l10n.otaContinueInBackground,
                () => Navigator.of(context).pop(),
                id: 'background',
                primary: true,
              ),
            if (awaiting)
              _button(
                controller.deviceCacheAvailable
                    ? context.l10n.otaUseDeviceCache
                    : controller.hasCache
                    ? context.l10n.otaUseCache
                    : context.l10n.otaDownloadUpdate,
                controller.cacheChecking
                    ? null
                    : controller.deviceCacheAvailable
                    ? () {
                        widget.onStart?.call();
                        unawaited(controller.useDeviceCache());
                      }
                    : () {
                        widget.onStart?.call();
                        unawaited(controller.download());
                      },
                id: 'download',
                primary: true,
              ),
            if (!_cancelling &&
                step == FirmwareUpdateStep.prepared &&
                controller.canControl)
              _button(
                context.l10n.otaInstall,
                () => controller.install(),
                id: 'install',
                primary: true,
              ),
            if (!_cancelling && (installing || controller.terminal))
              _button(
                context.l10n.otaClose,
                () {
                  if (controller.terminal) widget.onClose?.call();
                  Navigator.of(context).pop();
                },
                id: 'close',
              ),
            if (step == FirmwareUpdateStep.failed &&
                controller.retryAllowed &&
                widget.onRetry != null)
              _button(
                controller.integrityFailed
                    ? context.l10n.otaRedownload
                    : context.l10n.otaRetry,
                widget.onRetry,
                id: 'retry',
                primary: true,
              ),
          ],
        ),
      );
    },
  );

  Widget _button(
    String label,
    VoidCallback? action, {
    required String id,
    bool primary = false,
  }) => Opacity(
    key: ValueKey(id),
    opacity: action == null ? .45 : 1,
    child: AppActionButton(
      theme: theme,
      label: label,
      primary: primary,
      settingBackground: !primary,
      onPressed: action,
      fontSize: 12,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    ),
  );
}
