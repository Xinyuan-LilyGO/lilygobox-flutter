/*
 * @Description: 为所有智能体提供在线硬件设备状态查询（含已配对设备列表）与硬件控制工具。
 */

part of 'agent_workspace_provider.dart';

extension AiWorkspaceDeviceTools on AiWorkspaceProvider {
  void attachDeviceManager(
    LanConnectionManager manager, [
    DeviceManagerProvider? deviceManager,
  ]) {
    _deviceManager = deviceManager ?? _deviceManager;
    if (identical(manager, _deviceConnectionManager)) return;
    _detachDeviceChat();
    _deviceConnectionManager = manager;
    manager.addListener(_syncDeviceChatConnections);
    addListener(_scheduleDeviceChat);
    main.addListener(_scheduleDeviceChat);
    _syncDeviceChatConnections();
  }

  void attachDeviceConnection(
    LanConnection connection, [
    DeviceManagerProvider? deviceManager,
  ]) {
    _deviceManager = deviceManager ?? _deviceManager;
    if (_deviceConnectionManager != null) return;
    if (identical(connection, _deviceConnection)) return;
    _detachDeviceChat();
    _deviceConnection = connection;
    _deviceChatConnections.add(connection);
    connection.onAgentChatText = _onDeviceChatText;
    connection.addListener(_scheduleDeviceChat);
    addListener(_scheduleDeviceChat);
    main.addListener(_scheduleDeviceChat);
    _scheduleDeviceChat();
  }

  void _detachDeviceChat() {
    _deviceConnectionManager?.removeListener(_syncDeviceChatConnections);
    _deviceConnection?.removeListener(_scheduleDeviceChat);
    for (final connection in _deviceChatConnections) {
      if (identical(connection.onAgentChatText, _onDeviceChatText)) {
        connection.onAgentChatText = null;
      }
    }
    _deviceChatConnections.clear();
    removeListener(_scheduleDeviceChat);
    main.removeListener(_scheduleDeviceChat);
    _deviceChatTimer?.cancel();
    _deviceChatTimer = null;
    _deviceConnection = null;
    _deviceConnectionManager = null;
  }

  void _syncDeviceChatConnections() {
    final connections = _deviceConnectionManager!.connections.toSet();
    for (final connection in _deviceChatConnections.difference(connections)) {
      if (identical(connection.onAgentChatText, _onDeviceChatText)) {
        connection.onAgentChatText = null;
      }
      _deviceChatConnections.remove(connection);
    }
    for (final connection in connections.difference(_deviceChatConnections)) {
      connection.onAgentChatText = _onDeviceChatText;
      _deviceChatConnections.add(connection);
    }
    _scheduleDeviceChat();
  }

  List<LanConnection> get _connectedDeviceConnections =>
      _deviceConnectionManager?.connectedConnections ??
      [
        if (_deviceConnection case final connection? when connection.connected)
          connection,
      ];

  /// 麦克风决定板端输入的目标；只配置扬声器时，聊天跟随扬声器。
  ({String scope, String title, AiAssistantProvider assistant})?
  _deviceChatTarget(String deviceId) {
    if (_disposed || _restoring || restoreFailed) return null;
    final hardware = lanDeviceAudioId(deviceId);
    for (final kind in [
      SpeechModelKind.recognition,
      SpeechModelKind.synthesis,
    ]) {
      for (final session in _sessions) {
        if (!session.closed &&
            session.assistant.speechBindings.hardwareIdFor(kind) == hardware) {
          return (
            scope: session.id,
            title: session.title,
            assistant: session.assistant,
          );
        }
      }
      if (main.speechBindings.hardwareIdFor(kind) == hardware) {
        return (scope: 'main', title: '', assistant: main);
      }
    }
    return null;
  }

  bool _canSendDeviceChat(AiAssistantProvider assistant) =>
      !assistant.busy &&
      assistant.canSendMessage &&
      assistant.hasApiKey &&
      assistant.canSendImageHistory;

  void _scheduleDeviceChat() {
    if (_disposed || _connectedDeviceConnections.isEmpty) return;
    _deviceChatTimer ??= Timer(const Duration(milliseconds: 100), () {
      _deviceChatTimer = null;
      if (_disposed) return;
      final l10n = _workspaceLocalizations;
      for (final connection in _connectedDeviceConnections) {
        final device = connection.device;
        if (device == null || !connection.agentChatSupported) continue;
        final target = _deviceChatTarget(device.id);
        final messages = target?.assistant.messages ?? const <AiMessage>[];
        connection.publishAgentChat(
          scope: target?.scope ?? '',
          title: target?.title ?? '',
          canSend: target != null && _canSendDeviceChat(target.assistant),
          newestFirst: _deviceChatEntries(messages, target?.assistant, l10n),
        );
      }
    });
  }

