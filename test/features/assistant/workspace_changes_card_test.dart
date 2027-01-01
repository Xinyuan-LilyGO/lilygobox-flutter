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

  testWidgets(
    'MessageChangesCard reorders re-edited files to top, normalizes paths, and resets baseline on full write',
    (tester) async {
      final theme = ThemeProvider();
      addTearDown(theme.dispose);
      final beforeFull = List.generate(10, (i) => 'line $i').join('\n');
      final afterFull = [
        for (var i = 0; i < 9; i++) 'line $i',
        'line 9 updated',
      ].join('\n');
      final message = AiMessage(
        id: 'msg-2',
        role: 'assistant',
        content: 'Updated files.',
        processingSteps: [
          AiProcessingStep(
            name: 'edit_file',
            succeeded: true,
            arguments: const {
              'path': r'D:\proj\first.dart',
              'old_string': 'line 9',
              'new_string': 'line 9 temp',
            },
          ),
          AiProcessingStep(
            name: 'edit_file',
            succeeded: true,
            arguments: const {
              'path': r'D:\proj\second.dart',
              'old_string': 'old',
              'new_string': 'new',
            },
          ),
          // Re-touch first.dart with forward slashes and full write_file content.
          AiProcessingStep(
            name: 'write_file',
            succeeded: true,
            arguments: {
              'path': 'D:/proj/first.dart',
              'expected_content': beforeFull,
              'content': afterFull,
            },
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: MessageChangesCard(
              theme: theme.themeData,
              message: message,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Normalized path deduplicates first.dart -> 2 files total, not 3.
      expect(find.text('2 个文件已修改'), findsOneWidget);
      // Both files have +1 -1 -> total +2 -2 (not +10 from snippet vs full file).
      expect(find.text('+2'), findsOneWidget);
      expect(find.text('-2'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('message-changes-toggle-msg-2')));
      await tester.pumpAndSettle();

      final firstY = tester.getTopLeft(find.text('first.dart')).dy;
      final secondY = tester.getTopLeft(find.text('second.dart')).dy;
      expect(firstY, lessThan(secondY));
    },
  );
}
