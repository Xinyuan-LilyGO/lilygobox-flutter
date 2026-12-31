import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/delegates.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/core/widgets/action_button.dart';
import 'package:lilygobox/core/widgets/app_scroll_behavior.dart';
import 'package:lilygobox/core/widgets/confirmation_dialog.dart';
import 'package:lilygobox/core/widgets/desktop_card_selection.dart';
import 'package:lilygobox/core/widgets/dialog_style.dart';
import 'package:lilygobox/core/widgets/menu_item_surface.dart';
import 'package:lilygobox/core/widgets/settings/search_field.dart';
import 'package:lilygobox/core/widgets/settings/select.dart';
import 'package:lilygobox/features/assistant/data/agent_storage.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/recycle_bin_dialog.dart';
import 'package:lilygobox/features/assistant/state/agent_workspace_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'assistant_test_scope.dart';

class _GatedStorage extends AgentStorage {
  _GatedStorage() : super(path: ':memory:');

  Completer<void>? deletion;
  Completer<void>? workflowSave;
  Completer<void>? workflowSaveStarted;

  @override
  Future<Object?> request(
    String operation, [
    Map<String, Object?> args = const {},
  ]) async {
    if (operation == 'commitRecycle') await deletion?.future;
    if (operation == 'saveWorkflow') {
      if (workflowSaveStarted case final started? when !started.isCompleted) {
        started.complete();
      }
      await workflowSave?.future;
    }
    return super.request(operation, args);
  }
}

