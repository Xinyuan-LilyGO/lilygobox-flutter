import 'dart:convert';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/command_display.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/process_terminal.dart';
import 'package:lilygobox/features/assistant/state/provider.dart';
import 'package:material_ui/material_ui.dart';

class _History extends ChangeNotifier implements AiAssistantProvider {
  _History(this.messages);
  @override
  final List<AiMessage> messages;
  @override
  Map<String, Object?>? processSnapshot(String id, int cursor) => null;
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
}
