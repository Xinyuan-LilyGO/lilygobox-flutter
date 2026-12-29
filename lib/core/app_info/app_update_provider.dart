import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'app_update_service.dart';
import 'package_info_provider.dart';

class AppUpdateProvider with ChangeNotifier {
  AppUpdateProvider(
    this._packageInfo, {
    AppUpdateService Function(http.Client? client)? serviceFactory,
    bool autoCheck = true,
  }) : _serviceFactory = serviceFactory ?? ((client) => AppUpdateService(client: client)) {
    if (autoCheck) {
      scheduleMicrotask(() {
        if (!_disposed) unawaited(check());
      });
    }
  }

  final PackageInfoProvider _packageInfo;
  final AppUpdateService Function(http.Client? client) _serviceFactory;

  AppUpdate? _update;
  AppUpdateFailureKind? _failure;
  File? _installer;
  bool _checking = false;
  bool _downloading = false;
  int _downloadedBytes = 0;
  http.Client? _downloadClient;
  bool _downloadCancelled = false;
  DateTime? _lastProgressNotify;
  int _lastNotifiedPercent = -1;
  bool _cacheCleaned = false;
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _downloadCancelled = true;
    _downloadClient?.close();
    _downloadClient = null;
    super.dispose();
  }

  AppUpdate? get update => _update;
  AppUpdateFailureKind? get failure => _failure;
  File? get installer => _installer;
  bool get checking => _checking;
  bool get downloading => _downloading;
  int get downloadedBytes => _downloadedBytes;

  bool get readyToInstall => !_downloading && _installer != null && _update != null;

  double? get downloadProgress {
    final target = _update;
    if (!_downloading || target == null || target.sizeBytes <= 0) return null;
    return (_downloadedBytes / target.sizeBytes).clamp(0.0, 1.0);
  }

  int? get downloadPercent {
    final progress = downloadProgress;
    if (progress == null) return null;
    return (progress * 100).round().clamp(0, 100);
  }

  Future<AppUpdate?> check() async {
    if (_checking || _downloading) return _update;
    _checking = true;
    _failure = null;
    notifyListeners();
    try {
      await _packageInfo.initializePackageInfo();
      final service = _serviceFactory(null);
      final currentVersion = appReleaseVersion(_packageInfo.version);
      if (!_cacheCleaned) {
        await service.cleanInstallerCache(currentVersion: currentVersion);
        _cacheCleaned = true;
      }
      final result = await service.check(currentVersion: currentVersion);
      _update = result;
      _installer = result == null
          ? null
          : await service.findCachedInstaller(result);
      return result;
    } on AppUpdateException catch (error) {
      _update = null;
      _installer = null;
      _failure = error.kind;
      return null;
    } catch (_) {
      _update = null;
      _installer = null;
      _failure = AppUpdateFailureKind.unknown;
      return null;
    } finally {
      _checking = false;
      notifyListeners();
    }
  }

  Future<void> syncCachedInstaller() async {
    final target = _update;
    if (target == null || _downloading || _installer != null) return;
    final cached = await _serviceFactory(null).findCachedInstaller(target);
    if (_disposed || _update?.version != target.version || _downloading) return;
    if (cached != null) {
      _installer = cached;
      notifyListeners();
    }
  }

  Future<void> startDownload({AppUpdate? target}) async {
    final update = target ?? _update;
    if (update == null || _downloading) return;
    _update = update;
    _downloading = true;
    _downloadedBytes = 0;
    _installer = null;
    _failure = null;
    _downloadCancelled = false;
    _lastProgressNotify = null;
    _lastNotifiedPercent = -1;
    notifyListeners();

    final client = http.Client();
    _downloadClient = client;
    try {
      final installer = await _serviceFactory(client).downloadInstaller(
        update,
        isCancelled: () => _downloadCancelled || _disposed,
        onProgress: (received, total) {
          if (_disposed || _downloadCancelled) return;
          _downloadedBytes = received;
          final percent = total > 0
              ? ((received / total) * 100).round().clamp(0, 100)
              : -1;
          final now = DateTime.now();
          final shouldNotify =
              percent != _lastNotifiedPercent ||
              _lastProgressNotify == null ||
              now.difference(_lastProgressNotify!).inMilliseconds >= 100 ||
              (total > 0 && received >= total);
          if (shouldNotify) {
            _lastNotifiedPercent = percent;
            _lastProgressNotify = now;
            notifyListeners();
          }
        },
      );
      if (!_disposed && !_downloadCancelled) {
        _installer = installer;
        if (update.sizeBytes > 0) _downloadedBytes = update.sizeBytes;
      }
    } on AppUpdateException catch (error) {
      if (!_disposed && !_downloadCancelled) {
        _failure = error.kind;
      }
    } catch (_) {
      if (!_disposed && !_downloadCancelled) {
        _failure = AppUpdateFailureKind.download;
      }
    } finally {
      client.close();
      if (identical(_downloadClient, client)) _downloadClient = null;
      if (!_disposed) {
        _downloading = false;
        notifyListeners();
      }
    }
  }

  void cancelDownload() {
    if (!_downloading) return;
    _downloadCancelled = true;
    _downloadClient?.close();
    _downloadClient = null;
    _downloading = false;
    _downloadedBytes = 0;
    _failure = null;
    notifyListeners();
  }

  void clearFailure() {
    if (_failure == null) return;
    _failure = null;
    notifyListeners();
  }

  void markInstallFailure(AppUpdateFailureKind kind) {
    _failure = kind;
    if (kind == AppUpdateFailureKind.download) {
      _installer = null;
    }
    notifyListeners();
  }

  /// 仅供测试注入初始状态。
  @visibleForTesting
  void setDebugState({
    AppUpdate? update,
    AppUpdateFailureKind? failure,
    File? installer,
    bool? downloading,
    int? downloadedBytes,
  }) {
    if (update != null) _update = update;
    _failure = failure;
    _installer = installer;
    if (downloading != null) _downloading = downloading;
    if (downloadedBytes != null) _downloadedBytes = downloadedBytes;
    notifyListeners();
  }
}
