import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/delegates.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/material_palette.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/chat_workspace.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/task_flow_dialog.dart';
import 'package:lilygobox/generated/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

import 'assistant_test_scope.dart';

void main() {
  testWidgets(
    'workspace refocuses the same plan and clears manual navigation',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1500, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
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
      owner.editTaskPlan(
        [
          {'op': 'create', 'title': 'Step'},
        ],
        newGroupTitle: 'Plan A',
        expectedRevision: 0,
      );
      Future<void> render({bool active = true}) => tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: TickerMode(
              enabled: active,
              child: ChatWorkspace(
                assistant: owner,
                theme: theme.themeData,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      await render();
      Future<void> tap(String key) async {
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
      }

      WorkspaceTasks tasks() =>
          tester.widget<WorkspaceTasks>(find.byType(WorkspaceTasks));
      await tap('workspace-open');
      expect(tasks().plansOnly, isFalse);
      final indicator = find.byKey(const ValueKey('workspace-tab-indicator'));
      final surface =
          tester.widget<DecoratedBox>(indicator).decoration as BoxDecoration;
      expect(
        surface.color,
        theme.themeData.adaptiveColor(
          dark: theme.themeData.primary,
          light: theme.themeData.popupSurfaceColor,
        ),
      );
      Rect tab(int i) =>
          tester.getRect(find.byKey(ValueKey('workspace-tab-$i')));
      for (final mode in [ThemeType.dark, ThemeType.light]) {
        await render(active: false);
        theme.setTheme(mode);
        await render(active: false);
        await tester.pump(const Duration(seconds: 1));
        await render();
        for (final i in [2, 3, 0, 1]) {
          final text = find.descendant(
            of: find.byKey(ValueKey('workspace-tab-$i')),
            matching: find.byType(Text),
          );
          expect(
            DefaultTextStyle.of(tester.element(text)).style.color,
            i == 2
                ? theme.themeData.textColorPrimary
                : theme.themeData.textColorSecondary,
          );
        }
        expect(
          (tester.widget<DecoratedBox>(indicator).decoration as BoxDecoration)
              .color,
          theme.themeData.adaptiveColor(
            dark: theme.themeData.primary,
            light: theme.themeData.popupSurfaceColor,
          ),
        );
      }
      final from = tab(2), to = tab(3);
      expect(tester.getRect(indicator), from);
      final target = find.byKey(const ValueKey('workspace-tab-3'));
      final ink = tester.widget<InkWell>(
        find.descendant(of: target, matching: find.byType(InkWell)),
      );
      expect(ink.highlightColor, Colors.transparent);
      expect(ink.splashColor, Colors.transparent);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(to.center);
      await tester.pumpAndSettle();
      final label = find.descendant(of: target, matching: find.byType(Text));
      expect(
        DefaultTextStyle.of(tester.element(label)).style.color,
        theme.themeData.textColorPrimary,
      );
      expect(tester.getRect(indicator), from);
      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle();
      expect(
        DefaultTextStyle.of(tester.element(label)).style.color,
        theme.themeData.textColorSecondary,
      );
      tasks().onOpenPlan!('g1');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final pages = find.byType(WorkspaceTasks);
      expect(pages, findsNWidgets(2));
      for (final page in [pages.first, pages.last]) {
        final fade = find
            .ancestor(of: page, matching: find.byType(FadeTransition))
            .first;
        expect(
          tester.widget<FadeTransition>(fade).opacity.value,
          closeTo(.5, .01),
        );
      }
      expect(
        tester.getRect(indicator).left,
        inExclusiveRange(from.left, to.left),
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(indicator), to);
      await tester.pumpAndSettle();
      expect(tasks().plansOnly, isTrue);
      expect(tasks().focusPlanId, 'g1');
      final first = tester.element(find.byType(WorkspaceTasks));
      tasks().onOpenPlan!('g1');
      await tester.pumpAndSettle();
      expect(tasks().focusPlanId, 'g1');
      expect(tester.element(find.byType(WorkspaceTasks)), isNot(same(first)));
      await tap('workspace-tab-2');
      expect(tasks().focusPlanId, isNull);
      await tap('workspace-tab-3');
      expect(tasks().plansOnly, isTrue);
      expect(tasks().focusPlanId, isNull);
      await tester.binding.setSurfaceSize(const Size(840, 900));
      await tester.pumpAndSettle();
      final maximize = tester.getTopLeft(
        find.byKey(const ValueKey('workspace-maximize')),
      );
      expect(tab(1).right, lessThanOrEqualTo(maximize.dx - 6));
      expect(
        tab(2).left,
        greaterThanOrEqualTo(
          tester.getTopLeft(find.byKey(const ValueKey('workspace-panel'))).dx,
        ),
      );
      for (final mode in [ThemeType.dark, ThemeType.light]) {
        await render(active: false);
        theme.setTheme(mode);
        await render(active: false);
        await tester.pump(const Duration(seconds: 1));
        await render();
        final waiting = find.byKey(const ValueKey('task-filter-2'));
        final box = find
            .descendant(of: waiting, matching: find.byType(DecoratedBox))
            .first;
        final colors = theme.themeData;
        expect(
          (tester.widget<DecoratedBox>(box).decoration as BoxDecoration).color,
          colors.adaptiveColor(
            dark: colors.secondary,
            light: colors.popupSurfaceColor,
          ),
        );
        final text = find.descendant(of: waiting, matching: find.byType(Text));
        expect(
          DefaultTextStyle.of(tester.element(text)).style.color,
          colors.textColorSecondary,
        );
      }
    },
  );
}
