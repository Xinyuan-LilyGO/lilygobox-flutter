import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/rendering.dart' show RenderDecoratedBox;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lilygobox/app/navigation/provider.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/delegates.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/material_palette.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/core/widgets/title_bar_icon_button.dart';
import 'package:lilygobox/features/assistant/data/agent_package.dart';
import 'package:lilygobox/features/assistant/data/agent_storage.dart';
import 'package:lilygobox/features/assistant/data/conversation_codec.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/presentation/pages/task_topology_page.dart';
import 'package:lilygobox/features/assistant/state/agent_workspace_provider.dart';
import 'package:lilygobox/features/assistant/state/storage_controller.dart';
import 'package:lilygobox/generated/l10n/app_localizations.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqlite3/sqlite3.dart';

import 'assistant_test_scope.dart';

// 模拟旧版本在部分卡片已经注册后发生恢复错误，已打开的实例仍在内存中。
class _InterruptedRead extends MapView<String, Object?> {
  _InterruptedRead(super.map);

  @override
  Object? operator [](Object? key) {
    if (key == 'selectedId') throw const FormatException('模拟恢复中断');
    return super[key];
  }
}

class _Storage extends AgentStorage {
  _Storage(String path) : super(path: path);

  int failures = 0;
  int writes = 0;
  final reloaded = <String>[];
  Completer<void>? readGate;
  int readFailures = 0;
  Completer<void>? gate;
  final started = Completer<void>();
  Completer<void>? committed;
  Map<String, Object?>? interrupted;

  @override
  Future<Object?> request(
    String operation, [
    Map<String, Object?> args = const {},
  ]) {
    if (operation == 'readWorkflowData' && readFailures > 0) {
      readFailures--;
      return Future.error(StateError('模拟数据库暂时无法读取'));
    }
    if (operation == 'readConversation') {
      reloaded.add(args['id'] as String);
      if (readGate case final wait?) {
        return wait.future.then((_) => super.request(operation, args));
      }
    }
    if (operation == 'readWorkflowData' && interrupted != null) {
      final data = interrupted!;
      interrupted = null;
      return Future.value(_InterruptedRead(data));
    }
    return super.request(operation, args);
  }

  @override
  Future<void> saveWorkflow(Object value) async {
    writes++;
    if (gate != null) {
      if (!started.isCompleted) started.complete();
      await gate!.future;
    }
    if (failures > 0) {
      failures--;
      throw StateError('模拟写入失败');
    }
    await super.saveWorkflow(value);
    if (committed case final done? when !done.isCompleted) done.complete();
  }
}

Map<String, Object?> _message() =>
    ConversationCodec.message(
        const AiMessage(id: 'm', role: 'assistant', content: '原始消息'),
      )
      ..['events'] = <Map<String, Object?>>[
        {'type': 'status', 'elapsed': 23, 'status': 'preparingTools'},
        {
          'type': 'status',
          'elapsed': null,
          'status': 'executingTools',
          'operationId': 'op',
        },
        {'type': 'status', 'elapsed': 31, 'status': 'awaitingReply'},
      ];

Map<String, Object?> _sample({bool badMessage = false}) => {
  'version': 1,
  'selectedId': '1-0',
  'canvas': {
    '1-0': [10.0, 20.0],
  },
  'connections': [
    {'fromId': '1-3', 'toId': '1-4'},
  ],
  'sessions': [
    for (var i = 0; i < 8; i++)
      <String, Object?>{
        'id': '1-$i',
        'title': '卡片$i',
        'task': '',
        'kind': i < 3 ? 'primary' : 'permanent',
        'parentId': i < 3 ? null : '1-0',
        'conversation': {
          'model': '',
          'serviceId': '',
          'messages': [
            if (i == 0) _message(),
            if (i == 0 && badMessage) _message(),
          ],
          'history': [
            if (i == 0) {'role': 'assistant', 'content': '原始上下文'},
          ],
        },
      },
  ],
};