  /// 倒序同步用户文字，以及智能体回复中的台词和终态。
  Iterable<DeviceChatEntry> _deviceChatEntries(
    List<AiMessage> messages,
    AiAssistantProvider? assistant,
    AppLocalizations l10n,
  ) sync* {
    if (assistant == null) return;
    for (final message in messages.reversed) {
      if (message.role == 'user' && message.toolName != 'agent_message') {
        final text = message.content.trim();
        final hasImage = message.attachments.isNotEmpty;
        if (text.isNotEmpty || hasImage) {
          final synced = !hasImage
              ? message.content
              : (text.isEmpty
                    ? l10n.agentDeviceImagePlaceholder
                    : '$text ${l10n.agentDeviceImagePlaceholder}');
          yield (outgoing: true, text: synced, error: null);
        }
      }
      if (message.role != 'assistant' || assistant.isActiveReply(message.id)) {
        continue;
      }
      final error = message.requestError;
      final failed = error != null || message.status == AiResponseStatus.failed;
      final spoken = parseSpeechReply(message.content).speech;
      if (!failed &&
          spoken == null &&
          message.status == AiResponseStatus.stopped) {
        yield (outgoing: false, text: l10n.aiResponseStopped, error: null);
      }
      if (spoken != null || failed) {
        yield (
          outgoing: false,
          text: spoken ?? '',
          error: error != null
              ? _deviceReplyError(l10n, error)
              : failed
              ? l10n.aiTurnFailed
              : null,
        );
      }
    }
  }

  /// 只同步失败类别与 HTTP 状态码；恢复的旧会话可能只保存了错误字符串。
  String _deviceReplyError(AppLocalizations l10n, Object error) {
    final savedStatus = RegExp(r'\bHTTP\s+([45]\d\d)\b', caseSensitive: false);
    final status =
        (error is AiRequestException ? error.statusCode : null) ??
        int.tryParse(savedStatus.firstMatch(error.toString())?.group(1) ?? '');
    if (status != null) return l10n.agentDeviceReplyHttpError(status);
    return l10n.aiTurnFailed;
  }

  bool _receiveDeviceChat(String deviceId, String scope, String text) {
    final target = _deviceChatTarget(deviceId);
    if (target == null ||
        target.scope != scope ||
        !_canSendDeviceChat(target.assistant)) {
      return false;
    }
    final assistant = target.assistant;
    final before = assistant.messages.length;
    unawaited(
      assistant.sendMessage(text).catchError((Object error) {
        debugPrint('Device chat turn failed: $error');
      }),
    );
    return assistant.messages.length > before &&
        assistant.messages[before].role == 'user';
  }

  LanConnection? _deviceToolConnection(String sourceId, String? deviceId) {
    final manager = _deviceConnectionManager;
    if (deviceId != null) {
      return manager != null
          ? manager.connectionFor(deviceId)
          : (_deviceConnection?.device?.id == deviceId
                ? _deviceConnection
                : null);
    }
    if (manager == null) return _deviceConnection;
    final assistant = sourceId == 'main' ? main : find(sourceId)?.assistant;
    if (assistant != null) {
      for (final kind in [
        SpeechModelKind.recognition,
        SpeechModelKind.synthesis,
      ]) {
        final hardwareId = assistant.speechBindings.hardwareIdFor(kind);
        if (hardwareId == null) continue;
        final connection = manager.findByAudioHardwareId(hardwareId);
        if (connection != null && connection.connected) return connection;
      }
    }
    final active = manager.activeConnection;
    if (active != null && active.connected) return active;
    return manager.connectedConnections.firstOrNull;
  }

  Map<String, Object?>? _deviceToolState(LanConnection? connection) {
    final device = connection?.device;
    if (connection == null || !connection.connected || device == null) {
      return null;
    }
    final state = connection.controlStateFor(device.id);
    final battery = state?.battery;
    return {
      'deviceId': device.id,
      'deviceName': device.name,
      'model': device.model,
      'modelVersion': device.modelVersion,
      'controls': state == null
          ? null
          : {
              'screenEnabled': state.enabled(DeviceControlField.screenEnabled),
              'screenUnlocked': state.values[DeviceControlField.screenUnlocked],
              'brightness': state.number(DeviceControlField.brightness),
              'rotation': state.number(DeviceControlField.rotation),
              'lockTimeoutSeconds':
                  state.values[DeviceControlField.lockTimeoutSeconds],
              'soundEnabled': state.enabled(DeviceControlField.soundEnabled),
              'volume': state.number(DeviceControlField.volume),
              'hapticEnabled': state.enabled(DeviceControlField.hapticEnabled),
              'hapticStrength': state.number(DeviceControlField.hapticStrength),
            },
      'battery': battery == null
          ? null
          : {
              'percent': battery.percent,
              'charging': battery.charging,
              'full': battery.full,
            },
    };
  }

