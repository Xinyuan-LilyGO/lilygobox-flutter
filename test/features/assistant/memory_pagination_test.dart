import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/delegates.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/core/widgets/app_scroll_behavior.dart';
import 'package:lilygobox/core/widgets/desktop_card_selection.dart';
import 'package:lilygobox/features/assistant/data/agent_storage.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/storage_content.dart';
import 'package:lilygobox/features/assistant/state/agent_workspace_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'assistant_test_scope.dart';

class _PagedStorage extends AgentStorage {
  _PagedStorage() : super(path: ':memory:');

  final reads = <(String, int)>[];
  final append = Completer<void>();
  final rows = List.generate(51, (i) => {'id': 'm$i', 'content': 'Fact $i'});

  @override
  Future<List<Map<String, Object?>>> memories(
    String owner, {
    String query = '',
    int? limit,
    int offset = 0,
  }) async {
    reads.add((query, offset));
    // 只挂起首次追加；失败后的任何重读都会立即返回，便于发现自动重试。
    if (offset > 0 && !append.isCompleted) await append.future;
    return rows
        .where((row) => row['content']!.contains(query))
        .skip(offset)
        .take(limit ?? rows.length)
        .toList();
  }
}

void main() {
  final list = find.byKey(const ValueKey('storage-memory-list-scroll'));
  final retry = find.byKey(const ValueKey('storage-memory-retry'));
  final firstPage = List.generate(50, (i) => 'm$i');
  DesktopCardSelectionRegion region(WidgetTester tester) =>
      tester.widget<DesktopCardSelectionRegion>(
        find.byType(DesktopCardSelectionRegion),
      );

  Future<void> pumpRead(WidgetTester tester) async {
    await tester.pump();
    // 工作区在 runAsync 中初始化，先派发等待其就绪的微任务，不能等在途动画结束。
    await tester.runAsync(() => Future<void>.value());
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> scrollNearEnd(WidgetTester tester, double gap) async {
    final position = tester.widget<ScrollView>(list).controller!.position;
    position.jumpTo(position.maxScrollExtent - gap);
    await pumpRead(tester);
  }

  Future<_PagedStorage> openMemories(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final theme = ThemeProvider();
    final language = LanguageProvider();
    final shell = AppShellProvider();
    final split = SplitViewProvider();
    final storage = _PagedStorage();
    late AssistantTestScope scope;
    late AiWorkspaceProvider workspace;
    late String owner;
    await tester.runAsync(() async {
      scope = await createAssistantTestScope(
        theme: theme,
        language: language,
        shell: shell,
        splitView: split,
        storage: storage,
      );
      workspace = AiWorkspaceProvider(scope.provider);
      await workspace.initialized;
      await scope.provider.saveService(
        name: 'Test service',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['test-model'],
        apiKey: 'test-key',
      );
      owner = (await workspace.create(
        title: 'Memories',
        task: 'Remember facts',
        kind: AiWorkspaceKind.primary,
        startImmediately: false,
      )).id;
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
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationDelegates,
          scrollBehavior: const AppScrollBehavior(),
          home: const Scaffold(),
        ),
      ),
    );
    final context = tester.element(find.byType(Scaffold));
    unawaited(showAgentStorage(context, theme.themeData, owner));
    await pumpRead(tester);
    await tester.pumpAndSettle();
    expect(storage.reads, [('', 0)]);
    expect(region(tester).ids, firstPage);
    return storage;
  }

  testWidgets('near the end memories append once despite repeated scrolling', (
    tester,
  ) async {
    final storage = await openMemories(tester);
    await scrollNearEnd(tester, 48);
    expect(storage.reads, [('', 0), ('', 50)]);
    expect(find.text('Loading long-term memories…'), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
    await scrollNearEnd(tester, 0);
    await scrollNearEnd(tester, 48);
    expect(storage.reads, hasLength(2));
    storage.append.complete();
    await tester.pumpAndSettle();
    await scrollNearEnd(tester, 0);
    expect(region(tester).ids, [...firstPage, 'm50']);
    expect(storage.reads, hasLength(2));
    expect(retry, findsNothing);
  });

  testWidgets(
    'failed append preserves cards and selection until manual retry',
    (tester) async {
      final storage = await openMemories(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.tap(find.byKey(const ValueKey('storage-memory-card-m0')));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(region(tester).selection.selected, {'m0'});
      await scrollNearEnd(tester, 48);
      expect(storage.reads, [('', 0), ('', 50)]);
      storage.append.completeError(StateError('Page unavailable'));
      await tester.pumpAndSettle();
      await scrollNearEnd(tester, 400);
      await scrollNearEnd(tester, 0);
      expect(storage.reads, hasLength(2));
      expect(region(tester).ids, firstPage);
      expect(region(tester).selection.selected, {'m0'});
      expect(find.text('Fact 49'), findsOneWidget);
      expect(find.descendant(of: list, matching: retry), findsOneWidget);
      expect(
        find.descendant(of: retry, matching: find.text('Retry')),
        findsOneWidget,
      );
      await tester.tap(retry);
      await pumpRead(tester);
      await tester.pumpAndSettle();
      expect(storage.reads, [('', 0), ('', 50), ('', 50)]);
      expect(region(tester).ids, [...firstPage, 'm50']);
      expect(region(tester).selection.selected, {'m0'});
      expect(retry, findsNothing);
    },
  );

  testWidgets('focused pinned search keeps the current memory in place', (
    tester,
  ) async {
    final storage = await openMemories(tester);
    final search = find.byKey(const ValueKey('storage-memory-search'));
    final position = tester.widget<ScrollView>(list).controller!.position;
    position.jumpTo(1100);
    await tester.pumpAndSettle();
    final beforeFocus = position.pixels;
    expect(
      tester.getTopLeft(search).dy,
      closeTo(tester.getTopLeft(list).dy + 4, .01),
    );
    await tester.tap(search);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(position.pixels, closeTo(beforeFocus, .01));
    expect(storage.reads, [('', 0)]);
  });

  testWidgets('late memory append cannot overwrite a newer search', (
    tester,
  ) async {
    final storage = await openMemories(tester);
    await scrollNearEnd(tester, 48);
    expect(storage.reads, [('', 0), ('', 50)]);
    final search = find.byKey(const ValueKey('storage-memory-search'));
    await tester.enterText(search, 'Fact 17');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await pumpRead(tester);
    await tester.pumpAndSettle();
    expect(region(tester).ids, ['m17']);
    storage.append.complete();
    await tester.pumpAndSettle();
    expect(storage.reads, [('', 0), ('', 50), ('Fact 17', 0)]);
    expect(region(tester).ids, ['m17']);
    expect(retry, findsNothing);
  });
}
