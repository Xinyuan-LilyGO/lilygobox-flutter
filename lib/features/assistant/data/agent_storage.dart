import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../domain/automatic_memory.dart';
import '../domain/memory_conflict.dart';
import 'agent_compression.dart';
import 'conversation_codec.dart';

/// 数据库工作在独立 isolate 中串行执行，界面线程不执行数据压缩。
class AgentStorage {
  AgentStorage({
    this.path,
    this.maintenanceIdleDelay = const Duration(seconds: 10),
    this.maintenanceMaxDelay = const Duration(minutes: 5),
    this.maintenanceInterval = const Duration(minutes: 1),
  });
  final String? path;
  final Duration maintenanceIdleDelay;
  final Duration maintenanceMaxDelay;
  final Duration maintenanceInterval;
  final _responses = ReceivePort();
  final _errors = ReceivePort();
  final _pending = <int, Completer<Object?>>{};
  SendPort? _worker;
  Isolate? _isolate;
  Future<void>? _opening;
  int _sequence = 0;
  bool _closed = false;
  int _memoryRevision = 0;
  int get memoryRevision => _memoryRevision;
  Future<Map<String, Object?>>? _statsRead;

  Future<Map<String, Object?>> readStats({bool force = false}) {
    if (force) _statsRead = null;
    if (_statsRead case final existing?) return existing;
    late final Future<Map<String, Object?>> read;
    read = request('stats')
        .then((value) => Map<String, Object?>.from(value as Map))
        .onError((Object error, StackTrace stack) {
          if (identical(_statsRead, read)) _statsRead = null;
          Error.throwWithStackTrace(error, stack);
        });
    return _statsRead = read;
  }

  String? databasePath;
  Future<void> get ready => _opening ??= _open();

  Future<void> _open() async {
    final root =
        path ??
        (Platform.isWindows
            ? '${Platform.environment['LOCALAPPDATA']}/LILYGO/LilygoBox/data/main.db'
            : '${(await getApplicationSupportDirectory()).path}/data/main.db');
    databasePath = root;
    if (root != ':memory:') await File(root).parent.create(recursive: true);
    final started = Completer<void>();
    void fail(Object error) {
      if (!started.isCompleted) started.completeError(error);
      for (final completer in _pending.values) {
        completer.completeError(error);
      }
      _pending.clear();
      _worker = null;
    }

    _responses.listen((dynamic data) {
      if (data == 'statsInvalidated') {
        _statsRead = null;
        return;
      }
      if (data is SendPort) {
        _worker = data;
        started.complete();
        return;
      }
      final m = data as List;
      final c = _pending.remove(m[0]);
      if (m[1] == true) {
        c?.complete(m[2]);
      } else {
        c?.completeError(StateError(m[2].toString()));
      }
    });
    _errors.listen(
      (dynamic error) => fail(StateError('Storage worker failed: $error')),
    );
    try {
      _isolate = await Isolate.spawn(
        _databaseWorker,
        [
          root,
          _responses.sendPort,
          maintenanceIdleDelay.inMicroseconds,
          maintenanceMaxDelay.inMicroseconds,
          maintenanceInterval.inMicroseconds,
        ],
        onError: _errors.sendPort,
        errorsAreFatal: true,
      );
      await started.future;
    } catch (_) {
      _responses.close();
      _errors.close();
      rethrow;
    }
  }

  Future<Object?> request(
    String operation, [
    Map<String, Object?> args = const {},
  ]) async {
    if (_closed && operation != 'close') throw StateError('Storage is closed');
    await ready;
    if (_closed && operation != 'close') throw StateError('Storage is closed');
    if (_worker == null) throw StateError('Storage worker is unavailable');
    final id = ++_sequence;
    final result = Completer<Object?>();
    _pending[id] = result;
    _worker!.send([id, operation, args]);
    final value = await result.future;
    if (const {
      'commitImport',
      'commitMemoryImport',
      'commitRecycle',
      'copyMemories',
      'putMemory',
      'saveAutoMemories',
      'deleteMemory',
    }.contains(operation)) {
      _memoryRevision++;
      _statsRead = null;
    } else if (operation == 'saveWorkflow' ||
        operation == 'saveCanvas' ||
        operation == 'clean') {
      _statsRead = null;
    }
    return value;
  }

  Future<DecodedConversation> readConversationForRestore(String id) async =>
      await request('readConversation', {'id': id, 'decode': true})
          as DecodedConversation;

  Future<String?> readWorkflow() async =>
      await request('readWorkflow') as String?;
  Future<void> saveWorkflow(Object value) async {
    await request('saveWorkflow', {'value': value});
  }

  Future<void> commitImport(
    Object value,
    List<Map<String, Object?>> memories,
  ) async {
    await request('commitImport', {'value': value, 'memories': memories});
  }

  Future<void> commitMemoryImport(List<Map<String, Object?>> memories) async {
    await request('commitMemoryImport', {'memories': memories});
  }

  Future<List<Map<String, Object?>>> memories(
    String owner, {
    String query = '',
    int? limit,
    int offset = 0,
  }) async => (await request('memories', {
    'owner': owner,
    'query': query,
    'limit': limit,
    'offset': offset,
  }) as List).map((v) => Map<String, Object?>.from(v as Map)).toList();

  Future<({List<Map<String, Object?>> items, int total})> memoryPage(
    String owner, {
    String query = '',
    int limit = 12,
    int offset = 0,
  }) async {
    final result = await request('memories', {
      'owner': owner,
      'query': query,
      'limit': limit,
      'offset': offset,
      'page': true,
    }) as Map;
    return (
      items: (result['items'] as List).cast<Map<String, Object?>>(),
      total: result['total'] as int,
    );
  }