void main() {
  for (final compact in [false, true]) {
    testWidgets(
      compact
          ? 'small recycle dialog supports batch selection at 1.5 text scale'
          : 'recycle settings, search and cards share one scroll area',
      (tester) async {
        tester.view.physicalSize = compact
            ? const Size(420, 620)
            : const Size(1200, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final theme = ThemeProvider()
          ..setTheme(compact ? ThemeType.dark : ThemeType.light);
        final language = LanguageProvider();
        final shell = AppShellProvider();
        final split = SplitViewProvider();
        final storage = _GatedStorage();
        late AssistantTestScope scope;
        late AiWorkspaceProvider workspace;
        await tester.runAsync(() async {
          scope = await createAssistantTestScope(
            theme: theme,
            language: language,
            shell: shell,
            splitView: split,
            storage: storage,
          );
          await scope.provider.initialized;
          await scope.provider.saveService(
            name: 'Test service',
            protocol: AiApiProtocol.openAiChatCompletions,
            baseUrl: 'https://example.test/v1',
            models: ['test-model'],
            apiKey: 'test-key',
          );
          workspace = AiWorkspaceProvider(scope.provider);
          await workspace.initialized;
          final ids = <String>[];
          for (var i = 0; i < 12; i++) {
            final agent = await workspace.create(
              title: 'Recycled agent $i',
              task: 'A retained conversation',
              kind: AiWorkspaceKind.primary,
              startImmediately: false,
            );
            ids.add(agent.id);
          }
          workspace.removeMany(ids);
          await workspace.flush();
        });
        addTearDown(() async {
          await tester.runAsync(() async {
            await workspace.flush();
            workspace.dispose();
            scope.dispose();
            await storage.close();
          });
          theme.dispose();
          language.dispose();
          shell.dispose();
          split.dispose();
        });
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: workspace,
            child: MaterialApp(
              theme: ThemeData(
                platform: TargetPlatform.windows,
                scrollbarTheme: const ScrollbarThemeData(
                  crossAxisMargin: AppScrollBehavior.scrollbarEdgeInset,
                  mainAxisMargin: AppScrollBehavior.scrollbarEdgeInset,
                ),
              ),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(compact ? 1.5 : 1)),
                child: child!,
              ),
              locale: const Locale('en'),
              supportedLocales: const [Locale('en'), Locale('zh')],
              localizationsDelegates: appLocalizationDelegates,
              scrollBehavior: const AppScrollBehavior(),
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () =>
                        showAgentRecycleBin(context, theme.themeData),
                    child: const Text('Open bin'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open bin'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<SettingSelect<int>>(find.byType(SettingSelect<int>))
              .surfaceColor,
          AppDialogStyle.backgroundColor(theme.themeData),
        );
        final list = find.byKey(const ValueKey('recycle-agent-list-scroll'));
        final scrollable = find.descendant(
          of: find.byType(AppDialog),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          ),
        );
        expect(scrollable, findsOneWidget);
        final position = tester.state<ScrollableState>(scrollable).position;
        final title = find.text('Recycle bin').first;
        final titleRect = tester.getRect(title);
        final search = find.byType(SettingSearchField);
        final close = find.text('Close');
        final dialogSurface = find
            .descendant(
              of: find.byType(AppDialog),
              matching: find.byType(Material),
            )
            .first;
        final dialogSize = tester.getSize(dialogSurface);
        final searchRect = tester.getRect(search);
        final closeRect = tester.getRect(close);
        final listSize = tester.getSize(list);
        expect(dialogSize.height, lessThan(compact ? 620 : 800));
        expect(tester.widget<ScrollView>(list).primary, isFalse);
        expect(tester.getRect(list).top, greaterThan(titleRect.bottom));
        expect(tester.getRect(list).bottom, lessThan(closeRect.top));
        expect(
          find.descendant(of: list, matching: find.byType(Scrollbar)),
          findsOneWidget,
        );
        expect(position.maxScrollExtent, greaterThan(0));
        if (!compact) {
          // 即使窗口很高，系统输入区也可能把弹窗压到只剩一张卡片的高度。
          addTearDown(tester.view.resetViewInsets);
          tester.view.viewInsets = const FakeViewPadding(bottom: 540);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(close.hitTestable(), findsOneWidget);
          final shortSearch = tester.getRect(search);
          final shortClose = tester.getRect(close);
          final shortTitle = tester.getRect(title);
          final shortBody = tester.getRect(list);
          expect(shortBody.height, lessThan(listSize.height));
          await tester.drag(list, const Offset(0, -90));
          await tester.pumpAndSettle();
          expect(position.pixels, greaterThan(0));
          expect(
            tester.getRect(search).top,
            closeTo(shortSearch.top - position.pixels, .01),
          );
          final first = workspace.recycledAgents.first;
          final firstCard = find.byKey(
            ValueKey('recycle-agent-card-${first.id}'),
          );
          position.jumpTo(0);
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            firstCard,
            60,
            scrollable: scrollable,
          );
          await tester.pumpAndSettle();
          expect(
            tester.getTopLeft(firstCard).dy,
            closeTo(tester.getBottomLeft(search).dy + 8, .01),
          );
          expect(search.hitTestable(), findsOneWidget);
          expect(
            tester.getTopLeft(search).dy,
            closeTo(tester.getTopLeft(list).dy + 4, .01),
          );
          expect(tester.getRect(title), shortTitle);
          expect(tester.getRect(close), shortClose);
          position.jumpTo(0);
          tester.view.resetViewInsets();
          await tester.pumpAndSettle();
        } else {
          await tester.ensureVisible(find.byType(SettingSelect<int>));
          await tester.pumpAndSettle();
          expect(find.byType(SettingSelect<int>).hitTestable(), findsOneWidget);
        }
        final last = workspace.recycledAgents.last;
        final lastCard = find.byKey(ValueKey('recycle-agent-card-${last.id}'));
        final confirmation = find.byKey(
          const ValueKey('confirm-recycle-restore'),
        );
        final cancelRestore = find.byKey(
          const ValueKey('cancel-recycle-restore'),
        );
        final lastTitle = find.text(last.title);
        await tester.scrollUntilVisible(lastTitle, 220, scrollable: scrollable);
        await tester.pumpAndSettle();
        expect(lastTitle.hitTestable(), findsOneWidget);
        final restore = find.descendant(
          of: lastCard,
          matching: find.widgetWithText(AppActionButton, 'Restore'),
        );
        await tester.ensureVisible(restore);
        await tester.pumpAndSettle();
        expect(restore.hitTestable(), findsOneWidget);
        expect(tester.widget<AppActionButton>(restore).onPressed, isNotNull);
        final barPaint = find.descendant(
          of: list,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint &&
                widget.foregroundPainter is ScrollbarPainter,
          ),
        );
        final painter =
            tester.widget<CustomPaint>(barPaint).foregroundPainter!
                as ScrollbarPainter;
        expect(painter.thickness, 8);
        expect(painter.crossAxisMargin, 6);
        expect(painter.mainAxisMargin, 6);
        expect(
          tester.getRect(lastCard).right,
          lessThan(tester.getRect(barPaint).right - 6 - painter.thickness),
        );
        final restoreSurface = tester.widget<MenuItemSurface>(
          find.descendant(of: restore, matching: find.byType(MenuItemSurface)),
        );
        final cardLuminance = theme.themeData
            .adaptiveColor(
              dark: theme.themeData.secondary,
              light: theme.themeData.card,
            )
            .computeLuminance();
        final dialogBgLuminance = AppDialogStyle.backgroundColor(
          theme.themeData,
        ).computeLuminance();
        final dialogButtonLuminance = AppDialogStyle.neutralButtonColor(
          theme.themeData,
          AppDialogStyle.backgroundColor(theme.themeData),
        ).computeLuminance();
        expect(
          (restoreSurface.backgroundColor!.computeLuminance() - cardLuminance)
              .abs(),
          greaterThan(0.02),
        );
        expect(
          (dialogButtonLuminance - dialogBgLuminance).abs(),
          greaterThan(0.02),
        );
        expect(tester.getSize(list), listSize);
        expect(tester.getSize(dialogSurface), dialogSize);
        expect(search.hitTestable(), findsOneWidget);
        expect(
          tester.getTopLeft(search).dy,
          closeTo(tester.getTopLeft(list).dy + 4, .01),
        );
        expect(tester.getRect(title), titleRect);
        expect(tester.getRect(close), closeRect);
        expect(tester.takeException(), isNull);
        final beforeFocus = position.pixels;
        await tester.tap(search);
        await tester.pumpAndSettle();
        expect(position.pixels, closeTo(beforeFocus, .01));
        expect(lastTitle.hitTestable(), findsOneWidget);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        final ordered = workspace.recycledAgents.toList();
        final bin = tester.element(find.byType(AppDialog));
        final region = tester.widget<DesktopCardSelectionRegion>(
          find.byType(DesktopCardSelectionRegion),
        );
        Future<void> tapCard(int index) async {
          final title = find.text(ordered[index].title);
          // 搜索栏吸顶后始终可见，显式回到列表起点再向下定位。
          position.jumpTo(0);
          await tester.pumpAndSettle();
          while (title.evaluate().isEmpty && position.extentAfter > 0) {
            position.pointerScroll(position.viewportDimension / 2);
            await tester.pumpAndSettle();
          }
          await tester.ensureVisible(title);
          await tester.pumpAndSettle();
          await tester.tapAt(tester.getCenter(title));
          await tester.pumpAndSettle();
        }

        await tapCard(0);
        expect(region.selection.selected, isEmpty);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tapCard(0);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        expect(
          tester.takeException(),
          isNull,
          reason: 'batch actions fit in a small scaled dialog',
        );
        expect(region.selection.selected, {ordered[0].id});
        await tester.ensureVisible(search);
        await tester.pumpAndSettle();
        await tester.tap(search);
        await tester.pump();
        expect(region.selection.selected, {
          ordered[0].id,
        }, reason: 'focusing search preserves card selection');
        expect(tester.getSize(dialogSurface).width, dialogSize.width);
        final restoreRect = tester.getRect(
          find.byKey(const ValueKey('recycle-restore-selected')),
        );
        final deleteRect = tester.getRect(
          find.byKey(const ValueKey('recycle-delete-selected')),
        );
        expect(restoreRect.top, greaterThan(tester.getRect(search).bottom));
        expect(deleteRect.center.dy, closeTo(restoreRect.center.dy, 1));

        final firstCard = find.byKey(
          ValueKey('recycle-agent-card-${ordered[0].id}'),
        );
        BoxBorder? cardBorder() =>
            (tester.widget<AnimatedContainer>(firstCard).decoration
                    as BoxDecoration)
                .border;
        expect(
          cardBorder(),
          Border.all(color: theme.themeData.basePrimary, width: 1),
        );
        await tester.tap(find.text('Recycle bin').first);
        await tester.pumpAndSettle();
        expect(region.selection.selected, isEmpty);
        expect(cardBorder(), Border.all(color: Colors.transparent, width: 1));
        final firstTitle = find.text(ordered.first.title);
        await tester.ensureVisible(firstTitle);
        await tester.pumpAndSettle();
        final firstCardRect = tester.getRect(firstCard);
        final listRect = tester.getRect(list);
        expect(firstCardRect.left, closeTo(searchRect.left, .01));
        expect(firstCardRect.right, closeTo(searchRect.right, .01));
        expect(listRect.right - firstCardRect.right, closeTo(24, .01));
        await tester.tap(firstTitle, buttons: kSecondaryMouseButton);
        await tester.pumpAndSettle();
        expect(region.selection.selected, isEmpty);
        await tester.tap(find.text('Select all'));
        await tester.pumpAndSettle();
        expect(
          region.selection.selected,
          ordered.map((entry) => entry.id).toSet(),
        );
        await tester.tap(firstTitle, buttons: kSecondaryMouseButton);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Deselect'));
        await tester.pumpAndSettle();
        expect(
          region.selection.selected,
          ordered.skip(1).map((entry) => entry.id).toSet(),
        );
        await tapCard(0);
        expect(region.selection.selected, {ordered[0].id});
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(region.selection.selected, isEmpty);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tapCard(0);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tapCard(2);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        expect(region.selection.selected, {
          ordered[0].id,
          ordered[1].id,
          ordered[2].id,
        });
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tapCard(1);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        expect(region.selection.selected, {ordered[0].id, ordered[2].id});
        await tester.sendKeyEvent(LogicalKeyboardKey.delete);
        await tester.pumpAndSettle();
        final deleteConfirmation = find.byKey(
          const ValueKey('confirm-recycle-delete'),
        );
        expect(deleteConfirmation, findsOneWidget);
        expect(
          tester.widget<AppActionButton>(deleteConfirmation).destructive,
          isTrue,
        );
        await tester.tap(find.byKey(const ValueKey('cancel-recycle-delete')));
        await tester.pumpAndSettle();
        expect(workspace.recycledAgents, hasLength(12));
        expect(region.selection.selected, {ordered[0].id, ordered[2].id});
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(region.selection.selected, isEmpty);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tapCard(0);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        expect(region.selection.selected, {ordered[0].id});
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        expect(region.selection.selected, hasLength(12));
        await tester.ensureVisible(search);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Recycled agent');
        await tester.pumpAndSettle();
        expect(region.selection.selected, hasLength(12));
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();
        expect(region.selection.selected, hasLength(12));
        expect(workspace.recycledAgents, hasLength(12));
        await tester.tap(find.byTooltip('Clear search'));
        await tester.pumpAndSettle();
        expect(
          region.selection.selected,
          hasLength(12),
          reason: 'clearing search with its button preserves selection',
        );
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty,
        );

        await tapCard(0);
        expect(region.selection.selected, {ordered[0].id});
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(region.selection.selected, isEmpty);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tapCard(0);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        expect(find.text('Delete permanently'), findsNothing);
        await tester.tap(find.text(ordered.first.title), buttons: kSecondaryMouseButton);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Multi-select'));
        await tester.pumpAndSettle();
        expect(find.text('Delete permanently (1)'), findsOneWidget);
        await tapCard(1);
        expect(find.text('Delete permanently (2)'), findsOneWidget);
        await tester.ensureVisible(find.byTooltip('Delete permanently'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Delete permanently'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('cancel-recycle-delete')));
        await tester.pumpAndSettle();
        expect(find.text('Delete permanently (2)'), findsOneWidget);
        await tester.tap(find.byTooltip('Restore selected'));
        await tester.pumpAndSettle();
        expect(confirmation, findsNothing);
        Future<void> settleRecycleCount(int count) async {
          for (var attempt = 0; attempt < 100; attempt++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)),
            );
            await tester.pump(const Duration(milliseconds: 100));
            if (workspace.recycledAgents.length == count &&
                !workspace.recycleBusy) {
              return;
            }
          }
        }

        await settleRecycleCount(10);
        await tester.pumpAndSettle();
        expect(
          workspace.recycleBusy,
          isFalse,
          reason: 'batch restore finished its storage write',
        );
        expect(workspace.recycledAgents, hasLength(10));
        expect(workspace.find(ordered[0].id), isNotNull);
        expect(workspace.find(ordered[1].id), isNotNull);
        expect(tester.element(find.byType(AppDialog)), same(bin));
        expect(region.selection.selected, isEmpty);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tapCard(2);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tapCard(3);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.ensureVisible(
          find.byKey(const ValueKey('recycle-delete-selected')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('recycle-delete-selected')));
        await tester.pumpAndSettle();
        expect(region.selection.selected, {ordered[2].id, ordered[3].id});
        await tester.tap(find.byKey(const ValueKey('confirm-recycle-delete')));
        await settleRecycleCount(8);
        await tester.pumpAndSettle();
        expect(workspace.recycledAgents, hasLength(8));
        expect(
          workspace.recycledAgents.any(
            (entry) => entry.id == ordered[2].id || entry.id == ordered[3].id,
          ),
          isFalse,
        );
        expect(region.selection.selected, isEmpty);
        await tester.ensureVisible(search);
        await tester.enterText(find.byType(TextField), 'No results for this');
        await tester.pumpAndSettle();
        final restoreAll = find.byKey(const ValueKey('recycle-restore-all'));
        final emptyAll = find.byKey(const ValueKey('recycle-empty-all'));
        await tester.ensureVisible(restoreAll);
        await tester.pumpAndSettle();
        expect(
          tester.getRect(restoreAll).right,
          lessThan(tester.getRect(emptyAll).left),
        );
        expect(find.text('Restore all'), findsOneWidget);
        expect(find.text('Empty all'), findsOneWidget);
        await tester.tap(emptyAll);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('confirm-recycle-empty')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('cancel-recycle-empty')));
        await tester.pumpAndSettle();
        expect(workspace.recycledAgents, hasLength(8));
        await tester.ensureVisible(restoreAll);
        await tester.pumpAndSettle();
        await tester.tap(restoreAll);
        await tester.pumpAndSettle();
        expect(
          find.text('Restore all 8 agents in the recycle bin?'),
          findsOneWidget,
        );
        expect(workspace.recycledAgents, hasLength(8));
        await tester.tapAt(const Offset(2, 2));
        await tester.pumpAndSettle();
        expect(confirmation, findsNothing);
        expect(workspace.recycledAgents, hasLength(8));
        await tester.ensureVisible(restoreAll);
        await tester.pumpAndSettle();
        await tester.tap(restoreAll);
        await tester.pumpAndSettle();
        await tester.tap(confirmation);
        await tester.pumpAndSettle();
        expect(cancelRestore, findsNothing);
        expect(find.byType(LinearProgressIndicator), findsNothing);
        await settleRecycleCount(0);
        await tester.pumpAndSettle();
        expect(workspace.recycledAgents, isEmpty);
        expect(workspace.sessions, hasLength(10));
        expect(tester.element(find.byType(AppDialog)), same(bin));
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'No results for this',
        );
        expect(tester.widget<AppActionButton>(restoreAll).onPressed, isNull);
        expect(tester.widget<AppActionButton>(emptyAll).onPressed, isNull);
        expect(tester.takeException(), isNull);
        await tester.tap(close);
        await tester.pumpAndSettle();
        expect(find.byType(AppDialog), findsNothing);
        workspace.removeMany(workspace.sessions.map((session) => session.id));
        await tester.tap(find.text('Open bin'));
        await tester.pumpAndSettle();
        final entry = workspace.recycledAgents.first;
        final entryTitle = find.text(entry.title);
        await tester.scrollUntilVisible(
          entryTitle,
          120,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
        await tester.tap(entryTitle, buttons: kSecondaryMouseButton);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('recycle-restore-${entry.id}')));
        await tester.pumpAndSettle();
        expect(confirmation, findsNothing);
        await settleRecycleCount(9);
        await tester.pumpAndSettle();
        expect(workspace.recycledAgents, hasLength(9));
        expect(workspace.find(entry.id), isNotNull);
        await tester.ensureVisible(emptyAll);
        await tester.pumpAndSettle();
        await tester.tap(emptyAll);
        await tester.pumpAndSettle();
        storage.deletion = Completer<void>();
        try {
          await tester.tap(find.byKey(const ValueKey('confirm-recycle-empty')));
          await tester.pumpAndSettle();
          for (
            var attempt = 0;
            attempt < 50 && !workspace.recycleBusy;
            attempt++
          ) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)),
            );
            await tester.pump();
          }
          expect(workspace.recycleBusy, isTrue);
          await tester.tap(close);
          await tester.pumpAndSettle();
          expect(find.byType(AppDialog), findsNothing);
          expect(workspace.recycledAgents, hasLength(9));
        } finally {
          storage.deletion!.complete();
        }
        await settleRecycleCount(0);
        expect(workspace.recycledAgents, isEmpty);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
