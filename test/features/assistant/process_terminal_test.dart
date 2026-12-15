import 'dart:convert';

import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/core/l10n/delegates.dart';
import 'package:lilygobox/core/theme/definition.dart';
import 'package:lilygobox/core/theme/material_palette.dart';
import 'package:lilygobox/core/widgets/interaction_decoration.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/process_event_view.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/process_terminal.dart';
import 'package:lilygobox/generated/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'terminal handles split ANSI, CRLF, progress, backspace and output gaps',
    () {
      final buffer = ProcessTerminalBuffer();
      buffer.add('\x1b[3');
      buffer.add('1m红色\x1b[0m\r');
      buffer.add('\n10%\r');
      buffer.add('\x1b[2K100%\n\x1b]0;hidden');
      buffer.add('\x07ok😀\b');
      expect(buffer.text, '红色\n100%\nok');
      buffer.add('replacement', reset: true);
      expect(buffer.text, 'replacement');
      expect(buffer.truncated, isTrue);
      buffer.add('a' * 70000);
      expect(buffer.text.length, 65536);
    },
  );

  const id = 'process-session-1';
  const initial = <String, Object?>{
    'process_id': id,
    'running': true,
    'output': 'saved',
    'output_cursor': 5,
  };
  Widget host(ProcessSnapshotReader read, {bool collapsed = false}) {
    final theme = MaterialPalette.create(ThemeType.light);
    return MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: collapsed
              ? AiProcessEventView(
                  theme: theme,
                  processSnapshot: read,
                  event: AiProcessEvent(
                    type: AiProcessEventType.action,
                    elapsed: const Duration(seconds: 1),
                    action: AiProcessingStep(
                      name: 'run_command',
                      arguments: {
                        'executable': 'test.exe',
                        'arguments': <String>[],
                      },
                      succeeded: true,
                      output: jsonEncode(initial),
                    ),
                  ),
                )
              : ProcessTerminal(
                  id: id,
                  initial: initial,
                  read: read,
                  theme: theme,
                ),
        ),
      ),
    );
  }

  testWidgets(
    'terminal actions use click cursors and update under a stationary mouse',
    (tester) async {
      final mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        pointer: 1,
      );
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      final theme = MaterialPalette.create(ThemeType.light);
      Future<void> show(int generation, bool enabled) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ProcessTerminal(
                key: ValueKey(generation),
                id: id,
                theme: theme,
                initial: {
                  ...initial,
                  'running': false,
                  'output': enabled ? 'ok' : '',
                },
                read: (_, _) => null,
                workingDirectory: '/example/project',
                command: 'echo ok',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show(0, true);
      for (final key in [
        'directory',
        'wrap',
        'expand',
        'copy-command',
        'copy',
      ]) {
        await mouse.moveTo(
          tester.getCenter(find.byKey(ValueKey('terminal-$key'))),
        );
        await tester.pump();
        expect(
          tester.binding.mouseTracker.debugDeviceActiveCursor(1),
          SystemMouseCursors.click,
          reason: key,
        );
      }
      await show(1, false);
      expect(
        tester.binding.mouseTracker.debugDeviceActiveCursor(1),
        SystemMouseCursors.basic,
      );
      await show(2, true);
      expect(
        tester.binding.mouseTracker.debugDeviceActiveCursor(1),
        SystemMouseCursors.click,
      );
    },
  );

  testWidgets('terminal directory actions and full command copy', (
    tester,
  ) async {
    const dir = '/example/My project';
    const command = 'first\nsecond\nthird\nfourth';
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 340,
            child: ProcessTerminal(
              theme: MaterialPalette.create(ThemeType.light),
              id: id,
              initial: {...initial, 'running': false, 'exit_code': 0},
              read: (_, _) => null,
              workingDirectory: dir,
              command: command,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('My project'), findsOneWidget);
    expect(tester.widget<Text>(find.text(command)).maxLines, isNull);
    expect(find.byKey(const ValueKey('terminal-toggle-command')), findsNothing);
    final directory = find.byKey(const ValueKey('terminal-directory'));
    expect(tester.getSize(directory).height, inInclusiveRange(24, 26));
    final theme = MaterialPalette.create(ThemeType.light);
    final surface = find.descendant(
      of: directory,
      matching: find.byType(InteractionDecoration),
    );
    Color? background() =>
        tester.widget<InteractionDecoration>(surface.first).decoration.color;
    expect(background()?.a, 0);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(directory));
    await tester.pumpAndSettle();
    expect(background(), theme.interactionHoverColor(theme.primary));
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(background()?.a, 0);
    await mouse.removePointer();
    final commandCopy = find.byKey(const ValueKey('terminal-copy-command'));
    final divider = find.byKey(const ValueKey('terminal-divider'));
    final outputCopy = find.byKey(const ValueKey('terminal-copy'));
    final wrap = find.byKey(const ValueKey('terminal-wrap'));
    final commandPane = find.byKey(const ValueKey('terminal-command-vertical'));
    expect(
      tester.getTopLeft(divider).dy - tester.getBottomLeft(commandPane).dy,
      0,
    );
    expect(
      tester.getTopLeft(outputCopy).dy - tester.getBottomLeft(divider).dy,
      8,
    );
    expect(tester.getCenter(commandCopy).dx, tester.getCenter(outputCopy).dx);
    expect(
      tester.getTopLeft(commandCopy).dy,
      tester.getTopLeft(commandPane).dy,
    );
    await tester.tap(commandCopy);
    await tester.pumpAndSettle();
    expect(copied, command);
    await tester.tap(outputCopy);
    await tester.pumpAndSettle();
    expect(copied, 'saved');
    expect(tester.widget<Text>(find.text(command)).softWrap, isFalse);
    expect(tester.widget<Text>(find.text('saved')).softWrap, isFalse);
    for (final enabled in [true, false, true]) {
      if (enabled != tester.widget<Text>(find.text(command)).softWrap) {
        await tester.tap(wrap);
        await tester.pumpAndSettle();
      }
      expect(tester.widget<Text>(find.text(command)).softWrap, enabled);
      expect(tester.widget<Text>(find.text('saved')).softWrap, enabled);
    }
    final chip = find.byKey(const ValueKey('terminal-directory'));
    await tester.tap(
      chip,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.text('Open in system terminal'), findsOneWidget);
    expect(find.text('Copy folder name'), findsNothing);
    await tester.tap(find.text('Copy full path'));
    await tester.pumpAndSettle();
    expect(copied, dir);
    final hold = await tester.startGesture(
      tester.getCenter(chip),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Open in system terminal'), findsNothing);
    await hold.cancel();
    await tester.pumpAndSettle();
  });

  testWidgets('both terminal panes scroll on both axes with card edge insets', (
    tester,
  ) async {
    final text = List.filled(20, 'wide' * 40).join('\n');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 340,
            child: ProcessTerminal(
              id: id,
              initial: {...initial, 'running': false, 'output': text},
              read: (_, _) => null,
              command: text,
              theme: MaterialPalette.create(ThemeType.light),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final pane in ['command', 'output']) {
      final copy = find.byKey(
        ValueKey(pane == 'command' ? 'terminal-copy-command' : 'terminal-copy'),
      );
      final before = tester.getCenter(copy);
      for (final axis in ['vertical', 'horizontal']) {
        final bar = find.byKey(ValueKey('terminal-$pane-$axis'));
        expect(
          tester.getTopRight(bar).dx,
          tester.getTopLeft(copy).dx - (axis == 'horizontal' ? 16 : 0),
        );
        if (pane == 'command') {
          expect(
            tester.getBottomLeft(bar).dy,
            tester
                .getTopLeft(find.byKey(const ValueKey('terminal-divider')))
                .dy,
          );
        }
        final theme = ScrollbarTheme.of(tester.element(bar));
        expect(theme.crossAxisMargin, 6);
        expect(theme.mainAxisMargin, axis == 'horizontal' ? 0 : 6);
        final controller = tester.widget<Scrollbar>(bar).controller!;
        expect(controller.position.maxScrollExtent, greaterThan(20));
        controller.jumpTo(20);
        await tester.pump();
        expect(controller.offset, 20);
        expect(tester.getCenter(copy), before);
        if (axis == 'horizontal') {
          controller.jumpTo(controller.position.maxScrollExtent);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 120));
          final viewport = tester.getRect(
            find.descendant(of: bar, matching: find.byType(SelectionArea)),
          );
          final paint = find
              .descendant(
                of: bar,
                matching: find.byWidgetPredicate(
                  (w) =>
                      w is CustomPaint &&
                      w.foregroundPainter is ScrollbarPainter,
                ),
              )
              .first;
          final painter =
              tester.widget<CustomPaint>(paint).foregroundPainter!
                  as ScrollbarPainter;
          final bounds = tester.getRect(paint);
          bool hits(double x) => painter.hitTestOnlyThumbInteractive(
            Offset(x - bounds.left, bounds.height - 8),
            PointerDeviceKind.mouse,
          );
          expect(hits(viewport.right - 0.5), isTrue, reason: pane);
          expect(hits(viewport.right + 0.5), isFalse, reason: pane);
        }
      }
    }
  });

  testWidgets('opening a finished process never flashes the launch status', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        (key, cursor) => {...initial, 'running': false, 'exit_code': 0},
        collapsed: true,
      ),
    );
    await tester.tap(find.byType(InkWell).first);
    for (var frame = 0; frame < 20; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.text('Running'), findsNothing);
      expect(find.byKey(const ValueKey('terminal-pause')), findsNothing);
    }
    expect(find.textContaining('Exit code 0'), findsOneWidget);
  });

  testWidgets(
    'collapsed process details do not read; missing sessions stay historical',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        host((key, cursor) {
          calls++;
          return null;
        }, collapsed: true),
      );
      expect(calls, 0);
      await tester.tap(find.byType(InkWell).first);
      await tester.pumpAndSettle();
      expect(find.text('saved'), findsOneWidget);
      expect(find.text('Saved snapshot'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(calls, 1);
    },
  );

  testWidgets(
    'output reads are incremental, throttled and stop on pause or exit',
    (tester) async {
      final cursors = <int>[];
      var output = 'hello';
      var running = true;
      await tester.pumpWidget(
        host((key, cursor) {
          expect(key, id);
          cursors.add(cursor);
          return {
            'process_id': key,
            'output': output.substring(cursor),
            'output_cursor': output.length,
            'running': running,
            'exit_code': running ? null : 7,
          };
        }),
      );
      expect(cursors, [0]);
      output += ' world';
      await tester.pump(const Duration(milliseconds: 249));
      expect(cursors, [0]);
      await tester.pump(const Duration(milliseconds: 1));
      expect(cursors, [0, 5]);
      expect(find.text('hello world'), findsOneWidget);
      final pause = find.byKey(const ValueKey('terminal-pause'));
      await tester.tap(pause);
      await tester.pump(const Duration(seconds: 2));
      expect(cursors, [0, 5]);
      expect(find.text('Updates paused'), findsOneWidget);
      output += '\rfinished';
      running = false;
      await tester.tap(pause);
      await tester.pump();
      await tester.pump();
      expect(find.text('finished'), findsOneWidget);
      expect(find.textContaining('Exit code 7'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(cursors, [0, 5, 11]);
    },
  );

  testWidgets(
    'scrolling freezes output; expanded terminal copies clean text and closes',
    (tester) async {
      final data = List.generate(
        80,
        (i) => '\x1b[32mline-$i\x1b[0m',
      ).join('\n');
      var calls = 0;
      await tester.pumpWidget(
        host((key, cursor) {
          calls++;
          return {
            ...initial,
            'output': data.substring(cursor),
            'output_cursor': data.length,
          };
        }),
      );
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const ValueKey('terminal-output')),
        const Offset(0, 90),
      );
      await tester.pumpAndSettle();
      expect(find.text('Updates paused'), findsOneWidget);
      final pausedCalls = calls;
      await tester.pump(const Duration(seconds: 1));
      expect(calls, pausedCalls);
      await tester.tap(find.byKey(const ValueKey('terminal-expand')));
      await tester.pumpAndSettle();
      final dialog = find.byType(Dialog);
      expect(dialog, findsOneWidget);
      String? copied;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = call.arguments['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.tap(
        find.descendant(
          of: dialog,
          matching: find.byKey(const ValueKey('terminal-copy')),
        ),
      );
      await tester.pump();
      expect(copied, List.generate(80, (i) => 'line-$i').join('\n'));
      await tester.tap(find.byKey(const ValueKey('terminal-close')));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(find.text('Updates paused'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('offscreen terminals suspend reads and catch up on return', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    final cursors = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            controller: controller,
            child: Column(
              children: [
                const SizedBox(height: 1200),
                ProcessTerminal(
                  id: id,
                  initial: initial,
                  theme: MaterialPalette.create(ThemeType.light),
                  read: (key, cursor) {
                    cursors.add(cursor);
                    return {...initial, 'output': cursor == 0 ? 'saved' : ''};
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(cursors, isEmpty);
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(cursors, [0]);
    controller.jumpTo(0);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(cursors, [0]);
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(cursors, [0, 5]);
    await tester.pumpWidget(const SizedBox());
  });
}
