import 'dart:typed_data';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/delegates.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/core/widgets/app_scroll_behavior.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/chat_composer.dart';
import 'package:lilygobox/generated/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

import 'assistant_test_scope.dart';

class _FakeFileSelectorPlatform extends FileSelectorPlatform {
  _FakeFileSelectorPlatform({
    this.files = const [],
    this.directories = const [],
  });

  final List<XFile> files;
  final List<String> directories;

  @override
  Future<List<XFile>> openFiles({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async => files;

  @override
  Future<List<String>> getDirectoryPaths({
    String? initialDirectory,
    String? confirmButtonText,
  }) async => directories;
}

void main() {
  testWidgets(
    'attach menu inserts selected folder paths and splits files from images',
    (tester) async {
      final originalPlatform = FileSelectorPlatform.instance;
      final fakePlatform = _FakeFileSelectorPlatform(
        directories: const [r'C:\workspace\docs', r'C:\workspace\assets'],
        files: [
          XFile.fromData(
            Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]),
            name: 'shot.png',
            path: r'C:\workspace\shot.png',
          ),
          XFile(r'C:\workspace\icon_music.svg', name: 'icon_music.svg'),
        ],
      );
      FileSelectorPlatform.instance = fakePlatform;
      addTearDown(() => FileSelectorPlatform.instance = originalPlatform);

      final theme = ThemeProvider();
      final language = LanguageProvider();
      final shell = AppShellProvider();
      final split = SplitViewProvider();
      final scope = await createAssistantTestScope(
        theme: theme,
        language: language,
        shell: shell,
        splitView: split,
        client: MockClient((_) async => http.Response('', 200)),
      );
      final input = TextEditingController(text: 'Check');
      final focus = FocusNode();
      final scroll = ScrollController();
      var attachments = <AiImageAttachment>[];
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

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          scrollBehavior: const AppScrollBehavior(),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                width: 820,
                child: ChatComposer(
                  input: input,
                  focusNode: focus,
                  scrollController: scroll,
                  theme: theme.themeData,
                  assistant: scope.provider,
                  ready: true,
                  onSend: (_) {},
                  attachments: attachments,
                  onAttachmentsChanged: (next) => attachments = next,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('ai-attach-file-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ai-attach-menu')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('ai-attach-files-option')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ai-attach-folders-option')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('ai-attach-folders-option')));
      await tester.pumpAndSettle();
      expect(
        input.text,
        'Check\n'
        r'C:\workspace\docs'
        '\n'
        r'C:\workspace\assets',
      );
      expect(attachments, isEmpty);

      await tester.tap(find.byKey(const ValueKey('ai-attach-file-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ai-attach-files-option')));
      await tester.pumpAndSettle();

      expect(attachments.map((item) => item.name), ['shot.png']);
      expect(
        input.text,
        'Check\n'
        r'C:\workspace\docs'
        '\n'
        r'C:\workspace\assets'
        ' '
        r'C:\workspace\icon_music.svg',
      );
    },
  );
}
