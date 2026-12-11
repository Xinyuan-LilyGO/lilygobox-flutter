import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/features/settings/presentation/widgets/content_layout.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('settings trailing control centers beside title and description', (tester) async {
    final themes = ThemeProvider();
    addTearDown(themes.dispose);
    for (final width in [540.0, 280.0]) {
      for (final scale in [1.0, 1.5]) {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: SizedBox(
                width: width,
                child: SettingsField(
                  theme: themes.themeData,
                  title: 'Title',
                  description: 'A longer description that can wrap across multiple lines.',
                  trailing: const SizedBox(key: ValueKey('control'), width: 44, height: 28),
                ),
              ),
            ),
          ),
        ));
        final title = tester.getRect(find.text('Title'));
        final description = tester.getRect(find.text('A longer description that can wrap across multiple lines.'));
        final control = tester.getRect(find.byKey(const ValueKey('control')));
        expect(control.center.dy, closeTo((title.top + description.bottom) / 2, .01));
        expect(control.left, greaterThanOrEqualTo(description.right));
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('flexible trailing control aligns to the right edge', (tester) async {
    final themes = ThemeProvider();
    addTearDown(themes.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 400,
            child: SettingsField(
              theme: themes.themeData,
              title: 'Title',
              description: 'Description',
              trailing: const Flexible(
                child: SizedBox(key: ValueKey('flex-control'), width: 70, height: 28),
              ),
            ),
          ),
        ),
      ),
    ));
    expect(tester.getRect(find.byKey(const ValueKey('flex-control'))).right, 400);
    expect(tester.takeException(), isNull);
  });

  testWidgets('adaptive settings field stacks its control only when narrow', (tester) async {
    final themes = ThemeProvider();
    addTearDown(themes.dispose);
    for (final width in [280.0, 540.0]) {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: SettingsField(
                theme: themes.themeData,
                title: 'Adaptive title',
                description: 'Adaptive description',
                stackTrailingBelowWidth: 400,
                trailing: const SizedBox(key: ValueKey('adaptive-control'), height: 28, width: 80),
              ),
            ),
          ),
        ),
      ));
      final title = tester.getRect(find.text('Adaptive title'));
      final description = tester.getRect(find.text('Adaptive description'));
      final control = tester.getRect(find.byKey(const ValueKey('adaptive-control')));
      if (width < 400) {
        expect(control.top, greaterThanOrEqualTo(description.bottom));
        expect(control.width, width);
      } else {
        expect(control.left, greaterThan(description.right));
        expect(control.center.dy, closeTo((title.top + description.bottom) / 2, .01));
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'settings information cards share compact padding and grow with text',
    (tester) async {
      final themes = ThemeProvider();
      addTearDown(themes.dispose);
      for (final width in [760.0, 360.0]) {
        for (final scale in [1.0, 1.5]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: MediaQuery(
                  data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: SizedBox(
                      width: width,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SettingsSection(
                            theme: themes.themeData,
                            title: 'Copyright',
                            description: 'LilygoBox 2026 LILYGO Corporation',
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          final card = tester.getRect(find.byType(SettingsPanel));
          final title = tester.getRect(find.text('Copyright'));
          final description = tester.getRect(
            find.text('LilygoBox 2026 LILYGO Corporation'),
          );
          expect(title.left - card.left, 16);
          expect(title.top - card.top, 10);
          expect(card.bottom - description.bottom, closeTo(10, .01));
          expect(tester.takeException(), isNull);
        }
      }
    },
  );
}