void main() {
  late Directory dir;
  late _Storage storage;
  late ThemeProvider theme;
  late LanguageProvider language;
  late AppShellProvider shell;
  late SplitViewProvider split;
  late AssistantTestScope scope;
  AiWorkspaceProvider? active;

  Future<AiWorkspaceProvider> open() async {
    final w = active = AiWorkspaceProvider(scope.provider);
    await w.initialized;
    return w;
  }

  Future<void> start({http.Client? client}) async {
    storage = _Storage('${dir.path}/test.db');
    scope = await createAssistantTestScope(
      client: client,
      theme: theme,
      language: language,
      shell: shell,
      splitView: split,
      storage: storage,
    );
    await scope.provider.initialized;
    await scope.provider.saveService(
      name: '测试',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.invalid/v1',
      models: ['dummy'],
      apiKey: 'test',
    );
  }

  Future<void> close() async {
    active?.dispose();
    active = null;
    scope.dispose();
    await storage.close();
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('workspace-recovery-');
    theme = ThemeProvider();
    language = LanguageProvider();
    shell = AppShellProvider();
    split = SplitViewProvider();
    await start();
  });

  tearDown(() async {
    await close();
    theme.dispose();
    language.dispose();
    shell.dispose();
    split.dispose();
    await dir.delete(recursive: true);
  });

  for (final tool in ['resume_agent', 'send_agent_message']) {
    test('$tool loads only the background child and persists its reply', () async {
      await close();
      final request = Completer<String>();
      final release = Completer<void>();
      await start(client: MockClient((r) async {
        if (!request.isCompleted) request.complete(utf8.decode(r.bodyBytes));
        await release.future;
        return http.Response(jsonEncode({
          'choices': [
            {'message': {'role': 'assistant', 'content': 'background-result'}},
          ],
        }), 200);
      }));
      final sample = _sample();
      final sessions = sample['sessions'] as List;
      sessions[3]['conversation'] = {
        ...sessions[0]['conversation'] as Map,
        'serviceId': scope.provider.services.first.id,
        'model': 'dummy',
      };
      await storage.saveWorkflow(sample);
      final w = await open();
      final child = w.find('1-3')!;
      expect(child.conversationLoaded, isFalse);
      final finished = Completer<void>();
      var live = false;
      w.addListener(() {
        final reply = child.latestProcessMessage;
        if (child.busy && reply != null && reply.id != 'm') live = true;
        if (!child.busy &&
            reply?.content == 'background-result' &&
            !finished.isCompleted) {
          finished.complete();
        }
      });
      await w.find('1-0')!.assistant.workspaceToolHandler!(tool, {
        'agent_id': child.id, 'message': 'background-input',
      });
      try {
        final body = await request.future.timeout(const Duration(seconds: 5));
        expect(body, contains('原始上下文'));
        expect(child.conversationLoaded, isTrue);
        expect(live, isTrue);
        expect(w.find('1-4')!.conversationLoaded, isFalse);
      } finally {
        release.complete();
      }
      await finished.future.timeout(const Duration(seconds: 5));
      expect(child.unreadTurnResult, AiResponseStatus.completed);
      w.select(child.id);
      await w.flush();
      await close();
      await start();
      final reopened = await open();
      final restored = reopened.find(child.id)!;
      expect(reopened.selectedId, child.id);
      expect(restored.conversationLoaded, isFalse);
      expect(restored.unreadTurnResult, AiResponseStatus.completed);
      expect(reopened.find('1-4')!.unreadTurnResult, isNull);
      await reopened.ensureConversationLoaded(child.id);
      expect(restored.unreadTurnResult, AiResponseStatus.completed);
      final messages = restored.assistant.messages;
      expect(messages.first.content, '原始消息');
      expect(messages.last.content, 'background-result');

      final savedRead = storage.committed = Completer<void>();
      reopened.activeConversationId = child.id;
      expect(restored.unreadTurnResult, isNull);
      await savedRead.future.timeout(const Duration(seconds: 5));
      await close();
      await start();
      expect((await open()).find(child.id)!.unreadTurnResult, isNull);
    });
  }

  test('running card restores an unread interruption after restart', () async {
    await close();
    final started = Completer<void>();
    final response = Completer<http.Response>();
    await start(client: MockClient((_) {
      started.complete();
      return response.future;
    }));
    final w = await open();
    final card = await w.createPrimary(title: 'Running card', task: '');
    card.assistant.autoSaveMemory = false;
    final turn = card.assistant.sendMessage('Wait for the reply');
    try {
      await started.future.timeout(const Duration(seconds: 5));
      expect(card.busy, isTrue);
      expect(card.unreadTurnResult, isNull);
      await w.flush();
      final snapshot = await storage.request('readWorkflowData') as Map;
      expect(snapshot['sessions'].single['unreadTurnResult'], 'stopped');
      w.dispose();
      active = null;
      await w.flush();
    } finally {
      response.complete(http.Response('{}', 200));
      await turn;
    }
    await close();
    await start();
    final restored = await open();
    expect(restored.find(card.id)!.busy, isFalse);
    expect(restored.find(card.id)!.unreadTurnResult, AiResponseStatus.stopped);
    await restored.ensureConversationLoaded(card.id);
    final reply = restored.find(card.id)!.assistant.messages.last;
    expect(reply.status, AiResponseStatus.stopped);
    expect(reply.interrupted, isTrue);
    restored.activeConversationId = card.id;
    expect(restored.find(card.id)!.unreadTurnResult, isNull);
    await restored.flush();
    await close();
    await start();
    final reopened = await open();
    expect(reopened.find(card.id)!.unreadTurnResult, isNull);
    await reopened.ensureConversationLoaded(card.id);
    expect(reopened.find(card.id)!.assistant.messages.last.interrupted, isTrue);
  });

  test('耗时缺失时保留事件、操作标识和后续时间', () {
    final raw = _message();
    final events = raw['events'] as List;
    events.first.remove('elapsed');
    for (final value in [null, 'bad', -2, false]) {
      events[1]['elapsed'] = value;
      final message = ConversationCodec.read(raw);
      expect(message.processEvents.map((e) => e.elapsed.inMicroseconds), [
        0,
        0,
        31,
      ]);
      expect(message.processEvents[1].operationId, 'op');
    }
  });

  test('主卡片的耗时为空不影响五个子卡片，新增卡片写入后能关闭数据库并重开', () async {
    await storage.saveWorkflow(_sample());
    final w = await open();
    expect(w.persistenceError, isNull);
    expect(w.unavailableAgentCount, 0);
    expect(w.sessions, hasLength(8));
    expect(w.sessions.where((s) => s.parentId == '1-0'), hasLength(5));
    expect(w.find('1-0')!.conversationLoaded, isFalse);
    await w.ensureConversationLoaded('1-0');
    final reply = w.find('1-0')!.assistant.messages.single;
    expect(reply.processEvents.map((e) => e.elapsed.inMicroseconds), [
      23,
      23,
      31,
    ]);
    final added = await w.createPrimary(title: '新卡片', task: '');
    await w.flush();
    await close();
    await start();
    final reopened = await open();
    expect(reopened.sessions, hasLength(9));
    expect(reopened.find(added.id)?.title, '新卡片');
    await reopened.ensureConversationLoaded('1-0');
    expect(reopened.find('1-0')!.assistant.messages.single.content, '原始消息');
    expect(reopened.isConnected('1-3', '1-4'), isTrue);
    expect(reopened.persistenceError, isNull);
  });

  test('结构错误的会话连同下级留在原库，其他卡片和画布可以继续保存', () async {
    final original = _sample(badMessage: true);
    await storage.saveWorkflow(original);
    final w = await open();
    expect(w.restoreFailed, isFalse);
    expect(w.unavailableAgentCount, 6);
    expect(w.sessions, hasLength(2));
    final added = await w.createPrimary(title: '正常', task: '');
    await w.flush();
    w.updateCanvasPositions({
      added.id: [2, 3],
    });
    await w.flush();
    final snapshot = await storage.request('readWorkflowData') as Map;
    expect(snapshot['sessions'], hasLength(9));
    expect(snapshot['connections'], original['connections']);
    expect(snapshot['canvas']['1-0'], [10.0, 20.0]);
    for (final raw in (original['sessions'] as List).cast<Map>()) {
      if (raw['id'] == '1-1' || raw['id'] == '1-2') continue;
      expect(
        (snapshot['sessions'] as List).singleWhere((s) => s['id'] == raw['id']),
        raw,
      );
    }
    await close();
    await start();
    final reopened = await open();
    expect(reopened.find(added.id), isNotNull);
    expect(reopened.unavailableAgentCount, 6);
  });

  test('损坏的会话行不被覆盖，完整导出仍然拒绝坏数据', () async {
    await storage.saveWorkflow(_sample());
    final db = sqlite3.open(storage.databasePath!);
    try {
      db.execute("UPDATE state SET value='{' WHERE key='conversation:1-0'");
      final w = await open();
      expect(w.unavailableAgentCount, 6);
      final added = await w.createPrimary(title: '正常', task: '');
      await w.flush();
      expect(
        db
            .select("SELECT value FROM state WHERE key='conversation:1-0'")
            .single['value'],
        '{',
      );
      expect(
        db.select('SELECT 1 FROM state WHERE key=?', [
          'conversation:${added.id}',
        ]),
        hasLength(1),
      );
      await expectLater(storage.request('exportSnapshot'), throwsStateError);
    } finally {
      db.close();
    }
  });

  test('故障主卡移入回收站不改原文，未选的下级可用，重启还原后仍可重新加载', () async {
    await storage.saveWorkflow(_sample());
    final db = sqlite3.open(storage.databasePath!);
    try {
      String? original() =>
          db
                  .select(
                    "SELECT value FROM state WHERE key='conversation:1-0'",
                  )
                  .firstOrNull?['value']
              as String?;
      final valid = original()!;
      db.execute("UPDATE state SET value='{' WHERE key='conversation:1-0'");
      final w = await open();
      final normal = w.find('1-1');
      w.updateCanvasPositions({
        '1-0': [142, 315],
      });
      await w.recycleCanvasNodes({'1-0'});
      expect(w.recycledAgents.single.id, '1-0');
      expect(w.recycledAgents.single.position, [142, 315]);
      expect(w.canvasPositions, isNot(contains('1-0')));
      expect(w.unavailableAgentCount, 0);
      expect(w.sessions, hasLength(7));
      expect(w.find('1-1'), same(normal));
      expect(w.isConnected('1-3', '1-4'), isTrue);
      expect(w.sessions.any((s) => s.parentId == '1-0'), isFalse);
      await w.flush();
      expect(original(), '{');
      await storage.request('stats');
      await storage.request('exportSnapshot');
      await close();
      await start();
      final restored = await open();
      expect(restored.restoreFailed, isFalse);
      expect(restored.recycledAgents.single.id, '1-0');
      expect(restored.sessions, hasLength(7));
      await restored.restoreRecycledAgent('1-0');
      expect(restored.recycledAgents, isEmpty);
      expect(restored.unavailableAgents.keys, ['1-0']);
      expect(restored.canvasPositions['1-0'], [142, 315]);
      await restored.flush();
      expect(original(), '{');
      db.execute("UPDATE state SET value=? WHERE key='conversation:1-0'", [
        valid,
      ]);
      await restored.retryUnavailableAgent('1-0');
      expect(restored.find('1-0')!.assistant.messages.single.content, '原始消息');
      expect(restored.unavailableAgentCount, 0);
    } finally {
      db.close();
    }
  });

  test('回收事务失败不提前移除卡片，混选只回收指定节点且不会丢失原始消息', () async {
    await storage.saveWorkflow(_sample(badMessage: true));
    final w = await open();
    await w.flush();
    final normal = w.find('1-1');
    const ids = {'1-0', '1-1', '1-3'};
    // 索引在会话行之后落库。在最后一步失败，才能验证混选事务真正回滚。
    final db = sqlite3.open(storage.databasePath!);
    try {
      db.execute(
        "CREATE TRIGGER block_recycle BEFORE UPDATE ON state "
        "WHEN NEW.key='workflow' BEGIN SELECT RAISE(ABORT,'回收失败'); END",
      );
      await expectLater(w.recycleCanvasNodes(ids), throwsStateError);
      expect(
        db.select("SELECT 1 FROM state WHERE key LIKE 'conversation:%'"),
        hasLength(8),
      );
      db.execute('DROP TRIGGER block_recycle');
    } finally {
      db.close();
    }
    expect(w.recycledAgents, isEmpty);
    expect(w.unavailableAgentCount, 6);
    expect(w.find('1-1'), same(normal));
    expect(w.recycleBusy, isFalse);
    expect(w.unavailableAgents['1-3']!.waitingForParent, isTrue);
    await w.recycleCanvasNodes(ids);
    expect(w.recycledAgents.map((e) => e.id), unorderedEquals(ids));
    expect(w.find('1-1'), isNull);
    expect(w.find('1-4'), isNotNull);
    expect(w.sessions, hasLength(5));
    await w.flush();
    final raw = await storage.request('readConversation', {'id': '1-0'}) as Map;
    expect(raw['messages'], hasLength(2));
    await close();
    await start();
    final reopened = await open();
    expect(reopened.restoreFailed, isFalse);
    expect(reopened.recycledAgents.map((e) => e.id), unorderedEquals(ids));
    storage.failures = 1;
    await expectLater(reopened.restoreRecycledAgents(ids), throwsStateError);
    expect(reopened.recycledAgents.map((e) => e.id), unorderedEquals(ids));
    expect(reopened.unavailableAgents, isEmpty);
    expect(reopened.find('1-1'), isNull);
    await reopened.restoreRecycledAgents(ids);
    expect(reopened.unavailableAgents['1-3']!.waitingForParent, isTrue);
    expect(reopened.find('1-1'), isNotNull);
    expect(reopened.recycledAgents, isEmpty);
    await reopened.flush();
    expect(reopened.unavailableConnections.any((e) => !e.isHierarchy), isTrue);
  });

  test('只删除等待中的中间卡，保留孙卡与最近的上级，重启后可一起重读', () async {
    final data = _sample(badMessage: true);
    final records = data['sessions'] as List;
    records[5]['parentId'] = '1-3';
    await storage.saveWorkflow(data);
    final w = await open();
    await w.recycleCanvasNodes({'1-3'});
    expect(w.recycledAgents.single.id, '1-3');
    expect(w.unavailableAgents['1-5']!.parentId, '1-0');
    expect(w.unavailableAgents['1-5']!.waitingForParent, isTrue);
    expect(storage.reloaded, isEmpty);
    await w.flush();
    await close();
    await start();
    final reopened = await open();
    expect(reopened.restoreFailed, isFalse);
    expect(reopened.unavailableAgents['1-5']!.parentId, '1-0');
    await reopened.restoreRecycledAgent('1-3');
    expect(reopened.unavailableAgents['1-3']!.waitingForParent, isTrue);
    final db = sqlite3.open(storage.databasePath!);
    try {
      db.execute(
        r"UPDATE state SET value=json_remove(value, '$.messages[1]') WHERE key='conversation:1-0'",
      );
    } finally {
      db.close();
    }
    await reopened.retryUnavailableAgent('1-0');
    expect(reopened.sessions, hasLength(8));
    expect(reopened.find('1-5')!.parentId, '1-0');
    expect(reopened.isConnected('1-3', '1-4'), isTrue);
  });

  test('回收站的原始会话只能在永久删除对应项时清理，其他回收和活动卡不受影响', () async {
    await storage.saveWorkflow(_sample(badMessage: true));
    final w = await open();
    await w.recycleCanvasNodes({'1-0', '1-3'});
    await w.permanentlyDeleteRecycledAgents(['1-0']);
    await w.flush();
    final db = sqlite3.open(storage.databasePath!);
    try {
      expect(
        db.select("SELECT 1 FROM state WHERE key='conversation:1-0'"),
        isEmpty,
      );
      expect(
        db.select("SELECT 1 FROM state WHERE key='conversation:1-3'"),
        hasLength(1),
      );
    } finally {
      db.close();
    }
    await close();
    await start();
    final reopened = await open();
    expect(reopened.restoreFailed, isFalse);
    expect(reopened.recycledAgents.single.id, '1-3');
    await reopened.restoreRecycledAgent('1-3');
    expect(reopened.find('1-3'), isNotNull);
    expect(reopened.sessions, hasLength(7));
    expect(reopened.isConnected('1-3', '1-4'), isTrue);
  });

  test('删除中等待事务完成，重复点击和重读不能抢先覆盖，退出刷新等待同一次提交', () async {
    await storage.saveWorkflow(_sample(badMessage: true));
    final w = await open();
    await w.flush();
    storage.gate = Completer<void>();
    final deleting = w.recycleCanvasNodes({'1-0'});
    await storage.started.future;
    expect(w.canRecycleUnavailable, isFalse);
    expect(w.unavailableAgents, contains('1-0'));
    expect(w.recycledAgents, isEmpty);
    await w.recycleCanvasNodes({'1-0'});
    await w.retryUnavailableAgent('1-0');
    expect(storage.reloaded, isEmpty);
    var flushed = false;
    final flushing = w.flush().then((_) {
      flushed = true;
    });
    await Future<void>.delayed(Duration.zero);
    expect(flushed, isFalse);
    storage.gate!.complete();
    await deleting;
    await flushing;
    expect(w.recycledAgents.single.id, '1-0');
    expect(w.unavailableAgentCount, 0);
  });

  test('混选提交时正常卡被其他操作回收，不重复登记或覆盖较新的快照', () async {
    await storage.saveWorkflow(_sample(badMessage: true));
    final w = await open();
    await w.flush();
    storage.gate = Completer<void>();
    final deleting = w.recycleCanvasNodes({'1-0', '1-1'});
    await storage.started.future;
    try {
      w.rename('1-1', '更新后的卡片');
      w.remove('1-1');
    } finally {
      storage.gate!.complete();
    }
    await deleting;
    await w.flush();
    await close();
    await start();
    final reopened = await open();
    expect(reopened.restoreFailed, isFalse);
    expect(
      reopened.recycledAgents.map((e) => e.id),
      unorderedEquals(['1-0', '1-1']),
    );
    expect(
      reopened.recycledAgents.singleWhere((e) => e.id == '1-1').title,
      '更新后的卡片',
    );
  });

  test('全局结构错误禁止覆盖，重读成功后才允许写入', () async {
    await storage.saveWorkflow(_sample()..['version'] = 99);
    final before = await storage.readWorkflow();
    final w = await open();
    expect(w.restoreFailed, isTrue);
    await expectLater(w.flush(), throwsStateError);
    await expectLater(w.createPrimary(title: '禁止', task: ''), throwsStateError);
    await expectLater(w.importData(_sample()), throwsStateError);
    await expectLater(w.setRecycleRetentionDays(7), throwsStateError);
    await w.retryPersistence();
    expect(w.restoreFailed, isTrue);
    expect(await storage.readWorkflow(), before);
    await storage.saveWorkflow(_sample());
    await w.retryPersistence();
    expect(w.restoreFailed, isFalse);
    expect(w.sessions, hasLength(8));
    expect(w.persistenceError, isNull);
  });

  test('不调用手动刷新，普通自动保存也会提交新增卡片', () async {
    await storage.saveWorkflow(_sample());
    final w = await open();
    storage.committed = Completer<void>();
    final card = await w.createPrimary(title: '自动保存', task: '');
    await storage.committed!.future.timeout(const Duration(seconds: 5));
    final snapshot = await storage.request('readWorkflowData') as Map;
    expect(snapshot['sessions'], hasLength(9));
    expect(snapshot['sessions'].last['id'], card.id);
  });

  test('重新读取会合并原有八张卡片和仅在内存中的新会话，不覆盖当前实例', () async {
    await storage.saveWorkflow(_sample());
    final partial = _sample();
    final records = partial['sessions'] as List;
    records.removeWhere((r) => !['1-0', '1-1', '1-2'].contains(r['id']));
    records.first['id'] = '9-0';
    partial['connections'] = [];
    storage.interrupted = partial;
    final w = await open();
    expect(w.restoreFailed, isTrue);
    expect(w.sessions, hasLength(3));
    final live = w.find('9-0')!;
    final other = w.find('1-1')!;
    other.assistant.useMemory = false;
    await w.retryPersistence();
    expect(w.restoreFailed, isFalse);
    expect(w.sessions, hasLength(9));
    expect(w.find('9-0'), same(live));
    expect(w.find('1-1'), same(other));
    expect(w.find('1-1')!.assistant.useMemory, isFalse);
    expect(w.isConnected('1-3', '1-4'), isTrue);
    final snapshot = await storage.request('readWorkflowData') as Map;
    final current = (snapshot['sessions'] as List).singleWhere(
      (a) => a['id'] == '9-0',
    );
    expect(current['conversation']['messages'].single['content'], '原始消息');
    expect(snapshot['sessions'], hasLength(9));
  });

  test('已有会话时缺失或截断的工作流索引不能触发空白覆盖', () async {
    await storage.saveWorkflow(_sample());
    final db = sqlite3.open(storage.databasePath!);
    try {
      final original = db
          .select("SELECT value FROM state WHERE key='workflow'")
          .single['value'];
      db.execute("DELETE FROM state WHERE key='workflow'");
      final w = await open();
      expect(w.restoreFailed, isTrue);
      await expectLater(w.flush(), throwsStateError);
      db.execute("INSERT INTO state VALUES ('workflow', ?)", [
        '{"version":1,"sessions":[],"connections":[]}',
      ]);
      await w.retryPersistence();
      expect(w.restoreFailed, isTrue);
      expect(
        db.select("SELECT key FROM state WHERE key GLOB 'conversation:*'"),
        hasLength(8),
      );
      db.execute("UPDATE state SET value=? WHERE key='workflow'", [original]);
      await w.retryPersistence();
      expect(w.sessions, hasLength(8));
    } finally {
      db.close();
    }
  });

  test('上一笔写入尚未结束时关闭，退出快照最后提交并包含最新修改', () async {
    final w = await open();
    final card = await w.createPrimary(title: '旧标题', task: '');
    final gate = storage.gate = Completer<void>();
    final saving = w.flush();
    await storage.started.future;
    storage.gate = null;
    w.rename(card.id, '新标题');
    w.dispose();
    active = null;
    final closing = w.flush();
    try {
      await Future<void>.delayed(Duration.zero);
      expect(storage.writes, 1);
    } finally {
      gate.complete();
    }
    await Future.wait([saving, closing]);
    final snapshot = await storage.request('readWorkflowData') as Map;
    expect(snapshot['sessions'].single['title'], '新标题');
    expect(storage.writes, 2);
  });

  test('自动重试保留首次写入失败的新卡片及其未提交内容', () async {
    final w = await open();
    final card = await w.createPrimary(title: '自动重试', task: '');
    storage.failures = 1;
    await expectLater(w.flush(), throwsStateError);
    expect(w.persistenceError, isNotNull);
    final recovered = Completer<void>();
    w.addListener(() {
      if (w.persistenceError == null && !recovered.isCompleted) {
        recovered.complete();
      }
    });
    await recovered.future.timeout(const Duration(seconds: 5));
    final saved = await storage.request('readWorkflowData') as Map;
    expect(saved['sessions'].single['id'], card.id);
    expect(storage.writes, 2);
  });

  test('写入中发生新编辑和并发刷新，前一笔回滚后第二笔仍能提交完整快照', () async {
    final w = await open();
    final card = await w.createPrimary(title: '第一张', task: '');
    storage.gate = Completer<void>();
    storage.failures = 1;
    final pending = w.flush();
    await storage.started.future;
    card.assistant.useMemory = false;
    final next = await w.createPrimary(title: '第二张', task: '');
    final second = w.flush();
    await Future<void>.delayed(Duration.zero);
    storage.gate!.complete();
    await Future.wait([pending, second]);
    final data = await storage.request('readWorkflowData') as Map;
    final agents = data['sessions'] as List;
    expect(agents.first['conversation']['useMemory'], isFalse);
    expect(agents.last['id'], next.id);
    expect(w.persistenceError, isNull);
  });

  test('临时读取失败在加载阶段自行恢复', () async {
    await storage.saveWorkflow(_sample());
    storage.readFailures = 1;
    final w = await open();
    expect(w.restoreFailed, isFalse);
    expect(w.sessions, hasLength(8));
  });

  test('重读只恢复目标分支，保留其他卡片的内存修改和隔离记录', () async {
    final original = _sample(badMessage: true);
    final records = original['sessions'] as List;
    records[2]['conversation']['messages'] = [_message(), _message()];
    await storage.saveWorkflow(original);
    final w = await open();
    final live = w.find('1-1')!;
    expect(w.unavailableAgents['1-0']!.waitingForParent, isFalse);
    expect(w.unavailableAgents['1-3']!.waitingForParent, isTrue);
    await w.retryUnavailableAgent('1-3');
    expect(storage.reloaded, isEmpty);
    await w.retryUnavailableAgent('1-0');
    expect(storage.reloaded, ['1-0']);
    expect(w.unavailableAgents['1-0']!.retryFailed, isTrue);
    // 只修复测试库的主卡，子卡读取依赖上级，另一张坏卡继续保留。
    records.first['conversation']['messages'].removeLast();
    await storage.saveWorkflow(original);
    storage.readGate = Completer<void>();
    final pending = w.retryUnavailableAgent('1-0');
    await w.retryUnavailableAgent('1-0');
    expect(w.unavailableAgents['1-0']!.retrying, isTrue);
    w.rename(live.id, '编辑未丢失');
    await w.flush();
    storage.readGate!.complete();
    await pending;
    expect(storage.reloaded, ['1-0', '1-0', '1-3', '1-4', '1-5', '1-6', '1-7']);
    expect(w.unavailableAgents.keys, ['1-2']);
    expect(w.find(live.id), same(live));
    expect(live.title, '编辑未丢失');
    expect(w.find('1-0')!.assistant.messages.single.content, '原始消息');
    expect(w.isConnected('1-3', '1-4'), isTrue);
    expect(w.unavailableConnections, isEmpty);
    await w.flush();
    await close();
    await start();
    final reopened = await open();
    expect(reopened.unavailableAgents.keys, ['1-2']);
    expect(reopened.find(live.id)!.title, '编辑未丢失');
    expect(reopened.isConnected('1-3', '1-4'), isTrue);
    expect(reopened.canvasPositions['1-0'], [10, 20]);
  });

  test('重复消息 ID 在正式导入前被拒绝，旧版空耗时可以正常导入', () async {
    final w = await open();
    final controller = AgentStorageController(w);
    addTearDown(controller.dispose);
    // 默认只写临时目录；手动指定时也不覆盖已有测试包。
    const destination = String.fromEnvironment('CARD_TEST_PACKAGES');
    final folder = destination.isEmpty ? dir.path : destination;
    for (final invalid in [true, false]) {
      final name = invalid ? '01-invalid-message-id' : '02-valid-null-elapsed';
      final path = '$folder/$name.tar.zst';
      final sample = _sample(badMessage: invalid);
      final records = sample['sessions'] as List;
      records.removeRange(1, records.length);
      records.first['title'] = invalid ? '测试 · 重复消息 ID' : '测试 · 旧版空耗时';
      sample['connections'] = [];
      expect(File(path).existsSync(), isFalse);
      await AgentPackage.write(path, {
        'type': 'agent',
        'createdAt': DateTime.utc(2020).toIso8601String(),
        'workflow': sample,
        'memories': [],
      });
      final package = await controller.inspect(path);
      final plan = await controller.plan(package);
      if (invalid) {
        await expectLater(
          controller.import(package, plan: plan),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              '失败原因',
              'Invalid conversation message ID',
            ),
          ),
        );
        expect(w.sessions, isEmpty);
        expect(w.importRevision, 0);
        final persisted = await storage.request('readWorkflowData') as Map?;
        expect(persisted?['sessions'] ?? [], isEmpty);
      } else {
        await controller.import(package, plan: plan);
        expect(w.sessions.single.title, '测试 · 旧版空耗时');
        expect(
          w
              .sessions
              .single
              .assistant
              .messages
              .single
              .processEvents[1]
              .elapsed
              .inMicroseconds,
          23,
        );
      }
    }
    await w.flush();
    await close();
    await start();
    final reopened = await open();
    expect(reopened.sessions.single.title, '测试 · 旧版空耗时');
    expect(reopened.unavailableAgentCount, 0);
  });

  Widget app(AiWorkspaceProvider workspace, {double scale = 1}) =>
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: theme),
          ChangeNotifierProvider.value(value: shell),
          ChangeNotifierProvider.value(value: language),
          ChangeNotifierProvider.value(value: split),
          ChangeNotifierProvider.value(value: scope.provider),
          ChangeNotifierProvider.value(value: workspace),
          ChangeNotifierProvider(create: (_) => AppNavigationProvider()),
        ],
        child: MaterialApp(
          theme: ThemeData(colorScheme: theme.themeData.materialColors),
          localizationsDelegates: appLocalizationDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const Scaffold(body: TaskTopologyPage()),
        ),
      );

  Finder key(String value) => find.byKey(ValueKey(value));
  Future<void> actAndWait(
    WidgetTester tester,
    AiWorkspaceProvider w,
    Future<void> Function() action,
    bool Function() done,
  ) async {
    await tester.runAsync(() async {
      final finished = Completer<void>();
      void check() {
        if (done() && !finished.isCompleted) finished.complete();
      }

      w.addListener(check);
      try {
        await action();
        await finished.future.timeout(const Duration(seconds: 5));
      } finally {
        w.removeListener(check);
      }
    });
    await tester.pumpAndSettle();
  }

  testWidgets('大画布缩略视图显示故障卡和下级，不提供打开入口', (tester) async {
    final sample = _sample(badMessage: true);
    final records = sample['sessions'] as List;
    for (var i = 8; i < 70; i++) {
      records.add({...records[1] as Map<String, Object?>, 'id': '1-$i'});
    }
    sample['canvas'] = {
      for (var i = 0; i < records.length; i++)
        '1-$i': [180.0 + (i % 10) * 300, 160.0 + (i ~/ 10) * 220],
    };
    final w = (await tester.runAsync(() async {
      await storage.saveWorkflow(sample);
      return open();
    }))!;
    await tester.pumpWidget(app(w));
    await tester.pumpAndSettle();
    expect(key('topology-unavailable-1-0'), findsOneWidget);
    expect(key('topology-reload-1-0'), findsOneWidget);
    expect(key('topology-unavailable-1-3'), findsOneWidget);
    expect(key('topology-open-1-3'), findsNothing);
    expect(key('topology-empty-create'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(w.flush);
  });

  // 检查当前帧实际绘制的前景边框，而不是动画结束时的目标颜色。
  BoxDecoration cardOutline(WidgetTester tester, Finder node) {
    final frame = tester.renderObject<RenderDecoratedBox>(node);
    expect(frame.position, DecorationPosition.foreground);
    return frame.decoration as BoxDecoration;
  }

  testWidgets('故障、等待与选择模型共用原状态栏，刷新与打开按钮大小位置相同', (tester) async {
    final sample = _sample(badMessage: true);
    (sample['sessions'] as List).removeWhere(
      (card) => !{'1-0', '1-1', '1-3'}.contains(card['id']),
    );
    sample['connections'] = [];
    sample['canvas'] = {
      '1-0': [40.0, 40.0],
      '1-1': [350.0, 40.0],
      '1-3': [40.0, 270.0],
    };
    final w = (await tester.runAsync(() async {
      await storage.saveWorkflow(sample);
      return open();
    }))!;
    final normal = key('topology-node-1-1');
    final failed = key('topology-unavailable-1-0');
    final waiting = key('topology-unavailable-1-3');
    final reload = key('topology-reload-1-0');
    final openButton = key('topology-open-1-1');
    final model = find.text('选择模型');
    final error = find.text('加载失败');

    // 以各自卡片左下角为原点，比较真实排版范围，不受画布缩放、平移干扰。
    Rect slot(Finder card, Finder child) {
      final parent = tester.renderObject<RenderBox>(card);
      final box = tester.renderObject<RenderBox>(child);
      final offset = box.localToGlobal(Offset.zero, ancestor: parent);
      return (offset - Offset(0, parent.size.height)) & box.size;
    }

    for (final type in ThemeType.values) {
      theme.setTheme(type);
      await tester.pumpWidget(app(w, scale: type == ThemeType.light ? 1 : 1.5));
      await tester.pumpAndSettle();
      final red = theme.themeData.materialColors.error;
      final original = slot(normal, model);
      expect(slot(failed, error), original);
      expect(slot(waiting, find.text('等待上级恢复')), original);
      final label = tester.widget<Text>(error);
      expect(label.style, tester.widget<Text>(model).style);
      expect(label.style?.fontSize, 11);
      expect(label.style?.color, red);
      expect(label.maxLines, 1);
      final icon = find.descendant(
        of: failed,
        matching: find.byIcon(Symbols.error_rounded),
      );
      expect(tester.widget<Icon>(icon).size, 13);
      expect(slot(failed, reload), slot(normal, openButton));
      expect(tester.getSize(reload), const Size.square(22));
      final button = tester.widget<TitleBarIconButton>(reload);
      expect(button.icon, Symbols.refresh_rounded);
      expect(button.iconSize, 14);
      expect(find.byTooltip('重新加载'), findsOneWidget);
      expect(find.text('重新加载'), findsNothing);
      final outline = cardOutline(tester, failed);
      final selected = cardOutline(tester, normal);
      expect(outline.borderRadius, selected.borderRadius);
      expect(outline.border, Border.all(color: red));
      expect(
        (outline.border as Border).top.width,
        (selected.border as Border).top.width,
      );
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(w.flush);
  });

  Future<AiWorkspaceProvider> smallCanvas(WidgetTester tester) async {
    final sample = _sample(badMessage: true);
    (sample['sessions'] as List).removeWhere(
      (card) => !{'1-0', '1-1', '1-3'}.contains(card['id']),
    );
    sample['connections'] = [];
    sample['canvas'] = {
      '1-0': [90.0, 110.0],
      '1-1': [440.0, 110.0],
      '1-3': [90.0, 365.0],
    };
    final w = (await tester.runAsync(() async {
      await storage.saveWorkflow(sample);
      return open();
    }))!;
    await tester.pumpWidget(app(w));
    await tester.pumpAndSettle();
    return w;
  }

  testWidgets('等待卡和故障卡选中与取消时按普通卡的节奏渐变，减少动画时立即切换', (tester) async {
    final w = await smallCanvas(tester);
    final selected = theme.themeData.basePrimary;
    final cards = {
      key('topology-unavailable-1-3'): theme.themeData.dividerColor,
      key('topology-unavailable-1-0'): theme.themeData.materialColors.error,
    };
    for (final entry in cards.entries) {
      final node = entry.key;
      final idle = entry.value;
      final bounds = tester.getRect(node);
      for (final selecting in [true, false]) {
        final from = selecting ? idle : selected;
        final to = selecting ? selected : idle;
        if (selecting) {
          await tester.tap(node);
        } else {
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        }
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 90));
        final mid = Color.lerp(from, to, Curves.easeOut.transform(0.5))!;
        expect(cardOutline(tester, node).border, Border.all(color: mid));
        expect(tester.getRect(node), bounds);
        await tester.pumpAndSettle();
        expect(cardOutline(tester, node).border, Border.all(color: to));
      }
    }
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpAndSettle();
    for (final node in cards.keys) {
      await tester.tap(node);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      expect(cardOutline(tester, node).border, Border.all(color: selected));
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(w.flush);
  });

  for (final id in ['1-0', '1-3']) {
    testWidgets('${id == '1-0' ? '故障卡' : '等待卡'}右键置顶只改变遮挡顺序，支持撤销重做', (
      tester,
    ) async {
      final w = await smallCanvas(tester);
      final node = key('topology-unavailable-$id');
      final normal = key('topology-node-1-1');
      final bounds = tester.getRect(node);
      // 用正常卡遮住目标卡中心，留出左侧供右键点击。
      await tester.drag(
        normal,
        bounds.center + Offset(bounds.width / 4, 0) - tester.getCenter(normal),
      );
      await tester.pumpAndSettle();
      expect(node.hitTestable(), findsNothing);
      await tester.tapAt(
        bounds.centerLeft + Offset(bounds.width / 8, 0),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      expect(key('topology-context-delete'), findsOneWidget);
      expect(key('topology-context-open'), findsNothing);
      expect(key('topology-context-workflow'), findsNothing);
      await tester.tap(key('topology-context-bring-front'));
      await tester.pumpAndSettle();
      expect(node.hitTestable(), findsOneWidget);
      for (final shortcut in [
        LogicalKeyboardKey.keyZ,
        LogicalKeyboardKey.keyY,
      ]) {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(shortcut);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        expect(
          node.hitTestable(),
          shortcut == LogicalKeyboardKey.keyZ ? findsNothing : findsOneWidget,
        );
      }
      expect(tester.getRect(node), bounds);
      expect(w.unavailableAgents['1-3']!.parentId, '1-0');
      expect(w.unavailableAgents['1-3']!.waitingForParent, isTrue);
      expect(w.sessions.single.id, '1-1');
      expect(storage.reloaded, isEmpty);
      expect(w.recycledAgents, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(w.flush);
    });
  }

  testWidgets('故障卡单击选中、双击不进入聊天、混选拖动且可撤销，位置持久化', (tester) async {
    final w = await smallCanvas(tester);
    final failed = key('topology-unavailable-1-0');
    final normal = key('topology-node-1-1');
    Color outline() =>
        (cardOutline(tester, failed).border! as Border).top.color;
    await tester.tap(failed);
    await tester.pumpAndSettle();
    expect(outline(), theme.themeData.basePrimary);
    expect(w.selected, isNull);
    await tester.tap(failed);
    await tester.pumpAndSettle();
    expect(key('topology-back'), findsNothing);
    expect(key('topology-open-1-0'), findsNothing);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.tap(normal);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    final a = tester.getCenter(failed);
    final b = tester.getCenter(normal);
    await tester.drag(failed, const Offset(46, 25));
    await tester.pumpAndSettle();
    expect((tester.getCenter(failed) - a).dx, closeTo(46, 2));
    expect((tester.getCenter(normal) - b).dx, closeTo(46, 2));
    final position = List.of(w.canvasPositions['1-0']!);
    for (final shortcut in [LogicalKeyboardKey.keyZ, LogicalKeyboardKey.keyY]) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(shortcut);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(
        (tester.getCenter(failed) - a).dx,
        closeTo(shortcut == LogicalKeyboardKey.keyZ ? 0 : 46, 2),
      );
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(outline(), theme.themeData.materialColors.error);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      await w.flush();
      await close();
      await start();
      final reopened = await open();
      expect(reopened.canvasPositions['1-0'], position);
      expect(reopened.unavailableAgents.keys, ['1-0', '1-3']);
    });
  });

  testWidgets('全选含故障和等待卡，Shift 取消下级后从正常卡右键只回收所选两张', (tester) async {
    final w = await smallCanvas(tester);
    await tester.tap(key('topology-node-1-1'));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.tap(key('topology-unavailable-1-3'));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    await tester.tap(key('topology-node-1-1'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(key('topology-context-bring-front'), findsNothing);
    expect(key('topology-context-delete'), findsOneWidget);
    expect(key('topology-context-duplicate'), findsNothing);
    expect(key('topology-context-connect'), findsNothing);
    await actAndWait(
      tester,
      w,
      () => tester.tap(key('topology-context-delete')),
      () => w.recycledAgents.length == 2 && w.find('1-3') != null,
    );
    expect(w.recycledAgents.map((e) => e.id), unorderedEquals(['1-0', '1-1']));
    expect(key('topology-node-1-3'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(w.flush);
  });

  for (final contextMenu in [true, false]) {
    testWidgets('故障卡可通过${contextMenu ? '右键菜单' : '框选加 Delete'}回收且不误删等待的下级', (
      tester,
    ) async {
      final w = await smallCanvas(tester);
      final failed = key('topology-unavailable-1-0');
      if (contextMenu) {
        await tester.tap(failed, buttons: kSecondaryMouseButton);
        await tester.pumpAndSettle();
        expect(key('topology-context-delete'), findsOneWidget);
        for (final other in [
          'open',
          'duplicate',
          'connect',
          'rename',
          'model',
          'create',
        ]) {
          expect(key('topology-context-$other'), findsNothing);
        }
      } else {
        final bounds = tester.getRect(failed);
        final gesture = await tester.startGesture(
          bounds.topLeft - const Offset(10, 10),
        );
        await gesture.moveTo(bounds.bottomRight + const Offset(10, 10));
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();
      }
      await actAndWait(tester, w, () async {
        if (contextMenu) {
          await tester.tap(key('topology-context-delete'));
        } else {
          await tester.sendKeyEvent(LogicalKeyboardKey.delete);
        }
      }, () => w.recycledAgents.length == 1 && w.find('1-3') != null);
      expect(failed, findsNothing);
      expect(key('topology-node-1-3'), findsOneWidget);
      expect(w.recycledAgents.single.id, '1-0');
      expect(w.find('1-1'), isNotNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(w.flush);
    });
  }

  testWidgets('故障卡占据原位置，重试失败不弹窗，成功后原位恢复上级与下级', (tester) async {
    final sample = _sample(badMessage: true);
    final w = (await tester.runAsync(() async {
      await storage.saveWorkflow(sample);
      return open();
    }))!;
    await tester.pumpWidget(app(w, scale: 1.5));
    await tester.pumpAndSettle();
    expect(find.text('加载失败'), findsOneWidget);
    expect(find.text('等待上级恢复'), findsNWidgets(5));
    expect(key('workspace-persistence-retry'), findsNothing);
    expect(key('topology-open-1-0'), findsNothing);
    expect(key('topology-reload-1-3'), findsNothing);
    final root = key('topology-position-1-0');
    final before = tester.getTopLeft(root);
    expect(tester.widget<Positioned>(root).left, 10);
    expect(tester.widget<Positioned>(root).top, 20);
    final original = w.find('1-1');
    final reload = key('topology-reload-1-0');
    final buttonCenter = tester.getCenter(reload);
    final labelCenter = tester.getCenter(find.text('加载失败'));
    await actAndWait(
      tester,
      w,
      () => tester.tap(reload),
      () => w.unavailableAgents['1-0']?.retryFailed == true,
    );
    expect(find.text('仍无法加载'), findsOneWidget);
    expect(tester.getCenter(reload), buttonCenter);
    expect(tester.getCenter(find.text('仍无法加载')), labelCenter);
    expect(tester.getTopLeft(root), before);
    await tester.runAsync(() => storage.saveWorkflow(_sample()));
    await actAndWait(
      tester,
      w,
      () => tester.tap(reload),
      () => w.unavailableAgentCount == 0,
    );
    expect(tester.getTopLeft(root), before);
    expect(key('topology-node-1-0'), findsOneWidget);
    expect(key('topology-node-1-3'), findsOneWidget);
    expect(find.text('等待上级恢复'), findsNothing);
    expect(w.find('1-1'), same(original));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(w.flush);
  });

  testWidgets('仅有故障卡时不显示新建空态，整库打不开时只在画布内重试', (tester) async {
    final w = (await tester.runAsync(() async {
      await storage.saveWorkflow(_sample()..['version'] = 9);
      return open();
    }))!;
    await tester.pumpWidget(app(w));
    await tester.pumpAndSettle();
    expect(find.text('未能读取已保存的智能体。'), findsOneWidget);
    final sample = _sample(badMessage: true);
    (sample['sessions'] as List).removeRange(1, 3);
    await tester.runAsync(() => storage.saveWorkflow(sample));
    await actAndWait(
      tester,
      w,
      () => tester.tap(key('workspace-persistence-retry')),
      () => !w.restoreFailed && !w.isRestoring,
    );
    expect(w.sessions, isEmpty);
    expect(find.text('加载失败'), findsOneWidget);
    expect(key('topology-empty-create'), findsNothing);
    expect(key('workspace-persistence-retry'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(w.flush);
  });

  testWidgets('写入短暂失败时不打扰，持续失败仅显示标题图标，输入框不移动', (tester) async {
    final w = (await tester.runAsync(open))!;
    final card = (await tester.runAsync(
      () => w.createPrimary(title: '新卡片', task: ''),
    ))!;
    await tester.pumpWidget(app(w));
    await tester.pumpAndSettle();
    await tester.tap(key('topology-open-${card.id}'));
    await tester.pumpAndSettle();
    final input = key('ai-message-input');
    final before = tester.getRect(input);
    final retry = key('workspace-persistence-retry');
    storage.failures = 4;
    for (var i = 1; i <= 4; i++) {
      await tester.runAsync(() => expectLater(w.flush(), throwsStateError));
      await tester.pump();
      expect(retry, i == 4 ? findsOneWidget : findsNothing);
      expect(tester.getRect(input), before);
    }
    await actAndWait(
      tester,
      w,
      () => tester.tap(retry),
      () => w.persistenceError == null,
    );
    expect(retry, findsNothing);
    expect(tester.getRect(input), before);
    expect(w.persistenceError, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(w.flush);
  });
}
