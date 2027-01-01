import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/core/storage/preferences.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/command_display.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/process_terminal.dart';
import 'package:lilygobox/features/assistant/state/provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'assistant_test_scope.dart';

class _History extends ChangeNotifier implements AiAssistantProvider {
  _History(this.messages, {this.snapshots = const {}, this.onStop});
  @override
  final List<AiMessage> messages;
  final Map<String, Map<String, Object?>> snapshots;
  final Future<void> Function(String id)? onStop;
  @override
  Map<String, Object?>? processSnapshot(String id, int cursor) => snapshots[id];
  @override
  Future<void> stopProcess(String id) async => await onStop?.call(id);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final width in [340.0, 760.0]) {
    testWidgets('workspace terminal shows full command and scrolls at $width', (
      tester,
    ) async {
      final text = List.filled(24, 'long line ' * 20).join('\n');
      final args = {
        'executable': 'tool',
        'arguments': [text],
        'working_directory': '/example/project',
      };
      final assistant = _History([
        AiMessage(
          id: 'msg',
          role: 'assistant',
          content: '',
          processingSteps: [
            for (final id in ['one', 'two'])
              AiProcessingStep(
                name: 'run_command',
                arguments: args,
                succeeded: true,
                output: jsonEncode({
                  'process_id': id,
                  'output': text,
                  'running': false,
                  'exit_code': 0,
                }),
              ),
          ],
        ),
      ]);
      final selected = ValueNotifier<String?>('one');
      final theme = ThemeProvider();
      addTearDown(assistant.dispose);
      addTearDown(selected.dispose);
      addTearDown(theme.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: width,
              child: WorkspaceTerminals(
                assistant: assistant,
                theme: theme,
                selected: selected,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final splitter = find.byKey(
        const ValueKey('workspace-terminal-splitter'),
      );
      final line = find.descendant(
        of: splitter,
        matching: find.byType(Divider),
      );
      final center = tester.getCenter(line);
      expect(tester.getCenter(splitter), center);
      for (final offset in [-6.0, 6.0]) {
        expect(
          tester
              .hitTestOnBinding(center + Offset(0, offset))
              .path
              .map((e) => e.target),
          contains(tester.renderObject(splitter)),
        );
      }
      Finder control(String key) => find.byKey(ValueKey('terminal-$key'));
      expect(find.text(formatAiCommand(args)), findsOneWidget);
      expect(find.text('project'), findsOneWidget);
      expect(control('divider'), findsOneWidget);
      expect(
        tester.getCenter(control('copy-command')).dx,
        tester.getCenter(control('copy')).dx,
      );
      for (final pane in ['command', 'output']) {
        for (final axis in ['vertical', 'horizontal']) {
          final bar = control('$pane-$axis');
          expect(ScrollbarTheme.of(tester.element(bar)).crossAxisMargin, 6);
          final controller = tester.widget<Scrollbar>(bar).controller!;
          expect(controller.position.maxScrollExtent, greaterThan(0));
        }
      }
      final terminal = find.byType(ProcessTerminal);
      final sidebar = tester.widget<ProcessTerminal>(terminal);
      final cardWidth = tester.getSize(terminal).width;
      Rect relative(String key) =>
          tester.getRect(control(key)).shift(-tester.getTopLeft(terminal));
      double extent(String key) => tester
          .widget<Scrollbar>(control(key))
          .controller!
          .position
          .maxScrollExtent;
      const controls = ['copy-command', 'divider', 'copy', 'command-vertical'];
      Future<void> verifyDrag() async {
        for (final pane in ['command', 'output']) {
          final bar = control('$pane-horizontal');
          final scroll = tester.widget<Scrollbar>(bar).controller!;
          final rect = tester.getRect(
            find.descendant(of: bar, matching: find.byType(SelectionArea)),
          );
          final drag = await tester.startGesture(
            rect.center,
            kind: PointerDeviceKind.mouse,
          );
          await drag.moveBy(const Offset(30, 0));
          await tester.pump();
          await drag.moveTo(rect.centerRight + const Offset(24, 0));
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 16));
          }
          final right = scroll.offset;
          expect(right, greaterThan(0), reason: '$pane right');
          await drag.moveTo(rect.centerLeft - const Offset(24, 0));
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 16));
          }
          await drag.up();
          await tester.pumpAndSettle();
          expect(scroll.offset, lessThan(right), reason: '$pane left');
        }
      }

      expect(relative('wrap').center.dx, relative('copy').center.dx);
      await verifyDrag();
      final directory = relative('directory');
      final positions = {for (final key in controls) key: relative(key)};
      final ranges = {
        for (final key in [
          'command-horizontal',
          'command-vertical',
          'output-horizontal',
          'output-vertical',
        ])
          key: extent(key),
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: cardWidth,
              child: ProcessTerminal(
                id: sidebar.id,
                initial: sidebar.initial,
                read: sidebar.read,
                theme: sidebar.theme,
                command: formatAiCommand(args),
                workingDirectory: '/example/project',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(relative('expand').center.dx, relative('copy').center.dx);
      expect(relative('wrap').right, lessThan(relative('expand').left));
      await verifyDrag();
      // The extra expand button leaves less room for the directory.
      expect(relative('directory').center.dy, directory.center.dy);
      expect(relative('directory').right, lessThan(directory.right));
      for (final key in controls) {
        expect(relative(key), positions[key], reason: key);
      }
      for (final entry in ranges.entries) {
        // The workspace fills the available height; chat caps output at 160.
        if (entry.key == 'output-vertical') {
          expect(extent(entry.key), greaterThanOrEqualTo(entry.value));
        } else {
          expect(extent(entry.key), entry.value, reason: entry.key);
        }
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('workspace terminal still shows top command card when only one record exists', (
    tester,
  ) async {
    final args = {
      'executable': 'powershell.exe',
      'arguments': ['-Command', 'Write-Output ok'],
      'working_directory': '/example/project',
    };
    final assistant = _History([
      AiMessage(
        id: 'msg-single',
        role: 'assistant',
        content: '',
        processingSteps: [
          AiProcessingStep(
            name: 'run_command',
            arguments: args,
            succeeded: true,
            output: jsonEncode({
              'process_id': 'only',
              'output': 'ok',
              'running': false,
              'exit_code': 0,
            }),
          ),
        ],
      ),
    ]);
    final selected = ValueNotifier<String?>(null);
    final theme = ThemeProvider();
    addTearDown(assistant.dispose);
    addTearDown(selected.dispose);
    addTearDown(theme.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 420,
            height: 600,
            child: WorkspaceTerminals(
              assistant: assistant,
              theme: theme,
              selected: selected,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('workspace-command-only')), findsOneWidget);
    expect(find.text('#1'), findsOneWidget);
    expect(find.byKey(const ValueKey('workspace-terminal-splitter')), findsOneWidget);
    expect(find.byType(ProcessTerminal), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('terminal splitter caps height at command content height without trailing blank space', (
    tester,
  ) async {
    final prefs = await AppPreferences.load(
      storage: MemoryAssistantPreferencesStorage(),
    );
    addTearDown(prefs.dispose);
    prefs.setValue('assistantTerminalListHeight', 320.0, notify: false);

    AiProcessingStep step(String id) => AiProcessingStep(
      name: 'run_command',
      arguments: const {
        'executable': 'tool',
        'arguments': ['status'],
        'working_directory': '/example/project',
      },
      succeeded: true,
      output: jsonEncode({
        'process_id': id,
        'output': 'ok',
        'running': false,
        'exit_code': 0,
      }),
    );

    final theme = ThemeProvider();
    addTearDown(theme.dispose);

    Widget buildWithCount(int count) {
      final assistant = _History([
        AiMessage(
          id: 'msg-$count',
          role: 'assistant',
          content: '',
          processingSteps: [for (var i = 0; i < count; i++) step('cmd-$i')],
        ),
      ]);
      addTearDown(assistant.dispose);
      final selected = ValueNotifier<String?>(null);
      addTearDown(selected.dispose);
      return ChangeNotifierProvider<AppPreferences?>.value(
        value: prefs,
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 420,
              height: 600,
              child: WorkspaceTerminals(
                assistant: assistant,
                theme: theme,
                selected: selected,
              ),
            ),
          ),
        ),
      );
    }

    // 1 command with stale saved height=320 must still stay compact (~48px).
    await tester.pumpWidget(buildWithCount(1));
    await tester.pumpAndSettle();
    final splitter = find.byKey(const ValueKey('workspace-terminal-splitter'));
    expect(tester.getCenter(splitter).dy, lessThan(60));

    // 3 commands (natural height 112px): dragging down +300px must clamp at 112px.
    await tester.pumpWidget(buildWithCount(3));
    await tester.pumpAndSettle();
    expect(tester.getCenter(splitter).dy, closeTo(112.0, 1.0));
    await tester.drag(splitter, const Offset(0, -30));
    await tester.pumpAndSettle();
    expect(tester.getCenter(splitter).dy, closeTo(82.0, 1.0));
    await tester.drag(splitter, const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(tester.getCenter(splitter).dy, closeTo(112.0, 1.0));
  });

  testWidgets('command list uses fixed itemExtent and ignores fake exit_code inside large output', (
    tester,
  ) async {
    final fakeStdout = 'log {"exit_code": 1, "timed_out": true}\n' * 40;
    final assistant = _History([
      AiMessage(
        id: 'm1',
        role: 'assistant',
        content: '',
        processingSteps: [
          AiProcessingStep(
            name: 'run_command',
            arguments: const {'executable': 'echo', 'arguments': ['ok']},
            succeeded: true,
            output: jsonEncode({
              'process_id': 'proc-ok',
              'output': fakeStdout,
              'running': false,
              'exit_code': 0,
            }),
          ),
        ],
      ),
    ]);
    final selected = ValueNotifier<String?>(null);
    final theme = ThemeProvider();
    addTearDown(assistant.dispose);
    addTearDown(selected.dispose);
    addTearDown(theme.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 400,
            child: WorkspaceTerminals(
              assistant: assistant,
              theme: theme,
              selected: selected,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final list = tester.widget<ListView>(
      find.descendant(
        of: find.byType(WorkspaceTerminals),
        matching: find.byWidgetPredicate(
          (widget) => widget is ListView && widget.itemExtent == 32.0,
        ),
      ),
    );
    expect(list.itemExtent, 32.0);
    final dot = tester.widget<Container>(
      find.descendant(
        of: find.byKey(const ValueKey('workspace-command-proc-ok')),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.decoration is BoxDecoration &&
              (widget.decoration! as BoxDecoration).shape == BoxShape.circle,
        ),
      ),
    );
    expect(
      (dot.decoration! as BoxDecoration).color,
      theme.themeData.basePrimary,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('command list dot updates automatically when a live process exits', (
    tester,
  ) async {
    final snapshots = <String, Map<String, Object?>>{
      'proc-live': {
        'process_id': 'proc-live',
        'output': 'running',
        'output_cursor': 7,
        'running': true,
      },
    };
    final assistant = _History([
      AiMessage(
        id: 'm1',
        role: 'assistant',
        content: '',
        processingSteps: [
          AiProcessingStep(
            name: 'run_command',
            arguments: const {'executable': 'curl', 'arguments': []},
            succeeded: true,
            output: jsonEncode({
              'process_id': 'proc-live',
              'output': '',
              'running': true,
            }),
          ),
        ],
      ),
    ], snapshots: snapshots);
    final selected = ValueNotifier<String?>(null);
    final theme = ThemeProvider();
    addTearDown(assistant.dispose);
    addTearDown(selected.dispose);
    addTearDown(theme.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 400,
            child: WorkspaceTerminals(
              assistant: assistant,
              theme: theme,
              selected: selected,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    Color listDotColor() {
      final dot = tester.widget<Container>(
        find.descendant(
          of: find.byKey(const ValueKey('workspace-command-proc-live')),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Container &&
                widget.decoration is BoxDecoration &&
                (widget.decoration! as BoxDecoration).shape == BoxShape.circle,
          ),
        ),
      );
      return (dot.decoration! as BoxDecoration).color!;
    }

    expect(listDotColor(), theme.themeData.successColor);
    snapshots['proc-live'] = {
      'process_id': 'proc-live',
      'output': 'done',
      'output_cursor': 4,
      'running': false,
      'exit_code': 0,
    };
    await tester.pump(const Duration(milliseconds: 260));
    expect(listDotColor(), theme.themeData.basePrimary);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stop button terminates a live command and updates status', (
    tester,
  ) async {
    final stopCompleter = Completer<void>();
    final stoppedIds = <String>[];
    final snapshots = <String, Map<String, Object?>>{
      'proc-live': {
        'process_id': 'proc-live',
        'output': 'building...',
        'output_cursor': 11,
        'running': true,
      },
    };
    final assistant = _History(
      [
        AiMessage(
          id: 'm1',
          role: 'assistant',
          content: '',
          processingSteps: [
            AiProcessingStep(
              name: 'run_command',
              arguments: const {'executable': 'flutter', 'arguments': ['build']},
              succeeded: true,
              output: jsonEncode({
                'process_id': 'proc-live',
                'output': '',
                'running': true,
              }),
            ),
          ],
        ),
      ],
      snapshots: snapshots,
      onStop: (id) async {
        stoppedIds.add(id);
        snapshots[id] = {
          'process_id': id,
          'output': '',
          'output_cursor': 11,
          'running': true,
          'stopped': true,
        };
        await stopCompleter.future;
        snapshots[id] = {
          'process_id': id,
          'output': '',
          'output_cursor': 11,
          'running': false,
          'stopped': true,
        };
      },
    );
    final selected = ValueNotifier<String?>(null);
    final theme = ThemeProvider();
    addTearDown(assistant.dispose);
    addTearDown(selected.dispose);
    addTearDown(theme.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 400,
            child: WorkspaceTerminals(
              assistant: assistant,
              theme: theme,
              selected: selected,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final stopButton = find.byKey(const ValueKey('terminal-stop'));
    expect(stopButton, findsOneWidget);

    await tester.tap(stopButton);
    await tester.pump();
    expect(stoppedIds, ['proc-live']);
    expect(find.textContaining('Stopping'), findsOneWidget);
    expect(stopButton, findsNothing);

    stopCompleter.complete();
    await tester.pump();
    expect(find.textContaining('Stopped'), findsOneWidget);
    expect(stopButton, findsNothing);
    expect(tester.takeException(), isNull);
  });
}
