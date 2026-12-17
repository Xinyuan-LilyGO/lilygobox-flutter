/*
 * @Description: 验证首页添加入口、设备状态及窄窗口和大字体布局。
 */

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/app/navigation/provider.dart';
import 'package:lilygobox/app/shell/pages/home_page_content.dart';
import 'package:lilygobox/app/shell/pages/page.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/app/shell/widgets/sidebar_navigation_item.dart';
import 'package:lilygobox/core/l10n/delegates.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/core/widgets/popup_menu_surface.dart';
import 'package:lilygobox/features/assistant/state/agent_workspace_provider.dart';
import 'package:lilygobox/features/assistant/state/provider.dart';
import 'package:lilygobox/features/devices/data/lan_discovery.dart';
import 'package:lilygobox/features/devices/presentation/pages/connected_page.dart';
import 'package:lilygobox/features/devices/presentation/widgets/home_device_card.dart';
import 'package:lilygobox/features/devices/state/lan_connection.dart';
import 'package:lilygobox/features/devices/state/manager_provider.dart';
import 'package:lilygobox/generated/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../features/assistant/assistant_test_scope.dart';

class _Connection extends LanConnection {
  bool failForget = false;

  @override
  Future<bool> forgetDevice(String id) =>
      failForget ? Future.value(false) : super.forgetDevice(id);

  void showStatus(LanDevice target, LanConnectionPhase value) {
    device = target;
    phase = value;
    notifyListeners();
  }
}

const _device = LanDevice(
  id: 'aabbccddeeff',
  name: 'Desk P4',
  address: '192.168.1.8',
  port: 18464,
  model: 'T-Display-P4',
);