  Future<Map<String, Object?>> _executeDeviceTool(
    String sourceId,
    String name,
    Map<String, Object?> args,
  ) async {
    final conn = _deviceToolConnection(sourceId, args['deviceId'] as String?);
    final onlineDev = conn != null && conn.connected ? conn.device : null;

    if (name == 'get_device_state') {
      final assistant = sourceId == 'main' ? main : find(sourceId)?.assistant;
      Map<String, Object?>? audioBinding(SpeechModelKind kind) {
        final hardwareId = assistant?.speechBindings.hardwareIdFor(kind);
        if (hardwareId == null) return null;
        final deviceId = parseLanDeviceAudioId(hardwareId);
        if (deviceId == null) {
          return {'hardwareId': hardwareId, 'kind': 'local'};
        }
        final connection = _deviceToolConnection(sourceId, deviceId);
        return {
          'hardwareId': hardwareId,
          'deviceId': deviceId,
          'deviceName':
              connection?.device?.name ?? _deviceManager?.lanDevice(deviceId)?.name,
          'connected': connection?.connected ?? false,
        };
      }

      final connectedDevices = [
        for (final connection in _connectedDeviceConnections)
          ?_deviceToolState(connection),
      ];
      final connectedIds = connectedDevices
          .map((device) => device['deviceId'])
          .toSet();
      final deviceManager = _deviceManager;
      final pairedDevices = <Map<String, Object?>>[
        if (deviceManager != null)
          for (final id in deviceManager.addedDevices)
            {
              'id': id,
              'name': deviceManager.displayName(id),
              'model': ?deviceManager.lanDevice(id)?.model,
              'connected': connectedIds.contains(id),
            },
      ];
      return {
        'ok': true,
        'connected': connectedDevices.isNotEmpty,
        'connectedDevice': _deviceToolState(conn),
        'connectedDevices': connectedDevices,
        'pairedDevices': pairedDevices,
        'agentAudioBindings': {
          'microphone': audioBinding(SpeechModelKind.recognition),
          'speaker': audioBinding(SpeechModelKind.synthesis),
        },
      };
    }

    if (onlineDev == null || conn == null) {
      return const {
        'ok': false,
        'error': 'No hardware device is currently connected.',
      };
    }

    final updated = <String, Object?>{};
    void applyField(DeviceControlField field, Object? value) {
      if (value == null) return;
      if (!field.accepts(value)) {
        throw FormatException('Invalid ${field.wireName}: $value');
      }
      conn.setControl(field, value);
      updated[field.wireName] = value;
    }

    switch (name) {
      case 'open_device_page':
        final page = args['page'];
        const field = DeviceControlField.openPage;
        if (page is! String || !field.accepts(page)) {
          return const {'ok': false, 'error': 'Unsupported device page.'};
        }
        final opened = await conn.saveControl(field, page);
        final error = conn.lastControlError;
        final alreadyOpen = !opened && error == 'already_open';
        if (!opened && !alreadyOpen) {
          return {
            'ok': false,
            'error': switch (error) {
              'screen_locked' =>
                'The device screen is currently locked or asleep; '
                    'unlock it before opening a page.',
              'unsupported_page' =>
                'This device model does not support opening the requested page.',
              _ =>
                'The connected device could not open the requested page.'
                    '${error == null || error.isEmpty ? '' : ' ($error)'}',
            },
          };
        }
        return {
          'ok': true,
          'deviceId': onlineDev.id,
          'deviceName': onlineDev.name,
          'page': page,
          if (alreadyOpen) 'alreadyOnPage': true,
        };
      case 'set_device_screen':
        applyField(DeviceControlField.screenEnabled, args['enabled']);
        applyField(DeviceControlField.screenUnlocked, args['unlocked']);
        applyField(
          DeviceControlField.brightness,
          (args['brightness'] as num?)?.round(),
        );
        applyField(
          DeviceControlField.rotation,
          (args['rotation'] as num?)?.round(),
        );
        applyField(
          DeviceControlField.lockTimeoutSeconds,
          (args['lockTimeoutSeconds'] as num?)?.round(),
        );
      case 'set_device_audio':
        applyField(DeviceControlField.soundEnabled, args['soundEnabled']);
        applyField(
          DeviceControlField.volume,
          (args['volume'] as num?)?.round(),
        );
      case 'set_device_haptic':
        applyField(DeviceControlField.hapticEnabled, args['hapticEnabled']);
        applyField(
          DeviceControlField.hapticStrength,
          (args['hapticStrength'] as num?)?.round(),
        );
      case 'capture_device_camera':
        final snapshot = await conn.captureCameraSnapshot();
        if (snapshot == null) {
          return const {
            'ok': false,
            'error': 'Failed to capture camera snapshot from connected device.',
          };
        }
        return {
          'ok': true,
          'deviceId': onlineDev.id,
          'deviceName': onlineDev.name,
          'width': snapshot.width,
          'height': snapshot.height,
          '_imageAttachment': AiImageAttachment(
            name: 'device_camera_${DateTime.now().millisecondsSinceEpoch}.jpg',
            bytes: snapshot.bytes,
            mimeType: 'image/jpeg',
          ),
        };
      default:
        throw StateError('Unknown device tool: $name');
    }
    return {
      'ok': true,
      'deviceId': onlineDev.id,
      'deviceName': onlineDev.name,
      'updated': updated,
    };
  }
}

