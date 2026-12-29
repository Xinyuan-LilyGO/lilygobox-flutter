import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/core/theme/definition.dart';
import 'package:lilygobox/core/theme/material_palette.dart';
import 'package:lilygobox/core/widgets/action_button.dart';
import 'package:lilygobox/core/widgets/dialog_style.dart';
import 'package:lilygobox/core/widgets/menu_item_surface.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final type in ThemeType.values) {
    for (final embedded in [false, true]) {
      testWidgets('dialog actions share style ($type/embedded:$embedded)', (
        tester,
      ) async {
        final theme = MaterialPalette.create(type);
        final surface = theme.isDark
            ? AppDialogStyle.backgroundColor(theme)
            : theme.popupSurfaceColor;
        final actions = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppActionButton(
              key: const ValueKey('secondary'),
              theme: theme,
              label: 'Cancel',
              onPressed: () {},
            ),
            AppActionButton(
              key: const ValueKey('primary'),
              theme: theme,
              label: 'Save',
              primary: true,
              onPressed: () {},
            ),
            AppActionButton.dialog(
              key: const ValueKey('destructive'),
              theme: theme,
              label: 'Delete',
              destructive: true,
              onPressed: () {},
            ),
            AppActionButton.dialog(
              key: const ValueKey('disabled'),
              theme: theme,
              label: 'Disabled',
              onPressed: null,
            ),
          ],
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: embedded
                    ? AppDialogScope(surfaceColor: surface, child: actions)
                    : Dialog(backgroundColor: surface, child: actions),
              ),
            ),
          ),
        );
        MenuItemSurface button(String key) => tester.widget<MenuItemSurface>(
          find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(MenuItemSurface),
          ),
        );
        expect(
          button('secondary').backgroundColor,
          theme.isDark
              ? theme.settingsControlBackgroundColor
              : theme.buttonColorsForSurface(surface).background,
        );
        expect(
          button('disabled').backgroundColor,
          theme.isDark
              ? Color.alphaBlend(
                  theme.materialColors.onSurface.withValues(alpha: .12),
                  surface,
                )
              : theme.selectControlColorForSurface(surface),
        );
        expect(button('primary').backgroundColor, theme.basePrimary);
        for (final key in ['secondary', 'primary', 'destructive']) {
          expect(button(key).borderRadius, BorderRadius.circular(8));
        }
        expect(tester.widget<Text>(find.text('Cancel')).style?.fontSize, 12);
        expect(tester.widget<Text>(find.text('Save')).style?.fontSize, 12);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
