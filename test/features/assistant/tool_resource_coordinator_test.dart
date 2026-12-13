import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/features/assistant/data/assistant_tools.dart';
import 'package:lilygobox/features/assistant/data/tool_resource_coordinator.dart';

class _Tools extends AssistantTools {
  _Tools(this.run);
  final Future<String> Function(AiPreparedTool) run;
  final exit = Completer<void>();

  @override
  Future<String> execute(
    AiPreparedTool tool, {
    Future<void>? abort,
    bool Function()? isCancelled,
    bool commandSafetyApproved = false,
    bool allowAllPermissions = false,
  }) => run(tool);

  @override
  Future<void> waitForProcessExit(String id) {
    expect(id, 'process-3');
    return exit.future;
  }
}

AiPreparedTool _command(
  Directory directory,
  String executable,
  List<String> args,
) => AiPreparedTool('run_command', {
  'executable': executable,
  'arguments': args,
  'working_directory': directory.path,
}, target: directory.path);

void main() {
  late Directory root;
  late ToolResourceCoordinator coordinator;
  setUp(() async {
    coordinator = ToolResourceCoordinator();
    root = await Directory.systemTemp.createTemp('lilygobox-resource-');
  });
  tearDown(() async {
    await root.delete(recursive: true);
  });

  test('two agents writing the same version only commit once', () async {
    final file = File('${root.path}/sample.txt');
    await file.writeAsString('original');
    final first = AssistantTools();
    final second = AssistantTools();
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    Future<AiPreparedTool> prepare(AssistantTools tools, String content) =>
        tools.prepare('write_file', {
          'path': file.path,
          'expected_content': 'original',
          'content': content,
        });
    final a = await prepare(first, 'first');
    final b = await prepare(second, 'second');
    await Future.wait([
      coordinator.execute(first, a).then<void>((_) {}),
      expectLater(
        coordinator.execute(second, b),
        throwsA(isA<FileSystemException>()),
      ),
    ]);
    expect(await file.readAsString(), 'first');
    await coordinator.execute(
      second,
      await second.prepare('write_file', {
        ...b.arguments,
        'expected_content': 'first',
      }),
    );
    expect(await file.readAsString(), 'second');
  });

  test(
    'cancelling a queued write does not release the current owner',
    () async {
      const write = AiPreparedTool('write_file', {}, target: 'a');
      const other = AiPreparedTool('write_file', {}, target: 'b');
      final gate = Completer<String>();
      final owner = _Tools((_) => gate.future);
      final seen = <String>[];
      final next = _Tools((tool) async {
        seen.add(tool.target!);
        return 'ok';
      });
      final active = coordinator.execute(owner, write);
      final abort = Completer<void>();
      final cancelled = coordinator.execute(next, write, abort: abort.future);
      final queued = coordinator.execute(next, write);
      abort.complete();
      await expectLater(cancelled, throwsStateError);
      await coordinator.execute(next, other);
      expect(seen, ['b']);
      gate.complete('done');
      await active;
      await queued;
      expect(seen, ['b', 'a']);
    },
  );

  test(
    'Flutter project stays busy after yielding until the owning process exits',
    () async {
      await File('${root.path}/pubspec.yaml').create();
      final nested = await Directory('${root.path}/test').create();
      final other = await Directory('${root.path}/other').create();
      await File('${other.path}/pubspec.yaml').create();
      final owner = _Tools(
        (_) async => '{"running":true,"process_id":"process-3"}',
      );
      final seen = <AiPreparedTool>[];
      final next = _Tools((tool) async {
        seen.add(tool);
        return '{"running":false}';
      });
      final build = _command(root, r'C:\SDK\bin\flutter.bat', [
        'build',
        'windows',
      ]);
      final test = _command(nested, '/bin/sh', ['-c', 'flutter test']);
      final clean = _command(root, 'pwsh.exe', [
        '-Command',
        r"& 'C:\SDK path\flutter.bat' clean",
      ]);
      final unrelated = _command(other, 'flutter', ['analyze']);
      final search = _command(root, 'git', ['grep', 'flutter test']);
      final abort = Completer<void>();
      await coordinator.execute(owner, build, abort: abort.future);
      abort.complete();
      final queued = coordinator.execute(next, test);
      final queuedClean = coordinator.execute(next, clean);
      for (final name in [
        'read_process',
        'write_process_input',
        'stop_process',
      ]) {
        await coordinator.execute(next, AiPreparedTool(name, const {}));
      }
      await coordinator.execute(next, unrelated);
      await coordinator.execute(next, search);
      expect(seen.map((tool) => tool.name), [
        'read_process',
        'write_process_input',
        'stop_process',
        'run_command',
        'run_command',
      ]);
      expect(seen, containsAll([unrelated, search]));
      owner.exit.complete();
      await Future.wait([queued, queuedClean]);
      expect(seen, containsAll([test, clean]));
    },
  );
}
