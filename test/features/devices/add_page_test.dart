/*
 * @Description: 验证整页添加导航、真实结果驱动的连接界面及响应式布局。
 */

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/app/device_connection_coordinator.dart';
import 'package:lilygobox/app/navigation/provider.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/app/shell/widgets/sidebar_account_button.dart';
import 'package:lilygobox/app/widgets/window_page_stack.dart';
import 'package:lilygobox/core/l10n/delegates.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/material_palette.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/core/widgets/action_button.dart';
import 'package:lilygobox/core/widgets/interaction_decoration.dart';
import 'package:lilygobox/core/widgets/menu_item_surface.dart';
import 'package:lilygobox/core/widgets/popup_menu_surface.dart';
import 'package:lilygobox/features/assistant/presentation/pages/task_topology_page.dart';
import 'package:lilygobox/features/assistant/state/agent_workspace_provider.dart';
import 'package:lilygobox/features/devices/data/lan_discovery.dart';
import 'package:lilygobox/features/devices/domain/ble_provisioning_service.dart';
import 'package:lilygobox/features/devices/domain/discovery_service.dart';
import 'package:lilygobox/features/devices/presentation/pages/add_page.dart';
import 'package:lilygobox/features/devices/presentation/widgets/home_device_card.dart';
import 'package:lilygobox/features/devices/state/lan_connection.dart';
import 'package:lilygobox/features/devices/state/lan_connection_manager.dart';
import 'package:lilygobox/features/devices/state/manager_provider.dart';
import 'package:lilygobox/generated/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../assistant/assistant_test_scope.dart';
import 'discovery_test.dart' show TestDiscoveryService, device;
import 'fake_ble_provisioning_service.dart';

class _Session extends LanConnection {
  _Session({super.clientIdProvider});

  final discoveryService = TestDiscoveryService();
  final submittedPins = <String>[];
  bool _pinRejected = false;

  @override
  bool get pinRequired => phase == LanConnectionPhase.awaitingApproval;

  @override
  bool get invalidPin => pinRequired && _pinRejected;

  @override
  void submitPairingPin(String pin) {
    submittedPins.add(pin);
    _pinRejected = false;
    notifyListeners();
  }

  @override
  Stream<LanDevice> discover() => discoveryService.discover().cast<LanDevice>();

  @override
  Future<bool> connect(DiscoveredDevice target) async {
    publish(target as LanDevice, LanConnectionPhase.connecting);
    final result = await discoveryService.connect(target);
    publish(
      target,
      result ? LanConnectionPhase.connected : LanConnectionPhase.failed,
    );
    return result;
  }

  void publish(
    LanDevice target,
    LanConnectionPhase next, {
    bool invalidPin = false,
  }) {
    this.device = target;
    phase = next;
    _pinRejected = invalidPin;
    notifyListeners();
  }
}

class _ProvisionedLanService extends _Session {
  _ProvisionedLanService({required super.clientIdProvider});

  final handoffs = <(LanDevice, String)>[];

  @override
  Future<bool> connectProvisioned(LanDevice device, String pairingToken) async {
    handoffs.add((device, pairingToken));
    publish(device, LanConnectionPhase.connected);
    return true;
  }
}

Finder expectActionStyle(
  WidgetTester tester,
  String label, {
  required bool primary,
  bool transparent = false,
}) {
  final finder = find.widgetWithText(AppActionButton, label);
  final button = tester.widget<AppActionButton>(finder);
  expect(button.primary, primary);
  expect(button.fontSize, 14);
  expect(
    button.padding,
    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
  );
  final surface = tester.widget<MenuItemSurface>(
    find.descendant(of: finder, matching: find.byType(MenuItemSurface)),
  );
  expect(surface.border, isNull);
  expect(
    surface.backgroundColor,
    transparent
        ? Colors.transparent
        : primary
        ? button.theme.basePrimary
        : button.theme.settingsControlBackgroundColor,
  );
  if (transparent) {
    expect(surface.hoverColor, button.theme.settingsControlBackgroundColor);
    final decoration = tester
        .widget<InteractionDecoration>(
          find.descendant(
            of: finder,
            matching: find.byType(InteractionDecoration),
          ),
        )
        .decoration;
    expect(
      (decoration as BoxDecoration).color,
      button.theme.settingsControlBackgroundColor.withValues(alpha: 0),
    );
  }
  return finder;
}

