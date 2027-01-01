import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/domain/permissions.dart';

import 'assistant_test_scope.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('lilygobox-exit-wakeup-');
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  Map<String, Object?> sseToolCall(String id, String name, Map<String, Object?> args) => {
    'choices': [
      {
        'delta': {
          'tool_calls': [
            {
              'index': 0,
              'id': id,
              'type': 'function',
              'function': {
                'name': name,
                'arguments': jsonEncode(args),
              },
            },
          ],
        },
        'finish_reason': 'tool_calls',
      },
    ],
  };

  Map<String, Object?> sseText(String text) => {
    'choices': [
      {
        'delta': {'content': text},
        'finish_reason': 'stop',
      },
    ],
  };

  http.StreamedResponse sseResponse(List<Map<String, Object?>> chunks) {
    final payload = '${chunks.map((c) => 'data: ${jsonEncode(c)}\n\n').join()}data: [DONE]\n\n';
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(payload)),
      200,
      headers: {'content-type': 'text/event-stream'},
    );
  }

  Map<String, Object?> longCommandArgs({bool? waitForExit}) => {
    'executable': Platform.isWindows ? 'powershell.exe' : '/bin/sh',
    'arguments': Platform.isWindows
        ? ['-NoProfile', '-Command', r'$null = [Console]::ReadLine(); Write-Output "done-marker"']
        : ['-c', 'read line; printf "done-marker"'],
    'working_directory': root.path,
    'reason': 'Test background exit notification',
    'yield_ms': 0,
    'wait_for_exit': ?waitForExit,
  };

  test('does not auto-wake idle AI when user stops a background command manually', () async {
    final theme = ThemeProvider();
    final language = LanguageProvider();
    final shell = AppShellProvider();
    final split = SplitViewProvider();
    final requests = <Map<String, Object?>>[];
    final wakeupSeen = Completer<void>();
    var step = 0;

    final scope = await createAssistantTestScope(
      theme: theme,
      language: language,
      shell: shell,
      splitView: split,
      client: MockClient.streaming((request, body) async {
        final decoded = jsonDecode(await body.bytesToString()) as Map<String, Object?>;
        requests.add(decoded);
        step++;
        if (step == 1) {
          return sseResponse([sseToolCall('call-1', 'run_command', longCommandArgs())]);
        }
        if (step == 2) {
          return sseResponse([sseText('Launched in background.')]);
        }
        if (!wakeupSeen.isCompleted) wakeupSeen.complete();
        return sseResponse([sseText('Background job finished.')]);
      }),
    );
    addTearDown(() {
      scope.dispose();
      theme.dispose();
      language.dispose();
      shell.dispose();
      split.dispose();
    });

    final assistant = scope.provider;
    await assistant.saveService(
      name: 'Test',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['test'],
      apiKey: 'key',
    );
    assistant.setPermissions(
      AiPermissions(
        mode: AiApprovalMode.custom,
        execution: true,
        commandNoApproval: true,
      ),
    );

    await assistant.sendMessage('Start the job');
    expect(assistant.busy, isFalse);
    final running = assistant.runningProcesses;
    expect(running, hasLength(1));
    final processId = running.single.id;

    // Trigger natural exit via timeout/stop? Wait: use a short self-exiting command
    // in a second scenario — here verify manual stop while idle does NOT wake AI.
    await assistant.stopProcess(processId);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(wakeupSeen.isCompleted, isFalse);
    expect(requests, hasLength(2));
  });

  test('auto-wakes idle AI on natural exit when wait_for_exit is omitted', () async {
    final theme = ThemeProvider();
    final language = LanguageProvider();
    final shell = AppShellProvider();
    final split = SplitViewProvider();
    final requests = <Map<String, Object?>>[];
    final wakeupSeen = Completer<void>();
    var step = 0;

    final scope = await createAssistantTestScope(
      theme: theme,
      language: language,
      shell: shell,
      splitView: split,
      client: MockClient.streaming((request, body) async {
        final decoded = jsonDecode(await body.bytesToString()) as Map<String, Object?>;
        requests.add(decoded);
        step++;
        if (step == 1) {
          return sseResponse([
            sseToolCall('call-1', 'run_command', {
              'executable': Platform.isWindows ? 'powershell.exe' : '/bin/sh',
              'arguments': Platform.isWindows
                  ? ['-NoProfile', '-Command', 'Start-Sleep -Milliseconds 400; Write-Output "done-marker"']
                  : ['-c', 'sleep 0.4; printf "done-marker"'],
              'working_directory': root.path,
              'reason': 'Short background task',
              'yield_ms': 0,
            }),
          ]);
        }
        if (step == 2) {
          return sseResponse([sseText('Launched.')]);
        }
        if (!wakeupSeen.isCompleted) wakeupSeen.complete();
        return sseResponse([sseText('Reported completion.')]);
      }),
    );
    addTearDown(() {
      scope.dispose();
      theme.dispose();
      language.dispose();
      shell.dispose();
      split.dispose();
    });

    final assistant = scope.provider;
    await assistant.saveService(
      name: 'Test',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['test'],
      apiKey: 'key',
    );
    assistant.setPermissions(
      AiPermissions(
        mode: AiApprovalMode.custom,
        execution: true,
        commandNoApproval: true,
      ),
    );

    await assistant.sendMessage('Run short task');
    expect(assistant.busy, isFalse);

    await wakeupSeen.future.timeout(const Duration(seconds: 5));
    expect(requests.length, greaterThanOrEqualTo(3));
    final wakeupMessages = (requests[2]['messages'] as List).cast<Map>();
    expect(
      wakeupMessages.any(
        (m) =>
            m['role'] == 'system' &&
            (m['content'] as String).contains('Background process exit notification:'),
      ),
      isTrue,
    );
  });

  test('auto-wakes idle AI even when wait_for_exit is explicitly false', () async {
    final theme = ThemeProvider();
    final language = LanguageProvider();
    final shell = AppShellProvider();
    final split = SplitViewProvider();
    final requests = <Map<String, Object?>>[];
    final wakeupSeen = Completer<void>();
    var step = 0;

    final scope = await createAssistantTestScope(
      theme: theme,
      language: language,
      shell: shell,
      splitView: split,
      client: MockClient.streaming((request, body) async {
        final decoded = jsonDecode(await body.bytesToString()) as Map<String, Object?>;
        requests.add(decoded);
        step++;
        if (step == 1) {
          return sseResponse([
            sseToolCall('call-1', 'run_command', {
              'executable': Platform.isWindows ? 'powershell.exe' : '/bin/sh',
              'arguments': Platform.isWindows
                  ? ['-NoProfile', '-Command', 'Start-Sleep -Milliseconds 300; Write-Output "done"']
                  : ['-c', 'sleep 0.3; printf "done"'],
              'working_directory': root.path,
              'reason': 'Async task returning immediately',
              'yield_ms': 0,
              'wait_for_exit': false,
            }),
          ]);
        }
        if (step == 2) {
          return sseResponse([sseText('Started without blocking.')]);
        }
        if (!wakeupSeen.isCompleted) wakeupSeen.complete();
        return sseResponse([sseText('Background task completed.')]);
      }),
    );
    addTearDown(() {
      scope.dispose();
      theme.dispose();
      language.dispose();
      shell.dispose();
      split.dispose();
    });

    final assistant = scope.provider;
    await assistant.saveService(
      name: 'Test',
      protocol: AiApiProtocol.openAiChatCompletions,
      baseUrl: 'https://example.test/v1',
      models: ['test'],
      apiKey: 'key',
    );
    assistant.setPermissions(
      AiPermissions(
        mode: AiApprovalMode.custom,
        execution: true,
        commandNoApproval: true,
      ),
    );

    await assistant.sendMessage('Start async task');
    expect(assistant.busy, isFalse);
    await wakeupSeen.future.timeout(const Duration(seconds: 5));
    expect(requests.length, greaterThanOrEqualTo(3));
    final wakeupMessages = (requests[2]['messages'] as List).cast<Map>();
    expect(
      wakeupMessages.any(
        (m) =>
            m['role'] == 'system' &&
            (m['content'] as String).contains('Background process exit notification:'),
      ),
      isTrue,
    );
  });
}
