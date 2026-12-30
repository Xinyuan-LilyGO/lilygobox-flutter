import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/core/window/tray.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('WindowTray sends notify and taskbar flash commands and forwards clicks', () async {
    final calls = <MethodCall>[];
    String? clickedTag;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(WindowTray.channel, (call) async {
      calls.add(call);
      if (call.method == 'notify') return true;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(WindowTray.channel, null));

    final tray = WindowTray(
      onShow: () async {},
      onExit: () async {},
      onNotificationClicked: (tag) async => clickedTag = tag,
    );
    addTearDown(tray.dispose);

    final shown = await tray.showNotification(
      title: 'Main Agent',
      body: 'Reply completed',
      tag: 'agent-1',
    );
    await tray.clearNotification('agent-1');
    await tray.flashTaskbar();
    await tray.stopFlashTaskbar();

    expect(shown, isTrue);
    expect(calls.map((c) => c.method).toList(), [
      'notify',
      'clearNotification',
      'flashTaskbar',
      'stopFlashTaskbar',
    ]);
    expect(calls.first.arguments, {
      'title': 'Main Agent',
      'body': 'Reply completed',
      'tag': 'agent-1',
    });
    expect(calls[1].arguments, 'agent-1');

    await messenger.handlePlatformMessage(
      WindowTray.channel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('notificationClicked', 'agent-1'),
      ),
      (_) {},
    );
    expect(clickedTag, 'agent-1');
  });
}
