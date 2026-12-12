import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/delegates.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/core/widgets/app_scroll_behavior.dart';
import 'package:lilygobox/core/widgets/desktop_card_selection.dart';
import 'package:lilygobox/core/widgets/settings/search_field.dart';
import 'package:lilygobox/features/assistant/data/agent_storage.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/recycle_bin_dialog.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/storage_content.dart';
import 'package:lilygobox/features/assistant/state/agent_workspace_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'assistant_test_scope.dart';

class _ObservedMemoryStorage extends AgentStorage {
  _ObservedMemoryStorage() : super(path: ':memory:');

  final reads = <(int, int?)>[];
  final secondPage = Completer<void>();

  @override
  Future<List<Map<String, Object?>>> memories(
    String owner, {
    String query = '',
    int? limit,
    int offset = 0,
  }) async {
    reads.add((offset, limit));
    if (offset == 50) await secondPage.future;
    return super.memories(owner, query: query, limit: limit, offset: offset);
  }
}

class _ObservedRecycledAgent extends AiRecycledAgent {
  _ObservedRecycledAgent({required super.record, required super.deletedAt});

  int recordReads = 0;

  @override
  Map<String, dynamic> get record {
    recordReads++;
    return super.record;
  }
}

void main() {
  Set<String> trackBuiltCards() {
    final builtIds = <String>{};
    final previous = debugOnRebuildDirtyWidget;
    debugOnRebuildDirtyWidget = (element, builtOnce) {
      previous?.call(element, builtOnce);
      if (element.widget case DesktopCardSelectionMenu(:final id)) {
        builtIds.add(id);
      }
    };
    addTearDown(() => debugOnRebuildDirtyWidget = previous);
    return builtIds;
  }

  Future<void> checkJumps(
    WidgetTester tester,
    ScrollPosition position,
    Set<String> builtIds,
  ) async {
    for (final fraction in [.02, .8047, 1.0, 0.0]) {
      builtIds.clear();
      final elapsed = Stopwatch()..start();
      position.jumpTo(position.maxScrollExtent * fraction);
      await tester.pumpAndSettle();
      expect(
        builtIds.length,
        lessThan(30),
        reason: 'Jump to $fraction took ${elapsed.elapsedMilliseconds} ms',
      );
    }
  }

  Future<void> dragScrollbar(
    WidgetTester tester,
    Finder list,
    ScrollPosition position,
    Set<String> builtIds,
  ) async {
    await tester.ensureVisible(list);
    final region = tester.widget<DesktopCardSelectionRegion>(
      find.byType(DesktopCardSelectionRegion),
    );
    region.selection.selectAll(region.ids.take(2));
    region.onChanged();
    await tester.pumpAndSettle();
    final selected = region.selection.selected.toSet();
    expect(selected, hasLength(2));
    position.jumpTo(1);
    await tester.pump();
    position.jumpTo(0);
    await tester.pump(const Duration(milliseconds: 32));
    final rect = tester.getRect(list);
    final thumb = Offset(rect.right - 9, rect.top + 18);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    await mouse.moveTo(thumb);
    await tester.pumpAndSettle();
    builtIds.clear();
    await mouse.down(thumb);
    expect(region.selection.selected, selected);
    await mouse.moveBy(Offset(0, rect.height * .7));
    await tester.pump();
    await mouse.up();
    await mouse.removePointer();
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(position.maxScrollExtent * .5));
    expect(region.selection.selected, selected);
    expect(builtIds.length, lessThan(30));
  }

  test(
    'recycle metadata does not decode or expose the conversation snapshot',
    () {
      final entry = _ObservedRecycledAgent(
        record: {
          'id': '1000-0',
          'title': 'Retained agent',
          'task': 'Retained task',
          'conversation': {
            'messages': List.filled(100, 'Long response ' * 100),
          },
        },
        deletedAt: DateTime.now(),
      );
      for (var access = 0; access < 1000; access++) {
        expect(entry.id, '1000-0');
        expect(entry.title, 'Retained agent');
        expect(entry.task, 'Retained task');
      }
      expect(entry.recordReads, 0);
      final decoded = entry.record;
      decoded['title'] = 'Changed outside';
      (decoded['conversation'] as Map)['messages'] = [];
      expect(entry.title, 'Retained agent');
      expect((entry.record['conversation'] as Map)['messages'], hasLength(100));
    },
  );

  testWidgets('10000 paged memories auto-load and stay lazy on long jumps', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final theme = ThemeProvider();
    final language = LanguageProvider();
    final shell = AppShellProvider();
    final split = SplitViewProvider();
    final storage = _ObservedMemoryStorage();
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
        name: 'Local model',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['gpt-6.1-sol'],
        apiKey: 'test-key',
      );
      owner = (await workspace.create(
        title: 'Memory owner',
        task: 'Retain memories',
        kind: AiWorkspaceKind.primary,
        startImmediately: false,
      )).id;
      await storage.commitImport(workspace.exportData(), [
        for (var index = 0; index < 10000; index++)
          {
            'id': 'memory-$index',
            'owner': owner,
            'content':
                'Memory $index: ${index.isEven ? 'Retained details ' * 8 : 'Short'}',
          },
      ]);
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
          theme: ThemeData(platform: TargetPlatform.windows),
          scrollBehavior: const AppScrollBehavior(),
          locale: const Locale('en'),
          supportedLocales: const [Locale('en'), Locale('zh')],
          localizationsDelegates: appLocalizationDelegates,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    showAgentStorage(context, theme.themeData, owner),
                child: const Text('Open memories'),
              ),
            ),
          ),
        ),
      ),
    );
    final region = find.byType(DesktopCardSelectionRegion);
    DesktopCardSelectionRegion memoryRegion() =>
        tester.widget<DesktopCardSelectionRegion>(region);

    // 工作区初始化和内存数据库读取都在真实事件循环中执行，单独泵帧不足以推进请求。
    Future<void> pumpMemoryRead() async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }

    Future<void> waitForMemories(int count) async {
      for (var attempt = 0; attempt < 100; attempt++) {
        await pumpMemoryRead();
        if (memoryRegion().ids.length >= count) break;
      }
      expect(memoryRegion().ids, hasLength(count));
    }

    final builtIds = trackBuiltCards();
    await tester.tap(find.text('Open memories'));
    await waitForMemories(50);
    await tester.pumpAndSettle();
    final list = find.byKey(const ValueKey('storage-memory-list-scroll'));
    // 每页只展示 50 条，多读一条用于判断是否还有下一页，不在视口外留按钮占位。
    expect(storage.reads, [(0, 51)]);
    expect(tester.widget<ScrollView>(list).semanticChildCount, 50);
    expect(find.text('Load more'), findsNothing);
    final cards = find.byWidgetPredicate(
      (widget) =>
          widget is ListTile &&
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith(
            'storage-memory-card-',
          ),
    );
    expect(cards.evaluate().length, inInclusiveRange(2, 20));
    expect(builtIds.length, lessThan(30));
    final before = {
      for (final element in cards.evaluate())
        element.widget.key: element.widget,
    };
    final target = cards.hitTestable().first;
    final targetKey = tester.widget(target).key;
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(tester.widget<ListTile>(find.byKey(targetKey!)).selected, isTrue);
    expect(
      cards.evaluate().where(
        (element) =>
            element.widget.key != targetKey &&
            identical(before[element.widget.key], element.widget),
      ),
      isNotEmpty,
    );
    final selected = memoryRegion().selection.selected.single;
    final scrollable = find.descendant(
      of: list,
      matching: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ),
    );
    final position = tester.state<ScrollableState>(scrollable).position;
    await tester.ensureVisible(list);
    // 首次远跳会校正未测量的卡片高度，再按校正后的范围定位到预取区外。
    position.jumpTo(position.maxScrollExtent - 500);
    await tester.pump();
    position.jumpTo(position.maxScrollExtent - 360);
    await pumpMemoryRead();
    expect(position.extentAfter, greaterThan(200));
    expect(storage.reads, [(0, 51)]);

    // 用滚轮跨过预取阈值，尚未触底就应发起第二页请求。
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(list),
        scrollDelta: Offset(0, position.extentAfter - 150),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    await pumpMemoryRead();
    expect(position.extentAfter, inExclusiveRange(0, 200));
    expect(storage.reads, [(0, 51), (50, 51)]);

    // 暂不返回第二页，反复在底部滚动也不能重复请求或清空选区。
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    expect(find.text('Load more'), findsNothing);
    position.jumpTo(position.maxScrollExtent - 20);
    await pumpMemoryRead();
    expect(storage.reads, [(0, 51), (50, 51)]);
    expect(memoryRegion().ids, hasLength(50));
    expect(memoryRegion().selection.selected, {selected});
    storage.secondPage.complete();
    await waitForMemories(100);
    expect(cards.evaluate().length, lessThan(20));
    expect(memoryRegion().selection.selected, {selected});
    position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(tester.widget<ListTile>(find.byKey(targetKey)).selected, isTrue);

    for (var loaded = 150; loaded <= 10000; loaded += 50) {
      builtIds.clear();
      position.jumpTo(position.maxScrollExtent);
      await waitForMemories(loaded);
      expect(builtIds.length, lessThan(30));
    }
    await checkJumps(tester, position, builtIds);
    expect(memoryRegion().selection.selected, {selected});
    await dragScrollbar(tester, list, position, builtIds);
    final ids = memoryRegion().ids;
    expect(ids.toSet(), hasLength(10000));
    final last = find.byKey(ValueKey('storage-memory-card-${ids.last}'));
    for (var attempt = 0; attempt < 4; attempt++) {
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      if (last.evaluate().isNotEmpty) {
        await tester.ensureVisible(last);
        await tester.pumpAndSettle();
      }
      if (last.hitTestable().evaluate().isNotEmpty) break;
    }
    await pumpMemoryRead();
    expect(last.hitTestable(), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
    expect(storage.reads, [
      for (var offset = 0; offset < 10000; offset += 50) (offset, 51),
    ]);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final count in [100, 500, 10000]) {
    for (final compact in [false, true]) {
      testWidgets(
        'recycle $count long conversations compact=$compact stay lazy',
        (tester) async {
          tester.view.physicalSize = compact
              ? const Size(420, 620)
              : const Size(2543, 1376);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final theme = ThemeProvider();
          final language = LanguageProvider();
          final shell = AppShellProvider();
          final split = SplitViewProvider();
          final storage = AgentStorage(path: ':memory:');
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
            final conversation = {
              ...scope.provider.snapshotWorkspaceConversation(),
              'messages': [
                for (
                  var messageIndex = 0;
                  messageIndex < (count == 10000 ? 1 : 20);
                  messageIndex++
                )
                  {
                    'id': 'message-$messageIndex',
                    'role': 'assistant',
                    'content': 'Long conversation response ' * 80,
                  },
              ],
            };
            await storage.saveWorkflow({
              'version': 1,
              'sessions': <Object?>[],
              'connections': <Object?>[],
              'recycleRetentionDays': 0,
              'recycleBin': [
                for (var entryIndex = 0; entryIndex < count; entryIndex++)
                  {
                    'record': {
                      'id': '1000-$entryIndex',
                      'title': 'Recycled agent $entryIndex',
                      'task': 'Retained task',
                      'kind': 'primary',
                      'createdAt': DateTime.now().toIso8601String(),
                      'conversation': conversation,
                    },
                    'deletedAt': DateTime.now().toIso8601String(),
                  },
              ],
            });
            workspace = AiWorkspaceProvider(scope.provider);
            await workspace.initialized;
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
          final snapshot = workspace.recycledAgents;
          expect(snapshot, hasLength(count));
          expect(identical(snapshot, workspace.recycledAgents), isTrue);
          final builtIds = trackBuiltCards();
          await tester.pumpWidget(
            ChangeNotifierProvider.value(
              value: workspace,
              child: MaterialApp(
                theme: ThemeData(platform: TargetPlatform.windows),
                scrollBehavior: const AppScrollBehavior(),
                locale: const Locale('en'),
                supportedLocales: const [Locale('en'), Locale('zh')],
                localizationsDelegates: appLocalizationDelegates,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(compact ? 1.5 : 1)),
                  child: child!,
                ),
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
          final cards = find.byWidgetPredicate(
            (widget) =>
                widget is AnimatedContainer &&
                widget.key is ValueKey<String> &&
                (widget.key! as ValueKey<String>).value.startsWith(
                  'recycle-agent-card-',
                ),
          );
          expect(cards.evaluate().length, lessThan(30));
          expect(builtIds.length, lessThan(30));
          final list = find.byKey(const ValueKey('recycle-agent-list-scroll'));
          await tester.ensureVisible(list);
          await tester.pumpAndSettle();
          final position = Scrollable.of(
            tester.element(find.byType(SettingSearchField)),
            axis: Axis.vertical,
          ).position;
          if (count == 10000) {
            await checkJumps(tester, position, builtIds);
            await dragScrollbar(tester, list, position, builtIds);
          }
          final last = find.byKey(
            ValueKey('recycle-agent-card-${snapshot.last.id}'),
          );
          final lastTitle = find.text(snapshot.last.title);
          for (var attempt = 0; attempt < 4; attempt++) {
            position.jumpTo(position.maxScrollExtent);
            await tester.pumpAndSettle();
            if (last.evaluate().isNotEmpty) break;
          }
          await tester.ensureVisible(lastTitle);
          await tester.pumpAndSettle();
          expect(lastTitle.hitTestable(), findsOneWidget);

          // A scaled card can fill the viewport. Show the boundary between
          // the last two cards before checking that the neighbor is reused.
          final viewport = tester.getRect(list);
          final shift = viewport.center.dy - tester.getTopLeft(last).dy;
          if (shift > 0) {
            position.jumpTo(position.pixels - shift);
            await tester.pumpAndSettle();
          }
          final neighbor = find.byKey(
            ValueKey('recycle-agent-card-${snapshot[count - 2].id}'),
          );
          expect(viewport.overlaps(tester.getRect(neighbor)), isTrue);
          final previous = tester.widget(neighbor);
          await tester.tapAt(tester.getTopLeft(last) + const Offset(16, 16));
          await tester.pumpAndSettle();
          final region = tester.widget<DesktopCardSelectionRegion>(
            find.byType(DesktopCardSelectionRegion),
          );
          expect(region.selection.selected, {snapshot.last.id});
          expect(tester.widget(neighbor), same(previous));
          expect(identical(snapshot, workspace.recycledAgents), isTrue);
          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          await tester.pumpAndSettle();
          expect(region.selection.selected, hasLength(count));
          final search = find.byType(SettingSearchField);
          await tester.ensureVisible(search);
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byType(TextField),
            'Recycled agent ${count - 1}',
          );
          await tester.pumpAndSettle();
          expect(
            find.byWidgetPredicate(
              (widget) =>
                  widget is Text &&
                  widget.data == 'Recycled agent ${count - 1}',
            ),
            findsOneWidget,
          );
          expect(cards.evaluate(), hasLength(1));
          expect(workspace.recycledAgents, hasLength(count));
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }
  }
}