  Future<Map<String, Object?>> searchMemory(String owner, Map arguments) async {
    final query = arguments['query'] as String? ?? '';
    final offset = (arguments['offset'] as int? ?? 0).clamp(0, 2147483647);
    final limit = (arguments['limit'] as int? ?? 12).clamp(1, 32);
    final page = await memoryPage(
      owner,
      query: query,
      offset: offset,
      limit: limit,
    );
    final items = <Map<String, Object?>>[];
    var characters = 0;
    for (final row in page.items) {
      final size = (row['content'] as String).length;
      if (items.isNotEmpty && characters + size > 24000) break;
      items.add(row);
      characters += size;
    }
    final next = offset + items.length;
    return {
      'items': items,
      'total': page.total,
      'offset': offset,
      'next_offset': next < page.total ? next : null,
    };
  }

  /// 原子提交自动提取的事实和经过快照校验的整理操作。
  Future<Map<String, int>> saveAutoMemories({
    required String owner,
    required String turnId,
    required List<String> candidates,
    List<Map<String, Object?>> edits = const [],
  }) async {
    final result = await request('saveAutoMemories', {
      'owner': owner,
      'turnId': turnId,
      'candidates': candidates,
      'edits': edits,
    }) as Map;
    return {
      for (final entry in result.entries)
        entry.key as String: entry.value as int,
    };
  }

  // 工具的归属检查、变更和展示快照必须在同一个事务内完成。
  Future<Map<String, Object?>?> changeOwnedMemory({
    required String owner,
    required String id,
    required String? content,
    required bool requireExisting,
    String source = '',
  }) async => await request(content == null ? 'deleteMemory' : 'putMemory', {
    'id': id,
    'owner': owner,
    'requireExisting': requireExisting,
    'content': content,
    'source': source,
  }) as Map<String, Object?>?;

  Future<void> putMemory({
    required String id,
    required String owner,
    required String content,
    String source = '',
    String? lineage,
    String? baseHash,
  }) async {
    await request('putMemory', {
      'id': id,
      'owner': owner,
      'content': content,
      'source': source,
      'lineage': lineage,
      'baseHash': baseHash,
    });
  }

  Future<void> deleteMemory(String id) async {
    await request('deleteMemory', {'id': id});
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    if (_opening != null) {
      try {
        await ready;
        if (_worker != null) await request('close');
      } finally {
        _isolate?.kill();
      }
    }
    _responses.close();
    _errors.close();
    _worker = null;
  }
}

class _PackedRecycleRecord {
  const _PackedRecycleRecord(this.value);

  final Object? value;
}

