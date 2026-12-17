import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/delegates.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/chat_composer.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/chat_workspace.dart';
import 'package:lilygobox/generated/l10n/app_localizations.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import 'assistant_test_scope.dart';

void main() {
  for (final zh in [true, false]) {
    testWidgets(zh ? '任务弹窗的布局、排序和操作' : 'Narrow dark task card and live updates', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(Size(zh ? 820 : 320, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final theme = ThemeProvider()
        ..setTheme(zh ? ThemeType.light : ThemeType.dark);
      final language = LanguageProvider();
      final shell = AppShellProvider();
      final split = SplitViewProvider();
      final scope = await createAssistantTestScope(
        theme: theme,
        language: language,
        shell: shell,
        splitView: split,
      );
      final assistant = scope.provider;
      await assistant.initialized;
      final input = TextEditingController(),
          focus = FocusNode(),
          scroll = ScrollController();
      addTearDown(() {
        input.dispose();
        focus.dispose();
        scroll.dispose();
        scope.dispose();
        theme.dispose();
        language.dispose();
        shell.dispose();
        split.dispose();
      });
      if (zh) {
        assistant.editTaskPlan([
          for (var i = 0; i < 7; i++)
            {
              'op': 'create',
              'title': '步骤 $i',
              if (i == 0) 'note': '执行备注示例',
              'status': i >= 4 ? 'completed' : 'pending',
            },
        ], expectedRevision: 0);
      }
      var openedTasks = false;
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(zh ? 'zh' : 'en'),
          localizationsDelegates: appLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: NotificationListener<WorkspaceOpenTasks>(
              onNotification: (event) {
                event.accept();
                openedTasks = true;
                return true;
              },
              child: Align(
                alignment: Alignment.bottomCenter,
                child: ChatComposer(
                  input: input,
                  focusNode: focus,
                  scrollController: scroll,
                  theme: theme.themeData,
                  assistant: assistant,
                  ready: true,
                  onSend: (_) {},
                  attachments: const [],
                  onAttachmentsChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final metric = find.byKey(const ValueKey('ai-task-plan-metric'));
      final editor = find.byKey(const ValueKey('ai-composer-input-layer'));
      final before = tester.getRect(editor);
      expect(metric, findsOneWidget);
      expect(find.text(zh ? '43%' : '--'), findsWidgets);
      expect(find.text('步骤 1'), findsNothing);
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      if (zh) {
        final task = assistant.taskPlan.tasks[2];
        assistant.editTaskPlan([
          {'op': 'update', 'id': task.id, 'status': 'running'},
        ], expectedRevision: assistant.taskPlan.revision);
        await tester.pumpAndSettle();
        expect(metric, findsOneWidget);
        expect(assistant.taskPlan.tasks[2].status, 'running');
      }
      await tap(metric);
      expect(tester.getRect(editor), before);
      expect(metric, findsOneWidget);
      if (zh) {
        expect(find.byKey(const ValueKey('task-plan-flows')), findsNothing);
        await tester.tap(metric, buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse);
        await tester.pumpAndSettle();
        expect(find.text('步骤 0'), findsNothing);
        await tap(find.text('管理任务计划'));
        expect(openedTasks, isTrue);
        await tap(metric);
        for (final title in ['步骤 0', '步骤 1', '步骤 2']) {
          final style = tester.widget<Text>(find.text(title)).style!;
          expect(style.fontSize, 13);
          expect(style.fontWeight, FontWeight.w400);
        }
        final running = assistant.taskPlan.tasks[2];
        final icons = find.descendant(
          of: find.byKey(ValueKey('task-${running.id}')),
          matching: find.byIcon(Symbols.radio_button_unchecked_rounded),
        );
        expect(tester.widget<Icon>(icons).size, 16);
        final note = find.text('执行备注示例');
        expect(note, findsOneWidget);
        expect(tester.widget<Text>(note).style!.fontSize, 12);
        expect(tester.widget<Text>(note).style!.fontWeight, FontWeight.w400);
        await tap(find.text('步骤 0'));
        expect(note, findsOneWidget);
        expect(
          tester.getCenter(find.byTooltip('暂停').first).dx,
          greaterThan(tester.getTopRight(find.text('步骤 0')).dx),
        );
        await tap(find.byTooltip('暂停').first);
        expect(assistant.taskPlan.tasks.first.status, 'paused');
        await tap(find.byTooltip('恢复').first);
        expect(find.text('编辑'), findsNothing);
        expect(find.byTooltip('完成'), findsNothing);
        final id = assistant.taskPlan.tasks.first.id;
        final handle = find.byKey(ValueKey('drag-$id'));
        expect(
          tester.getCenter(handle).dx,
          lessThan(tester.getTopLeft(find.text('步骤 0')).dx),
        );
        await tester.ensureVisible(handle);
        await tester.pumpAndSettle();
        final gesture = await tester.startGesture(tester.getCenter(handle));
        final next = find.byKey(
          ValueKey('task-${assistant.taskPlan.tasks[1].id}'),
        );
        final dy = tester.getCenter(next).dy - tester.getCenter(handle).dy;
        await gesture.moveBy(Offset(0, dy * .65));
        await tester.pump();
        await gesture.moveBy(Offset(0, dy * .35));
        await tester.pump(const Duration(milliseconds: 300));
        await gesture.up();
        await tester.pumpAndSettle();
        expect(assistant.taskPlan.tasks[1].title, '步骤 0');
        expect(assistant.taskPlan.manualOrder, isTrue);
        expect(find.textContaining('3/7'), findsOneWidget);
        expect(find.text('记录'), findsNothing);
        expect(find.textContaining('status=completed'), findsNothing);
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(find.text('步骤 0'), findsNothing);
        await tap(metric);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.text('记录'), findsNothing);
      } else {
        const longTitle =
            'Review all task controls and confirm that the complete text wraps without truncation on narrow screens';
        expect(find.text('Plan Progress'), findsOneWidget);
    expect(find.text('Current Plan'), findsOneWidget);
        expect(find.byTooltip('Add task'), findsNothing);
        assistant.editTaskPlan([
          {'op': 'create', 'id': 'draft', 'title': 'Draft'},
          {'op': 'create', 'id': 'review', 'title': longTitle},
        ], expectedRevision: 0);
        await tester.pumpAndSettle();
        expect(
          tester.getSize(find.text(longTitle)).height,
          greaterThan(tester.getSize(find.text('Draft')).height),
        );
        expect(find.text('Edit'), findsNothing);
        expect(find.byType(CheckboxListTile), findsNothing);
        await tap(find.byTooltip('Cancel task').last);
        await tap(find.byKey(const ValueKey('confirm-task-cancel')));
        expect(assistant.taskPlan.tasks.last.status, 'cancelled');
        expect(find.byTooltip('Delete'), findsNothing);
        Future<void> deleteStep() async {
          await tester.tap(find.text(longTitle), kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
          await tester.pumpAndSettle();
          await tap(find.text('Delete'));
        }
        expect(find.byTooltip('Cancel task'), findsOneWidget);
        await tap(find.byTooltip('Resume'));
        expect(assistant.taskPlan.tasks.last.status, 'pending');
        assistant.editTaskPlan([
          {'op': 'update', 'id': 'review', 'status': 'failed'},
        ], expectedRevision: assistant.taskPlan.revision);
        await tester.pumpAndSettle();
        expect(find.byTooltip('Cancel task'), findsNWidgets(2));
        await tap(find.byTooltip('Retry'));
        expect(assistant.taskPlan.tasks.last.status, 'pending');
        await tap(find.byTooltip('Cancel task').last);
        await tap(find.byKey(const ValueKey('confirm-task-cancel')));
        assistant.editTaskPlan([
          {'op': 'update', 'id': 'draft', 'status': 'completed'},
        ], expectedRevision: assistant.taskPlan.revision);
        await tester.pumpAndSettle();
        expect(find.textContaining('1/2'), findsOneWidget);
        await deleteStep();
        await tap(find.byKey(const ValueKey('cancel-task-delete')));
        expect(assistant.taskPlan.tasks, hasLength(2));
        await deleteStep();
        await tap(find.byKey(const ValueKey('confirm-task-delete')));
        expect(assistant.taskPlan.tasks.single.id, 'draft');
        await tap(metric);
        expect(find.text('100%'), findsWidgets);
      }
      if (zh) {
        final original = assistant.taskPlan;
        assistant.editTaskPlan(
          [
            {'op': 'create', 'title': '新需求的第一步', 'id': 'fresh'},
          ],
          newGroupTitle: '单独的需求',
          expectedRevision: original.revision,
        );
        // A newly queued plan must not displace the running one.
        expect(assistant.viewedPlan.groupId, original.groupId);
        final freshGroup = assistant.taskPlan.groupId;
        assistant.editTaskPlan([
          {'op': 'update', 'id': original.tasks.firstWhere((t) => t.status == 'running').id, 'status': 'completed'},
        ], groupId: original.groupId, expectedRevision: assistant.taskPlan.revision);
        assistant.editTaskPlan([
          {'op': 'update', 'id': 'fresh', 'status': 'running'},
        ], groupId: freshGroup, expectedRevision: assistant.taskPlan.revision);
        expect(assistant.viewedPlan.groupId, freshGroup);
        await tester.pumpAndSettle();
        await tap(metric);
        final heading = find.textContaining('当前计划 · 单独的需求');
        expect(heading, findsOneWidget);
        final style = tester.widget<Text>(heading).style!;
        expect(style.fontSize, 13);
        expect(style.fontWeight, FontWeight.w600);
        expect(find.text('新需求的第一步'), findsOneWidget);
        expect(find.text('步骤 0'), findsNothing);
        expect(find.text('3/7'), findsNothing);
        assistant.editTaskPlan([
          {'op': 'update', 'id': 'fresh', 'status': 'completed'},
        ], expectedRevision: assistant.taskPlan.revision);
        await tester.pumpAndSettle();
        expect(find.text('新需求的第一步'), findsOneWidget);
        expect(find.text('其他计划'), findsNothing);
        expect(
          find.byKey(const ValueKey('task-previous-groups')),
          findsNothing,
        );
        expect(
          find.byKey(ValueKey('task-group-${original.groupId}')),
          findsNothing,
        );
        expect(find.textContaining('1/1'), findsOneWidget);
        expect(assistant.taskPlan.otherGroups.single.groupId, original.groupId);
        await tap(metric);
        await tap(metric);
        expect(find.text('新需求的第一步'), findsOneWidget);
        expect(find.text('步骤 0'), findsNothing);
        expect(assistant.taskPlan.tasks.single.id, 'fresh');
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
