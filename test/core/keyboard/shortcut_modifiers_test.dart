/*
 * @Description: 验证全局修饰键规则在 Windows 下屏蔽徽标键误触，并在窗口失焦后清理残留修饰键。
 */

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/core/keyboard/shortcut_modifiers.dart';
import 'package:lilygobox/core/theme/material_palette.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/core/widgets/card_selection.dart';
import 'package:lilygobox/core/widgets/desktop_card_selection.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  tearDown(() {
    AppShortcutModifiers.instance.resetForTesting();
  });

  testWidgets(
    'Windows ignores Meta key for card multi-select and allows Delete',
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    (tester) async {
      final selection = CardSelection<String>()..sync(['a', 'b']);
      final desktopSelection = DesktopCardSelection()..select('a', ['a', 'b']);
      final focus = FocusNode();
      addTearDown(selection.dispose);
      addTearDown(focus.dispose);
      var cardTaps = 0;
      var deletions = 0;
      final theme = MaterialPalette.create(ThemeType.dark);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DesktopCardSelectionRegion(
              focusNode: focus,
              selection: desktopSelection,
              ids: const ['a', 'b'],
              onChanged: () {},
              onDelete: () => deletions++,
              child: SelectableCard<String>(
                selection: selection,
                id: 'a',
                theme: theme,
                child: GestureDetector(
                  onTap: () => cardTaps++,
                  child: const SizedBox(
                    width: 120,
                    height: 40,
                    child: Text('Card A'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      focus.requestFocus();
      await tester.pump();

      // 模拟按下 Windows 键且未收到松开事件（开始菜单抢走焦点后的典型残留态）。
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      expect(AppShortcutModifiers.instance.isPrimaryPressed, isFalse);
      expect(AppShortcutModifiers.instance.isSelectionModifierPressed, isFalse);

      // 点击卡片应执行普通点击，不应意外进入多选。
      await tester.tap(find.text('Card A'));
      await tester.pump();
      expect(selection.active, isFalse);
      expect(cardTaps, 1);

      // 残留 Win 键不应阻止 Delete 删除选中项。
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pump();
      expect(deletions, 1);

      // 真正按住 Ctrl 点击应正常进入多选。
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(AppShortcutModifiers.instance.isSelectionModifierPressed, isTrue);
      await tester.tap(find.byType(SelectableCard<String>));
      await tester.pump();
      expect(selection.active, isTrue);
      expect(selection.selected, {'a'});

      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    },
  );

  testWidgets(
    'window blur suppresses stale Shift/Ctrl until physically down or re-pressed',
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    (tester) async {
      var physicalShift = false;
      var physicalControl = false;
      const channel = MethodChannel('lilygobox/window_focus');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method == 'physicalModifiers') {
          return <String, bool>{
            'control': physicalControl,
            'shift': physicalShift,
            'alt': false,
            'meta': false,
          };
        }
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );

      final selection = CardSelection<String>()..sync(['a']);
      final focus = FocusNode();
      addTearDown(selection.dispose);
      addTearDown(focus.dispose);
      var cardTaps = 0;
      final theme = MaterialPalette.create(ThemeType.light);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Focus(
              focusNode: focus,
              child: SelectableCard<String>(
                selection: selection,
                id: 'a',
                theme: theme,
                child: GestureDetector(
                  onTap: () => cardTaps++,
                  child: const SizedBox(
                    width: 120,
                    height: 40,
                    child: Text('Card A'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      focus.requestFocus();
      await tester.pump();

      // 模拟 Win+Shift+S 截屏时按下 Shift 后窗口立即失焦，未收到 Shift 松开事件。
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(AppShortcutModifiers.instance.isShiftPressed, isTrue);

      AppShortcutModifiers.instance.onWindowFocusChanged(false);
      await tester.pump();
      expect(AppShortcutModifiers.instance.isShiftPressed, isFalse);

      // 切回窗口，原生端确认 Shift 未物理按下，应保持抑制，点击卡片不进入多选。
      physicalShift = false;
      AppShortcutModifiers.instance.onWindowFocusChanged(true);
      await tester.pumpAndSettle();
      expect(AppShortcutModifiers.instance.isShiftPressed, isFalse);

      await tester.tap(find.text('Card A'));
      await tester.pump();
      expect(selection.active, isFalse);
      expect(cardTaps, 1);

      // 若用户切回窗口时确实仍按着 Shift，应恢复 Shift 状态。
      physicalShift = true;
      AppShortcutModifiers.instance.onWindowFocusChanged(true);
      await tester.pumpAndSettle();
      expect(AppShortcutModifiers.instance.isShiftPressed, isTrue);

      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(AppShortcutModifiers.instance.isShiftPressed, isFalse);
    },
  );

  testWidgets(
    'macOS still treats Meta as primary shortcut modifier',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      expect(AppShortcutModifiers.instance.isPrimaryPressed, isTrue);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    },
  );
}
