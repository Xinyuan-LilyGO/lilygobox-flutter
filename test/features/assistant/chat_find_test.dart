import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/app/navigation/provider.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/delegates.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/material_palette.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/core/widgets/app_scroll_behavior.dart';
import 'package:lilygobox/core/widgets/interaction_decoration.dart';
import 'package:lilygobox/core/widgets/menu_item_surface.dart';
import 'package:lilygobox/features/assistant/data/conversation_codec.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/presentation/pages/page.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/chat_find.dart';
import 'package:lilygobox/generated/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'assistant_test_scope.dart';

void main() {
  group('chat find indexer', () {
    test('strips markdown links/formatting and ignores process events', () {
      final messages = [
        const AiMessage(
          id: 'u1',
          role: 'user',
          content: 'Searchable user token Alpha',
        ),
        AiMessage(
          id: 'a1',
          role: 'assistant',
          content:
              'Here is **BoldAlpha** and [VisibleLink](https://hidden-alpha.example.com).\n\n'
              '```dart\nfinal alphaCode = 1;\n```',
          status: AiResponseStatus.completed,
          processEvents: const [
            AiProcessEvent(
              type: AiProcessEventType.reasoning,
              elapsed: Duration.zero,
              text: 'Alpha inside hidden process thought',
            ),
          ],
        ),
      ];

      final compiled = compileChatFindPattern(
        'alpha',
        const ChatFindOptions(),
      );
      expect(compiled.error, isNull);
      final matches = scanChatMessagesForMatches(messages, compiled.pattern!);
      // Should find:
      // 1) u1: Alpha
      // 2) a1: BoldAlpha
      // 3) a1 code block: alphaCode
      // Should NOT match hidden-alpha.example.com or processEvents thought.
      expect(matches.length, 3);
      expect(matches.map((m) => m.messageId).toList(), ['u1', 'a1', 'a1']);

      final hiddenCheck = compileChatFindPattern(
        'hidden-alpha',
        const ChatFindOptions(),
      );
      expect(scanChatMessagesForMatches(messages, hiddenCheck.pattern!), isEmpty);
    });

    test('supports matchCase, wholeWord, regex, and reports invalid regex', () {
      final messages = [
        const AiMessage(
          id: 'm1',
          role: 'assistant',
          content: 'alpha Alpha alpha_1 beta42',
        ),
      ];

      final cased = compileChatFindPattern(
        'Alpha',
        const ChatFindOptions(matchCase: true),
      );
      expect(scanChatMessagesForMatches(messages, cased.pattern!).length, 1);

      final wholeWord = compileChatFindPattern(
        'alpha',
        const ChatFindOptions(wholeWord: true),
      );
      expect(
        scanChatMessagesForMatches(messages, wholeWord.pattern!).length,
        2,
      );

      final regex = compileChatFindPattern(
        r'beta\d+',
        const ChatFindOptions(useRegex: true),
      );
      expect(scanChatMessagesForMatches(messages, regex.pattern!).length, 1);

      final invalid = compileChatFindPattern(
        '[unclosed',
        const ChatFindOptions(useRegex: true),
      );
      expect(invalid.pattern, isNull);
      expect(invalid.error, isNotNull);

      final emptyMatchRegex = compileChatFindPattern(
        r'^',
        const ChatFindOptions(useRegex: true),
      );
      expect(
        scanChatMessagesForMatches(messages, emptyMatchRegex.pattern!),
        isEmpty,
      );
    });

    test('merges per-glyph boxes on the same line and keeps wrapped lines separate', () {
      const boxes = [
        // CJK chars "刚" and "才" shaped as two adjacent TextBoxes on line 1
        TextBox.fromLTRBD(100, 10, 114, 28, TextDirection.ltr),
        TextBox.fromLTRBD(114, 10, 128, 28, TextDirection.ltr),
        // Wrapped continuation on line 2
        TextBox.fromLTRBD(0, 31, 24, 49, TextDirection.ltr),
      ];
      final merged = mergeChatFindLineRects(boxes);
      expect(merged.length, 2);
      expect(merged[0], const Rect.fromLTRB(100, 10, 128, 28));
      expect(merged[1], const Rect.fromLTRB(0, 31, 24, 49));
    });
  });

  group('AssistantPage Ctrl+F find bar', () {
    late ThemeProvider theme;
    late LanguageProvider language;
    late AppShellProvider shell;
    late SplitViewProvider splitView;
    late AppNavigationProvider navigation;
    late AssistantTestScope scope;

    setUp(() async {
      theme = ThemeProvider();
      language = LanguageProvider();
      shell = AppShellProvider();
      splitView = SplitViewProvider();
      navigation = AppNavigationProvider();
      scope = await createAssistantTestScope(
        theme: theme,
        language: language,
        shell: shell,
        splitView: splitView,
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

    Widget buildApp({
      String locale = 'en',
      double scale = 1.0,
      bool disableAnimations = true,
      bool tickerEnabled = true,
    }) => MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: theme),
        ChangeNotifierProvider.value(value: language),
        ChangeNotifierProvider.value(value: scope.provider),
        ChangeNotifierProvider.value(value: navigation),
      ],
      child: MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        locale: Locale(locale),
        localizationsDelegates: appLocalizationDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: theme.themeData.materialColors,
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: disableAnimations,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: TickerMode(enabled: tickerEnabled, child: const AssistantPage()),
        ),
      ),
    );

    Future<void> triggerCtrlF(WidgetTester tester) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
    }

    testWidgets(
      'Ctrl+F opens compact top-right find bar, counts matches, toggles options, steps, and Esc closes',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1100, 760));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        scope.provider.restoreWorkspaceConversation({
          'history': [],
          'messages': [
            ConversationCodec.message(
              const AiMessage(
                id: 'u1',
                role: 'user',
                content: 'Check targetAlpha and target_beta',
              ),
            ),
            ConversationCodec.message(
              const AiMessage(
                id: 'a1',
                role: 'assistant',
                content:
                    'First TARGETALPHA here.\n\n'
                    '```dart\nfinal targetAlpha = "in code";\n```',
                status: AiResponseStatus.completed,
              ),
            ),
          ],
        });

        await tester.pumpWidget(buildApp(locale: 'en'));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('ai-find-bar')), findsNothing);

        await triggerCtrlF(tester);

        final findBar = find.byKey(const ValueKey('ai-find-bar'));
        expect(findBar, findsOneWidget);
        final barRect = tester.getRect(findBar);
        // Positioned at top-right, compact (not spanning full 1100px width)
        expect(barRect.width, lessThanOrEqualTo(450));
        expect(barRect.top, lessThan(40));
        expect(barRect.right, greaterThan(950));
        expect(barRect.right, lessThan(1090));

        await tester.enterText(
          find.byKey(const ValueKey('ai-find-input')),
          'targetAlpha',
        );
        await tester.pumpAndSettle();

        expect(find.text('1 of 3'), findsOneWidget);

        // Step next / previous with buttons
        await tester.tap(find.byKey(const ValueKey('ai-find-next')));
        await tester.pumpAndSettle();
        expect(find.text('2 of 3'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('ai-find-next')));
        await tester.pumpAndSettle();
        expect(find.text('3 of 3'), findsOneWidget);

        // Wraps back to 1 on Enter
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(find.text('1 of 3'), findsOneWidget);

        // Toggle Match Case (Aa) -> matches exact 'targetAlpha' (2 matches)
        await tester.tap(find.byKey(const ValueKey('ai-find-match-case')));
        await tester.pumpAndSettle();
        expect(find.text('1 of 2'), findsOneWidget);

        // Selected option toggle uses plain neutral MenuItemSurface (no purple border)
        final matchCaseSurface = tester.widget<MenuItemSurface>(
          find.byKey(const ValueKey('ai-find-match-case')),
        );
        expect(matchCaseSurface.border, isNull);
        expect(
          matchCaseSurface.selectedColor,
          theme.themeData.interactionHoverColor(
            theme.themeData.settingsSearchBackgroundColor,
          ),
        );
        expect(
          matchCaseSurface.foregroundColor,
          theme.themeData.textColorPrimary,
        );

        // Focused search pill shows basePrimary border; unfocused removes border smoothly
        final findPill = find
            .ancestor(
              of: find.byKey(const ValueKey('ai-find-input')),
              matching: find.byType(InteractionDecoration),
            )
            .first;
        expect(
          tester.widget<InteractionDecoration>(findPill).decoration.border!.top.color,
          theme.themeData.basePrimary,
        );
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        expect(
          tester.widget<InteractionDecoration>(findPill).decoration.border!.top.color.a,
          0,
        );
        await tester.tap(find.byKey(const ValueKey('ai-find-input')));
        await tester.pumpAndSettle();

        // Code block header label 'dart' should NOT match body search
        await tester.enterText(
          find.byKey(const ValueKey('ai-find-input')),
          'dart',
        );
        await tester.pumpAndSettle();
        expect(find.text('No results'), findsOneWidget);

        // Regex error shows invalid regex feedback
        await tester.tap(find.byKey(const ValueKey('ai-find-regex')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('ai-find-input')),
          '[bad',
        );
        await tester.pumpAndSettle();
        expect(find.text('Invalid regex'), findsOneWidget);

        // Esc closes the find bar
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('ai-find-bar')), findsNothing);
      },
    );

    testWidgets(
      'navigates to offscreen message in ChatHistoryWindow and horizontally inside unwrapped code block',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(900, 650));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final longPaddingLine = 'const x = ${'0123456789' * 25}; // tailBeaconHere';
        final msgs = <Map<String, dynamic>>[
          ConversationCodec.message(
            const AiMessage(
              id: 'early-msg',
              role: 'assistant',
              content: 'Early beacon message needleTop.',
              status: AiResponseStatus.completed,
            ),
          ),
          for (var i = 0; i < 45; i++)
            ConversationCodec.message(
              AiMessage(
                id: 'filler-$i',
                role: i.isEven ? 'user' : 'assistant',
                content: 'Filler conversation turn number $i without target.',
                status: i.isOdd ? AiResponseStatus.completed : null,
              ),
            ),
          ConversationCodec.message(
            AiMessage(
              id: 'latest-code',
              role: 'assistant',
              content: '```dart\n$longPaddingLine\n```',
              status: AiResponseStatus.completed,
            ),
          ),
        ];

        scope.provider.restoreWorkspaceConversation({
          'history': [],
          'messages': msgs,
        });

        await tester.pumpWidget(buildApp(locale: 'zh'));
        await tester.pumpAndSettle();

        // Initially early-msg is unmounted because window starts near latest messages.
        expect(find.textContaining('needleTop'), findsNothing);

        await triggerCtrlF(tester);
        await tester.enterText(
          find.byKey(const ValueKey('ai-find-input')),
          'needleTop',
        );
        await tester.pumpAndSettle();

        // Chinese localized counter & jumped cleanly into view so early-msg mounted!
        expect(find.text('第 1 项，共 1 项'), findsOneWidget);
        expect(find.text('Early beacon message needleTop.'), findsOneWidget);
        expect(
          find.byType(ChatFindHighlightOverlay),
          findsOneWidget,
        );

        // Now test horizontal scroll inside unwrapped wide code block at bottom
        await tester.enterText(
          find.byKey(const ValueKey('ai-find-input')),
          'tailBeaconHere',
        );
        await tester.pumpAndSettle();
        expect(find.text('第 1 项，共 1 项'), findsOneWidget);

        final horizontalScroll = tester.widget<SingleChildScrollView>(
          find.byKey(const ValueKey('ai-code-horizontal-scroll')),
        );
        expect(horizontalScroll.controller!.offset, greaterThan(0));
      },
    );

    testWidgets(
      'renders cleanly in narrow viewport, dark theme, and 1.5x text scale without overflow',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(380, 680));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        theme.setTheme(ThemeType.dark);

        scope.provider.restoreWorkspaceConversation({
          'history': [],
          'messages': [
            ConversationCodec.message(
              const AiMessage(
                id: 'm1',
                role: 'assistant',
                content: 'Narrow screen search check targetWord.',
                status: AiResponseStatus.completed,
              ),
            ),
          ],
        });

        await tester.pumpWidget(buildApp(locale: 'zh', scale: 1.5));
        await tester.pumpAndSettle();

        await triggerCtrlF(tester);
        await tester.enterText(
          find.byKey(const ValueKey('ai-find-input')),
          'targetWord',
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('ai-find-bar')), findsOneWidget);
        expect(find.text('第 1 项，共 1 项'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'navigates within segmented long markdown messages and supports ab/regex/F3/Shift+Enter',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(960, 680));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final longParagraphs = [
          'Top segment beaconZero here.\n',
          for (var i = 0; i < 40; i++)
            'Paragraph $i: lorem ipsum dolor sit amet, consectetur adipiscing elit for segment padding.\n',
          'Bottom segment beaconZero here.\n',
        ].join('\n');

        scope.provider.restoreWorkspaceConversation({
          'history': [],
          'messages': [
            ConversationCodec.message(
              AiMessage(
                id: 'long-md',
                role: 'assistant',
                content: '$longParagraphs\nword word_extended match42 match99',
                status: AiResponseStatus.completed,
              ),
            ),
          ],
        });

        await tester.pumpWidget(buildApp(locale: 'en'));
        await tester.pumpAndSettle();

        await triggerCtrlF(tester);

        // Toggle whole word ('ab') and search 'word' -> matches only standalone 'word' (1 of 1)
        await tester.tap(find.byKey(const ValueKey('ai-find-whole-word')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('ai-find-input')),
          'word',
        );
        await tester.pumpAndSettle();
        expect(find.text('1 of 1'), findsOneWidget);

        // Turn off whole word, turn on regex (.*), search match\d+ -> 2 matches
        await tester.tap(find.byKey(const ValueKey('ai-find-whole-word')));
        await tester.tap(find.byKey(const ValueKey('ai-find-regex')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('ai-find-input')),
          r'match\d+',
        );
        await tester.pumpAndSettle();
        expect(find.text('1 of 2'), findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.f3);
        await tester.pumpAndSettle();
        expect(find.text('2 of 2'), findsOneWidget);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();
        expect(find.text('1 of 2'), findsOneWidget);

        // Turn off regex and jump across segmented long Markdown from top to bottom
        await tester.tap(find.byKey(const ValueKey('ai-find-regex')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('ai-find-input')),
          'beaconZero',
        );
        await tester.pumpAndSettle();
        expect(find.text('1 of 2'), findsOneWidget);
        expect(find.text('Top segment beaconZero here.'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('ai-find-next')));
        await tester.pumpAndSettle();
        expect(find.text('2 of 2'), findsOneWidget);
        expect(find.text('Bottom segment beaconZero here.'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(ChatFindHighlightOverlay),
            matching: find.byType(CustomPaint),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'animates fade in on Ctrl+F and fade out on Esc when animations enabled',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(960, 680));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        scope.provider.restoreWorkspaceConversation({
          'history': [],
          'messages': [
            ConversationCodec.message(
              const AiMessage(
                id: 'm1',
                role: 'assistant',
                content: 'Fade animation check.',
                status: AiResponseStatus.completed,
              ),
            ),
          ],
        });

        await tester.pumpWidget(buildApp(disableAnimations: false));
        await tester.pumpAndSettle();

        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyF);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyF);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));

        final fadeInFinder = find.ancestor(
          of: find.byKey(const ValueKey('ai-find-bar')),
          matching: find.byType(FadeTransition),
        );
        expect(fadeInFinder, findsWidgets);
        final midOpacity = tester
            .widget<FadeTransition>(fadeInFinder.first)
            .opacity
            .value;
        expect(midOpacity, greaterThan(0));
        expect(midOpacity, lessThan(1));

        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('ai-find-bar')), findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        // Still fading out smoothly mid-transition
        expect(find.byKey(const ValueKey('ai-find-bar')), findsOneWidget);

        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('ai-find-bar')), findsNothing);
      },
    );

    testWidgets(
      'auto-closes find bar immediately on page leave for smooth transition and keeps previous query for Ctrl+F',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(960, 680));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        scope.provider.restoreWorkspaceConversation({
          'history': [],
          'messages': [
            ConversationCodec.message(
              const AiMessage(
                id: 'm1',
                role: 'assistant',
                content: 'Auto close find bar tokenCheck.',
                status: AiResponseStatus.completed,
              ),
            ),
          ],
        });

        await tester.pumpWidget(
          buildApp(disableAnimations: false, tickerEnabled: true),
        );
        await tester.pumpAndSettle();

        await triggerCtrlF(tester);
        await tester.enterText(
          find.byKey(const ValueKey('ai-find-input')),
          'tokenCheck',
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('ai-find-bar')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(ChatFindHighlightOverlay),
            matching: find.byType(CustomPaint),
          ),
          findsOneWidget,
        );

        // Simulates leaving AssistantPage via RetainedPageStack / WindowPageStack
        await tester.pumpWidget(
          buildApp(disableAnimations: false, tickerEnabled: false),
        );
        await tester.pump();
        expect(find.byKey(const ValueKey('ai-find-bar')), findsNothing);
        expect(
          find.descendant(
            of: find.byType(ChatFindHighlightOverlay),
            matching: find.byType(CustomPaint),
          ),
          findsNothing,
        );
        expect(tester.takeException(), isNull);

        // Returning keeps find bar closed (smooth transition), and Ctrl+F restores query with fade-in
        await tester.pumpWidget(
          buildApp(disableAnimations: false, tickerEnabled: true),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('ai-find-bar')), findsNothing);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyF);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyF);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        final reopenFade = tester
            .widget<FadeTransition>(
              find
                  .ancestor(
                    of: find.byKey(const ValueKey('ai-find-bar')),
                    matching: find.byType(FadeTransition),
                  )
                  .first,
            )
            .opacity
            .value;
        expect(reopenFade, greaterThan(0));
        expect(reopenFade, lessThan(1));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('ai-find-bar')), findsOneWidget);
        expect(find.text('1 of 1'), findsOneWidget);
      },
    );

    testWidgets(
      'scrolls main chat viewport directly to each match inside tall messages with tables and inline code',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(900, 620));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final rows = [
          for (var i = 0; i < 18; i++) '| Row $i | Col A | Col B |',
        ].join('\n');
        final fillers = [
          for (var i = 0; i < 30; i++)
            'Filler line $i with `inlineToken` and extra context padding.',
        ].join('\n\n');

        scope.provider.restoreWorkspaceConversation({
          'history': [],
          'messages': [
            for (var i = 0; i < 4; i++)
              ConversationCodec.message(
                AiMessage(
                  id: 'lead-$i',
                  role: i.isEven ? 'user' : 'assistant',
                  content: 'Leading message $i without keyword.',
                  status: i.isOdd ? AiResponseStatus.completed : null,
                ),
              ),
            ConversationCodec.message(
              AiMessage(
                id: 'tall-table-msg',
                role: 'assistant',
                content:
                    'Top needleSpan match.\n\n'
                    '| Name | A | B |\n| --- | --- | --- |\n$rows\n\n'
                    '$fillers\n\n'
                    'Bottom needleSpan match.',
                status: AiResponseStatus.completed,
              ),
            ),
          ],
        });

        await tester.pumpWidget(buildApp(locale: 'zh'));
        await tester.pumpAndSettle();

        final mainScroll = tester.widget<SingleChildScrollView>(
          find.byKey(const ValueKey('ai-message-scroll')),
        );
        final scrollController = mainScroll.controller!;
        final viewportRect = tester.getRect(
          find.byKey(const ValueKey('ai-message-scroll')),
        );

        await triggerCtrlF(tester);
        await tester.enterText(
          find.byKey(const ValueKey('ai-find-input')),
          'needleSpan',
        );
        await tester.pumpAndSettle();
        expect(find.text('第 1 项，共 2 项'), findsOneWidget);

        final firstMatchRect = tester.getRect(
          find.text('Top needleSpan match.'),
        );
        expect(firstMatchRect.top, greaterThanOrEqualTo(viewportRect.top + 48));
        expect(
          firstMatchRect.bottom,
          lessThanOrEqualTo(viewportRect.bottom - 16),
        );
        final firstOffset = scrollController.offset;

        // Step to the second match well below the tall table + filler paragraphs
        await tester.tap(find.byKey(const ValueKey('ai-find-next')));
        await tester.pumpAndSettle();
        expect(find.text('第 2 项，共 2 项'), findsOneWidget);
        expect(scrollController.offset, greaterThan(firstOffset + 200));

        final secondMatchRect = tester.getRect(
          find.text('Bottom needleSpan match.'),
        );
        expect(
          secondMatchRect.top,
          greaterThanOrEqualTo(viewportRect.top + 48),
        );
        expect(
          secondMatchRect.bottom,
          lessThanOrEqualTo(viewportRect.bottom - 16),
        );

        // Step back up to first match
        await tester.tap(find.byKey(const ValueKey('ai-find-previous')));
        await tester.pumpAndSettle();
        expect(find.text('第 1 项，共 2 项'), findsOneWidget);
        final returnedRect = tester.getRect(
          find.text('Top needleSpan match.'),
        );
        expect(returnedRect.top, greaterThanOrEqualTo(viewportRect.top + 48));
        expect(
          returnedRect.bottom,
          lessThanOrEqualTo(viewportRect.bottom - 16),
        );
      },
    );

    testWidgets(
      'lands accurately on the very first click when jumping across 50 messages into unmounted segmented content',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(960, 620));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final longSegmentedBody = [
          '1. [x] Done task item.\n',
          'Start anchor earlySegmentedHit in unmounted message.\n',
          for (var i = 0; i < 24; i++)
            'Section $i paragraph with `inlineCode` and long explanation lines for segmentation.\n',
          '| A | B |\n| --- | --- |\n| 1 | 2 |\n',
          for (var i = 24; i < 42; i++)
            'Tail section $i paragraph lines for lazy content window.\n',
          'Deep tail lateSegmentedHit inside segment tail.',
        ].join('\n');

        scope.provider.restoreWorkspaceConversation({
          'history': [],
          'messages': [
            ConversationCodec.message(
              AiMessage(
                id: 'early-segmented',
                role: 'assistant',
                content: longSegmentedBody,
                status: AiResponseStatus.completed,
              ),
            ),
            for (var i = 0; i < 48; i++)
              ConversationCodec.message(
                AiMessage(
                  id: 'filler-$i',
                  role: i.isEven ? 'user' : 'assistant',
                  content: 'Filler turn $i without search target.',
                  status: i.isOdd ? AiResponseStatus.completed : null,
                ),
              ),
            ConversationCodec.message(
              const AiMessage(
                id: 'latest-hit',
                role: 'assistant',
                content: 'Latest SegmentedHit at bottom.',
                status: AiResponseStatus.completed,
              ),
            ),
          ],
        });

        await tester.pumpWidget(buildApp(locale: 'zh'));
        await tester.pumpAndSettle();

        final viewportRect = tester.getRect(
          find.byKey(const ValueKey('ai-message-scroll')),
        );

        await triggerCtrlF(tester);
        await tester.enterText(
          find.byKey(const ValueKey('ai-find-input')),
          'SegmentedHit',
        );
        await tester.pumpAndSettle();
        expect(find.text('第 1 项，共 3 项'), findsOneWidget);
        final hit1 = tester.getRect(
          find.text('Start anchor earlySegmentedHit in unmounted message.'),
        );
        expect(hit1.top, greaterThanOrEqualTo(viewportRect.top + 48));
        expect(hit1.bottom, lessThanOrEqualTo(viewportRect.bottom - 16));

        // First click -> directly brings unmounted tail segment match into view
        await tester.tap(find.byKey(const ValueKey('ai-find-next')));
        await tester.pumpAndSettle();
        expect(find.text('第 2 项，共 3 项'), findsOneWidget);
        final hit2 = tester.getRect(
          find.text('Deep tail lateSegmentedHit inside segment tail.'),
        );
        expect(hit2.top, greaterThanOrEqualTo(viewportRect.top + 48));
        expect(hit2.bottom, lessThanOrEqualTo(viewportRect.bottom - 16));

        // First click -> directly brings latest message at end of 50-message history into view
        await tester.tap(find.byKey(const ValueKey('ai-find-next')));
        await tester.pumpAndSettle();
        expect(find.text('第 3 项，共 3 项'), findsOneWidget);
        final hit3 = tester.getRect(
          find.text('Latest SegmentedHit at bottom.'),
        );
        expect(hit3.top, greaterThanOrEqualTo(viewportRect.top + 48));
        expect(hit3.bottom, lessThanOrEqualTo(viewportRect.bottom - 16));
      },
    );

    testWidgets(
      'keeps target visible after cascading post-jump preloads in long code-block heavy messages',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(960, 620));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final codeHeavyBody = [
          for (var i = 0; i < 40; i++) ...[
            '### $i. 重试间隔检查\n',
            '文件：\n',
            '```plaintext\ncodex-rs/codex-client/src/provider_$i/very/long/path/to/trigger/horizontal/scroll/measurement/file.rs\n```\n',
            '第 ${100 + i} 行：\n',
            '```rust\nfn retry_delay_$i() -> Duration { Duration::from_millis(${200 + i}) }\n```\n',
            if (i == 4 || i == 18 || i == 28 || i == 37)
              '说明：刚才确认的第 $i 段关键定位词应当稳定留在视口内。\n'
            else
              '说明在该请求构建层没有单独指定请求超时，而是沿用默认退避策略。\n',
          ],
        ].join('\n');

        scope.provider.restoreWorkspaceConversation({
          'history': [],
          'messages': [
            for (var i = 0; i < 15; i++)
              ConversationCodec.message(
                AiMessage(
                  id: 'pre-$i',
                  role: i.isEven ? 'user' : 'assistant',
                  content: i == 3
                      ? '刚才在早期对话里提到的前置问题。\n\n| 能力 | 方案 A | 方案 B |\n| --- | --- | --- |\n| 校验 | 是 | 否 |\n'
                      : '前置轮次 $i 普通说明。\n\n```dart\nfinal pre$i = "long_${'x' * 90}";\n```',
                  status: i.isOdd ? AiResponseStatus.completed : null,
                ),
              ),
            ConversationCodec.message(
              AiMessage(
                id: 'code-heavy-msg',
                role: 'assistant',
                content: codeHeavyBody,
                status: AiResponseStatus.completed,
              ),
            ),
            for (var i = 0; i < 25; i++)
              ConversationCodec.message(
                AiMessage(
                  id: 'post-$i',
                  role: i.isEven ? 'user' : 'assistant',
                  content: i == 20
                      ? '刚才在后续轮次里补充确认的末尾结论。'
                      : '后续轮次 $i 普通内容。',
                  status: i.isOdd ? AiResponseStatus.completed : null,
                ),
              ),
          ],
        });

        await tester.pumpWidget(buildApp(locale: 'zh'));
        await tester.pumpAndSettle();

        final viewportRect = tester.getRect(
          find.byKey(const ValueKey('ai-message-scroll')),
        );
        final expectedTexts = [
          '刚才在早期对话里提到的前置问题。',
          '说明：刚才确认的第 4 段关键定位词应当稳定留在视口内。',
          '说明：刚才确认的第 18 段关键定位词应当稳定留在视口内。',
          '说明：刚才确认的第 28 段关键定位词应当稳定留在视口内。',
          '说明：刚才确认的第 37 段关键定位词应当稳定留在视口内。',
          '刚才在后续轮次里补充确认的末尾结论。',
        ];

        await triggerCtrlF(tester);
        await tester.enterText(
          find.byKey(const ValueKey('ai-find-input')),
          '刚才',
        );
        await tester.pumpAndSettle();

        for (var idx = 0; idx < expectedTexts.length; idx++) {
          expect(find.text('第 ${idx + 1} 项，共 6 项'), findsOneWidget);
          final finder = find.text(expectedTexts[idx]);
          expect(finder, findsOneWidget, reason: 'match $idx should be mounted');
          final rect = tester.getRect(finder);
          expect(
            rect.top,
            greaterThanOrEqualTo(viewportRect.top + 36),
            reason: 'match $idx top clipped at ${rect.top} vs ${viewportRect.top}',
          );
          expect(
            rect.bottom,
            lessThanOrEqualTo(viewportRect.bottom - 12),
            reason: 'match $idx bottom clipped at ${rect.bottom} vs ${viewportRect.bottom}',
          );
          if (idx + 1 < expectedTexts.length) {
            await tester.tap(find.byKey(const ValueKey('ai-find-next')));
            await tester.pumpAndSettle();
          }
        }
      },
    );

    testWidgets(
      'keeps target in view when an adjacent long segmented message expands above it during post-seek settling',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(960, 620));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final longNeighborBody = [
          for (var i = 0; i < 36; i++) ...[
            '### 邻近长消息段落 $i\n',
            '```rust\nfn neighbor_$i() {\n  println!("line $i");\n}\n```\n',
            '这是一段较长的说明文本用于把上一条消息撑出多页高度。\n',
          ],
        ].join('\n');

        scope.provider.restoreWorkspaceConversation({
          'history': [],
          'messages': [
            for (var i = 0; i < 30; i++)
              ConversationCodec.message(
                AiMessage(
                  id: 'old-$i',
                  role: i.isEven ? 'user' : 'assistant',
                  content: '较早历史消息 $i。',
                  status: i.isOdd ? AiResponseStatus.completed : null,
                ),
              ),
            ConversationCodec.message(
              AiMessage(
                id: 'long-neighbor',
                role: 'assistant',
                content: longNeighborBody,
                status: AiResponseStatus.completed,
              ),
            ),
            ConversationCodec.message(
              const AiMessage(
                id: 'target-after-neighbor',
                role: 'assistant',
                content: '紧随超长消息之后的目标消息：刚才这里的定位绝不能被上方消息展开顶走。',
                status: AiResponseStatus.completed,
              ),
            ),
            for (var i = 0; i < 90; i++)
              ConversationCodec.message(
                AiMessage(
                  id: 'tail-$i',
                  role: i.isEven ? 'user' : 'assistant',
                  content: i == 80
                      ? '末尾对照：刚才第二处。'
                      : '后续填充消息 $i。',
                  status: i.isOdd ? AiResponseStatus.completed : null,
                ),
              ),
          ],
        });

        await tester.pumpWidget(buildApp(locale: 'zh'));
        await tester.pumpAndSettle();

        final viewportRect = tester.getRect(
          find.byKey(const ValueKey('ai-message-scroll')),
        );

        await triggerCtrlF(tester);
        await tester.enterText(
          find.byKey(const ValueKey('ai-find-input')),
          '刚才',
        );
        await tester.pumpAndSettle();

        expect(find.text('第 1 项，共 2 项'), findsOneWidget);
        final hit1 = find.text('紧随超长消息之后的目标消息：刚才这里的定位绝不能被上方消息展开顶走。');
        expect(hit1, findsOneWidget);
        final rect1 = tester.getRect(hit1);
        expect(
          rect1.top,
          greaterThanOrEqualTo(viewportRect.top + 36),
          reason: 'pushed top=${rect1.top} vs vp=${viewportRect.top}',
        );
        expect(
          rect1.bottom,
          lessThanOrEqualTo(viewportRect.bottom - 12),
          reason: 'pushed bottom=${rect1.bottom} vs vp=${viewportRect.bottom}',
        );

        // User manual scroll must cancel post-jump settling and stay where user scrolled
        final scrollWidget = tester.widget<SingleChildScrollView>(
          find.byKey(const ValueKey('ai-message-scroll')),
        );
        final userTarget = (scrollWidget.controller!.offset - 220).clamp(
          0.0,
          scrollWidget.controller!.position.maxScrollExtent,
        );
        await tester.drag(
          find.byKey(const ValueKey('ai-message-scroll')),
          const Offset(0, 220),
        );
        await tester.pumpAndSettle();
        expect(
          scrollWidget.controller!.offset,
          lessThan(userTarget + 220),
        );
      },
    );
  });
}
