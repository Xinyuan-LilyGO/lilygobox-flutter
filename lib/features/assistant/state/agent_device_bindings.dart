/*
 * @Description: 为所有智能体提供在线硬件设备状态查询（含已配对设备列表）与硬件控制工具。
 */

part of 'agent_workspace_provider.dart';

extension AiWorkspaceDeviceTools on AiWorkspaceProvider {
  void attachDeviceConnection(
    LanConnection connection, [
    DeviceManagerProvider? deviceManager,
  ]) {
    _deviceManager = deviceManager;
    if (identical(connection, _deviceConnection)) return;
    _detachDeviceChat();
    _deviceConnection = connection;
    connection.onAgentChatText = _receiveDeviceChat;
    connection.addListener(_scheduleDeviceChat);
    addListener(_scheduleDeviceChat);
    main.addListener(_scheduleDeviceChat);
    _scheduleDeviceChat();
  }

  void _detachDeviceChat() {
    final connection = _deviceConnection;
    if (connection == null) return;
    connection.onAgentChatText = null;
    connection.removeListener(_scheduleDeviceChat);
    removeListener(_scheduleDeviceChat);
    main.removeListener(_scheduleDeviceChat);
    _deviceChatTimer?.cancel();
    _deviceChatTimer = null;
    _deviceConnection = null;
  }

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
    final connection = _deviceConnection;
    if (connection == null ||
        !connection.connected ||
        !connection.agentChatSupported) {
      return;
    }
    _deviceChatTimer ??= Timer(const Duration(milliseconds: 100), () {
      _deviceChatTimer = null;
      final device = connection.device;
      if (!connection.connected || device == null) return;
      final target = _deviceChatTarget(device.id);
      final messages = target?.assistant.messages ?? const <AiMessage>[];
      final language = main.workspacePreferences.stringValue('language', 'auto');
      final code = language == 'auto' ? PlatformDispatcher.instance.locale.languageCode : language;
      final l10n = lookupAppLocalizations(Locale(code == 'zh' ? 'zh' : 'en'));
      connection.publishAgentChat(
        scope: target?.scope ?? '',
        title: target?.title ?? '',
        canSend: target != null && _canSendDeviceChat(target.assistant),
        newestFirst: _deviceChatEntries(messages, target?.assistant, l10n),
      );
    });
  }

  /// 倒序同步用户文字，以及智能体回复中的台词和终态。
  Iterable<DeviceChatEntry> _deviceChatEntries(List<AiMessage> messages,
      AiAssistantProvider? assistant, AppLocalizations l10n) sync* {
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
      if (message.role != 'assistant' || assistant.isActiveReply(message.id)) continue;
      final error = message.requestError;
      final failed = error != null || message.status == AiResponseStatus.failed;
      final spoken = parseSpeechReply(message.content).speech;
      if (!failed &&
          spoken == null &&
          message.status == AiResponseStatus.stopped) {
        yield (outgoing: false, text: l10n.aiResponseStopped, error: null);
      }
      if (spoken != null || failed) {
        yield (outgoing: false, text: spoken ?? '',
          error: error != null ? _deviceReplyError(l10n, error) : failed ? l10n.aiTurnFailed : null);
      }
    }
  }

  /// 只同步失败类别与 HTTP 状态码；恢复的旧会话可能只保存了错误字符串。
  String _deviceReplyError(AppLocalizations l10n, Object error) {
    final savedStatus = RegExp(r'\bHTTP\s+([45]\d\d)\b', caseSensitive: false);
    final status = (error is AiRequestException ? error.statusCode : null) ??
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

  Future<Map<String, Object?>> _executeDeviceTool(
    String sourceId,
    String name,
    Map<String, Object?> args,
  ) async {
    final conn = _deviceConnection;
    final onlineDev = conn != null && conn.connected ? conn.device : null;

    if (name == 'get_device_state') {
      final pairedIds = _deviceManager?.addedDevices ?? const <String>[];
      final pairedDevices = <Map<String, Object?>>[
        for (final id in pairedIds)
          {
            'id': id,
            'name': _deviceManager!.displayName(id),
            'model': ?_deviceManager!.lanDevice(id)?.model,
            'connected': onlineDev?.id == id,
          },
      ];
      if (onlineDev == null) {
        return {
          'ok': true,
          'connected': false,
          'connectedDevice': null,
          'pairedDevices': pairedDevices,
        };
      }
      final state = conn!.controlStateFor(onlineDev.id);
      final battery = state?.battery;
      return {
        'ok': true,
        'connected': true,
        'connectedDevice': {
          'deviceId': onlineDev.id,
          'deviceName': onlineDev.name,
          'model': onlineDev.model,
          'modelVersion': onlineDev.modelVersion,
          'controls': state == null
              ? null
              : {
                  'screenEnabled': state.enabled(
                    DeviceControlField.screenEnabled,
                  ),
                  'brightness': state.number(DeviceControlField.brightness),
                  'rotation': state.number(DeviceControlField.rotation),
                  'lockTimeoutSeconds':
                      state.values[DeviceControlField.lockTimeoutSeconds],
                  'soundEnabled': state.enabled(
                    DeviceControlField.soundEnabled,
                  ),
                  'volume': state.number(DeviceControlField.volume),
                  'hapticEnabled': state.enabled(
                    DeviceControlField.hapticEnabled,
                  ),
                  'hapticStrength': state.number(
                    DeviceControlField.hapticStrength,
                  ),
                },
          'battery': battery == null
              ? null
              : {
                  'percent': battery.percent,
                  'charging': battery.charging,
                  'full': battery.full,
                },
        },
        'pairedDevices': pairedDevices,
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
        if (!await conn.saveControl(field, page)) {
          return const {
            'ok': false,
            'error': 'The connected device could not open the requested page.',
          };
        }
        return {
          'ok': true,
          'deviceId': onlineDev.id,
          'deviceName': onlineDev.name,
          'page': page,
        };
      case 'set_device_screen':
        applyField(DeviceControlField.screenEnabled, args['enabled']);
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

final _deviceControlTools = <Map<String, Object?>>[
  _tool(
    'get_device_state',
    'Read currently connected hardware device state (controls, battery, model) and the paired devices list with online status.',
    const {},
    const [],
  ),
  _tool(
    'open_device_page',
    'Open a top-level page or app on the connected device screen. This does '
        'not automatically run sub-page tests or connection-disrupting actions '
        'such as disabling Wi-Fi, rebooting, shutting down, performing a '
        'factory reset, or installing an OTA update.',
    const {
      'page': {'type': 'string', 'enum': [...allowedDeviceOpenPages]},
    },
    const ['page'],
  ),
  _tool(
    'set_device_screen',
    'Control the connected device screen power, brightness (10-100), rotation (0/90/180/270), or auto-lock timeout seconds (15, 30, 60, 120, 300, 600, or 0 for never).',
    const {
      'enabled': {'type': 'boolean'},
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
      'soundEnabled': {'type': 'boolean'},
      'volume': {'type': 'integer', 'minimum': 0, 'maximum': 100},
    },
    const [],
  ),
  _tool(
    'set_device_haptic',
    'Control the connected device haptic vibration switch and strength (0-100).',
    const {
      'hapticEnabled': {'type': 'boolean'},
      'hapticStrength': {'type': 'integer', 'minimum': 0, 'maximum': 100},
    },
    const [],
  ),
  _tool(
    'capture_device_camera',
    'Capture a single photo from the connected hardware device camera and attach it to the conversation so you can see what the device sees.',
    const {},
    const [],
  ),
];
