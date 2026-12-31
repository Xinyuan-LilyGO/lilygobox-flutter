/*
 * @Description: 应用级局域网会话，管理设备确认、心跳、取消和真实在线状态。
 */
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../data/firmware_update_service.dart';
import '../data/lan_discovery.dart';
import '../data/pairing_store.dart';
import '../domain/device_control.dart';
import '../domain/discovery_service.dart';
import 'firmware_update_controller.dart';

enum LanConnectionPhase {
  offline,
  connecting,
  awaitingApproval,
  connected,
  failed,
}

typedef DeviceChatEntry = ({bool outgoing, String text, String? error});

class LanConnection extends ChangeNotifier implements DeviceDiscoveryService {
  LanConnection({
    this.discovery = const LanDiscovery(),
    this.approvalTimeout = const Duration(seconds: 60),
    this.heartbeatInterval = const Duration(seconds: 5),
    this.heartbeatTimeout = const Duration(seconds: 15),
    this.pairingStore,
    this.clientIdProvider,
    this.reconnectDelay = const Duration(seconds: 3),
  });

  final LanDiscovery discovery;
  final Duration approvalTimeout;
  final Duration heartbeatInterval;
  final Duration heartbeatTimeout;
  final DevicePairingStore? pairingStore;
  final Future<String> Function()? clientIdProvider;
  final Duration reconnectDelay;
  final Map<String, String> _tokens = {};
  final Map<String, String> _fingerprints = {};
  final Map<String, Future<void>> _pairingOperations = {};
  final Map<String, Future<bool>> _forgettingDevices = {};
  final Set<String> _forgottenDevices = {};
  String? _peerFingerprint;
  bool _peerTrusted = false;
  bool identityChanged = false;
  Timer? _reconnect;
  StreamSubscription<LanDevice>? _autoScan;
  int _scanGeneration = 0;
  bool _manualDisconnect = false;
  String? _sessionToken;
  bool _serverVerified = false;
  bool _pinRequired = false;
  bool _invalidPin = false;
  bool _submittingPin = false;
  bool get pinRequired =>
      phase == LanConnectionPhase.awaitingApproval && _pinRequired;
  bool get invalidPin => pinRequired && _invalidPin;
  bool get submittingPin => pinRequired && _submittingPin;
  final Map<String, DeviceControlState> _deviceStates = {};
  final Map<DeviceControlField, Object> _controlTargets = {};
  MapEntry<DeviceControlField, Object>? _inFlightControl;
  Timer? _controlDebounce;
  Timer? _controlPoll;
  Timer? _controlTimeout;
  Timer? _statePoll;
  HttpServer? _localFirmwareServer;
  int _localFirmwareGeneration = 0;
  List<File> _localFirmwareFiles = const [];
  Completer<bool>? _firmwareStartReply;
  Completer<bool>? _firmwareInstallReply;
  Completer<bool>? _firmwareCancelReply;
  String? _firmwareStartRequestId;
  String? _firmwareCommandTaskId;
  String? _ownedFirmwareTaskId;
  bool firmwareRestartRequested = false;
  int _controlRequestId = 0;
  bool _controlsReady = false;
  String? lastControlError;
  String? lastDisconnectReason;
  final Map<DeviceControlField, Completer<bool>> _controlCompletions = {};

  /// 等待设备确认保存结果；断线或失败时返回 false，不把目标值当成成功值。
  Future<bool> saveControl(DeviceControlField field, Object value) {
    lastControlError = null;
    final id = device?.id;
    final state = id == null ? null : _deviceStates[id];
    if (id == null ||
        !controlsReadyFor(id) ||
        state == null ||
        !state.supports(field) ||
        !state.accepts(field, value) ||
        _controlCompletions.containsKey(field)) {
      return Future.value(false);
    }
    final completion = Completer<bool>();
    _controlCompletions[field] = completion;
    setControl(field, value);
    return completion.future;
  }

  DeviceControlState? controlStateFor(String id) {
    final state = _deviceStates[id];
    if (device?.id != id || state == null) return state;
    return state.withTargets({
      if (_inFlightControl case final target?) target.key: target.value,
      ..._controlTargets,
    });
  }

  bool controlsReadyFor(String id) =>
      connected && device?.id == id && _controlsReady;

  /// 单字段目标值串行提交；连续滑动只保留末次值，断线后不重放旧请求。
  void setControl(DeviceControlField field, Object value) {
    final id = device?.id;
    if (id == null ||
        !controlsReadyFor(id) ||
        !(_deviceStates[id]?.supports(field) ?? false) ||
        !(_deviceStates[id]?.accepts(field, value) ?? false)) {
      return;
    }
    _controlTargets[field] = value;
    lastControlError = null;
    _controlDebounce?.cancel();
    _controlDebounce = Timer(const Duration(milliseconds: 180), _flushControls);
    _notify();
  }

  void _flushControls() {
    if (!connected ||
        !_controlsReady ||
        (_controlDebounce?.isActive ?? false) ||
        _inFlightControl != null ||
        _controlTargets.isEmpty) {
      return;
    }
    final target = _controlTargets.entries.first;
    _controlTargets.remove(target.key);
    _inFlightControl = target;
    final requestId = ++_controlRequestId;
    final opensPage = target.key == DeviceControlField.openPage;
    final generation = _generation;
    _controlTimeout = Timer(const Duration(seconds: 10), () {
      if (_generation != generation) return;
      lastControlError = 'timeout';
      // 执行结果不确定时结束会话，重新认证与同步后才允许继续操作。
      _fail(generation);
    });
    _send({
      'type': opensPage ? 'device.control' : 'control.set',
      'requestId': requestId,
      'field': target.key.wireName,
      'value': target.value,
    });
  }

  void _scheduleControlPoll() {
    final requestId = _controlRequestId;
    _controlPoll?.cancel();
    _controlPoll = Timer(const Duration(milliseconds: 150), () {
      _send({'type': 'control.poll', 'requestId': requestId});
    });
  }

  void _finishControl(bool ok, String error) {
    _controlPoll?.cancel();
    _controlTimeout?.cancel();
    _controlCompletions.remove(_inFlightControl!.key)?.complete(ok);
    _inFlightControl = null;
    lastControlError = ok ? null : error;
    if (lastControlError != null) {
      debugPrint('Device control failed: $lastControlError');
    }
    _notify();
    _flushControls();
  }

  void _readControlState(Map<String, dynamic> data) {
    if (!data.containsKey('state')) return;
    final state = DeviceControlState.parse(data['state']);
    _deviceStates[device!.id] = state;
    _controlsReady = state.ready;
  }

  String _proof(String role, String challenge) => Hmac(
    sha256,
    utf8.encode(_sessionToken!),
  ).convert(utf8.encode('$role|${device!.protocolId}|$challenge')).toString();