void main() {
  late ThemeProvider theme;
  late AppNavigationProvider navigation;
  late AppShellProvider shell;
  late DeviceManagerProvider devices;

  setUp(() {
    theme = ThemeProvider();
    navigation = AppNavigationProvider();
    shell = AppShellProvider()..openDeviceManagement();
    devices = DeviceManagerProvider();
  });

  tearDown(() {
    theme.dispose();
    navigation.dispose();
    shell.dispose();
    devices.dispose();
  });

  Widget app({Widget? page, String locale = 'zh', double textScale = 1}) =>
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: navigation),
          ChangeNotifierProvider.value(value: shell),
          ChangeNotifierProvider.value(value: devices),
        ],
        child: MaterialApp(
          locale: Locale(locale),
          localizationsDelegates: appLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(
            body: page ?? const Column(children: [WindowPageStack()]),
          ),
        ),
      );

  testWidgets('unified discovery rescans LAN and BLE together', (tester) async {
    final ble = FakeBleProvisioningService();
    addTearDown(ble.close);
    final lan = TestDiscoveryService();
    navigation.setPage(AppPage.addDevice);
    await tester.pumpWidget(
      app(
        locale: 'en',
        page: AddDevicePage(discoveryService: lan, bleService: ble),
      ),
    );
    await tester.pump();
    expect(ble.scans, 1);
    lan.scans.single.add(device);
    ble.emit(bleDevice);
    await tester.pump();
    for (final name in [device.name, bleDevice.name]) {
      expect(
        find.ancestor(
          of: find.text(name),
          matching: find.byType(MenuItemSurface),
        ),
        findsOneWidget,
      );
    }
    expect(find.text('BLE setup · -51 dBm'), findsOneWidget);
    expect(find.text('BLE Wi-Fi Provisioning'), findsNothing);
    expect(
      ModalRoute.of(tester.element(find.byType(AddDevicePage)))!.isCurrent,
      isTrue,
    );
    await tester.tap(find.text('Search again'));
    await tester.pump();
    expect(lan.scans, hasLength(2));
    expect(ble.scans, 2);
    expect(find.text(bleDevice.name), findsNothing);
  });

  testWidgets('unavailable BLE leaves LAN discovery usable', (tester) async {
    final ble = FakeBleProvisioningService()..available = false;
    addTearDown(ble.close);
    final lan = TestDiscoveryService();
    navigation.setPage(AppPage.addDevice);
    await tester.pumpWidget(
      app(
        page: AddDevicePage(discoveryService: lan, bleService: ble),
      ),
    );
    await tester.pump();
    lan.scans.single.add(device);
    await lan.scans.single.close();
    await tester.pumpAndSettle();
    expect(ble.scans, 0);
    expect(find.text(device.name), findsOneWidget);
    await tester.tap(find.text(device.name));
    await tester.pump();
    expect(lan.connections, hasLength(1));
  });

  testWidgets('Back and Escape leave inline Wi-Fi setup, not Add Device', (
    tester,
  ) async {
    final ble = FakeBleProvisioningService();
    addTearDown(ble.close);
    final lan = TestDiscoveryService();
    navigation.setPage(AppPage.addDevice);
    await tester.pumpWidget(
      app(
        locale: 'en',
        page: AddDevicePage(discoveryService: lan, bleService: ble),
      ),
    );
    await tester.pump();
    lan.scans.single.add(device);
    await lan.scans.single.close();
    ble.emit(bleDevice);
    await tester.pump();
    for (final escape in [false, true]) {
      await tester.tap(find.text(bleDevice.name));
      await tester.pump();
      ble.emit(secureWifi);
      ble.emit(const BleWifiScanDone(1));
      await tester.pumpAndSettle();
      expect(find.text(device.name), findsNothing);
      await tester.enterText(find.byType(TextField).last, 'discard this');
      if (escape) {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      } else {
        await tester.tap(find.byTooltip('Back'));
      }
      await tester.pumpAndSettle();
      expect(navigation.currentPage, AppPage.addDevice);
      expect(find.text(device.name), findsOneWidget);
      expect(find.text(bleDevice.name), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    }
    expect(ble.disconnects, 3);
    expect(ble.credentials, isEmpty);
  });

  testWidgets('inline Wi-Fi password submits with Enter and adds over LAN', (
    tester,
  ) async {
    final ble = FakeBleProvisioningService();
    addTearDown(ble.close);
    final clientId = 'a' * 64;
    final token = 'b' * 64;
    final lan = _ProvisionedLanService(clientIdProvider: () async => clientId);
    addTearDown(lan.dispose);
    navigation.setPage(AppPage.addDevice);
    await tester.pumpWidget(
      app(
        locale: 'en',
        page: AddDevicePage(discoveryService: lan, bleService: ble),
      ),
    );
    await tester.pump();
    ble.emit(bleDevice);
    await tester.pump();
    await tester.tap(find.text(bleDevice.name));
    await tester.pump();
    expect(ble.wifiScans, 1);
    expect(
      find.text('Searching for Wi-Fi networks on the device…'),
      findsOneWidget,
    );

    ble.emit(const BleWifiStatus(state: BleWifiState.awaitingApproval));
    await tester.pump();
    await tester.pump(const Duration(seconds: 31));
    expect(find.text('6-digit pairing code'), findsOneWidget);
    await tester.tap(find.text('Verify & Continue'));
    await tester.pump();
    expect(find.text('Enter the 6-digit pairing code.'), findsOneWidget);
    expect(ble.submittedPins, isEmpty);
    await tester.enterText(find.byType(TextField), '123');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.text('Enter the 6-digit pairing code.'), findsOneWidget);
    expect(ble.submittedPins, isEmpty);
    await tester.enterText(find.byType(TextField), 'a01234567');
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '012345',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(ble.submittedPins, ['012345']);
    expect(find.text('Enter the 6-digit pairing code.'), findsNothing);
    ble.emit(
      const BleWifiStatus(
        state: BleWifiState.awaitingApproval,
        error: 'invalid_pin',
      ),
    );
    await tester.pump();
    expect(
      find.text('Incorrect pairing code. Please try again.'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField), '654321');
    await tester.tap(find.text('Verify & Continue'));
    await tester.pump();
    expect(ble.submittedPins, ['012345', '654321']);
    expect(
      find.text('Incorrect pairing code. Please try again.'),
      findsNothing,
    );
    ble.emit(openWifi);
    ble.emit(secureWifi);
    ble.emit(const BleWifiScanDone(2));
    await tester.pumpAndSettle();
    expect(find.text('6-digit pairing code'), findsNothing);
    expect(find.text(secureWifi.ssid), findsOneWidget);
    final ssidBounds = tester.getRect(find.byType(TextField).first);
    await tester.tap(find.byTooltip('Choose a Wi-Fi network.'));
    await tester.pumpAndSettle();
    expect(find.text(openWifi.ssid), findsOneWidget);
    final dropdownBounds = tester.getRect(find.byType(PopupMenuSurface));
    expect(dropdownBounds.left, ssidBounds.left);
    expect(dropdownBounds.width, ssidBounds.width);
    expect(dropdownBounds.top, greaterThanOrEqualTo(ssidBounds.bottom));
    await tester.tap(find.byTooltip('Choose a Wi-Fi network.'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Refresh'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byTooltip('Refresh'),
        matching: find.byType(Icon),
      ),
      findsOneWidget,
    );
    expect(find.text('Refresh'), findsNothing);
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pump();
    expect(ble.wifiScans, 2);
    expect(find.text(secureWifi.ssid), findsNothing);
    ble.emit(openWifi);
    ble.emit(secureWifi);
    ble.emit(const BleWifiScanDone(2));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Choose a Wi-Fi network.'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(secureWifi.ssid).last);
    await tester.pumpAndSettle();
    expect(
      ModalRoute.of(tester.element(find.byType(AddDevicePage)))!.isCurrent,
      isTrue,
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).last).obscureText,
      isTrue,
    );
    expect(find.text('Wi-Fi password (leave blank if open)'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, ' wifi secret ');
    await tester.tap(find.byTooltip('Show password'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).last).obscureText,
      isFalse,
    );
    await tester.tap(find.byTooltip('Hide password'));
    await tester.tap(find.byType(TextField).last);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(ble.credentials, [(secureWifi.ssid, ' wifi secret ')]);
    expect(ble.appIdentities, [(clientId, (await lan.appIdentity()).name)]);
    expect(find.text('Waiting for the device to join Wi-Fi…'), findsOneWidget);
    expect(lan.handoffs, isEmpty);

    ble.emit(const BleWifiStatus(state: BleWifiState.awaitingApproval));
    await tester.pump();
    await tester.pump(const Duration(seconds: 46));
    expect(find.text('6-digit pairing code'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );

    final disconnect = Completer<void>();
    ble.pendingDisconnect = disconnect.future;
    ble.emit(
      BleWifiStatus(
        state: BleWifiState.connected,
        ssid: 'Lab Wi-Fi',
        ip: '192.168.1.87',
        pairingToken: token,
      ),
    );
    await tester.pump();
    expect(ble.disconnects, 2);
    expect(lan.handoffs, isEmpty);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Connect'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    disconnect.complete();
    await tester.pumpAndSettle();
    final (target, handedOffToken) = lan.handoffs.single;
    expect(target.address, '192.168.1.87');
    expect(handedOffToken, token);
    expect(devices.addedDevices, contains(target.id));
    expect(find.text('Connection complete'), findsOneWidget);
  });

  testWidgets('open Wi-Fi connects immediately and can be retried inline', (
    tester,
  ) async {
    final ble = FakeBleProvisioningService();
    addTearDown(ble.close);
    await tester.pumpWidget(
      app(
        locale: 'en',
        page: AddDevicePage(bleService: ble),
      ),
    );
    await tester.pump();
    ble.emit(bleDevice);
    await tester.pump();
    await tester.tap(find.text(bleDevice.name));
    await tester.pump();
    ble.emit(openWifi);
    ble.emit(const BleWifiScanDone(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect'));
    await tester.pump();
    expect(ble.credentials, [(openWifi.ssid, '')]);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Enter the network password.'), findsNothing);
    ble.emit(const BleWifiStatus(state: BleWifiState.awaitingApproval));
    await tester.pump();
    expect(find.text('6-digit pairing code'), findsOneWidget);
    ble.emit(
      BleWifiStatus(
        state: BleWifiState.failed,
        ssid: openWifi.ssid,
        error: 'rejected',
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Bluetooth setup was declined on the device. Try again or go back.',
      ),
      findsOneWidget,
    );
    expect(find.text('6-digit pairing code'), findsNothing);
    await tester.tap(find.text('Connect'));
    await tester.pump();
    expect(ble.credentials, hasLength(2));
  });

  testWidgets('Wi-Fi failure restores the selected network and password', (
    tester,
  ) async {
    const backupWifi = BleWifiAccessPoint(
      ssid: 'Backup Wi-Fi',
      rssi: -70,
      secure: true,
    );
    const password = 'retry secret';
    final ble = FakeBleProvisioningService();
    addTearDown(ble.close);
    navigation.setPage(AppPage.addDevice);
    await tester.pumpWidget(
      app(
        locale: 'en',
        page: AddDevicePage(bleService: ble),
      ),
    );
    await tester.pump();
    ble.emit(bleDevice);
    await tester.pump();
    await tester.tap(find.text(bleDevice.name));
    await tester.pump();
    ble.emit(secureWifi);
    ble.emit(backupWifi);
    ble.emit(const BleWifiScanDone(2));
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    final dropdown = find.byTooltip('Choose a Wi-Fi network.');
    final connect = find.text('Connect');
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text(backupWifi.ssid));
    await tester.pumpAndSettle();
    await tester.enterText(fields.last, password);
    await tester.tap(connect);
    await tester.pump();
    expect(fields, findsNothing);
    expect(dropdown, findsNothing);
    expect(connect, findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    ble.emit(BleWifiStatus(state: BleWifiState.failed, ssid: backupWifi.ssid));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(fields.first).controller!.text,
      backupWifi.ssid,
    );
    expect(tester.widget<TextField>(fields.last).controller!.text, password);
    await tester.tap(connect);
    await tester.pump();
    expect(ble.credentials, List.filled(2, (backupWifi.ssid, password)));
  });

  for (final pairing in [true, false]) {
    final form = pairing ? 'PIN pairing' : 'Wi-Fi';
    testWidgets('$form inline Back returns to BLE discovery', (tester) async {
      final ble = FakeBleProvisioningService();
      addTearDown(ble.close);
      navigation.setPage(AppPage.addDevice);
      await tester.pumpWidget(
        app(
          locale: 'en',
          page: AddDevicePage(bleService: ble),
        ),
      );
      await tester.pump();
      ble.emit(bleDevice);
      await tester.pump();
      await tester.tap(find.text(bleDevice.name));
      await tester.pump();
      if (pairing) {
        ble.emit(const BleWifiStatus(state: BleWifiState.awaitingApproval));
      } else {
        ble.emit(secureWifi);
        ble.emit(const BleWifiScanDone(1));
      }
      await tester.pumpAndSettle();

      final back = expectActionStyle(tester, 'Back', primary: false);
      final submit = expectActionStyle(
        tester,
        pairing ? 'Verify & Continue' : 'Connect',
        primary: true,
      );
      expect(tester.getSize(back).height, tester.getSize(submit).height);
      final disconnects = ble.disconnects;
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(ble.disconnects, disconnects + 1);
      expect(navigation.currentPage, AppPage.addDevice);
      expect(find.text(bleDevice.name), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });
  }

  testWidgets('sidebar tabs preserve the active BLE provisioning session', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1150, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ble = FakeBleProvisioningService();
    addTearDown(ble.close);
    final split = SplitViewProvider();
    final language = LanguageProvider();
    addTearDown(split.dispose);
    addTearDown(language.dispose);
    final assistant = await createAssistantTestScope(
      theme: theme,
      language: language,
      shell: shell,
      splitView: split,
    );
    addTearDown(assistant.dispose);
    await assistant.provider.initialized;
    final workspaces = AiWorkspaceProvider(assistant.provider);
    addTearDown(workspaces.dispose);
    await workspaces.initialized;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<BleProvisioningService>.value(value: ble),
          ChangeNotifierProvider.value(value: split),
          ChangeNotifierProvider.value(value: language),
          ChangeNotifierProvider.value(value: assistant.provider),
          ChangeNotifierProvider.value(value: workspaces),
        ],
        child: app(locale: 'en'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Device'));
    await tester.pump();
    ble.emit(bleDevice);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.text(bleDevice.name));
    await tester.pump();
    ble.emit(secureWifi);
    ble.emit(const BleWifiScanDone(1));
    await tester.pumpAndSettle();

    final addPage = find.byType(AddDevicePage);
    final pageState = tester.state(addPage);
    final disconnects = ble.disconnects;
    const password = 'tab switch secret';
    await tester.enterText(find.byType(TextField).last, password);
    await tester.tap(find.text('Connect'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('sidebar-home')));
    await tester.pump();
    expect(find.byType(TaskTopologyPage), findsOneWidget);
    expect(addPage, findsNothing);
    expect(pageState.mounted, isTrue);
    expect(ble.disconnects, disconnects);

    ble.emit(BleWifiStatus(state: BleWifiState.failed, ssid: secureWifi.ssid));
    await tester.tap(find.byKey(const ValueKey('sidebar-devices')));
    await tester.pumpAndSettle();
    expect(tester.state(addPage), same(pageState));
    expect(ble.connections, [bleDevice.address]);
    expect(ble.disconnects, disconnects);
    expect(
      find.text(
        'The device could not join Wi-Fi. Check the password or choose '
        'another network, then try again.',
      ),
      findsOneWidget,
    );
    final fields = find.byType(TextField);
    expect(
      tester.widget<TextField>(fields.first).controller!.text,
      secureWifi.ssid,
    );
    expect(tester.widget<TextField>(fields.last).controller!.text, password);

    await tester.tap(find.widgetWithText(AppActionButton, 'Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(navigation.currentPage, AppPage.home);
    expect(pageState.mounted, isFalse);
  });

  testWidgets('custom and scanned SSIDs accept an empty password', (
    tester,
  ) async {
    final ble = FakeBleProvisioningService();
    addTearDown(ble.close);
    await tester.pumpWidget(
      app(
        locale: 'en',
        page: AddDevicePage(bleService: ble),
      ),
    );
    await tester.pump();
    ble.emit(bleDevice);
    await tester.pump();
    await tester.tap(find.text(bleDevice.name));
    await tester.pump();
    ble.emit(secureWifi);
    ble.emit(const BleWifiScanDone(1));
    await tester.pumpAndSettle();

    for (final ssid in [secureWifi.ssid, 'Custom open Wi-Fi']) {
      await tester.enterText(find.byType(TextField).first, ssid);
      expect(find.byType(TextField), findsNWidgets(2));
      await tester.tap(find.text('Connect'));
      await tester.pump();
      expect(ble.credentials.last, (ssid, ''));
      expect(find.text('Enter the network password.'), findsNothing);
      ble.emit(BleWifiStatus(state: BleWifiState.failed, ssid: ssid));
      await tester.pumpAndSettle();
    }
  });

  testWidgets(
    'add page keeps the device section selected and supports Escape and back',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.text('添加设备'));
      await tester.pumpAndSettle();
      expect(find.byType(AddDevicePage), findsOneWidget);
      expect(find.byType(SidebarAccountButton), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(WindowPageStack),
          matching: find.byType(ModalBarrier),
        ),
        findsNothing,
      );
      expect(find.text('自动发现暂不可用'), findsOneWidget);
      expect(find.text('USB'), findsNothing);
      expect(devices.addedDevices, isEmpty);
      expect(shell.deviceManagementSelected, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(navigation.currentPage, AppPage.home);
      await tester.tap(find.text('添加设备'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(navigation.currentPage, AppPage.home);
      await tester.tap(find.text('添加设备'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      expect(navigation.currentPage, AppPage.home);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'saved offline devices are excluded by ID and saved-list changes refresh results',
    (tester) async {
      const saved = LanDevice(
        id: '001122334455',
        name: 'Saved P4',
        address: '192.168.1.8',
        port: 18464,
        model: 'T-Display-P4',
      );
      const renamed = LanDevice(
        id: '001122334455',
        name: 'Renamed P4',
        address: '192.168.1.20',
        port: 18464,
        model: 'T-Display-P4',
      );
      const other = LanDevice(
        id: 'aabbccddeeff',
        name: 'Saved P4',
        address: '192.168.1.9',
        port: 18464,
        model: 'T-Display-P4',
      );
      devices.addLanDevice(saved);
      final service = TestDiscoveryService();
      await tester.pumpWidget(
        app(page: AddDevicePage(discoveryService: service)),
      );
      await tester.pump();
      service.scans.last.add(renamed);
      await tester.pump();
      expect(find.text('Renamed P4'), findsNothing);
      service.scans.last.add(other);
      await service.scans.last.close();
      await tester.pumpAndSettle();
      expect(find.text('Saved P4'), findsOneWidget);
      devices.addLanDevice(other);
      await tester.pumpAndSettle();
      expect(find.text('Saved P4'), findsNothing);
      expect(find.text('暂未发现设备'), findsOneWidget);
      devices.removeDevice(saved.id);
      await tester.tap(find.text('重新查找'));
      await tester.pump();
      service.scans.last.add(renamed);
      await tester.pump();
      expect(find.text('Renamed P4'), findsOneWidget);
      expect(service.connections, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('same-name devices show MAC through discovery and connection', (
    tester,
  ) async {
    const first = LanDevice(
      id: '001122334455',
      name: 'T-Display-P4',
      address: '192.168.1.8',
      port: 18464,
      model: 'T-Display-P4',
    );
    const second = LanDevice(
      id: 'aabbccddeeff',
      name: 'T-Display-P4',
      address: '192.168.1.9',
      port: 18464,
      model: 'T-Display-P4',
    );
    final service = TestDiscoveryService();
    await tester.pumpWidget(
      app(page: AddDevicePage(discoveryService: service)),
    );
    await tester.pump();
    service.scans.last.add(first);
    service.scans.last.add(second);
    await service.scans.last.close();
    await tester.pumpAndSettle();
    expect(find.text('T-Display-P4'), findsNWidgets(2));
    expect(find.text('MAC 00:11:22:33:44:55'), findsOneWidget);
    await tester.tap(find.text('MAC AA:BB:CC:DD:EE:FF'));
    await tester.pump();
    expect(find.text('正在连接设备…'), findsOneWidget);
    expect(find.text('MAC AA:BB:CC:DD:EE:FF'), findsOneWidget);
    expect(find.text('MAC 00:11:22:33:44:55'), findsNothing);
    service.connections.single.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('连接完成'), findsOneWidget);
    expect(find.text('MAC AA:BB:CC:DD:EE:FF'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'connection before add-page initialization shows completion without losing ready',
    (tester) async {
      const target = LanDevice(
        id: '001122334455',
        name: 'T-Display-P4',
        address: '192.168.1.8',
        port: 18464,
        model: 'T-Display-P4',
      );
      final session = _Session();
      addTearDown(session.dispose);
      final coordinator = DeviceConnectionCoordinator(
        connection: session,
        devices: devices,
        navigation: navigation,
      );
      addTearDown(coordinator.dispose);
      // 模拟导航已进入添加流程，但添加页尚未构建就收到 ready。
      navigation.setPage(AppPage.addDevice);
      session.publish(target, LanConnectionPhase.connected);
      // 完成页构建前已离线，仍需从已保存资料恢复本轮成功结果。
      session.publish(target, LanConnectionPhase.offline);
      await tester.pumpWidget(
        ChangeNotifierProvider<LanConnection>.value(
          value: session,
          child: app(),
        ),
      );
      await tester.pumpAndSettle();
      expect(navigation.currentPage, AppPage.addDevice);
      expect(find.text('连接完成'), findsOneWidget);
      expect(find.text('IP 地址: 192.168.1.8'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      await tester.tap(find.text('返回主页'));
      await tester.pumpAndSettle();
      expect(navigation.currentPage, AppPage.home);
      expect(find.byType(HomeDeviceCard), findsOneWidget);
      expect(devices.addedDevices, [target.id]);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  test('connection beneath settings preserves the completion result when settings closes', () {
    const target = LanDevice(
      id: '001122334455',
      name: 'T-Display-P4',
      address: '192.168.1.8',
      port: 18464,
      model: 'T-Display-P4',
    );
    final session = _Session();
    final coordinator = DeviceConnectionCoordinator(
      connection: session,
      devices: devices,
      navigation: navigation,
    );
    navigation.setPage(AppPage.addDevice);
    navigation.setPage(AppPage.settings);
    session.publish(target, LanConnectionPhase.connected);
    expect(navigation.currentPage, AppPage.settings);
    expect(navigation.contentPage, AppPage.addDevice);
    navigation.closeSettings();
    expect(navigation.currentPage, AppPage.addDevice);
    expect(navigation.addedDeviceId, target.id);
    expect(devices.addedDevices, [target.id]);
    coordinator.dispose();
    session.dispose();
  });

  testWidgets(
    'LAN PIN retries and shows device details until the user returns home',
    (tester) async {
      const target = LanDevice(
        id: '001122334455',
        name: 'T-Display-P4',
        address: '192.168.1.8',
        port: 18464,
        model: 'T-Display-P4',
      );
      final session = _Session();
      addTearDown(session.dispose);
      final coordinator = DeviceConnectionCoordinator(
        connection: session,
        devices: devices,
        navigation: navigation,
      );
      addTearDown(coordinator.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<LanConnection>.value(
          value: session,
          child: app(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('添加设备'));
      await tester.pump();
      session.discoveryService.scans.single.add(target);
      await session.discoveryService.scans.single.close();
      await tester.pumpAndSettle();
      await tester.tap(find.text('T-Display-P4'));
      await tester.pump();
      expect(find.text('正在连接设备…'), findsOneWidget);
      expect(find.text('正在建立连接，请稍候。'), findsOneWidget);
      expect(find.text('输入 6 位配对码'), findsNothing);
      session.publish(target, LanConnectionPhase.awaitingApproval);
      await tester.pump();
      final field = find.byType(TextField);
      expect(find.text('输入 6 位配对码'), findsOneWidget);
      final cancel = expectActionStyle(tester, '取消连接', primary: false);
      final confirm = expectActionStyle(tester, '确认配对', primary: true);
      expect(tester.getSize(cancel).height, tester.getSize(confirm).height);
      await tester.tap(confirm);
      await tester.pump();
      expect(find.text('请输入 6 位配对码。'), findsOneWidget);
      expect(session.submittedPins, isEmpty);
      await tester.enterText(field, 'a0123456');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(session.submittedPins, ['012345']);
      session.publish(
        target,
        LanConnectionPhase.awaitingApproval,
        invalidPin: true,
      );
      await tester.pump();
      expect(find.text('配对码不正确，请检查后重试。'), findsOneWidget);
      await tester.enterText(field, '654321');
      await tester.tap(confirm);
      await tester.pump();
      expect(session.submittedPins, ['012345', '654321']);
      expect(find.text('配对码不正确，请检查后重试。'), findsNothing);
      session.publish(target, LanConnectionPhase.connecting);
      await tester.pump();
      expect(find.text('正在建立连接，请稍候。'), findsOneWidget);
      expect(field, findsNothing);
      expect(devices.addedDevices, isEmpty);
      session.discoveryService.connections.single.complete(true);
      await tester.pumpAndSettle();
      expect(navigation.currentPage, AppPage.addDevice);
      expect(find.text('连接完成'), findsOneWidget);
      expect(find.text('设备型号: T-Display-P4'), findsOneWidget);
      expect(find.text('IP 地址: 192.168.1.8'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      await tester.tap(find.text('返回主页'));
      await tester.pumpAndSettle();
      expect(navigation.currentPage, AppPage.home);
      expect(find.byType(AddDevicePage), findsNothing);
      expect(find.byType(HomeDeviceCard), findsOneWidget);
      expect(find.text('在线'), findsOneWidget);
      expect(session.connected, isTrue);
      expect(devices.addedDevices, [target.id]);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('background connection replaces the empty discovery page', (
    tester,
  ) async {
    const target = LanDevice(
      id: '001122334455',
      name: 'T-Display-P4',
      address: '192.168.1.8',
      port: 18464,
      model: 'T-Display-P4',
    );
    final session = _Session();
    addTearDown(session.dispose);
    final coordinator = DeviceConnectionCoordinator(
      connection: session,
      devices: devices,
      navigation: navigation,
    );
    addTearDown(coordinator.dispose);
    navigation.setPage(AppPage.addDevice);
    await tester.pumpWidget(
      ChangeNotifierProvider<LanConnection>.value(value: session, child: app()),
    );
    await tester.pump();
    await session.discoveryService.scans.single.close();
    await tester.pumpAndSettle();
    expect(find.text('暂未发现设备'), findsOneWidget);

    session.publish(target, LanConnectionPhase.awaitingApproval);
    await tester.pump();
    expect(find.text('连接完成'), findsNothing);
    session.publish(target, LanConnectionPhase.connected);
    await tester.pumpAndSettle();
    expect(find.text('连接完成'), findsOneWidget);
    expect(find.text('暂未发现设备'), findsNothing);
    expect(find.text('MAC 00:11:22:33:44:55'), findsOneWidget);
    expect(navigation.currentPage, AppPage.addDevice);
    // 旧搜索超时和心跳不能把完成界面改回空列表。
    await tester.pump(const Duration(seconds: 15));
    session.publish(target, LanConnectionPhase.connected);
    await tester.pumpAndSettle();
    expect(find.text('连接完成'), findsOneWidget);
    session.publish(target, LanConnectionPhase.offline);
    await tester.pumpAndSettle();
    expect(find.text('连接完成'), findsOneWidget);
    expect(find.text('未能连接设备'), findsNothing);
    expect(find.text('重新连接'), findsNothing);
    expect(find.text('返回主页'), findsOneWidget);
    expect(devices.addedDevices, [target.id]);
    session.publish(target, LanConnectionPhase.connected);
    await tester.pumpAndSettle();
    expect(find.text('连接完成'), findsOneWidget);
    expect(devices.addedDevices, [target.id]);
    session.publish(target, LanConnectionPhase.offline);
    await tester.pumpAndSettle();
    expect(find.text('连接完成'), findsOneWidget);
    await tester.tap(find.text('返回主页'));
    await tester.pumpAndSettle();
    expect(navigation.currentPage, AppPage.home);
    expect(find.text('离线'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'adding another device keeps the existing connection and both cards online',
    (tester) async {
      const target = LanDevice(
        id: '001122334455',
        name: 'T-Display-P4',
        address: '192.168.1.8',
        port: 18464,
        model: 'T-Display-P4',
      );
      const second = LanDevice(
        id: 'aabbccddeeff',
        name: 'Second P4',
        address: '192.168.1.9',
        port: 18464,
        model: 'T-Display-P4',
      );
      final existing = _Session();
      final incoming = _Session();
      final sessions = [existing, incoming].iterator;
      final manager = LanConnectionManager(
        connectionFactory: () {
          expect(sessions.moveNext(), isTrue);
          return sessions.current;
        },
      );
      addTearDown(manager.dispose);
      manager.ensureConnectionFor(target.id);
      manager.setActiveDevice(target.id);
      existing.publish(target, LanConnectionPhase.connected);
      devices.addLanDevice(target);
      final coordinator = DeviceConnectionCoordinator(
        manager: manager,
        devices: devices,
        navigation: navigation,
      );
      addTearDown(coordinator.dispose);
      navigation.setPage(AppPage.addDevice);
      final scan = TestDiscoveryService();
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: manager,
          child: app(page: AddDevicePage(discoveryService: scan)),
        ),
      );
      await tester.pump();
      scan.scans.single.add(second);
      await scan.scans.single.close();
      await tester.pumpAndSettle();
      existing.publish(target, LanConnectionPhase.connected);
      await tester.pumpAndSettle();
      expect(find.text('连接完成'), findsNothing);

      await tester.tap(find.text(second.name));
      await tester.pump();
      expect(manager.activeDeviceId, second.id);
      expect(existing.connected, isTrue);
      incoming.discoveryService.connections.single.complete(true);
      await tester.pumpAndSettle();
      expect(find.text('连接完成'), findsOneWidget);
      expect(manager.connectedConnections, [existing, incoming]);

      await tester.tap(find.text('返回主页'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        ChangeNotifierProvider.value(value: manager, child: app()),
      );
      await tester.pumpAndSettle();
      expect(find.text('在线'), findsNWidgets(2));
      await tester.tap(find.byKey(ValueKey('home-device-${target.id}')));
      await tester.pumpAndSettle();
      expect(manager.activeDeviceId, target.id);
      expect(manager.connectedConnections, [existing, incoming]);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'confirmed connection saves immediately and returns home only on request',
    (tester) async {
      final service = TestDiscoveryService();
      navigation.setPage(AppPage.addDevice);
      await tester.pumpWidget(
        app(page: AddDevicePage(discoveryService: service)),
      );
      await tester.pump();
      service.scans.last.add(device);
      await tester.pump();
      await tester.tap(find.text('T-Display-P4'));
      await tester.pump();
      expect(find.text('正在连接设备…'), findsOneWidget);
      expect(devices.addedDevices, isEmpty);
      service.connections.single.complete(true);
      await tester.pumpAndSettle();
      expect(find.text('连接完成'), findsOneWidget);
      expect(devices.addedDevices, ['T-Display-P4']);
      expect(navigation.currentPage, AppPage.addDevice);
      await tester.tap(find.text('返回主页'));
      await tester.pumpAndSettle();
      expect(shell.selectedIndex, 0);
      expect(navigation.currentPage, AppPage.home);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('back from add page restores device management selection', (
    tester,
  ) async {
    shell.openDeviceManagement();
    await tester.pumpWidget(app(page: const AddDevicePage()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();

    expect(navigation.currentPage, AppPage.home);
    expect(shell.deviceManagementSelected, isTrue);
    expect(shell.selectedIndex, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'unavailable and help fit both themes, languages and large text',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(320, 480));
      for (final mode in ThemeType.values) {
        theme.setTheme(mode);
        for (final locale in ['zh', 'en']) {
          await tester.pumpWidget(
            app(
              page: AddDevicePage(key: UniqueKey()),
              locale: locale,
              textScale: 2,
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.text(locale == 'zh' ? '连接帮助' : 'Connection help'),
            findsNothing,
          );
          await tester.tap(find.byKey(const ValueKey('device-help-menu')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('open-device-help')));
          await tester.pumpAndSettle();
          final panel = tester.getRect(
            find.byKey(const ValueKey('device-help-panel')),
          );
          expect(panel.width, 296);
          expect(panel.bottom, 468);
          await tester.tap(find.byKey(const ValueKey('close-device-help')));
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('device-help-panel')), findsNothing);
          expect(tester.takeException(), isNull);
        }
      }
    },
  );

  testWidgets('discovered device and connection failure fit narrow pages', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(320, 480));
    for (final locale in ['zh', 'en']) {
      final service = TestDiscoveryService();
      await tester.pumpWidget(
        app(
          page: AddDevicePage(key: UniqueKey(), discoveryService: service),
          locale: locale,
          textScale: 2,
        ),
      );
      await tester.pump();
      service.scans.last.add(device);
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('T-Display-P4'));
      await tester.pump();
      await tester.tap(find.text('T-Display-P4'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      service.connections.last.complete(false);
      await tester.pumpAndSettle();
      final retry = expectActionStyle(
        tester,
        locale == 'zh' ? '重新连接' : 'Try again',
        primary: true,
      );
      expectActionStyle(
        tester,
        locale == 'zh' ? '排查连接问题' : 'Troubleshoot connection',
        primary: false,
        transparent: true,
      );
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      expect(retry, findsOneWidget);
      expect(devices.addedDevices, isEmpty);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'post-BLE LAN connection failure explains Wi-Fi succeeded and offers Back to home',
    (tester) async {
      navigation.setPage(AppPage.addDevice);
      final service = TestDiscoveryService();
      final ble = FakeBleProvisioningService();
      addTearDown(ble.close);
      await tester.pumpWidget(
        app(
          page: AddDevicePage(discoveryService: service, bleService: ble),
        ),
      );
      await tester.pump();
      ble.emit(bleDevice);
      await tester.pump();
      await tester.tap(find.text(bleDevice.name));
      await tester.pump();
      ble.emit(openWifi);
      ble.emit(const BleWifiScanDone(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('连接'));
      await tester.pump();
      ble.emit(
        BleWifiStatus(
          state: BleWifiState.connected,
          ssid: openWifi.ssid,
          ip: '192.168.1.9',
        ),
      );
      await tester.pumpAndSettle();
      service.connections.single.complete(false);
      await tester.pumpAndSettle();
      expect(find.text('Wi-Fi 已连接，但暂时无法连接到设备'), findsOneWidget);
      expectActionStyle(tester, '重新连接', primary: true);
      final home = expectActionStyle(tester, '返回主页', primary: false);
      expectActionStyle(tester, '排查连接问题', primary: false, transparent: true);
      await tester.tap(home);
      await tester.pumpAndSettle();
      expect(navigation.currentPage, AppPage.home);
    },
  );
}
