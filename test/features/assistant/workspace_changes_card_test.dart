import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/core/l10n/delegates.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/workspace_changes.dart';
import 'package:lilygobox/generated/l10n/app_localizations.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final (locale, summary, reviewLabel) in [
    ('zh', '1 个文件已修改', '审阅'),
    ('en', '1 file changed', 'Review'),
  ]) {
    testWidgets(
      'MessageChangesCard places chevron before summary and localizes $reviewLabel ($locale)',
      (tester) async {
        final theme = ThemeProvider();
        addTearDown(theme.dispose);
        WorkspaceOpenReview? dispatched;
        final message = AiMessage(
          id: 'msg-1',
          role: 'assistant',
          content: 'Updated file.',
          processingSteps: [
            AiProcessingStep(
              name: 'edit_file',
              succeeded: true,
              arguments: const {
                'path': 'lib/example.dart',
                'old_string': 'a',
                'new_string': 'b\nc',
              },
            ),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(locale),
            localizationsDelegates: appLocalizationDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: NotificationListener<WorkspaceOpenReview>(
                onNotification: (notification) {
                  dispatched = notification;
                  return true;
                },
                child: MessageChangesCard(
                  theme: theme.themeData,
                  message: message,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final toggle = find.byKey(const ValueKey('message-changes-toggle-msg-1'));
        final chevron = find.descendant(
          of: toggle,
          matching: find.byIcon(Symbols.chevron_right_rounded),
        );
        final title = find.descendant(of: toggle, matching: find.text(summary));
        expect(chevron, findsOneWidget);
        expect(title, findsOneWidget);
        expect(tester.getSize(toggle).height, greaterThanOrEqualTo(26));
        expect(tester.getTopLeft(chevron).dx, lessThan(tester.getTopLeft(title).dx));

        final reviewButton = find.byKey(const ValueKey('message-review-msg-1'));
        expect(
          find.descendant(of: reviewButton, matching: find.text(reviewLabel)),
          findsOneWidget,
        );

        await tester.tap(reviewButton);
        await tester.pump();
        expect(dispatched?.messageId, 'msg-1');
      },
    );
  }
}
