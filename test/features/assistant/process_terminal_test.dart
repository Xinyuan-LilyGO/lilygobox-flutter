import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/core/l10n/delegates.dart';
import 'package:lilygobox/core/theme/definition.dart';
import 'package:lilygobox/core/theme/material_palette.dart';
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