void main() {
  late ThemeProvider theme;
  late AppNavigationProvider navigation;
  late DeviceManagerProvider devices;
  late AppShellProvider shell;
  late _Connection connection;
  late LanguageProvider language;
  late SplitViewProvider splitView;
  late AssistantTestScope assistantScope;

  setUp(() async {
    theme = ThemeProvider();
    navigation = AppNavigationProvider();
    devices = DeviceManagerProvider();
    shell = AppShellProvider();
    connection = _Connection();
    language = LanguageProvider();
    splitView = SplitViewProvider();
    assistantScope = await createAssistantTestScope(
      theme: theme,
      language: language,
      shell: shell,
      splitView: splitView,
    );
  });

  tearDown(() {
    theme.dispose();
    navigation.dispose();
    devices.dispose();
    shell.dispose();
    connection.dispose();
    language.dispose();
    splitView.dispose();
    assistantScope.dispose();
  });

  Widget app({
    String locale = 'en',
    double textScale = 1,
    bool withShell = false,
  }) {
    if (withShell) shell.openDeviceManagement();
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: theme),
        ChangeNotifierProvider.value(value: navigation),
        ChangeNotifierProvider.value(value: devices),
        ChangeNotifierProvider.value(value: shell),
        ChangeNotifierProvider.value(value: language),
        ChangeNotifierProvider.value(value: splitView),
        ChangeNotifierProvider<AiAssistantProvider>.value(
          value: assistantScope.provider,
        ),
        ChangeNotifierProvider(
          create: (_) => AiWorkspaceProvider(assistantScope.provider),
        ),
        ChangeNotifierProvider<LanConnection>.value(value: connection),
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
          body: withShell ? const AppShell() : const HomePageContent(),
        ),
      ),
    );
  }

  testWidgets('empty state stays centered as the window grows taller', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1000, 650));
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    void expectNoScroll() {
      final positions = tester
          .stateList<ScrollableState>(find.byType(Scrollable))
          .map((state) => state.position);
      expect(positions, hasLength(1));
      expect(positions.single.maxScrollExtent, 0);
    }

    expectNoScroll();
    final content = find
        .ancestor(
          of: find.text('No devices yet'),
          matching: find.byType(Column),
        )
        .first;
    final initialCenter = tester.getCenter(content);
    await tester.binding.setSurfaceSize(const Size(1000, 1100));
    await tester.pumpAndSettle();
    expectNoScroll();
    final resizedCenter = tester.getCenter(content);
    expect(resizedCenter.dx, closeTo(500, 1));
    expect(resizedCenter.dy - initialCenter.dy, closeTo(225, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty state opens existing add flow and updates after adding', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('No devices yet'), findsOneWidget);
    await tester.tap(find.text('Add Device'));
    await tester.pumpAndSettle();
    expect(navigation.currentPage, AppPage.addDevice);
    devices.addDevice('T-Display-P4');
    navigation.goHome();
    await tester.pumpAndSettle();
    expect(find.text('No devices yet'), findsNothing);
    expect(find.byType(HomeDeviceCard), findsOneWidget);
    expect(find.text('Add Device'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('home-add-device')));
    expect(navigation.currentPage, AppPage.addDevice);
    devices.clearDevices();
    await tester.pumpAndSettle();
    expect(find.text('No devices yet'), findsOneWidget);
  });

  testWidgets('device heartbeats keep the open search menu mounted', (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.hasStrings') return {'value': true};
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    devices.addLanDevice(_device);
    connection.showStatus(_device, LanConnectionPhase.connected);
    await tester.pumpWidget(app());
    await tester.enterText(find.byType(TextField), 'Desk');
    final editable = tester.state<EditableTextState>(find.byType(EditableText));
    editable.widget.controller.selection = const TextSelection(
      baseOffset: 0,
      extentOffset: 4,
    );
    await tester.tap(find.byType(TextField), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    final panel = find.byType(PopupMenuSurface);
    final element = tester.element(panel);
    final overlay = editable.selectionOverlay;
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 5));
      connection.showStatus(_device, LanConnectionPhase.connected);
      await tester.pump();
      expect(editable.selectionOverlay, same(overlay));
      expect(tester.element(panel), same(element));
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.element(panel), same(element));
    }
    theme.setTheme(ThemeType.light);
    await tester.pump();
    expect(editable.selectionOverlay, same(overlay));
    await tester.pumpAndSettle();
    expect(tester.element(panel), same(element));
    expect(tester.widget<PopupMenuSurface>(panel).theme, theme.themeData);
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(panel, findsNothing);
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('right-click deletes an online device and restores empty home', (
    tester,
  ) async {
    devices.addLanDevice(_device);
    connection.showStatus(_device, LanConnectionPhase.connected);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(
      find.byType(HomeDeviceCard),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.text('Delete device'), findsOneWidget);
    expect(shell.selectedIndex, 0);
    expect(devices.addedDevices, [_device.id]);
    await tester.tap(find.text('Delete device'));
    await tester.pumpAndSettle();
    expect(find.text('Delete device?'), findsOneWidget);
    expect(find.textContaining('Desk P4', findRichText: true), findsWidgets);
    expect(devices.addedDevices, [_device.id]);
    expect(connection.connected, isTrue);
    await tester.tap(find.byKey(const ValueKey('cancel-delete-device')));
    await tester.pumpAndSettle();
    expect(devices.addedDevices, [_device.id]);
    expect(connection.connected, isTrue);
    expect(find.byType(SnackBar), findsNothing);
    await tester.tap(
      find.byType(HomeDeviceCard),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete device'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-delete-device')));
    await tester.pumpAndSettle();
    expect(devices.addedDevices, isEmpty);
    expect(devices.lanDevice(_device.id), isNull);
    expect(connection.device, isNull);
    expect(connection.connected, isFalse);
    expect(find.text('No devices yet'), findsOneWidget);
    expect(find.text('Delete device'), findsNothing);
    expect(find.text('Device deleted.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('deleting an offline card preserves the current connected card', (
    tester,
  ) async {
    const other = LanDevice(
      id: '001122334455',
      name: 'Spare P4',
      address: '192.168.1.9',
      port: 18464,
      model: 'T-Display-P4',
    );
    devices.addLanDevice(other);
    devices.addLanDevice(_device);
    connection.showStatus(_device, LanConnectionPhase.connected);
    await tester.pumpWidget(app(locale: 'zh'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('home-device-001122334455')),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除设备'));
    await tester.pumpAndSettle();
    expect(find.text('删除设备？'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('confirm-delete-device')));
    await tester.pumpAndSettle();
    expect(devices.addedDevices, [_device.id]);
    expect(connection.device, _device);
    expect(connection.connected, isTrue);
    expect(find.byType(HomeDeviceCard), findsOneWidget);
    expect(find.text('Desk P4'), findsOneWidget);
    expect(find.text('设备已删除。'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed deletion retains the card and displays a retry message', (
    tester,
  ) async {
    devices.addLanDevice(_device);
    connection.failForget = true;
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(
      find.byType(HomeDeviceCard),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete device'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-delete-device')));
    await tester.pumpAndSettle();
    expect(devices.addedDevices, [_device.id]);
    expect(find.byType(HomeDeviceCard), findsOneWidget);
    expect(
      find.text('Unable to delete this device. Please try again.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('cards reflect session status and search by name and model', (
    tester,
  ) async {
    devices.addLanDevice(_device);
    devices.addLanDevice(
      const LanDevice(
        id: '001122334455',
        name: 'Spare P4',
        address: '192.168.1.9',
        port: 18464,
        model: 'T-Display-P4',
      ),
    );
    connection.showStatus(_device, LanConnectionPhase.connected);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.byType(HomeDeviceCard), findsNWidgets(2));
    expect(find.text('Online'), findsOneWidget);
    expect(find.text('Desk P4'), findsOneWidget);
    expect(find.text('Spare P4'), findsOneWidget);
    connection.showStatus(_device, LanConnectionPhase.offline);
    await tester.pumpAndSettle();
    expect(find.text('Offline'), findsNWidgets(2));
    await tester.enterText(find.byType(TextField), 'missing device');
    await tester.pumpAndSettle();
    expect(find.text('No matching devices'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'spare');
    await tester.pumpAndSettle();
    expect(find.byType(HomeDeviceCard), findsOneWidget);
    await tester.enterText(find.byType(TextField), 't-display');
    await tester.pumpAndSettle();
    expect(find.byType(HomeDeviceCard), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'devices open from home, not sidebar; returning retains search and session',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1150, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      devices.addLanDevice(_device);
      connection.showStatus(_device, LanConnectionPhase.connected);
      await tester.pumpWidget(app(withShell: true));
      await tester.pumpAndSettle();
      expect(find.byType(SidebarNavigationItem), findsNWidgets(2));
      await tester.enterText(find.byType(TextField), 'Desk');
      await tester.pumpAndSettle();
      final homeState = tester.state(find.byType(HomePageContent));
      final card = find.byType(HomeDeviceCard);
      await tester.tapAt(
        tester.getTopLeft(card) + const Offset(24, 24),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      expect(find.text('Delete device'), findsOneWidget);
      await tester.tapAt(tester.getBottomLeft(card) + const Offset(80, -24));
      await tester.pumpAndSettle();
      expect(find.byType(ConnectedDevicePage), findsOneWidget);
      expect(find.text('Delete device'), findsNothing);
      expect(
        tester
            .widget<SidebarNavigationItem>(
              find.byKey(const ValueKey('sidebar-devices')),
            )
            .isSelected,
        isTrue,
      );
      await tester.tap(find.byKey(const ValueKey('device-back-home')));
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(HomePageContent)), same(homeState));
      expect(find.text('Delete device'), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Desk',
      );
      expect(connection.connected, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'device cards and floating add fit narrow windows with large text',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      devices.addLanDevice(
        const LanDevice(
          id: 'aabbccddeeff',
          name: 'A very long device name that must wrap without overlapping buttons',
          address: '192.168.1.8',
          port: 18464,
          model: 'T-Display-P4',
        ),
      );
      for (final size in [const Size(320, 480), const Size(1000, 260)]) {
        await tester.binding.setSurfaceSize(size);
        for (final mode in ThemeType.values) {
          theme.setTheme(mode);
          for (final locale in ['en', 'zh']) {
            await tester.pumpWidget(app(locale: locale, textScale: 2));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            final add = find.byKey(const ValueKey('home-add-device'));
            expect(tester.getSize(add), const Size(48, 48));
            await tester.tap(add);
            expect(navigation.currentPage, AppPage.addDevice);
            navigation.goHome();
          }
        }
      }
    },
  );

  testWidgets('both languages and themes fit narrow windows with large text', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final size in [const Size(320, 480), const Size(1000, 260)]) {
      await tester.binding.setSurfaceSize(size);
      for (final mode in ThemeType.values) {
        theme.setTheme(mode);
        for (final locale in ['en', 'zh']) {
          await tester.pumpWidget(app(locale: locale, textScale: 2));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final button = find.text(locale == 'en' ? 'Add Device' : '添加设备');
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          await tester.tap(button);
          expect(navigation.currentPage, AppPage.addDevice);
          expect(tester.takeException(), isNull);
          navigation.goHome();
        }
      }
    }
  });
}
