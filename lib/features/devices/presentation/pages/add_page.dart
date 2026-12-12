/*
 * @Description: 在主页内容区自动发现设备，展示连接反馈、重试和连接帮助。
 */

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../app/navigation/provider.dart';
import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/theme/provider.dart';
import '../../../../core/widgets/action_button.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/interaction_decoration.dart';
import '../../../../core/widgets/menu_item_surface.dart';
import '../../../../core/widgets/scroll_edge_fade.dart';
import '../../../../core/widgets/settings/select.dart';
import '../../../../core/widgets/title_bar_icon_button.dart';
import '../../data/ble_provisioning_service.dart';
import '../../data/lan_discovery.dart';
import '../../domain/ble_provisioning_service.dart';
import '../../domain/discovery_service.dart';
import '../../state/ble_provisioning_controller.dart';
import '../../state/discovery_controller.dart';
import '../../state/lan_connection.dart';
import '../../state/lan_connection_manager.dart';
import '../../state/manager_provider.dart';
import '../confirm_repair.dart';
import '../widgets/device_connection_help.dart';
import '../widgets/device_wifi_signal.dart';

class AddDevicePage extends StatefulWidget {
  const AddDevicePage({
    super.key,
    this.active = true,
    this.discoveryService,
    this.bleService,
  });

  final bool active;
  final DeviceDiscoveryService? discoveryService;
  final BleProvisioningService? bleService;

  @override
  State<AddDevicePage> createState() => _AddDevicePageState();
}

class _AddDevicePageState extends State<AddDevicePage> {
  late final DiscoveryController _discovery;
  late final DeviceDiscoveryService _service;
  late final LanConnectionManager? _connections;
  late final DeviceManagerProvider? _deviceManager;
  BleProvisioningController? _ble;
  final _pageFocus = FocusNode();
  final _ssid = TextEditingController();
  final _password = TextEditingController();
  final _pairingPin = TextEditingController();
  bool _pairingPinRequired = false;
  bool _obscurePassword = true;
  bool _ssidEdited = false;
  bool _ssidRequired = false;
  String? _lastConnectedDeviceId;
  String? _provisionedLanDeviceId;
  String? _provisionedPairingToken;

  LanConnection? get _lanSession => _connections == null
      ? (_service is LanConnection ? _service : null)
      : _connections.connectionFor(_discovery.selectedDevice?.id);

  @override
  void initState() {
    super.initState();
    _connections = context.read<LanConnectionManager?>();
    final scanner = _connections == null
        ? context.read<LanConnection?>()
        : _connections.connectionFor('__default__');
    _service = _connections == null
        ? widget.discoveryService ??
              scanner ??
              const UnavailableDeviceDiscoveryService()
        : _ManagedDeviceDiscovery(
            _connections,
            widget.discoveryService ?? scanner,
          );
    _deviceManager = context.read<DeviceManagerProvider?>();
    _discovery = _createDiscovery();
    _discovery.addListener(_connectionChanged);
    _deviceManager?.addListener(_discovery.refreshDevices);
    _connections?.addListener(_sessionChanged);
    if (_service is LanConnection) {
      // 已连接时仍允许进入添加页查找其他设备，不能被旧会话的心跳抢走页面。
      _lastConnectedDeviceId = _service.connected ? _service.device?.id : null;
      _service.addListener(_sessionChanged);
    }
    final bleService =
        widget.bleService ??
        context.read<BleProvisioningService?>() ??
        (defaultTargetPlatform == TargetPlatform.windows
            ? WindowsBleProvisioningService.instance
            : null);
    if (bleService != null) {
      final source = widget.discoveryService ?? scanner;
      _ble = BleProvisioningController(
        service: bleService,
        appIdentity: source is LanConnection
            ? source.appIdentity
            : _connections?.appIdentity ?? scanner?.appIdentity,
      )..addListener(_provisioningChanged);
    }
    // 本轮添加结果独立于实时在线状态，页面重建时也恢复已完成的设备资料。
    final addedId = context.read<AppNavigationProvider?>()?.addedDeviceId;
    final addedDevice = addedId == null
        ? null
        : _deviceManager?.lanDevice(addedId);
    if (addedDevice != null) {
      _discovery.reportConnectionEstablished(addedDevice);
    } else {
      _search();
    }
  }

