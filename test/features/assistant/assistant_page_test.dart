/*
 * @Description: 验证 AI 主页居中与底部输入状态、键盘发送、直达设置及缩放布局。
 */

import 'package:lilygobox/core/l10n/delegates.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:lilygobox/app/keyboard_shortcuts.dart';
import 'package:lilygobox/app/navigation/provider.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/core/theme/material_palette.dart';
import 'package:lilygobox/core/widgets/app_scroll_behavior.dart';
import 'package:lilygobox/core/widgets/app_capsule_slider.dart';
import 'package:lilygobox/core/widgets/confirmation_dialog.dart';
import 'package:lilygobox/core/widgets/title_bar_icon_button.dart';
import 'package:lilygobox/core/widgets/menu_item_surface.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/data/agent_package.dart';
import 'package:lilygobox/features/assistant/data/agent_storage.dart';
import 'package:lilygobox/features/assistant/data/conversation_codec.dart';
import 'package:lilygobox/features/assistant/domain/reasoning.dart';
import 'package:lilygobox/features/assistant/presentation/pages/page.dart';
import 'package:lilygobox/features/assistant/presentation/pages/task_topology_page.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/chat_composer.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/chat_content_window.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/chat_history_scrollbar.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/code_block.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/message_content.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/ai_duration.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/process_event_view.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/workspace_outline.dart';
import 'package:lilygobox/features/assistant/state/agent_workspace_provider.dart';
import 'package:lilygobox/features/assistant/state/provider.dart'
    show AiTaskControls;
import 'package:lilygobox/features/settings/presentation/widgets/split_view.dart';
import 'package:lilygobox/generated/l10n/app_localizations.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/model_selector.dart';
import 'package:provider/provider.dart';

import 'assistant_test_scope.dart';