void _databaseWorker(List<dynamic> initialization) {
  final db = sqlite3.open(initialization[0] as String);
  final replies = initialization[1] as SendPort;
  final requests = ReceivePort();
  db.execute('PRAGMA journal_mode=WAL');
  db.execute('PRAGMA synchronous=FULL');
  db.execute('PRAGMA foreign_keys=ON');
  db.execute(
    'CREATE TABLE IF NOT EXISTS objects(hash TEXT PRIMARY KEY,body BLOB NOT NULL)',
  );
  db.execute(
    'CREATE TABLE IF NOT EXISTS state(key TEXT PRIMARY KEY,value TEXT NOT NULL)',
  );
  db.execute(
    'CREATE TABLE IF NOT EXISTS memories(id TEXT PRIMARY KEY,owner TEXT NOT NULL,content TEXT NOT NULL,source TEXT NOT NULL,updated TEXT NOT NULL,lineage TEXT NOT NULL,hash TEXT NOT NULL,revision INTEGER NOT NULL,base_hash TEXT,UNIQUE(owner,content))',
  );
  db.execute(
    'CREATE INDEX IF NOT EXISTS memories_owner_hash ON memories(owner,hash)',
  );
  db.execute(
    'CREATE INDEX IF NOT EXISTS memories_owner_updated_id ON memories(owner,updated DESC,id)',
  );
  db.execute(
    'CREATE VIRTUAL TABLE IF NOT EXISTS memory_search USING fts5(id UNINDEXED,content,tokenize="trigram")',
  );
  replies.send(requests.sendPort);

  T transaction<T>(T Function() work) {
    db.execute('BEGIN IMMEDIATE');
    try {
      final result = work();
      db.execute('COMMIT');
      return result;
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  var packedRecycleRecords = <String, Object?>{};

  // 回收故障卡时仅转移索引所有权：不读取、重编码或覆盖可能损坏的会话原文。
  String? recycledConversationKey(Object? record) {
    if (record case {'conversation': {'@recycledConversation': final id}}) {
      if (id is! String || record['id'] != id) {
        throw const FormatException('Wrong recycled conversation reference');
      }
      return 'conversation:$id';
    }
    return null;
  }

  Map<String, Object?> saveWorkflow(Object source) {
    final known = <String>{};
    Object? pack(Object? value) {
      if (value is _PackedRecycleRecord) return value.value;
      if (value is String && value.length > 256) {
        final bytes = utf8.encode(value);
        final hash = sha256.convert(bytes).toString();
        if (known.add(hash) &&
            db.select('SELECT 1 FROM objects WHERE hash=?', [hash]).isEmpty) {
          db.execute('INSERT INTO objects VALUES(?,?)', [
            hash,
            AgentCompression.compressObject(Uint8List.fromList(bytes)),
          ]);
        }
        return {'@object': hash};
      }
      if (value is Map) return value.map((k, v) => MapEntry(k, pack(v)));
      if (value is List) return value.map(pack).toList();
      return value;
    }

    var data = source is String ? jsonDecode(source) : source;
    final nextRecycleRecords = <String, Object?>{};
    final ids = <String>{};
    if (data is Map && data['recycleBin'] is List) {
      final recycled = <Object?>[];
      for (final entry in data['recycleBin'] as List) {
        Object? stored = entry is Map ? entry['record'] : null;
        if (entry is Map && entry['record'] is String) {
          final record = entry['record'] as String;
          final packedRecord = nextRecycleRecords.putIfAbsent(
            record,
            () => packedRecycleRecords.containsKey(record)
                ? packedRecycleRecords[record]
                : pack(jsonDecode(record)),
          );
          stored = packedRecord;
          recycled.add({
            ...entry,
            'record': _PackedRecycleRecord(packedRecord),
          });
        } else {
          recycled.add(entry);
        }
        if (recycledConversationKey(stored) case final key?) {
          if (!ids.add(key) ||
              db.select('SELECT 1 FROM state WHERE key=?', [key]).isEmpty) {
            throw StateError('Missing or duplicate recycled conversation');
          }
        }
      }
      data = {...data, 'recycleBin': recycled};
    }
    if (data is Map && data['sessions'] is List) {
      for (final session in data['sessions'] as List) {
        final id = session['id'] as String;
        if (!ids.add('conversation:$id')) {
          throw StateError('Duplicate conversation owner');
        }
        final conversation = session['conversation'] as Map;
        if (conversation['@conversation'] != id) {
          db.execute(
            'INSERT INTO state VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value',
            ['conversation:$id', jsonEncode(pack(conversation))],
          );
          session['conversation'] = {'@conversation': id};
        } else if (db.select('SELECT 1 FROM state WHERE key=?', [
          'conversation:$id',
        ]).isEmpty) {
          throw StateError('Missing conversation snapshot');
        }
      }
      for (final row in db.select(
        "SELECT key FROM state WHERE key LIKE 'conversation:%'",
      )) {
        if (!ids.contains(row['key'])) {
          db.execute('DELETE FROM state WHERE key=?', [row['key']]);
        }
      }
    }
    final packed = pack(data);
    db.execute(
      "INSERT INTO state VALUES('workflow',?) ON CONFLICT(key) DO UPDATE SET value=excluded.value",
      [jsonEncode(packed)],
    );
    return nextRecycleRecords;
  }

  Map<String, Object?> lazyConversationStub(
    String id,
    Map raw,
    Object? Function(Object? value) expandValue,
  ) {
    final messages = raw['messages'];
    final history = raw['history'];
    if (messages is! List || history is! List) {
      throw const FormatException('Invalid conversation snapshot');
    }
    final ids = <String>{};
    for (final item in messages) {
      if (item is! Map ||
          item['id'] is! String ||
          (item['id'] as String).isEmpty ||
          !ids.add(item['id'] as String)) {
        throw const FormatException('Invalid conversation message ID');
      }
    }
    Map<String, Object?>? lastProcessMessage;
    for (var index = messages.length - 1; index >= 0; index--) {
      final item = messages[index];
      if (item is! Map) continue;
      final role = item['role'];
      if (item['status'] == null) {
        if (lastProcessMessage != null && role == 'user') break;
        continue;
      }
      if (role == 'compaction' || role == 'assistant') {
        lastProcessMessage = {
          'id': item['id'],
          'role': role,
          'content': item['content'] is String ? item['content'] : '',
          'status': ?item['status'],
          if (item['interrupted'] == true) 'interrupted': true,
          'toolName': ?item['toolName'],
          'createdAt': item['createdAt'],
          'finishedAt': item['finishedAt'],
          'elapsed': ?item['elapsed'],
          'model': ?item['model'],
          'effort': ?item['effort'],
          'processingSpeed': ?item['processingSpeed'],
          'steps': const <Object?>[],
          'retries': const <Object?>[],
          'attachments': const <Object?>[],
          'events': const <Object?>[],
          if (item['requestError'] != null && item['requestError'] is! Map)
            'requestError': item['requestError'],
        };
        if (role == 'assistant') break;
      }
    }
    return {
      '@conversation': id,
      'lazy': true,
      'serviceId': expandValue(raw['serviceId']),
      'model': expandValue(raw['model']),
      'effort': ?raw['effort'],
      'processingSpeed': ?raw['processingSpeed'],
      if (expandValue(raw['summary']) case final String summary)
        'summary': summary,
      if (expandValue(raw['workspaceRelationship']) case final String rel)
        'workspaceRelationship': rel,
      'useMemory': ?raw['useMemory'],
      'autoSaveMemory': ?raw['autoSaveMemory'],
      'contextBudgetTokens': ?raw['contextBudgetTokens'],
      'contextCompactionPercent': ?raw['contextCompactionPercent'],
      'approvalFollowsChat': ?raw['approvalFollowsChat'],
      'compactionFollowsChat': ?raw['compactionFollowsChat'],
      'memoryFollowsChat': ?raw['memoryFollowsChat'],
      'independentApprovalModel': ?raw['independentApprovalModel'],
      'independentCompactionModel': ?raw['independentCompactionModel'],
      'independentMemoryModel': ?raw['independentMemoryModel'],
      'imageGeneration': ?raw['imageGeneration'],
      'compactionModelContextWindowTokens':
          ?raw['compactionModelContextWindowTokens'],
      'compactionModelContextPercent': ?raw['compactionModelContextPercent'],
      if (raw['roleplay'] != null) 'roleplay': expandValue(raw['roleplay']),
      'speechVoice': ?raw['speechVoice'],
      'speechRecognitionId': ?raw['speechRecognitionId'],
      'speechSynthesisPaused': ?raw['speechSynthesisPaused'],
      'speechRecognitionPaused': ?raw['speechRecognitionPaused'],
      'speechAutoPlay': ?raw['speechAutoPlay'],
      'speechContinuousRecognition': ?raw['speechContinuousRecognition'],
      'speechVoiceInterrupt': ?raw['speechVoiceInterrupt'],
      'speechWakeWords': ?raw['speechWakeWords'],
      'speechIdleTimeoutSeconds': ?raw['speechIdleTimeoutSeconds'],
      'speechSendSilenceSeconds': ?raw['speechSendSilenceSeconds'],
      'speechMinTriggerLength': ?raw['speechMinTriggerLength'],
      'speechInterruptStopsGeneration':
          ?raw['speechInterruptStopsGeneration'],
      'speechMicGain': ?raw['speechMicGain'],
      'lastProcessMessage': ?lastProcessMessage,
    };
  }

  Object? expand(
    Object? value, {
    bool isolateConversations = false,
    bool lazyConversations = false,
    Map<String, String>? objectCache,
    PreparedStatement? selectState,
    PreparedStatement? selectObject,
  }) {
    final cache = objectCache ?? <String, String>{};
    final stateStmt =
        selectState ?? db.prepare('SELECT value FROM state WHERE key=?');
    final objectStmt =
        selectObject ?? db.prepare('SELECT body FROM objects WHERE hash=?');
    try {
      Object? walk(Object? current, {required bool isolate, required bool lazy}) {
        if (current is Map &&
            current.length == 1 &&
            current['@conversation'] is String) {
          final id = current['@conversation'] as String;
          final row = stateStmt.select(['conversation:$id']).first;
          // 找不到引用行时必须中止恢复。若原行仍在，仅启动时允许隔离无法解码的会话，
          // 其他读取和导出仍要求完整快照。
          try {
            final decoded = jsonDecode(row['value'] as String);
            if (lazy) {
              if (decoded is! Map) {
                if (isolate) return Map<String, Object?>.from(current);
                throw const FormatException('Invalid conversation snapshot');
              }
              return lazyConversationStub(
                id,
                decoded,
                (v) => walk(v, isolate: false, lazy: false),
              );
            }
            final data = walk(decoded, isolate: false, lazy: false);
            if (isolate && data is! Map) {
              return Map<String, Object?>.from(current);
            }
            return data;
          } catch (_) {
            if (!isolate) rethrow;
            return Map<String, Object?>.from(current);
          }
        }
        if (current is Map &&
            current.length == 1 &&
            current['@object'] is String) {
          final hash = current['@object'] as String;
          if (cache[hash] case final cached?) return cached;
          final row = objectStmt.select([hash]).first;
          final bytes = AgentCompression.decompressObject(
            row['body'] as Uint8List,
          );
          if (sha256.convert(bytes).toString() != hash) {
            throw const FormatException('Stored object checksum mismatch');
          }
          final text = utf8.decode(bytes);
          cache[hash] = text;
          return text;
        }
        if (current is Map) {
          return Map<String, Object?>.from(
            current.map((k, v) {
              if (lazy && k == 'recycleBin' && v is List) {
                return MapEntry(k, [
                  for (final item in v)
                    if (item is Map && item['record'] is Map)
                      {
                        ...item,
                        'record': Map<String, Object?>.from(
                          (item['record'] as Map).map((rk, rv) {
                            if (rk == 'conversation') return MapEntry(rk, rv);
                            return MapEntry(
                              rk,
                              walk(rv, isolate: false, lazy: false),
                            );
                          }),
                        ),
                      }
                    else
                      item,
                ]);
              }
              return MapEntry(k, walk(v, isolate: isolate, lazy: lazy));
            }),
          );
        }
        if (current is List) {
          return current
              .map((v) => walk(v, isolate: isolate, lazy: lazy))
              .toList();
        }
        return current;
      }

      return walk(
        value,
        isolate: isolateConversations,
        lazy: lazyConversations,
      );
    } finally {
      if (selectState == null) stateStmt.close();
      if (selectObject == null) objectStmt.close();
    }
  }

  Map<String, Object?>? putMemory(Map a) {
    final id = a['id'] as String;
    final owner = a['owner'] as String;
    final content = (a['content'] as String).replaceAll('\r\n', '\n').trim();
    if (id.isEmpty || owner.isEmpty || owner == 'global' || content.isEmpty) {
      throw const FormatException('Invalid memory');
    }
    final hash = sha256.convert(utf8.encode(content)).toString();
    final previous = db.select('SELECT * FROM memories WHERE id=?', [
      id,
    ]).firstOrNull;
    if (a['requireExisting'] == true && previous?['owner'] != owner) {
      throw StateError('Memory is outside the agent scope');
    }
    if (previous != null && previous['owner'] != owner) {
      throw StateError('Memory scope cannot be changed');
    }
    if (a['expectedHash'] != null && previous?['hash'] != a['expectedHash']) {
      throw StateError('Memory changed after import preview');
    }
    if (previous?['hash'] == hash) return null;
    final duplicate = db.select(
      'SELECT id FROM memories WHERE owner=? AND hash=?',
      [owner, hash],
    ).firstOrNull;
    if (duplicate != null && duplicate['id'] != id) return null;
    final revision = (previous?['revision'] as int? ?? 0) + 1;
    final updated = DateTime.now().toUtc().toIso8601String();
    final lineage = previous?['lineage'] ?? a['lineage'] ?? id;
    final source = a['source'] as String? ?? '';
    db.execute(
      'INSERT INTO memories VALUES(?,?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET content=excluded.content,source=excluded.source,updated=excluded.updated,hash=excluded.hash,revision=excluded.revision,base_hash=excluded.base_hash',
      [
        id,
        owner,
        content,
        source,
        updated,
        lineage,
        hash,
        revision,
        a['baseHash'] ?? previous?['hash'],
      ],
    );
    if (previous != null) {
      db.execute('DELETE FROM memory_search WHERE id=?', [id]);
    }
    db.execute('INSERT INTO memory_search(id,content) VALUES(?,?)', [
      id,
      content,
    ]);
    return <String, Object?>{
      'id': id,
      'content': content,
      if (previous != null) 'previous': previous['content'],
    };
  }

  void collectObjectHashes(Object? value, Set<String> hashes) {
    if (value is Map) {
      if (value['@object'] case final String hash) hashes.add(hash);
      for (final child in value.values) {
        collectObjectHashes(child, hashes);
      }
    } else if (value is List) {
      for (final child in value) {
        collectObjectHashes(child, hashes);
      }
    }
  }

  int collectObjects() {
    var removed = 0;
    final live = <String>{};
    for (final row in db.select('SELECT value FROM state')) {
      collectObjectHashes(jsonDecode(row['value'] as String), live);
    }
    for (final row in db.select('SELECT hash FROM objects')) {
      if (!live.contains(row['hash'])) {
        db.execute('DELETE FROM objects WHERE hash=?', [row['hash']]);
        removed++;
      }
    }
    return removed;
  }

  int physicalBytes() {
    final path = initialization[0] as String;
    if (path == ':memory:') return 0;
    var bytes = 0;
    for (final name in [path, '$path-wal']) {
      final file = File(name);
      if (file.existsSync()) bytes += file.lengthSync();
    }
    return bytes;
  }

  // 在工作线程合并维护请求，普通编辑不扫描全部已存状态，也不同步执行 VACUUM。
  // 设置最长延迟，避免持续的流式写入无限推迟无引用对象回收。
  final idleDelay = Duration(microseconds: initialization[2] as int);
  final maxDelay = Duration(microseconds: initialization[3] as int);
  final minimumInterval = Duration(microseconds: initialization[4] as int);
  Timer? maintenanceTimer;
  var objectsDirty = true; // Also reclaim leftovers from a previous shutdown.
  var databaseDirty = true;
  var closing = false;
  var lastActivity = DateTime.now();
  DateTime? pendingSince = lastActivity;
  DateTime? lastMaintenance;
  DateTime? lastVacuum;
  late void Function() maintain;

  DateTime maintenanceDue() {
    final idle = lastActivity.add(idleDelay);
    final deadline = pendingSince!.add(maxDelay);
    var due = idle.isBefore(deadline) ? idle : deadline;
    if (lastMaintenance case final previous?) {
      final earliest = previous.add(minimumInterval);
      if (due.isBefore(earliest)) due = earliest;
    }
    return due;
  }

  void scheduleMaintenance() {
    maintenanceTimer?.cancel();
    if (closing || (!objectsDirty && !databaseDirty)) return;
    pendingSince ??= DateTime.now();
    final delay = maintenanceDue().difference(DateTime.now());
    maintenanceTimer = Timer(
      delay.isNegative ? Duration.zero : delay,
      maintain,
    );
  }

  maintain = () {
    maintenanceTimer = null;
    if (closing) return;
    final now = DateTime.now();
    if (now.isBefore(maintenanceDue())) {
      scheduleMaintenance();
      return;
    }
    final idle = now.difference(lastActivity) >= idleDelay;
    try {
      if (objectsDirty) {
        if (transaction(collectObjects) > 0) replies.send('statsInvalidated');
        objectsDirty = false;
      }
      // PASSIVE 检查点不等待其他连接；仅在空闲且可回收页不少于 8 MiB、
      // 占数据库页数至少 20% 时，才完整整理数据库。
      if (idle) {
        final free =
            db.select('PRAGMA freelist_count').first.values.first as int;
        final pages = db.select('PRAGMA page_count').first.values.first as int;
        final pageSize =
            db.select('PRAGMA page_size').first.values.first as int;
        final vacuumAllowed =
            lastVacuum == null ||
            now.difference(lastVacuum!) >= const Duration(minutes: 30);
        if (free * pageSize >= 8 * 1024 * 1024 &&
            free * 5 >= pages &&
            vacuumAllowed) {
          db.execute('PRAGMA wal_checkpoint(TRUNCATE)');
          db.execute('VACUUM');
          replies.send('statsInvalidated');
          db.execute('PRAGMA wal_checkpoint(TRUNCATE)');
          lastVacuum = DateTime.now();
        } else {
          db.execute('PRAGMA wal_checkpoint(PASSIVE)');
        }
        databaseDirty = false;
      } else {
        db.execute('PRAGMA wal_checkpoint(PASSIVE)');
      }
    } catch (error, stack) {
      // 稍后重试；快照损坏或磁盘忙碌不能终止工作线程，
      // 也不能将已经提交的用户写入报告为请求失败。
      developer.log(
        'Automatic storage maintenance failed',
        name: 'AgentStorage',
        error: error,
        stackTrace: stack,
      );
    } finally {
      lastMaintenance = DateTime.now();
      pendingSince = objectsDirty || databaseDirty ? lastMaintenance : null;
      scheduleMaintenance();
    }
  };

  scheduleMaintenance();
  requests.listen((dynamic raw) {
    final m = raw as List;
    final id = m[0];
    final op = m[1];
    final a = m[2] as Map;
    lastActivity = DateTime.now();
    try {
      Object? result;
      switch (op) {
        case 'readConversation':
          // 卡片重试只展开指定会话，沿用整库读取时的对象校验。
          final snapshot = expand({'@conversation': a['id'] as String});
          // 打开卡片时在这里解析时间、处理事件和附件，重试等调用仍取原始快照。
          result = a['decode'] == true
              ? ConversationCodec.decodeSnapshot(snapshot as Map)
              : snapshot;
        case 'expandValue':
          result = expand(a['value']);
        case 'readWorkflow':
        case 'readWorkflowData':
          final value =
              db
                      .select("SELECT value FROM state WHERE key='workflow'")
                      .firstOrNull?['value']
                  as String?;
          final startup =
              op == 'readWorkflowData' && a['isolateConversations'] == true;
          final packed = value == null ? null : jsonDecode(value);
          if (startup) {
            // 工作流丢失或遗漏会话行时不能视为空白新库，否则首次自动保存会删掉原会话。
            if (value != null && packed is! Map) {
              throw const FormatException('Invalid workflow snapshot');
            }
            final storedKeys = {
              for (final row in db.select(
                "SELECT key FROM state WHERE key GLOB 'conversation:*'",
              ))
                row['key'] as String,
            };
            final referenced = <String>{};
            if (packed case {'sessions': final List sessions}) {
              for (final entry in sessions) {
                if (entry case {
                  'conversation': {'@conversation': final String id},
                }) {
                  if (entry['id'] != id) {
                    throw const FormatException('Wrong conversation reference');
                  }
                  referenced.add('conversation:$id');
                }
              }
            }
            if (packed case {'recycleBin': final List entries}) {
              for (final entry in entries) {
                if (entry is! Map) continue;
                final key = recycledConversationKey(entry['record']);
                if (key == null) continue;
                if (!referenced.add(key) || !storedKeys.contains(key)) {
                  throw const FormatException('Invalid recycled conversation');
                }
              }
            }
            for (final key in storedKeys) {
              if (!referenced.contains(key)) {
                throw const FormatException('Orphaned conversation snapshot');
              }
            }
          }
          if (value != null) {
            final data = expand(
              packed,
              isolateConversations: startup,
              lazyConversations: startup && a['lazyConversations'] == true,
            );
            result = op == 'readWorkflowData' ? data : jsonEncode(data);
          }
        case 'saveCanvas':
          final updated = db.select(
            r"UPDATE state SET value=json_set(value, '$.canvas', json(?), '$.canvasOrigin', json(?), '$.selectedId', ?) WHERE key='workflow' RETURNING 1",
            [
              jsonEncode(a['canvas']),
              jsonEncode(a['canvasOrigin']),
              a['selectedId'],
            ],
          );
          if (updated.isEmpty) throw StateError('Missing workflow snapshot');
        case 'saveWorkflow':
        case 'commitImport':
        case 'commitRecycle':
          packedRecycleRecords = transaction(() {
            final nextRecycleRecords = saveWorkflow(a['value'] as Object);
            if (op == 'commitRecycle') {
              final owners = jsonEncode(a['owners'] as List);
              db.execute(
                'DELETE FROM memory_search WHERE id IN (SELECT id FROM memories WHERE owner IN (SELECT value FROM json_each(?)))',
                [owners],
              );
              db.execute(
                'DELETE FROM memories WHERE owner IN (SELECT value FROM json_each(?))',
                [owners],
              );
            }
            if (op == 'commitImport') {
              for (final memory in a['memories'] as List) {
                putMemory(memory as Map);
              }
            }
            return nextRecycleRecords;
          });
        case 'commitMemoryImport':
          transaction(() {
            for (final memory in a['memories'] as List) {
              putMemory(memory as Map);
            }
          });
        case 'copyMemories':
          transaction(() {
            for (final entry in (a['mapping'] as Map).entries) {
              for (final memory in db.select(
                'SELECT * FROM memories WHERE owner=?',
                [entry.key],
              )) {
                final copyId = newMemoryId();
                db.execute(
                  'INSERT INTO memories SELECT ?,?,content,source,updated,lineage,hash,revision,base_hash FROM memories WHERE id=?',
                  [copyId, entry.value, memory['id']],
                );
                db.execute(
                  'INSERT INTO memory_search(id,content) VALUES(?,?)',
                  [copyId, memory['content']],
                );
              }
            }
          });
        case 'validateMemorySelection':
          final ids = (a['ids'] as List).cast<String>().toSet();
          final owned = db
              .select('SELECT id FROM memories WHERE owner=?', [a['owner']])
              .map((row) => row['id'] as String)
              .toSet();
          result = owned.containsAll(ids);
        case 'memories':
          final query = (a['query'] as String).trim();
          final limit = a['limit'] as int?;
          final offset = a['offset'] as int? ?? 0;
          if ((limit != null && limit < 1) || offset < 0) {
            throw const FormatException('Invalid memory page');
          }
          final owner = a['owner'];
          final exact = query.isEmpty
              ? null
              : db.select('SELECT * FROM memories WHERE owner=? AND id=?', [
                  owner,
                  query,
                ]).firstOrNull;
          if (exact != null || RegExp(r'^[0-9a-f]{32}$').hasMatch(query)) {
            final rows = <Map<String, Object?>>[
              if (exact != null && offset == 0)
                Map<String, Object?>.from(exact),
            ];
            result = a['page'] == true
                ? {'items': rows, 'total': exact == null ? 0 : 1}
                : rows;
            break;
          }
          final terms = memorySearchTerms(query);
          final longTerms = terms.where((t) => t.runes.length >= 3).toList();
          final shortTerms = terms.where((t) => t.runes.length < 3).toList();
          final conditions = <String>[];
          final args = <Object?>[owner];
          if (longTerms.isNotEmpty) {
            conditions.add(
              'id IN (SELECT id FROM memory_search WHERE memory_search MATCH ?)',
            );
            args.add(
              longTerms.map((t) => '"${t.replaceAll('"', '""')}"').join(' OR '),
            );
          }
          for (final term in shortTerms) {
            conditions.add('instr(lower(content),lower(?))>0');
            args.add(term);
          }
          final filter = conditions.isEmpty
              ? ''
              : ' AND (${conditions.join(' OR ')})';
          final where = 'WHERE owner=?$filter';
          final ranking = terms.isEmpty
              ? ''
              : '(CASE WHEN instr(lower(content),lower(?))>0 THEN ${terms.length + 1} ELSE 0 END + ${terms.map((_) => '(instr(lower(content),lower(?))>0)').join(' + ')}) DESC,';
          final rows = db
              .select(
                'SELECT * FROM memories $where ORDER BY $ranking updated DESC,id LIMIT ? OFFSET ?',
                [
                  ...args,
                  if (terms.isNotEmpty) ...[query, ...terms],
                  limit ?? -1,
                  offset,
                ],
              )
              .map((r) => Map<String, Object?>.from(r))
              .toList();
          result = a['page'] == true
              ? {
                  'items': rows,
                  'total': db
                      .select(
                        'SELECT count(*) AS total FROM memories $where',
                        args,
                      )
                      .single['total'],
                }
              : rows;
        case 'saveAutoMemories':
          result = transaction(() {
            final owner = a['owner'];
            final turnId = a['turnId'];
            final candidates = a['candidates'];
            final edits = a['edits'] as List? ?? const [];
            // 这些限制只针对单次不可信的提取响应，
            // 不限制智能体累计保留的记忆数量。
            if (owner is! String ||
                owner.isEmpty ||
                owner == 'global' ||
                turnId is! String ||
                turnId.isEmpty ||
                candidates is! List ||
                candidates.length + edits.length > 32) {
              throw const FormatException('Invalid automatic memory batch');
            }
            var added = 0;
            var skipped = 0;
            var updated = 0;
            var merged = 0;
            for (final edit in edits) {
              final content = edit['content'] as String;
              final targets = edit['targets'] as List;
              final rows = <Row>[];
              final ids = <String>{};
              for (final target in targets) {
                final id = target['id'] as String;
                final row = db.select(
                  'SELECT * FROM memories WHERE owner=? AND id=?',
                  [owner, id],
                ).firstOrNull;
                if (row == null ||
                    !isAutomaticMemory(row['source']) ||
                    row['hash'] != target['hash'] ||
                    row['revision'] != target['revision'] ||
                    !ids.add(id)) {
                  break;
                }
                rows.add(row);
              }
              if (rows.length != targets.length ||
                  rows.isEmpty ||
                  content.trim().isEmpty ||
                  content.length > 1000 ||
                  (rows.length > 1 &&
                      !memoryMergePreserves(
                        content,
                        rows.map((row) => row['content'] as String),
                      ))) {
                skipped++;
                continue;
              }
              final hash = memoryContentHash(content);
              final duplicate = db.select(
                'SELECT id FROM memories WHERE owner=? AND hash=?',
                [owner, hash],
              ).firstOrNull;
              if (duplicate != null && !ids.contains(duplicate['id'])) {
                skipped++;
                continue;
              }
              final keeper = duplicate?['id'] ?? rows.first['id'];
              final entry = putMemory({
                'id': keeper,
                'owner': owner,
                'content': content,
                'source': jsonEncode({'automatic': true, 'turnId': turnId}),
              });
              if (entry == null && duplicate == null) {
                skipped++;
                continue;
              }
              for (final id in ids.where((id) => id != keeper)) {
                db.execute('DELETE FROM memories WHERE id=?', [id]);
                db.execute('DELETE FROM memory_search WHERE id=?', [id]);
              }
              if (ids.length > 1) {
                merged++;
              } else if (entry != null) {
                updated++;
              } else {
                skipped++;
              }
            }
            for (final candidate in candidates) {
              if (candidate is! String || candidate.length > 16384) {
                throw const FormatException(
                  'Invalid automatic memory candidate',
                );
              }
              final content = candidate.replaceAll('\r\n', '\n').trim();
              if (content.isEmpty) {
                skipped++;
                continue;
              }
              final hash = memoryContentHash(content);
              if (db.select('SELECT 1 FROM memories WHERE owner=? AND hash=?', [
                owner,
                hash,
              ]).isNotEmpty) {
                skipped++;
                continue;
              }
              var id = newMemoryId();
              while (db.select('SELECT 1 FROM memories WHERE id=?', [
                id,
              ]).isNotEmpty) {
                id = newMemoryId();
              }
              final entry = putMemory({
                'id': id,
                'owner': owner,
                'content': content,
                'source': jsonEncode({'automatic': true, 'turnId': turnId}),
              });
              if (entry != null) {
                added++;
              } else {
                skipped++;
              }
            }
            return {
              'added': added,
              'skipped': skipped,
              if (edits.isNotEmpty) 'updated': updated,
              if (edits.isNotEmpty) 'merged': merged,
            };
          });
        case 'putMemory':
          result = transaction(() => putMemory(a));
        case 'deleteMemory':
          result = transaction(() {
            final row = db.select('SELECT owner,content FROM memories WHERE id=?', [
              a['id'],
            ]).firstOrNull;
            if (a['owner'] != null && row?['owner'] != a['owner']) {
              throw StateError('Memory is outside the agent scope');
            }
            db.execute('DELETE FROM memories WHERE id=?', [a['id']]);
            db.execute('DELETE FROM memory_search WHERE id=?', [a['id']]);
            if (row == null) return null;
            return <String, Object?>{'id': a['id'], 'content': row['content']};
          });
        case 'exportSnapshot':
          result = transaction(() {
            final saved =
                db
                        .select("SELECT value FROM state WHERE key='workflow'")
                        .firstOrNull?['value']
                    as String?;
            final workflow = saved == null ? null : jsonDecode(saved);
            if (workflow is Map) {
              workflow.remove('recycleBin');
              if (a['includeRoleplayLibrary'] == false) {
                workflow.remove('roleplayLibrary');
              }
            }
            return {
              'workflow': workflow == null ? null : expand(workflow),
              'memories': db
                  .select('SELECT * FROM memories ORDER BY updated DESC')
                  .map((r) => Map<String, Object?>.from(r))
                  .toList(),
            };
          });
        case 'allMemories':
          result = db
              .select('SELECT * FROM memories ORDER BY updated DESC')
              .map((r) => Map<String, Object?>.from(r))
              .toList();
        case 'stats':
          // 按已保存的状态 JSON 拆分占用，不解压共享正文对象。
          // 上下文字段包含键、分隔符和打包后的值；
          // 其余括号和会话字段计入聊天记录。
          var conversationBytes = 0;
          var contextBytes = 0;
          var workflowBytes = 0;
          var recycleBinBytes = 0;
          var roleplayLibraryBytes = 0;
          final roleplayHashes = <String>{};
          final recycledKeys = <String>{};
          for (final row in db.select(
            "SELECT key,value FROM state WHERE key='workflow' UNION ALL "
            "SELECT key,value FROM state WHERE key<>'workflow'",
          )) {
            final text = row['value'] as String;
            final bytes = utf8.encode(text).length;
            if ((row['key'] as String).startsWith('conversation:')) {
              if (recycledKeys.contains(row['key'])) {
                recycleBinBytes += bytes;
                continue;
              }
              Object? snapshot;
              try {
                snapshot = jsonDecode(text);
              } on FormatException {
                // 仍可统计原文总大小，不再尝试拆分损坏的上下文。
              }
              if (snapshot is! Map) {
                conversationBytes += bytes;
                continue;
              }
              var context = 0;
              for (final key in [
                'history',
                'summary',
                'contextBudgetTokens',
                'contextCompactionPercent',
              ]) {
                if (snapshot.containsKey(key)) {
                  context +=
                      utf8.encode(jsonEncode({key: snapshot[key]})).length - 1;
                }
              }
              contextBytes += context;
              conversationBytes += bytes - context;
            } else {
              var recycled = 0;
              if (row['key'] == 'workflow') {
                final snapshot = jsonDecode(text) as Map;
                final entries = snapshot['recycleBin'];
                if (entries is List && entries.isNotEmpty) {
                  for (final entry in entries.whereType<Map>()) {
                    if (recycledConversationKey(entry['record'])
                        case final key?) {
                      recycledKeys.add(key);
                    }
                  }
                  // 键和空列表结构仍计入工作流元数据。
                  recycled = utf8.encode(jsonEncode(entries)).length - 2;
                }
                final cards = snapshot['roleplayLibrary'];
                if (cards is List && cards.isNotEmpty) {
                  roleplayLibraryBytes =
                      utf8.encode(jsonEncode(cards)).length - 2;
                  collectObjectHashes(cards, roleplayHashes);
                }
              }
              recycleBinBytes += recycled;
              workflowBytes += bytes - recycled;
            }
          }
          final objectBytes =
              db
                      .select(
                        'SELECT COALESCE(SUM(length(body)),0) AS n FROM objects',
                      )
                      .first['n']
                  as int;
          final roleplayObjectBytes = roleplayHashes.isEmpty
              ? 0
              : db.select(
                      'SELECT COALESCE(SUM(length(body)),0) AS n FROM objects '
                      'WHERE hash IN (SELECT value FROM json_each(?))',
                      [jsonEncode(roleplayHashes.toList())],
                    ).first['n']
                    as int;
          result = {
            'memories': db
                .select('SELECT COUNT(*) AS n FROM memories')
                .first['n'],
            'objects': db
                .select('SELECT COUNT(*) AS n FROM objects')
                .first['n'],
            'bytes':
                (db.select('PRAGMA page_count').first.values.first as int) *
                (db.select('PRAGMA page_size').first.values.first as int),
            // 字节长度对应实际保存的载荷；剩余数据库页
            // 包含索引、记录开销和可复用空间。
            'breakdown': {
              'objects': objectBytes - roleplayObjectBytes,
              'roleplayObjects': roleplayObjectBytes,
              'state': db
                  .select(
                    'SELECT COALESCE(SUM(length(CAST(value AS BLOB))),0) AS n FROM state',
                  )
                  .first['n'],
              'memories': db
                  .select(
                    'SELECT COALESCE(SUM(length(CAST(content AS BLOB))),0) AS n FROM memories',
                  )
                  .first['n'],
            },
            'stateBreakdown': {
              'conversations': conversationBytes,
              'context': contextBytes,
              'workflow': workflowBytes - roleplayLibraryBytes,
              'recycleBin': recycleBinBytes,
              'roleplayLibrary': roleplayLibraryBytes,
            },
          };
        case 'clean':
          final before = physicalBytes();
          final removed = transaction(collectObjects);
          db.execute('PRAGMA wal_checkpoint(TRUNCATE)');
          db.execute('VACUUM');
          db.execute('PRAGMA wal_checkpoint(TRUNCATE)');
          objectsDirty = false;
          databaseDirty = false;
          pendingSince = null;
          maintenanceTimer?.cancel();
          lastMaintenance = DateTime.now();
          lastVacuum = lastMaintenance;
          final freed = before - physicalBytes();
          result = {
            'objectsRemoved': removed,
            'bytesFreed': freed > 0 ? freed : 0,
          };
        case 'referencedMediaFiles':
          final pattern = RegExp(
            r'"mediaFile"\s*:\s*"([a-f0-9]{16,64}\.[a-z0-9]{2,5})"',
          );
          final inlinePattern = RegExp(
            r'([a-f0-9]{32}\.(?:png|jpg|jpeg|webp|gif|bmp))',
            caseSensitive: false,
          );
          final refs = <String>{};
          void collectRefs(String text) {
            for (final match in pattern.allMatches(text)) {
              final name = match.group(1);
              if (name != null) refs.add(name);
            }
            for (final match in inlinePattern.allMatches(text)) {
              final name = match.group(1);
              if (name != null) refs.add(name.toLowerCase());
            }
          }
          for (final row in db.select('SELECT value FROM state')) {
            final value = row['value'];
            if (value is String) collectRefs(value);
          }
          for (final row in db.select('SELECT body FROM objects')) {
            final body = row['body'];
            if (body is! List<int>) continue;
            final raw = AgentCompression.decompressObject(
              body is Uint8List ? body : Uint8List.fromList(body),
            );
            collectRefs(utf8.decode(raw, allowMalformed: true));
          }
          result = refs.toList();
        case 'close':
          closing = true;
          maintenanceTimer?.cancel();
          db.close();
          requests.close();
        default:
          throw StateError('Unknown storage operation');
      }
      if (const {
        'saveWorkflow',
        'saveCanvas',
        'commitImport',
        'commitMemoryImport',
        'commitRecycle',
        'copyMemories',
        'putMemory',
        'saveAutoMemories',
        'deleteMemory',
      }.contains(op)) {
        objectsDirty =
            objectsDirty ||
            op == 'saveWorkflow' ||
            op == 'commitImport' ||
            op == 'commitRecycle';
        databaseDirty = true;
        scheduleMaintenance();
      }
      replies.send([id, true, result]);
    } catch (e) {
      replies.send([id, false, e.toString()]);
    }
  });
}