  @override
  void dispose() {
    _discovery.removeListener(_connectionChanged);
    _deviceManager?.removeListener(_discovery.refreshDevices);
    _connections?.removeListener(_sessionChanged);
    if (_service is LanConnection) {
      _service.removeListener(_sessionChanged);
    }
    _discovery.dispose();
    _ble?.dispose();
    _pageFocus.dispose();
    _ssid.dispose();
    _password.dispose();
    _pairingPin.dispose();
    super.dispose();
  }

  void _goBack() {
    if (_ble case final ble? when ble.selected != null) {
      _clearWifiForm();
      _pageFocus.requestFocus();
      unawaited(ble.leaveDevice());
      return;
    }
    context.read<AppNavigationProvider>().goHome();
  }

  void _search() {
    _provisionedLanDeviceId = null;
    _provisionedPairingToken = null;
    _clearPairingPin();
    unawaited(_discovery.search());
    if (_ble case final ble?) unawaited(ble.discover());
  }

  void _clearPassword() {
    _password.clear();
    _obscurePassword = true;
  }

  void _clearWifiForm() {
    _clearPairingPin();
    _ssid.clear();
    _ssidEdited = false;
    _ssidRequired = false;
    _clearPassword();
  }

  void _clearPairingPin() {
    _pairingPin.clear();
    _pairingPinRequired = false;
  }

  Future<void> _provisioningChanged() async {
    final ble = _ble!;
    final session = _lanSession;
    if (!ble.awaitingApproval && session?.pinRequired != true) {
      _clearPairingPin();
    }
    if (ble.phase == BleProvisioningPhase.done) {
      final handoff = await ble.takeLanHandoff();
      if (!mounted ||
          handoff == null ||
          context.read<AppNavigationProvider>().contentPage !=
              AppPage.addDevice) {
        return;
      }
      final (:device, :pairingToken) = handoff;
      _provisionedLanDeviceId = device.id;
      _provisionedPairingToken = pairingToken;
      _clearPassword();
      _pageFocus.requestFocus();
      await _connectProvisionedDevice(device, pairingToken);
    }
  }

  Future<void> _connectProvisionedDevice(
    LanDevice device,
    String? pairingToken,
  ) => _discovery.connect(
    device,
    connectProvisioned: () => switch (_service) {
      final _ManagedDeviceDiscovery service => service.connectWithToken(
        device,
        pairingToken,
      ),
      final LanConnection service when pairingToken != null =>
        service.connectProvisioned(device, pairingToken),
      _ => _service.connect(device),
    },
  );

  DiscoveryController _createDiscovery() => DiscoveryController(
    service: _service,
    // 使用持久化设备 ID 排除已添加项，离线或名称/IP 变化不影响判断。
    includeDevice: (device) =>
        !(_deviceManager?.addedDevices.contains(device.id) ?? false),
    connectionTimeout: _connections != null || _service is LanConnection
        ? const Duration(seconds: 65)
        : const Duration(seconds: 20),
  );

  void _sessionChanged() {
    // 完成页记录添加结果，后续离线由主页和设备页面展示。
    final session = _lanSession;
    if (session?.pinRequired != true && _ble?.awaitingApproval != true) {
      _clearPairingPin();
    }
    if (_connections != null || session == null) return;
    if (_discovery.phase == DiscoveryPhase.connected) return;
    final connectedDevice = session.connected ? session.device : null;
    final previousId = _lastConnectedDeviceId;
    _lastConnectedDeviceId = connectedDevice?.id;
    if (connectedDevice != null && connectedDevice.id != previousId) {
      _discovery.reportConnectionEstablished(connectedDevice);
    }
  }

