import 'package:flutter/gestures.dart'
    show PointerDeviceKind, PointerScrollEvent, kSecondaryMouseButton;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/delegates.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/material_palette.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/core/widgets/popup_menu_surface.dart';
import 'package:lilygobox/core/widgets/title_bar_icon_button.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/domain/reasoning.dart';
import 'package:lilygobox/features/assistant/domain/task_plan.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/task_flow_dialog.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/task_plan_card.dart';
import 'package:lilygobox/generated/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

import 'assistant_test_scope.dart';

List<AiMessage> turn(int i, {String? tool = 'read_file'}) => [
  AiMessage(id: 'u$i', role: 'user', content: 'Request $i'),
  AiMessage(
    id: 'r$i',
    role: 'assistant',
    content: 'Answer $i',
    flowInputId: 'u$i',
    finishedAt: DateTime.utc(2026, 1, i),
    status: AiResponseStatus.completed,
    processingSteps: [
      if (tool != null)
        AiProcessingStep(name: tool, arguments: const {}, succeeded: true),
    ],
  ),
];
void main() {
  test(
    'group segments by input and exclude live, chat and control-only replies',
    () {
      final m = turn(1);
      final rows = taskHistory(
        [
          m.first,
          m.last.copyWith(nextReplyId: 'final'),
          AiMessage(
            id: 'final',
            role: 'assistant',
            content: 'done',
            previousReplyId: 'r1',
            flowInputId: 'u1',
            finishedAt: DateTime.utc(2026),
            status: AiResponseStatus.completed,
          ),
          ...turn(2),
          ...turn(3, tool: null),
          ...turn(4, tool: 'manage_tasks'),
        ],
        {'u2'},
      );
      expect(rows.single.$2.id, 'final');
    },
  );
  test('multiple guides retain the root and only the terminal status', () {
    final messages = [
      ...turn(1),
      turn(2).first.copyWith(flowInputId: 'u1'),
      turn(2).last,
      turn(3).first.copyWith(flowInputId: 'u2'),
      turn(3, tool: null).last,
    ];
    expect(taskHistory(messages, {'u3'}), isEmpty);
    final record = taskHistory(messages, {}).single;
    expect(record.$1.id, 'u1');
    expect(record.$2.id, 'r3');
  });
  testWidgets('interrupted replies appear in history even without tools', (
    tester,
  ) async {
    final theme = ThemeProvider();
    final language = LanguageProvider();
    final shell = AppShellProvider();
    final split = SplitViewProvider();
    final scope = await createAssistantTestScope(
      theme: theme,
      language: language,
      shell: shell,
      splitView: split,
    );
    addTearDown(() {
      scope.dispose();
      theme.dispose();
      language.dispose();
      shell.dispose();
      split.dispose();
    });
    final owner = scope.provider;
    await owner.initialized;
    owner.restoreDecodedConversation((
      metadata: {},
      messages: [
        const AiMessage(id: 'u0', role: 'user', content: 'Interrupted request'),
        AiMessage(
          id: 'r0',
          role: 'assistant',
          content: 'Partial response',
          flowInputId: 'u0',
          createdAt: DateTime.utc(2026, 1, 1),
          elapsed: const Duration(seconds: 6),
          status: AiResponseStatus.stopped,
          interrupted: true,
        ),
        ...turn(2),
        ...turn(3, tool: null),
      ],
      history: [],
    ));
    String? jumped;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: WorkspaceTasks(
        assistant: owner,
        theme: theme.themeData,
        onJumpToMessage: (id) => jumped = id,
      )),
    ));
    await tester.pumpAndSettle();
    expect(find.text('All 2'), findsOneWidget);
    expect(find.text('History 2'), findsOneWidget);
    expect(find.text('Run interrupted 1'), findsOneWidget);
    expect(find.text('Completed 1'), findsOneWidget);
    expect(find.text('Run interrupted · 6s'), findsOneWidget);
    await tester.tap(find.text('History 2'));
    await tester.pumpAndSettle();
    expect(find.text('Interrupted request'), findsOneWidget);
    expect(find.text('Request 2'), findsOneWidget);
    await tester.tap(find.text('Run interrupted 1'));
    await tester.pumpAndSettle();
    expect(find.text('Request 2'), findsNothing);
    await tester.tap(find.text('Interrupted request'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('record-interrupted-r0')), findsOneWidget);
    expect(find.text('00:06.000'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('record-jump-u0')));
    expect(jumped, 'r0');
  });

  testWidgets(
    'record titles stay anchored, plans have an independent tab and deletion preserves unrelated chat',
    (tester) async {
      final theme = ThemeProvider();
      final language = LanguageProvider();
      final shell = AppShellProvider();
      final split = SplitViewProvider();
      final scope = await createAssistantTestScope(
        theme: theme,
        language: language,
        shell: shell,
        splitView: split,
      );
      addTearDown(() {
        scope.dispose();
        theme.dispose();
        language.dispose();
        shell.dispose();
        split.dispose();
      });
      final owner = scope.provider;
      await owner.initialized;
      const ops = [
        {'op': 'create', 'title': 'Step', 'note': 'Step note'},
      ];
      final created = const TaskPlan.empty().apply(
        ops,
        user: false,
        newGroupTitle: 'Plan A',
        expectedRevision: 0,
      );
      owner.restoreDecodedConversation((
        metadata: <String, dynamic>{'taskPlan': created.toJson()},
        messages: [
          turn(1).first,
          turn(1).last
              .copyWith(flowElapsed: const Duration(milliseconds: 1234)),
          turn(3).first.copyWith(flowInputId: 'u1'),
          turn(3).last.copyWith(
            flowElapsed: const Duration(seconds: 2),
            finishedAt: DateTime.utc(2026, 1, 1),
          ),
          turn(2).first,
          turn(2).last.copyWith(
            model: 'auto/test-model',
            reasoningEffort: AiReasoningEffort.medium,
            processingSpeed: AiProcessingSpeed.fast,
            processingSteps: [
              ...turn(2).last.processingSteps,
              AiProcessingStep(
                name: 'manage_tasks',
                arguments: const {
                  'revision': 0,
                  'operations': ops,
                  'newGroupTitle': 'Plan A',
                },
                succeeded: true,
                output: '{"revision":1,"groupId":"g1"}',
              ),
            ],
          ),
        ],
        history: <Map<String, Object?>>[],
      ));
      String? jumped;
      String? opened;
      final bucket = PageStorageBucket();
      Future<void> showTab(bool plansOnly, {String? focus}) async {
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: appLocalizationDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: PageStorage(
                bucket: bucket,
                child: WorkspaceTasks(
                  assistant: owner,
                  theme: theme.themeData,
                  plansOnly: plansOnly,
                  focusPlanId: focus,
                  onOpenPlan: (id) => opened = id,
                  onJumpToMessage: (id) => jumped = id,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> checkWrap() async {
        final chips = find.byWidgetPredicate(
          (w) =>
              w is InkWell &&
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('task-filter-'),
        );
        double dy() =>
            tester.getTopLeft(chips.last).dy -
            tester.getTopLeft(chips.first).dy;
        expect(dy(), 0);
        await tester.binding.setSurfaceSize(const Size(220, 800));
        await tester.pumpAndSettle();
        expect(dy(), greaterThanOrEqualTo(36));
        expect(tester.getSize(chips.last).height, 30);
        await tester.tap(chips.last);
        await tester.pumpAndSettle();
        await tester.tap(chips.first);
        await tester.pumpAndSettle();
        await tester.binding.setSurfaceSize(null);
        await tester.pumpAndSettle();
        expect(dy(), 0);
      }

      addTearDown(() => tester.binding.setSurfaceSize(null));
      await showTab(false);
      await checkWrap();
      await tester.pumpAndSettle();
      final first = find.text('Request 2'), second = find.text('Request 1');
      expect(
        tester.getTopLeft(first).dy,
        lessThan(tester.getTopLeft(second).dy),
      );
      Future<void> search(String query) async {
        await tester.enterText(find.byType(EditableText).first, query);
        await tester.pumpAndSettle();
      }

      await search(' REQUEST 3 ');
      expect(find.text('All 1'), findsOneWidget);
      expect(find.text('History 1'), findsOneWidget);
      expect(first, findsNothing);
      expect(second, findsOneWidget);
      await search('no-such-task');
      expect(find.text('All 0'), findsOneWidget);
      expect(find.text('No matching results'), findsOneWidget);
      await search('');
      expect(find.text('All 2'), findsOneWidget);
      expect(find.text('Plan A'), findsNothing);
      expect(tester.widget<Text>(first).style?.fontSize, 13);
      expect(tester.widget<Text>(first).style?.fontWeight, FontWeight.w400);
      expect(find.byKey(const ValueKey('record-jump-u1')), findsOneWidget);
      final deleteRecord = find.byKey(const ValueKey('record-delete-u2'));
      expect(deleteRecord, findsNothing);
      await tester.tap(find.byKey(const ValueKey('record-jump-u2')));
      await tester.pumpAndSettle();
      expect(jumped, 'r2');

      Future<void> toggle(Finder title, Key key, bool opening) async {
        final card = find.byKey(key);
        final arrow = find
            .descendant(of: card, matching: find.byType(RotationTransition))
            .first;
        double turns() => tester.widget<RotationTransition>(arrow).turns.value;
        final start = tester.getSize(card).height;
        await tester.tap(title);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        final middle = tester.getSize(card).height;
        expect(turns(), inExclusiveRange(0, .25));
        await tester.pumpAndSettle();
        final end = tester.getSize(card).height;
        expect(
          middle,
          inExclusiveRange(opening ? start : end, opening ? end : start),
        );
        expect(turns(), opening ? .25 : 0);
      }

      const recordKey = ValueKey(('record', 'u2'));
      await toggle(first, recordKey, true);
      await toggle(first, recordKey, false);
      await toggle(first, recordKey, true);
      expect(find.text('Linked plans'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('linked-u2-g1')));
      expect(opened, 'g1');
      final before = tester.getTopLeft(second);
      await tester.tapAt(tester.getCenter(second));
      await tester.pump();
      expect(tester.getTopLeft(second), before);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(second), before);
      expect(find.text('Answer 2'), findsNothing);
      expect(find.text('No execution events'), findsOneWidget);
      final details = [
        'Execution history',
        'Model: auto/test-model',
        'Reasoning effort: Medium',
        'Processing speed: Fast',
      ];
      final positions = [
        for (final text in details) tester.getTopLeft(find.text(text)).dy,
      ];
      expect(positions, orderedEquals([...positions]..sort()));
      expect(find.text('Guidance history'), findsOneWidget);
      expect(find.textContaining('3s · 1 guide'), findsOneWidget);
      expect(find.text('Request 3'), findsOneWidget);
      expect(find.text('00:01.234'), findsOneWidget);
      final guideJump = find.byKey(const ValueKey('guide-jump-u3'));
      expect(tester.getSize(guideJump), const Size.square(22));
      expect(tester.widget<TitleBarIconButton>(guideJump).iconSize, 14);
      final center = tester.getCenter(guideJump).dy;
      expect(tester.getCenter(find.text('Request 3')).dy, closeTo(center, 0.5));
      expect(tester.getCenter(find.text('00:01.234')).dy, closeTo(center, 0.5));
      expect(
        tester.getSize(find.byKey(const ValueKey('record-jump-u1'))),
        const Size.square(28),
      );
      await tester.tap(guideJump);
      await tester.pumpAndSettle();
      expect(jumped, 'u3');
      await tester.enterText(find.byType(EditableText).first, 'Request');
      await showTab(true);
      await checkWrap();
      expect(first, findsNothing);
      expect(find.text('Plan A'), findsOneWidget);
      await search('no-such-plan');
      expect(find.text('All 0'), findsOneWidget);
      expect(find.text('No matching results'), findsOneWidget);
      await search('step');
      expect(find.text('All 1'), findsOneWidget);
      expect(find.text('Plan A'), findsOneWidget);
      await search('');
      expect(find.text('All 1'), findsOneWidget);
      void checkButtons(int count) {
        final buttons = tester.widgetList<TitleBarIconButton>(
          find.descendant(
            of: find.byKey(const ValueKey('flow-plan-g1')),
            matching: find.byType(TitleBarIconButton),
          ),
        );
        expect(buttons, hasLength(count));
        for (final button in buttons) {
          final cardBase = button.theme.adaptiveColor(
            dark: button.theme.secondary,
            light: button.theme.popupSurfaceColor,
          );
          expect(button.backgroundColor, Colors.transparent);
          expect(button.surfaceColor, button.theme.primary);
          expect(
            button.hoverColor,
            button.theme.interactionHoverColor(
              button.theme.interactionHoverColor(cardBase),
            ),
          );
          expect(button.size, 28);
          expect(button.iconSize, 18);
        }
      }

      final planTitle = tester.widget<Text>(find.text('Plan A')).style!;
      expect(planTitle.fontSize, 13);
      expect(planTitle.fontWeight, FontWeight.w400);
      checkButtons(3);
      expect(find.byKey(const ValueKey('plan-delete-g1')), findsNothing);
      final actionPositions = [
        for (final action in ['step', 'cancel', 'jump'])
          tester.getCenter(find.byKey(ValueKey('plan-$action-g1'))).dx,
      ];
      expect(actionPositions, orderedEquals([...actionPositions]..sort()));
      expect(find.text('Current'), findsNothing);
      expect(find.byKey(const ValueKey('plan-pin-g1')), findsNothing);
      expect(find.text('Step'), findsNothing);
      final step = find.byKey(const ValueKey('plan-step-g1'));
      await tester.tap(step);
      await tester.pumpAndSettle();
      expect(owner.taskPlan.tasks.single.status, 'paused');
      expect(find.text('Step'), findsNothing);
      await tester.tap(step);
      await tester.pumpAndSettle();
      expect(owner.taskPlan.tasks.single.status, 'pending');
      jumped = null;
      await tester.tap(find.byKey(const ValueKey('plan-jump-g1')));
      await tester.pumpAndSettle();
      expect(jumped, 'r2');
      expect(find.text('Step'), findsNothing);
      await tester.tap(
        find.text('Plan A'),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      void checkDeleteGroup(String label) {
        final panel = find.byType(PopupMenuSurface);
        expect(panel, findsOneWidget);
        final divider = find.descendant(
          of: panel,
          matching: find.byWidgetPredicate(
            (w) =>
                w is Container &&
                w.constraints?.maxHeight == 1 &&
                w.decoration is BoxDecoration,
          ),
        );
        expect(divider, findsOneWidget);
        final row = find
            .ancestor(of: find.text(label), matching: find.byType(InkWell))
            .first;
        expect(
          tester.getTopLeft(row).dy - tester.getBottomLeft(divider).dy,
          closeTo(4, .01),
        );
      }

      expect(find.text('Multi-select'), findsOneWidget);
      checkDeleteGroup('Delete plan');
      expect(find.text('Delete plan'), findsOneWidget);
      expect(find.byType(MenuAnchor), findsWidgets);
      expect(find.text('Pin to bottom'), findsNothing);
      await tester.tap(find.text('Delete plan'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Plan to delete: Plan A'), findsOneWidget);
      expect(find.textContaining('its only step'), findsOneWidget);
      expect(find.textContaining('Chat messages will be kept'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cancel-flow-delete')));
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      await toggle(find.text('Plan A'), const ValueKey('flow-plan-g1'), true);
      final segments = find.byType(TaskSegments);
      expect(tester.widget<TaskSegments>(segments).plan.groupId, 'g1');
      expect(
        tester.getTopLeft(segments).dy,
        greaterThan(tester.getBottomLeft(find.text('Plan A')).dy),
      );
      expect(
        tester.getBottomLeft(segments).dy,
        lessThan(tester.getTopLeft(find.text('Step')).dy),
      );
      expect(find.text('Step'), findsOneWidget);
      expect(find.text('Step note'), findsOneWidget);
      expect(
        find.ancestor(
          of: find.text('Step note'),
          matching: find.byType(Scrollable),
        ),
        findsOneWidget,
      );
      checkButtons(5);
      await tester.tap(find.byTooltip('Cancel task'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('cancel-task-cancel')));
      await tester.pumpAndSettle();
      expect(owner.taskPlan.tasks.single.status, 'pending');
      await tester.tap(find.text('Waiting 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Cancel task'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-task-cancel')));
      await tester.pumpAndSettle();
      expect(find.text('Step note'), findsOneWidget);
      expect(find.text('Cancelled · 0/1'), findsOneWidget);
      expect(find.text('Cancelled'), findsOneWidget);
      expect(find.text('Cancelled 1'), findsOneWidget);
      expect(owner.taskPlan.tasks.single.status, 'cancelled');
      await tester.tap(step);
      await tester.pumpAndSettle();
      expect(owner.taskPlan.tasks.single.status, 'pending');
      expect(find.text('Step'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('plan-cancel-g1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-flow-cancel')));
      await tester.pumpAndSettle();
      expect(find.text('Cancelled · 0/1'), findsOneWidget);
      expect(find.text('Step note'), findsOneWidget);
      await tester.tap(step);
      await tester.pumpAndSettle();
      expect(owner.taskPlan.tasks.single.status, 'pending');
      await toggle(find.text('Plan A'), const ValueKey('flow-plan-g1'), false);
      expect(segments, findsNothing);
      expect(find.text('Step'), findsNothing);
      await tester.enterText(find.byType(EditableText).first, 'Plan');
      await showTab(false);
      expect(find.text('Request'), findsOneWidget);
      expect(find.text('Answer 2'), findsNothing);
      expect(find.text('No execution events'), findsOneWidget);
      await tester.tap(
        first,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete task'));
      await tester.pumpAndSettle();
      expect(find.text('Task to delete: Request 2'), findsOneWidget);
      expect(
        find.textContaining('entire conversation summary'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Switch>(
              find.byKey(const ValueKey('delete-record-linked-plans')),
            )
            .value,
        isTrue,
      );
      expect(find.text('Also delete linked plans'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('delete-record-linked-plans')),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Switch>(
              find.byKey(const ValueKey('delete-record-linked-plans')),
            )
            .value,
        isFalse,
      );
      await tester.tap(
        find.byKey(const ValueKey('delete-record-linked-plans')),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Switch>(
              find.byKey(const ValueKey('delete-record-linked-plans')),
            )
            .value,
        isTrue,
      );
      await tester.tap(find.byKey(const ValueKey('cancel-delete-record')));
      await tester.pumpAndSettle();
      expect(owner.messages.length, 6);
      await tester.tap(
        first,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Multi-select'));
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getCenter(second));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete selected'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Tasks to delete (2)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cancel-delete-record')));
      await tester.pumpAndSettle();
      expect(owner.messages.length, 6);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.tap(
        first,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      checkDeleteGroup('Delete task');
      await tester.tap(find.text('Delete task'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('delete-record-linked-plans')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-delete-record')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 200));
      expect(first, findsNothing);
      expect(owner.messages.length, 4);
      final saved = owner.snapshotWorkspaceConversation();
      await tester.pumpWidget(const SizedBox());
      owner.clearConversation();
      owner.restoreWorkspaceConversation(saved);
      expect(
        owner.messages.where((m) => m.id == 'u2' || m.id == 'r2'),
        isEmpty,
      );
      expect(owner.taskPlan.groupId, 'g1');
      owner.editTaskPlan(
        [
          {'op': 'create', 'title': 'Other'},
        ],
        expectedRevision: owner.taskPlan.revision,
        newGroupTitle: 'Plan B',
      );
      final other = owner.taskPlan.groupId;
      expect(other, isNot('g1'));
      expect(owner.viewedPlan.groupId, other);
      final snapshot = owner.snapshotWorkspaceConversation();
      expect(snapshot.containsKey('pinnedPlanGroup'), isFalse);
      owner.clearConversation();
      owner.restoreWorkspaceConversation({
        ...snapshot,
        'pinnedPlanGroup': 'g1',
      });
      expect(owner.viewedPlan.groupId, other);
      await showTab(true);
      await tester.enterText(find.byType(EditableText).first, '');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plan A'));
      await tester.pumpAndSettle();
      expect(owner.viewedPlan.groupId, other);
      for (final (name, status) in [
        ('Blocked old', 'blocked'),
        ('Active', 'running'),
        ('Done latest', 'completed'),
      ]) {
        owner.editTaskPlan(
          [
            {'op': 'create', 'title': 'Work', 'status': status},
          ],
          expectedRevision: owner.taskPlan.revision,
          newGroupTitle: name,
        );
      }
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      double top(String name) => tester.getTopLeft(find.text(name)).dy;
      expect(top('Active'), lessThan(top('Done latest')));
      expect(top('Done latest'), lessThan(top('Blocked old')));
      expect(top('Done latest'), lessThan(top('Plan B')));
      await showTab(false);
      await showTab(true, focus: 'g1');
      expect(find.text('Step'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      expect(owner.messages.length, 4);
    },
  );
  testWidgets('long task details do not multiply the scrollbar range or wheel distance', (
    tester,
  ) async {
    final theme = ThemeProvider();
    final language = LanguageProvider();
    final shell = AppShellProvider();
    final split = SplitViewProvider();
    final scope = await createAssistantTestScope(
      theme: theme,
      language: language,
      shell: shell,
      splitView: split,
    );
    addTearDown(() {
      scope.dispose();
      theme.dispose();
      language.dispose();
      shell.dispose();
      split.dispose();
    });
    final owner = scope.provider;
    await owner.initialized;
    final latest = turn(24);
    owner.restoreDecodedConversation((
      metadata: {},
      messages: [
        for (var n = 1; n < 24; n++) ...turn(n),
        latest.first,
        latest.last.copyWith(
          processEvents: [
            for (var i = 0; i < 64; i++)
              AiProcessEvent(
                type: AiProcessEventType.reasoning,
                elapsed: Duration(seconds: i),
                text: 'Event $i',
              ),
          ],
        ),
      ],
      history: [],
    ));
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(platform: TargetPlatform.windows),
      localizationsDelegates: appLocalizationDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SizedBox(
          width: 360,
          child: WorkspaceTasks(assistant: owner, theme: theme.themeData),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final bar = find.byType(Scrollbar);
    final scroll = tester.widget<Scrollbar>(bar).controller!;
    final initial = scroll.position.maxScrollExtent;
    await tester.tap(find.text('Request 24'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final midExpand = scroll.position.maxScrollExtent;
    await tester.pumpAndSettle();
    final afterExpand = scroll.position.maxScrollExtent;
    expect(midExpand, inExclusiveRange(initial, afterExpand));
    // The expanded card lazily builds event rows inside the outer scroll view.
    expect(find.byKey(const ValueKey(('record-sliver', 'u24'))), findsOneWidget);
    expect(afterExpand - initial, greaterThan(scroll.position.viewportDimension));
    for (var i = 0; i < 3; i++) {
      await tester.sendEventToBinding(PointerScrollEvent(
        kind: PointerDeviceKind.mouse,
        position: tester.getCenter(bar),
        scrollDelta: const Offset(0, 120),
        timeStamp: Duration(milliseconds: 1000 + 20 * i),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    expect(
      scroll.offset,
      closeTo(840, .1),
      reason:
          'Three 20 ms wheel ticks should accelerate per AppScrollBehavior (120 + 360 + 360).',
    );
    scroll.jumpTo(afterExpand - initial - 100);
    await tester.pumpAndSettle();
    final maxAfterMidScroll = scroll.position.maxScrollExtent;
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(scroll.position.extentAfter, closeTo(0, .1));
    expect(scroll.position.maxScrollExtent, closeTo(maxAfterMidScroll, 150));
    expect(find.text('Request 1').hitTestable(), findsOneWidget);
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Request 24'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      scroll.position.maxScrollExtent,
      inExclusiveRange(initial, maxAfterMidScroll + 150),
    );
    await tester.pumpAndSettle();
    expect(scroll.position.maxScrollExtent, closeTo(initial, 1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('mouse drags the scrollbar in records, plans and linked plans', (
    tester,
  ) async {
    final theme = ThemeProvider();
    final language = LanguageProvider();
    final shell = AppShellProvider();
    final split = SplitViewProvider();
    final scope = await createAssistantTestScope(
      theme: theme,
      language: language,
      shell: shell,
      splitView: split,
    );
    addTearDown(() {
      scope.dispose();
      theme.dispose();
      language.dispose();
      shell.dispose();
      split.dispose();
    });
    final owner = scope.provider;
    await owner.initialized;
    Future<void> showTab(bool plansOnly, {String? focus}) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.windows),
          home: Scaffold(
            body: WorkspaceTasks(
              assistant: owner,
              theme: theme.themeData,
              plansOnly: plansOnly,
              focusPlanId: focus,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    owner.restoreDecodedConversation((
      metadata: <String, dynamic>{},
      messages: [
        for (var n = 1; n <= 60; n++) ...[
          // A block of two-line headings enters the viewport during the drag.
          turn(n).first.copyWith(
            content: n >= 30 && n < 50 ? 'Long request $n ' * 16 : 'Request $n',
          ),
          turn(n).last,
        ],
      ],
      history: <Map<String, Object?>>[],
    ));
    for (var n = 1; n <= 20; n++) {
      owner.editTaskPlan(
        [
          {'op': 'create', 'title': 'Item $n'},
        ],
        expectedRevision: owner.taskPlan.revision,
        newGroupTitle: 'Plan $n',
      );
    }
    for (final (plans, focus) in [
      (false, null),
      (true, null),
      (true, owner.taskPlan.groupId),
    ]) {
      await showTab(plans, focus: focus);
      final bar = find.byWidgetPredicate(
        (w) =>
            w is Scrollbar &&
            w.controller?.hasClients == true &&
            w.controller!.position.axis == Axis.vertical &&
            w.controller!.position.maxScrollExtent > 0,
      );
      final controller = tester.widget<Scrollbar>(bar).controller!;
      controller.jumpTo(1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      final start = tester.getTopRight(bar) + const Offset(-3, 24);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: start);
      await tester.pump();
      await mouse.down(start);
      await tester.pump(const Duration(milliseconds: 150));
      for (var step = 0; step < 9; step++) {
        final previous = controller.offset;
        final oldExtent = controller.position.maxScrollExtent;
        await mouse.moveBy(const Offset(0, 20));
        await tester.pump();
        expect(controller.offset, greaterThanOrEqualTo(previous));
        if (!plans) {
          expect(
            (controller.position.maxScrollExtent - oldExtent).abs(),
            lessThan(100),
            reason: 'Entering taller headings must not reprice the whole tail.',
          );
        }
      }
      expect(
        controller.offset,
        greaterThan(10),
        reason: 'plans=$plans focus=$focus',
      );
      await mouse.up();
      await mouse.removePointer();
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(const SizedBox());
  });
}
