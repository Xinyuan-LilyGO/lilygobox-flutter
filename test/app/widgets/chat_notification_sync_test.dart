import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lilygobox/app/navigation/provider.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/app/widgets/chat_notification_sync.dart';
import 'package:lilygobox/core/l10n/delegates.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/core/window/desktop_window.dart';
import 'package:lilygobox/core/window/provider.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/state/agent_workspace_provider.dart';
import 'package:lilygobox/generated/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../features/assistant/assistant_test_scope.dart';

class _FakeWindow extends Window {
  bool focused = true;

  @override
  bool get isMaximized => false;

  @override
  bool get isMinimized => false;

  @override
  bool get isFocused => focused;

  @override
  bool get hasShadow => false;

  @override
  set minimumSize(Size size) {}

  @override
  set backgroundColor(Color color) {}

  @override
  set isVisibleInTaskbar(bool value) {}

  @override
  set hasShadow(bool value) {}

  @override
  Future<void> configure({
    required Size size,
    required Size minimumSize,
    bool frameless = true,
    bool visibleInTaskbar = true,
    bool hasShadow = false,
    bool transparent = true,
    bool center = true,
  }) async {}

  @override
  void setSize(Size size, [bool animate = false]) {}

  @override
  void setFrameless(bool frameless) {}

  @override
  void center() {}

  @override
  void show() {}

  @override
  void focus() => focused = true;

  @override
  void minimize() {}

  @override
  void maximize() {}

  @override
  void unmaximize() {}

  @override
  void restore() {}

  @override
  bool close() => true;

  @override
  void startDragging() {}

  @override
  void startResizing(ResizeEdge edge) {}

  @override
  ListenerId addListener(FutureOr<void> Function(WindowEvent) callback) => 1;

  @override
  bool removeListener(ListenerId id) => true;
}

class _RecordingWindowProvider extends WindowProvider {
  _RecordingWindowProvider(Window window) : super(window: window);

  final shownTags = <String>[];
  final clearedTags = <String>[];
  bool isBackground = false;

  @override
  bool get isInBackground => isBackground;

  @override
  Future<bool> showNotification({
    required String title,
    required String body,
    String tag = '',
  }) async {
    shownTags.add(tag);
    return true;
  }

  @override
  Future<void> clearNotification(String tag) async {
    clearedTags.add(tag);
  }
}

void main() {
  testWidgets(
    'clears notification when opening an already-selected chat with no unread flag',
    (tester) async {
      final theme = ThemeProvider();
      final language = LanguageProvider();
      final shell = AppShellProvider();
      final split = SplitViewProvider();
      final nav = AppNavigationProvider();
      final fakeWindow = _FakeWindow();
      final window = _RecordingWindowProvider(fakeWindow);
      final stream = StreamController<List<int>>();
      late final AssistantTestScope scope;
      late final AiWorkspaceProvider workspaces;
      late final AiAgentWorkspace session;
      await tester.runAsync(() async {
        scope = await createAssistantTestScope(
          theme: theme,
          language: language,
          shell: shell,
          splitView: split,
          client: MockClient.streaming((request, body) async {
            await body.drain<void>();
            return http.StreamedResponse(
              stream.stream,
              200,
              headers: {'content-type': 'text/event-stream'},
            );
          }),
        );
        workspaces = AiWorkspaceProvider(scope.provider);
        await workspaces.initialized;
        final serviceId = await scope.provider.saveService(
          name: 'Test',
          protocol: AiApiProtocol.openAiChatCompletions,
          baseUrl: 'https://example.test/v1',
          models: ['test'],
          apiKey: 'key',
        );
        session = await workspaces.create(
          title: 'Subagent',
          task: 'Reply',
          serviceId: serviceId,
          model: 'test',
          startImmediately: false,
        );
      });
      addTearDown(() async {
        workspaces.dispose();
        if (!stream.isClosed) await stream.close();
        scope.dispose();
        window.dispose();
        nav.dispose();
        theme.dispose();
        language.dispose();
        shell.dispose();
        split.dispose();
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppNavigationProvider>.value(value: nav),
            ChangeNotifierProvider<AppShellProvider>.value(value: shell),
            ChangeNotifierProvider<WindowProvider>.value(value: window),
            ChangeNotifierProvider<AiWorkspaceProvider>.value(
              value: workspaces,
            ),
          ],
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: appLocalizationDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ChatNotificationSync(child: SizedBox.shrink()),
          ),
        ),
      );

      // Select the card on canvas while keeping the conversation closed.
      workspaces.select(session.id);
      workspaces.activeConversationId = null;
      await tester.pump();

      // Finish a reply while not viewing the chat so a toast is recorded.
      await tester.runAsync(() async {
        final sending = session.assistant.sendMessage('Hi');
        stream.add(
          utf8.encode(
            'data: ${jsonEncode({
              'choices': [
                {
                  'delta': {'content': 'Done'},
                },
              ],
            })}\n\n'
            'data: [DONE]\n\n',
          ),
        );
        await stream.close();
        await sending;
      });
      await tester.pump();

      expect(window.shownTags, [session.id]);
      expect(window.clearedTags, isEmpty);

      // Clear unreadTurnResult so neither set activeConversationId nor select()
      // triggers AiWorkspaceProvider.notifyListeners().
      session.unreadTurnResult = null;
      var workspaceNotifies = 0;
      void wsCounter() => workspaceNotifies++;
      workspaces.addListener(wsCounter);
      addTearDown(() => workspaces.removeListener(wsCounter));

      workspaces.activeConversationId = session.id;
      workspaces.select(session.id);
      await tester.pump();

      expect(workspaceNotifies, 0);
      expect(window.clearedTags, [session.id]);
    },
  );
}
