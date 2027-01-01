import 'dart:convert';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/core/l10n/delegates.dart';
import 'package:lilygobox/core/theme/definition.dart';
import 'package:lilygobox/core/theme/material_palette.dart';
import 'package:lilygobox/features/assistant/data/chat_completion_client.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/domain/reasoning.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/ai_duration.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/code_block.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/command_display.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/error_text.dart';
import 'package:lilygobox/features/assistant/presentation/widgets/process_event_view.dart';
import 'package:lilygobox/generated/l10n/app_localizations.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

Finder processText(String text) => find.byWidgetPredicate(
  (widget) =>
      widget is Text &&
      (widget.data ??
              widget.textSpan?.toPlainText(includePlaceholders: false)) ==
          text,
);

Widget host(
  AiProcessEvent event, {
  ThemeType type = ThemeType.light,
  String locale = 'en',
  bool thinking = false,
  bool disableAnimations = false,
  double width = 320,
  ValueChanged<SelectedContent?>? onSelectionChanged,
  List<AiProcessEvent> stages = const [],
  bool inlineCompaction = true,
  Duration? liveElapsed,
}) => MaterialApp(
  theme: type == ThemeType.dark ? ThemeData.dark() : ThemeData.light(),
  locale: Locale(locale),
  localizationsDelegates: appLocalizationDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: MediaQuery(
      data: MediaQueryData(
        disableAnimations: disableAnimations,
        size: const Size(340, 700),
        textScaler: const TextScaler.linear(1.3),
      ),
      child: SelectionArea(
        onSelectionChanged: onSelectionChanged,
        child: SizedBox(
          width: width,
          child: AiProcessEventView(
            key: const ValueKey('stable-operation'),
            event: event,
            theme: MaterialPalette.create(type),
            isThinking: thinking,
            operationEvents: stages,
            liveElapsed: liveElapsed,
            inlineCompaction: inlineCompaction,
          ),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('new task groups have distinct bilingual creation labels', (
    tester,
  ) async {
    for (final locale in ['zh', 'en']) {
      final event = AiProcessEvent(
        type: AiProcessEventType.action,
        elapsed: const Duration(seconds: 3),
        action: AiProcessingStep(
          name: 'manage_tasks',
          arguments: const {'newGroupTitle': 'Build'},
          succeeded: true,
          output: '{}',
        ),
      );
      await tester.pumpWidget(host(event, locale: locale));
      final context = tester.element(find.byType(AiProcessEventView));
      expect(
        aiProcessEventSummary(context, event).label,
        locale == 'zh' ? '已创建任务计划' : 'Task plan created',
      );
    }
  });
  testWidgets('plan activation and rejection use distinct bilingual labels', (
    tester,
  ) async {
    const args = {
      'groupId': 'g1',
      'operations': [
        {'op': 'activate'},
      ],
    };
    const rejection = '{"applied":false,"requestedGroupId":"g1"}';
    for (final locale in ['zh', 'en']) {
      final zh = locale == 'zh';
      for (final ok in [true, false]) {
        final event = AiProcessEvent(
          type: AiProcessEventType.action,
          elapsed: Duration.zero,
          action: AiProcessingStep(
            name: 'manage_tasks',
            arguments: args,
            succeeded: ok,
            output: ok ? '{}' : rejection,
          ),
        );
        await tester.pumpWidget(host(event, locale: locale));
        final context = tester.element(find.byType(AiProcessEventView));
        expect(
          aiProcessEventSummary(context, event).label,
          ok
              ? (zh ? '已接续任务计划' : 'Task plan activated')
              : (zh ? '无法接续任务计划' : 'Could not activate task plan'),
        );
        expect(
          taskPlanErrorText(AppLocalizations.of(context), rejection),
          startsWith(zh ? '未切换任务组' : 'No group change'),
        );
      }
    }
  });

  test('dependency errors are readable in old and new task records', () async {
    final zh = await AppLocalizations.delegate.load(const Locale('zh'));
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    for (final output in [
      'Tool failed: FormatException: Missing dependency: t-new-1',
      '{"error":"missing_dependency","dependencyId":"t-new-1"}',
    ]) {
      expect(taskPlanErrorText(zh, output), startsWith('找不到依赖的任务'));
      expect(taskPlanErrorText(en, output), startsWith('A required task'));
    }
    expect(taskPlanErrorText(zh, 'Other error'), 'Other error');
  });

  testWidgets('task tool labels reflect status instead of raw names', (
    tester,
  ) async {
    for (final (name, running, done, failed) in const [
      ('manage_tasks', '正在更新任务计划', '已更新任务计划', '任务计划更新失败'),
      ('list_tasks', '正在读取任务计划', '已读取任务计划', '任务计划读取失败'),
      ('control_task_flow', '正在调整任务流', '已调整任务流', '任务流调整失败'),
    ]) {
      for (final ok in <bool?>[null, true, false]) {
        final event = ok == null
            ? AiProcessEvent(
                type: AiProcessEventType.status,
                elapsed: Duration.zero,
                status: AiResponseStatus.executingTools,
                toolName: name,
              )
            : AiProcessEvent(
                type: AiProcessEventType.action,
                elapsed: Duration.zero,
                action: AiProcessingStep(
                  name: name,
                  arguments: const {},
                  succeeded: ok,
                  output: '{}',
                ),
              );
        await tester.pumpWidget(host(event, locale: 'zh'));
        final context = tester.element(find.byType(AiProcessEventView));
        expect(
          aiProcessEventSummary(context, event).label,
          ok == null
              ? running
              : ok
              ? done
              : failed,
        );
      }
    }
  });
  testWidgets('compaction header keeps its icon and stages use model icons', (
    tester,
  ) async {
    const icons = {
      AiResponseStatus.connecting: Symbols.cloud_sync_rounded,
      AiResponseStatus.awaitingReply: Symbols.hourglass_top_rounded,
      AiResponseStatus.thinking: Symbols.neurology_rounded,
      AiResponseStatus.streaming: Symbols.edit_note_rounded,
    };
    for (final stage in icons.entries) {
      final event = AiProcessEvent(
        type: AiProcessEventType.status,
        elapsed: Duration.zero,
        toolName: 'compact_context',
        status: stage.key,
        toolArguments: const {'trigger': 'auto'},
      );
      await tester.pumpWidget(host(event));
      expect(find.byIcon(Symbols.compress), findsOneWidget);
      await tester.pumpWidget(host(event, inlineCompaction: false));
      expect(find.byIcon(stage.value), findsOneWidget);
      expect(find.byIcon(Symbols.compress), findsNothing);
    }
  });

  const retrievalStart = AiProcessEvent(
    type: AiProcessEventType.status,
    status: AiResponseStatus.executingTools,
    operationId: 'retrieval',
    toolName: 'search_memory',
    elapsed: Duration(milliseconds: 3),
  );
  AiProcessEvent retrieval({
    required String output,
    Map<String, Object?> arguments = const {},
    bool succeeded = true,
  }) => AiProcessEvent(
    type: AiProcessEventType.action,
    operationId: 'retrieval',
    elapsed: const Duration(milliseconds: 11),
    action: AiProcessingStep(
      name: 'search_memory',
      arguments: arguments,
      succeeded: succeeded,
      output: output,
    ),
  );

  AiProcessEvent memoryEvent(
    String tool, {
    int? saved,
    bool succeeded = true,
  }) => AiProcessEvent(
    type: AiProcessEventType.action,
    elapsed: const Duration(milliseconds: 11),
    operationId: 'memory',
    model: tool == 'consolidate_memory' ? 'memory-model' : null,
    toolArguments: const {
      'memory_entries': [
        {
          'id': 'memory-12345678901234567890',
          'content': 'first\n[m3] continuation',
        },
        {'id': 'm2', 'content': 'second', 'previous': 'old'},
      ],
    },
    action: AiProcessingStep(
      name: tool,
      arguments: {'saved': ?saved},
      succeeded: succeeded,
      output: succeeded ? 'hidden-output' : 'memory failed',
    ),
  );

  for (final (tool, title, heading) in [
    ('save_memory', 'Memory saved', 'Added memories'),
    ('delete_memory', 'Memory deleted', 'Deleted memories'),
  ]) {
    testWidgets('$tool displays only snapshot entries when expanded', (
      tester,
    ) async {
      final event = memoryEvent(tool);
      await tester.pumpWidget(host(event, width: 600));
      expect(processText(title), findsOneWidget);
      const first = 'memory-12345678901234567890 · first\n[m3] continuation';
      expect(processText(first), findsNothing);
      await tester.tap(find.byType(InkWell));
      await tester.pumpAndSettle();
      expect(processText(heading), findsOneWidget);
      expect(processText(first), findsOneWidget);
      final span =
          tester.widget<Text>(processText(first)).textSpan! as TextSpan;
      expect(
        span.children!.first.style!.color,
        MaterialPalette.create(ThemeType.light).textColorSecondary,
      );
      if (tool == 'save_memory') {
        expect(processText('Updated memories'), findsOneWidget);
        expect(
          processText('m2 · Previous content: old\nNew content: second'),
          findsOneWidget,
        );
      } else {
        expect(processText('m2 · second'), findsOneWidget);
        expect(
          tester.getTopLeft(processText('m2 · second')).dy -
              tester.getBottomLeft(processText(first)).dy,
          closeTo(6, 0.01),
        );
      }
      expect(processText('Outcome'), findsNothing);
      expect(
        find.textContaining('hidden-output', findRichText: true),
        findsNothing,
      );
      await tester.tap(find.byType(InkWell));
      await tester.pumpAndSettle();
      expect(processText(first), findsNothing);
    });
  }

  testWidgets('only an explicit empty save snapshot means no changes', (
    tester,
  ) async {
    for (final duplicate in [true, false]) {
      final event = AiProcessEvent(
        type: AiProcessEventType.action,
        elapsed: const Duration(milliseconds: 11),
        toolArguments: duplicate ? const {'memory_entries': []} : null,
        action: AiProcessingStep(
          name: 'save_memory',
          arguments: const {},
          succeeded: true,
          output: '',
        ),
      );
      await tester.pumpWidget(host(event));
      expect(
        processText('No changes'),
        duplicate ? findsOneWidget : findsNothing,
      );
      expect(
        processText('Memory saved'),
        duplicate ? findsNothing : findsOneWidget,
      );
      expect(find.byType(InkWell), findsNothing);
    }
  });

  testWidgets(
    'unchanged consolidation cannot expand even with model metadata',
    (tester) async {
      await tester.pumpWidget(
        host(memoryEvent('consolidate_memory', saved: 0)),
      );
      expect(
        processText('Organize long-term memories · No changes'),
        findsOneWidget,
      );
      expect(find.byType(InkWell), findsNothing);
    },
  );

  testWidgets(
    'successful background result closes expanded model and keeps timing',
    (tester) async {
      const start = AiProcessEvent(
        type: AiProcessEventType.status,
        status: AiResponseStatus.executingTools,
        toolName: 'consolidate_memory',
        operationId: 'memory',
        model: 'memory-model',
        elapsed: Duration(milliseconds: 3),
      );
      await tester.pumpWidget(host(start, stages: [start], locale: 'zh'));
      expect(processText('正在整理长期记忆'), findsOneWidget);
      await tester.tap(find.byType(InkWell));
      await tester.pumpAndSettle();
      final result = memoryEvent('consolidate_memory', saved: 2);
      await tester.pumpWidget(
        host(result, stages: [start, result], locale: 'zh'),
      );
      await tester.pumpAndSettle();
      expect(processText('整理长期记忆 · 新增 2 条 · 用时 8 毫秒'), findsOneWidget);
      expect(find.byType(InkWell), findsNothing);
      expect(
        find.textContaining('memory-model', findRichText: true),
        findsNothing,
      );
    },
  );

  testWidgets('failed consolidation shows error instead of snapshot', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(memoryEvent('consolidate_memory', saved: 0, succeeded: false)),
    );
    await tester.tap(find.byType(InkWell));
    await tester.pumpAndSettle();
    expect(processText('memory failed'), findsOneWidget);
    expect(processText('Added memories'), findsNothing);
  });

  testWidgets('memory retrieval shows hits, misses and measured time', (
    tester,
  ) async {
    for (final (locale, found, title) in [
      ('zh', 0, '检索记忆 · 未命中 · 用时 8 毫秒'),
      ('zh', 3, '检索记忆 · 命中 3 条 · 用时 8 毫秒'),
      ('en', 1, 'Retrieve memories · 1 match · Worked for 8ms'),
      ('en', 2, 'Retrieve memories · 2 matches · Worked for 8ms'),
    ]) {
      final result = retrieval(
        arguments: {'found': found, 'used': found},
        output: '',
      );
      await tester.pumpWidget(
        host(
          result,
          locale: locale,
          stages: [retrievalStart, result],
          width: 600,
        ),
      );
      await tester.pumpAndSettle();
      expect(processText(title), findsOneWidget);
      expect(find.text('00:00.003'), findsOneWidget);
      expect(find.byIcon(Symbols.chevron_right_rounded), findsNothing);
      expect(find.byType(InkWell), findsNothing);
    }
  });

  for (final (locale, title) in [
    ('zh', '检索记忆 · 命中 9 条 · 采用 2 条 · 用时 8 毫秒'),
    ('en', 'Retrieve memories · 9 matches · 2 used · Worked for 8ms'),
  ]) {
    testWidgets('legacy automatic retrieval shows only counts: $locale', (
      tester,
    ) async {
      final result = retrieval(
        arguments: {'query': 'private query', 'found': 9, 'used': 2},
        output: '[m1] first line\n[not an ID] continuation\n\n[m2] second',
      );
      await tester.pumpWidget(
        host(result, locale: locale, stages: [retrievalStart, result]),
      );
      expect(processText(title), findsOneWidget);
      expect(find.byType(InkWell), findsNothing);
      for (final secret in ['private query', 'm1', 'first line', 'second']) {
        expect(find.textContaining(secret, findRichText: true), findsNothing);
      }
    });
  }

  testWidgets(
    'manual retrieval prefers found and counts legacy rows without reading content',
    (tester) async {
      for (final (found, expected) in [(null, 2), (7, 7)]) {
        final result = retrieval(
          arguments: {'query': 'private query', 'found': ?found},
          output: jsonEncode([
            {'id': 'private-id', 'content': 'private body'},
            {'owner': 'private owner'},
          ]),
        );
        await tester.pumpWidget(host(result, stages: [retrievalStart, result]));
        expect(
          processText('Retrieve memories · $expected matches · Worked for 8ms'),
          findsOneWidget,
        );
        expect(find.byType(InkWell), findsNothing);
        expect(
          find.textContaining('private', findRichText: true),
          findsNothing,
        );
      }
    },
  );

  testWidgets('successful memory snapshots cannot expand', (tester) async {
    for (final (tool, title) in [
      ('search_memory', 'Retrieve memories · 2 matches'),
      ('consolidate_memory', 'Organize long-term memories · 2 added'),
    ]) {
      final result = memoryEvent(
        tool,
        saved: tool == 'consolidate_memory' ? 2 : null,
      );
      await tester.pumpWidget(host(result));
      expect(processText(title), findsOneWidget);
      expect(find.byType(InkWell), findsNothing);
      for (final secret in ['memory-', 'first', 'second', 'hidden-output']) {
        expect(find.textContaining(secret, findRichText: true), findsNothing);
      }
    }
  });

  testWidgets('legacy consolidation uses saved count from output', (
    tester,
  ) async {
    final result = AiProcessEvent(
      type: AiProcessEventType.action,
      elapsed: Duration.zero,
      action: AiProcessingStep(
        name: 'consolidate_memory',
        arguments: {},
        succeeded: true,
        output: '{"saved":3,"duplicates":1}',
      ),
    );
    await tester.pumpWidget(host(result));
    expect(
      processText('Organize long-term memories · 3 added'),
      findsOneWidget,
    );
    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets(
    'empty or malformed manual memory results have no empty details',
    (tester) async {
      for (final output in ['[]', '[{"content":', '[{"owner":"hidden"}]']) {
        final result = retrieval(arguments: {'query': 'topic'}, output: output);
        await tester.pumpWidget(host(result, stages: [retrievalStart, result]));
        if (output == '[]') {
          expect(
            processText('Retrieve memories · No matches · Worked for 8ms'),
            findsOneWidget,
          );
        }
        expect(find.byType(InkWell), findsNothing);
        expect(find.textContaining(output), findsNothing);
      }
    },
  );

  testWidgets('failed memory retrieval keeps the actual error, not a match', (
    tester,
  ) async {
    final result = retrieval(succeeded: false, output: 'Memory unavailable');
    await tester.pumpWidget(host(result, stages: [retrievalStart, result]));
    expect(
      processText('Failed: Retrieve memories · Worked for 8ms'),
      findsOneWidget,
    );
    await tester.tap(find.byType(InkWell));
    await tester.pumpAndSettle();
    expect(processText('Error details'), findsOneWidget);
    expect(processText('Memory unavailable'), findsOneWidget);
    expect(processText('Matching memories'), findsNothing);
    expect(find.byType(AiProcessEventView), findsOneWidget);
  });

  test('duration units, rounding and precise timeline positions', () {
    String zh(int ms, {bool live = false}) =>
        formatAiDuration(Duration(milliseconds: ms), zh: true, live: live);
    expect(
      formatAiDuration(const Duration(microseconds: 273), zh: true),
      '273 微秒',
    );
    expect(formatAiDuration(const Duration(microseconds: 1), zh: false), '1μs');
    expect(
      formatAiDuration(const Duration(microseconds: 50), zh: true),
      '50 微秒',
    );
    expect(zh(0), '0 秒');
    expect(zh(1), '1 毫秒');
    expect(zh(273), '273 毫秒');
    expect(zh(999), '999 毫秒');
    expect(zh(1000), '1 秒');
    expect(zh(2500, live: true), '2 秒');
    expect(zh(2500), '3 秒');
    expect(zh(59999, live: true), '59 秒');
    expect(zh(3601000), '1 小时 1 秒');
    expect(zh(8352), '8 秒');
    expect(zh(8352, live: true), '8 秒');
    expect(zh(10000), '10 秒');
    expect(zh(59999), '1 分钟');
    expect(zh(164665), '2 分 45 秒');
    expect(zh(56797), '57 秒');
    expect(zh(3599999), '1 小时');
    const long = Duration(
      hours: 1,
      minutes: 25,
      seconds: 36,
      milliseconds: 352,
    );
    expect(formatAiDuration(long, zh: false), '1h 25m 36s');
    expect(formatAiElapsed(long), '01:25:36.352');
  });
  for (final (tool, label, status, stateLabel, icon) in [
    ('list_agents', '查看子智能体', 'completed', '已完成', Symbols.check_circle_rounded),
    (
      'spawn_agent',
      '创建子智能体',
      'running',
      '进行中',
      Symbols.progress_activity_rounded,
    ),
    ('resume_agent', '恢复智能体', null, null, null),
  ]) {
    testWidgets('show agent identity without duplicate execution for $tool', (
      tester,
    ) async {
      final target = {
        'agent_id': 'agent-1',
        'title': '测试助手',
        'kind': 'permanent',
        'status': status,
      };
      final stage = AiProcessEvent(
        type: AiProcessEventType.status,
        status: AiResponseStatus.executingTools,
        toolName: tool,
        operationId: 'op',
        elapsed: const Duration(seconds: 2),
      );
      final event = AiProcessEvent(
        type: AiProcessEventType.action,
        operationId: 'op',
        elapsed: const Duration(seconds: 3),
        action: AiProcessingStep(
          name: tool,
          arguments: const {},
          succeeded: true,
          output: jsonEncode(
            tool == 'list_agents'
                ? {
                    'agents': [target],
                  }
                : target,
          ),
        ),
      );
      await tester.pumpWidget(
        host(event, locale: 'zh', stages: [stage, event]),
      );
      await tester.tap(find.byType(InkWell).first);
      await tester.pumpAndSettle();
      expect(processText('$label：agent-1 · 测试助手'), findsNothing);
      expect(processText('子智能体：agent-1 · 测试助手'), findsOneWidget);
      expect(processText(label), findsNothing);
      expect(processText('00:02.000'), findsOneWidget);
      if (icon != null && stateLabel != null) {
        expect(processText(stateLabel), findsOneWidget);
        final resultTime = processText('00:03.000');
        expect(resultTime, findsOneWidget);
        expect(
          tester.getTopRight(resultTime).dx,
          closeTo(tester.getTopRight(processText('00:02.000')).dx, 1),
        );
        expect(
          tester.getTopRight(resultTime).dy,
          closeTo(tester.getTopRight(processText(stateLabel)).dy, 1),
        );
        expect(find.byIcon(icon), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
  for (final item in [
    (
      'send_agent_message',
      {'delivered': true, 'delivery_status': 'queued'},
      '已排队',
    ),
    (
      'send_agent_message',
      {'delivered': true, 'delivery_status': 'accepted'},
      '已送达',
    ),
    (
      'send_agent_message',
      {'duplicate': true, 'delivered': false},
      '重复消息，未再次投递',
    ),
    ('spawn_agent', {'model': 'model-a'}, '执行模型 · model-a'),
    ('resume_agent', {'resumed': true}, 'agent-long-id · 历史名称'),
  ]) {
    testWidgets('agent operation details ${item.$3}', (tester) async {
      const body = '第一行\n第二行';
      final event = AiProcessEvent(
        type: AiProcessEventType.action,
        elapsed: Duration.zero,
        toolArguments: const {'sent_at': '2026-12-12T12:34:56'},
        action: AiProcessingStep(
          name: item.$1,
          arguments: {
            if (item.$1 == 'spawn_agent') 'task': body else 'message': body,
            if (item.$3 == '已送达') 'mode': 'guide',
          },
          succeeded: true,
          output: jsonEncode({
            ...item.$2,
            'agent_id': 'agent-long-id',
            'title': '历史名称',
            'result': '不可展示的回复',
          }),
        ),
      );
      await tester.pumpWidget(host(event, locale: 'zh'));
      expect(processText(body), findsNothing);
      await tester.tap(find.byType(InkWell).first);
      await tester.pumpAndSettle();
      for (final text in [
        switch (item.$3) {
          '已送达' => '引导任务 · 已送达',
          '重复消息，未再次投递' => '排队发送 · 重复消息，未再次投递',
          _ => item.$3,
        },
        'agent-long-id · 历史名称',
        body,
        if (item.$1 == 'send_agent_message') '消息内容',
      ]) {
        expect(processText(text), findsOneWidget, reason: text);
      }
      for (final hidden in [
        '不可展示的回复',
        '2026-12-12T12:34:56',
        '初始任务',
        '追加任务',
        '普通消息',
      ]) {
        expect(processText(hidden), findsNothing);
      }
      if (item.$1 == 'send_agent_message') {
        expect(processText('00:00.000'), findsNWidgets(2));
      }
      if (item.$3 == '已排队') {
        expect(find.byIcon(Symbols.schedule_rounded), findsOneWidget);
        expect(find.textContaining('排队发送'), findsNothing);
      }
      if (item.$3 != '已送达') expect(find.textContaining('已送达'), findsNothing);
    });
  }
  for (final (tool, zh, en) in [
    ('list_agents', '已查看子智能体', 'Viewed child agents'),
    ('wait_agents', '已结束等待子智能体', 'Finished waiting for child agents'),
    ('spawn_agent', '已创建子智能体: Writer', 'Created child agent: Writer'),
    ('resume_agent', '已恢复智能体', 'Resumed agent'),
  ]) {
    testWidgets(
      'completed $tool describes the operation, not the child state',
      (tester) async {
        final event = AiProcessEvent(
          type: AiProcessEventType.action,
          elapsed: Duration.zero,
          action: AiProcessingStep(
            name: tool,
            arguments: const {'title': 'Writer'},
            succeeded: true,
            output: '{"status":"running"}',
          ),
        );
        for (final (locale, expected) in [('zh', zh), ('en', en)]) {
          await tester.pumpWidget(host(event, locale: locale));
          await tester.pumpAndSettle();
          expect(processText(expected), findsOneWidget);
        }
      },
    );
  }

  for (final (mode, status, zhTitle, enTitle, zhDetail, enDetail) in [
    ('queue', 'queued', '智能体消息已排队', 'Agent message queued', '已排队', 'Queued'),
    (
      'insert',
      'inserted',
      '已插入智能体任务',
      'Agent task inserted',
      '插入任务 · 已插入',
      'Insert task · Inserted',
    ),
    (
      'guide',
      'guided',
      '已引导智能体任务',
      'Agent task guided',
      '引导任务 · 已引导',
      'Guide task · Guided',
    ),
    (
      'edit',
      'edited',
      '已编辑排队消息',
      'Queued message edited',
      '编辑排队消息 · 已编辑',
      'Edit queued message · Edited',
    ),
    (
      'cancel',
      'cancelled',
      '已取消排队消息',
      'Queued message cancelled',
      '取消排队消息 · 已取消',
      'Cancel queued message · Cancelled',
    ),
  ]) {
    for (final zh in [true, false]) {
      testWidgets('agent message $mode status $status zh=$zh', (tester) async {
        final event = AiProcessEvent(
          type: AiProcessEventType.action,
          elapsed: Duration.zero,
          action: AiProcessingStep(
            name: 'send_agent_message',
            arguments: {
              'mode': mode,
              'message_id': 'queued-1',
              if (mode == 'edit') 'message': 'Updated',
            },
            succeeded: true,
            output: jsonEncode({
              'kind': 'primary',
              'delivered': true,
              'mode': mode,
              'message_id': 'queued-1',
              'delivery_status': status,
            }),
          ),
        );
        await tester.pumpWidget(host(event, locale: zh ? 'zh' : 'en'));
        expect(processText(zh ? zhTitle : enTitle), findsOneWidget);
        await tester.tap(find.byType(InkWell).first);
        await tester.pumpAndSettle();
        expect(processText(zh ? zhDetail : enDetail), findsOneWidget);
        expect(
          processText(zh ? '消息 ID · queued-1' : 'Message ID · queued-1'),
          findsOneWidget,
        );
        expect(processText(zh ? '已送达' : 'Delivered'), findsNothing);
        if (mode == 'edit') expect(processText('Updated'), findsOneWidget);
      });
    }
  }

  for (final (kind, title) in [
    ('primary', '已发送消息给主智能体'),
    ('permanent', '已发送消息给子智能体'),
    (null, '已发送智能体消息'),
  ]) {
    testWidgets('send title uses recipient role: $kind', (tester) async {
      final event = AiProcessEvent(
        type: AiProcessEventType.action,
        elapsed: Duration.zero,
        action: AiProcessingStep(
          name: 'send_agent_message',
          arguments: const {'message': 'hello'},
          succeeded: true,
          output: jsonEncode({'kind': kind, 'delivered': true}),
        ),
      );
      await tester.pumpWidget(host(event, locale: 'zh'));
      expect(processText(title), findsOneWidget);
    });
  }

  testWidgets('agent operation details failed send retains original text', (
    tester,
  ) async {
    final event = AiProcessEvent(
      type: AiProcessEventType.action,
      elapsed: Duration.zero,
      action: AiProcessingStep(
        name: 'send_agent_message',
        arguments: {'agent_id': 'child', 'message': 'Original message'},
        succeeded: false,
        output: 'Tool failed: closed',
      ),
    );
    await tester.pumpWidget(host(event));
    await tester.tap(find.byType(InkWell).first);
    await tester.pumpAndSettle();
    expect(processText('Queue message · Delivery failed'), findsOneWidget);
    expect(processText('Original message'), findsOneWidget);
    expect(processText('Delivered'), findsNothing);
  });
  testWidgets('agent operation details batch snapshots', (tester) async {
    final event = AiProcessEvent(
      type: AiProcessEventType.action,
      elapsed: Duration.zero,
      toolArguments: const {
        'deleted_titles': {'a': 'Alpha', 'b': 'Beta'},
      },
      action: AiProcessingStep(
        name: 'delete_agents',
        arguments: {
          'agent_ids': ['a', 'b'],
        },
        succeeded: true,
        output: jsonEncode({
          'results': [
            for (final id in ['a', 'b']) {'agent_id': id, 'status': 'deleted'},
          ],
        }),
      ),
    );
    await tester.pumpWidget(host(event));
    await tester.tap(find.byType(InkWell).first);
    await tester.pumpAndSettle();
    expect(processText('a · Alpha'), findsOneWidget);
    expect(processText('b · Beta'), findsOneWidget);
    expect(processText('Deleted'), findsNWidgets(2));
    expect(processText('00:00.000'), findsNWidgets(3));
  });

  const retry = AiProcessEvent(
    type: AiProcessEventType.retry,
    elapsed: Duration(seconds: 2),
    retry: AiRequestRetry(
      2,
      AiRequestException('Busy', statusCode: 503),
      total: 9,
      delay: Duration(milliseconds: 4500),
    ),
  );
  const waiting = AiMessage(
    id: 'retry',
    role: 'assistant',
    content: '',
    elapsed: Duration(seconds: 2),
    status: AiResponseStatus.retrying,
    processEvents: [retry],
  );

  testWidgets('only the active retry counts down, never the timeline', (
    tester,
  ) async {
    await tester.pumpWidget(host(retry));
    final context = tester.element(find.byType(AiProcessEventView));
    String label(AiMessage message) =>
        aiMessageProcessSummary(context, message)!.label;
    expect(label(waiting), 'Retrying in 5s (2/9): HTTP 503: Busy');
    expect(
      label(waiting.copyWith(elapsed: const Duration(milliseconds: 2500))),
      'Retrying in 4s (2/9): HTTP 503: Busy',
    );
    final inline = waiting.copyWith(
      elapsed: const Duration(milliseconds: 12500),
      processEvents: [
        AiProcessEvent(
          type: AiProcessEventType.retry,
          elapsed: retry.elapsed,
          retry: retry.retry,
          toolName: 'compact_context',
          toolArguments: const {'retryStartUs': 12000000},
        ),
      ],
    );
    expect(label(inline), contains('Retrying in 4s (2/9)'));
    const record = 'Model request retry (2/9): HTTP 503: Busy';
    expect(processText(record), findsOneWidget);
    expect(label(waiting.copyWith(finishedAt: DateTime(2026))), record);
    expect(
      label(waiting.copyWith(status: AiResponseStatus.stopped)),
      'Stopped',
    );
    expect(
      label(waiting.copyWith(status: AiResponseStatus.failed)),
      'Processing failed',
    );
    expect(
      label(waiting.copyWith(status: AiResponseStatus.completed)),
      'Completed',
    );
  });

  testWidgets('header countdown distinguishes first request and retry', (
    tester,
  ) async {
    const timeout = AiProcessEvent(
      type: AiProcessEventType.retry,
      elapsed: Duration.zero,
      retry: AiRequestRetry(
        1,
        AiConfigurationException(AiProblem.timeout),
        total: 9,
      ),
    );
    const header = AiProcessEvent(
      type: AiProcessEventType.status,
      elapsed: Duration(seconds: 1),
      status: AiResponseStatus.awaitingReply,
      toolArguments: {
        'headerRetryAttempt': 1,
        'headerRetryTotal': 9,
        'headerWaitSeconds': 20,
      },
    );
    await tester.pumpWidget(host(timeout, locale: 'zh'));
    final context = tester.element(find.byType(AiProcessEventView));
    final active = waiting.copyWith(
      status: AiResponseStatus.awaitingReply,
      processEvents: const [timeout, header],
    );
    final first = active.copyWith(
      processEvents: const [
        AiProcessEvent(
          type: AiProcessEventType.status,
          elapsed: Duration.zero,
          status: AiResponseStatus.awaitingReply,
          toolArguments: {
            'headerRetryAttempt': 0,
            'headerRetryTotal': 9,
            'headerWaitSeconds': 60,
          },
        ),
      ],
    );
    expect(aiMessageShowsModelRetry(first), isFalse);
    expect(
      aiMessageProcessSummary(context, first)!.label,
      isNot(contains('剩余')),
    );
    expect(aiMessageProcessSummary(context, first)!.highlight, isFalse);
    expect(aiMessageShowsModelRetry(active), isTrue);
    expect(
      aiMessageProcessSummary(context, active)!.label,
      '模型请求重试（1/9） · 剩余 19 秒',
    );
    expect(processText('模型请求重试（1/9）：模型服务响应超时。'), findsOneWidget);
    for (final second in [21, 80]) {
      final expired = active.copyWith(elapsed: Duration(seconds: second));
      expect(aiMessageProcessSummary(context, expired)!.label, '正在等待模型回复');
    }
    const queue = AiRequestException('等待可用容量已达到排队时限，请稍后重试');
    final zh = AppLocalizations.of(context);
    expect(aiRetryReason(zh, queue), '模型服务繁忙，排队超时');
    expect(aiErrorText(zh, queue), '模型服务繁忙，排队超时。');
    expect(
      aiRetryReason(zh, const AiRequestException('Input exceeds capacity')),
      'Input exceeds capacity',
    );
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    expect(aiRetryReason(en, queue), contains('timed out in the queue'));
    expect(aiErrorText(en, queue), 'The model service is busy and the request timed out in the queue.');
    final other = active.copyWith(processEvents: const [retry, header]);
    expect(
      aiMessageProcessSummary(context, other)!.label,
      '模型请求重试（1/9） · 剩余 19 秒',
    );
    final finished = active.copyWith(finishedAt: DateTime(2026));
    expect(aiMessageShowsModelRetry(finished), isFalse);
    expect(
      aiMessageProcessSummary(context, finished)!.label,
      isNot(contains('剩余')),
    );
  });

  testWidgets('old retries preserve their recorded limit or omit it', (
    tester,
  ) async {
    for (final total in [2, null]) {
      final old = AiProcessEvent(
        type: AiProcessEventType.retry,
        elapsed: Duration.zero,
        retry: AiRequestRetry(
          1,
          const AiConfigurationException(AiProblem.connection),
          total: total,
        ),
      );
      await tester.pumpWidget(host(old, locale: 'zh'));
      final count = total == null ? ' 1' : '（1/2）';
      expect(processText('模型请求重试$count：与模型服务的连接中断。'), findsOneWidget);
    }
  });

  for (final type in ThemeType.values) {
    testWidgets('retry and final failure both use theme error ($type)', (
      tester,
    ) async {
      const failed = AiProcessEvent(
        type: AiProcessEventType.status,
        status: AiResponseStatus.failed,
        elapsed: Duration(seconds: 3),
      );
      const headerRetry = AiProcessEvent(
        type: AiProcessEventType.status,
        status: AiResponseStatus.connecting,
        elapsed: Duration(seconds: 4),
        toolArguments: {'headerRetryAttempt': 1},
      );
      for (final event in [retry, headerRetry, failed]) {
        await tester.pumpWidget(host(event, type: type));
        await tester.pumpAndSettle();
        final context = tester.element(find.byType(AiProcessEventView));
        final color = Theme.of(context).colorScheme.error;
        final summary = aiProcessEventSummary(context, event);
        expect(tester.widget<Icon>(find.byIcon(summary.icon)).color, color);
        expect(
          tester.widget<Text>(processText(summary.label)).style?.color,
          color,
        );
        final time = processText(formatAiElapsed(event.elapsed));
        expect(tester.widget<Text>(time).style?.color, color);
      }
    });
  }

  for (final locale in ['zh', 'en']) {
    testWidgets(
      'child reports expand in order with complete snapshots ($locale)',
      (tester) async {
        final reports = [
          for (final index in [1, 2])
            {
              'message_id': 'message-$index',
              'source_agent_title': 'Full child agent title $index',
              'source_agent_id': '1797061412123560-$index',
              'source_agent_kind': 'permanent',
              'created_at': '2026-05-01T12:30:0$index.123Z',
              'message': 'Report $index: first line\nSecond line **as sent**',
            },
        ];
        final event = AiProcessEvent(
          type: AiProcessEventType.action,
          elapsed: const Duration(seconds: 1),
          toolName: 'agent_reports',
          toolArguments: {'reports': reports},
          action: AiProcessingStep(
            name: 'agent_reports',
            arguments: {},
            succeeded: true,
          ),
        );
        await tester.pumpWidget(host(event, locale: locale, width: 480));
        final header = processText(
          locale == 'zh' ? '收到子智能体消息 · 2 条' : 'Messages from child agents · 2',
        );
        expect(header, findsOneWidget);
        expect(processText(reports.first['message']!), findsNothing);
        await tester.tap(header);
        await tester.pumpAndSettle();
        final role = locale == 'zh' ? '子智能体：' : 'Child agent: ';
        expect(processText('agent_reports'), findsNothing);
        expect(
          processText(locale == 'zh' ? '消息内容' : 'Message content'),
          findsNWidgets(2),
        );
        var bottom = tester.getBottomLeft(header).dy;
        for (final report in reports) {
          expect(processText(report['created_at']!), findsNothing);
          for (final line in [
            "$role${report['source_agent_id']} · ${report['source_agent_title']}",
            report['message']!,
          ]) {
            final text = processText(line);
            expect(text, findsOneWidget);
            expect(tester.getTopLeft(text).dy, greaterThanOrEqualTo(bottom));
            bottom = tester.getBottomLeft(text).dy;
          }
        }
        await tester.tap(header);
        await tester.pumpAndSettle();
        expect(processText(reports.last['message']!), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('manual compaction details include the latest status', (
    tester,
  ) async {
    const thinking = AiProcessEvent(
      type: AiProcessEventType.status,
      elapsed: Duration(seconds: 3),
      operationId: 'compaction',
      status: AiResponseStatus.thinking,
    );
    const streaming = AiProcessEvent(
      type: AiProcessEventType.status,
      elapsed: Duration(seconds: 4),
      operationId: 'compaction',
      status: AiResponseStatus.streaming,
      toolArguments: {'batchIndex': 2, 'batchTotal': 13},
    );
    await tester.pumpWidget(
      host(
        streaming,
        locale: 'zh',
        inlineCompaction: false,
        stages: [thinking, streaming],
      ),
    );
    await tester.tap(processText('正在输出 · 压缩进度 (2/13)'));
    await tester.pumpAndSettle();
    expect(processText('正在思考'), findsOneWidget);
    expect(processText('正在输出 · 压缩进度 (2/13)'), findsNWidgets(2));
  });

  testWidgets('single compaction batch omits batch progress', (tester) async {
    const event = AiProcessEvent(
      type: AiProcessEventType.status,
      elapsed: Duration.zero,
      status: AiResponseStatus.connecting,
      toolArguments: {'batchIndex': 1, 'batchTotal': 1},
    );
    await tester.pumpWidget(host(event, locale: 'zh'));
    expect(processText('正在连接'), findsOneWidget);
    expect(processText('压缩第 1/1 批 · 正在连接'), findsNothing);
  });

  testWidgets('compaction progress is hidden while connecting', (tester) async {
    const event = AiProcessEvent(
      type: AiProcessEventType.status,
      elapsed: Duration.zero,
      status: AiResponseStatus.connecting,
      toolArguments: {
        'batchIndex': 2,
        'batchTotal': 13,
        'batchTotalEstimated': true,
      },
    );
    await tester.pumpWidget(host(event, locale: 'zh'));
    expect(processText('正在连接'), findsOneWidget);
    expect(processText('正在连接 · 压缩进度 (2/13)'), findsNothing);
  });

  testWidgets('dynamic compaction displays progress in parentheses', (
    tester,
  ) async {
    const event = AiProcessEvent(
      type: AiProcessEventType.status,
      elapsed: Duration.zero,
      status: AiResponseStatus.streaming,
      toolArguments: {
        'batchIndex': 2,
        'batchTotal': 13,
        'batchTotalEstimated': true,
      },
    );
    await tester.pumpWidget(host(event, locale: 'zh'));
    expect(processText('正在输出 · 压缩进度 (2/13)'), findsOneWidget);
  });

  testWidgets('dynamic compaction shows the current batch without a total', (
    tester,
  ) async {
    const event = AiProcessEvent(
      type: AiProcessEventType.status,
      elapsed: Duration.zero,
      status: AiResponseStatus.streaming,
      toolArguments: {'batchIndex': 2},
    );
    await tester.pumpWidget(host(event, locale: 'zh'));
    expect(processText('正在输出 · 压缩第 2 批'), findsOneWidget);
  });

  testWidgets('compaction batch and retry show distinct localized details', (
    tester,
  ) async {
    const event = AiProcessEvent(
      type: AiProcessEventType.status,
      elapsed: Duration.zero,
      status: AiResponseStatus.streaming,
      toolArguments: {'batchIndex': 2, 'batchTotal': 6},
    );
    await tester.pumpWidget(host(event, locale: 'zh'));
    expect(processText('正在输出 · 压缩进度 (2/6)'), findsOneWidget);
    final retry = AiProcessEvent(
      type: AiProcessEventType.retry,
      elapsed: Duration.zero,
      status: AiResponseStatus.retrying,
      retry: AiRequestRetry(
        1,
        const AiCompactionException(AiCompactionIssue.outputLimit),
      ),
      toolArguments: const {'batchIndex': 2, 'batchTotal': 6},
    );
    await tester.pumpWidget(host(retry, locale: 'zh'));
    final context = tester.element(find.byType(AiProcessEventView));
    final label = aiProcessEventSummary(context, retry).label;
    expect(label, isNot(contains('压缩进度')));
    expect(label, contains('1'));
    expect(label, contains('上限'));
  });
  testWidgets('inline compaction live time excludes prior reply work', (tester) async {
    const start = AiProcessEvent(
      type: AiProcessEventType.status,
      elapsed: Duration(seconds: 55),
      operationId: 'late-compaction',
      toolName: 'compact_context',
      status: AiResponseStatus.connecting,
      toolArguments: {'trigger': 'auto', 'segmentTime': true},
    );
    const streaming = AiProcessEvent(
      type: AiProcessEventType.status,
      elapsed: Duration(seconds: 59),
      operationId: 'late-compaction',
      toolName: 'compact_context',
      status: AiResponseStatus.streaming,
      toolArguments: {'trigger': 'auto', 'segmentTime': true},
    );
    await tester.pumpWidget(host(streaming, locale: 'zh', width: 600,
      stages: [start, streaming], liveElapsed: const Duration(seconds: 72)));
    expect(processText('自动压缩上下文 · 正在输出 · 用时 17 秒'), findsOneWidget);
    expect(find.text('00:55.000'), findsOneWidget);
    await tester.tap(processText('自动压缩上下文 · 正在输出 · 用时 17 秒'));
    await tester.pumpAndSettle();
    expect(find.text('00:59.000'), findsOneWidget);
  });

  testWidgets(
    'inline compaction shows its own duration and expander model metadata',
    (tester) async {
      final event = AiProcessEvent(
        type: AiProcessEventType.action,
        elapsed: const Duration(milliseconds: 3200),
        operationId: 'compaction',
        action: AiProcessingStep(
          name: 'compact_context',
          arguments: {
            'trigger': 'auto',
            'durationMicros': 3200000,
            'outcome': 'compacted',
          },
          succeeded: true,
        ),
      );
      await tester.pumpWidget(
        host(
          event,
          locale: 'zh',
          stages: [
            const AiProcessEvent(
              type: AiProcessEventType.status,
              elapsed: Duration.zero,
              operationId: 'compaction',
              toolName: 'compact_context',
              status: AiResponseStatus.connecting,
              toolArguments: {'trigger': 'auto'},
              model: 'summary-model',
              reasoningEffort: AiReasoningEffort.none,
              processingSpeed: AiProcessingSpeed.ultrafast,
            ),
            event,
          ],
        ),
      );
      expect(find.text('00:00.000'), findsOneWidget);
      expect(find.text('用时 3 秒'), findsNothing);
      await tester.tap(processText('已完成自动压缩上下文 · 用时 3 秒'));
      await tester.pumpAndSettle();
      expect(find.text('用时 3 秒'), findsNothing);
      expect(processText('已完成自动压缩上下文 · 用时 3 秒'), findsOneWidget);
      expect(find.text('自动压缩模型：summary-model'), findsOneWidget);
      expect(find.text('思考强度：关闭'), findsOneWidget);
      expect(find.text('处理速度：超快速'), findsOneWidget);
    },
  );
  testWidgets('compaction details preserve the service error and HTTP status', (
    tester,
  ) async {
    final event = AiProcessEvent(
      type: AiProcessEventType.action,
      elapsed: const Duration(seconds: 1),
      action: AiProcessingStep(
        name: 'compact_context',
        arguments: {
          'trigger': 'manual',
          'outcome': 'failed',
          'httpStatus': 404,
          'providerCode': 'model_not_found',
        },
        output: 'The requested model was not found.',
        succeeded: false,
      ),
    );
    await tester.pumpWidget(host(event));
    await tester.tap(
      processText('Manual context compaction · Context compaction failed'),
    );
    await tester.pumpAndSettle();
    final block = tester.widget<ChatCodeBlock>(find.byType(ChatCodeBlock));
    expect(block.text, contains('The requested model was not found.'));
    expect(block.text, contains('HTTP 404'));
    expect(block.text, contains('Service error code: model_not_found'));
  });

  testWidgets('approval details display the reviewer reason instead of JSON', (
    tester,
  ) async {
    const reason = 'The user authorized the HTML file, not a probe file.';
    await tester.pumpWidget(
      host(
        AiProcessEvent(
          type: AiProcessEventType.action,
          elapsed: Duration.zero,
          action: AiProcessingStep(
            name: 'write_file',
            arguments: {'path': 'probe.txt'},
            succeeded: false,
            output: jsonEncode({
              'ok': false,
              'error_code': 'automatic_approval_not_granted',
              'reason_code': 'denied_by_reviewer',
              'untrusted_reviewer_reason': reason,
            }),
          ),
        ),
      ),
    );
    final detail = find.byType(AiProcessEventView);
    await tester.tap(
      find.descendant(of: detail, matching: find.byType(InkWell)).first,
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<ChatCodeBlock>(find.byType(ChatCodeBlock)).text,
      reason,
    );
  });

  for (final (code, details, expected)
      in <(String, Map<String, Object>, String)>[
        (
          'invalid_review_response',
          {'review_response_issue': 'decision_format'},
          '自动审批模型返回的决定不符合预期格式。',
        ),
        ('delegated_authorization_expired', {}, '委派授权已失效，操作未送审。请重新委派任务或重新授权。'),
        ('missing_delegated_authorization', {}, '该操作没有有效的用户授权，未送审。'),
        ('invalid_review_response', {}, '未收到有效的自动审批决定。'),
        ('incomplete_review_response', {}, '自动审批模型未完整返回审批决定。'),
        (
          'incomplete_review_response',
          {'finish_reason': 'content_filter', 'output_limit': 512},
          '自动审批模型未完整返回审批决定。\n模型结束原因：content_filter\n请求的输出上限：512 token',
        ),
        (
          'incomplete_review_response',
          {
            'finish_reason': 'length',
            'output_tokens': 512,
            'output_limit': 512,
          },
          '自动审批模型达到输出 token 上限，未能完整返回决定。\n'
              '模型结束原因：length\n模型报告的输出量：512 token（请求上限：512）',
        ),
      ]) {
    testWidgets('approval error details distinguish $code $details', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          AiProcessEvent(
            type: AiProcessEventType.action,
            elapsed: Duration.zero,
            action: AiProcessingStep(
              name: 'write_file',
              arguments: {'path': 'example.html'},
              succeeded: false,
              output: jsonEncode({
                'error_code': 'automatic_approval_not_granted',
                'reason_code': code,
                ...details,
              }),
            ),
          ),
          locale: 'zh',
        ),
      );
      await tester.tap(find.byType(InkWell).first);
      await tester.pumpAndSettle();
      expect(
        tester.widget<ChatCodeBlock>(find.byType(ChatCodeBlock)).text,
        expected,
      );
    });
  }

  for (final (tool, label, output, summary) in [
    (
      'search_chat_history',
      '搜索原始聊天记录',
      '{"matches":[{},{},{},{}],"total":50}',
      '返回了 4 条匹配消息',
    ),
    ('search_chat_history', '搜索原始聊天记录', '{"matches":[]}', '返回了 0 条匹配消息'),
    (
      'read_chat_history',
      '读取聊天原文',
      '{"message":{"message_id":"msg-2"}}',
      '已读取消息 msg-2',
    ),
    ('read_chat_history', '读取聊天原文', '{"message":null}', '当前对话中未找到该消息。'),
  ]) {
    testWidgets('shows the original history action and result: $summary', (
      tester,
    ) async {
      final stage = AiProcessEvent(
        type: AiProcessEventType.status,
        status: AiResponseStatus.executingTools,
        toolName: tool,
        operationId: 'op',
        elapsed: Duration.zero,
      );
      final action = AiProcessEvent(
        type: AiProcessEventType.action,
        operationId: 'op',
        elapsed: const Duration(seconds: 1),
        action: AiProcessingStep(
          name: tool,
          arguments: {},
          succeeded: true,
          output: output,
        ),
      );
      final search = tool == 'search_chat_history';
      await tester.pumpWidget(
        host(action, locale: 'zh', stages: [stage, if (search) action]),
      );
      final title = search ? '$label · $summary · 用时 1 秒' : label;
      expect(processText(title), findsOneWidget);
      if (search) {
        expect(find.byType(InkWell), findsNothing);
        return;
      }
      await tester.tap(find.byType(InkWell).first);
      await tester.pumpAndSettle();
      expect(processText(label), findsOneWidget);
      expect(processText(summary), findsOneWidget);
    });
  }
  testWidgets(
    'keeps pagination but omits character counts for history and files',
    (tester) async {
      for (final (name, output, expected) in [
        (
          'read_chat_history',
          '{"message":{"message_id":"m","content":"测试文","next_offset":12}}',
          '读取聊天原文 · 还有更多',
        ),
        (
          'read_chat_history',
          '{"message":{"message_id":"m","content":"abc"}}',
          '读取聊天原文',
        ),
        ('read_file', 'abc', 'Read file · a.txt'),
      ]) {
        final event = AiProcessEvent(
          type: AiProcessEventType.action,
          elapsed: Duration.zero,
          action: AiProcessingStep(
            name: name,
            arguments: const {'path': 'a.txt'},
            succeeded: true,
            output: output,
          ),
        );
        await tester.pumpWidget(
          host(event, locale: name == 'read_file' ? 'en' : 'zh'),
        );
        await tester.pumpAndSettle();
        expect(processText(expected), findsOneWidget);
      }
    },
  );

  testWidgets(
    'latest process summary follows steps and final status overrides stale steps',
    (tester) async {
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Builder(
            builder: (value) {
              context = value;
              return const SizedBox();
            },
          ),
        ),
      );
      const running = AiProcessEvent(
        type: AiProcessEventType.status,
        elapsed: Duration.zero,
        status: AiResponseStatus.executingTools,
        toolName: 'read_file',
        toolArguments: {'path': 'config.json'},
      );
      const reply = AiMessage(
        id: 'latest',
        role: 'assistant',
        content: '',
        status: AiResponseStatus.executingTools,
        processEvents: [running],
      );
      final internal = aiProcessEventSummary(context, running);
      final summary = aiMessageProcessSummary(context, reply)!;
      expect(summary.label, internal.label);
      expect(summary.icon, internal.icon);
      expect(summary.fill, internal.fill);
      expect(summary.highlight, isFalse);
      expect(internal.label, 'Reading file · config.json');
      expect(internal.icon, Symbols.description_rounded);
      final done = aiMessageProcessSummary(
        context,
        reply.copyWith(status: AiResponseStatus.completed),
      );
      expect(done!.label, 'Completed');
      expect(done.icon, Symbols.check_circle_rounded);
      expect(done.fill, 0);
      final stopped = aiMessageProcessSummary(
        context,
        reply.copyWith(status: AiResponseStatus.stopped),
      );
      expect(stopped!.label, 'Stopped');
    },
  );

  for (final reasoning in [true, false]) {
    testWidgets(
      'detail rows fade and resize in both directions (reasoning=$reasoning)',
      (tester) async {
        final event = reasoning
            ? const AiProcessEvent(
                type: AiProcessEventType.reasoning,
                elapsed: Duration.zero,
                text: 'Animated reasoning',
              )
            : AiProcessEvent(
                type: AiProcessEventType.action,
                elapsed: Duration.zero,
                action: AiProcessingStep(
                  name: 'read_file',
                  arguments: {'path': 'D:/project/config.txt'},
                  succeeded: true,
                  output: 'File read',
                ),
              );
        await tester.pumpWidget(host(event));
        await tester.pumpAndSettle();
        final view = find.byType(AiProcessEventView);
        final collapsedHeight = tester.getSize(view).height;
        await tester.tap(find.byType(InkWell).first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        final content = find.byKey(
          const ValueKey('ai-process-details-expanded'),
        );
        final fade = find
            .ancestor(of: content, matching: find.byType(FadeTransition))
            .first;
        final size = find
            .ancestor(of: content, matching: find.byType(SizeTransition))
            .first;
        expect(
          tester.widget<FadeTransition>(fade).opacity.value,
          inExclusiveRange(0, 1),
        );
        expect(
          tester.widget<SizeTransition>(size).sizeFactor.value,
          inExclusiveRange(0, 1),
        );
        expect(tester.getSize(view).height, greaterThan(collapsedHeight));
        await tester.pumpAndSettle();
        final expandedHeight = tester.getSize(view).height;
        await tester.tap(find.byType(InkWell).first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        expect(content, findsOneWidget);
        expect(
          tester.widget<FadeTransition>(fade).opacity.value,
          inExclusiveRange(0, 1),
        );
        expect(tester.getSize(view).height, lessThan(expandedHeight));
        final outgoing = find.ancestor(
          of: content,
          matching: find.byType(IgnorePointer),
        );
        expect(
          tester
              .widgetList<IgnorePointer>(outgoing)
              .any((widget) => widget.ignoring),
          isTrue,
        );
        await tester.pumpAndSettle();
        expect(content, findsNothing);
        expect(tester.getSize(view).height, collapsedHeight);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('detail rows switch immediately when animations are disabled', (
    tester,
  ) async {
    const event = AiProcessEvent(
      type: AiProcessEventType.reasoning,
      elapsed: Duration.zero,
      text: 'Reduced motion reasoning',
    );
    await tester.pumpWidget(host(event, disableAnimations: true));
    await tester.tap(find.byType(InkWell));
    await tester.pump();
    final expanded = find.byKey(const ValueKey('ai-process-details-expanded'));
    expect(expanded, findsOneWidget);
    final fade = find
        .ancestor(of: expanded, matching: find.byType(FadeTransition))
        .first;
    expect(tester.widget<FadeTransition>(fade).opacity.value, 1);
    await tester.tap(find.byType(InkWell));
    await tester.pump();
    expect(expanded, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('question details show readable answers and remain selectable', (
    tester,
  ) async {
    final event = AiProcessEvent(
      type: AiProcessEventType.action,
      elapsed: const Duration(seconds: 1),
      action: AiProcessingStep(
        name: 'request_user_input',
        arguments: {
          'questions': [
            {'id': 'target', 'question': 'Which folder?'},
          ],
        },
        succeeded: true,
        output: jsonEncode({
          'cancelled': false,
          'answers': {
            'target': {
              'answers': ['Project', 'Use the current folder'],
            },
          },
        }),
      ),
    );
    String? selected;
    await tester.pumpWidget(
      host(
        event,
        onSelectionChanged: (content) => selected = content?.plainText,
      ),
    );
    await tester.pumpAndSettle();
    expect(processText('Answers received'), findsOneWidget);
    expect(find.textContaining('Which folder?'), findsNothing);
    await tester.tap(find.byIcon(Symbols.chevron_right_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Questions and answers'), findsOneWidget);
    expect(
      find.text('Which folder?\nAnswer: Project\nUse the current folder'),
      findsOneWidget,
    );
    final region = tester.state<SelectableRegionState>(
      find.byType(SelectableRegion),
    );
    region.selectAll(SelectionChangedCause.toolbar);
    await tester.pump();
    expect(selected, contains('Use the current folder'));
    expect(selected, isNot(contains('"answers"')));
  });

  testWidgets('cancelled questions do not render tool JSON as an error', (
    tester,
  ) async {
    final output = jsonEncode({'cancelled': true, 'answers': {}});
    final event = AiProcessEvent(
      type: AiProcessEventType.action,
      elapsed: Duration.zero,
      action: AiProcessingStep(
        name: 'request_user_input',
        arguments: {
          'questions': [
            {'id': 'target', 'question': 'Which folder?'},
          ],
        },
        succeeded: false,
        output: output,
      ),
    );
    await tester.pumpWidget(host(event));
    await tester.pumpAndSettle();
    expect(processText('Question cancelled'), findsOneWidget);
    await tester.tap(find.byIcon(Symbols.chevron_right_rounded));
    await tester.pumpAndSettle();
    expect(find.text(output), findsNothing);
    expect(find.byType(ChatCodeBlock), findsNothing);
    expect(find.text('Which folder?\nQuestion cancelled'), findsOneWidget);
  });

  testWidgets(
    'full command preserves scripts, arguments and working directory in selection',
    (tester) async {
      const args = <String, Object?>{
        'executable': 'C:/Program Files/PowerShell/pwsh.exe',
        'arguments': [
          '-NoProfile',
          '-Command',
          "Write-Output 'hello world'\nWrite-Output done",
          '',
        ],
        'working_directory': 'C:/firmware/project',
      };
      final event = AiProcessEvent(
        type: AiProcessEventType.action,
        elapsed: Duration.zero,
        action: AiProcessingStep(
          name: 'run_command',
          arguments: args,
          succeeded: true,
          output: jsonEncode({'exit_code': 0, 'running': false}),
        ),
      );
      String? selected;
      await tester.pumpWidget(
        host(event, onSelectionChanged: (value) => selected = value?.plainText),
      );
      await tester.pumpAndSettle();
      final command = formatAiCommand(args);
      expect(processText(command), findsNothing);
      await tester.tap(find.byType(InkWell));
      await tester.pumpAndSettle();
      expect(processText('Full command'), findsOneWidget);
      expect(processText('Target'), findsNothing);
      expect(processText(command), findsOneWidget);
      expect(
        tester
            .widget<ChatCodeBlock>(find.byType(ChatCodeBlock))
            .initialSoftWrap,
        isFalse,
      );
      expect(tester.widget<Text>(processText(command)).softWrap, isFalse);
      expect(processText('Working directory'), findsOneWidget);
      expect(processText(args['working_directory'] as String), findsOneWidget);
      expect(processText(args['executable'] as String), findsNothing);
      final region = tester.state<SelectableRegionState>(
        find.byType(SelectableRegion),
      );
      region.selectAll(SelectionChangedCause.toolbar);
      await tester.pump();
      expect(selected, contains(command));
      expect(selected, contains('C:/firmware/project'));
      expect(tester.takeException(), isNull);
    },
  );

  for (final type in ThemeType.values) {
    for (final locale in ['en', 'zh']) {
      testWidgets(
        'reasoning expands, streams without closing, and deselects when hidden ($type/$locale)',
        (tester) async {
          const first = AiProcessEvent(
            type: AiProcessEventType.reasoning,
            elapsed: Duration.zero,
            text: 'Initial thought',
          );
          await tester.pumpWidget(
            host(first, type: type, locale: locale, thinking: true),
          );
          await tester.pumpAndSettle();
          expect(processText('Initial thought'), findsNothing);
          final trigger = tester.getRect(find.byType(InkWell));
          final timestamp = tester.getRect(processText('00:00.000'));
          expect(trigger.right, lessThan(timestamp.left));
          await tester.tapAt(
            Offset((trigger.right + timestamp.left) / 2, trigger.center.dy),
          );
          await tester.pumpAndSettle();
          expect(processText('Initial thought'), findsNothing);
          await tester.tap(processText('00:00.000'));
          await tester.pumpAndSettle();
          expect(processText('Initial thought'), findsNothing);
          final selection = tester.state<SelectableRegionState>(
            find.byType(SelectableRegion),
          );
          selection.clearSelection();
          selection.hideToolbar();
          await tester.pumpAndSettle();
          await tester.tap(find.byType(InkWell));
          await tester.pumpAndSettle();
          expect(processText('Initial thought'), findsOneWidget);
          const next = AiProcessEvent(
            type: AiProcessEventType.reasoning,
            elapsed: Duration.zero,
            text: 'Initial thought plus more',
          );
          await tester.pumpWidget(host(next, type: type, locale: locale));
          await tester.pumpAndSettle();
          expect(processText('Initial thought plus more'), findsOneWidget);
          final region = tester.state<SelectableRegionState>(
            find.byType(SelectableRegion),
          );
          bool hasSelection() => find.bySubtype<RichText>().evaluate().any(
            (element) => (element.renderObject! as RenderParagraph).selections
                .any((range) => !range.isCollapsed),
          );
          region.selectAll(SelectionChangedCause.toolbar);
          await tester.pump();
          expect(hasSelection(), isTrue);
          region.hideToolbar();
          await tester.pumpAndSettle();
          await tester.tap(find.byType(InkWell));
          await tester.pumpAndSettle();
          expect(processText('Initial thought plus more'), findsNothing);
          expect(hasSelection(), isFalse);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'open operation loses disclosure when completion has no extra detail',
    (tester) async {
      const start = AiProcessEvent(
        type: AiProcessEventType.status,
        elapsed: Duration.zero,
        operationId: 'one',
        toolName: 'write_file',
        toolArguments: {'path': 'a.txt', 'content': 'New file text'},
        status: AiResponseStatus.executingTools,
      );
      await tester.pumpWidget(host(start, stages: [start]));
      await tester.pumpAndSettle();
      expect(processText('Writing file · a.txt'), findsOneWidget);
      expect(find.textContaining('New file text'), findsNothing);
      await tester.tap(find.byType(InkWell));
      await tester.pumpAndSettle();
      expect(find.textContaining('New file text'), findsNothing);
      expect(processText('Writing file'), findsOneWidget);
      final finish = AiProcessEvent(
        type: AiProcessEventType.action,
        elapsed: const Duration(seconds: 1),
        operationId: 'one',
        action: AiProcessingStep(
          name: 'write_file',
          arguments: {'path': 'a.txt', 'content': 'New file text'},
          succeeded: true,
          output: 'Write completed',
        ),
      );
      await tester.pumpWidget(host(finish, stages: [start, finish]));
      await tester.pumpAndSettle();
      expect(processText('Wrote file · a.txt · Worked for 1s'), findsOneWidget);
      expect(processText('Writing file · a.txt'), findsNothing);
      expect(processText('Write completed'), findsNothing);
      expect(
        processText('Wrote the content to the target file.'),
        findsNothing,
      );
      expect(find.byType(InkWell), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'simple stages and target-only operations have no expansion affordance',
    (tester) async {
      const start = AiProcessEvent(
        type: AiProcessEventType.status,
        elapsed: Duration.zero,
        toolName: 'list_directory',
        toolArguments: {'path': 'folder'},
        status: AiResponseStatus.executingTools,
      );
      await tester.pumpWidget(host(start));
      await tester.pumpAndSettle();
      expect(processText('Listing directory · folder'), findsOneWidget);
      expect(find.byType(InkWell), findsNothing);
      expect(find.byIcon(Symbols.chevron_right_rounded), findsNothing);
      const approval = AiProcessEvent(
        type: AiProcessEventType.status,
        elapsed: Duration.zero,
        status: AiResponseStatus.awaitingApproval,
      );
      await tester.pumpWidget(host(approval));
      await tester.pumpAndSettle();
      final shield = tester.widget<Icon>(
        find.byIcon(Symbols.safety_check_rounded),
      );
      expect(shield.fill, 0);
      expect(find.byType(InkWell), findsNothing);
    },
  );

  testWidgets(
    'failure keeps summary visible and exposes actual error on expansion',
    (tester) async {
      final failure = AiProcessEvent(
        type: AiProcessEventType.action,
        elapsed: Duration.zero,
        action: AiProcessingStep(
          name: 'read_file',
          arguments: {'path': 'a.txt'},
          succeeded: false,
          output: 'Access denied details',
        ),
      );
      await tester.pumpWidget(host(failure));
      await tester.pumpAndSettle();
      expect(processText('Access denied details'), findsNothing);
      expect(processText('Failed: Read file: a.txt'), findsOneWidget);
      await tester.tap(find.byType(InkWell));
      await tester.pumpAndSettle();
      expect(processText('Access denied details'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('short file title keeps the full path in details', (
    tester,
  ) async {
    const path = '/workspace/notes/example.txt';
    final event = AiProcessEvent(
      type: AiProcessEventType.action,
      elapsed: Duration.zero,
      action: AiProcessingStep(
        name: 'read_file',
        arguments: {'path': path},
        succeeded: true,
        output: 'abc',
      ),
    );
    await tester.pumpWidget(host(event));
    expect(processText(path), findsNothing);
    await tester.tap(find.byType(InkWell));
    await tester.pumpAndSettle();
    expect(processText(path), findsOneWidget);
    expect(processText('Read the file content.'), findsNothing);
  });

  testWidgets('file content is not used as the operation description', (
    tester,
  ) async {
    final event = AiProcessEvent(
      type: AiProcessEventType.action,
      elapsed: Duration.zero,
      action: AiProcessingStep(
        name: 'read_file',
        arguments: {'path': 'note.txt'},
        succeeded: true,
        output: 'A short note.',
      ),
    );
    await tester.pumpWidget(host(event));
    await tester.pumpAndSettle();
    expect(find.byType(InkWell), findsNothing);
    expect(processText('A short note.'), findsNothing);
  });

  for (final (status, label) in [
    (AiResponseStatus.permissionReviewApproved, '自动审批通过'),
    (AiResponseStatus.permissionReviewDenied, '自动审批拒绝'),
    (AiResponseStatus.permissionReviewFailed, '自动审批失败'),
    (AiResponseStatus.manualApprovalGranted, '人工审批通过'),
    (AiResponseStatus.manualApprovalDenied, '人工审批拒绝'),
    (AiResponseStatus.manualApprovalCancelled, '人工审批已取消'),
    (AiResponseStatus.manualApprovalTimedOut, '人工审批超时'),
    (AiResponseStatus.customApprovalGranted, '自定义审批通过'),
    (AiResponseStatus.customApprovalNotGranted, '自定义规则未直接放行'),
  ]) {
    testWidgets('a file operation shows $label in its elapsed details', (
      tester,
    ) async {
      final (stageStatus, stageLabel) = switch (status) {
        AiResponseStatus.manualApprovalGranted ||
        AiResponseStatus.manualApprovalDenied ||
        AiResponseStatus.manualApprovalCancelled ||
        AiResponseStatus.manualApprovalTimedOut => (
          AiResponseStatus.awaitingApproval,
          '等待批准',
        ),
        AiResponseStatus.customApprovalGranted ||
        AiResponseStatus.customApprovalNotGranted => (
          AiResponseStatus.preparingTools,
          '正在准备工具调用',
        ),
        _ => (AiResponseStatus.reviewingPermission, '正在自动审批'),
      };
      final model = switch (status) {
        AiResponseStatus.permissionReviewApproved => 'gpt-5.4',
        AiResponseStatus.permissionReviewDenied => 'review-model',
        _ => null,
      };
      final effort = status == AiResponseStatus.permissionReviewApproved
          ? AiReasoningEffort.none
          : null;
      final reviewing = AiProcessEvent(
        type: AiProcessEventType.status,
        elapsed: const Duration(seconds: 1),
        status: stageStatus,
        operationId: 'file',
        toolName: 'read_file',
        model: model,
        reasoningEffort: effort,
        processingSpeed: effort == null ? null : AiProcessingSpeed.standard,
      );
      final outcome = AiProcessEvent(
        type: AiProcessEventType.status,
        elapsed: const Duration(seconds: 2),
        status: status,
        operationId: 'file',
        toolName: 'read_file',
      );
      final finish = AiProcessEvent(
        type: AiProcessEventType.action,
        elapsed: const Duration(seconds: 3),
        operationId: 'file',
        action: AiProcessingStep(
          name: 'read_file',
          arguments: {'path': 'note.txt'},
          succeeded:
              status == AiResponseStatus.permissionReviewApproved ||
              status == AiResponseStatus.manualApprovalGranted ||
              status == AiResponseStatus.customApprovalGranted,
        ),
      );
      await tester.pumpWidget(
        host(finish, locale: 'zh', stages: [reviewing, outcome, finish]),
      );
      expect(processText(label), findsNothing);
      expect(find.textContaining('模型：'), findsNothing);
      await tester.tap(find.byType(InkWell));
      await tester.pumpAndSettle();
      expect(
        processText(stageLabel),
        stageStatus == AiResponseStatus.preparingTools
            ? findsNothing
            : findsOneWidget,
      );
      expect(processText(label), findsOneWidget);
      if (status == AiResponseStatus.permissionReviewDenied ||
          status == AiResponseStatus.manualApprovalDenied) {
        expect(tester.widget<Icon>(find.byIcon(Symbols.block_rounded)).fill, 0);
      }
      if (model != null) {
        final modelLine = find.text('自动审批模型：$model');
        expect(modelLine, findsOneWidget);
        expect(
          tester.getTopLeft(modelLine).dy,
          lessThan(tester.getTopLeft(processText(stageLabel)).dy),
        );
      } else {
        expect(find.textContaining('模型：'), findsNothing);
      }
      expect(
        find.text('处理速度：标准'),
        effort == null ? findsNothing : findsOneWidget,
      );
      expect(
        find.text('思考强度：关闭'),
        effort == null ? findsNothing : findsOneWidget,
      );
      expect(
        find.text('00:01.000'),
        stageStatus == AiResponseStatus.preparingTools
            ? findsOneWidget
            : findsNWidgets(2),
      );
      expect(find.text('00:02.000'), findsOneWidget);
      expect(find.textContaining(' · 用时 2 秒'), findsOneWidget);
      expect(find.text('用时 2 秒'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'a skipped approval shows the configured reviewer as not called',
    (tester) async {
      const skipped = AiProcessEvent(
        type: AiProcessEventType.status,
        status: AiResponseStatus.permissionReviewSkipped,
        operationId: 'file',
        toolName: 'read_file',
        model: 'deepseek-flash',
        reasoningEffort: AiReasoningEffort.none,
        elapsed: Duration(seconds: 1),
      );
      await tester.pumpWidget(host(skipped, stages: [skipped]));
      await tester.tap(find.byType(InkWell));
      await tester.pumpAndSettle();
      expect(
        find.text('Automatic approval model: deepseek-flash (not called)'),
        findsOneWidget,
      );
      expect(find.text('Reasoning effort: Off'), findsOneWidget);
      expect(find.text('Model: deepseek-flash'), findsNothing);
    },
  );

  for (final (locale, reason) in [
    (
      'en',
      'This command involves disk or partition operations and is blocked in automatic approval mode.',
    ),
    ('zh', '命令涉及磁盘或分区操作，自动审批模式下不会执行。'),
  ]) {
    testWidgets('a blocked disk command explains the reason in $locale', (
      tester,
    ) async {
      final event = AiProcessEvent(
        type: AiProcessEventType.action,
        elapsed: const Duration(seconds: 1),
        action: AiProcessingStep(
          name: 'run_command',
          arguments: {'executable': 'diskpart.exe'},
          succeeded: false,
          output: '{"ok":false,"error_code":"command_automaticDiskWrite"}',
        ),
      );
      await tester.pumpWidget(host(event, locale: locale));
      await tester.tap(find.byType(InkWell));
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<ChatCodeBlock>(find.byType(ChatCodeBlock))
            .map((block) => block.text),
        contains(reason),
      );
    });
  }

  testWidgets('a web operation expands its stages, not HTTP content or JSON', (
    tester,
  ) async {
    const url = 'https://docs.example.com/path/index.html';
    const prepare = AiProcessEvent(
      type: AiProcessEventType.status,
      elapsed: Duration.zero,
      status: AiResponseStatus.preparingTools,
      operationId: 'web',
      toolName: 'read_webpage',
    );
    const approval = AiProcessEvent(
      type: AiProcessEventType.status,
      elapsed: Duration(seconds: 1),
      status: AiResponseStatus.awaitingApproval,
      operationId: 'web',
      toolName: 'read_webpage',
    );
    const running = AiProcessEvent(
      type: AiProcessEventType.status,
      elapsed: Duration(seconds: 2),
      status: AiResponseStatus.accessingWeb,
      operationId: 'web',
      toolName: 'read_webpage',
    );
    final finish = AiProcessEvent(
      type: AiProcessEventType.action,
      elapsed: const Duration(seconds: 3),
      operationId: 'web',
      action: AiProcessingStep(
        name: 'read_webpage',
        arguments: {'url': url},
        succeeded: true,
        output: '<!DOCTYPE html><html>RAW_HTTP_MARKER</html>',
      ),
    );
    await tester.pumpWidget(
      host(finish, stages: [prepare, approval, running, finish]),
    );
    await tester.pumpAndSettle();
    expect(
      processText('Accessed webpage docs.example.com · Worked for 3s'),
      findsOneWidget,
    );
    expect(processText('Preparing tool calls'), findsNothing);
    expect(processText(url), findsNothing);
    await tester.tap(find.byType(InkWell));
    await tester.pumpAndSettle();
    expect(processText('Preparing tool calls'), findsNothing);
    expect(processText('Waiting for approval'), findsOneWidget);
    expect(processText('Accessing webpage'), findsNothing);
    expect(processText(url), findsOneWidget);
    expect(processText('Read the webpage content.'), findsNothing);
    expect(find.textContaining('RAW_HTTP_MARKER'), findsNothing);
    expect(find.textContaining('"url"'), findsNothing);
    expect(
      tester.widget<Icon>(find.byIcon(Symbols.safety_check_rounded)).fill,
      0,
    );
    expect(tester.takeException(), isNull);
  });

  for (final locale in ['en', 'zh']) {
    for (final state in [
      'running',
      'exited',
      'failed',
      'timeout',
      'stopped',
      'stopping',
      'invalid_result',
    ]) {
      testWidgets(
        'command displays a short target and actual result: $locale/$state',
        (tester) async {
          const executable = 'C:/tools/flasher.exe';
          final succeeded = ![
            'failed',
            'timeout',
            'stopped',
            'stopping',
          ].contains(state);
          final event = AiProcessEvent(
            type: AiProcessEventType.action,
            elapsed: const Duration(seconds: 2),
            action: AiProcessingStep(
              name: 'run_command',
              arguments: {'executable': executable},
              succeeded: succeeded,
              output: state == 'invalid_result'
                  ? 'Invalid result'
                  : jsonEncode({
                      'ok': succeeded,
                      'process_id': 'process-0',
                      'running': state == 'running' || state == 'stopping',
                      'exit_code': state == 'exited'
                          ? 0
                          : state == 'failed'
                          ? 7
                          : null,
                      'timed_out': state == 'timeout',
                      'stopped': [
                        'stopped',
                        'stopping',
                        'timeout',
                      ].contains(state),
                      'output': state == 'failed' ? 'Device not found' : '',
                    }),
            ),
          );
          await tester.pumpWidget(host(event, locale: locale, width: 540));
          await tester.pumpAndSettle();
          final l10n = AppLocalizations.of(
            tester.element(find.byType(AiProcessEventView)),
          );
          final label = switch (state) {
            'running' => l10n.aiCommandStarted('flasher.exe'),
            'exited' => l10n.aiCommandFinished('flasher.exe'),
            'failed' => l10n.aiCommandFailed('flasher.exe'),
            'stopping' => l10n.aiCommandStopping('flasher.exe'),
            'timeout' => l10n.aiCommandTimedOut('flasher.exe'),
            'stopped' => l10n.aiProcessStoppedLabel('flasher.exe'),
            _ => l10n.aiActionUnknown,
          };
          expect(processText(label), findsOneWidget);
          expect(processText(executable), findsNothing);
          await tester.tap(find.byType(InkWell));
          await tester.pumpAndSettle();
          expect(processText(executable), findsOneWidget);
          final summary = switch (state) {
            'running' => l10n.aiProcessRunningSummary,
            'exited' => l10n.aiProcessExitedSummary(0),
            'failed' => l10n.aiProcessExitedSummary(7),
            'timeout' => l10n.aiProcessTimedOutSummary,
            'stopped' => l10n.aiProcessStoppedSummary,
            'stopping' => l10n.aiProcessStoppingSummary,
            _ => null,
          };
          expect(
            processText(l10n.aiOperationSummary),
            summary == null ? findsNothing : findsOneWidget,
          );
          if (summary != null) expect(processText(summary), findsOneWidget);
          expect(find.textContaining('"process_id"'), findsNothing);
          if (state == 'failed') {
            expect(processText('Device not found'), findsOneWidget);
            final errorBlock = tester.widget<ChatCodeBlock>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is ChatCodeBlock &&
                    widget.text == 'Device not found',
              ),
            );
            expect(errorBlock.language, 'text');
            expect(errorBlock.maxBodyHeight, 160);
            expect(errorBlock.initialSoftWrap, isTrue);
          }
          expect(processText('Run local command: $executable'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'process output detail reports process state without repeating the operation',
    (tester) async {
      final event = AiProcessEvent(
        type: AiProcessEventType.action,
        elapsed: const Duration(seconds: 3),
        operationId: 'read',
        action: AiProcessingStep(
          name: 'read_process',
          arguments: {'process_id': 'process-0'},
          succeeded: true,
          output: jsonEncode({
            'running': false,
            'exit_code': 0,
            'output': 'Done',
          }),
        ),
      );
      await tester.pumpWidget(
        host(
          event,
          stages: [
            for (final status in [
              AiResponseStatus.preparingTools,
              AiResponseStatus.executingTools,
            ])
              AiProcessEvent(
                type: AiProcessEventType.status,
                status: status,
                toolName: 'read_process',
                elapsed: const Duration(seconds: 2),
                operationId: 'read',
              ),
            event,
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(
        processText('Read process output · process-0 · Worked for 1s'),
        findsOneWidget,
      );
      await tester.tap(find.byType(InkWell));
      await tester.pumpAndSettle();
      expect(processText('00:02.000'), findsOneWidget);
      expect(processText('Preparing tool calls'), findsNothing);
      expect(processText('process-0'), findsNothing);
      expect(processText('The process exited with code 0.'), findsOneWidget);
      expect(processText('Read process output: process-0'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('wrapped operation keeps disclosure beside the final text line', (
    tester,
  ) async {
    const executable =
        'C:/tools/firmware_download_tools/flash_download_tool_3.9.7/firmware_download_run.exe';
    final event = AiProcessEvent(
      type: AiProcessEventType.action,
      elapsed: const Duration(seconds: 1),
      action: AiProcessingStep(
        name: 'run_command',
        arguments: {'executable': executable},
        succeeded: true,
        output: jsonEncode({'running': true, 'process_id': 'process-0'}),
      ),
    );
    String? selected;
    await tester.pumpWidget(
      host(
        event,
        onSelectionChanged: (content) => selected = content?.plainText,
      ),
    );
    await tester.pumpAndSettle();
    final title = processText('Process started · firmware_download_run.exe');
    final titleText = tester
        .widget<Text>(title)
        .textSpan!
        .toPlainText(includePlaceholders: false);
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: title, matching: find.bySubtype<RichText>()).first,
    );
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: titleText.length),
    );
    expect(boxes.length, greaterThan(1));
    final last = boxes.last;
    final end = paragraph.localToGlobal(
      Offset(last.right, (last.top + last.bottom) / 2),
    );
    final arrow = tester.getRect(find.byIcon(Symbols.chevron_right_rounded));
    expect(arrow.left - end.dx, closeTo(4 * 1.3, .1));
    expect(arrow.center.dy, closeTo(end.dy, 4));
    final timestamp = tester.getRect(processText('00:01.000'));
    expect(arrow.right, lessThan(timestamp.left));
    await tester.tap(find.byIcon(Symbols.chevron_right_rounded));
    await tester.pumpAndSettle();
    expect(processText(executable), findsOneWidget);
    final region = tester.state<SelectableRegionState>(
      find.byType(SelectableRegion),
    );
    region.selectAll(SelectionChangedCause.toolbar);
    await tester.pump();
    expect(selected, contains(executable));
    expect(selected, isNot(contains('\uFFFC')));
    expect(tester.takeException(), isNull);
  });

  for (final type in ThemeType.values) {
    testWidgets('disclosure arrow and hover match elapsed header ($type)', (
      tester,
    ) async {
      const thought = AiProcessEvent(
        type: AiProcessEventType.reasoning,
        elapsed: Duration.zero,
        text: 'A real reasoning excerpt.',
      );
      await tester.pumpWidget(host(thought, type: type, width: 440));
      await tester.pumpAndSettle();
      final theme = MaterialPalette.create(type);
      Color? titleColor() =>
          tester.widget<Text>(processText('Model reasoning')).style?.color;
      Color? arrowColor() =>
          tester.widget<Icon>(find.byIcon(Symbols.chevron_right_rounded)).color;
      expect(titleColor(), theme.textColorTertiary);
      expect(arrowColor(), theme.textColorTertiary);
      var rotation = tester.widget<AnimatedRotation>(
        find.byType(AnimatedRotation),
      );
      expect(rotation.turns, 0);
      expect(rotation.duration, const Duration(milliseconds: 150));
      final titleParagraph = tester.renderObject<RenderParagraph>(
        find
            .descendant(
              of: processText('Model reasoning'),
              matching: find.bySubtype<RichText>(),
            )
            .first,
      );
      final lastBox = titleParagraph
          .getBoxesForSelection(
            const TextSelection(baseOffset: 0, extentOffset: 15),
          )
          .last;
      expect(
        tester.getTopLeft(find.byIcon(Symbols.chevron_right_rounded)).dx -
            titleParagraph.localToGlobal(Offset(lastBox.right, 0)).dx,
        closeTo(4 * 1.3, .1),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(760, 550));
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(processText('Model reasoning')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 75));
      expect(titleColor(), isNot(theme.textColorTertiary));
      await tester.pumpAndSettle();
      expect(titleColor(), theme.textColorPrimary);
      expect(arrowColor(), theme.textColorPrimary);
      await tester.tap(processText('Model reasoning'));
      await tester.pumpAndSettle();
      rotation = tester.widget<AnimatedRotation>(find.byType(AnimatedRotation));
      expect(rotation.turns, .25);
      expect(processText('A real reasoning excerpt.'), findsOneWidget);
      await mouse.moveTo(const Offset(760, 550));
      await tester.pumpAndSettle();
      expect(titleColor(), theme.textColorTertiary);
      expect(arrowColor(), theme.textColorTertiary);
      expect(tester.takeException(), isNull);
    });
  }
}