  // 同一设备的安全存储操作串行执行，删除必须排在尚未完成的配对写入之后。
  Future<T> _pairingOperation<T>(String id, Future<T> Function() operation) {
    final previous = _pairingOperations[id] ?? Future<void>.value();
    final result = previous.then((_) => operation());
    final completion = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );
    _pairingOperations[id] = completion;
    unawaited(
      completion.then((_) {
        if (identical(_pairingOperations[id], completion)) {
          _pairingOperations.remove(id);
        }
      }),
    );
    return result;
  }

  Future<void> restorePairings(Iterable<LanDevice> devices) async {
    for (final target in devices) {
      if (_forgottenDevices.contains(target.id)) continue;
      try {
        final token = await _pairingOperation(
          target.id,
          () async => pairingStore?.read(target.id),
        );
        if (_disposed) return;
        if (_forgottenDevices.contains(target.id)) continue;
        if (token != null && RegExp(r'^[0-9a-f]{64}$').hasMatch(token)) {
          _tokens[target.id] = token;
        }
      } catch (_) {
        debugPrint('Device authorization could not be restored.');
      }
    }
    _scheduleReconnect();
  }

  void _stopAutoScan() {
    ++_scanGeneration;
    _reconnect?.cancel();
    final scan = _autoScan;
    _autoScan = null;
    if (scan != null) unawaited(scan.cancel());
  }

  void _scheduleReconnect() {
    if (_disposed ||
        _manualDisconnect ||
        connected ||
        busy ||
        _tokens.isEmpty) {
      return;
    }
    _stopAutoScan();
    _reconnect = Timer(reconnectDelay, () {
      final generation = ++_scanGeneration;
      // 重新发现地址，设备 IP 变化后仍按稳定 ID 找回已授权设备。
      _autoScan = discovery.discover().listen(
        (target) {
          if (generation != _scanGeneration ||
              !_tokens.containsKey(target.id)) {
            return;
          }
          unawaited(_connect(target, automatic: true));
        },
        onError: (Object _) {
          if (generation == _scanGeneration) _scheduleReconnect();
        },
        onDone: () {
          if (generation == _scanGeneration) _scheduleReconnect();
        },
      );
    });
  }

  LanConnectionPhase phase = LanConnectionPhase.offline;
  LanDevice? device;
  String firmware = '';
  String wirelessFirmware = '';
  FirmwareHardware? firmwareHardware;
  FirmwareRelease? firmwareRelease;
  FirmwareUpdateController? _hostedFirmwareUpdate;
  FirmwareUpdateController? get activeFirmwareUpdate => _hostedFirmwareUpdate;
  bool get hasHostedFirmwareUpdate {
    final active = _hostedFirmwareUpdate;
    return active != null &&
        active.step != FirmwareUpdateStep.awaitingConfirmation &&
        active.step != FirmwareUpdateStep.cancelled &&
        active.step != FirmwareUpdateStep.completed &&
        active.step != FirmwareUpdateStep.restartRequested;
  }

  void hostFirmwareUpdate(FirmwareUpdateController controller) {
    if (identical(_hostedFirmwareUpdate, controller)) return;
    _hostedFirmwareUpdate?.dispose();
    _hostedFirmwareUpdate = controller;
    _notify();
  }

  void clearHostedFirmwareUpdate(
    FirmwareUpdateController controller, {
    bool dispose = true,
  }) {
    if (!identical(_hostedFirmwareUpdate, controller)) {
      if (dispose) controller.dispose();
      return;
    }
    _hostedFirmwareUpdate = null;
    if (dispose) controller.dispose();
    _notify();
  }

  bool firmwareUpdateChecking = false;
  String? firmwareUpdateError;
  String firmwareUpdateStage = 'idle';
  bool firmwareTaskSupported = false;
  String firmwareTaskId = '';
  String firmwareTaskSource = 'local';
  bool firmwareTaskBusy = false;
  bool firmwareMainCached = false;
  bool firmwareWirelessCached = false;
  bool firmwareIntegrityFailed = false;
  bool firmwareManualUpdateRequired = false;
  String firmwareFailedComponent = '';
  String firmwareTaskMainVersion = '';
  String firmwareTaskWirelessVersion = '';
  bool get firmwareTaskActive =>
      firmwareTaskId.isNotEmpty &&
      (firmwareTaskBusy ||
          const [
            'paused',
            'readyToInstall',
            'installing',
            'restarting',
          ].contains(firmwareUpdateStage));
  bool get canControlFirmwareTask =>
      firmwareTaskSource == 'remote' || _ownedFirmwareTaskId == firmwareTaskId;

  /// 接受设备统一任务快照；新任务可观察，控制命令始终绑定任务 ID。
  void _readFirmwareTask(Map<String, dynamic> data) {
    final id = data['taskId'];
    if (id is! String ||
        (id.isNotEmpty && !RegExp(r'^[0-9a-f]{32}$').hasMatch(id)) ||
        !const ['local', 'remote'].contains(data['source']) ||
        data['stage'] is! String ||
        data['busy'] is! bool ||
        data['progress'] is! num ||
        data['message'] is! String) {
      throw const FormatException('Invalid firmware task state');
    }
    firmwareTaskId = id;
    firmwareTaskSource = data['source'] as String;
    firmwareTaskBusy = data['busy'] as bool;
    firmwareMainCached = data['mainCached'] == true;
    firmwareWirelessCached = data['wirelessCached'] == true;
    firmwareIntegrityFailed = data['integrityFailed'] == true;
    firmwareManualUpdateRequired = data['manualUpdateRequired'] == true;
    firmwareFailedComponent = data['failedComponent'] as String? ?? '';
    firmwareUpdateStage = data['stage'] as String;
    firmwareUpdateProgress = (data['progress'] as num).round().clamp(0, 100);
    firmwareUpdateMessage = data['message'] as String;
    firmwareReceivedBytes = (data['receivedBytes'] as num?)?.toInt() ?? 0;
    firmwareTotalBytes = (data['totalBytes'] as num?)?.toInt() ?? 0;
    firmwareTaskMainVersion = data['mainVersion'] as String? ?? '';
    firmwareTaskWirelessVersion = data['wirelessVersion'] as String? ?? '';
    if (_ownedFirmwareTaskId == id &&
        const [
          'readyToInstall',
          'failed',
          'cancelled',
        ].contains(firmwareUpdateStage)) {
      unawaited(_closeLocalFirmwareServer());
    }
  }

  Future<bool> controlFirmwareTask({
    required bool install,
    required String taskId,
  }) async {
    if (!connected ||
        !firmwareTaskSupported ||
        taskId != firmwareTaskId ||
        taskId.isEmpty ||
        !canControlFirmwareTask ||
        _firmwareCommandTaskId != null) {
      return false;
    }
    final reply = Completer<bool>();
    _firmwareCommandTaskId = taskId;
    if (install) {
      _firmwareInstallReply = reply;
    } else {
      _firmwareCancelReply = reply;
    }
    _send({
      'type': install ? 'firmware.task.install' : 'firmware.task.cancel',
      'taskId': taskId,
    });
    try {
      final accepted = await reply.future.timeout(
        const Duration(seconds: 15),
        onTimeout: () => false,
      );
      if (accepted && install) firmwareRestartRequested = true;
      return accepted;
    } finally {
      if (_firmwareCommandTaskId == taskId) _firmwareCommandTaskId = null;
      if (identical(_firmwareInstallReply, reply)) _firmwareInstallReply = null;
      if (identical(_firmwareCancelReply, reply)) _firmwareCancelReply = null;
    }
  }

  int firmwareUpdateProgress = 0;
  String firmwareUpdateMessage = '';
  int firmwareReceivedBytes = 0;
  int firmwareTotalBytes = 0;
  int uptimeMs = 0;
  DateTime? lastSeen;
  final Stopwatch _sinceReply = Stopwatch();
  WebSocket? _socket;
  WebSocket? _audioSocket;
  final _voiceUplink = StreamController<Uint8List>.broadcast();
  final _voiceActions = StreamController<String>.broadcast();
  bool agentChatSupported = false;
  bool Function(String deviceId, String scope, String text)? onAgentChatText;
  ({String scope, String title, bool canSend})? _chatHeader;
  List<DeviceChatEntry> _chatEntries = const [];
  final _chatReceipts = <int, bool>{};
  Completer<String?>? _voiceSessionAck;
  void Function(String action)? onVoiceAction;
  Stream<String> get voiceActions => _voiceActions.stream;
  HttpClient? _client;
  Timer? _poll;
  Timer? _deadline;
  Timer? _heartbeat;
  Completer<bool>? _result;
  int _generation = 0;
  bool _disposed = false;

  bool get connected => phase == LanConnectionPhase.connected;
  bool get busy =>
      phase == LanConnectionPhase.connecting ||
      phase == LanConnectionPhase.awaitingApproval;

  /// 通过临时局域网 HTTP 服务交付需要更新的固件，未变化的组件不提供文件。
  /// 设备端收到 URL 后仍使用原有 OTA 校验、写入和回滚流程。
  Future<bool> startLocalMainFirmwareUpdate({
    required File? firmware,
    required String version,
    required String sha256,
    required int mainSize,
    required File? wirelessFirmware,
    required String wirelessVersion,
    required String wirelessSha256,
    required int wirelessSize,
    bool reuseCache = true,
    bool deviceCacheOnly = false,
  }) async {
    if (_firmwareCancelReply != null || firmwareTaskActive) return false;
    final target = device;
    final generation = _generation;
    final localGeneration = ++_localFirmwareGeneration;
    if (!connected ||
        firmwareRestartRequested ||
        target == null ||
        (deviceCacheOnly && (firmware != null || wirelessFirmware != null)) ||
        (firmware == null && wirelessFirmware == null && !deviceCacheOnly) ||
        (firmware != null &&
            (!await firmware.exists() ||
                await firmware.length() != mainSize)) ||
        (wirelessFirmware != null &&
            (!await wirelessFirmware.exists() ||
                await wirelessFirmware.length() != wirelessSize))) {
      return false;
    }
    if (mainSize <= 0 ||
        wirelessSize <= 0 ||
        !RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(sha256) ||
        !RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(wirelessSha256)) {
      return false;
    }
    if (localGeneration != _localFirmwareGeneration) return false;
    await _closeLocalFirmwareServer();
    final address = deviceCacheOnly
        ? null
        : await _localFirmwareAddress(target);
    if (!connected ||
        generation != _generation ||
        localGeneration != _localFirmwareGeneration) {
      return false;
    }
    final token = _localFirmwareToken();
    final wirelessToken = _localFirmwareToken();
    final server = address == null ? null : await HttpServer.bind(address, 0);
    if (!connected ||
        generation != _generation ||
        localGeneration != _localFirmwareGeneration) {
      await server?.close(force: true);
      return false;
    }
    _localFirmwareFiles = [
      ?firmware,
      ?wirelessFirmware,
    ];
    _localFirmwareServer = server;
    server?.listen((request) async {
      final isMain = request.uri.path == '/$token';
      final isWireless = request.uri.path == '/$wirelessToken';
      final file = isMain
          ? firmware
          : isWireless
          ? wirelessFirmware
          : null;
      if (file == null || request.method != 'GET') {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }
      request.response.headers.contentType = ContentType(
        'application',
        'octet-stream',
      );
      request.response.contentLength = isMain ? mainSize : wirelessSize;
      try {
        await request.response.addStream(file.openRead());
        await request.response.close();
      } catch (_) {
        request.response.done.ignore();
      }
    });
    firmwareUpdateStage = 'starting';
    firmwareIntegrityFailed = false;
    firmwareManualUpdateRequired = false;
    firmwareFailedComponent = '';
    firmwareUpdateError = null;
    firmwareReceivedBytes = 0;
    firmwareTotalBytes = 0;
    final reply = Completer<bool>();
    _firmwareStartReply = reply;
    _firmwareStartRequestId = token;
    _send({
      'type': 'firmware.local.start',
      'requestId': token,
      'reuseCache': reuseCache,
      'mainUrl': firmware == null
          ? ''
          : 'http://${address!.address}:${server!.port}/$token',
      'wirelessUrl': wirelessFirmware == null
          ? ''
          : 'http://${address!.address}:${server!.port}/$wirelessToken',
      'mainVersion': version,
      'wirelessVersion': wirelessVersion,
      'mainSize': mainSize,
      'wirelessSize': wirelessSize,
      'mainSha256': sha256.toLowerCase(),
      'wirelessSha256': wirelessSha256.toLowerCase(),
    });
    final accepted = await reply.future.timeout(
      const Duration(seconds: 15),
      onTimeout: () => false,
    );
    if (identical(_firmwareStartReply, reply)) _firmwareStartReply = null;
    if (!accepted && localGeneration == _localFirmwareGeneration) {
      await _closeLocalFirmwareServer();
    }
    return accepted && localGeneration == _localFirmwareGeneration;
  }

  Future<InternetAddress> _localFirmwareAddress(LanDevice target) async {
    if (InternetAddress(target.address).isLoopback) {
      return InternetAddress.loopbackIPv4;
    }
    final peer = target.localAddress != null
        ? target
        : await discovery
              .discover()
              .timeout(const Duration(seconds: 5))
              .firstWhere(
                (peer) =>
                    peer.id == target.id &&
                    peer.address == target.address &&
                    peer.localAddress != null,
                orElse: () => throw const SocketException(
                  'No local network interface for the device; reconnect the device',
                ),
              );
    final address = peer.localAddress!;
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    );
    final assigned = interfaces
        .expand((item) => item.addresses)
        .any((item) => item.address == address.address);
    if (!assigned ||
        address.isLoopback ||
        address.address == target.address ||
        address.type != InternetAddressType.IPv4) {
      throw const SocketException(
        'Device network interface changed; reconnect the device',
      );
    }
    return address;
  }

  String _localFirmwareToken() {
    final random = Random.secure();
    return List.generate(
      32,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
  }

  Future<void> _closeLocalFirmwareServer() async {
    final server = _localFirmwareServer;
    final files = _localFirmwareFiles;
    _localFirmwareServer = null;
    _localFirmwareFiles = const [];
    await server?.close(force: true);
    if (files.isNotEmpty) {
      final directory = files.first.parent;
      for (final file in files) {
        try {
          if (await file.exists()) await file.delete();
        } on FileSystemException {
          // 临时文件清理失败不应影响连接状态。
        }
      }
      try {
        if (await directory.exists()) await directory.delete();
      } on FileSystemException {
        // 临时目录可能仍被系统占用，交给系统临时目录清理。
      }
    }
  }

  /// 取消当前应用发起的局域网固件传输并清理临时资源。
  Future<void> cancelLocalFirmwareUpdate() async {
    final localGeneration = ++_localFirmwareGeneration;
    if (firmwareTaskSupported &&
        firmwareTaskActive &&
        firmwareTaskId.isNotEmpty &&
        firmwareTaskSource == 'local' &&
        _ownedFirmwareTaskId == firmwareTaskId &&
        (_firmwareStartReply == null || _firmwareStartReply!.isCompleted)) {
      final accepted = await controlFirmwareTask(
        install: false,
        taskId: firmwareTaskId,
      );
      if (localGeneration == _localFirmwareGeneration) {
        await _closeLocalFirmwareServer();
      }
      if (!accepted && connected) {
        throw StateError('Firmware cancellation not confirmed');
      }
      return;
    }
    // 地址准备或启动确认期间尚无所属任务 ID，按会话取消且忽略迟到的启动回复。
    _firmwareStartRequestId = null;
    if (!(_firmwareStartReply?.isCompleted ?? true)) {
      _firmwareStartReply!.complete(false);
    }
    try {
      if (connected) {
        final reply = Completer<bool>();
        _firmwareCancelReply = reply;
        _send({'type': 'firmware.local.cancel'});
        final accepted = await reply.future.timeout(
          const Duration(seconds: 10),
          onTimeout: () => false,
        );
        if (identical(_firmwareCancelReply, reply)) _firmwareCancelReply = null;
        if (!accepted && connected) {
          throw StateError('Firmware cancellation not confirmed');
        }
      }
    } finally {
      if (localGeneration == _localFirmwareGeneration) {
        await _closeLocalFirmwareServer();
      }
    }
  }

  /// 请求设备安装已经准备好的固件并重启。
  Future<bool> installLocalFirmwareUpdate() async {
    if (firmwareTaskSupported) {
      return controlFirmwareTask(install: true, taskId: firmwareTaskId);
    }
    if (!connected ||
        firmwareRestartRequested ||
        firmwareUpdateStage != 'readyToInstall') {
      return false;
    }
    firmwareRestartRequested = true;
    final reply = Completer<bool>();
    _firmwareInstallReply = reply;
    _send({'type': 'firmware.local.install'});
    _notify();
    final accepted = await reply.future.timeout(
      const Duration(seconds: 15),
      onTimeout: () => false,
    );
    if (identical(_firmwareInstallReply, reply)) _firmwareInstallReply = null;
    if (!accepted && connected) firmwareRestartRequested = false;
    _notify();
    return accepted;
  }

  /// 后台读取当前设备对应的 OTA 清单，失败时保持更新入口隐藏。
  Future<FirmwareRelease?> checkFirmwareUpdate() async {
    final target = device;
    if (!connected || target == null || firmwareUpdateChecking) {
      return firmwareRelease;
    }
    firmwareUpdateChecking = true;
    final generation = _generation;
    firmwareUpdateError = null;
    _notify();
    try {
      final release = await const FirmwareUpdateService().check(
        model: target.model,
        modelVersion: target.modelVersion,
        mainCurrent: firmware,
        wirelessCurrent: wirelessFirmware,
        hardware: firmwareHardware,
      );
      if (_disposed || generation != _generation) return null;
      firmwareRelease = release;
    } catch (error) {
      if (_disposed || generation != _generation) return null;
      firmwareRelease = null;
      firmwareUpdateError = error.toString();
    } finally {
      if (!_disposed && generation == _generation) {
        firmwareUpdateChecking = false;
        _notify();
      }
    }
    return firmwareRelease;
  }

  @override
  Stream<DiscoveredDevice> discover() async* {
    _stopAutoScan();
    try {
      // 添加设备时按稳定标识排除当前会话，不影响同名设备和断开后的重新发现。
      yield* discovery.discover().where(
        (candidate) => !connected || candidate.id != device?.id,
      );
    } finally {
      _scheduleReconnect();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _close() {
    _pinRequired = false;
    _invalidPin = false;
    _submittingPin = false;
    agentChatSupported = false;
    _chatHeader = null;
    _chatEntries = const [];
    _chatReceipts.clear();
    if (!(_firmwareCancelReply?.isCompleted ?? true)) {
      _firmwareCancelReply!.complete(false);
    }
    if (!(_firmwareStartReply?.isCompleted ?? true)) {
      _firmwareStartReply!.complete(false);
    }
    if (!(_firmwareInstallReply?.isCompleted ?? true)) {
      _firmwareInstallReply!.complete(false);
    }
    if (!(_voiceSessionAck?.isCompleted ?? true)) {
      _voiceSessionAck!.complete('offline');
    }
    unawaited(_audioSocket?.close());
    _audioSocket = null;
    unawaited(_closeLocalFirmwareServer());
    _controlDebounce?.cancel();
    _controlPoll?.cancel();
    _controlTimeout?.cancel();
    _statePoll?.cancel();
    _controlTargets.clear();
    for (final completion in _controlCompletions.values) {
      completion.complete(false);
    }
    _controlCompletions.clear();
    _inFlightControl = null;
    _controlsReady = false;
    ++_generation;
    firmwareHardware = null;
    firmwareTaskSupported = false;
    firmwareTaskId = '';
    firmwareTaskBusy = false;
    firmwareMainCached = false;
    firmwareWirelessCached = false;
    _ownedFirmwareTaskId = null;
    _firmwareCommandTaskId = null;
    firmwareUpdateChecking = false;
    _poll?.cancel();
    _poll = null;
    _deadline?.cancel();
    _heartbeat?.cancel();
    _sinceReply.stop();
    _client?.close(force: true);
    _client = null;
    final socket = _socket;
    _socket = null;
    if (socket != null) unawaited(socket.close());
    final result = _result;
    _result = null;
    if (result != null && !result.isCompleted) result.complete(false);
  }

  void _fail(int generation, {String? reason}) {
    if (_disposed || generation != _generation) return;
    if (reason != null) {
      lastDisconnectReason = reason;
      debugPrint('LAN connection ended: $reason');
    }
    final wasConnected = connected;
    _close();
    phase = wasConnected
        ? LanConnectionPhase.offline
        : LanConnectionPhase.failed;
    _notify();
    _scheduleReconnect();
  }

  @override
  Future<bool> connect(DiscoveredDevice target) => _connect(target);

  Future<bool> connectProvisioned(LanDevice target, String pairingToken) =>
      _connect(target, pairingToken: pairingToken);

  Future<({String? id, String name})> appIdentity() =>
      resolveAppIdentity(clientIdProvider);

  static Future<({String? id, String name})> resolveAppIdentity(
    Future<String> Function()? clientIdProvider,
  ) async {
    final id = await clientIdProvider?.call();
    if (id != null && !RegExp(r'^[0-9a-f]{64}$').hasMatch(id)) {
      throw const FormatException('Invalid application identity');
    }
    final hostname = Platform.localHostname
        .replaceAll(RegExp(r'[^\x20-\x7E]'), '')
        .trim();
    return (
      id: id,
      name: hostname.isEmpty
          ? 'LilygoBox app'
          : hostname.substring(0, hostname.length.clamp(0, 48)),
    );
  }

  Future<bool> _connect(
    DiscoveredDevice target, {
    bool automatic = false,
    String? pairingToken,
  }) async {
    if (_disposed ||
        target is! LanDevice ||
        _forgettingDevices.containsKey(target.id) ||
        (automatic && _forgottenDevices.contains(target.id))) {
      return false;
    }
    if (!automatic) _forgottenDevices.remove(target.id);
    if (connected && device?.id == target.id && pairingToken == null) {
      return true;
    }
    _stopAutoScan();
    if (!automatic) _manualDisconnect = false;
    _close();
    final generation = _generation;
    device = target;
    firmware = '';
    wirelessFirmware = '';
    firmwareHardware = null;
    firmwareUpdateChecking = false;
    firmwareRelease = null;
    final staleUpdate = _hostedFirmwareUpdate;
    if (staleUpdate != null &&
        (staleUpdate.connection.device?.id != target.id ||
            staleUpdate.step == FirmwareUpdateStep.completed ||
            staleUpdate.step == FirmwareUpdateStep.restartRequested ||
            staleUpdate.step == FirmwareUpdateStep.cancelled)) {
      _hostedFirmwareUpdate = null;
      staleUpdate.dispose();
    }
    firmwareRestartRequested = false;
    firmwareUpdateError = null;
    lastDisconnectReason = null;
    uptimeMs = 0;
    lastSeen = null;
    phase = LanConnectionPhase.connecting;
    identityChanged = false;
    _peerFingerprint = null;
    _peerTrusted = false;
    final result = Completer<bool>();
    _result = result;
    _notify();
    _deadline = Timer(approvalTimeout, () => _fail(generation));
    try {
      final identity = await appIdentity();
      if (_disposed || generation != _generation) return false;
      if (pairingToken != null) {
        if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(pairingToken)) {
          throw const FormatException('Invalid BLE pairing credential');
        }
        await _pairingOperation(
          target.id,
          () async => pairingStore?.write(target.id, pairingToken),
        );
        if (_disposed || generation != _generation) return false;
        _tokens[target.id] = pairingToken;
      }
      final token =
          _tokens[target.id] ??
          await _pairingOperation(
            target.id,
            () async => pairingStore?.read(target.id),
          );
      final fingerprint =
          _fingerprints[target.id] ??
          await _pairingOperation(
            target.id,
            () async => pairingStore?.readFingerprint(target.id),
          );
      if (_disposed || generation != _generation) return false;
      _sessionToken = token;
      _serverVerified = false;
      // 不使用公共 CA 信任链；设备身份按首次配对保存的 SHA-256 证书指纹验证。
      final tlsContext = SecurityContext(withTrustedRoots: false)
        ..minimumTlsProtocolVersion = TlsProtocolVersion.tls1_2;
      final client = HttpClient(context: tlsContext)
        ..connectionTimeout = const Duration(seconds: 8);
      client.badCertificateCallback = (certificate, host, port) {
        if (_disposed ||
            generation != _generation ||
            host != target.address ||
            port != target.port) {
          return false;
        }
        final received = sha256.convert(certificate.der).toString();
        if (fingerprint != null && fingerprint != received) {
          identityChanged = true;
          _manualDisconnect = true;
          return false;
        }
        // 首次仅临时接受证书，设备确认 / 授权校验成功后才保存。
        _peerFingerprint = received;
        _peerTrusted = fingerprint != null;
        return true;
      };
      // 局域网设备不经过系统 HTTP 代理，避免 VPN/代理把本地请求发送到外网。
      client.findProxy = (_) => 'DIRECT';
      _client = client;
      final socket = await WebSocket.connect(
        Uri(
          scheme: 'wss',
          host: target.address,
          port: target.port,
          path: '/api/v1/ws',
        ).toString(),
        customClient: client,
        compression: CompressionOptions.compressionOff,
      );
      if (_disposed || generation != _generation) {
        await socket.close();
        return false;
      }
      if (_peerFingerprint == null) {
        await socket.close();
        throw const HandshakeException('Missing device certificate');
      }
      _socket = socket;
      socket
          .asyncMap((message) => _receive(message, generation))
          .listen(
            (_) {},
            onError: (Object error) =>
                _fail(generation, reason: 'WebSocket error: $error'),
            onDone: () => _fail(
              generation,
              reason:
                  'WebSocket closed: ${socket.closeCode} ${socket.closeReason ?? ''}',
            ),
          );
      _send({
        'type': 'hello',
        'firmwareTaskVersion': 1,
        'pairingVersion': 2,
        'clientId': ?identity.id,
        'deviceId': target.protocolId,
        'automatic': automatic,
        if (token != null) 'resume': true,
        if (token != null)
          'pairingId': sha256.convert(utf8.encode(token)).toString(),
        'clientName': identity.name,
      });
    } catch (error) {
      _fail(generation, reason: 'WebSocket connection failed: $error');
    }
    return result.future;
  }

  void submitPairingPin(String pin) {
    if (_disposed ||
        !pinRequired ||
        _submittingPin ||
        !RegExp(r'^[0-9]{6}$').hasMatch(pin)) {
      return;
    }
    _submittingPin = true;
    _invalidPin = false;
    _send({'type': 'pairPin', 'pin': pin});
    _notify();
  }

  void _send(Map<String, Object> message) {
    try {
      _socket?.add(jsonEncode({'v': 1, ...message}));
    } catch (_) {
      _fail(_generation);
    }
  }

  /// 接收设备的显示名称，保留用于连接、授权和去重的稳定身份。
  void _readDeviceName(Map<String, dynamic> data) {
    final current = device;
    final name = data['name'];
    final version = data['modelVersion'] ?? current?.modelVersion;
    // 兼容旧固件未携带名称的状态消息。
    if (current == null || name == null) return;
    if (name is! String || name.trim().isEmpty || name.length > 64) {
      throw const FormatException('Invalid device name');
    }
    if (version is! String || version.length > 64) {
      throw const FormatException('Invalid device model version');
    }
    if (name == current.name && version == current.modelVersion) return;
    device = LanDevice(
      id: current.id,
      protocolId: current.protocolId,
      name: name,
      address: current.address,
      localAddress: current.localAddress,
      port: current.port,
      model: current.model,
      modelVersion: version.replaceFirst(RegExp(r'^v'), ''),
    );
  }

  Future<void> _receive(Object? message, int generation) async {
    if (_disposed || generation != _generation) return;
    try {
      if (message is! String || message.length > 8192) {
        throw const FormatException();
      }
      final data = jsonDecode(message);
      if (data is! Map<String, dynamic> ||
          data['v'] != 1 ||
          data['deviceId'] != device?.protocolId) {
        throw const FormatException();
      }
      final type = data['type'];
      final awaitingApproval =
          type == 'waiting' ||
          type == 'awaitingApproval' ||
          type == 'awaiting_approval';
      if (_sessionToken != null &&
          !_peerTrusted &&
          !_serverVerified &&
          (type == 'authorization_revoked' || awaitingApproval)) {
        // 尚未建立设备信任时，不允许对端消息擦除现有授权。
        identityChanged = true;
        _manualDisconnect = true;
        throw const FormatException('Device identity not verified');
      }
      if (type == 'state' && connected) {
        if (data['firmwareTask'] case final Map<String, dynamic> task) {
          if (_firmwareStartReply == null || _firmwareStartReply!.isCompleted) {
            _readFirmwareTask(task);
          }
        }
        _readDeviceName(data);
        _readControlState(data);
        _notify();
      } else if (type == 'firmware.local.started' && connected) {
        if (firmwareTaskSupported) {
          if (data['requestId'] != _firmwareStartRequestId) return;
          final taskId = data['taskId'];
          if (taskId is! String ||
              !RegExp(r'^[0-9a-f]{32}$').hasMatch(taskId)) {
            return;
          }
          firmwareTaskId = taskId;
          firmwareTaskSource = 'local';
          firmwareTaskBusy = true;
          _ownedFirmwareTaskId = taskId;
        }
        // 设备已接受地址；后续校验、写入和重启由设备端 OTA 状态机完成。
        firmwareUpdateError = null;
        if (!(_firmwareStartReply?.isCompleted ?? true)) {
          _firmwareStartReply!.complete(true);
        }
        _notify();
      } else if (type == 'firmware.local.rejected' && connected) {
        if (firmwareTaskSupported &&
            data['requestId'] != _firmwareStartRequestId) {
          return;
        }
        firmwareUpdateError = 'Local firmware update rejected';
        if (!(_firmwareStartReply?.isCompleted ?? true)) {
          _firmwareStartReply!.complete(false);
        }
        _notify();
      } else if (type == 'firmware.local.install.started' && connected) {
        if (!(_firmwareInstallReply?.isCompleted ?? true)) {
          _firmwareInstallReply!.complete(true);
        }
        _notify();
      } else if (type == 'firmware.local.install.rejected' && connected) {
        firmwareUpdateError = 'Firmware installation rejected';
        if (!(_firmwareInstallReply?.isCompleted ?? true)) {
          _firmwareInstallReply!.complete(false);
        }
        _notify();
      } else if (type == 'firmware.local.cancelled' && connected) {
        if (!(_firmwareCancelReply?.isCompleted ?? true)) {
          _firmwareCancelReply!.complete(true);
        }
        firmwareUpdateStage = 'cancelled';
        _notify();
      } else if (type == 'firmware.local.cancel.rejected' && connected) {
        if (!(_firmwareCancelReply?.isCompleted ?? true)) {
          _firmwareCancelReply!.complete(false);
        }
      } else if (type == 'voice.session.ack' && connected) {
        final ok = data['ok'] == true;
        final error = data['error'] is String ? data['error'] as String : null;
        if (!(_voiceSessionAck?.isCompleted ?? true)) {
          _voiceSessionAck!.complete(ok ? null : (error ?? 'busy'));
        }
      } else if (type == 'agent.chat.send' && connected && agentChatSupported) {
        final id = data['requestId'];
        if (id is! int || id <= 0 || id > 0x7fffffff) return;
        final scope = data['scope'];
        final text = data['text'];
        final accepted = _chatReceipts[id] ??=
            scope is String &&
            scope.isNotEmpty &&
            scope == _chatHeader?.scope &&
            _chatHeader?.canSend == true &&
            text is String &&
            text.trim().isNotEmpty &&
            !text.contains('\u0000') &&
            utf8.encode(text).length <= 384 &&
            onAgentChatText?.call(device!.id, scope, text) == true;
        if (_chatReceipts.length > 32) {
          _chatReceipts.remove(_chatReceipts.keys.first);
        }
        _send({'type': 'agent.chat.result', 'requestId': id, 'ok': accepted});
      } else if (type == 'voice.action' && connected) {
        final action = data['action'];
        if (action is String && action.isNotEmpty) {
          onVoiceAction?.call(action);
          if (!_voiceActions.isClosed) _voiceActions.add(action);
        }
      } else if ((type == 'firmware.task.install.result' ||
              type == 'firmware.task.cancel.result') &&
          connected) {
        if (data['taskId'] != _firmwareCommandTaskId) return;
        final reply = type == 'firmware.task.install.result'
            ? _firmwareInstallReply
            : _firmwareCancelReply;
        if (reply != null && !reply.isCompleted) {
          reply.complete(data['ok'] == true);
        }
      } else if (type == 'firmware.task.status' && connected) {
        if (!(_firmwareStartReply?.isCompleted ?? true)) return;
        _readFirmwareTask(data);
        _notify();
      } else if (type == 'firmware.local.status' && connected) {
        if (!(_firmwareStartReply?.isCompleted ?? true)) return;
        if (data['stage'] is! String ||
            data['progress'] is! num ||
            data['busy'] is! bool ||
            data['message'] is! String) {
          throw const FormatException();
        }
        firmwareUpdateStage = data['stage'] as String;
        firmwareUpdateProgress = (data['progress'] as num).round().clamp(
          0,
          100,
        );
        firmwareUpdateMessage = data['message'] as String;
        firmwareIntegrityFailed = data['integrityFailed'] == true;
        firmwareManualUpdateRequired = data['manualUpdateRequired'] == true;
        firmwareFailedComponent = data['failedComponent'] as String? ?? '';
        firmwareReceivedBytes = (data['receivedBytes'] as num?)?.toInt() ?? 0;
        firmwareTotalBytes = (data['totalBytes'] as num?)?.toInt() ?? 0;
        if (firmwareUpdateStage == 'readyToInstall' ||
            firmwareUpdateStage == 'failed' ||
            firmwareUpdateStage == 'cancelled') {
          unawaited(_closeLocalFirmwareServer());
        }
        _notify();
      } else if (type == 'device.control.ack' && connected) {
        if (data['requestId'] != _controlRequestId ||
            _inFlightControl?.key != DeviceControlField.openPage) {
          return;
        }
        final ok = data['ok'];
        if (ok is! bool) throw const FormatException();
        if (ok && data['queued'] == true) {
          _scheduleControlPoll();
          return;
        }
        _readControlState(data);
        final error = data['error'];
        _finishControl(ok, error is String ? error : 'page_rejected');
      } else if ((type == 'control.queued' || type == 'control.result') &&
          connected) {
        if (data['requestId'] != _controlRequestId || _inFlightControl == null) {
          return;
        }
        if (type == 'control.queued') {
          _scheduleControlPoll();
        } else {
          if (data['ok'] is! bool ||
              data['error'] is! String ||
              !data.containsKey('state')) {
            throw const FormatException();
          }
          _readDeviceName(data);
          _readControlState(data);
          _finishControl(data['ok'] as bool, data['error'] as String);
        }
      } else if (type == 'challenge' && busy && _sessionToken != null) {
        final challenge = data['challenge'];
        if (challenge is! String ||
            !RegExp(r'^[0-9a-f]{64}$').hasMatch(challenge) ||
            data['proof'] != _proof('server', challenge)) {
          throw const FormatException();
        }
        _serverVerified = true;
        _send({'type': 'authenticate', 'proof': _proof('client', challenge)});
      } else if (type == 'queued' && busy && _serverVerified) {
        // 设备统一按优先级选择控制端；等待期间保留授权，不弹出首次确认。
        _poll ??= Timer.periodic(
          const Duration(seconds: 1),
          (_) => _send({'type': 'poll'}),
        );
      } else if (type == 'disconnected' && (connected || _serverVerified)) {
        // 设备上的主动断开保留凭证，并停止后台重连；手动连接可再次恢复。
        disconnect();
      } else if (type == 'upgrade_required') {
        // 协议不兼容不等于凭证撤销，保留密钥，更新两端后再手动重试。
        debugPrint(
          'Device pairing protocol mismatch; update both applications.',
        );
        _manualDisconnect = true;
        _fail(generation);
      } else if (type == 'busy' || type == 'pairing_full') {
        // 被其他控制端占用或授权名额已满不代表现有凭证失效。
        _fail(generation);
      } else if (type == 'authorization_revoked') {
        final id = device!.id;
        _tokens.remove(id);
        await _pairingOperation(id, () async => pairingStore?.delete(id));
        _fail(generation);
      } else if (awaitingApproval && busy) {
        // 自动恢复不产生新的授权请求；设备清除授权后需用户重新添加。
        if (_sessionToken != null) {
          final id = device!.id;
          _tokens.remove(id);
          await _pairingOperation(id, () async => pairingStore?.delete(id));
          _fail(generation);
          return;
        }
        _pinRequired = switch (data['pinRequired']) {
          final bool required => required,
          _ => phase != LanConnectionPhase.awaitingApproval || _pinRequired,
        };
        if (!_pinRequired) {
          _invalidPin = false;
          _submittingPin = false;
        } else if (data['error'] == 'invalid_pin' ||
            data['error'] == 'invalidPin') {
          _invalidPin = true;
          _submittingPin = false;
        }
        phase = LanConnectionPhase.awaitingApproval;
        _poll ??= Timer.periodic(
          const Duration(seconds: 1),
          (_) => _send({'type': 'poll'}),
        );
        _notify();
      } else if (pinRequired &&
          (type == 'invalid_pin' ||
              data['error'] == 'invalid_pin' ||
              data['error'] == 'invalidPin')) {
        _invalidPin = true;
        _submittingPin = false;
        _notify();
      } else if ((type == 'ready' && (busy || connected)) ||
          (type == 'pong' && connected)) {
        if (data['firmware'] is! String ||
            (data['wirelessFirmware'] != null &&
                data['wirelessFirmware'] is! String) ||
            data['model'] != device?.model ||
            data['uptimeMs'] is! num ||
            (data['uptimeMs'] as num) < 0) {
          throw const FormatException();
        }
        firmware = data['firmware'] as String;
        firmwareTaskSupported = data['firmwareTaskVersion'] == 1;
        if (data['firmwareTask'] case final Map<String, dynamic> task) {
          if (_firmwareStartReply == null || _firmwareStartReply!.isCompleted) {
            _readFirmwareTask(task);
          }
        }
        wirelessFirmware = data['wirelessFirmware'] as String? ?? '';
        firmwareHardware = FirmwareHardware.fromJson(data['chips']);
        uptimeMs = (data['uptimeMs'] as num).toInt();
        lastSeen = DateTime.now();
        _sinceReply
          ..reset()
          ..start();
        if (type == 'ready' && !connected) {
          if (_sessionToken != null && !_serverVerified) {
            throw const FormatException();
          }
          if (_sessionToken != null) {
            _tokens[device!.id] = _sessionToken!;
          }
          final token = data['pairingToken'];
          if (_sessionToken == null && pairingStore != null && token == null) {
            throw const FormatException('Missing initial pairing credential');
          }
          if (token != null) {
            if (token is! String ||
                !RegExp(r'^[0-9a-f]{64}$').hasMatch(token)) {
              throw const FormatException();
            }
          }
          final id = device!.id;
          final fingerprint = _peerFingerprint!;
          if (_fingerprints[id] != fingerprint) {
            await _pairingOperation(
              id,
              () async => pairingStore?.writeFingerprint(id, fingerprint),
            );
            if (_disposed || generation != _generation) return;
            _fingerprints[id] = fingerprint;
          }
          if (token is String) {
            await _pairingOperation(
              id,
              () async => pairingStore?.write(id, token),
            );
            if (_disposed || generation != _generation) return;
            _tokens[id] = token;
          }
          _poll?.cancel();
          _deadline?.cancel();
          phase = LanConnectionPhase.connected;
          agentChatSupported = data['agentChatVersion'] == 1;
          _readControlState(data);
          if (data['controlVersion'] == 1) {
            _statePoll = Timer.periodic(const Duration(seconds: 1), (_) {
              _send({'type': 'state.get'});
            });
          }
          final result = _result;
          _result = null;
          if (result != null && !result.isCompleted) result.complete(true);
          _heartbeat = Timer.periodic(heartbeatInterval, (_) {
            if (_sinceReply.elapsed >= heartbeatTimeout) {
              _fail(generation, reason: 'Heartbeat reply timed out');
            } else {
              _send({'type': 'ping'});
            }
          });
        }
        if (connected) _readControlState(data);
        if (connected) _readDeviceName(data);
        if (connected && type == 'ready') unawaited(checkFirmwareUpdate());
        _notify();
      } else {
        throw const FormatException();
      }
    } catch (error) {
      _fail(generation, reason: 'WebSocket message or state error: $error');
    }
  }

  void disconnect() {
    _manualDisconnect = true;
    _stopAutoScan();
    _close();
    phase = LanConnectionPhase.offline;
    _notify();
  }

  /// 设备确认重启后关闭当前连接，并保留授权以便设备启动后自动重连。
  void disconnectForRestart() {
    _manualDisconnect = false;
    _stopAutoScan();
    _close();
    phase = LanConnectionPhase.offline;
    _notify();
    _scheduleReconnect();
  }

  /// 删除指定设备的本地授权与信任，并阻止旧异步结果恢复其自动连接。
  Future<bool> forgetDevice(String deviceId) {
    if (_disposed) return Future.value(false);
    final id = LanDevice.normalizeId(deviceId);
    final pending = _forgettingDevices[id];
    if (pending != null) return pending;
    // 先登记任务，再开始通知；重复点击和通知回调不能启动第二次删除。
    final result = Completer<bool>();
    _forgettingDevices[id] = result.future;
    unawaited(
      _forgetDevice(id).then((success) {
        _forgettingDevices.remove(id);
        result.complete(success);
      }),
    );
    return result.future;
  }

  Future<bool> _forgetDevice(String id) async {
    _forgottenDevices.add(id);
    _stopAutoScan();
    _tokens.remove(id);
    _fingerprints.remove(id);
    _deviceStates.remove(id);
    if (device?.id == id) {
      _close();
      device = null;
      phase = LanConnectionPhase.offline;
      firmware = '';
      wirelessFirmware = '';
      firmwareHardware = null;
      uptimeMs = 0;
      lastSeen = null;
      identityChanged = false;
      _sessionToken = null;
      _peerFingerprint = null;
      _peerTrusted = false;
      _serverVerified = false;
      _notify();
    }
    try {
      await _pairingOperation(id, () async {
        await pairingStore?.delete(id);
        await pairingStore?.deleteFingerprint(id);
      });
      return true;
    } catch (_) {
      debugPrint('Device authorization could not be removed.');
      return false;
    } finally {
      // 删除离线设备不能断开其他设备；剩余授权仍可按原规则自动恢复。
      _scheduleReconnect();
    }
  }

  /// 用户确认设备身份变化后清除本地信任，下次连接须在设备上重新授权。
  Future<bool> resetDeviceTrust(String id) async {
    if (_disposed ||
        busy ||
        connected ||
        device?.id != id ||
        !identityChanged) {
      return false;
    }
    disconnect();
    final generation = _generation;
    try {
      await _pairingOperation(id, () async {
        await pairingStore?.delete(id);
        await pairingStore?.deleteFingerprint(id);
      });
      if (_disposed || generation != _generation) return false;
      _tokens.remove(id);
      _fingerprints.remove(id);
      identityChanged = false;
      _notify();
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> cancelConnection() async {
    if (busy) disconnect();
  }

  Stream<Uint8List> get voiceUplinkPcm => _voiceUplink.stream;

  /// 发布当前设备的聊天快照。固件按 UTF-8 字节限制标题和正文，并在 end 后换批。
  void publishAgentChat({
    required String scope,
    required String title,
    required bool canSend,
    required Iterable<DeviceChatEntry> newestFirst,
  }) {
    if (!connected || !agentChatSupported) return;
    final header = (
      scope: scope,
      title: _chatPreview(title, 95),
      canSend: canSend,
    );
    final entries = newestFirst
        .take(20)
        .map(
          (entry) => (
            outgoing: entry.outgoing,
            text: _chatPreview(entry.text, 384),
            error: entry.error == null ? null : _chatPreview(entry.error!, 128),
          ),
        )
        .toList()
        .reversed
        .toList();
    if (header == _chatHeader && listEquals(entries, _chatEntries)) return;
    _chatHeader = header;
    _chatEntries = entries;
    _send({
      'type': 'agent.chat.begin',
      'scope': scope,
      'title': header.title,
      'canSend': canSend,
    });
    for (final entry in entries) {
      _send({
        'type': 'agent.chat.entry',
        'outgoing': entry.outgoing,
        'text': entry.text,
        'error': ?entry.error,
      });
    }
    _send({'type': 'agent.chat.end'});
  }

  static String _chatPreview(String text, int limit) {
    final preview = StringBuffer();
    var bytes = 0;
    var beforeEllipsis = 0;
    for (final rune in text.runes) {
      final width = rune < 0x80
          ? 1
          : rune < 0x800
          ? 2
          : rune < 0x10000
          ? 3
          : 4;
      bytes += width;
      if (bytes > limit) {
        return '${preview.toString().substring(0, beforeEllipsis)}…';
      }
      preview.writeCharCode(rune < 32 && rune != 10 && rune != 9 ? 32 : rune);
      if (bytes <= limit - 3) beforeEllipsis = preview.length;
    }
    return preview.toString();
  }

  Future<String?> startVoiceSession({
    required String agentName,
    String state = 'listening',
  }) async {
    final target = device;
    if (_disposed || !connected || target == null) return 'offline';
    if (!(_voiceSessionAck?.isCompleted ?? true)) {
      _voiceSessionAck!.complete('superseded');
    }
    final ack = Completer<String?>();
    _voiceSessionAck = ack;
    _send({
      'type': 'voice.session.start',
      'agentName': agentName,
      'state': state,
    });
    final error = await ack.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () => 'timeout',
    );
    if (error != null) return error;
    final opened = await _ensureAudioSocket(target);
    if (!opened) {
      stopVoiceSession();
      return 'audio_socket_failed';
    }
    return null;
  }

  Future<bool> _ensureAudioSocket(LanDevice target) async {
    if (_audioSocket != null) return true;
    final client = _client;
    if (client == null || !connected) return false;
    final generation = _generation;
    try {
      final socket = await WebSocket.connect(
        Uri(
          scheme: 'wss',
          host: target.address,
          port: target.port,
          path: '/api/v1/audio',
        ).toString(),
        customClient: client,
        compression: CompressionOptions.compressionOff,
      );
      if (_disposed || generation != _generation || !connected) {
        await socket.close();
        return false;
      }
      _audioSocket = socket;
      socket.listen(
        (message) {
          if (message is Uint8List) {
            _voiceUplink.add(message);
          } else if (message is List<int>) {
            _voiceUplink.add(Uint8List.fromList(message));
          }
        },
        onError: (_) {
          if (identical(_audioSocket, socket)) {
            _audioSocket = null;
            if (_voiceUplink.hasListener && !_voiceUplink.isClosed) {
              _voiceUplink.addError(StateError('audio_socket_closed'));
            }
          }
        },
        onDone: () {
          if (identical(_audioSocket, socket)) {
            _audioSocket = null;
            if (_voiceUplink.hasListener && !_voiceUplink.isClosed) {
              _voiceUplink.addError(StateError('audio_socket_closed'));
            }
          }
        },
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  void sendVoiceState({
    required String state,
    String? micMode,
    String? agentName,
    String? subtitle,
  }) {
    if (_disposed || !connected) return;
    final clipped = subtitle == null
        ? null
        : (subtitle.length > 260 ? '${subtitle.substring(0, 260)}…' : subtitle);
    _send({
      'type': 'voice.state',
      'state': state,
      'micMode': ?micMode,
      'agentName': ?agentName,
      'subtitle': ?clipped,
    });
  }

  void sendVoiceDownlinkPcm(Uint8List pcmBytes) {
    final socket = _audioSocket;
    if (_disposed || !connected || socket == null || pcmBytes.isEmpty) return;
    try {
      socket.add(pcmBytes);
    } catch (_) {
      if (identical(_audioSocket, socket)) _audioSocket = null;
    }
  }

  void stopVoiceSession() {
    unawaited(_audioSocket?.close());
    _audioSocket = null;
    if (connected) {
      _send({'type': 'voice.session.stop'});
    }
  }

  Future<({Uint8List bytes, int width, int height})?> captureCameraSnapshot() async {
    final target = device;
    final client = _client;
    if (_disposed || !connected || target == null || client == null) {
      return null;
    }
    try {
      final request = await client
          .getUrl(
            Uri(
              scheme: 'https',
              host: target.address,
              port: target.port,
              path: '/api/v1/camera/snapshot',
            ),
          )
          .timeout(const Duration(seconds: 6));
      final response = await request.close().timeout(const Duration(seconds: 10));
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        return null;
      }
      final bytes = await consolidateHttpClientResponseBytes(response);
      if (bytes.isEmpty) return null;
      final width = int.tryParse(response.headers.value('x-image-width') ?? '') ?? 0;
      final height = int.tryParse(response.headers.value('x-image-height') ?? '') ?? 0;
      return (bytes: bytes, width: width, height: height);
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _stopAutoScan();
    _close();
    final hosted = _hostedFirmwareUpdate;
    _hostedFirmwareUpdate = null;
    hosted?.dispose();
    unawaited(_voiceUplink.close());
    unawaited(_voiceActions.close());
    super.dispose();
  }
}
