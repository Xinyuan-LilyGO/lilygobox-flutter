import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/features/assistant/data/assistant_tools.dart';
import 'package:lilygobox/features/assistant/data/local_process_runner.dart';
import 'package:lilygobox/features/assistant/domain/permissions.dart';

Map<String, Object?> command(
  String script,
  String directory, {
  int timeout = 10,
  int yieldMs = 5000,
}) => {
  'executable': Platform.isWindows ? 'powershell.exe' : '/bin/sh',
  'arguments': Platform.isWindows
      ? ['-NoLogo', '-NoProfile', '-NonInteractive', '-Command', script]
      : ['-c', script],
  'working_directory': directory,
  'reason': 'Verify local execution',
  'timeout_seconds': timeout,
  'yield_ms': yieldMs,
};

void main() {
  late Directory root;
  late AssistantTools tools;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('lilygobox-process-');
    tools = AssistantTools();
  });
  tearDown(() async {
    await tools.dispose();
    await root.delete(recursive: true);
  });

  test(
    'commands use one execution permission, independent of model declarations',
    () async {
      final prepared = await tools.prepare('run_command', {
        ...command('echo harmless', root.path),
        'capabilities': ['execution'],
      });
      expect(await tools.requiredApprovals(prepared, AiPermissions()), [
        AiPermissionCategory.execution,
      ]);
      final configured = AiPermissions(
        mode: AiApprovalMode.custom,
        execution: true,
        fullFiles: false,
        network: false,
      );
      expect(await tools.requiredApprovals(prepared, configured), isEmpty);
      expect(await tools.isAllowed(prepared, configured), isTrue);
      expect(
        await tools.requiredApprovals(
          prepared,
          AiPermissions(
            mode: AiApprovalMode.custom,
            execution: false,
            fullFiles: true,
            network: true,
          ),
        ),
        [AiPermissionCategory.execution],
      );
    },
  );

  test(
    'full file access is custom-mode only and does not require folder grants',
    () async {
      final path = '${root.path}/file.txt';
      expect(
        await AiPermissions(fullFiles: true).allowsFile(path, write: true),
        isFalse,
      );
      final full = AiPermissions(mode: AiApprovalMode.custom, fullFiles: true);
      expect(await full.allowsFile(path, write: true), isTrue);
      expect(await full.allowsFile(path, write: false), isTrue);
      final missing = await tools.requiredApprovals(
        await tools.prepare('write_file', {
          'path': path,
          'content': 'hello',
          'expected_content': null,
        }),
        full,
      );
      expect(missing, isEmpty);
    },
  );

  test('command arguments are frozen and unsupported directories fail before approval', () async {
    final args = command('echo hello', root.path);
    final prepared = await tools.prepare('run_command', args);
    (args['arguments'] as List).clear();
    expect(prepared.arguments['arguments'], isNotEmpty);
    await expectLater(
      tools.prepare('run_command', {
        ...command('echo hello', '${root.path}/missing'),
      }),
      throwsA(isA<FileSystemException>()),
    );
    await expectLater(
      tools.prepare('run_command', {
        ...command('echo hello', root.path),
        'timeout_seconds': 0,
      }),
      throwsFormatException,
    );
  });

  test('process capacity is shared and overflow queues until an earlier process exits', () async {
    final pool = LocalProcessPool(maximumRunning: 2);
    final runners = List.generate(3, (_) => LocalProcessRunner(pool: pool));
    addTearDown(() async {
      for (final runner in runners) {
        await runner.dispose();
      }
    });
    final script = Platform.isWindows
        ? r"$null = [Console]::ReadLine(); Write-Output 'finished'"
        : 'read value; echo finished';
    final first = await runners[0].start(
      command(script, root.path, yieldMs: 0),
    );
    final second = await runners[1].start(
      command(script, root.path, yieldMs: 0),
    );
    var launched = false;
    var validated = false;
    final waiting = runners[2]
        .start(
          command('echo queued-command', root.path, yieldMs: 0),
          beforeStart: () async {
            validated = true;
          },
        )
        .then((value) {
          launched = true;
          return value;
        });
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(launched, isFalse);
    expect(validated, isFalse);
    await runners[0].input({
      'process_id': first['process_id'],
      'input': 'continue\n',
    });
    final third = await waiting.timeout(const Duration(seconds: 10));
    expect(third['process_id'], isNotNull);
    expect(validated, isTrue);
    final stillRunning = await runners[1].read({
      'process_id': second['process_id'],
      'wait_ms': 0,
      'cursor': 0,
    });
    expect(stillRunning['running'], isTrue);
  });

  test(
    'queued commands cancel promptly without stopping another agent process',
    () async {
      final pool = LocalProcessPool(maximumRunning: 1);
      final firstRunner = LocalProcessRunner(pool: pool);
      final queuedRunner = LocalProcessRunner(pool: pool);
      addTearDown(firstRunner.dispose);
      addTearDown(queuedRunner.dispose);
      final script = Platform.isWindows
          ? r'$null = [Console]::ReadLine()'
          : 'read value';
      final first = await firstRunner.start(
        command(script, root.path, yieldMs: 0),
      );
      final abort = Completer<void>();
      final pending = queuedRunner.start(
        command('echo should-not-launch', root.path, yieldMs: 0),
        abort: abort.future,
      );
      final cancelled = expectLater(pending, throwsStateError);
      abort.complete();
      await cancelled.timeout(const Duration(seconds: 2));
      final running = await firstRunner.read({
        'process_id': first['process_id'],
        'wait_ms': 0,
        'cursor': 0,
      });
      expect(running['running'], isTrue);
      final afterDispose = queuedRunner.start(
        command('echo also-cancelled', root.path, yieldMs: 0),
      );
      final disposed = expectLater(afterDispose, throwsStateError);
      await queuedRunner.dispose();
      await disposed.timeout(const Duration(seconds: 2));
    },
  );

  test(
    'failed process launch releases capacity for the next queued command',
    () async {
      final runner = LocalProcessRunner(
        pool: LocalProcessPool(maximumRunning: 1),
      );
      addTearDown(runner.dispose);
      await expectLater(
        runner.start({
          ...command('echo unused', root.path),
          'executable': '${root.path}/missing-executable',
        }),
        throwsA(isA<ProcessException>()),
      );
      final result = await runner
          .start(command('echo recovered', root.path))
          .timeout(const Duration(seconds: 10));
      expect(result['output'], contains('recovered'));
    },
  );

  Future<String> executeApproved(
    AiPreparedTool tool, {
    bool Function()? isCancelled,
  }) => tools.execute(
    tool,
    commandSafetyApproved: true,
    isCancelled: isCancelled,
  );

  Future<Map<String, dynamic>> finish(Map<String, dynamic> result) async {
    for (var i = 0; result['running'] == true && i < 20; i++) {
      final poll = await tools.prepare('read_process', {
        'process_id': result['process_id'],
        'wait_ms': 1000,
      });
      result = jsonDecode(await executeApproved(poll)) as Map<String, dynamic>;
    }
    expect(result['running'], isFalse);
    return result;
  }

  test(
    'executes a real process and reports stdout, stderr, exit code and cursor',
    () async {
      final script = Platform.isWindows
          ? "[Console]::OutputEncoding = [Text.Encoding]::UTF8; Write-Output 'output-marker'; [Console]::Error.WriteLine('error-marker'); exit 7"
          : "printf 'output-marker'; printf 'error-marker' >&2; exit 7";
      final result = await finish(
        jsonDecode(
          await executeApproved(
            await tools.prepare('run_command', command(script, root.path)),
          ),
        ) as Map<String, dynamic>,
      );
      expect(result['ok'], isFalse);
      expect(result['exit_code'], 7);
      expect(result['output'], contains('output-marker'));
      expect(result['output'], contains('error-marker'));
      final tail = jsonDecode(
        await executeApproved(
          await tools.prepare('read_process', {
            'process_id': result['process_id'],
            'cursor': result['output_cursor'],
            'wait_ms': 0,
          }),
        ),
      ) as Map;
      expect(tail['output'], isEmpty);
    },
  );

  test(
    'long processes can receive stdin and are polled without new approvals',
    () async {
      final script = Platform.isWindows
          ? r'$line = [Console]::ReadLine(); Write-Output $line'
          : r'read line; printf "%s" "$line"';
      final started = jsonDecode(
        await executeApproved(
          await tools.prepare(
            'run_command',
            command(script, root.path, yieldMs: 0),
          ),
        ),
      ) as Map<String, dynamic>;
      expect(started['running'], isTrue);
      final input = await tools.prepare('write_process_input', {
        'process_id': started['process_id'],
        'input': 'stdin-marker\n',
      });
      expect(await tools.requiredApprovals(input, AiPermissions()), isEmpty);
      await executeApproved(input);
      final result = await finish(started);
      expect(result['output'], contains('stdin-marker'));
      expect(result['exit_code'], 0);
      await expectLater(
        tools
            .prepare('read_process', {'process_id': 'other'})
            .then((tool) => executeApproved(tool)),
        throwsStateError,
      );
    },
  );

  test('wait_for_exit accepts only booleans and remains optional', () async {
    final args = command('echo hello', root.path);
    final plain = await tools.prepare('run_command', args);
    expect(plain.arguments.containsKey('wait_for_exit'), isFalse);
    final disabled = await tools.prepare('run_command', {
      ...args,
      'wait_for_exit': false,
    });
    expect(disabled.arguments['wait_for_exit'], isFalse);
    await expectLater(
      tools.prepare('run_command', {...args, 'wait_for_exit': 'true'}),
      throwsFormatException,
    );
  });

  test(
    'exit waiters share completion without consuming process output',
    () async {
      await tools
          .waitForProcessExit('unknown')
          .timeout(const Duration(seconds: 1));
      final script = Platform.isWindows
          ? r'$null = [Console]::ReadLine(); [Console]::Write("last-output")'
          : 'read value; printf last-output';
      final prepared = await tools.prepare('run_command', {
        ...command(script, root.path, yieldMs: 0),
        'wait_for_exit': true,
      });
      expect(prepared.arguments['wait_for_exit'], isTrue);
      final started = jsonDecode(await executeApproved(prepared)) as Map;
      expect(started['running'], isTrue);
      final id = started['process_id'] as String;
      var completed = false;
      final first = tools.waitForProcessExit(id).then((_) => completed = true);
      final second = tools.waitForProcessExit(id);
      await Future<void>.delayed(Duration.zero);
      expect(completed, isFalse);
      await executeApproved(
        await tools.prepare('write_process_input', {
          'process_id': id,
          'input': 'continue\n',
        }),
      );
      await second.timeout(const Duration(seconds: 10));
      await first;
      expect(completed, isTrue);
      await tools.waitForProcessExit(id);
      expect(tools.processSnapshot('process-0', 0), isNull);
      expect(tools.processSnapshot(id, 0)?['output'], 'last-output');
      expect(tools.processSnapshot(id, 5)?['output'], 'output');
      expect(tools.processSnapshot(id, 11)?['output'], isEmpty);
      expect(tools.processSnapshot(id, 11)?['running'], isFalse);
      final read = await tools.prepare('read_process', {
        'process_id': id,
        'wait_ms': 0,
        'cursor': started['output_cursor'],
      });
      final result = jsonDecode(await executeApproved(read)) as Map;
      expect(result['running'], isFalse);
      expect(result['exit_code'], 0);
      expect(result['output'], 'last-output');
      expect(jsonDecode(await executeApproved(read)), result);
    },
  );

  test(
    'forgetting a running process releases existing and new waiters',
    () async {
      final runner = LocalProcessRunner();
      addTearDown(runner.dispose);
      final started = await runner.start(
        command(
          Platform.isWindows ? r'$null = [Console]::ReadLine()' : 'read value',
          root.path,
          yieldMs: 0,
        ),
      );
      final id = started['process_id'] as String;
      final waiting = runner.waitForProcessExit(id);
      await runner.cancelAll(forget: true);
      await waiting.timeout(const Duration(seconds: 1));
      await runner.waitForProcessExit(id).timeout(const Duration(seconds: 1));
      await expectLater(
        runner.read({'process_id': id, 'wait_ms': 0, 'cursor': 0}),
        throwsStateError,
      );
    },
  );

  test('archived output supports absolute cursors and exact page reads', () async {
    final runner = LocalProcessRunner();
    addTearDown(runner.dispose);
    final script = Platform.isWindows
        ? r'foreach ($i in 1..1024) { [Console]::Write(("0123456789" * 8)) }; [Console]::Write("end")'
        : r'i=0; while [ "$i" -lt 1024 ]; do printf "0123456789%.0s" 1 2 3 4 5 6 7 8; i=$((i+1)); done; printf end';
    final started = await runner.start(command(script, root.path, yieldMs: 0));
    final id = started['process_id'] as String;
    await runner.waitForProcessExit(id).timeout(const Duration(seconds: 12));
    final expected = '${'0123456789' * 8192}end';
    final start = expected.length - LocalProcessRunner.maxOutputCharacters;
    for (final cursor in [
      0,
      start - 1,
      start,
      start + 11,
      expected.length - 4,
      expected.length,
      expected.length + 1,
    ]) {
      final result = await runner.read({
        'process_id': id,
        'wait_ms': 0,
        'cursor': cursor,
      });
      expect(result['exit_code'], 0);
      final from = cursor.clamp(0, expected.length);
      final end = (from + LocalProcessRunner.maxOutputCharacters).clamp(
        from,
        expected.length,
      );
      expect(result['output_cursor'], end);
      expect(result['output_end'], expected.length);
      expect(result['output_truncated'], isFalse);
      expect(result['output_has_more'], end < expected.length);
      expect(result['output'], expected.substring(from, end));
    }
    final tail = runner.processSnapshot(id, 0)!;
    expect(tail['output_truncated'], isTrue);
    expect(tail['output'], expected.substring(start));
  });

  test('output page stays bounded and offers continuation', () async {
    final script = Platform.isWindows
        ? "[Console]::Write(('x' * 80000))"
        : "head -c 80000 /dev/zero | tr '\\0' x";
    final result = await finish(
      jsonDecode(
        await executeApproved(
          await tools.prepare('run_command', command(script, root.path)),
        ),
      ) as Map<String, dynamic>,
    );
    expect(
      (result['output'] as String).length,
      lessThanOrEqualTo(LocalProcessRunner.maxOutputCharacters),
    );
    expect(result['output_truncated'], isFalse);
    expect(result['output_has_more'], isTrue);
    expect(result['output_end'], 80000);
    final next = jsonDecode(
      await executeApproved(
        await tools.prepare('read_process', {
          'process_id': result['process_id'],
          'cursor': result['output_cursor'],
          'wait_ms': 0,
        }),
      ),
    );
    expect(
      (result['output'] as String) + (next['output'] as String),
      'x' * 80000,
    );
    expect(next['output_has_more'], isFalse);
  });

  test(
    'timeouts terminate the process and preserve the failure result',
    () async {
      final script = Platform.isWindows
          ? 'Start-Sleep -Seconds 30'
          : 'sleep 30';
      final result = await finish(
        jsonDecode(
          await executeApproved(
            await tools.prepare(
              'run_command',
              command(script, root.path, timeout: 1),
            ),
          ),
        ) as Map<String, dynamic>,
      );
      expect(result['timed_out'], isTrue);
      expect(result['ok'], isFalse);
    },
  );

  test(
    'cancellation during process startup cannot leave a running command',
    () async {
      final prepared = await tools.prepare(
        'run_command',
        command(
          Platform.isWindows ? 'Start-Sleep -Seconds 30' : 'sleep 30',
          root.path,
          yieldMs: 0,
        ),
      );
      final launching = executeApproved(prepared);
      final assertion = expectLater(launching, throwsStateError);
      await tools.cancelProcesses();
      await assertion;
    },
  );

  test(
    'cancelling a running command terminates it and exposes stopped state',
    () async {
      final started = jsonDecode(
        await executeApproved(
          await tools.prepare(
            'run_command',
            command(
              Platform.isWindows ? 'Start-Sleep -Seconds 30' : 'sleep 30',
              root.path,
              yieldMs: 0,
            ),
          ),
        ),
      ) as Map<String, dynamic>;
      await tools.cancelProcesses();
      final result = await finish(started);
      expect(result['stopped'], isTrue);
      expect(result['ok'], isFalse);
    },
  );

  test(
    'explicit stop is a successful operation and releases the process',
    () async {
      final started = jsonDecode(
        await executeApproved(
          await tools.prepare(
            'run_command',
            command(
              Platform.isWindows ? 'Start-Sleep -Seconds 30' : 'sleep 30',
              root.path,
              yieldMs: 0,
            ),
          ),
        ),
      ) as Map<String, dynamic>;
      final result = jsonDecode(
        await executeApproved(
          await tools.prepare('stop_process', {
            'process_id': started['process_id'],
          }),
        ),
      ) as Map;
      expect(result['ok'], isTrue);
      expect(result['stopped'], isTrue);
      expect(result['running'], isFalse);
    },
  );

  test(
    'clearing a conversation invalidates previous process handles and logs',
    () async {
      final started = jsonDecode(
        await executeApproved(
          await tools.prepare(
            'run_command',
            command('echo private-marker', root.path),
          ),
        ),
      ) as Map<String, dynamic>;
      await tools.cancelProcesses(forget: true);
      await expectLater(
        executeApproved(
          await tools.prepare('read_process', {
            'process_id': started['process_id'],
            'wait_ms': 0,
          }),
        ),
        throwsStateError,
      );
    },
  );

  test(
    'stop records stopped_by user when stopped manually and omits it otherwise',
    () async {
      final runner = LocalProcessRunner();
      addTearDown(runner.dispose);
      final script = Platform.isWindows
          ? r'$null = [Console]::ReadLine()'
          : 'read value';
      final manual = await runner.start(
        command(script, root.path, yieldMs: 0),
      );
      final manualId = manual['process_id'] as String;
      final manualStopped = await runner.stop(manualId, stoppedBy: 'user');
      expect(manualStopped['stopped'], isTrue);
      expect(manualStopped['stopped_by'], 'user');
      expect(runner.processStoppedBy(manualId), 'user');
      expect(runner.processSnapshot(manualId, 0)?['stopped_by'], 'user');

      final regular = await runner.start(
        command(script, root.path, yieldMs: 0),
      );
      final regularId = regular['process_id'] as String;
      final regularStopped = await runner.stop(regularId);
      expect(regularStopped['stopped'], isTrue);
      expect(regularStopped.containsKey('stopped_by'), isFalse);
      expect(runner.processStoppedBy(regularId), isNull);
    },
  );

  test(
    'runningProcesses and onRunningChanged track launch, stop and exit',
    () async {
      final runner = LocalProcessRunner();
      addTearDown(runner.dispose);
      var changes = 0;
      runner.onRunningChanged = () => changes++;
      final script = Platform.isWindows
          ? r'$null = [Console]::ReadLine()'
          : 'read value';
      final started = await runner.start(
        command(script, root.path, yieldMs: 0),
      );
      final id = started['process_id'] as String;
      expect(changes, greaterThanOrEqualTo(1));
      expect(runner.runningProcesses().single.id, id);
      expect(runner.runningProcesses().single.stopped, isFalse);

      final beforeStop = changes;
      await runner.stop(id, stoppedBy: 'user');
      expect(changes, greaterThan(beforeStop));
      expect(runner.runningProcesses(), isEmpty);
    },
  );
}