final _voiceListeningTool = _tool(
  'set_voice_listening_mode',
  'Use when the user asks the assistant to stop listening, be quiet, go to '
      'standby or sleep, pause or mute the microphone, or end the voice '
      'conversation. Recognize this intent however it is phrased, including '
      'Chinese, English, or a mix of languages. Use standby for sleep, '
      'ending the voice conversation, or waiting for the wake word; use '
      'paused when the user wants the microphone muted or all listening '
      'stopped. Standby falls back to paused if no wake words are configured. '
      'This only changes microphone listening; the final spoken reply can '
      'still play.',
  {
    'mode': {
      'type': 'string',
      'enum': ['standby', 'paused'],
    },
  },
  ['mode'],
);

const _deviceTargetProperties = <String, Object?>{
  'deviceId': {
    'type': 'string',
    'description': 'Target device ID from get_device_state. If omitted, use '
        'the agent-bound device, active device, or first connected device.',
  },
};

final _deviceControlTools = <Map<String, Object?>>[
  _tool(
    'get_device_state',
    'Read all connected hardware devices (controls, battery, model) and '
        'the paired devices list with online status. connectedDevice is the '
        'selected target.',
    _deviceTargetProperties,
    const [],
  ),
  _tool(
    'open_device_page',
    'Open a top-level page or app on the connected device screen. This does '
        'not automatically run sub-page tests or connection-disrupting actions '
        'such as disabling Wi-Fi, rebooting, shutting down, performing a '
        'factory reset, or installing an OTA update.',
    const {
      ..._deviceTargetProperties,
      'page': {
        'type': 'string',
        'enum': [...allowedDeviceOpenPages],
      },
    },
    const ['page'],
  ),
  _tool(
    'set_device_screen',
    'Control the connected device screen power, lock state (unlocked: true to '
        'unlock the screen), brightness (10-100), rotation (0/90/180/270), or '
        'auto-lock timeout seconds (15, 30, 60, 120, 300, 600, or 0 for never).',
    const {
      ..._deviceTargetProperties,
      'enabled': {'type': 'boolean'},
      'unlocked': {'type': 'boolean'},
      'brightness': {'type': 'integer', 'minimum': 10, 'maximum': 100},
      'rotation': {
        'type': 'integer',
        'enum': [0, 90, 180, 270],
      },
      'lockTimeoutSeconds': {
        'type': 'integer',
        'enum': [15, 30, 60, 120, 300, 600, 0],
      },
    },
    const [],
  ),
  _tool(
    'set_device_audio',
    'Control the connected device mute state (soundEnabled) and speaker volume (0-100). Respect user mute preferences unless the user asks to unmute.',
    const {
      ..._deviceTargetProperties,
      'soundEnabled': {'type': 'boolean'},
      'volume': {'type': 'integer', 'minimum': 0, 'maximum': 100},
    },
    const [],
  ),
  _tool(
    'set_device_haptic',
    'Control the connected device haptic vibration switch and strength (0-100).',
    const {
      ..._deviceTargetProperties,
      'hapticEnabled': {'type': 'boolean'},
      'hapticStrength': {'type': 'integer', 'minimum': 0, 'maximum': 100},
    },
    const [],
  ),
  _tool(
    'capture_device_camera',
    'Capture a single photo from the connected hardware device camera and attach it to the conversation so you can see what the device sees.',
    _deviceTargetProperties,
    const [],
  ),
];
