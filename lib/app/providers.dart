/*
 * @Description: 集中创建并注入应用级状态管理对象。
 */

import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../core/app_info/app_update_provider.dart';
import '../core/app_info/package_info_provider.dart';
import '../core/l10n/language_provider.dart';
import '../core/layout/split_view_provider.dart';
import '../core/storage/preferences.dart';
import '../core/theme/provider.dart';
import '../core/window/provider.dart';
import '../features/account/state/provider.dart';
import '../features/assistant/data/agent_storage.dart';
import '../features/assistant/data/credential_store.dart';
import '../features/assistant/data/settings_tool_handler.dart';
import '../features/assistant/state/agent_workspace_provider.dart';
import '../features/assistant/state/provider.dart';
import '../features/devices/data/pairing_store.dart';
import '../features/devices/state/lan_connection_manager.dart';
import '../features/devices/state/manager_provider.dart';
import '../features/speech/data/lan_device_audio_bridge.dart';
import '../features/speech/data/speech_audio_output.dart';
import '../features/speech/data/speech_engine.dart';
import '../features/speech/data/speech_model_store.dart';
import '../features/speech/state/speech_provider.dart';
import 'device_connection_coordinator.dart';
import 'navigation/provider.dart';
import 'shell/state/provider.dart';

class AppProviders extends StatefulWidget {
  const AppProviders({
    super.key,
    required this.child,
    required this.preferences,
  });

  final Widget child;
  final AppPreferences preferences;

  @override
  State<AppProviders> createState() => _AppProvidersState();
}

class _AppProvidersState extends State<AppProviders>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final AgentStorage _storage = AgentStorage();
  AiWorkspaceProvider? _workspaces;
  Future<bool> _flushApp() async {
    try {
      await _workspaces?.flush();
      return await widget.preferences.flush();
    } catch (error) {
      debugPrint('Cannot save agent data: $error');
      return false;
    }
  }

  late final ThemeProvider _theme = ThemeProvider(
    vsync: this,
    preferences: widget.preferences,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    didChangeAccessibilityFeatures();
  }

  @override
  void didChangeAccessibilityFeatures() {
    _theme.setDisableAnimations(
      WidgetsBinding
          .instance
          .platformDispatcher
          .accessibilityFeatures
          .disableAnimations,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      unawaited(_flushApp());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _theme.dispose();
    unawaited(_flushApp().whenComplete(_storage.close));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 应用级状态统一从这里注入，避免各页面分散创建 Provider。
    // 排序大致按作用域从基础设施到业务状态排列，后续新增全局状态也优先放在这里。
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: widget.preferences),
        ChangeNotifierProvider.value(value: _theme),
        ChangeNotifierProvider(
          create: (_) => WindowProvider(beforeClose: _flushApp),
        ),
        ChangeNotifierProvider(create: (_) => AppNavigationProvider()),
        ChangeNotifierProvider(
          create: (_) => SplitViewProvider(preferences: widget.preferences),
        ),
        ChangeNotifierProvider(
          create: (_) => LanguageProvider(preferences: widget.preferences),
        ),
        ChangeNotifierProvider(create: (_) => PackageInfoProvider()),
        ChangeNotifierProvider(
          lazy: false,
          create: (context) =>
              AppUpdateProvider(context.read<PackageInfoProvider>()),
        ),
        ChangeNotifierProvider(
          create: (_) => AppShellProvider(preferences: widget.preferences),
        ),
        ChangeNotifierProvider(
          lazy: false,
          create: (context) => AiAssistantProvider(
            preferences: widget.preferences,
            storage: _storage,
            credentialStore: const SecureAiCredentialStore(),
            settings: SettingsToolHandler(
              preferences: widget.preferences,
              theme: context.read<ThemeProvider>(),
              language: context.read<LanguageProvider>(),
              shell: context.read<AppShellProvider>(),
              splitView: context.read<SplitViewProvider>(),
            ),
          ),
        ),
        ChangeNotifierProvider(
          lazy: false,
          create: (context) => _workspaces = AiWorkspaceProvider(
            context.read<AiAssistantProvider>(),
          ),
        ),
        if (Platform.isWindows)
          ChangeNotifierProvider(
            lazy: false,
            create: (_) {
              final speech = SpeechProvider(
                store: SpeechModelStore(),
                engine: const SpeechEngine(),
                output: const WindowsSpeechAudioOutput(),
              );
              unawaited(speech.load());
              return speech;
            },
          ),
        ChangeNotifierProvider(
          create: (_) => DeviceManagerProvider(preferences: widget.preferences),
        ),
        ChangeNotifierProvider(
          create: (context) {
            final devices = context.read<DeviceManagerProvider>();
            final pairingStore = SecureDevicePairingStore();
            final manager = LanConnectionManager(
              pairingStore: pairingStore,
              clientIdProvider: pairingStore.getClientId,
            );
            LanDeviceAudioBridge.instance.attachManager(manager, devices);
            _workspaces?.attachDeviceManager(manager, devices);
            unawaited(
              manager.restorePairings(
                devices.addedDevices.map(devices.lanDevice).whereType(),
              ),
            );
            return manager;
          },
          lazy: false,
        ),
        Provider(
          lazy: false,
          create: (context) => DeviceConnectionCoordinator(
            manager: context.read<LanConnectionManager>(),
            devices: context.read<DeviceManagerProvider>(),
            navigation: context.read<AppNavigationProvider>(),
          ),
          dispose: (_, coordinator) => coordinator.dispose(),
        ),
        ChangeNotifierProvider(
          lazy: false,
          create: (_) => AccountProvider.production()..restore(),
        ),
      ],
      child: widget.child,
    );
  }
}