void main() {
  late ThemeProvider theme;
  late LanguageProvider language;
  late AppShellProvider shell;
  late SplitViewProvider splitView;
  late AppNavigationProvider navigation;
  late AssistantTestScope scope;
  var requests = 0;
  Completer<void>? responseGate;
  var failRequests = false;
  var transientFailures = 0;
  var showProcess = false;
  var failWebTool = false;
  var showTimeTool = false;
  final requestBodies = <String>[];
  final boundaryKey = GlobalKey();
  final latestMotionVariant = ValueVariant<bool>({false, true});

  setUp(() async {
    theme = ThemeProvider();
    language = LanguageProvider();
    shell = AppShellProvider();
    splitView = SplitViewProvider();
    navigation = AppNavigationProvider();
    requests = 0;
    responseGate = null;
    failRequests = false;
    transientFailures = 0;
    showProcess = false;
    failWebTool = false;
    showTimeTool = false;
    requestBodies.clear();
    if (const bool.fromEnvironment('CAPTURE_ASSISTANT_UI')) {
      final inter = FontLoader('LilygoBoxInter')
        ..addFont(rootBundle.load('assets/fonts/Inter/Inter-Variable.ttf'));
      final defaultFont = FontLoader('Roboto')
        ..addFont(rootBundle.load('assets/fonts/Roboto/Roboto-Variable.ttf'));
      final symbols =
          FontLoader('packages/material_symbols_icons/MaterialSymbolsRounded')
            ..addFont(
              rootBundle.load(
                'packages/material_symbols_icons/lib/fonts/MaterialSymbolsRounded.ttf',
              ),
            );
      final outlined =
          FontLoader('packages/material_symbols_icons/MaterialSymbolsOutlined')
            ..addFont(
              rootBundle.load(
                'packages/material_symbols_icons/lib/fonts/MaterialSymbolsOutlined.ttf',
              ),
            );
      final chinese = File('${Platform.environment['WINDIR']}/Fonts/msyh.ttc');
      if (await chinese.exists()) {
        await (FontLoader('AssistantCaptureCjk')..addFont(
              Future.value(ByteData.sublistView(await chinese.readAsBytes())),
            ))
            .load();
      }
      await Future.wait([
        inter.load(),
        defaultFont.load(),
        symbols.load(),
        outlined.load(),
      ]);
    }
    scope = await createAssistantTestScope(
      theme: theme,
      language: language,
      shell: shell,
      splitView: splitView,
      client: MockClient((request) async {
        requests++;
        requestBodies.add(request.body);
        if (responseGate case final gate?) await gate.future;
        if (failRequests) {
          return http.Response('{"error":{"message":"Invalid token"}}', 401);
        }
        if (transientFailures > 0) {
          transientFailures--;
          return http.Response(
            'Unavailable',
            503,
            headers: {'retry-after': '4'},
          );
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': failWebTool && requests == 1
                    ? {
                        'content': null,
                        'tool_calls': [
                          {
                            'id': 'web-call',
                            'type': 'function',
                            'function': {
                              'name': 'read_webpage',
                              'arguments': '{"url":"http://example.com"}',
                            },
                          },
                        ],
                      }
                    : showProcess && requests == 1
                    ? {
                        'content': 'Updating the theme.',
                        'reasoning_content': 'Inspect the current theme.',
                        'tool_calls': [
                          {
                            'id': 'theme-call',
                            'type': 'function',
                            'function': {
                              'name': showTimeTool
                                  ? 'get_current_time'
                                  : 'set_theme',
                              'arguments': showTimeTool
                                  ? '{}'
                                  : '{"theme":"dark"}',
                            },
                          },
                        ],
                      }
                    : {
                        'content': 'Ready to help with LilygoBox.',
                        if (showProcess)
                          'reasoning_content': List.filled(
                            30,
                            'Confirm the setting result. ',
                          ).join(),
                      },
              },
            ],
          }),
          200,
        );
      }),
    );
  });
  tearDown(() {
    scope.dispose();
    theme.dispose();
    language.dispose();
    shell.dispose();
    splitView.dispose();
    navigation.dispose();
  });

  Widget app({
    bool settings = false,
    bool tickerEnabled = true,
    bool disableAnimations = false,
    double scale = 1,
    String locale = 'en',
    Widget? content,
    Map<ShortcutActivator, Intent>? shortcuts,
  }) => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: theme),
      ChangeNotifierProvider.value(value: language),
      ChangeNotifierProvider.value(value: scope.provider),
      ChangeNotifierProvider.value(value: navigation),
    ],
    child: MaterialApp(
      shortcuts: shortcuts,
      scrollBehavior: const AppScrollBehavior(),
      locale: Locale(locale),
      localizationsDelegates: appLocalizationDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(
        useMaterial3: true,
        scrollbarTheme: const ScrollbarThemeData(
          crossAxisMargin: AppScrollBehavior.scrollbarEdgeInset,
        ),
        colorScheme: theme.themeData.materialColors,
        fontFamily: 'LilygoBoxInter',
        fontFamilyFallback: const bool.fromEnvironment('CAPTURE_ASSISTANT_UI')
            ? const ['AssistantCaptureCjk']
            : null,
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: disableAnimations,
        ),
        child: RepaintBoundary(key: boundaryKey, child: child!),
      ),
      home: Scaffold(
        body: TickerMode(
          enabled: tickerEnabled,
          child:
              content ??
              (settings ? const SettingsSplitView() : const AssistantPage()),
        ),
      ),
    ),
  );

  Future<void> pumpAssistantUntilIdle(WidgetTester tester) async {
    for (var i = 0; i < 1000 && scope.provider.busy; i++) {
      await tester.pump(const Duration(milliseconds: 30));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
    expect(scope.provider.busy, isFalse);
    await tester.pump();
  }

  testWidgets(
    'one wheel notch over MSG-04106 preserves message interaction and travel',
    (tester) async {
      final package = (await tester.runAsync(
        () => AgentPackage.read('artifacts/lilygobox-long-chat-10000.tar.zst'),
      ))!;
      final record = (package['workflow']['sessions'] as List).single;
      scope.provider.restoreWorkspaceConversation(
        Map<String, dynamic>.from(record['conversation'] as Map),
      );
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final size in [const Size(2048, 1220), const Size(1000, 680)]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(app(locale: 'zh'));
        await tester.pumpAndSettle();
        tester
            .widget<ChatHistoryScrollbar>(find.byType(ChatHistoryScrollbar))
            .seek(.41055, true);
        await tester.pumpAndSettle();
        final button = find.byKey(
          const ValueKey('ai-copy-message-fixture-4106'),
        );
        expect(button.hitTestable(), findsOneWidget);
        for (final delta in [-100.0, 100.0]) {
          final start = tester.getCenter(button);
          await tester.sendEventToBinding(
            PointerScrollEvent(
              kind: PointerDeviceKind.mouse,
              position: start,
              scrollDelta: Offset(0, delta),
            ),
          );
          await tester.pump();
          for (var frame = 1; frame <= 25; frame++) {
            await tester.pump(const Duration(milliseconds: 8));
            final remaining = 1 - frame / 25;
            expect(
              tester.getCenter(button).dy,
              closeTo(
                start.dy - delta * (1 - remaining * remaining * remaining),
                .1,
              ),
              reason: '$size frame $frame',
            );
            expect(
              button.hitTestable(),
              findsOneWidget,
              reason: '$size frame $frame',
            );
          }
          await tester.pumpAndSettle();
          expect(tester.getCenter(button).dy, closeTo(start.dy - delta, .1));
        }
      }
    },
  );

  Future<void> capture(WidgetTester tester, String name) async {
    if (!const bool.fromEnvironment('CAPTURE_ASSISTANT_UI')) return;
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(boundaryKey),
      );
      final image = await boundary.toImage(pixelRatio: 1.5);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final file = File('tmp/assistant-ui/$name.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes!.buffer.asUint8List());
    });
  }

  for (final locale in ['en', 'zh']) {
    for (final (kind, guide) in [
      ('primary', false),
      ('primary', true),
      ('permanent', false),
      ('permanent', true),
    ]) {
      testWidgets(
        'agent source shows $kind role and icon in $locale (guide: $guide)',
        (tester) async {
          await tester.runAsync(() => scope.provider.initialized);
          await scope.provider.saveService(
            name: 'Test',
            protocol: AiApiProtocol.openAiChatCompletions,
            baseUrl: 'https://example.test/v1',
            models: ['test'],
            apiKey: 'key',
          );
          await tester.runAsync(
            () => scope.provider.receiveAgentMessage(
              sourceId: '123-1',
              sourceTitle: 'Writer',
              sourceKind: kind,
              steer: guide,
              content: 'Progress report.',
            ),
          );
          await tester.pumpWidget(app(locale: locale));
          await tester.pumpAndSettle();
          final message = scope.provider.messages.firstWhere(
            (message) => message.toolName == 'agent_message',
          );
          final heading = find.byKey(
            ValueKey('agent-message-source-${message.id}'),
          );
          expect(heading, findsNothing);
          expect(find.text('Progress report.'), findsNothing);
          final reply = scope.provider.messages.lastWhere(
            (m) => m.role == 'assistant',
          );
          final details = find.byKey(
            ValueKey('ai-response-details-${reply.id}'),
          );
          await tester.tap(details);
          await tester.pumpAndSettle();
          final row = find.byKey(ValueKey('agent-incoming-${message.id}'));
          expect(row, findsOneWidget);
          expect(heading, findsNothing);
          await tester.ensureVisible(row);
          await tester.tap(
            find.descendant(of: row, matching: find.byType(InkWell)).first,
          );
          await tester.pumpAndSettle();
          expect(find.text('Progress report.'), findsOneWidget);
          final role = locale == 'zh'
              ? (kind == 'primary' ? '主智能体：' : '子智能体：')
              : (kind == 'primary' ? 'Main agent: ' : 'Child agent: ');
          expect(tester.widget<Text>(heading).data, '${role}123-1 · Writer');
          final mode = find.text(
            guide
                ? (locale == 'zh' ? '立即引导' : 'Guide now')
                : (locale == 'zh' ? '排队发送' : 'Queue message'),
          );
          final content = find.text(
            locale == 'zh' ? '消息内容' : 'Message content',
          );
          expect(mode, findsOneWidget);
          expect(content, findsOneWidget);
          final modeRow = find
              .ancestor(of: mode, matching: find.byType(Row))
              .first;
          expect(
            find.descendant(
              of: modeRow,
              matching: find.byIcon(
                guide
                    ? Symbols.alt_route_rounded
                    : Symbols.schedule_send_rounded,
              ),
            ),
            findsOneWidget,
          );
          expect(
            tester.getCenter(mode).dy,
            lessThan(tester.getCenter(content).dy),
          );
          final sourceRow = find
              .ancestor(of: heading, matching: find.byType(Row))
              .first;
          final icon = tester.widget<Icon>(
            find.descendant(of: sourceRow, matching: find.byType(Icon)),
          );
          expect(
            icon.icon,
            kind == 'primary'
                ? Symbols.hub_rounded
                : Symbols.account_tree_rounded,
          );
          expect(icon.fill, 0);
          expect(
            find.byKey(ValueKey('agent-message-source-id-${message.id}')),
            findsNothing,
          );
          expect(message.toolArguments?['source_agent_kind'], kind);
          final snapshot = scope.provider.snapshotWorkspaceConversation();
          scope.provider.clearConversation();
          scope.provider.restoreWorkspaceConversation(snapshot);
          expect(
            scope.provider.messages
                .firstWhere((item) => item.id == message.id)
                .toolArguments?['source_agent_kind'],
            kind,
          );
        },
      );
    }
  }

  testWidgets('raw HTML reply between agent messages remains visible', (
    tester,
  ) async {
    final createdAt = DateTime(2026, 11, 22, 1, 44, 25);
    final finishedAt = createdAt.add(const Duration(seconds: 86));
    final source = [
      '<!DOCTYPE html>',
      '<html>',
      '<body>',
      for (var index = 0; index < 177; index++)
        '  <p data-index="$index">A line of literal HTML source.</p>',
    ].join('\n');
    AiMessage incoming(String id, String text, DateTime time) => AiMessage(
      id: id,
      role: 'user',
      content: text,
      createdAt: time,
      toolName: 'agent_message',
      toolArguments: const {
        'source_agent_id': 'writer-0',
        'source_agent_title': 'Writer',
        'source_agent_kind': 'primary',
      },
    );
    scope.provider.restoreWorkspaceConversation({
      'history': [],
      'messages': [
        ConversationCodec.message(
          incoming('request-html', 'Send the HTML source.', createdAt),
        ),
        ConversationCodec.message(
          AiMessage(
            id: 'html-reply',
            role: 'assistant',
            content: source,
            createdAt: createdAt,
            finishedAt: finishedAt,
            elapsed: finishedAt.difference(createdAt),
            status: AiResponseStatus.stopped,
          ),
        ),
        ConversationCodec.message(
          incoming('stop-html', 'Stop sending the source.', finishedAt),
        ),
      ],
    });

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    final sourceBlock = find.byType(ChatCodeBlock);
    expect(sourceBlock, findsOneWidget);
    expect(tester.widget<ChatCodeBlock>(sourceBlock).text, source);
    expect(tester.widget<ChatCodeBlock>(sourceBlock).language, 'html');
    expect(
      find.byKey(const ValueKey('ai-message-time-html-reply')),
      findsOneWidget,
    );
    expect(find.text('Send the HTML source.'), findsNothing);
    expect(find.text('Stop sending the source.'), findsNothing);
    final orphan = find.byKey(const ValueKey('agent-incoming-stop-html'));
    await tester.ensureVisible(orphan);
    await tester.tap(
      find.descendant(of: orphan, matching: find.byType(InkWell)).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Stop sending the source.'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('agent-message-source-stop-html')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'async restored conversation opens at the latest message and preserves a valid reading position',
    (tester) async {
      await tester.runAsync(() => scope.provider.initialized);
      await scope.provider.saveService(
        name: 'Test',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['test'],
        apiKey: 'key',
      );
      await tester.runAsync(
        () => scope.provider.sendMessage(
          List.generate(80, (i) => 'History paragraph $i.').join('\n\n'),
        ),
      );
      final snapshot = scope.provider.snapshotWorkspaceConversation();
      scope.provider.clearConversation();
      final bucket = PageStorageBucket();
      Widget conversation() =>
          PageStorage(bucket: bucket, child: const AssistantPage());
      await tester.pumpWidget(app(content: conversation()));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ai-message-scroll')), findsNothing);
      await tester.runAsync(() async {
        await Future<void>.delayed(Duration.zero);
        scope.provider.restoreWorkspaceConversation(snapshot);
      });
      await tester.pumpAndSettle();
      final scroll = tester
          .widget<SingleChildScrollView>(
            find.byKey(const ValueKey('ai-message-scroll')),
          )
          .controller!;
      expect(scroll.position.maxScrollExtent, greaterThan(0));
      expect(scroll.position.extentAfter, lessThanOrEqualTo(1));
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.pumpWidget(app(content: const SizedBox.shrink()));
      await tester.pumpAndSettle();
      await tester.pumpWidget(app(content: conversation()));
      await tester.pumpAndSettle();
      final restored = tester
          .widget<SingleChildScrollView>(
            find.byKey(const ValueKey('ai-message-scroll')),
          )
          .controller!;
      expect(restored.offset, 0);
      expect(restored.position.extentAfter, greaterThan(120));
      expect(tester.takeException(), isNull);
    },
  );

  for (final stop in [false, true]) {
    testWidgets(
      'stream follows bottom until upward wheel interrupts and hides actions until terminal: stop=$stop',
      (tester) async {
        scope.dispose();
        final output = StreamController<List<int>>();
        addTearDown(output.close);
        scope = await createAssistantTestScope(
          theme: theme,
          language: language,
          shell: shell,
          splitView: splitView,
          client: MockClient.streaming((request, body) async {
            await body.drain<void>();
            return http.StreamedResponse(output.stream, 200);
          }),
        );
        await tester.runAsync(() => scope.provider.initialized);
        await scope.provider.saveService(
          name: 'Test',
          protocol: AiApiProtocol.openAiChatCompletions,
          baseUrl: 'https://example.test/v1',
          models: ['test'],
          apiKey: 'key',
        );
        await tester.pumpWidget(app(disableAnimations: stop));
        unawaited(scope.provider.sendMessage('Start'));
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pumpAndSettle();
        final replyId = scope.provider.messages.last.id;
        final userId = scope.provider.messages.first.id;
        final copy = find.byKey(ValueKey('ai-copy-message-$replyId'));
        final time = find.byKey(ValueKey('ai-message-time-$replyId'));
        final latest = find.byKey(const ValueKey('ai-scroll-to-latest'));
        expect(copy, findsNothing);
        expect(time, findsNothing);
        expect(find.byKey(ValueKey('ai-copy-message-$userId')), findsOneWidget);
        expect(latest, findsNothing);
        final list = find.byKey(const ValueKey('ai-message-scroll'));
        final scroll = tester.widget<SingleChildScrollView>(list).controller!;
        output.add(
          utf8.encode(
            'data: ' +
                jsonEncode({
                  'choices': [
                    {
                      'delta': {
                        'content': List.generate(
                          80,
                          (i) => 'Line $i: Streaming response.',
                        ).join('\n\n'),
                      },
                    },
                  ],
                }) +
                '\n\n',
          ),
        );
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pumpAndSettle();
        expect(scope.provider.busy, isTrue);
        expect(scroll.position.extentAfter, lessThanOrEqualTo(1));
        expect(latest, findsNothing);
        expect(copy, findsNothing);
        expect(time, findsNothing);
        for (final metricKey in [
          const ValueKey('ai-cache-usage-metric'),
          const ValueKey('ai-context-usage-metric'),
        ]) {
          final metric = find.byKey(metricKey);
          expect(metric, findsOneWidget);
          await tester.tap(metric);
          await tester.pumpAndSettle();
          await tester.tapAt(const Offset(10, 10));
          await tester.pumpAndSettle();
        }
        // 新一批输出触发跟随动画后，立即用真实滚轮向上打断。
        output.add(
          utf8.encode(
            'data: ' +
                jsonEncode({
                  'choices': [
                    {
                      'delta': {
                        'content': List.filled(
                          15,
                          '\n\nMore streaming text.',
                        ).join(),
                      },
                    },
                  ],
                }) +
                '\n\n',
          ),
        );
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));
        final wheelStart = scroll.offset;
        final visibleText = find
            .descendant(of: list, matching: find.bySubtype<RichText>())
            .evaluate()
            .map((element) => element.widget as RichText)
            .firstWhere((widget) => widget.text.toPlainText().trim().isNotEmpty)
            .text
            .toPlainText();
        final visibleAnchor = find.byWidgetPredicate(
          (widget) =>
              widget is RichText && widget.text.toPlainText() == visibleText,
        );
        final visibleAnchorTop = tester.getTopLeft(visibleAnchor).dy;
        await tester.sendEventToBinding(
          PointerScrollEvent(
            position: tester.getTopLeft(list) + const Offset(100, 100),
            scrollDelta: const Offset(0, -300),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));
        await tester.sendEventToBinding(
          PointerScrollEvent(
            position: tester.getTopLeft(list) + const Offset(100, 100),
            scrollDelta: const Offset(0, -300),
          ),
        );
        await tester.pumpAndSettle();
        final readingOffset = scroll.offset;
        // 正文窗口会校正滚动原点；阅读内容仍应随滚轮向下移动。
        expect(readingOffset, isNot(wheelStart));
        expect(tester.getTopLeft(visibleAnchor).dy, lessThan(visibleAnchorTop));
        expect(scroll.position.extentAfter, greaterThan(120));
        expect(latest, findsOneWidget);
        // 后续输出继续增长也不能拉走用户的阅读位置。
        final readingTop = tester.getTopLeft(visibleAnchor).dy;
        output.add(
          utf8.encode(
            'data: ${jsonEncode({
              'choices': [
                {
                  'delta': {'content': '\n\nLater output. ' * 100},
                },
              ],
            })}\n\n',
          ),
        );
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(visibleAnchor).dy, closeTo(readingTop, 1));
        expect(copy, findsNothing);
        // 点击回到最新消息恢复跟随。
        await tester.tap(latest);
        await tester.pumpAndSettle();
        expect(scroll.position.extentAfter, lessThanOrEqualTo(1));
        output.add(
          utf8.encode(
            'data: ${jsonEncode({
              'choices': [
                {
                  'delta': {'content': '\n\nFollowing again. ' * 40},
                },
              ],
            })}\n\n',
          ),
        );
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pumpAndSettle();
        expect(scroll.position.extentAfter, lessThanOrEqualTo(1));
        expect(latest, findsNothing);
        if (stop) {
          scope.provider.stopGeneration();
        } else {
          output.add(utf8.encode('data: [DONE]\n\n'));
          await tester.runAsync(output.close);
        }
        await pumpAssistantUntilIdle(tester);
        await tester.pumpAndSettle();
        expect(copy, findsOneWidget);
        expect(time, findsOneWidget);
        expect(
          scope.provider.messages.last.status,
          stop ? AiResponseStatus.stopped : AiResponseStatus.completed,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  final queueTab = find.byKey(const ValueKey('ai-pending-guidance'));
  final queueList = find.byKey(const ValueKey('ai-pending-guidance-scroll'));

  Future<void> expandQueue(WidgetTester tester) async {
    expect(queueList, findsOneWidget);
  }

  testWidgets('queued agent messages show their role, icon and complete ID', (
    tester,
  ) async {
    await tester.runAsync(() => scope.provider.initialized);
    await scope.provider.saveService(
      name: 'Test',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['test'],
      apiKey: 'key',
    );
    final gate = responseGate = Completer<void>();
    addTearDown(() {
      if (!gate.isCompleted) gate.complete();
    });
    unawaited(scope.provider.sendMessage('Start'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    const senders = [
      ('primary', '1794989955026711-0', 'main', Symbols.hub_rounded),
      (
        'permanent',
        '1794989955026711-1',
        'child',
        Symbols.account_tree_rounded,
      ),
    ];
    for (final (kind, id, role, _) in senders) {
      await scope.provider.receiveAgentMessage(
        sourceId: id,
        sourceTitle: 'Writer',
        sourceKind: kind,
        content: 'Queued $role report',
      );
    }
    await scope.provider.sendMessage('Human follow-up');
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final messages = scope.provider.pendingGuidance;
    expect(messages, hasLength(3));
    await expandQueue(tester);
    for (final (index, (_, id, role, icon)) in senders.indexed) {
      final message = messages[index];
      final item = find.descendant(
        of: queueList,
        matching: find.byKey(ValueKey(message.id)),
      );
      expect(
        find.descendant(of: item, matching: find.byIcon(icon)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: item,
          matching: find.text('From $role agent: Writer'),
        ),
        findsOneWidget,
      );
      final sourceId = find.descendant(
        of: item,
        matching: find.text('Agent ID: $id'),
      );
      expect(sourceId, findsOneWidget);
      expect(
        tester.getRect(sourceId).bottom,
        lessThanOrEqualTo(tester.getRect(find.text(message.content)).top),
      );
    }
    await tester.drag(queueList, const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(find.text('Human follow-up'), findsOneWidget);
    expect(
      find.byKey(ValueKey('agent-message-source-${messages.last.id}')),
      findsNothing,
    );
    expect(
      find.byKey(ValueKey('agent-message-source-id-${messages.last.id}')),
      findsNothing,
    );
    gate.complete();
    await pumpAssistantUntilIdle(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('user queue opens automatically and returns to the plan', (
    tester,
  ) async {
    await tester.runAsync(() => scope.provider.initialized);
    await scope.provider.saveService(
      name: 'Test',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['test'],
      apiKey: 'key',
    );
    responseGate = Completer<void>();
    final provider = scope.provider;
    provider.editTaskPlan(
      [
        {'op': 'create', 'title': 'Current step'},
      ],
      expectedRevision: 0,
      newGroupTitle: 'Current plan',
    );
    unawaited(provider.sendMessage('Start'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final focus = tester
        .widget<ChatComposer>(find.byType(ChatComposer))
        .focusNode;
    focus.requestFocus();
    await tester.pump();
    await provider.sendMessage('First queued');
    await tester.pumpAndSettle();
    expect(queueList, findsOneWidget);
    expect(focus.hasFocus, isTrue);
    Finder handle(String id) => find.byKey(ValueKey('ai-queue-drag-$id'));
    expect(handle(provider.pendingGuidance.single.id), findsNothing);
    await provider.sendMessage('Second queued');
    await tester.pumpAndSettle();
    expect(queueList, findsOneWidget);
    final ids = provider.pendingGuidance.map((m) => m.id).toList();
    expect(ids, hasLength(2));
    for (final id in ids) {
      expect(find.byKey(ValueKey('ai-queue-guidance-$id')), findsNothing);
      expect(
        find.byKey(ValueKey('ai-independent-guidance-$id')),
        findsOneWidget,
      );
      expect(provider.isIndependentPending(id), isFalse);
    }
    expect(provider.queuedTasks.map((m) => m.id), orderedEquals(ids));
    final first = handle(ids.first);
    final second = handle(ids.last);
    expect(first, findsOneWidget);
    expect(second, findsOneWidget);
    final target = tester.getCenter(second);
    final gesture = await tester.startGesture(tester.getCenter(first));
    await gesture.moveBy(const Offset(0, 20));
    await tester.pump();
    await gesture.moveTo(target - const Offset(0, 10));
    await tester.pump(const Duration(milliseconds: 300));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(provider.queuedTasks.map((m) => m.id), orderedEquals(ids.reversed));
    expect(requests, 1);
    responseGate!.complete();
    await pumpAssistantUntilIdle(tester);
    expect(queueList, findsNothing);
    expect(find.byKey(const ValueKey('ai-task-plan-metric')), findsOneWidget);
    expect(provider.queuedTasks, isEmpty);
    expect(
      provider.messages.where((m) => m.role == 'user').map((m) => m.content),
      orderedEquals(['Start', 'Second queued', 'First queued']),
    );
  });
  testWidgets('queued message heading stays fixed while items scroll', (
    tester,
  ) async {
    await tester.runAsync(() => scope.provider.initialized);
    await scope.provider.saveService(
      name: 'Test',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['test'],
      apiKey: 'key',
    );
    responseGate = Completer<void>();
    unawaited(scope.provider.sendMessage('Start'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    final image = AiImageAttachment(
      name: 'draft.png',
      bytes: base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=',
      ),
      mimeType: 'image/png',
    );
    for (var i = 0; i < 9; i++) {
      await scope.provider.sendMessage(
        i == 1 ? 'First line\nSecond line' : 'Queued item $i',
        attachments: i == 2 ? [image] : const [],
      );
    }
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final list = queueList;
    void expectQueueInsideComposer() {
      expect(
        find.descendant(of: find.byType(ChatComposer), matching: list),
        findsOneWidget,
      );
    }

    expectQueueInsideComposer();
    expect(scope.provider.pendingGuidance, hasLength(9));
    final controller = tester.widget<ReorderableList>(list).controller!;
    expect(
      ScrollbarTheme.of(tester.element(list)).crossAxisMargin,
      AppScrollBehavior.scrollbarEdgeInset - 4,
    );
    final conversation = find.byKey(const ValueKey('ai-message-scroll'));
    expect(
      ScrollbarTheme.of(tester.element(conversation)).crossAxisMargin,
      AppScrollBehavior.scrollbarEdgeInset,
    );
    Finder surfaceAt(int index) => find.byKey(
      ValueKey(
        'ai-queued-message-surface-${scope.provider.pendingGuidance[index].id}',
      ),
    );
    BorderRadiusGeometry? radiusOf(Finder surface) =>
        (tester.widget<DecoratedBox>(surface).decoration as BoxDecoration)
            .borderRadius;
    final singleLine = surfaceAt(0);
    final multiLine = surfaceAt(1);
    final singleHeight = tester.getSize(singleLine).height;
    expect(tester.getSize(multiLine).height, greaterThan(singleHeight));
    expect(radiusOf(singleLine), BorderRadius.circular(singleHeight / 2));
    expect(radiusOf(multiLine), radiusOf(singleLine));
    expect(tester.getSize(surfaceAt(2)).height, greaterThan(64));
    for (var i = 0; i < 3; i++) {
      final id = scope.provider.pendingGuidance[i].id;
      final handle = find.byKey(ValueKey('ai-queue-drag-$id'));
      expect(tester.getCenter(handle).dy, tester.getCenter(surfaceAt(i)).dy);
    }
    final headingRect = tester.getRect(
      find.descendant(of: queueTab, matching: find.byType(Text)).first,
    );
    final firstItem = find.byKey(
      ValueKey(scope.provider.pendingGuidance.first.id),
      skipOffstage: false,
    );
    final initialItemTop = tester.getTopLeft(firstItem).dy;
    expect(controller.position.maxScrollExtent, greaterThan(0));
    expect(headingRect.bottom, lessThanOrEqualTo(tester.getRect(list).top));
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(list),
        scrollDelta: const Offset(0, 120),
      ),
    );
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(0));
    expect(tester.getTopLeft(firstItem).dy, lessThan(initialItemTop));
    expect(
      tester.getRect(
        find.descendant(of: queueTab, matching: find.byType(Text)).first,
      ),
      headingRect,
    );
    tester.widget<ChatComposer>(find.byType(ChatComposer)).onAttachmentsChanged(
      [image],
    );
    await tester.pumpAndSettle();
    expectQueueInsideComposer();
    final divider = find.byKey(const ValueKey('ai-queue-attachments-divider'));
    expect(divider, findsOneWidget);
    expect(tester.widget<Divider>(divider).color, theme.themeData.dividerColor);
    final attachmentsList = find.byKey(const ValueKey('ai-attachments-scroll'));
    expect(
      find.descendant(of: find.byType(ChatComposer), matching: attachmentsList),
      findsOneWidget,
    );
    expect(
      find.descendant(of: attachmentsList, matching: find.byType(Image)),
      findsOneWidget,
    );
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pumpAndSettle();
    final lastQueue = find.byKey(
      ValueKey(scope.provider.pendingGuidance.last.id),
    );
    expect(
      tester.getRect(lastQueue).bottom,
      closeTo(tester.getRect(list).bottom, .1),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('ai-pending-guidance'))).height,
      lessThanOrEqualTo(174),
    );
    expect(tester.takeException(), isNull);
    scope.provider.stopGeneration();
    responseGate!.complete();
    await pumpAssistantUntilIdle(tester);
  });

  testWidgets(
    'workspace remains available after completion on wide and narrow screens',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1100, 680));
      await tester.runAsync(() => scope.provider.initialized);
      await scope.provider.saveService(
        name: 'Test',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['test'],
        apiKey: 'key',
      );
      final steps = [
        AiProcessingStep(
          name: 'write_file',
          succeeded: true,
          arguments: const {
            'path': 'lib/chat.dart',
            'expected_content': "const label = '放大终端';",
            'content': "const label = '展开终端';",
          },
        ),
        AiProcessingStep(
          name: 'run_command',
          succeeded: true,
          arguments: const {
            'executable': 'flutter',
            'arguments': ['test'],
            'working_directory': 'C:/demo',
          },
          output: jsonEncode({
            'process_id': 'demo-1',
            'running': false,
            'exit_code': 0,
            'output': '00:01 +1: workspace layout\n00:02 +2: terminal navigation\n00:03 +3: All tests passed!\n',
          }),
        ),
      ];
      final reply = AiMessage(
        id: 'preview-reply',
        role: 'assistant',
        model: 'test',
        content:
            '已将「放大终端」改为「展开终端」。现在可以在右侧查看命令输出，左侧继续聊天。\n\n**验证结果**\n\n三个示例测试均已通过。',
        status: AiResponseStatus.completed,
        elapsed: const Duration(seconds: 12),
        finishedAt: DateTime.now(),
        processingSteps: steps,
        processEvents: [
          for (final (i, step) in steps.indexed)
            AiProcessEvent(
              type: AiProcessEventType.action,
              action: step,
              elapsed: Duration(seconds: 3 + 5 * i),
            ),
        ],
      );
      scope.provider.restoreWorkspaceConversation({
        'messages': [
          ConversationCodec.message(
            AiMessage(
              id: 'preview-input',
              role: 'user',
              content: '把终端入口改成「展开终端」，然后跑一下测试。',
            ),
          ),
          ConversationCodec.message(reply),
        ],
        'history': <Map<String, Object?>>[],
      });
      await tester.pumpWidget(app(locale: 'zh'));
      await tester.pumpAndSettle();
      final header = find.byKey(
        ValueKey('ai-response-details-${scope.provider.messages.last.id}'),
      );
      await tester.tap(header);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('workspace-open')));
      await tester.pumpAndSettle();
      final changesToggle = find.byKey(
        const ValueKey('message-changes-toggle-preview-reply'),
      );
      expect(
        tester
            .getTopLeft(
              find.descendant(
                of: changesToggle,
                matching: find.byIcon(Symbols.chevron_right_rounded),
              ),
            )
            .dx,
        lessThan(
          tester
              .getTopLeft(
                find.descendant(
                  of: changesToggle,
                  matching: find.text('1 个文件已修改'),
                ),
              )
              .dx,
        ),
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('message-review-preview-reply')),
          matching: find.text('审阅'),
        ),
        findsOneWidget,
      );
      expect(find.text('审阅'), findsNWidgets(2));
      expect(find.text('终端'), findsOneWidget);
      expect(find.text('chat.dart'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('review-file-lib/chat.dart')));
      await tester.pumpAndSettle();
      await capture(tester, 'chat-workspace');
      await tester.tap(find.byKey(const ValueKey('workspace-close')));
      await tester.pumpAndSettle();
      final turnRail = find.byKey(const ValueKey('workspace-turn-rail'));
      expect(turnRail, findsOneWidget);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(turnRail));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('workspace-turn-popover')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('workspace-turn-popover')));
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .descendant(
              of: find.byKey(const ValueKey('ai-message-scroll')),
              matching: find.byIcon(Symbols.terminal_rounded),
            )
            .last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('terminal-expand')));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      await capture(tester, 'chat-terminal');
      await tester.tap(find.byKey(const ValueKey('workspace-tab-0')));
      await tester.pumpAndSettle();
      expect(find.text('chat.dart'), findsWidgets);
      await capture(tester, 'chat-changes');
      final panel = find.byKey(const ValueKey('workspace-panel'));
      await tester.tap(find.byKey(const ValueKey('workspace-maximize')));
      await tester.pumpAndSettle();
      expect(tester.getSize(panel).width, 1100);
      await tester.tap(find.byKey(const ValueKey('workspace-maximize')));
      await tester.binding.setSurfaceSize(const Size(390, 680));
      await tester.pumpAndSettle();
      expect(tester.getSize(panel).width, 390);
      await tester.tap(find.byKey(const ValueKey('workspace-close')));
      await tester.pumpAndSettle();
      expect(header, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('workspace tasks exclude completed chat turns', (tester) async {
    await tester.runAsync(() => scope.provider.initialized);
    scope.provider.restoreWorkspaceConversation({
      'messages': [
        ConversationCodec.message(
          AiMessage(id: 'question', role: 'user', content: 'Just chatting'),
        ),
        ConversationCodec.message(
          AiMessage(
            id: 'answer',
            role: 'assistant',
            content: 'Hello',
            finishedAt: DateTime.now(),
          ),
        ),
      ],
      'history': <Map<String, Object?>>[],
    });
    await tester.pumpWidget(app(locale: 'zh'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('workspace-open')));
    await tester.pumpAndSettle();
    final tabs = tester.getSize(find.byKey(const ValueKey('workspace-tabs')));
    expect(tabs.height, 34);
    final order = [
      for (final i in [2, 3, 0, 1])
        tester.getTopLeft(find.byKey(ValueKey('workspace-tab-$i'))).dx,
    ];
    expect(order, orderedEquals([...order]..sort()));
    for (var i = 0; i < 4; i++) {
      expect(
        tester.getSize(find.byKey(ValueKey('workspace-tab-$i'))).height,
        28,
      );
    }
    // The first open should show task records without a tab click.
    final panel = find.byKey(const ValueKey('workspace-panel'));
    expect(
      find.descendant(of: panel, matching: find.text('暂无任务')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: panel, matching: find.text('Just chatting')),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('workspace-tab-3')));
    await tester.pumpAndSettle();
    expect(find.text('暂无计划'), findsOneWidget);
    expect(scope.provider.messages.first.content, 'Just chatting');
  });

  testWidgets(
    'workspace stays accessible when idle and resizes independently',
    (tester) async {
      await tester.runAsync(() => scope.provider.initialized);
      await tester.pumpWidget(app());
      final open = find.byKey(const ValueKey('workspace-open'));
      final panel = find.byKey(const ValueKey('workspace-panel'));
      expect(panel, findsNothing);
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('workspace-close'))).dx -
            tester
                .getTopRight(find.byKey(const ValueKey('workspace-maximize')))
                .dx,
        6,
      );
      for (final id in ['maximize', 'close']) {
        final button = tester.widget<TitleBarIconButton>(
          find.byKey(ValueKey('workspace-$id')),
        );
        expect(button.size, 28);
        expect(button.iconSize, 18);
        expect(button.backgroundColor, button.theme.primary);
        expect(button.hoverColor, isNull);
        expect(button.surfaceColor, button.theme.primary);
      }
      final width = tester.getSize(panel).width;
      await tester.drag(
        find.byKey(const ValueKey('workspace-divider')),
        const Offset(-65, 0),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(panel).width, greaterThan(width));
      final handle = find.byKey(const ValueKey('workspace-divider'));
      final viewport = find.byKey(const ValueKey('workspace-viewport'));
      final expanded = tester.getSize(panel).width;
      final drag = await tester.startGesture(tester.getCenter(handle));
      // Cross the gesture recognizer's touch slop before testing the threshold.
      await drag.moveBy(const Offset(32, 0));
      await tester.pump();
      await drag.moveBy(Offset(expanded - 112, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.getSize(viewport).width, inExclusiveRange(0, expanded));
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      await drag.moveBy(const Offset(-260, 0));
      await tester.pumpAndSettle();
      expect(tester.getSize(panel).width, closeTo(340, 1));
      await drag.up();
      await tester.pumpAndSettle();
      for (final tab in [1, 0]) {
        final target = find.byKey(ValueKey('workspace-tab-$tab'));
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.byKey(const ValueKey('workspace-close')));
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      await tester.drag(handle, const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(panel, findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('workspace-close')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 110));
      expect(
        tester.getSize(viewport).width,
        inExclusiveRange(0, tester.getSize(panel).width),
      );
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      expect(open, findsOneWidget);
    },
  );

  testWidgets('memory cleanup keeps stop available until cancelled', (
    tester,
  ) async {
    scope.dispose();
    final folder = Directory.systemTemp.createTempSync('memory-ui-');
    final db = AgentStorage(path: '${folder.path}/test.db');
    final gate = Completer<void>();
    addTearDown(() async {
      if (!gate.isCompleted) gate.complete();
      await db.close();
      folder.deleteSync(recursive: true);
    });
    scope = await createAssistantTestScope(
      theme: theme,
      language: language,
      shell: shell,
      splitView: splitView,
      storage: db,
      client: MockClient((request) async {
        if (++requests > 1) await gate.future;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': 'Reply ready'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final assistant = scope.provider;
    await tester.runAsync(() => assistant.initialized);
    await assistant.saveService(
      name: 'Test',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['test'],
      apiKey: 'key',
    );
    await tester.pumpWidget(app());
    await tester.runAsync(() => assistant.sendMessage('Remember this'));
    await tester.pump();
    expect(assistant.busy, isFalse);
    expect(
      find.textContaining('Organizing long-term memories', findRichText: true),
      findsOneWidget,
    );
    expect(find.textContaining('Completed', findRichText: true), findsNothing);
    final stop = find.byKey(const ValueKey('ai-stop-button'));
    final send = find.byKey(const ValueKey('ai-send-button'));
    final field = find.byKey(const ValueKey('ai-message-input'));
    expect(stop, findsOneWidget);
    await tester.enterText(field, 'Next');
    await tester.pump();
    expect(send, findsOneWidget);
    await tester.enterText(field, '');
    await tester.pump();
    await tester.tap(stop);
    gate.complete();
    await tester.runAsync(
      () async => await assistant.pendingMemoryConsolidation,
    );
    await tester.pump();
    expect(stop, findsNothing);
    expect(send, findsOneWidget);
    expect(
      find.textContaining('Completed', findRichText: true),
      findsOneWidget,
    );
    expect(assistant.messages.last.content, 'Reply ready');
    expect(assistant.manuallyPaused, isFalse);
  });

  testWidgets(
    'turn rail folds empty interrupted segments without losing time',
    (tester) async {
      final a = scope.provider;
      await tester.runAsync(() => a.initialized);
      AiMessage segment(String id, String? prev, String? next, String body) =>
          AiMessage(
            id: id,
            role: 'assistant',
            content: body,
            flowInputId: 'original',
            previousReplyId: prev,
            nextReplyId: next,
            status: AiResponseStatus.completed,
            elapsed: const Duration(seconds: 2),
            processEvents: const [
              AiProcessEvent(
                type: AiProcessEventType.status,
                elapsed: Duration(seconds: 1),
                status: AiResponseStatus.executingTools,
              ),
            ],
          );
      final rows = [
        const AiMessage(id: 'original', role: 'user', content: 'Original'),
        segment('start', null, 'empty', 'Visible start'),
        const AiMessage(id: 'question', role: 'user', content: 'Question'),
        const AiMessage(
          id: 'answer',
          role: 'assistant',
          content: 'Answer',
          flowInputId: 'question',
        ),
        segment('empty', 'start', 'empty2', ''),
        segment('empty2', 'empty', 'end', ' '),
        segment('end', 'empty2', null, 'Visible end'),
      ];
      a.restoreWorkspaceConversation({
        'messages': rows.map(ConversationCodec.message).toList(),
        'history': <Map<String, Object?>>[],
      });
      expect(a.messages, hasLength(7));
      expect(a.chatMessages.map((m) => m.id), [
        'original',
        'start',
        'question',
        'answer',
        'end',
      ]);
      expect(a.chatMessages.last.elapsed, const Duration(seconds: 6));
      expect(
        a.chatMessages.last.processEvents.map((e) => e.elapsed.inSeconds),
        [1, 3, 5],
      );
      final active = ValueNotifier<String?>('end');
      addTearDown(active.dispose);
      final jumps = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ConversationTurnRail(
              assistant: a,
              theme: MaterialPalette.create(ThemeType.light),
              activeTurnId: active,
              onJumpToMessage: jumps.add,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('outline-anchor-empty')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('outline-anchor-end')));
      expect(jumps, ['end']);
    },
  );

  testWidgets('agent turn rail targets replies and merges guidance', (
    tester,
  ) async {
    final assistant = scope.provider;
    await tester.runAsync(() => assistant.initialized);
    AiMessage input(String id, String mode) => AiMessage(
      id: id,
      role: 'user',
      content: 'Check $id',
      toolName: 'agent_message',
      toolArguments: {
        'source_agent_id': 'main',
        'source_agent_title': 'Writer',
        'source_agent_kind': 'primary',
        'delivery_mode': mode,
      },
    );
    AiMessage reply(String id) => AiMessage(
      id: 'reply-$id',
      role: 'assistant',
      content: 'Done',
      flowInputId: id,
      elapsed: const Duration(seconds: 1),
      status: AiResponseStatus.completed,
    );
    final messages = [
      input('first', 'initial'),
      reply('first'),
      input('hint', 'guide'),
      reply('hint'),
      input('second', 'queue'),
      reply('second'),
    ];
    assistant.restoreWorkspaceConversation({
      'messages': messages.map(ConversationCodec.message).toList(),
      'history': <Map<String, Object?>>[],
    });
    final active = ValueNotifier<String?>('hint');
    addTearDown(active.dispose);
    final jumps = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConversationTurnRail(
            assistant: assistant,
            theme: MaterialPalette.create(ThemeType.light),
            activeTurnId: active,
            onJumpToMessage: jumps.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Finder node(String id) => find.byKey(ValueKey('outline-anchor-$id'));
    expect(node('hint'), findsNothing);
    expect(node('first'), findsOneWidget);
    expect(node('second'), findsOneWidget);
    final mouse = await tester.createGesture(kind: ui.PointerDeviceKind.mouse);
    await mouse.addPointer();
    await mouse.moveTo(tester.getCenter(node('first')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Main agent · Writer · Check first'),
      findsOneWidget,
    );
    await mouse.removePointer();
    await tester.pumpAndSettle();
    await tester.tap(node('first'));
    await tester.tap(node('second'));
    expect(jumps, ['reply-first', 'reply-second']);
  });

  for (final mode in [ThemeType.light, ThemeType.dark]) {
    testWidgets('turn rail separates reading and running colors ($mode)', (
      tester,
    ) async {
      final assistant = scope.provider;
      await tester.runAsync(() => assistant.initialized);
      await assistant.saveService(
        name: 'Test',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['test'],
        apiKey: 'key',
      );
      final gate = responseGate = Completer<void>();
      unawaited(assistant.sendMessage('Running task'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      final id = assistant.taskFlows.single.input.id;
      final active = ValueNotifier<String?>(id);
      addTearDown(active.dispose);
      final palette = MaterialPalette.create(mode);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ConversationTurnRail(
              assistant: assistant,
              theme: palette,
              activeTurnId: active,
              onJumpToMessage: (_) {},
            ),
          ),
        ),
      );
      BoxDecoration dot() =>
          tester
                  .widget<AnimatedContainer>(
                    find.descendant(
                      of: find.byKey(ValueKey('outline-anchor-$id')),
                      matching: find.byType(AnimatedContainer),
                    ),
                  )
                  .decoration!
              as BoxDecoration;
      expect(dot().color, palette.basePrimary);
      expect(dot().boxShadow, isNull);
      active.value = 'another-turn';
      await tester.pumpAndSettle();
      expect(dot().color, const Color(0xFF3FB950));
      expect(dot().boxShadow, isNull);
      gate.complete();
      await pumpAssistantUntilIdle(tester);
      await tester.pump(const Duration(milliseconds: 250));
      active.value = id;
      await tester.pumpAndSettle();
      expect(dot().color, palette.basePrimary);
      expect(dot().boxShadow, isNull);
    });
  }

  testWidgets(
    'quick question shows a waiting row without completing the active task',
    (tester) async {
      await tester.runAsync(() => scope.provider.initialized);
      final assistant = scope.provider;
      await assistant.saveService(
        name: 'Test',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['test'],
        apiKey: 'key',
      );
      final gate = responseGate = Completer<void>();
      await tester.pumpWidget(app());
      unawaited(assistant.sendMessage('Original task'));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      final original = assistant.messages.last;
      await assistant.sendMessage('Quick question text');
      await tester.pumpAndSettle();
      await expandQueue(tester);
      final question = assistant.pendingGuidance.single;
      await tester.tap(
        find.byKey(ValueKey('ai-independent-guidance-${question.id}')),
      );
      await tester.pumpAndSettle();
      expect(assistant.pendingGuidance, isEmpty);
      expect(assistant.messages.last.id, question.id);
      expect(assistant.currentFlowReply!.finishedAt, isNull);
      expect(queueTab, findsNothing);
      expect(find.text('Quick question text'), findsOneWidget);
      final questionRow = find.byKey(
        ValueKey('ai-message-paint-${question.id}'),
      );
      final originalRow = find.byKey(
        ValueKey('ai-message-paint-${original.id}'),
      );
      final divider = find.descendant(
        of: originalRow,
        matching: find.byType(Divider),
      );
      double gapAfter(Finder item) =>
          tester.getTopLeft(questionRow).dy - tester.getBottomLeft(item).dy;
      expect(gapAfter(divider), closeTo(16, 0.1));
      final header = find.byKey(ValueKey('ai-response-details-${original.id}'));
      await tester.tap(header);
      await tester.pumpAndSettle();
      final details = find.descendant(
        of: originalRow,
        matching: find.byKey(const ValueKey('ai-response-details-expanded')),
      );
      expect(gapAfter(details), closeTo(16, 0.1));
      await tester.tap(header);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Waiting for task switch', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('Completed', findRichText: true),
        findsNothing,
      );
      final pending = assistant.chatMessages.last;
      expect(pending.flowInputId, question.id);
      expect(
        find.byKey(ValueKey('ai-response-details-${pending.id}')),
        findsOneWidget,
      );
      final copy = find.byKey(ValueKey('ai-copy-message-${original.id}'));
      expect(copy, findsNothing);
      expect(requests, 1);
      gate.complete();
      await pumpAssistantUntilIdle(tester);
      await tester.pumpAndSettle();
      expect(requests, 2);
      expect(
        assistant.messages.where((m) => m.id == question.id),
        hasLength(1),
      );
      expect(assistant.messages.last.id, pending.id);
      expect(
        assistant.messages.last.elapsed!,
        greaterThanOrEqualTo(pending.elapsed!),
      );
      expect(assistant.messages[1].content, 'Ready to help with LilygoBox.');
      expect(tester.widget<TitleBarIconButton>(copy).onPressed, isNotNull);
      expect(gapAfter(copy), closeTo(16, 0.1));
    },
  );

  testWidgets('running turns show manual guidance in chat immediately', (
    tester,
  ) async {
    await tester.runAsync(() => scope.provider.initialized);
    await scope.provider.saveService(
      name: 'Test',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['test'],
      apiKey: 'key',
    );
    responseGate = Completer<void>();
    await tester.pumpWidget(app());
    final field = find.byKey(const ValueKey('ai-message-input'));
    await tester.enterText(field, 'Start');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    expect(scope.provider.busy, isTrue);
    await tester.enterText(field, 'Please use Chinese');
    await tester.pump();
    final send = find.byKey(const ValueKey('ai-queue-button'));
    expect(send, findsOneWidget);
    expect(find.byKey(const ValueKey('ai-steer-button')), findsNothing);
    expect(find.byKey(const ValueKey('ai-send-button')), findsNothing);
    expect(find.bySemanticsLabel('Queue task'), findsOneWidget);
    expect(
      tester.widget<TitleBarIconButton>(send).icon,
      Symbols.playlist_add_rounded,
    );
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(queueTab, findsOneWidget);
    expect(queueList, findsOneWidget);
    expect(scope.provider.messages, hasLength(2));
    expect(requests, 1);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    expect(tester.widget<TextField>(field).focusNode!.hasFocus, isFalse);
    expect(find.byKey(const ValueKey('ai-stop-button')), findsOneWidget);
    await tester.enterText(field, 'Discard this one');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await expandQueue(tester);
    final discarded = scope.provider.pendingGuidance.last;
    await tester.tap(
      find.byKey(ValueKey('ai-remove-guidance-${discarded.id}')),
    );
    await tester.pumpAndSettle();
    expect(scope.provider.pendingGuidance.single.content, 'Please use Chinese');
    final queued = scope.provider.pendingGuidance.single;
    expect(scope.provider.isIndependentPending(queued.id), isFalse);
    expect(find.byKey(const ValueKey('ai-parked-task-count')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('workspace-open')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('workspace-panel')), findsOneWidget);
    expect(find.byType(AppDialog), findsNothing);
    Finder action(String name) =>
        find.byKey(ValueKey('queued-$name-${queued.id}'));
    final buttons = ['insert', 'guide', 'edit', 'remove'].map(action).toList();
    expect(buttons.map((f) => tester.widget<TitleBarIconButton>(f).icon), [
      Symbols.bolt_rounded,
      Symbols.near_me_rounded,
      Symbols.edit_rounded,
      Symbols.close_rounded,
    ]);
    for (var i = 1; i < buttons.length; i++) {
      expect(
        tester.getCenter(buttons[i]).dx,
        greaterThan(tester.getCenter(buttons[i - 1]).dx),
      );
    }
    await tester.tap(find.byKey(const ValueKey('workspace-close')));
    await tester.pumpAndSettle();
    final independent = find.byKey(
      ValueKey('ai-independent-guidance-${queued.id}'),
    );
    expect(
      tester.widget<TitleBarIconButton>(independent).icon,
      Symbols.bolt_rounded,
    );
    expect(find.bySemanticsLabel('Insert task'), findsOneWidget);
    expect(find.bySemanticsLabel('Guide task'), findsOneWidget);
    final guide = find.byKey(ValueKey('ai-steer-guidance-${queued.id}'));
    expect(
      tester.widget<TitleBarIconButton>(guide).icon,
      Symbols.near_me_rounded,
    );
    await tester.tap(find.byKey(ValueKey('ai-edit-guidance-${queued.id}')));
    await tester.pumpAndSettle();
    expect(scope.provider.pendingGuidance, isEmpty);
    expect(
      tester.widget<TextField>(field).controller!.text,
      'Please use Chinese',
    );
    expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
    expect(
      find.byKey(ValueKey('ai-edit-queue-input-${queued.id}')),
      findsNothing,
    );
    await tester.tap(send);
    await tester.pumpAndSettle();
    final next = scope.provider.pendingGuidance.single;
    await tester.enterText(field, 'Draft');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('workspace-open')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('queued-edit-${next.id}')));
    await tester.pumpAndSettle();
    expect(scope.provider.pendingGuidance, isEmpty);
    expect(
      tester.widget<TextField>(field).controller!.text,
      'Please use Chinese\nDraft',
    );
    await tester.tap(find.byKey(const ValueKey('workspace-close')));
    await tester.pumpAndSettle();
    await tester.enterText(field, 'Use Chinese briefly');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(
      scope.provider.pendingGuidance.single.content,
      'Use Chinese briefly',
    );
    await expandQueue(tester);
    await capture(tester, 'pending-guidance');
    final edited = scope.provider.pendingGuidance.single;
    // 请求可在同一帧取消并切到新消息，直接记录过渡状态，不要求它持续到动画结束。
    var sawSteer = false;
    void observeSteer() {
      sawSteer |=
          scope.provider.pendingTurnSteerId == edited.id &&
          scope.provider.pendingGuidance.isEmpty &&
          scope.provider.messages.last.id == edited.id;
    }

    scope.provider.addListener(observeSteer);
    await tester.tap(find.byKey(ValueKey('ai-steer-guidance-${edited.id}')));
    await tester.pumpAndSettle();
    scope.provider.removeListener(observeSteer);
    expect(sawSteer, isTrue);
    if (scope.provider.pendingTurnSteerId != null) {
      expect(queueTab, findsNothing);
      expect(find.text('Use Chinese briefly'), findsOneWidget);
      expect(requests, 1);
    } else {
      expect(scope.provider.messages[2].content, edited.content);
      expect(requests, 2);
    }
    responseGate!.complete();
    await pumpAssistantUntilIdle(tester);
    await tester.pumpAndSettle();
    expect(requests, 2);
    expect(queueTab, findsNothing);
    expect(find.text('Waiting to apply guidance…'), findsNothing);
    expect(find.text('Use Chinese briefly'), findsOneWidget);
    expect(scope.provider.messages, hasLength(4));
    expect(scope.provider.messages[2].role, 'user');
    expect(scope.provider.messages[2].content, 'Use Chinese briefly');
    final reply = scope.provider.messages.last;
    await tester.tap(find.byKey(ValueKey('ai-response-details-${reply.id}')));
    await tester.pumpAndSettle();
    expect(find.text('User guidance'), findsNothing);
    expect(
      (jsonDecode(requestBodies.last)['messages'] as List).last['content'],
      'Use Chinese briefly',
    );
  });

  testWidgets('Ctrl+V reaches the image paste action inside the text field', (
    tester,
  ) async {
    final input = TextEditingController();
    final focus = FocusNode();
    final scroll = ScrollController();
    addTearDown(input.dispose);
    addTearDown(focus.dispose);
    addTearDown(scroll.dispose);
    final bytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=',
    );
    var reads = 0;
    List<AiImageAttachment> attachments = [];
    await tester.pumpWidget(
      app(
        content: Align(
          alignment: Alignment.bottomCenter,
          child: ChatComposer(
            input: input,
            focusNode: focus,
            scrollController: scroll,
            theme: theme.themeData,
            assistant: scope.provider,
            ready: true,
            onSend: (_) {},
            attachments: const [],
            onAttachmentsChanged: (value) => attachments = value,
            readClipboardImage: () async {
              reads++;
              return bytes;
            },
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('ai-message-input')));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(reads, 1);
    expect(attachments.single.bytes, bytes);
    expect(input.text, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final withAttachment in [false, true]) {
    testWidgets(
      'text paste collapses selection with attachment: $withAttachment',
      (tester) async {
        final input = TextEditingController();
        final focus = FocusNode();
        final scroll = ScrollController();
        addTearDown(input.dispose);
        addTearDown(focus.dispose);
        addTearDown(scroll.dispose);
        final image = AiImageAttachment(
          name: 'image.png',
          bytes: base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=',
          ),
          mimeType: 'image/png',
        );
        await tester.pumpWidget(
          app(
            content: Align(
              alignment: Alignment.bottomCenter,
              child: ChatComposer(
                input: input,
                focusNode: focus,
                scrollController: scroll,
                theme: theme.themeData,
                assistant: scope.provider,
                ready: true,
                onSend: (_) {},
                attachments: withAttachment ? [image] : const [],
                onAttachmentsChanged: (_) {},
                readClipboardImage: () async => null,
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const ValueKey('ai-message-input')));
        var clipboardText = '';
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async => call.method == 'Clipboard.getData'
              ? {'text': clipboardText}
              : null,
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        Future<void> paste(String clipboard) async {
          clipboardText = clipboard;
          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          await tester.pumpAndSettle();
        }

        input.value = const TextEditingValue(
          text: 'abcOLDxyz',
          selection: TextSelection(baseOffset: 6, extentOffset: 3),
        );
        await paste('新文字');
        expect(input.text, 'abc新文字xyz');
        expect(input.selection, const TextSelection.collapsed(offset: 6));
        await tester.enterText(
          find.byKey(const ValueKey('ai-message-input')),
          'abc新文字!xyz',
        );
        input.selection = const TextSelection.collapsed(offset: 7);
        await paste('123');
        expect(input.text, 'abc新文字!123xyz');
        expect(input.selection, const TextSelection.collapsed(offset: 10));
        input.value = const TextEditingValue(
          text: 'abc',
          selection: TextSelection(baseOffset: 0, extentOffset: 3),
        );
        await paste('abc');
        expect(input.text, 'abc');
        expect(input.selection, const TextSelection.collapsed(offset: 3));
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('text-only capability blocks image sends and history replay', (
    tester,
  ) async {
    await tester.runAsync(() => scope.provider.initialized);
    final id = await scope.provider.saveService(
      name: 'Gateway',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['chat'],
      apiKey: 'key',
      imageInputs: {'chat': AiImageInput.unsupported},
    );
    final image = AiImageAttachment(
      name: 'image.png',
      bytes: base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=',
      ),
      mimeType: 'image/png',
    );
    await scope.provider.sendMessage('Describe', attachments: [image]);
    expect(requests, 0);
    expect(scope.provider.messages, isEmpty);
    await scope.provider.saveService(
      id: id,
      name: 'Gateway',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['chat'],
      imageInputs: {},
    );
    await tester.runAsync(
      () => scope.provider.sendMessage('Describe', attachments: [image]),
    );
    expect(requests, 1);
    final messageCount = scope.provider.messages.length;
    await scope.provider.saveService(
      id: id,
      name: 'Gateway',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['chat'],
      imageInputs: {'chat': AiImageInput.unsupported},
    );
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('ai-message-input'));
    await tester.enterText(field, 'Keep this draft');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('ai-send-button')));
    await tester.pump();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, 'Keep this draft');
    expect(scope.provider.messages.length, messageCount);
    expect(requests, 1);
    await scope.provider.sendMessage('Blocked history');
    expect(scope.provider.messages.length, messageCount);
    expect(requests, 1);
  });

  testWidgets('hidden conversation defers provider rebuilds until shown', (
    tester,
  ) async {
    await tester.runAsync(() => scope.provider.initialized);
    await tester.pumpWidget(app(tickerEnabled: false));
    await tester.pumpAndSettle();
    final before = tester.widget<ChatComposer>(find.byType(ChatComposer));
    scope.provider.contextBudgetTokens = 64000;
    await tester.pump();
    expect(
      tester.widget<ChatComposer>(find.byType(ChatComposer)),
      same(before),
    );
    await tester.pumpWidget(app(tickerEnabled: true));
    await tester.pumpAndSettle();
    expect(
      tester.widget<ChatComposer>(find.byType(ChatComposer)),
      isNot(same(before)),
    );
    expect(scope.provider.contextBudgetTokens, 64000);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'unchanged messages retain their content across provider updates',
    (tester) async {
      await tester.runAsync(() => scope.provider.initialized);
      await scope.provider.saveService(
        name: 'Test',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['test'],
        apiKey: 'key',
      );
      await tester.runAsync(
        () => scope.provider.sendMessage('Keep this history'),
      );
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      final bodies = tester
          .widgetList<ChatMessageBody>(find.byType(ChatMessageBody))
          .toList();
      scope.provider.contextBudgetTokens = 64000;
      await tester.pump();
      final updated = tester
          .widgetList<ChatMessageBody>(find.byType(ChatMessageBody))
          .toList();
      expect(updated, hasLength(bodies.length));
      for (var index = 0; index < bodies.length; index++) {
        expect(updated[index], same(bodies[index]));
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('composer theme background updates while its ticker is paused', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final background = find.byKey(
      const ValueKey('ai-composer-input-background'),
    );
    expect(
      tester.widget<ColoredBox>(background).color,
      theme.themeData.primary,
    );

    await tester.pumpWidget(app(tickerEnabled: false));
    theme.setTheme(ThemeType.light);
    await tester.pump();
    expect(
      tester.widget<ColoredBox>(background).color,
      theme.themeData.primary,
    );

    await tester.pumpWidget(app(tickerEnabled: true));
    await tester.pumpAndSettle();
    expect(
      tester.widget<ColoredBox>(background).color,
      theme.themeData.primary,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'composer stays at bottom with centered greeting and no assistant title',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      final composer = find.byType(ChatComposer);
      expect(tester.getBottomRight(composer).dy, closeTo(736, 1));
      expect(
        tester.getRect(find.text('What can I help you with today?')).center.dx,
        closeTo(550, 1),
      );
      expect(find.text('LilygoBox Assistant'), findsNothing);
      expect(
        find.byKey(const ValueKey('ai-composer-context-layer')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ai-composer-input-layer')),
        findsOneWidget,
      );
      final outerRect = tester.getRect(
        find.byKey(const ValueKey('ai-composer-context-layer')),
      );
      final innerRect = tester.getRect(
        find.byKey(const ValueKey('ai-composer-input-layer')),
      );
      expect(innerRect.top - outerRect.top, 5);
      expect(outerRect.bottom - innerRect.bottom, 5);
      expect(innerRect.left - outerRect.left, 4);
      expect(outerRect.right - innerRect.right, 4);
      await capture(tester, 'home-empty-dark');
      expect(find.text('Adjust sidebar layout'), findsNothing);
      expect(find.text('Configure AI service'), findsNothing);
      final outer = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('ai-composer-context-layer')),
      );
      final inner = tester.widget<AnimatedContainer>(
        find.byKey(const ValueKey('ai-composer-input-layer')),
      );
      final inputBackground = tester.widget<ColoredBox>(
        find.byKey(const ValueKey('ai-composer-input-background')),
      );
      expect((outer.decoration as BoxDecoration).border, isNull);
      expect(
        (inner.decoration as BoxDecoration).border!.top.color,
        Colors.transparent,
      );
      expect(inputBackground.color, theme.themeData.primary);
      expect(find.text('LilygoBox workspace'), findsNothing);
      final field = find.byKey(const ValueKey('ai-message-input'));
      await tester.enterText(field, 'Adjust sidebar layout');
      tester.widget<TextField>(field).focusNode!.unfocus();
      await tester.pumpAndSettle();
      tester.widget<TextField>(field).focusNode!.requestFocus();
      await tester.pump(Duration.zero);
      final focusedOuter = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('ai-composer-context-layer')),
      );
      final focusedInner = tester.widget<AnimatedContainer>(
        find.byKey(const ValueKey('ai-composer-input-layer')),
      );
      Color renderedBorderColor() =>
          (tester
                      .widget<DecoratedBox>(
                        find
                            .descendant(
                              of: find.byKey(
                                const ValueKey('ai-composer-input-layer'),
                              ),
                              matching: find.byType(DecoratedBox),
                            )
                            .first,
                      )
                      .decoration
                  as BoxDecoration)
              .border!
              .top
              .color;
      expect((focusedOuter.decoration as BoxDecoration).border, isNull);
      expect(renderedBorderColor(), Colors.transparent);
      await tester.pump(const Duration(milliseconds: 90));
      final transitioningColor = renderedBorderColor();
      expect(transitioningColor, isNot(Colors.transparent));
      expect(transitioningColor, isNot(theme.themeData.basePrimary));
      await tester.pump(const Duration(milliseconds: 90));
      expect(renderedBorderColor(), theme.themeData.basePrimary);
      expect(focusedInner.duration, const Duration(milliseconds: 180));
      expect(requests, 0);
      await scope.provider.saveService(
        name: 'DeepSeek',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://api.deepseek.com',
        models: ['deepseek-chat'],
        apiKey: 'test-key',
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await pumpAssistantUntilIdle(tester);
      expect(requests, 1);
      expect(find.text('Ready to help with LilygoBox.'), findsOneWidget);
      expect(find.text('Adjust sidebar layout'), findsOneWidget);
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
      final assistantSelection = tester.state<SelectableRegionState>(
        find.byType(SelectableRegion),
      );
      assistantSelection.selectAll(SelectionChangedCause.toolbar);
      await tester.pump();
      await tester.tapAt(
        tester.getCenter(find.text('Ready to help with LilygoBox.')),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      final copyItem = find.ancestor(
        of: find.text('Copy'),
        matching: find.byType(MenuItemSurface),
      );
      expect(copyItem, findsOneWidget);
      expect(
        find.descendant(
          of: copyItem,
          matching: find.byIcon(Symbols.content_copy),
        ),
        findsOneWidget,
      );
      assistantSelection.hideToolbar();
      assistantSelection.clearSelection();
      await tester.pumpAndSettle();
      final reply = scope.provider.messages.last;
      final responseDetails = find.byKey(
        ValueKey('ai-response-details-${reply.id}'),
      );
      expect(responseDetails, findsOneWidget);
      await tester.tap(responseDetails);
      await tester.pumpAndSettle();
      expect(find.text('Model: deepseek-chat'), findsOneWidget);
      expect(find.text('API protocol: OpenAI Chat Completions'), findsNothing);
      expect(find.text('No application settings were changed.'), findsNothing);
      final messageList = find.byKey(const ValueKey('ai-message-scroll'));
      expect(
        tester.getSize(messageList).width,
        tester.getSize(find.byType(AssistantPage)).width,
      );
      expect(tester.getBottomRight(composer).dy, closeTo(736, 1));
      expect(find.text('What can I help you with today?'), findsNothing);
      await capture(tester, 'home-conversation-dark');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('composer keeps selection tight with symmetric overlay scrolling', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(ChatComposer),
        matching: find.byType(Scrollbar),
      ),
      findsOneWidget,
    );
    final field = find.byKey(const ValueKey('ai-message-input'));
    final text =
        'A long first line for selection.\nShort\n${List.filled(20, 'More log content to scroll.').join('\n')}';
    await tester.enterText(field, text);
    final input = tester.widget<TextField>(field);
    input.controller!.selection = TextSelection(
      baseOffset: 0,
      extentOffset: text.length,
    );
    await tester.pumpAndSettle();
    final editable = tester.state<EditableTextState>(
      find.descendant(of: field, matching: find.byType(EditableText)),
    );
    final shortStart = text.indexOf('Short');
    final boxes = editable.renderEditable.getBoxesForSelection(
      TextSelection(baseOffset: shortStart, extentOffset: shortStart + 5),
    );
    expect(boxes.single.right - boxes.single.left, lessThan(100));
    final scrollbar = find.byKey(const ValueKey('ai-input-scrollbar'));
    expect(
      find.descendant(of: scrollbar, matching: find.byType(Scrollbar)),
      findsNothing,
    );
    final viewport = tester.getRect(scrollbar);
    final editor = tester.getRect(field);
    expect(editor.left - viewport.left, closeTo(16, .1));
    expect(viewport.right - editor.right, closeTo(16, .1));
    final controller = tester.widget<Scrollbar>(scrollbar).controller!;
    expect(controller.position.maxScrollExtent, greaterThan(0));
    final original = input.controller!.text;
    controller.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(scrollbar),
        scrollDelta: const Offset(0, 60),
        kind: PointerDeviceKind.mouse,
      ),
    );
    expect(controller.offset, 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(controller.offset, inExclusiveRange(0, 60));
    await tester.pumpAndSettle();
    expect(controller.offset, closeTo(60, .1));
    expect(input.controller!.text, original);
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets(
    'animates wheel scrolling and latest button with theme contrast',
    (tester) async {
      final reducedMotion = latestMotionVariant.currentValue!;
      await tester.runAsync(() => scope.provider.initialized);
      await scope.provider.saveService(
        name: 'Test',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['test'],
        apiKey: 'key',
      );
      await tester.runAsync(
        () => scope.provider.sendMessage(
          List.filled(60, 'Long conversation line').join('\n'),
        ),
      );
      await tester.pumpWidget(app(disableAnimations: reducedMotion));
      await tester.pumpAndSettle();
      final controller = tester
          .widget<SingleChildScrollView>(
            find.byKey(const ValueKey('ai-message-scroll')),
          )
          .controller!;
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('ai-scroll-to-latest'));
      expect(button, findsNothing);
      final original = controller.offset;
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: tester.getCenter(
            find.byKey(const ValueKey('ai-message-scroll')),
          ),
          scrollDelta: const Offset(0, -240),
          kind: PointerDeviceKind.mouse,
        ),
      );
      if (reducedMotion) {
        expect(controller.offset, closeTo(original - 240, .1));
      } else {
        expect(controller.offset, original);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expect(controller.offset, inExclusiveRange(original - 240, original));
      }
      await tester.pumpAndSettle();
      expect(button, findsOneWidget);
      expect(tester.getSize(button).width, 28);
      expect(
        tester.getBottomRight(button).dy,
        lessThan(tester.getTopLeft(find.byType(ChatComposer)).dy),
      );

      // Both themes keep a distinct neutral fill and hover state.
      for (final type in ThemeType.values) {
        theme.setTheme(type);
        await tester.pumpAndSettle();
        final control = tester.widget<TitleBarIconButton>(button);
        expect(
          (control.backgroundColor!.computeLuminance() -
                  theme.themeData.secondary.computeLuminance())
              .abs(),
          greaterThan(.04),
        );
        expect(control.hoverColor, isNot(control.backgroundColor));
      }

      // The outgoing button fades without accepting mouse or keyboard input.
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pump();
      if (!reducedMotion) {
        await tester.pump(const Duration(milliseconds: 75));
        final fade = tester.widget<FadeTransition>(
          find
              .ancestor(of: button, matching: find.byType(FadeTransition))
              .first,
        );
        expect(fade.opacity.value, inExclusiveRange(0, 1));
        expect(button.hitTestable(), findsNothing);
      }
      await tester.pumpAndSettle();
      expect(button, findsNothing);

      controller.jumpTo(controller.position.maxScrollExtent - 240);
      await tester.pump();
      if (!reducedMotion) {
        await tester.pump(const Duration(milliseconds: 75));
        final fade = tester.widget<FadeTransition>(
          find
              .ancestor(of: button, matching: find.byType(FadeTransition))
              .first,
        );
        expect(fade.opacity.value, inExclusiveRange(0, 1));
      }
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(controller.position.extentAfter, closeTo(0, 1));
      expect(button, findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: latestMotionVariant,
  );

  testWidgets(
    'live compaction shows the request stage and running elapsed time',
    (tester) async {
      await tester.runAsync(() => scope.provider.initialized);
      final serviceId = await scope.provider.saveService(
        name: 'Summary service',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['test-model'],
        apiKey: 'test-key',
      );
      await scope.provider.selectModel(serviceId, 'test-model');
      scope.provider.restoreWorkspaceConversation({
        'messages': [],
        'history': [
          for (var index = 0; index < 16; index++)
            {
              'role': index.isEven ? 'user' : 'assistant',
              'content': 'History $index',
            },
        ],
      });
      final gate = responseGate = Completer<void>();
      addTearDown(() {
        if (!gate.isCompleted) gate.complete();
      });
      await tester.pumpWidget(app(locale: 'zh'));
      final pending = scope.provider.compactContext();
      await tester.pump();
      final header = find.textContaining('手动压缩上下文 · 正在连接 · 用时 ');
      final initial = tester.widget<Text>(header).textSpan!.toPlainText();
      await tester.pump(const Duration(seconds: 1));
      expect(
        tester.widget<Text>(header).textSpan!.toPlainText(),
        isNot(initial),
      );
      expect(find.byIcon(Symbols.cloud_sync_rounded), findsOneWidget);
      gate.complete();
      for (
        var attempt = 0;
        attempt < 100 && scope.provider.compacting.value;
        attempt++
      ) {
        await tester.pump(const Duration(milliseconds: 20));
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      }
      expect(scope.provider.compacting.value, isFalse);
      await pending;
      await tester.pumpAndSettle();
      expect(find.textContaining('手动压缩上下文 · 已完成 · 用时 '), findsOneWidget);
    },
  );

  testWidgets(
    'guided reply timing groups preflight compaction through stop and resume',
    (tester) async {
      await tester.runAsync(() => scope.provider.initialized);
      final serviceId = await scope.provider.saveService(
        name: 'Summary service',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['test-model', 'summary-gpt-5.4'],
        apiKey: 'test-key',
      );
      await scope.provider.selectModel(serviceId, 'test-model');
      scope.provider.restoreWorkspaceConversation({
        'messages': [],
        'history': [
          for (var index = 0; index < 6; index++)
            {
              'role': index.isEven ? 'user' : 'assistant',
              'content': 'Previous history $index ${'context ' * 37}',
            },
        ],
      });
      scope.provider.compactionFollowsChat = false;
      scope.provider.selectCompactionModel((
        serviceId: serviceId,
        model: 'summary-gpt-5.4',
        reasoningEffort: AiReasoningEffort.none,
        processingSpeed: null,
      ));
      scope.provider.contextBudgetTokens = 1000;
      final originalGate = Completer<void>();
      final compactionGate = Completer<void>();
      final resumedCompactionGate = Completer<void>();
      final guidedReplyGate = Completer<void>();
      for (final gate in [
        originalGate,
        compactionGate,
        resumedCompactionGate,
        guidedReplyGate,
      ]) {
        addTearDown(() {
          if (!gate.isCompleted) gate.complete();
        });
      }
      Future<void> pumpUntilRequest(int count) async {
        for (var attempt = 0; attempt < 100 && requests < count; attempt++) {
          await tester.pump(const Duration(milliseconds: 20));
          await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        }
        expect(requests, count);
        await tester.pump();
      }

      await tester.pumpWidget(app(locale: 'zh'));
      responseGate = originalGate;
      final turn = scope.provider.sendMessage('Start');
      await pumpUntilRequest(1);
      responseGate = compactionGate;
      await scope.provider.sendMessage(
        'Change direction ${'follow-up ' * 170}',
        steer: true,
      );
      originalGate.complete();
      await pumpUntilRequest(2);

      expect(scope.provider.compacting.value, isTrue);
      final guidedReply = scope.provider.messages.last;
      expect(guidedReply.role, 'assistant');
      final compaction = guidedReply.processEvents.firstWhere(
        (event) => event.toolName == 'compact_context',
      );
      final compactionTiming = find.byKey(
        ValueKey('operation-${compaction.operationId}'),
      );
      final replyTiming = find.byKey(
        ValueKey('ai-response-details-${guidedReply.id}'),
      );
      expect(replyTiming, findsOneWidget);
      expect(compactionTiming, findsNothing);
      await tester.ensureVisible(replyTiming);
      await tester.tap(replyTiming);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(compactionTiming, findsOneWidget);
      final compactionModel = find.text('自动压缩模型：summary-gpt-5.4');
      expect(compactionModel, findsNothing);
      await tester.ensureVisible(compactionTiming);
      await tester.tap(
        find
            .descendant(of: compactionTiming, matching: find.byType(InkWell))
            .first,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(compactionModel, findsOneWidget);
      expect(find.text('思考强度：关闭'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('ai-stop-button')));
      compactionGate.complete();
      await pumpAssistantUntilIdle(tester);
      await turn;
      expect(requests, 2);
      expect(find.textContaining('自动压缩上下文 · 已取消'), findsOneWidget);
      expect(replyTiming, findsOneWidget);

      responseGate = resumedCompactionGate;
      await tester.tap(find.byKey(const ValueKey('ai-continue-button')));
      await pumpUntilRequest(3);
      expect(scope.provider.compacting.value, isTrue);
      expect(compactionTiming, findsOneWidget);
      expect(replyTiming, findsOneWidget);
      expect(
        scope.provider.messages.where((item) => item.role == 'compaction'),
        isEmpty,
      );

      responseGate = guidedReplyGate;
      resumedCompactionGate.complete();
      await pumpUntilRequest(4);
      expect(scope.provider.compacting.value, isFalse);
      expect(compactionTiming, findsOneWidget);
      expect(replyTiming, findsOneWidget);
      expect(find.textContaining('已完成自动压缩上下文'), findsOneWidget);

      guidedReplyGate.complete();
      await pumpAssistantUntilIdle(tester);
      expect(scope.provider.messages.last.id, guidedReply.id);
      expect(
        scope.provider.messages.last.content,
        'Ready to help with LilygoBox.',
      );
    },
  );

  for (final automatic in [false, true]) {
    testWidgets(
      '${automatic ? "automatic" : "manual"} compaction history expands independently of replies',
      (tester) async {
        await tester.runAsync(() => scope.provider.initialized);
        final start = DateTime(2026, 11, 20, 10);
        final step = AiProcessingStep(
          name: 'compact_context',
          succeeded: true,
          arguments: {
            'trigger': automatic ? 'auto' : 'manual',
            'outcome': 'compacted',
            'beforeTokens': 1200,
            'afterTokens': 300,
          },
        );
        const duration = Duration(milliseconds: 3200);
        final record = AiMessage(
          id: 'manual-history',
          role: 'compaction',
          model: 'deepseek-flash',
          reasoningEffort: AiReasoningEffort.none,
          content: '',
          toolName: 'compact_context',
          toolArguments: automatic
              ? {'trigger': 'auto', 'replyId': 'reply-1'}
              : null,
          createdAt: start,
          finishedAt: start.add(duration),
          elapsed: duration,
          status: AiResponseStatus.completed,
          processingSteps: [step],
          processEvents: [
            const AiProcessEvent(
              type: AiProcessEventType.status,
              status: AiResponseStatus.connecting,
              elapsed: Duration.zero,
            ),
            const AiProcessEvent(
              type: AiProcessEventType.status,
              status: AiResponseStatus.thinking,
              operationId: 'manual-history',
              elapsed: Duration(milliseconds: 400),
            ),
            const AiProcessEvent(
              type: AiProcessEventType.status,
              status: AiResponseStatus.streaming,
              operationId: 'manual-history',
              elapsed: Duration(seconds: 2),
            ),
            AiProcessEvent(
              type: AiProcessEventType.action,
              operationId: 'manual-history',
              elapsed: duration,
              action: step,
            ),
            const AiProcessEvent(
              type: AiProcessEventType.status,
              status: AiResponseStatus.completed,
              elapsed: duration,
            ),
          ],
        );
        final emptyReply = AiMessage(
          id: 'empty-reply',
          role: 'assistant',
          content: '',
          elapsed: Duration.zero,
          finishedAt: start,
          status: AiResponseStatus.stopped,
        );
        scope.provider.restoreWorkspaceConversation({
          'messages': [
            ConversationCodec.message(emptyReply),
            ConversationCodec.message(record),
          ],
          'history': <Map<String, Object?>>[],
        });
        await tester.pumpWidget(app(locale: 'zh'));
        await tester.pumpAndSettle();
        final title = find.text(
          automatic ? '已完成自动压缩上下文 · 用时 3 秒' : '手动压缩上下文 · 已完成 · 用时 3 秒',
        );
        final detail = find.text('估算 token 数：1200 → 300');
        expect(find.text('2026.11.20 10:00:03'), findsOneWidget);
        expect(detail, findsNothing);
        double headerToCopy(String id) {
          final button = find.byKey(ValueKey('ai-copy-message-$id'));
          expect(tester.widget<TitleBarIconButton>(button).onPressed, isNull);
          final header = find.byKey(ValueKey('ai-response-details-$id'));
          return tester.getTopLeft(button).dy - tester.getBottomLeft(header).dy;
        }

        expect(
          headerToCopy(record.id),
          closeTo(headerToCopy(emptyReply.id), 1),
        );
        await tester.tap(title);
        await tester.pumpAndSettle();
        expect(detail, findsNothing);
        expect(find.text('正在连接'), findsNothing);
        expect(find.byIcon(Symbols.cloud_sync_rounded), findsNothing);
        expect(find.text('00:00.400'), findsOneWidget);
        final operation = find.byKey(
          const ValueKey('operation-manual-history'),
        );
        await tester.tap(
          find.descendant(of: operation, matching: find.byType(InkWell)).first,
        );
        await tester.pumpAndSettle();
        expect(detail, findsOneWidget);
        expect(find.textContaining('开始时间'), findsNothing);
        final model = find.textContaining('deepseek-flash');
        expect(find.text('思考强度：关闭'), findsOneWidget);
        final left = tester
            .getTopLeft(
              find.byKey(const ValueKey('ai-response-details-manual-history')),
            )
            .dx;
        expect(tester.getTopLeft(model.first).dx, closeTo(left, 1));
        final stageIcon = find.byIcon(Symbols.edit_note_rounded);
        final stage = find.text('正在输出');
        final stageTime = find.text('00:02.000');
        final firstTime = find.text('00:00.400').first;
        expect(tester.getTopLeft(stageIcon).dx, greaterThan(left));
        expect(
          tester.getTopLeft(stage).dx,
          greaterThan(tester.getTopLeft(stageIcon).dx),
        );
        expect(
          tester.getTopLeft(stageTime).dy,
          closeTo(tester.getTopLeft(stage).dy, 1),
        );
        expect(
          tester.getTopRight(stageTime).dx,
          closeTo(tester.getTopRight(firstTime).dx, 1),
        );
        expect(
          tester.getTopLeft(detail).dx,
          closeTo(tester.getTopLeft(stageIcon).dx, 1),
        );
        if (automatic) await capture(tester, 'compaction-shared-timing');
        await tester.tap(title);
        await tester.pumpAndSettle();
        expect(detail, findsNothing);
      },
    );
  }

  for (final (outcome, title, status) in [
    ('failed', '上下文压缩失败', AiResponseStatus.failed),
    ('unchanged', '上下文未改变', AiResponseStatus.completed),
  ]) {
    testWidgets('automatic compaction timing shows $outcome, not completion', (
      tester,
    ) async {
      await tester.runAsync(() => scope.provider.initialized);
      const id = 'compaction-result';
      const duration = Duration(milliseconds: 3200);
      final failed = outcome == 'failed';
      final start = DateTime(2026, 11, 20, 10);
      final step = AiProcessingStep(
        name: 'compact_context',
        succeeded: false,
        arguments: {
          'trigger': 'auto',
          'outcome': outcome,
          if (failed) ...{
            'compactionIssue': 'outputLimit',
            'finishReason': 'length',
            'outputTokens': 2048,
            'outputLimit': 2048,
          } else
            'noTokenSavings': true,
        },
      );
      final record = AiMessage(
        id: id,
        role: 'compaction',
        model: 'deepseek-flash',
        content: '',
        toolName: 'compact_context',
        toolArguments: const {'trigger': 'auto'},
        createdAt: start,
        finishedAt: start.add(duration),
        elapsed: duration,
        status: status,
        processingSteps: [step],
        processEvents: [
          const AiProcessEvent(
            type: AiProcessEventType.status,
            status: AiResponseStatus.thinking,
            operationId: id,
            elapsed: Duration(milliseconds: 400),
          ),
          AiProcessEvent(
            type: AiProcessEventType.action,
            operationId: id,
            elapsed: duration,
            action: step,
          ),
          AiProcessEvent(
            type: AiProcessEventType.status,
            status: status,
            elapsed: duration,
          ),
        ],
      );
      scope.provider.restoreWorkspaceConversation({
        'messages': [ConversationCodec.message(record)],
        'history': <Map<String, Object?>>[],
      });
      await tester.pumpWidget(app(locale: 'zh'));
      await tester.pumpAndSettle();
      final bodyError = find.textContaining('上下文压缩失败  模型达到输出 token 上限');
      expect(bodyError, failed ? findsOneWidget : findsNothing);
      if (failed) {
        final color = Theme.of(tester.element(bodyError)).colorScheme.error;
        expect(tester.widget<Text>(bodyError).style?.color, color);
      }
      final copy = find.byKey(const ValueKey('ai-copy-message-$id'));
      expect(
        tester.widget<TitleBarIconButton>(copy).onPressed,
        failed ? isNotNull : isNull,
      );
      if (failed) {
        final messenger = tester.binding.defaultBinaryMessenger;
        String? copied;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        });
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );
        await tester.tap(copy);
        await tester.pump();
        expect(copied, tester.widget<Text>(bodyError).data);
      }
      await tester.tap(find.text('自动压缩上下文 · $title · 用时 3 秒'));
      await tester.pumpAndSettle();
      expect(find.text('已完成'), findsNothing);
      expect(find.text('处理失败'), failed ? findsOneWidget : findsNothing);
      final operation = find.byKey(const ValueKey('operation-$id'));
      await tester.tap(
        find.descendant(of: operation, matching: find.byType(InkWell)).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('正在思考'), findsOneWidget);
      if (failed) {
        expect(find.text('错误详情'), findsOneWidget);
        final block = tester.widget<ChatCodeBlock>(find.byType(ChatCodeBlock));
        expect(block.text, contains('模型达到输出 token 上限'));
        expect(block.text, contains('模型结束原因：length'));
        expect(block.text, contains('2048 token'));
      } else {
        expect(find.text('摘要未减少估算 token 数，已保留原上下文。'), findsOneWidget);
        expect(find.text('错误详情'), findsNothing);
      }
    });
  }

  testWidgets('composer metrics sit close to the bottom of the chat page', (
    tester,
  ) async {
    await tester.runAsync(() => scope.provider.initialized);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final size in [const Size(450, 650), const Size(1920, 1080)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(app(scale: size.width == 450 ? 1.5 : 1));
      await tester.pumpAndSettle();
      final metric = find.byKey(const ValueKey('ai-context-usage-metric'));
      final pageBottom = tester.getBottomLeft(find.byType(AssistantPage)).dy;
      expect(pageBottom - tester.getBottomLeft(metric).dy, closeTo(6, 1));
    }
  });

  testWidgets(
    'history thumb drag cancels latest following and retains the chosen location',
    (tester) async {
      await tester.runAsync(() => scope.provider.initialized);
      scope.provider.restoreWorkspaceConversation({
        'messages': List.generate(
          1000,
          (index) => ConversationCodec.message(
            AiMessage(
              id: 'thumb-history-$index',
              role: 'user',
              content: 'HISTORY-$index ${'Example text. ' * 12}',
            ),
          ),
        ),
        'history': <Map<String, Object?>>[],
      });
      await tester.pumpWidget(
        app(
          disableAnimations: true,
          content: const ScrollbarTheme(
            data: ScrollbarThemeData(
              thumbVisibility: WidgetStatePropertyAll(true),
              crossAxisMargin: 6,
            ),
            child: AssistantPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final viewportFinder = find.byKey(const ValueKey('ai-message-scroll'));
      final viewport = tester.getRect(viewportFinder);
      final bar = find
          .descendant(of: viewportFinder, matching: find.byType(Scrollbar))
          .first;
      final logical = tester.widget<Scrollbar>(bar).controller!;
      final gesture = await tester.startGesture(
        Offset(viewport.right - 10, viewport.bottom - 18),
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(Offset(0, -viewport.height * .5));
      await tester.pumpAndSettle();
      final fraction = logical.offset / logical.position.maxScrollExtent;
      expect(fraction, inExclusiveRange(.1, .9));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(
        logical.offset / logical.position.maxScrollExtent,
        closeTo(fraction, .01),
      );
      final latest = find.byKey(const ValueKey('ai-scroll-to-latest'));
      expect(latest, findsOneWidget);
      await tester.tap(latest);
      await tester.pumpAndSettle();
      expect(logical.offset / logical.position.maxScrollExtent, 1);
      expect(
        find.textContaining('HISTORY-999', findRichText: true),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('long Markdown retains semantics for mounted text and links', (
    tester,
  ) async {
    await tester.runAsync(() => scope.provider.initialized);
    scope.provider.restoreWorkspaceConversation({
      'messages': [
        ConversationCodec.message(
          AiMessage(
            id: 'long-markdown',
            role: 'assistant',
            content:
                '${List.filled(48, 'Earlier paragraph ${'word ' * 35}').join('\n\n')}'
                '\n\nReadable checkpoint.\n\n[Reference link](https://example.test)',
          ),
        ),
      ],
      'history': [],
    });
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Readable checkpoint.'), findsOneWidget);
      expect(
        find.semantics.byPredicate((node) {
          final data = node.getSemanticsData();
          return data.label == 'Reference link' &&
              data.hasAction(ui.SemanticsAction.tap);
        }),
        findsOneWidget,
      );
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('character-streamed Markdown keeps the live viewport anchored', (
    tester,
  ) async {
    scope.dispose();
    final output = StreamController<List<int>>();
    scope = await createAssistantTestScope(
      theme: theme,
      language: language,
      shell: shell,
      splitView: splitView,
      client: MockClient.streaming((_, body) async {
        await body.drain<void>();
        return http.StreamedResponse(output.stream, 200);
      }),
    );
    await tester.runAsync(() => scope.provider.initialized);
    await scope.provider.saveService(
      name: 'Test',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['test'],
      apiKey: 'key',
    );
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app());
    unawaited(scope.provider.sendMessage('Stream Markdown'));

    void delta(String text) => output.add(
      utf8.encode(
        'data: ${jsonEncode({
          'choices': [
            {
              'delta': {'content': text},
            },
          ],
        })}\n\n',
      ),
    );

    final seed = List.generate(
      85,
      (index) =>
          '## Section $index\n\n${'A long paragraph with formatted **text**. ' * 3}\n\n',
    ).join();
    delta(seed);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    final viewport = find.byKey(const ValueKey('ai-message-scroll'));
    final position = tester
        .widget<SingleChildScrollView>(viewport)
        .controller!
        .position;
    final initialExtent = position.maxScrollExtent;
    expect(initialExtent, greaterThan(0));

    const suffix =
        '### Growing heading\n\n'
        '- First item\n- Second item with **formatting**\n\n'
        '| Value | Note |\n| --- | --- |\n| 42 | Table body |\n\n'
        '```text\nA line of code\nAnother line\n```\n\n'
        'Final **paragraph** with a [link](https://example.test).\n\n';
    for (final (index, character) in suffix.split('').indexed) {
      delta(character);
      await tester.pump(const Duration(milliseconds: 16));
      expect(
        position.extentAfter,
        closeTo(0, 1),
        reason: 'Streaming frame $index',
      );
    }
    expect(position.maxScrollExtent, isNot(initialExtent));
    expect(scope.provider.messages.last.content, contains('Growing heading'));

    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(viewport),
        scrollDelta: const Offset(0, -600),
        kind: PointerDeviceKind.mouse,
      ),
    );
    await tester.pumpAndSettle();
    expect(position.extentAfter, greaterThan(120));
    delta('### More text while reading history\n\n${'Words. ' * 150}');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 250));
    expect(position.extentAfter, greaterThan(120));
    output.add(utf8.encode('data: [DONE]\n\n'));
    unawaited(output.close());
    await pumpAssistantUntilIdle(tester);
    expect(tester.takeException(), isNull);
  });

  for (final locale in ['en', 'zh']) {
    testWidgets(
      'continued replies jump both ways across history windows ($locale)',
      (tester) async {
        await tester.runAsync(() => scope.provider.initialized);
        final messages = [
          const AiMessage(
            id: 'input',
            role: 'user',
            content: 'Compile\n  desktop app',
          ),
          for (var n = 0; n < 3; n++) ...[
            if (n > 0)
              for (var i = 0; i < 72; i++)
                AiMessage(
                  id: 'other-$n-$i',
                  role: 'user',
                  content: 'Other task $n-$i',
                ),
            AiMessage(
              id: 'part-$n',
              role: 'assistant',
              content: 'Segment $n',
              flowInputId: 'input',
              previousReplyId: n == 0 ? null : 'part-${n - 1}',
              nextReplyId: n == 2 ? null : 'part-${n + 1}',
              status: AiResponseStatus.completed,
              elapsed: const Duration(seconds: 1),
              flowElapsed: Duration(seconds: n + 1),
              flowWallElapsed: Duration(seconds: n * 5 + 1),
            ),
          ],
        ];
        scope.provider.restoreWorkspaceConversation({
          'messages': messages.map(ConversationCodec.message).toList(),
          'history': <Map<String, Object?>>[],
        });
        await tester.pumpWidget(app(locale: locale));
        await tester.pumpAndSettle();
        final previous = locale == 'zh'
            ? '继续任务 · Compile desktop app'
            : 'Continue task · Compile desktop app';
        final next = locale == 'zh' ? '查看后续回复' : 'View next reply';
        Finder link(String action, int part) =>
            find.byKey(ValueKey('ai-$action-reply-part-$part'));
        final segment = formatAiDuration(
          const Duration(seconds: 1),
          zh: locale == 'zh',
        );
        expect(
          find.textContaining(
            locale == 'zh' ? '用时 $segment' : 'Worked for $segment',
          ),
          findsOneWidget,
        );
        expect(find.text(previous), findsOneWidget);
        expect(link('next', 2), findsNothing);
        expect(link('next', 0), findsNothing);
        for (final (direction, from, to) in [
          ('previous', 2, 1),
          ('previous', 1, 0),
          ('next', 0, 1),
          ('next', 1, 2),
        ]) {
          final target = link(direction, from);
          expect(
            find.descendant(
              of: target,
              matching: find.text(direction == 'previous' ? previous : next),
            ),
            findsOneWidget,
          );
          await tester.tap(target);
          await tester.pumpAndSettle();
          expect(
            find.byKey(ValueKey('ai-response-details-part-$to')).hitTestable(),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('resumed tasks hide only empty switch segments', (tester) async {
    await tester.runAsync(() => scope.provider.initialized);
    const messages = [
      AiMessage(id: 'input', role: 'user', content: 'Check progress'),
      AiMessage(
        id: 'first',
        role: 'assistant',
        content: 'Started',
        nextReplyId: 'gap',
        status: AiResponseStatus.completed,
        elapsed: Duration(seconds: 3),
      ),
      AiMessage(
        id: 'gap',
        role: 'assistant',
        content: '',
        previousReplyId: 'first',
        nextReplyId: 'operation',
        status: AiResponseStatus.completed,
        elapsed: Duration(milliseconds: 47),
        processEvents: [
          AiProcessEvent(
            type: AiProcessEventType.status,
            elapsed: Duration.zero,
            status: AiResponseStatus.connecting,
          ),
        ],
      ),
      AiMessage(
        id: 'operation',
        role: 'assistant',
        content: '',
        previousReplyId: 'gap',
        nextReplyId: 'latest',
        status: AiResponseStatus.completed,
        elapsed: Duration(milliseconds: 47),
        processEvents: [
          AiProcessEvent(
            type: AiProcessEventType.status,
            elapsed: Duration.zero,
            status: AiResponseStatus.executingTools,
            toolName: 'run_command',
          ),
        ],
      ),
      AiMessage(
        id: 'latest',
        role: 'assistant',
        content: '',
        previousReplyId: 'operation',
        status: AiResponseStatus.awaitingReply,
        elapsed: Duration(seconds: 2),
      ),
    ];
    scope.provider.restoreDecodedConversation((
      metadata: {},
      messages: messages,
      history: [],
    ));
    await tester.pumpWidget(app(locale: 'zh'));
    await tester.pumpAndSettle();
    Finder header(String id) => find.byKey(ValueKey('ai-response-details-$id'));
    expect(header('gap'), findsNothing);
    for (final id in ['first', 'operation']) {
      expect(
        find.descendant(of: header(id), matching: find.textContaining('已完成')),
        findsOneWidget,
      );
    }
    expect(find.textContaining('已暂停'), findsNothing);
    expect(header('latest'), findsOneWidget);
    expect(scope.provider.messages.map((m) => m.id), messages.map((m) => m.id));
    await tester.tap(header('operation'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('ai-response-details-expanded')),
      findsOneWidget,
    );
  });

  testWidgets('reply headers time each tool segment independently', (
    tester,
  ) async {
    await tester.runAsync(() => scope.provider.initialized);
    const messages = [
      AiMessage(id: 'input', role: 'user', content: 'Check progress'),
      AiMessage(
        id: 'progress',
        role: 'assistant',
        content: 'Still checking',
        flowInputId: 'input',
        status: AiResponseStatus.completed,
        elapsed: Duration(minutes: 18, seconds: 15),
        flowElapsed: Duration(minutes: 37, seconds: 58),
      ),
      AiMessage(
        id: 'current',
        role: 'assistant',
        content: '',
        flowInputId: 'input',
        status: AiResponseStatus.thinking,
        elapsed: Duration(minutes: 2, seconds: 46, milliseconds: 900),
        flowElapsed: Duration(minutes: 40, seconds: 44, milliseconds: 900),
      ),
    ];
    scope.provider.restoreDecodedConversation((
      metadata: {},
      messages: messages,
      history: [],
    ));
    await tester.pumpWidget(app(locale: 'zh'));
    await tester.pumpAndSettle();
    for (final (id, duration) in [
      ('progress', '18 分 15 秒'),
      ('current', '2 分 46 秒'),
    ]) {
      expect(
        find.descendant(
          of: find.byKey(ValueKey('ai-response-details-$id')),
          matching: find.textContaining('用时 $duration'),
        ),
        findsOneWidget,
      );
    }
  });

  testWidgets('restored interruption is yellow in the elapsed details', (
    tester,
  ) async {
    await tester.runAsync(() => scope.provider.initialized);
    const messages = [
      AiMessage(
        id: 'interrupted',
        role: 'assistant',
        content: 'Partial reply',
        status: AiResponseStatus.streaming,
        elapsed: Duration(seconds: 32),
      ),
      AiMessage(
        id: 'stopped',
        role: 'assistant',
        content: 'Manually stopped reply',
        status: AiResponseStatus.stopped,
        elapsed: Duration(seconds: 4),
      ),
    ];
    scope.provider.restoreWorkspaceConversation({
      'messages': messages.map(ConversationCodec.message).toList(),
      'history': <Map<String, Object?>>[],
    });
    await tester.pumpWidget(app(locale: 'zh'));
    await tester.pumpAndSettle();

    final header = find.text('运行中断 · 用时 32 秒');
    final warning = theme.themeData.warningColor;
    expect(tester.widget<Text>(header).style?.color, warning);
    final stopped = find.text('已停止 · 用时 4 秒');
    expect(tester.widget<Text>(stopped).style?.color, isNot(warning));
    await tester.tap(
      find.byKey(const ValueKey('ai-response-details-interrupted')),
    );
    await tester.pumpAndSettle();

    final end = find.byKey(const ValueKey('ai-interrupted-interrupted'));
    final endLabel = find.descendant(of: end, matching: find.text('运行中断'));
    expect(tester.widget<Text>(endLabel).style?.color, warning);
    expect(
      find.descendant(of: end, matching: find.text('00:32.000')),
      findsOneWidget,
    );
  });

  testWidgets('expanded reply ends with one segment completion timestamp', (
    tester,
  ) async {
    await tester.runAsync(() => scope.provider.initialized);
    const messages = [
      AiMessage(
        id: 'finished',
        role: 'assistant',
        content: 'Done',
        status: AiResponseStatus.completed,
        elapsed: Duration(minutes: 6, seconds: 36, milliseconds: 310),
        flowElapsed: Duration(minutes: 44, seconds: 35),
        processEvents: [
          AiProcessEvent(
            type: AiProcessEventType.reasoning,
            text: 'Checking',
            elapsed: Duration(minutes: 6, seconds: 30),
          ),
          AiProcessEvent(
            type: AiProcessEventType.status,
            status: AiResponseStatus.completed,
            elapsed: Duration(minutes: 6, seconds: 36, milliseconds: 308),
          ),
        ],
      ),
      AiMessage(
        id: 'legacy',
        role: 'assistant',
        content: 'Older reply',
        status: AiResponseStatus.completed,
        elapsed: Duration(milliseconds: 500),
      ),
    ];
    scope.provider.restoreWorkspaceConversation({
      'messages': messages.map(ConversationCodec.message).toList(),
      'history': <Map<String, Object?>>[],
    });
    await tester.pumpWidget(app(locale: 'zh'));
    await tester.pumpAndSettle();
    for (final (id, time) in [
      ('finished', '06:36.308'),
      ('legacy', '00:00.500'),
    ]) {
      final header = find.byKey(ValueKey('ai-response-details-$id'));
      expect(find.text('已完成'), findsNothing);
      await tester.tap(header);
      await tester.pumpAndSettle();
      expect(find.text('已完成'), findsOneWidget);
      expect(find.text(time), findsOneWidget);
      if (id == 'finished') {
        expect(
          tester.getTopLeft(find.text(time)).dy,
          greaterThan(tester.getTopLeft(find.text('06:30.000')).dy),
        );
      }
      await tester.tap(header);
      await tester.pumpAndSettle();
      expect(find.text(time), findsNothing);
    }
  });

  testWidgets('one latest click reaches the end of mixed image messages', (
    tester,
  ) async {
    await tester.runAsync(() => scope.provider.initialized);
    await scope.provider.saveService(
      name: 'Test',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['test'],
      apiKey: 'key',
    );
    final image = AiImageAttachment(
      name: 'image.png',
      mimeType: 'image/png',
      bytes: base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=',
      ),
    );
    for (var i = 0; i < 16; i++) {
      await tester.runAsync(
        () => scope.provider.sendMessage(
          i < 4
              ? 'Short message'
              : List.filled(8, 'An image description line').join('\n'),
          attachments: [image],
        ),
      );
    }
    await tester.pumpWidget(
      app(disableAnimations: latestMotionVariant.currentValue!),
    );
    await tester.pumpAndSettle();
    final sentImages = find.descendant(
      of: find.byKey(const ValueKey('ai-message-scroll')),
      matching: find.byType(Image),
    );
    expect(tester.getSize(sentImages.first), const Size(100, 100));
    tester.widget<ChatComposer>(find.byType(ChatComposer)).onAttachmentsChanged(
      [image],
    );
    await tester.pumpAndSettle();
    final controller = tester
        .widget<SingleChildScrollView>(
          find.byKey(const ValueKey('ai-message-scroll')),
        )
        .controller!;
    final extent = controller.position.maxScrollExtent;
    // Mixed-height messages must not change the scrollbar mapping as we scroll.
    for (final fraction in [.2, .5, .8, .35, 1.0, 0.0]) {
      controller.jumpTo(extent * fraction);
      await tester.pumpAndSettle();
      expect(controller.position.maxScrollExtent, closeTo(extent, .1));
      expect(controller.offset, closeTo(extent * fraction, .1));
    }
    controller.jumpTo(1);
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('ai-scroll-to-latest'));
    expect(button, findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(controller.position.extentAfter, closeTo(0, 1));
    expect(button, findsNothing);
    expect(tester.takeException(), isNull);
  }, variant: latestMotionVariant);

  testWidgets('long Markdown uses a partial body window and remains selectable', (
    tester,
  ) async {
    await tester.runAsync(() => scope.provider.initialized);
    final content = List.generate(
      35,
      (i) =>
          '### Section $i\n\n- First long list item with enough text to wrap across the conversation width.\n- Second item\n\n| Name | Value |\n| --- | --- |\n| Row $i | Table content |\n',
    ).join('\n');
    scope.provider.restoreWorkspaceConversation({
      'messages': [
        ConversationCodec.message(
          AiMessage(id: 'paint-test', role: 'assistant', content: content),
        ),
      ],
      'history': <Map<String, Object?>>[],
    });
    await tester.pumpWidget(app(disableAnimations: true));
    await tester.pumpAndSettle();
    final scroll = tester
        .widget<SingleChildScrollView>(
          find.byKey(const ValueKey('ai-message-scroll')),
        )
        .controller!;
    final boundaryFinder = find.byKey(
      const ValueKey('ai-message-paint-paint-test'),
    );
    final bodyWindow = tester.state<ChatContentWindowState>(
      find.descendant(
        of: boundaryFinder,
        matching: find.byType(ChatContentWindow),
      ),
    );
    final initialFirst = bodyWindow.firstChildIndex;
    final extent = scroll.position.maxScrollExtent;
    expect(bodyWindow.widget.childCount, greaterThan(8));
    expect(bodyWindow.loadedChildCount, lessThan(bodyWindow.widget.childCount));
    expect(extent, greaterThan(0));
    final initialLoaded = bodyWindow.loadedChildCount;
    scroll.jumpTo(math.min(160, extent));
    await tester.pumpAndSettle();
    expect(bodyWindow.firstChildIndex, lessThan(initialFirst));
    expect(bodyWindow.loadedChildCount, greaterThan(initialLoaded));
    expect(bodyWindow.loadedChildCount, lessThan(bodyWindow.widget.childCount));
    final region = tester.state<SelectableRegionState>(
      find.byType(SelectableRegion),
    );
    region.selectAll(SelectionChangedCause.toolbar);
    await tester.pump();
    final paragraphs = find.descendant(
      of: boundaryFinder,
      matching: find.bySubtype<RichText>(),
    );
    expect(
      paragraphs.evaluate().any(
        (e) => (e.renderObject! as RenderParagraph).selections.any(
          (s) => !s.isCollapsed,
        ),
      ),
      isTrue,
    );
    region.clearSelection();
    region.hideToolbar();
    await tester.pump();
    theme.setTheme(ThemeType.dark);
    await tester.pumpAndSettle();
    final paragraph = find
        .descendant(of: boundaryFinder, matching: find.bySubtype<RichText>())
        .evaluate()
        .map((element) => element.renderObject! as RenderParagraph)
        .firstWhere(
          (paragraph) => paragraph.text.toPlainText().contains('Section 34'),
        );
    bool hasColor(InlineSpan span, Color color) =>
        span.style?.color == color ||
        (span is TextSpan &&
            (span.children?.any((child) => hasColor(child, color)) ?? false));
    expect(hasColor(paragraph.text, theme.themeData.textColorPrimary), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'message repaint boundary updates when a running reply receives content',
    (tester) async {
      await tester.runAsync(() => scope.provider.initialized);
      await scope.provider.saveService(
        name: 'Test',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['test'],
        apiKey: 'key',
      );
      await tester.pumpWidget(app(disableAnimations: true));
      await tester.pumpAndSettle();
      responseGate = Completer<void>();
      unawaited(scope.provider.sendMessage('Paint boundary update'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final reply = scope.provider.messages.last;
      final finder = find.byKey(ValueKey('ai-message-paint-${reply.id}'));
      final boundary = tester.renderObject<RenderRepaintBoundary>(finder);
      boundary.debugResetMetrics();
      responseGate!.complete();
      await pumpAssistantUntilIdle(tester);
      await tester.pumpAndSettle();
      expect(
        tester.renderObject<RenderRepaintBoundary>(finder),
        same(boundary),
      );
      expect(
        find.descendant(
          of: finder,
          matching: find.text(
            'Ready to help with LilygoBox.',
            findRichText: true,
          ),
        ),
        findsOneWidget,
      );
      expect(
        boundary.debugSymmetricPaintCount + boundary.debugAsymmetricPaintCount,
        greaterThan(0),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('many draft images wrap and scroll without covering the editor', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final outer = find.byKey(const ValueKey('ai-composer-context-layer'));
    final initialHeight = tester.getSize(outer).height;
    BorderRadiusGeometry? outerRadius() =>
        (tester.widget<DecoratedBox>(outer).decoration as BoxDecoration)
            .borderRadius;
    final inner = find.byKey(const ValueKey('ai-composer-input-layer'));
    void expectMatchingCorners() {
      expect(outerRadius(), BorderRadius.circular(28));
      final border =
          tester.widget<AnimatedContainer>(inner).decoration as BoxDecoration;
      final clip = tester.widget<ClipRRect>(
        find.descendant(of: inner, matching: find.byType(ClipRRect)),
      );
      expect(border.borderRadius, BorderRadius.circular(23));
      expect(clip.borderRadius, border.borderRadius);
    }

    expectMatchingCorners();
    final bytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=',
    );
    final images = List.generate(
      40,
      (index) => AiImageAttachment(
        name: 'image-$index.png',
        bytes: bytes,
        mimeType: 'image/png',
      ),
    );
    tester
        .widget<ChatComposer>(find.byType(ChatComposer))
        .onAttachmentsChanged(images);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('ai-composer-attachment-layer')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('ai-queue-attachments-divider')),
      findsNothing,
    );
    expect(tester.getSize(outer).height, greaterThan(initialHeight));
    expectMatchingCorners();
    final list = find.byKey(const ValueKey('ai-attachments-scroll'));
    final bar = find.byKey(const ValueKey('ai-attachments-scrollbar'));
    final controller = tester.widget<SingleChildScrollView>(list).controller!;
    expect(tester.getSize(list).height, lessThanOrEqualTo(166));
    expect(controller.position.maxScrollExtent, greaterThan(0));
    expect(tester.widget<Scrollbar>(bar).thumbVisibility, isNull);
    final thumbnails = find.descendant(of: list, matching: find.byType(Image));
    final clips = find.descendant(of: list, matching: find.byType(ClipRRect));
    expect(tester.widgetList<ClipRRect>(clips), isNotEmpty);
    for (final clip in tester.widgetList<ClipRRect>(clips)) {
      expect(clip.borderRadius, BorderRadius.circular(12));
    }
    final firstRect = tester.getRect(thumbnails.first);
    expect(firstRect.width, lessThan(100));
    final row = thumbnails
        .evaluate()
        .map((element) => tester.getRect(find.byWidget(element.widget)))
        .where((rect) => (rect.top - firstRect.top).abs() < .1)
        .toList();
    expect(row, hasLength(10));
    expect(row.last.right, closeTo(tester.getRect(list).right - 12, .1));
    expect(
      firstRect.left - tester.getRect(list).left,
      closeTo(tester.getRect(list).right - row.last.right, .1),
    );
    final original = controller.offset;
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(list),
        scrollDelta: const Offset(0, 100),
        kind: PointerDeviceKind.mouse,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(controller.offset, greaterThan(original));
    await tester.pumpAndSettle();
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pumpAndSettle();
    final last = find.descendant(of: list, matching: find.byType(Image)).last;
    expect(
      tester.getRect(last).bottom,
      lessThanOrEqualTo(tester.getRect(list).bottom + .1),
    );
    expect(
      tester.getRect(last).right,
      lessThanOrEqualTo(tester.getRect(bar).right - 11.9),
    );
    expect(
      tester.getRect(list).bottom,
      lessThanOrEqualTo(
        tester
                .getRect(find.byKey(const ValueKey('ai-composer-input-layer')))
                .top +
            .1,
      ),
    );
    // 滚到最后一张后仍可删除，回调保留其他附件。
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(last));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-remove-image-button')).last);
    await tester.pumpAndSettle();
    expect(
      tester.widget<ChatComposer>(find.byType(ChatComposer)).attachments.length,
      39,
    );
    await mouse.removePointer();
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing key opens model services without losing the draft', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('ai-message-input'));
    await tester.enterText(field, 'Keep this draft');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(navigation.currentPage, AppPage.settings);
    expect(navigation.settingsSection, AppSettingsSection.aiServices);
    expect(tester.widget<TextField>(field).controller!.text, 'Keep this draft');
    expect(requests, 0);
  });

  testWidgets('keeps input focused and editable while a reply is generating', (
    tester,
  ) async {
    responseGate = Completer<void>();
    await tester.runAsync(() => scope.provider.initialized);
    await scope.provider.saveService(
      name: 'DeepSeek',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://api.deepseek.com',
      models: ['deepseek-chat'],
      apiKey: 'test-key',
    );
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('ai-message-input'));
    await tester.enterText(field, 'First message');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump();

    final activeField = tester.widget<TextField>(field);
    expect(scope.provider.busy, isTrue);
    expect(activeField.focusNode!.hasFocus, isTrue);
    expect(activeField.readOnly, isFalse);
    // The header wait is reported after request encoding, not at t = 0.
    final connecting = scope.provider.messages.last;
    expect(connecting.status, AiResponseStatus.connecting);
    expect(
      find.text(
        'Connecting · Worked for ${formatAiDuration(connecting.elapsed!, zh: false, live: true)}',
      ),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Connecting'), findsOneWidget);

    final stopButton = find.byKey(const ValueKey('ai-stop-button'));
    expect(stopButton, findsOneWidget);
    expect(
      tester.widget<TitleBarIconButton>(stopButton).icon,
      Symbols.stop_rounded,
    );
    await tester.enterText(field, 'Next message');
    expect(tester.widget<TextField>(field).controller!.text, 'Next message');

    responseGate!.complete();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 30));
    expect(scope.provider.busy, isFalse);
    expect(find.textContaining('Thinking'), findsNothing);
    expect(find.textContaining('Responding'), findsNothing);
    expect(
      scope.provider.messages.last.content,
      'Ready to help with LilygoBox.',
    );
    await pumpAssistantUntilIdle(tester);
    expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
    expect(tester.widget<TextField>(field).controller!.text, 'Next message');
  });

  testWidgets(
    'square stop button ends the turn and preserves the unsent draft',
    (tester) async {
      await tester.runAsync(() => scope.provider.initialized);
      await scope.provider.saveService(
        name: 'Test',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['test'],
        apiKey: 'key',
      );
      responseGate = Completer<void>();
      await tester.pumpWidget(app());
      final field = find.byKey(const ValueKey('ai-message-input'));
      await tester.enterText(field, 'Start');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      final button = find.byKey(const ValueKey('ai-stop-button'));
      expect(
        tester.widget<TitleBarIconButton>(button).icon,
        Symbols.stop_rounded,
      );
      await tester.tap(button);
      await tester.pump();
      await tester.enterText(field, 'Unsent draft');
      responseGate!.complete();
      await pumpAssistantUntilIdle(tester);
      expect(scope.provider.error, isNull);
      expect(
        scope.provider.messages
            .where((item) => item.role == 'assistant')
            .every((item) => item.content.isEmpty),
        isTrue,
      );
      expect(tester.widget<TextField>(field).controller!.text, 'Unsent draft');
      expect(button, findsNothing);
      expect(find.byKey(const ValueKey('ai-send-button')), findsOneWidget);
      expect(find.text('Resume response'), findsNothing);
      await tester.enterText(field, '');
      await tester.pump();
      final continueButton = find.byKey(const ValueKey('ai-continue-button'));
      expect(
        tester.widget<TitleBarIconButton>(continueButton).icon,
        Symbols.play_arrow_rounded,
      );
      await tester.tap(continueButton);
      await pumpAssistantUntilIdle(tester);
      expect(requests, 2);
      expect(continueButton, findsNothing);
      expect(
        scope.provider.messages.last.content,
        'Ready to help with LilygoBox.',
      );
    },
  );

  testWidgets(
    'request failures stay in their chat turns after later messages',
    (tester) async {
      await tester.runAsync(() => scope.provider.initialized);
      await scope.provider.saveService(
        name: 'Test API',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['test-model'],
        apiKey: 'test-key',
      );
      await tester.pumpWidget(app());
      failRequests = true;
      unawaited(scope.provider.sendMessage('First attempt'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await pumpAssistantUntilIdle(tester);
      await tester.pumpAndSettle();
      final failedHeading = find.textContaining('Processing failed');
      final heading = tester.widget<Text>(failedHeading);
      final errorColor = Theme.of(tester.element(failedHeading))
          .colorScheme
          .error;
      final statusSpan =
          (heading.textSpan as TextSpan).children!.first as TextSpan;
      expect(statusSpan.text, 'Processing failed');
      expect(heading.style?.color, errorColor);
      final details = find.byKey(
        ValueKey('ai-response-details-${scope.provider.messages.last.id}'),
      );
      final arrow = find.descendant(
        of: details,
        matching: find.byIcon(Symbols.chevron_right_rounded),
      );
      expect(tester.widget<Icon>(arrow).color, errorColor);
      expect(
        find.text('This turn failed  HTTP 401: Invalid token'),
        findsOneWidget,
      );
      unawaited(scope.provider.sendMessage('Second attempt'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await pumpAssistantUntilIdle(tester);
      await tester.pumpAndSettle();
      expect(
        find.text('This turn failed  HTTP 401: Invalid token'),
        findsNWidgets(2),
      );
      expect(requests, 2);
      final failedTurns = scope.provider.messages
          .where((message) => message.requestError != null)
          .toList();
      expect(failedTurns, hasLength(2));
      expect(
        failedTurns.every(
          (message) => message.status == AiResponseStatus.failed,
        ),
        isTrue,
      );
      failRequests = false;
      unawaited(scope.provider.sendMessage('Try again'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await pumpAssistantUntilIdle(tester);
      await tester.pumpAndSettle();
      expect(
        find.text('This turn failed  HTTP 401: Invalid token'),
        findsNWidgets(2),
      );
      expect(scope.provider.messages.last.status, AiResponseStatus.completed);
      expect(scope.provider.messages.last.requestError, isNull);
      expect(requestBodies.last, isNot(contains('Invalid token')));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'process highlight follows the visible event and colors its time',
    (tester) async {
      final failure = AiProcessEvent(
        type: AiProcessEventType.action,
        elapsed: Duration(seconds: 3),
        action: AiProcessingStep(
          name: 'read_process',
          arguments: {},
          succeeded: false,
          output: '',
        ),
      );
      const waiting = AiProcessEvent(
        type: AiProcessEventType.status,
        elapsed: Duration(seconds: 4),
        status: AiResponseStatus.awaitingReply,
      );
      await tester.pumpWidget(
        app(
          content: Builder(
            builder: (context) {
              bool? highlighted(
                AiResponseStatus status,
                List<AiProcessEvent> events,
              ) => aiMessageProcessSummary(
                context,
                AiMessage(
                  id: 'process',
                  role: 'assistant',
                  content: '',
                  status: status,
                  processEvents: events,
                ),
              )?.highlight;
              expect(
                highlighted(AiResponseStatus.awaitingReply, [failure]),
                isTrue,
              );
              expect(
                highlighted(AiResponseStatus.awaitingReply, [failure, waiting]),
                isFalse,
              );
              expect(
                highlighted(AiResponseStatus.completed, [failure]),
                isFalse,
              );
              return Column(
                children: [
                  AiProcessEventView(event: failure, theme: theme.themeData),
                  AiProcessEventView(event: waiting, theme: theme.themeData),
                ],
              );
            },
          ),
        ),
      );
      final failedTime = find.text('00:03.000');
      expect(
        tester.widget<Text>(failedTime).style?.color,
        Theme.of(tester.element(failedTime)).colorScheme.error,
      );
      expect(
        tester.widget<Text>(find.text('00:04.000')).style?.color,
        theme.themeData.textColorTertiary,
      );
    },
  );

  testWidgets('model header countdown starts on retry and ends at headers', (
    tester,
  ) async {
    await tester.runAsync(() => scope.provider.initialized);
    await scope.provider.saveService(
      name: 'Test API',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['test-model'],
      apiKey: 'test-key',
    );
    await tester.pumpWidget(app());
    responseGate = Completer<void>();
    unawaited(scope.provider.sendMessage('Hello'));
    for (var i = 0; i < 20 && requests == 0; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(requests, 1);
    expect(find.textContaining('s remaining'), findsNothing);
    await tester.pump(const Duration(seconds: 60));
    expect(requests, 1);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(requests, 2);
    expect(
      find.textContaining('Model request retry (1/9) · 60s remaining'),
      findsOneWidget,
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1100)),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(
      find.textContaining('Model request retry (1/9) · 59s remaining'),
      findsOneWidget,
    );
    responseGate!.complete();
    await pumpAssistantUntilIdle(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('s remaining'), findsNothing);
    expect(requests, 2);
  });

  testWidgets('retry state and its cause are shown in the matching chat turn', (
    tester,
  ) async {
    await tester.runAsync(() => scope.provider.initialized);
    await scope.provider.saveService(
      name: 'Test API',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['test-model'],
      apiKey: 'test-key',
    );
    await tester.pumpWidget(app());
    transientFailures = 1;
    unawaited(scope.provider.sendMessage('Hello'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    for (
      var i = 0;
      i < 20 && scope.provider.messages.last.retries.isEmpty;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.pump();
    expect(scope.provider.messages.last.status, AiResponseStatus.retrying);
    expect(
      find.textContaining('Retrying in 4s (1/9): HTTP 503'),
      findsOneWidget,
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1100)),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(
      find.textContaining('Retrying in 3s (1/9): HTTP 503'),
      findsOneWidget,
    );
    expect(requests, 1);
    await pumpAssistantUntilIdle(tester);
    await tester.pumpAndSettle();
    final reply = scope.provider.messages.last;
    expect(reply.status, AiResponseStatus.completed);
    expect(reply.retries.single.attempt, 1);
    expect(reply.requestError, isNull);
    expect(requests, 2);
    await tester.tap(find.byKey(ValueKey('ai-response-details-${reply.id}')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Model request retry (1/9): HTTP 503'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  for (final locale in ['en', 'zh']) {
    testWidgets('web failure reason appears in elapsed details: ' + locale, (
      tester,
    ) async {
      failWebTool = true;
      await tester.runAsync(() => scope.provider.initialized);
      await scope.provider.saveService(
        name: 'Test',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test',
        models: ['test'],
        apiKey: 'key',
      );
      await tester.pumpWidget(app(locale: locale));
      unawaited(scope.provider.sendMessage('Read webpage'));
      await pumpAssistantUntilIdle(tester);
      await tester.pumpAndSettle();
      final reply = scope.provider.messages.last;
      await tester.tap(find.byKey(ValueKey('ai-response-details-${reply.id}')));
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(AssistantPage));
      final l10n = AppLocalizations.of(context);
      expect(find.text(l10n.aiWebUnsupportedScheme), findsNothing);
      await tester.tap(find.textContaining(l10n.aiWebFailed('example.com')));
      await tester.pumpAndSettle();
      expect(find.text(l10n.aiWebUnsupportedScheme), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'tool preamble and answer have separate ordered elapsed sections',
    (tester) async {
      showProcess = true;
      await tester.runAsync(() => scope.provider.initialized);
      await scope.provider.saveService(
        name: 'Test',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['test'],
        apiKey: 'key',
      );
      await tester.pumpWidget(app());
      await tester.enterText(
        find.byKey(const ValueKey('ai-message-input')),
        'Switch theme',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await pumpAssistantUntilIdle(tester);
      await tester.pumpAndSettle();
      final replies = scope.provider.messages
          .where((message) => message.role == 'assistant')
          .toList();
      expect(replies, hasLength(2));
      final firstHeader = find.byKey(
        ValueKey('ai-response-details-${replies.first.id}'),
      );
      final nextHeader = find.byKey(
        ValueKey('ai-response-details-${replies.last.id}'),
      );
      final preamble = find.text('Updating the theme.', findRichText: true);
      final answer = find.text(
        'Ready to help with LilygoBox.',
        findRichText: true,
      );
      expect(firstHeader, findsOneWidget);
      expect(nextHeader, findsOneWidget);
      expect(preamble, findsOneWidget);
      expect(answer, findsOneWidget);
      expect(
        tester.getTopLeft(firstHeader).dy,
        lessThan(tester.getTopLeft(preamble).dy),
      );
      expect(
        tester.getTopLeft(preamble).dy,
        lessThan(tester.getTopLeft(nextHeader).dy),
      );
      expect(
        tester.getTopLeft(nextHeader).dy,
        lessThan(tester.getTopLeft(answer).dy),
      );
      expect(replies.first.processingSteps, isEmpty);
      expect(replies.last.processingSteps.single.name, 'set_theme');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'select all always includes elapsed heading and only visible details',
    (tester) async {
      await tester.runAsync(() => scope.provider.initialized);
      await scope.provider.saveService(
        name: 'Test',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['test'],
        apiKey: 'key',
      );
      await tester.pumpWidget(app());
      unawaited(scope.provider.sendMessage('USER_SELECTION_TEST'));
      await pumpAssistantUntilIdle(tester);
      await tester.pumpAndSettle();
      final reply = scope.provider.messages.last;
      final header = find.byKey(ValueKey('ai-response-details-${reply.id}'));
      final region = tester.state<SelectableRegionState>(
        find.byType(SelectableRegion),
      );
      bool selected(Finder root) => find
          .descendant(of: root, matching: find.bySubtype<RichText>())
          .evaluate()
          .any(
            (element) => (element.renderObject! as RenderParagraph).selections
                .any((selection) => !selection.isCollapsed),
          );
      region.selectAll(SelectionChangedCause.toolbar);
      await tester.pump();
      expect(selected(find.text('USER_SELECTION_TEST')), isTrue);
      expect(selected(header), isTrue);
      final heading = tester
          .renderObjectList<RenderParagraph>(
            find.descendant(of: header, matching: find.bySubtype<RichText>()),
          )
          .singleWhere((paragraph) => paragraph.selections.isNotEmpty);
      final boxes = heading.getBoxesForSelection(heading.selections.single);
      expect(boxes, isNotEmpty);
      final highlight = paints;
      for (final box in boxes) {
        highlight.rect(rect: box.toRect(), color: heading.selectionColor);
      }
      expect(heading, highlight);
      await tester.ensureVisible(header);
      region.hideToolbar();
      await tester.pumpAndSettle();
      await tester.tap(header);
      await tester.pumpAndSettle();
      expect(selected(header), isFalse);
      expect(selected(find.text('USER_SELECTION_TEST')), isFalse);
      region.selectAll(SelectionChangedCause.toolbar);
      await tester.pump();
      expect(selected(header), isTrue);
      expect(
        selected(find.byKey(const ValueKey('ai-response-details-expanded'))),
        isTrue,
      );
      expect(find.byType(SelectableText), findsNothing);
      region.hideToolbar();
      await tester.pumpAndSettle();
      await tester.tap(header);
      await tester.pumpAndSettle();
      expect(selected(header), isFalse);
      expect(selected(find.text('USER_SELECTION_TEST')), isFalse);
      region.selectAll(SelectionChangedCause.toolbar);
      await tester.pump();
      expect(selected(header), isTrue);
      expect(
        find.byKey(const ValueKey('ai-response-details-expanded')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('user bubbles keep the single-line capsule radius as they grow', (
    tester,
  ) async {
    await tester.runAsync(() => scope.provider.initialized);
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1600, 1000);
    const longLine = '这是一条长度超过滚动视口预判阈值但在宽窗口中仍然可以完整显示在一行里的用户消息测试文字';
    final messages = [
      AiMessage(id: 'short', role: 'user', content: 'Short message'),
      AiMessage(id: 'line', role: 'user', content: longLine),
      AiMessage(
        id: 'multiline',
        role: 'user',
        content: 'first line\nsecond line',
      ),
      AiMessage(
        id: 'image',
        role: 'user',
        content: 'image caption',
        attachments: [
          AiImageAttachment(
            name: 'image.png',
            bytes: base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=',
            ),
            mimeType: 'image/png',
          ),
        ],
      ),
    ];
    scope.provider.restoreWorkspaceConversation({
      'messages': messages.map(ConversationCodec.message).toList(),
      'history': <Map<String, Object?>>[],
    });
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    Finder bubbleFor(String text) => find.ancestor(
      of: find.text(text),
      matching: find.byWidgetPredicate((widget) {
        if (widget is! DecoratedBox) return false;
        final decoration = widget.decoration;
        return decoration is BoxDecoration &&
            decoration.color == theme.themeData.primary;
      }),
    );
    BorderRadiusGeometry? radiusFor(String text) =>
        (tester.widget<DecoratedBox>(bubbleFor(text)).decoration
                as BoxDecoration)
            .borderRadius;

    final oneLineHeight = tester.getSize(bubbleFor('Short message')).height;
    final capsuleRadius = BorderRadius.circular(oneLineHeight / 2);
    expect(tester.getSize(bubbleFor(longLine)).height, oneLineHeight);
    expect(radiusFor('Short message'), capsuleRadius);
    expect(radiusFor(longLine), capsuleRadius);
    expect(radiusFor('first line\nsecond line'), capsuleRadius);
    expect(radiusFor('image caption'), capsuleRadius);
    final thumbnail = find.ancestor(
      of: find.descendant(
        of: bubbleFor('image caption'),
        matching: find.byType(Image),
      ),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is ClipRRect &&
            widget.child is ColoredBox &&
            (widget.child as ColoredBox).child is Image,
      ),
    );
    expect(
      tester.widget<ClipRRect>(thumbnail).borderRadius,
      BorderRadius.circular(12),
    );

    tester.view.physicalSize = const Size(500, 1000);
    await tester.pumpAndSettle();
    expect(
      tester.getSize(bubbleFor(longLine)).height,
      greaterThan(oneLineHeight),
    );
    expect(radiusFor(longLine), capsuleRadius);

    tester.view.physicalSize = const Size(1600, 1000);
    await tester.pumpWidget(app(scale: 1.5));
    await tester.pumpAndSettle();
    final scaledHeight = tester.getSize(bubbleFor('Short message')).height;
    final scaledRadius = BorderRadius.circular(scaledHeight / 2);
    expect(scaledHeight, greaterThan(oneLineHeight));
    expect(radiusFor('Short message'), scaledRadius);
    expect(radiusFor('first line\nsecond line'), scaledRadius);
    expect(radiusFor('image caption'), scaledRadius);
  });

  testWidgets('select all copies a capped windowed user bubble in full', (
    tester,
  ) async {
    await tester.runAsync(() => scope.provider.initialized);
    final text = List.generate(4000, (index) => 'Code line $index;').join('\n');
    final messages = [
      AiMessage(id: 'code', role: 'user', content: text),
      AiMessage(id: 'response', role: 'assistant', content: 'Received.'),
    ];
    scope.provider.restoreWorkspaceConversation({
      'messages': messages.map(ConversationCodec.message).toList(),
      'history': <Map<String, Object?>>[],
    });
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final bubble = find.byKey(const ValueKey('ai-user-bubble-scroll-code'));
    expect(tester.getSize(bubble).height, 800);
    final inset = tester
        .widget<SingleChildScrollView>(bubble)
        .padding!
        .resolve(TextDirection.ltr);
    expect(inset.left, inset.right);
    final scroll = tester.widget<SingleChildScrollView>(bubble).controller!;
    expect(scroll.offset, 0);
    final window = tester.state<ChatContentWindowState>(
      find.descendant(of: bubble, matching: find.byType(ChatContentWindow)),
    );
    expect(window.firstChildIndex, 0);
    expect(window.loadedChildCount, lessThan(window.widget.childCount));
    await tester.tap(
      find.text('Received.', findRichText: true),
      kind: PointerDeviceKind.mouse,
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(copied, '$text\n\nReceived.');
  });

  testWidgets('time tool uses a clock for execution and result', (
    tester,
  ) async {
    await tester.runAsync(() => scope.provider.initialized);
    await scope.provider.saveService(
      name: 'Test',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test',
      models: ['test'],
      apiKey: 'key',
    );
    showProcess = true;
    showTimeTool = true;
    await tester.pumpWidget(app());
    unawaited(scope.provider.sendMessage('Check the time'));
    await pumpAssistantUntilIdle(tester);
    await tester.pumpAndSettle();
    final reply = scope.provider.messages.last;
    final header = find.byKey(ValueKey('ai-response-details-${reply.id}'));
    await tester.ensureVisible(header);
    final trigger = tester.getRect(header);
    expect(trigger.height, greaterThanOrEqualTo(26));
    final messageRect = tester.getRect(
      find.ancestor(of: header, matching: find.byType(Column)).first,
    );
    expect(trigger.right, lessThan(messageRect.right));
    // 点击用时右侧空白不应打开详情。
    await tester.tapAt(Offset(messageRect.right - 4, trigger.center.dy));
    await tester.pumpAndSettle();
    expect(find.textContaining('Read current time'), findsNothing);
    await tester.tap(header);
    await tester.pumpAndSettle();
    expect(find.textContaining('Read current time'), findsOneWidget);
    expect(find.byIcon(Symbols.schedule_rounded), findsOneWidget);
    expect(find.text('Executing tools'), findsNothing);
    expect(find.text('Waiting for the model response'), findsOneWidget);
    expect(find.byIcon(Symbols.handyman_rounded), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('process is collapsed by default and scrolls when expanded', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(420, 760));
    await tester.runAsync(() => scope.provider.initialized);
    await scope.provider.saveService(
      name: 'Test',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['test'],
      apiKey: 'key',
    );
    showProcess = true;
    await tester.pumpWidget(app(scale: 1.5));
    unawaited(scope.provider.sendMessage('Switch the theme.'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await pumpAssistantUntilIdle(tester);
    await tester.pumpAndSettle();
    final reply = scope.provider.messages.last;
    expect(reply.content, 'Ready to help with LilygoBox.');
    expect(find.textContaining('Model reasoning'), findsNothing);
    expect(
      find.text('Updating the theme.', findRichText: true),
      findsOneWidget,
    );
    final header = find.byKey(ValueKey('ai-response-details-${reply.id}'));
    await tester.ensureVisible(header);
    await tester.tap(header);
    await tester.pumpAndSettle();
    expect(find.textContaining('Model reasoning'), findsOneWidget);
    expect(find.text('Inspect the current theme.'), findsNothing);
    expect(find.textContaining('Change theme to Dark'), findsOneWidget);
    expect(find.text('Waiting for the model response'), findsOneWidget);
    final thought = List.filled(30, 'Confirm the setting result. ').join();
    expect(find.text(thought), findsNothing);
    await tester.ensureVisible(find.textContaining('Model reasoning'));
    await tester.tap(find.textContaining('Model reasoning'));
    await tester.pumpAndSettle();
    expect(find.text(thought), findsOneWidget);
    final scroll = find
        .ancestor(
          of: find.text(thought),
          matching: find.byType(SingleChildScrollView),
        )
        .first;
    final controller = tester.widget<SingleChildScrollView>(scroll).controller!;
    expect(tester.getSize(scroll).height, lessThanOrEqualTo(300));
    expect(controller.position.maxScrollExtent, greaterThan(0));
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();
    await capture(tester, 'process-details');
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(header);
    await tester.tap(header);
    await tester.pumpAndSettle();
    expect(find.textContaining('Model reasoning'), findsNothing);
  });

  testWidgets('shift enter and IME confirmation do not submit messages', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('ai-message-input'));
    await tester.enterText(field, 'First line');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(requests, 0);
    expect(navigation.currentPage, AppPage.home);
    final controller = tester.widget<TextField>(field).controller!;
    controller.value = const TextEditingValue(
      text: '拼音',
      selection: TextSelection.collapsed(offset: 2),
      composing: TextRange(start: 0, end: 2),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(navigation.currentPage, AppPage.home);
    expect(requests, 0);
  });

  testWidgets('control Y redoes text after control Z in the composer', (
    tester,
  ) async {
    await tester.pumpWidget(app(shortcuts: appKeyboardShortcuts));
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('ai-message-input'));
    final controller = tester.widget<TextField>(field).controller!;
    await tester.tap(field);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.enterText(field, 'Draft to restore');
    await tester.pump(const Duration(milliseconds: 600));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(controller.text, isEmpty);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyY);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(controller.text, 'Draft to restore');
    expect(requests, 0);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('clicking editor padding and toolbar whitespace focuses text', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('ai-message-input'));
    final focus = tester.widget<TextField>(field).focusNode!;
    final rect = tester.getRect(
      find.byKey(const ValueKey('ai-composer-input-layer')),
    );
    for (final point in [
      rect.topCenter + const Offset(0, 4),
      rect.centerLeft + const Offset(4, 0),
      rect.bottomCenter - const Offset(0, 15),
    ]) {
      focus.unfocus();
      await tester.pump();
      expect(focus.hasFocus, isFalse);
      final gesture = await tester.startGesture(
        point,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(const Duration(milliseconds: 150));
      expect(focus.hasFocus, isTrue);
      await tester.pump(const Duration(seconds: 1));
      expect(focus.hasFocus, isTrue);
      await gesture.up();
      await tester.pump();
      expect(focus.hasFocus, isTrue);
      // 已聚焦时再次按下，不能先失焦再等松开恢复。
      final held = await tester.startGesture(
        point,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      expect(focus.hasFocus, isTrue);
      await tester.pump(const Duration(seconds: 1));
      expect(focus.hasFocus, isTrue);
      await held.up();
      await tester.pump();
    }
  });

  testWidgets('clicking send does not focus the input again', (tester) async {
    responseGate = Completer<void>();
    await tester.runAsync(() => scope.provider.initialized);
    await scope.provider.saveService(
      name: 'DeepSeek',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://api.deepseek.com',
      models: ['deepseek-chat'],
      apiKey: 'test-key',
    );
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final input = find.byKey(const ValueKey('ai-message-input'));
    await tester.enterText(input, 'Send with the button');
    await tester.pump();
    expect(
      tester
          .widget<TitleBarIconButton>(
            find.byKey(const ValueKey('ai-send-button')),
          )
          .size,
      30,
    );
    await tester.tap(find.byKey(const ValueKey('ai-send-button')));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(scope.provider.busy, isTrue, reason: 'request count: $requests');
    expect(tester.widget<TextField>(input).focusNode!.hasFocus, isFalse);
    expect(
      tester
          .widget<TitleBarIconButton>(
            find.byKey(const ValueKey('ai-stop-button')),
          )
          .size,
      30,
    );

    responseGate!.complete();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await pumpAssistantUntilIdle(tester);
  });

  testWidgets('home and AI settings adapt to narrow windows and large text', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final type in ThemeType.values) {
      theme.setTheme(type);
      for (final locale in ['en', 'zh']) {
        await tester.binding.setSurfaceSize(const Size(390, 720));
        await tester.pumpWidget(app(scale: 1.6, locale: locale));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final inputScrollbars = find.descendant(
          of: find.byType(ChatComposer),
          matching: find.byType(Scrollbar),
        );
        expect(inputScrollbars, findsOneWidget);
        final field = find.byKey(const ValueKey('ai-message-input'));
        await tester.enterText(field, 'Line 1\nLine 2\nLine 3\nLine 4');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        navigation.openAiSettings();
        await tester.pumpWidget(
          app(settings: true, scale: 1.6, locale: locale),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('ai-add-service')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        navigation.closeSettings();
      }
    }
  });

  testWidgets(
    'model selector searches services and switches without navigation or lost drafts',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      expect(scope.provider.credentialLoaded, isTrue);
      final first = await scope.provider.saveService(
        name: 'DeepSeek',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://api.deepseek.com',
        models: ['deepseek-chat', 'deepseek-reasoner'],
        apiKey: 'first-key',
      );
      final second = await scope.provider.saveService(
        name: 'Gateway',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['custom-model', 'group/gpt-6.2-sol', 'codex-auto-review'],
        apiKey: 'second-key',
      );
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      final modelButton = find.byKey(const ValueKey('ai-model-selector'));
      final deepSeekIcon = find.byKey(
        const ValueKey('ai-model-brand-deepseek'),
      );
      final openAiIcon = find.byKey(const ValueKey('ai-model-brand-openai'));
      final defaultIcon = find.byIcon(Symbols.blur_on);
      expect(
        find.descendant(of: modelButton, matching: deepSeekIcon),
        findsOneWidget,
      );
      final permissionButton = find.byKey(
        const ValueKey('ai-permissions-button'),
      );
      expect(
        tester.getSize(modelButton).height,
        closeTo(tester.getSize(permissionButton).height, .01),
      );
      expect(
        tester.widget<MenuItemSurface>(modelButton).borderRadius,
        tester.widget<MenuItemSurface>(permissionButton).borderRadius,
      );
      final input = find.byKey(const ValueKey('ai-message-input'));
      await tester.enterText(input, 'Keep this draft');
      await tester.tap(find.byKey(const ValueKey('ai-model-selector')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AnimatedRotation>(
              find.byKey(const ValueKey('ai-model-selector-arrow')),
            )
            .turns,
        0.5,
      );
      expect(navigation.currentPage, AppPage.home);
      expect(find.text('For next messages'), findsNothing);
      expect(find.text('Add model service'), findsNothing);
      for (final (service, model, brandIcon, iconSize) in [
        (first, 'deepseek-chat', deepSeekIcon, 16.0),
        (first, 'deepseek-reasoner', deepSeekIcon, 16.0),
        (second, 'custom-model', defaultIcon, 16.0),
        (second, 'group/gpt-6.2-sol', openAiIcon, 14.0),
        (second, 'codex-auto-review', openAiIcon, 14.0),
      ]) {
        final row = find.byKey(ValueKey('ai-model-$service-$model'));
        final icon = find.descendant(of: row, matching: brandIcon);
        expect(icon, findsOneWidget);
        expect(tester.getSize(row).height, 28);
        expect(tester.getSize(icon), Size.square(iconSize));
        expect(
          tester.getCenter(icon).dy,
          closeTo(tester.getCenter(row).dy, .01),
        );
        final label = find.descendant(of: row, matching: find.text(model));
        expect(
          tester.getRect(icon).right,
          lessThan(tester.getRect(label).left),
        );
      }
      await capture(tester, 'model-selector-dark');
      final search = find.byKey(const ValueKey('ai-model-search'));
      final selectedRow = find.byKey(ValueKey('ai-model-$first-deepseek-chat'));
      final selectedIcon = find.descendant(
        of: selectedRow,
        matching: deepSeekIcon,
      );
      expect(tester.widget<SvgPicture>(selectedIcon).colorFilter, isNull);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(search));
      await mouse.moveTo(tester.getCenter(selectedRow));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SvgPicture>(selectedIcon).colorFilter,
        const ColorFilter.mode(Colors.white, BlendMode.srcIn),
      );
      await mouse.moveTo(tester.getCenter(search));
      await tester.pumpAndSettle();
      expect(tester.widget<SvgPicture>(selectedIcon).colorFilter, isNull);
      await mouse.removePointer();
      expect(find.text('Filter by model name or service name.'), findsNothing);
      final searchInput = search;
      expect(
        tester.widget<TextField>(searchInput).decoration!.labelText,
        isNull,
      );
      expect(tester.widget<TextField>(searchInput).autofocus, isFalse);
      expect(
        tester.widget<TextField>(searchInput).focusNode!.hasFocus,
        isFalse,
      );
      final searchDecoration = tester
          .widget<TextField>(searchInput)
          .decoration!;
      expect(searchDecoration.hintText, 'Search models or providers');
      expect(searchDecoration.isDense, isTrue);
      expect(
        (searchDecoration.border as OutlineInputBorder).borderRadius,
        BorderRadius.circular(999),
      );
      await tester.enterText(search, 'no-such-model');
      await tester.pumpAndSettle();
      expect(find.text('No matching models'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(search).controller!.text, isEmpty);
      expect(
        find.byKey(ValueKey('ai-model-$first-deepseek-reasoner')),
        findsOneWidget,
      );
      await tester.enterText(search, 'gateway');
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('ai-model-$first-deepseek-reasoner')),
        findsNothing,
      );
      await tester.tap(find.byKey(ValueKey('ai-model-$second-custom-model')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AnimatedRotation>(
              find.byKey(const ValueKey('ai-model-selector-arrow')),
            )
            .turns,
        0,
      );
      expect(scope.provider.selectedService?.id, second);
      expect(scope.provider.selectedModel, 'custom-model');
      expect(
        find.descendant(of: modelButton, matching: defaultIcon),
        findsOneWidget,
      );
      expect(
        tester.widget<TextField>(input).controller!.text,
        'Keep this draft',
      );
      expect(navigation.currentPage, AppPage.home);
      expect(requests, 0);
      expect(find.byKey(const ValueKey('ai-model-search')), findsNothing);
      expect(find.byKey(const ValueKey('ai-tools-button')), findsNothing);
      expect(find.text('Approval required for changes'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'model menu stays compact without focusing search in narrow large text layouts',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const models = ['deepseek-chat', 'group/gpt-6.2-sol', '自定义模型'];
      final service = await scope.provider.saveService(
        name: 'Gateway',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: models,
        apiKey: 'key',
      );
      for (final locale in ['en', 'zh']) {
        await tester.pumpWidget(app(scale: 1.6, locale: locale));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('ai-model-selector')));
        await tester.pumpAndSettle();
        final search = tester.widget<TextField>(
          find.byKey(const ValueKey('ai-model-search')),
        );
        expect(search.focusNode!.hasFocus, isFalse);
        final heights = {
          for (final model in models)
            tester
                .getSize(find.byKey(ValueKey('ai-model-$service-$model')))
                .height,
        };
        expect(heights, hasLength(1));
        expect(heights.single, greaterThan(28));
        expect(tester.takeException(), isNull);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  for (final reasoning in [false, true]) {
    testWidgets(
      'model list reveals selection and pins the visible service: reasoning=$reasoning',
      (tester) async {
        await tester.runAsync(() => scope.provider.initialized);
        await scope.provider.saveService(
          name: 'First service',
          protocol: AiApiProtocol.openAiChatCompletions,
          baseUrl: 'https://first.test/v1',
          models: List.generate(20, (i) => 'first-$i'),
          apiKey: 'key',
        );
        final selectedModel = reasoning ? 'o3' : 'chosen-model';
        final service = await scope.provider.saveService(
          name: 'Second service',
          protocol: AiApiProtocol.openAiChatCompletions,
          baseUrl: 'https://second.test/v1',
          models: [
            ...List.generate(15, (i) => 'second-$i'),
            selectedModel,
            ...List.generate(15, (i) => 'last-$i'),
          ],
          apiKey: 'key',
        );
        await scope.provider.selectModel(service, selectedModel);
        await tester.pumpWidget(app());
        await tester.pumpAndSettle();
        final trigger = find.byKey(const ValueKey('ai-model-selector'));
        await tester.tap(trigger);
        await tester.pumpAndSettle();
        if (reasoning) {
          await tester.tap(find.byKey(const ValueKey('ai-reasoning-models')));
          await tester.pumpAndSettle();
        }
        final list = find.byKey(const ValueKey('ai-model-list-scroll'));
        final controller = tester.widget<ListView>(list).controller!;
        final selected = find.byKey(
          ValueKey('ai-model-$service-$selectedModel'),
        );
        final viewport = tester.getRect(list);
        final row = tester.getRect(selected);
        final menuRect = tester.getRect(
          find.byKey(const ValueKey('ai-model-menu-surface')),
        );
        final sbRect = tester.getRect(
          find.byKey(const ValueKey('ai-model-list-scrollbar')),
        );
        expect(menuRect.right - sbRect.right, closeTo(0, .1));
        expect(
          menuRect.right - row.right,
          closeTo(row.left - menuRect.left, .1),
        );
        final pinned = find.byKey(const ValueKey('ai-model-pinned-service'));
        expect(tester.getRect(pinned).top, closeTo(viewport.top - 1, .1));
        expect(row.top, closeTo(tester.getRect(pinned).bottom, 1));
        expect(row.bottom, lessThanOrEqualTo(viewport.bottom));
        expect(controller.offset, greaterThan(0));
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('ai-model-pinned-service')),
            matching: find.text('Second service'),
          ),
          findsOneWidget,
        );
        final search = find.byKey(const ValueKey('ai-model-search'));
        expect(tester.widget<TextField>(search).focusNode!.hasFocus, isFalse);
        controller.jumpTo(100);
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('ai-model-pinned-service')),
            matching: find.text('First service'),
          ),
          findsOneWidget,
        );
        await tester.enterText(search, 'no match');
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('ai-model-pinned-service')),
          findsNothing,
        );
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        await tester.tap(trigger);
        await tester.pumpAndSettle();
        if (reasoning) {
          await tester.tap(find.byKey(const ValueKey('ai-reasoning-models')));
          await tester.pumpAndSettle();
        }
        expect(
          tester.getRect(selected).top,
          closeTo(tester.getRect(pinned).bottom, 1),
        );
        expect(
          tester.getRect(selected).bottom,
          lessThanOrEqualTo(tester.getRect(list).bottom),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'workflow card model menus configure primary and child agents independently',
    (tester) async {
      const desktop = Size(1600, 1000);
      await tester.binding.setSurfaceSize(desktop);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.runAsync(() => scope.provider.initialized);
      final service = await scope.provider.saveService(
        name: 'Workflow models',
        protocol: AiApiProtocol.openAiResponses,
        baseUrl: 'https://example.test/v1',
        models: ['gpt-6.2-sol', 'gpt-6.1-sol', 'gpt-6-astra'],
        apiKey: 'key',
      );
      final (workspaces, primary, child) = (await tester.runAsync(() async {
        final workspaces = AiWorkspaceProvider(scope.provider);
        addTearDown(workspaces.dispose);
        final primary = await workspaces.createPrimary(
          title: 'Main',
          task: '',
          model: 'gpt-6.2-sol',
        );
        final child = await workspaces.create(
          title: 'Child',
          task: 'Wait',
          parentId: primary.id,
          startImmediately: false,
        );
        return (workspaces, primary, child);
      }))!;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: shell),
            ChangeNotifierProvider.value(value: workspaces),
          ],
          child: app(content: const TaskTopologyPage()),
        ),
      );
      await tester.pumpAndSettle();
      final l10n = AppLocalizations.of(
        tester.element(find.byType(TaskTopologyPage)),
      );
      final dialog = find.byType(AppDialog);
      final selector = find.descendant(
        of: dialog,
        matching: find.byKey(const ValueKey('topology-agent-model-select')),
      );
      final trigger = find.descendant(
        of: selector,
        matching: find.byKey(const ValueKey('ai-model-selector')),
      );

      Rect dialogTextRect(String text) => tester.getRect(
        find.descendant(of: dialog, matching: find.text(text)),
      );

      Future<void> tap(Finder target) async {
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      Future<void> configure(
        AiAgentWorkspace agent,
        String model, {
        bool ultrafast = false,
      }) async {
        await tester.tap(
          find.byKey(ValueKey('topology-node-${agent.id}')),
          buttons: kSecondaryMouseButton,
          kind: PointerDeviceKind.mouse,
        );
        await tester.pumpAndSettle();
        await tap(find.text(l10n.aiTopologyModel));
        expect(dialog, findsOneWidget);
        final surface = tester.getRect(
          find.descendant(of: dialog, matching: find.byType(Material)).first,
        );
        final title = dialogTextRect(l10n.aiTopologyModel);
        final name = dialogTextRect(agent.title);
        final help = dialogTextRect(l10n.aiTopologyModelHelp);
        final id = dialogTextRect(l10n.aiAgentIdValue(agent.id));
        final modelLabel = dialogTextRect(l10n.aiSelectModel);
        final labels = modelLabel.expandToInclude(help);
        final button = tester.getRect(trigger);
        expect(surface.width, 540);
        expect(name.left - surface.left, closeTo(24, .01));
        expect(help.left, closeTo(name.left, .01));
        expect(surface.right - button.right, closeTo(24, .01));
        expect(title.bottom, lessThan(name.top));
        expect(name.bottom, lessThan(id.top));
        expect(id.left, closeTo(name.left, .01));
        expect(id.bottom, lessThan(modelLabel.top));
        expect(id.bottom, lessThan(button.top));
        expect(modelLabel.bottom, lessThan(help.top));
        expect(labels.right, lessThan(button.left));
        expect(button.center.dy, closeTo(labels.center.dy, .01));

        await tester.binding.setSurfaceSize(const Size(390, 720));
        await tester.pumpAndSettle();
        expect(
          tester.getRect(trigger).top,
          greaterThan(dialogTextRect(l10n.aiTopologyModelHelp).bottom),
        );
        await tester.binding.setSurfaceSize(desktop);
        await tester.pumpAndSettle();
        expect(
          tester.widget<ModelSelector>(selector).assistant,
          same(agent.assistant),
        );
        await tap(trigger);
        await tap(find.byKey(const ValueKey('ai-reasoning-models')));
        await tap(find.byKey(ValueKey('ai-model-$service-$model')));
        expect(agent.assistant.selectedModel, model);
        final slider = tester.getRect(
          find.byKey(const ValueKey('ai-reasoning-slider')),
        );
        await tester.tapAt(Offset(slider.right - 2, slider.center.dy));
        await tester.pumpAndSettle();
        final speed = find.byKey(const ValueKey('ai-processing-speed-toggle'));
        await tap(speed);
        if (ultrafast) await tap(speed);
        await tap(trigger);
        Navigator.of(tester.element(dialog)).pop();
        await tester.pumpAndSettle();
        expect(dialog, findsNothing);
      }

      Record configuration(AiAgentWorkspace agent) => (
        agent.assistant.selectedModel,
        agent.assistant.reasoningEffort,
        agent.assistant.processingSpeed,
      );

      final originalChild = configuration(child);
      await configure(primary, 'gpt-6.1-sol');
      const primarySettings = (
        'gpt-6.1-sol',
        AiReasoningEffort.ultra,
        AiProcessingSpeed.fast,
      );
      expect(configuration(primary), primarySettings);
      expect(configuration(child), originalChild);

      await configure(child, 'gpt-6-astra', ultrafast: true);
      expect(configuration(child), (
        'gpt-6-astra',
        AiReasoningEffort.max,
        AiProcessingSpeed.ultrafast,
      ));
      expect(configuration(primary), primarySettings);
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'deleted model returns the live workspace selector to Choose model',
    (tester) async {
      await tester.runAsync(() => scope.provider.initialized);
      final service = await scope.provider.saveService(
        name: 'Models',
        protocol: AiApiProtocol.openAiResponses,
        baseUrl: 'https://example.test/v1',
        models: ['gpt-6.1-sol', 'gpt-6-astra'],
        apiKey: 'key',
      );
      final agent = scope.provider.forkForWorkspace();
      addTearDown(agent.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ModelSelector(theme: theme.themeData, assistant: agent),
          ),
          localizationsDelegates: appLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('gpt-6.1-sol'), findsOneWidget);
      await scope.provider.saveService(
        id: service,
        name: 'Models',
        protocol: AiApiProtocol.openAiResponses,
        baseUrl: 'https://example.test/v1',
        models: ['gpt-6-astra'],
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('gpt-6.1-sol'), findsNothing);
      expect(find.text('Select model'), findsOneWidget);
    },
  );

  testWidgets(
    'processing speed selection is available only for supported models',
    (tester) async {
      await tester.runAsync(() => scope.provider.initialized);
      final service = await scope.provider.saveService(
        name: 'Speed service',
        protocol: AiApiProtocol.openAiResponses,
        baseUrl: 'https://example.test/v1',
        models: ['gpt-6.1-sol', 'deepseek-flash'],
        serviceTiers: {
          'gpt-6.1-sol': ['priority'],
        },
        apiKey: 'key',
      );
      await scope.provider.selectModel(service, 'gpt-6.1-sol');
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ai-model-selector')));
      await tester.pumpAndSettle();
      final toggle = find.byKey(const ValueKey('ai-processing-speed-toggle'));
      expect(toggle, findsOneWidget);
      expect(find.text('Processing speed'), findsNothing);
      expect(scope.provider.processingSpeeds, [
        AiProcessingSpeed.standard,
        AiProcessingSpeed.fast,
      ]);
      final icon = find.descendant(of: toggle, matching: find.byType(Icon));
      expect(
        tester.widget<Icon>(icon).color,
        theme.themeData.textColorTertiary,
      );
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(
        scope.provider.configuration.processingSpeed,
        AiProcessingSpeed.fast,
      );
      expect(tester.widget<Icon>(icon).color, theme.themeData.basePrimary);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(scope.provider.processingSpeed, AiProcessingSpeed.standard);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      final child = scope.provider.forkForWorkspace();
      addTearDown(child.dispose);
      expect(child.configuration.processingSpeed, AiProcessingSpeed.fast);
      await child.setProcessingSpeed(AiProcessingSpeed.standard);
      expect(scope.provider.processingSpeed, AiProcessingSpeed.fast);
      await tester.tap(find.byKey(const ValueKey('ai-model-selector')));
      await tester.pumpAndSettle();
      await scope.provider.selectModel(service, 'deepseek-flash');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ai-model-selector')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ai-processing-speed-toggle')),
        findsNothing,
      );
      expect(scope.provider.processingSpeed, AiProcessingSpeed.standard);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('GPT-6.2 Sol without catalog tiers shows all Responses speeds', (
    tester,
  ) async {
    await tester.runAsync(() => scope.provider.initialized);
    const model = 'group/gpt-6.2-sol';
    final service = await scope.provider.saveService(
      name: 'Responses service',
      protocol: AiApiProtocol.openAiResponses,
      baseUrl: 'https://example.test/v1',
      models: [model],
      apiKey: 'key',
    );
    await scope.provider.selectModel(service, model);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-model-selector')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('ai-processing-speed-toggle')),
      findsOneWidget,
    );
    expect(scope.provider.processingSpeeds, AiProcessingSpeed.values);
  });

  testWidgets('long model list keeps its height without a speed button', (
    tester,
  ) async {
    await tester.runAsync(() => scope.provider.initialized);
    const model = 'gpt-4o-mini';
    final service = await scope.provider.saveService(
      name: 'Fast service',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: [model, ...List.generate(24, (i) => 'plain-$i')],
      apiKey: 'key',
    );
    await scope.provider.selectModel(service, model);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-model-selector')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai-reasoning-slider')), findsNothing);
    expect(scope.provider.processingSpeeds, contains(AiProcessingSpeed.fast));
    expect(
      find.byKey(const ValueKey('ai-processing-speed-toggle')),
      findsNothing,
    );
    final title = find.byKey(const ValueKey('ai-model-menu-title'));
    final search = find.byKey(const ValueKey('ai-model-search'));
    final list = find.byKey(const ValueKey('ai-model-list-scroll'));
    expect(tester.getRect(search).top - tester.getRect(title).bottom, 8);
    expect(tester.getSize(list).height, 280);
    final menu = find.byKey(const ValueKey('ai-model-menu-surface'));
    expect(tester.getRect(list).bottom, lessThan(tester.getRect(menu).bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'reasoning opens first, fades to models and preserves concrete effort choices',
    (tester) async {
      await tester.runAsync(() => scope.provider.initialized);
      const model = 'auto/gpt-6.2-sol';
      final service = await scope.provider.saveService(
        name: 'Reasoning service',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: [model, 'plain'],
        apiKey: 'key',
      );
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      final trigger = find.byKey(const ValueKey('ai-model-selector'));
      await tester.tap(trigger);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ai-model-list-panel')), findsNothing);
      expect(find.byKey(const ValueKey('ai-reasoning-panel')), findsOneWidget);
      final header = find.byKey(const ValueKey('ai-reasoning-models'));
      final icon = find.descendant(
        of: header,
        matching: find.byKey(const ValueKey('ai-model-brand-openai')),
      );
      final label = find.descendant(of: header, matching: find.text(model));
      expect(tester.getRect(icon).right, lessThan(tester.getRect(label).left));
      final slider = find.byType(Slider);
      expect(
        tester
            .widget<AppCapsuleSlider>(
              find.byKey(const ValueKey('ai-reasoning-slider')),
            )
            .divisions,
        5,
      );
      expect(find.text('Default'), findsNothing);
      expect(find.byKey(const ValueKey('ai-reasoning-reset')), findsNothing);
      final rect = tester.getRect(slider);
      await tester.tapAt(Offset(rect.right - 2, rect.center.dy));
      await tester.pumpAndSettle();
      expect(scope.provider.reasoningEffort, AiReasoningEffort.ultra);
      expect(find.text('$model · Ultra'), findsOneWidget);

      final beforeHeight = tester
          .getSize(find.byKey(const ValueKey('ai-model-menu-surface')))
          .height;
      await tester.tap(find.byKey(const ValueKey('ai-reasoning-models')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 75));
      final intermediateHeight = tester
          .getSize(find.byKey(const ValueKey('ai-model-menu-surface')))
          .height;
      final listFade = tester.widget<FadeTransition>(
        find
            .ancestor(
              of: find.byKey(const ValueKey('ai-model-list-panel')),
              matching: find.byType(FadeTransition),
            )
            .first,
      );
      expect(listFade.opacity.value, greaterThan(0));
      expect(listFade.opacity.value, lessThan(1));
      await tester.pumpAndSettle();
      final finalHeight = tester
          .getSize(find.byKey(const ValueKey('ai-model-menu-surface')))
          .height;
      expect(intermediateHeight, isNot(closeTo(beforeHeight, .01)));
      expect(intermediateHeight, isNot(closeTo(finalHeight, .01)));
      expect(
        intermediateHeight,
        inInclusiveRange(
          beforeHeight < finalHeight ? beforeHeight : finalHeight,
          beforeHeight > finalHeight ? beforeHeight : finalHeight,
        ),
      );
      await tester.tap(find.byKey(ValueKey('ai-model-$service-plain')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ai-reasoning-panel')), findsNothing);
      expect(scope.provider.reasoningEffort, isNull);
      await tester.tap(trigger);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('ai-model-$service-$model')));
      await tester.pumpAndSettle();
      expect(scope.provider.reasoningEffort, AiReasoningEffort.ultra);
      expect(find.byKey(const ValueKey('ai-reasoning-reset')), findsNothing);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.tap(trigger);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ai-reasoning-panel')), findsOneWidget);
      expect(tester.widget<Slider>(slider).value, 1);
      expect(scope.provider.selectedModel, model);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'turn details retain the model and effort used for that request',
    (tester) async {
      await tester.runAsync(() => scope.provider.initialized);
      await scope.provider.saveService(
        name: 'Reasoning service',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['deepseek-flash', 'plain'],
        serviceTiers: {
          'deepseek-flash': ['fast'],
        },
        apiKey: 'key',
      );
      await scope.provider.setReasoningEffort(AiReasoningEffort.none);
      await scope.provider.setProcessingSpeed(AiProcessingSpeed.fast);
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.runAsync(() => scope.provider.sendMessage('Hello'));
      await pumpAssistantUntilIdle(tester);
      final reply = scope.provider.messages.last;
      final encoded = ConversationCodec.message(reply);
      expect(
        ConversationCodec.read(encoded).processingSpeed,
        AiProcessingSpeed.fast,
      );
      expect(
        ConversationCodec.read({...encoded}..remove('processingSpeed'))
            .processingSpeed,
        isNull,
      );
      await scope.provider.setProcessingSpeed(AiProcessingSpeed.standard);
      await scope.provider.setReasoningEffort(AiReasoningEffort.low);
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('ai-response-effort-${reply.id}')),
        findsNothing,
      );
      await tester.tap(find.byKey(ValueKey('ai-response-details-${reply.id}')));
      await tester.pumpAndSettle();
      expect(find.text('Model: deepseek-flash'), findsOneWidget);
      expect(find.text('Reasoning effort: Off'), findsOneWidget);
      expect(find.text('Reasoning effort: Low'), findsNothing);
      final modelRect = tester.getRect(find.text('Model: deepseek-flash'));
      final effortRect = tester.getRect(find.text('Reasoning effort: Off'));
      final speedRect = tester.getRect(find.text('Processing speed: Fast'));
      expect(speedRect.left, modelRect.left);
      expect(speedRect.top, greaterThan(effortRect.bottom));
      expect(effortRect.left, modelRect.left);
      expect(effortRect.top, greaterThan(modelRect.bottom));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('processing speed popup fits narrow windows and larger text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.runAsync(() => scope.provider.initialized);
    await scope.provider.saveService(
      name: 'Speed',
      protocol: AiApiProtocol.openAiResponses,
      baseUrl: 'https://example.test/v1',
      models: ['gpt-6.1-sol'],
      apiKey: 'key',
    );
    for (final type in ThemeType.values) {
      theme.setTheme(type);
      for (final locale in ['en', 'zh']) {
        await tester.pumpWidget(app(scale: 1.6, locale: locale));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('ai-model-selector')));
        await tester.pumpAndSettle();
        final toggle = find.byKey(const ValueKey('ai-processing-speed-toggle'));
        final icons = find.descendant(of: toggle, matching: find.byType(Icon));
        expect(icons, findsOneWidget);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(scope.provider.processingSpeed, AiProcessingSpeed.fast);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(scope.provider.processingSpeed, AiProcessingSpeed.ultrafast);
        expect(icons, findsNWidgets(2));
        final heading = tester.getRect(
          find.text(locale == 'en' ? 'Reasoning effort' : '思考强度'),
        );
        expect(tester.getCenter(toggle).dx, greaterThan(heading.right));
        expect(tester.getCenter(toggle).dy, closeTo(heading.center.dy, 1));
        expect(tester.takeException(), isNull);
        await capture(tester, 'speed-${type.name}-$locale');
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(scope.provider.processingSpeed, AiProcessingSpeed.standard);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('reasoning popup fits narrow windows in both languages', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.runAsync(() => scope.provider.initialized);
    await scope.provider.saveService(
      name: 'DeepSeek',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['deepseek-flash'],
      apiKey: 'key',
    );
    for (final type in ThemeType.values) {
      theme.setTheme(type);
      for (final locale in ['en', 'zh']) {
        await tester.pumpWidget(app(scale: 1.6, locale: locale));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('ai-model-selector')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('ai-reasoning-panel')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<AppCapsuleSlider>(
                find.byKey(const ValueKey('ai-reasoning-slider')),
              )
              .divisions,
          3,
        );
        expect(tester.takeException(), isNull);
        await capture(tester, 'reasoning-${type.name}-$locale');
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets(
    'empty model menu shows its empty state without a duplicate service shortcut',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ai-model-selector')));
      await tester.pump();
      double menuOpacity() => tester
          .widget<FadeTransition>(
            find.byKey(const ValueKey('ai-model-menu-fade')),
          )
          .opacity
          .value;
      expect(menuOpacity(), 0);
      await tester.pump(const Duration(milliseconds: 75));
      expect(menuOpacity(), closeTo(.5, .01));
      await tester.pump(const Duration(milliseconds: 75));
      expect(menuOpacity(), 1);
      await tester.pumpAndSettle();
      final menuRect = tester.getRect(
        find.byKey(const ValueKey('ai-model-menu-surface')),
      );
      expect(menuRect.width, lessThanOrEqualTo(280));
      final scrollbar = find.byKey(const ValueKey('ai-model-list-scrollbar'));
      final content = find.descendant(
        of: scrollbar,
        matching: find.byWidgetPredicate(
          (w) =>
              w is Padding &&
              w.padding ==
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        ),
      );
      expect(tester.widget<Scrollbar>(scrollbar).thumbVisibility, isNull);
      expect(
        tester.getRect(scrollbar).right - tester.getRect(content).right,
        closeTo(0, .1),
      );
      expect(menuRect.right - tester.getRect(scrollbar).right, closeTo(0, .1));
      final selectorRect = tester.getRect(
        find.byKey(const ValueKey('ai-model-selector')),
      );
      final titleRect = tester.getRect(
        find.byKey(const ValueKey('ai-model-menu-title')),
      );
      expect(menuRect.right, closeTo(selectorRect.right - 16, 1));
      expect(menuRect.right, lessThanOrEqualTo(784));
      expect(titleRect.top - menuRect.top, 10);
      expect(
        tester.getRect(find.byKey(const ValueKey('ai-model-search'))).top -
            titleRect.bottom,
        8,
      );
      expect(menuRect.height, lessThan(280));
      expect(
        find.text('No model services yet. Add a service to get started.'),
        findsOneWidget,
      );
      expect(navigation.currentPage, AppPage.home);
      expect(find.text('Add model service'), findsNothing);
      await capture(tester, 'model-selector-empty-compact');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'turn rail updates active dot to newly sent turn when following latest',
    (tester) async {
      await tester.runAsync(() => scope.provider.initialized);
      final assistant = scope.provider;
      await assistant.saveService(
        name: 'Test',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['test'],
        apiKey: 'key',
      );
      final now = DateTime(2026, 12, 17, 23, 40);
      final messages = <Map<String, Object?>>[];
      for (var i = 0; i < 10; i++) {
        final userId = 'u-$i';
        messages.add(
          ConversationCodec.message(
            AiMessage(
              id: userId,
              role: 'user',
              content: 'Question $i',
              createdAt: now.add(Duration(minutes: i * 2)),
            ),
          ),
        );
        messages.add(
          ConversationCodec.message(
            AiMessage(
              id: 'a-$i',
              role: 'assistant',
              content: List.filled(4, 'Detailed answer for turn $i').join('\n'),
              flowInputId: userId,
              createdAt: now.add(Duration(minutes: i * 2 + 1)),
              finishedAt: now.add(Duration(minutes: i * 2 + 1)),
              status: AiResponseStatus.completed,
            ),
          ),
        );
      }
      assistant.restoreWorkspaceConversation({
        'messages': messages,
        'history': <Map<String, Object?>>[],
      });
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();

      final theme = MaterialPalette.create(ThemeType.light);
      Color? dotColor(String jumpId) {
        final decoration =
            tester
                    .widget<AnimatedContainer>(
                      find.descendant(
                        of: find.byKey(ValueKey('outline-anchor-$jumpId')),
                        matching: find.byType(AnimatedContainer),
                      ),
                    )
                    .decoration!
                as BoxDecoration;
        return decoration.color;
      }

      // Scroll slightly up so an earlier turn becomes visible/active first,
      // then scroll back down to turn 9 before sending turn 10.
      final scroll = find.byKey(const ValueKey('ai-message-scroll'));
      await tester.drag(scroll, const Offset(0, 400));
      await tester.pumpAndSettle();
      await tester.drag(scroll, const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(dotColor('u-9'), theme.basePrimary);

      await tester.enterText(
        find.byKey(const ValueKey('ai-message-input')),
        '你好',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('ai-send-button')));
      await pumpAssistantUntilIdle(tester);
      await tester.pumpAndSettle();

      final newTurnId = assistant.chatMessages
          .lastWhere((m) => m.role == 'user')
          .id;
      expect(newTurnId, isNot('u-9'));
      final scrollPosition = tester
          .widget<SingleChildScrollView>(scroll)
          .controller!
          .position;
      expect(scrollPosition.extentAfter, lessThanOrEqualTo(1));
      expect(dotColor(newTurnId), theme.basePrimary);
      expect(dotColor('u-9'), isNot(theme.basePrimary));
      expect(tester.takeException(), isNull);
    },
  );
}