  // 成功后立即保存资料，但保留完成页面，等待用户点击返回主页。
  void _connectionChanged() {
    if (_discovery.phase != DiscoveryPhase.connected) return;
    if (_ble case final ble?
        when ble.selected != null ||
            ble.phase == BleProvisioningPhase.discovering) {
      _clearPassword();
      unawaited(ble.leaveDevice());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _discovery.phase != DiscoveryPhase.connected) return;
      final navigation = context.read<AppNavigationProvider>();
      if (navigation.contentPage != AppPage.addDevice) return;
      final device = _discovery.selectedDevice;
      if (device == null) return;
      final manager = context.read<DeviceManagerProvider>();
      if (device is LanDevice) {
        manager.addLanDevice(device);
      } else {
        manager.addDevice(device.name);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>().themeData;
    final l10n = context.l10n;
    return PopScope(
      canPop: !widget.active,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop &&
            widget.active &&
            context.read<AppNavigationProvider>().currentPage ==
                AppPage.addDevice) {
          _goBack();
        }
      },
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): _goBack},
        child: Focus(
          focusNode: _pageFocus,
          autofocus: true,
          child: ClipRRect(
            borderRadius: const BorderRadius.only(topLeft: Radius.circular(10)),
            child: ColoredBox(
              color: theme.secondary,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final inset = constraints.maxWidth < 520 ? 16.0 : 28.0;
                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                        child: Row(
                          children: [
                            AppTooltip(
                              message: l10n.back,
                              child: Semantics(
                                label: l10n.back,
                                button: true,
                                child: TitleBarIconButton(
                                  theme: theme,
                                  backgroundColor: Colors.transparent,
                                  surfaceColor: theme.primary,
                                  hoverColor: theme.primary,
                                  isFocused: true,
                                  icon: Symbols.arrow_back_rounded,
                                  size: 28,
                                  iconSize: 18,
                                  onPressed: _goBack,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                l10n.addDevice,
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w600,
                                  color: theme.textColorPrimary,
                                ),
                              ),
                            ),
                            const DeviceHelpMenu(),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ScrollEdgeFade(
                          backgroundColor: theme.secondary,
                          topFadeHeight: 16,
                          child: LayoutBuilder(
                            builder: (context, body) {
                              return SingleChildScrollView(
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minHeight: body.maxHeight,
                                  ),
                                  child: Padding(
                                    padding: EdgeInsets.fromLTRB(
                                      inset,
                                      24,
                                      inset,
                                      // 补偿顶部标题高度，使主体相对整个内容页居中。
                                      24 +
                                          constraints.maxHeight -
                                          body.maxHeight,
                                    ),
                                    child: Center(
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 400,
                                        ),
                                        child: ListenableBuilder(
                                          listenable: Listenable.merge([
                                            _discovery,
                                            _ble,
                                            _connections,
                                            if (_service is LanConnection)
                                              _service,
                                          ]),
                                          builder: (context, child) {
                                            final ble = _ble;
                                            final device = ble?.selected;
                                            return AnimatedSwitcher(
                                              duration:
                                                  MediaQuery.disableAnimationsOf(
                                                    context,
                                                  )
                                                  ? Duration.zero
                                                  : InteractionDecoration
                                                        .animationDuration,
                                              switchInCurve:
                                                  InteractionDecoration
                                                      .animationCurve,
                                              switchOutCurve:
                                                  InteractionDecoration
                                                      .animationCurve,
                                              layoutBuilder:
                                                  (current, previous) => Stack(
                                                    alignment: Alignment.center,
                                                    children: [
                                                      for (final child
                                                          in previous)
                                                        IgnorePointer(
                                                          child: ExcludeFocus(
                                                            child:
                                                                ExcludeSemantics(
                                                                  child: child,
                                                                ),
                                                          ),
                                                        ),
                                                      ?current,
                                                    ],
                                                  ),
                                              child: KeyedSubtree(
                                                key: ValueKey(device?.address),
                                                child: device == null
                                                    ? _buildContent(theme)
                                                    : _buildWifiContentLogin(
                                                        theme,
                                                        ble!,
                                                        device,
                                                      ),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(AppTheme theme) {
    final l10n = context.l10n;
    final phase = _discovery.phase;
    final browsing =
        phase != DiscoveryPhase.connecting &&
        phase != DiscoveryPhase.connected &&
        phase != DiscoveryPhase.connectionFailed;
    final bleDevices = _ble?.devices ?? const <BleDeviceAdvertisement>[];
    final showDevices =
        browsing && (_discovery.devices.isNotEmpty || bleDevices.isNotEmpty);
    final searching =
        browsing &&
        (_discovery.isSearching ||
            _ble?.phase == BleProvisioningPhase.discovering);
    final selected = _discovery.selectedDevice;
    final session = _lanSession;
    final identityChanged =
        session?.device?.id == selected?.id && session?.identityChanged == true;
    final provisionedOverBle =
        !identityChanged &&
        _provisionedLanDeviceId != null &&
        _provisionedLanDeviceId == selected?.id;
    final awaitingApproval =
        session?.device?.id == selected?.id &&
        session?.phase == LanConnectionPhase.awaitingApproval;
    final pinSession =
        phase == DiscoveryPhase.connecting &&
            awaitingApproval &&
            session?.pinRequired == true
        ? session
        : null;
    final (title, description) = switch (browsing && (showDevices || searching)
        ? DiscoveryPhase.found
        : phase) {
      DiscoveryPhase.empty => (
        l10n.discoveryEmpty,
        l10n.discoveryEmptyDescription,
      ),
      DiscoveryPhase.unavailable => (
        l10n.discoveryUnavailable,
        l10n.discoveryUnavailableDescription,
      ),
      DiscoveryPhase.failed => (
        l10n.discoveryFailed,
        l10n.discoveryFailedDescription,
      ),
      DiscoveryPhase.connecting => (
        l10n.deviceConnecting,
        _discovery.selectedDevice!.name,
      ),
      DiscoveryPhase.connected => (
        l10n.deviceConnectionComplete,
        _discovery.selectedDevice!.name,
      ),
      DiscoveryPhase.connectionFailed => (
        provisionedOverBle
            ? l10n.bleWifiConnectedLanUnreachableTitle
            : l10n.deviceConnectionFailed,
        identityChanged
            ? l10n.lanIdentityChanged
            : provisionedOverBle
            ? l10n.bleWifiConnectedLanUnreachableDescription
            : l10n.deviceConnectionFailedDescription,
      ),
      _ => (l10n.connectYourDevice, l10n.discoveryDescription),
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (phase == DiscoveryPhase.connected) ...[
          Icon(
            Symbols.check_circle_rounded,
            fill: 0,
            size: 56,
            color: theme.baseTertiary,
          ),
          const SizedBox(height: 18),
        ],
        Semantics(
          liveRegion: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: theme.textColorPrimary,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          description,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            height: 1.35,
            color: theme.textColorTertiary,
          ),
        ),
        if (selected is LanDevice &&
            (phase == DiscoveryPhase.connecting ||
                phase == DiscoveryPhase.connected ||
                phase == DiscoveryPhase.connectionFailed)) ...[
          const SizedBox(height: 4),
          Text(
            'MAC ${selected.macAddress}',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: theme.textColorTertiary),
          ),
        ],
        if (phase == DiscoveryPhase.connected && selected is LanDevice) ...[
          const SizedBox(height: 4),
          Text(
            '${l10n.lanModel}: ${selected.model}',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: theme.textColorTertiary),
          ),
          const SizedBox(height: 4),
          Text(
            '${l10n.lanAddress}: ${selected.address}',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: theme.textColorTertiary),
          ),
        ],
        const SizedBox(height: 28),
        if (phase == DiscoveryPhase.connected)
          _action(theme, l10n.backToHome, _goBack),
        if (showDevices) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              l10n.discoveredDevices,
              style: TextStyle(
                fontSize: 13,
                color: theme.textColorSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 10),
          for (final device in _discovery.devices) _deviceRow(theme, device),
          for (final device in bleDevices)
            _discoveryRow(
              theme,
              icon: Symbols.bluetooth_rounded,
              name: _bleName(device),
              detail:
                  '${l10n.bleProvisioning} \u00b7 ${l10n.bleSignal(device.rssi)}',
              trailing: Symbols.chevron_right_rounded,
              onPressed: () {
                _provisionedLanDeviceId = null;
                _provisionedPairingToken = null;
                unawaited(_ble!.connect(device));
              },
            ),
          const SizedBox(height: 16),
        ],
        if (pinSession != null)
          _buildPairingPinForm(
            theme,
            invalidPin: pinSession.invalidPin,
            submitting: pinSession.submittingPin,
            onSubmit: pinSession.submitPairingPin,
            cancelLabel: l10n.cancelConnection,
            onCancel: _search,
          )
        else if (searching || phase == DiscoveryPhase.connecting)
          _busyStatus(
            theme,
            phase == DiscoveryPhase.connecting
                ? awaitingApproval
                      ? l10n.lanConfirmOnDevice
                      : l10n.lanConnectingDescription
                : l10n.searchingDevices,
          ),
        if (browsing && (!searching || showDevices)) ...[
          if (searching) const SizedBox(height: 12),
          _action(theme, l10n.searchAgain, _search),
        ],
        if (phase == DiscoveryPhase.connectionFailed)
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              _action(
                theme,
                l10n.backToHome,
                () => context.read<AppNavigationProvider>().goHome(),
                primary: false,
              ),
              _action(
                theme,
                identityChanged ? l10n.lanRepair : l10n.retryConnection,
                () async {
                  if (identityChanged &&
                      !await confirmDeviceRepair(
                        context,
                        session!,
                        selected!.id,
                      )) {
                    return;
                  }
                  if (!mounted) return;
                  final target = selected!;
                  final token = !identityChanged &&
                          _provisionedLanDeviceId == target.id
                      ? _provisionedPairingToken
                      : null;
                  if (target is LanDevice && token != null) {
                    unawaited(_connectProvisionedDevice(target, token));
                  } else {
                    unawaited(_discovery.connect(target));
                  }
                },
              ),
            ],
          ),
        if (phase == DiscoveryPhase.connecting && pinSession == null) ...[
          const SizedBox(height: 16),
          _action(theme, l10n.cancelConnection, _search, primary: false),
        ],
        if ((!showDevices && !searching && phase == DiscoveryPhase.failed) ||
            phase == DiscoveryPhase.connectionFailed)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _action(
              theme,
              l10n.deviceConnectionTroubleshooting,
              () => showDeviceConnectionHelp(context),
              primary: false,
              transparent: true,
            ),
          ),
      ],
    );
  }

  String _bleName(BleDeviceAdvertisement device) =>
      device.name.isEmpty ? context.l10n.bleUnnamedDevice : device.name;

  Widget _buildWifiContentLogin(
    AppTheme theme,
    BleProvisioningController ble,
    BleDeviceAdvertisement device,
  ) {
    final l10n = context.l10n;
    final phase = ble.phase;
    if (ble.awaitingApproval) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _wifiHeader(theme, ble, device, null, showRefresh: false),
          _buildPairingPinForm(
            theme,
            invalidPin: ble.invalidPin,
            submitting: ble.submittingPin,
            onSubmit: (pin) => unawaited(ble.submitPairingPin(pin)),
            cancelLabel: l10n.blePreviousStep,
            onCancel: _goBack,
          ),
        ],
      );
    }
    final networks = ble.networks;
    final canConnect = phase == BleProvisioningPhase.networks;
    final busy = !canConnect && phase != BleProvisioningPhase.devices;
    final status = switch (ble.error) {
      BleProvisioningError.rejected => l10n.bleProvisioningRejected,
      BleProvisioningError.connection => l10n.bleConnectionFailed,
      BleProvisioningError.scan => l10n.bleWifiScanFailed,
      BleProvisioningError.wifi => l10n.bleWifiFailed,
      _ => switch (phase) {
        BleProvisioningPhase.connectingBle => l10n.deviceConnecting,
        BleProvisioningPhase.scanningWifi => l10n.bleWifiScanning,
        BleProvisioningPhase.provisioning => l10n.bleWifiConnecting,
        BleProvisioningPhase.done => l10n.lanConnectingDescription,
        _ => networks.isEmpty ? l10n.bleNoNetworks : l10n.bleWifiSelect,
      },
    };

    if (busy || networks.isEmpty) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _wifiHeader(
            theme,
            ble,
            device,
            busy ? null : status,
            showRefresh: false,
          ),
          const SizedBox(height: 16),
          if (busy)
            _busyStatus(theme, status)
          else if (phase == BleProvisioningPhase.devices)
            Align(
              alignment: Alignment.center,
              child: _action(theme, l10n.retryConnection, () {
                _clearWifiForm();
                unawaited(ble.retryDevice());
              }),
            )
          else
            Align(
              alignment: Alignment.center,
              child: _refreshAction(theme, ble),
            ),
        ],
      );
    }

    final matched = networks.cast<BleWifiAccessPoint?>().firstWhere(
      (network) => network!.ssid == _ssid.text,
      orElse: () => null,
    );
    if (!_ssidEdited && _ssid.text.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _ssidEdited || _ssid.text.isNotEmpty) return;
        _ssid.text = networks.first.ssid;
        setState(() {});
      });
    }

    void submit() {
      final ssid = _ssid.text;
      if (ssid.trim().isEmpty) {
        setState(() {
          _ssidRequired = true;
        });
        return;
      }
      _pageFocus.requestFocus();
      unawaited(ble.provisionSsid(ssid, _password.text));
    }

    InputDecoration inputDecoration(
      IconData icon,
      String hint, {
      Widget? suffix,
    }) => InputDecoration(
      isDense: true,
      hintText: hint,
      hintStyle: TextStyle(color: theme.textColorTertiary),
      filled: true,
      fillColor: theme.settingsSearchBackgroundColor,
      hoverColor: Colors.transparent,
      prefixIcon: Icon(icon, size: 18, color: theme.textColorSecondary),
      suffixIcon: suffix,
      suffixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: AppCornerRadius.full,
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppCornerRadius.full,
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppCornerRadius.full,
        borderSide: BorderSide(color: theme.basePrimary),
      ),
    );

    final select = SettingSelect<String>(
      theme: theme,
      value: _ssid.text,
      dropdownWidth: 400,
      items: [
        for (final network in networks)
          DropdownMenuItem<String>(
            value: network.ssid,
            child: Row(
              children: [
                Icon(
                  deviceWifiIconForRssi(network.rssi, online: true),
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(network.ssid, overflow: TextOverflow.ellipsis),
                ),
                if (network.secure)
                  Icon(Symbols.lock_rounded, size: 16)
                else
                  Text(l10n.bleWifiOpen, style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
      ],
      onChanged: (value) {
        if (value == null) return;
        setState(() {
          _ssid.text = value;
          _ssidEdited = true;
          _ssidRequired = false;
          _clearPassword();
        });
      },
      triggerBuilder: (context, openDropdown) => TextField(
        controller: _ssid,
        onChanged: (value) {
          _ssidEdited = true;
          if (_ssidRequired && value.trim().isNotEmpty) {
            setState(() => _ssidRequired = false);
          }
        },
        style: TextStyle(color: theme.textColorPrimary, fontSize: 13),
        cursorColor: theme.basePrimary,
        decoration: inputDecoration(
          deviceWifiIconForRssi(matched?.rssi ?? -60, online: true),
          l10n.bleWifiSsidHint,
          suffix: Padding(
            padding: const EdgeInsets.all(6),
            child: _inputSuffixButton(
              theme,
              label: l10n.bleWifiSelect,
              icon: Symbols.keyboard_arrow_down_rounded,
              onPressed: openDropdown,
            ),
          ),
        ),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _wifiHeader(theme, ble, device, status, showRefresh: canConnect),
        const SizedBox(height: 24),
        select,
        if (_ssidRequired) _validationText(theme, l10n.bleWifiSsidRequired),
        const SizedBox(height: 12),
        TextField(
          controller: _password,
          obscureText: _obscurePassword,
          onSubmitted: (_) => submit(),
          style: TextStyle(color: theme.textColorPrimary, fontSize: 13),
          cursorColor: theme.basePrimary,
          decoration: inputDecoration(
            Symbols.lock_rounded,
            l10n.bleWifiPasswordHint,
            suffix: Padding(
              padding: const EdgeInsets.all(6),
              child: _inputSuffixButton(
                theme,
                label: _obscurePassword
                    ? l10n.bleShowPassword
                    : l10n.bleHidePassword,
                icon: _obscurePassword
                    ? Symbols.visibility_rounded
                    : Symbols.visibility_off_rounded,
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        _formActions(
          theme,
          l10n.blePreviousStep,
          _goBack,
          l10n.bleWifiJoin,
          submit,
        ),
      ],
    );
  }

  Widget _buildPairingPinForm(
    AppTheme theme, {
    required bool invalidPin,
    required bool submitting,
    required ValueChanged<String> onSubmit,
    required String cancelLabel,
    required VoidCallback onCancel,
  }) {
    final l10n = context.l10n;

    void submitPin() {
      if (submitting) return;
      if (_pairingPin.text.length != 6) {
        setState(() => _pairingPinRequired = true);
        return;
      }
      setState(() => _pairingPinRequired = false);
      onSubmit(_pairingPin.text);
    }

    final error = _pairingPinRequired
        ? l10n.blePairingPinRequired
        : invalidPin
        ? l10n.blePairingPinInvalid
        : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.blePairingPinDescription,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: theme.textColorTertiary),
        ),
        const SizedBox(height: 24),
        Semantics(
          label: l10n.blePairingPinHint,
          child: TextField(
            controller: _pairingPin,
            enabled: !submitting,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            onChanged: (_) {
              if (_pairingPinRequired) {
                setState(() => _pairingPinRequired = false);
              }
            },
            onSubmitted: (_) => submitPin(),
            style: TextStyle(color: theme.textColorPrimary, fontSize: 13),
            cursorColor: theme.basePrimary,
            decoration: InputDecoration(
              isDense: true,
              hintText: l10n.blePairingPinHint,
              hintStyle: TextStyle(color: theme.textColorTertiary),
              filled: true,
              fillColor: theme.settingsSearchBackgroundColor,
              hoverColor: Colors.transparent,
              prefixIcon: Icon(
                Symbols.pin_rounded,
                size: 18,
                color: theme.textColorSecondary,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: AppCornerRadius.full,
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: AppCornerRadius.full,
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: AppCornerRadius.full,
                borderSide: BorderSide(color: theme.basePrimary),
              ),
            ),
          ),
        ),
        if (error != null) _validationText(theme, error),
        const SizedBox(height: 20),
        if (submitting) ...[
          _busyStatus(theme, l10n.blePairingVerifying),
          const SizedBox(height: 16),
          Center(child: _action(theme, cancelLabel, onCancel, primary: false)),
        ],
        if (!submitting)
          _formActions(
            theme,
            cancelLabel,
            onCancel,
            l10n.blePairingConfirm,
            submitPin,
          ),
      ],
    );
  }

  Widget _formActions(
    AppTheme theme,
    String cancelLabel,
    VoidCallback cancel,
    String submitLabel,
    VoidCallback submit,
  ) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    runSpacing: 8,
    children: [
      _action(theme, cancelLabel, cancel, primary: false),
      _action(theme, submitLabel, submit),
    ],
  );

  Widget _wifiHeader(
    AppTheme theme,
    BleProvisioningController ble,
    BleDeviceAdvertisement device,
    String? status, {
    required bool showRefresh,
  }) => Column(
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Symbols.bluetooth_rounded, color: theme.baseTertiary),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              ble.info?.name ?? _bleName(device),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: theme.textColorPrimary,
              ),
            ),
          ),
          if (showRefresh) ...[
            const SizedBox(width: 8),
            _refreshIconButton(theme, ble),
          ],
        ],
      ),
      const SizedBox(height: 4),
      if (status case final text?)
        Semantics(
          liveRegion: true,
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: theme.textColorTertiary),
          ),
        ),
    ],
  );

  Widget _validationText(AppTheme theme, String text) => Padding(
    padding: const EdgeInsets.only(top: 6, left: 12),
    child: Semantics(
      liveRegion: true,
      child: Text(
        text,
        style: TextStyle(fontSize: 13, color: theme.materialColors.error),
      ),
    ),
  );

  Widget _refreshIconButton(AppTheme theme, BleProvisioningController ble) =>
      AppTooltip(
        message: context.l10n.refresh,
        child: Semantics(
          label: context.l10n.refresh,
          button: true,
          child: TitleBarIconButton(
            theme: theme,
            backgroundColor: Colors.transparent,
            surfaceColor: theme.primary,
            hoverColor: theme.primary,
            isFocused: true,
            icon: Symbols.refresh_rounded,
            size: 28,
            iconSize: 18,
            onPressed: () {
              _clearWifiForm();
              unawaited(ble.refreshWifi());
            },
          ),
        ),
      );

  Widget _refreshAction(AppTheme theme, BleProvisioningController ble) =>
      AppTooltip(
        message: context.l10n.refresh,
        child: _action(theme, context.l10n.refresh, () {
          _clearWifiForm();
          unawaited(ble.refreshWifi());
        }, primary: false),
      );

  Widget _inputSuffixButton(
    AppTheme theme, {
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
  }) => AppTooltip(
    message: label,
    child: Semantics(
      label: label,
      button: true,
      enabled: onPressed != null,
      child: MenuItemSurface(
        theme: theme,
        onPressed: onPressed,
        borderRadius: AppCornerRadius.actionButton,
        child: SizedBox(
          width: 24,
          height: 24,
          child: Icon(icon, size: 16, color: theme.textColorSecondary),
        ),
      ),
    ),
  );

  Widget _busyStatus(
    AppTheme theme,
    String message, {
    MainAxisAlignment alignment = MainAxisAlignment.center,
    double fontSize = 13,
  }) => Semantics(
    liveRegion: true,
    child: Row(
      mainAxisAlignment: alignment,
      children: [
        SizedBox.square(
          dimension: 16,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            value: MediaQuery.disableAnimationsOf(context) ? 0.75 : null,
            color: theme.baseTertiary,
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            message,
            textAlign: alignment == MainAxisAlignment.center
                ? TextAlign.center
                : TextAlign.start,
            style: TextStyle(
              fontSize: fontSize,
              color: theme.textColorTertiary,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _deviceRow(AppTheme theme, DiscoveredDevice device) => _discoveryRow(
    theme,
    icon: Symbols.signal_wifi_4_bar,
    name: device.name,
    detail: device is LanDevice
        ? 'MAC ${device.macAddress}'
        : context.l10n.tapToConnect,
    trailing: Symbols.chevron_right_rounded,
    onPressed: () {
      if (_ble case final ble?
          when ble.phase == BleProvisioningPhase.discovering) {
        unawaited(ble.leaveDevice());
      }
      unawaited(_discovery.connect(device));
    },
  );

  Widget _discoveryRow(
    AppTheme theme, {
    required IconData icon,
    required String name,
    required String detail,
    required VoidCallback? onPressed,
    IconData? trailing,
    bool selected = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Semantics(
      button: true,
      enabled: onPressed != null,
      child: MenuItemSurface(
        theme: theme,
        backgroundColor: theme.primary,
        // 列表位于二级背景上，悬停仍需与列表外的灰色区域区分。
        hoverColor: theme.secondaryTextHoverColor,
        borderRadius: AppCornerRadius.settingsPanel,
        isSelected: selected,
        disableWhenSelected: false,
        onPressed: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(icon, size: 26, color: theme.baseTertiary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: theme.textColorPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      style: TextStyle(
                        fontSize: 13,
                        color: theme.textColorTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                Icon(trailing, size: 20, color: theme.baseTertiary),
              ],
            ],
          ),
        ),
      ),
    ),
  );

  Widget _action(
    AppTheme theme,
    String label,
    VoidCallback onPressed, {
    bool primary = true,
    bool transparent = false,
  }) => AppActionButton(
    theme: theme,
    label: label,
    onPressed: onPressed,
    primary: primary,
    backgroundColor: transparent ? Colors.transparent : null,
    hoverColor: transparent ? theme.settingsControlBackgroundColor : null,
    fontSize: 14,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
  );
}

class _ManagedDeviceDiscovery implements DeviceDiscoveryService {
  _ManagedDeviceDiscovery(this.manager, this.source);

  final LanConnectionManager manager;
  final DeviceDiscoveryService? source;
  LanConnection? _pendingConnection;

  @override
  Stream<DiscoveredDevice> discover() =>
      source?.discover() ?? const LanDiscovery().discover();

  @override
  Future<bool> connect(DiscoveredDevice device) async {
    if (device is LanDevice) return connectWithToken(device, null);
    return await source?.connect(device) ?? false;
  }

  Future<bool> connectWithToken(LanDevice device, String? pairingToken) async {
    final connection = manager.ensureConnectionFor(device.id);
    manager.setActiveDevice(device.id);
    if (connection.connected) return true;
    _pendingConnection = connection;
    try {
      return await (pairingToken == null
          ? connection.connect(device)
          : connection.connectProvisioned(device, pairingToken));
    } finally {
      if (identical(_pendingConnection, connection)) _pendingConnection = null;
    }
  }

  @override
  Future<void> cancelConnection() async {
    final connection = _pendingConnection;
    if (connection != null) {
      _pendingConnection = null;
      await connection.cancelConnection();
    } else if (source is! LanConnection) {
      await source?.cancelConnection();
    }
  }
}
