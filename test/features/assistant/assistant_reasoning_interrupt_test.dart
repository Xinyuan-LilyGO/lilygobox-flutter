import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/features/assistant/data/chat_completion_client.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/domain/reasoning.dart';
import 'package:lilygobox/features/assistant/state/provider.dart';

import 'assistant_test_scope.dart';

const _call = AiToolCall(
  id: 'id',
  name: 'set_theme',
  arguments: {'theme': 'dark'},
);

// Exercise the provider independently of the wire decoder. In particular,
// callers must not execute a parsed call merely because its arguments are valid.
class _Client extends ChatCompletionClient {
  _Client({this.reason, this.summaryError, this.throwFiltered = false});
  final String? reason;
  final String? summaryError;
  final bool throwFiltered;
  final releaseFilter = Completer<void>();
  final thinking = Completer<void>();
  var turns = 0;
  var summaries = 0;
  final summaryLimits = <int>[];
  var aborted = false;

  @override
  Future<AiCompletion> complete({
    required AiServiceConfiguration configuration,
    required String apiKey,
    required List<Map<String, Object?>> messages,
    required List<Map<String, Object?>> tools,
    Future<void>? abortTrigger,
    void Function(String)? onTextDelta,
    void Function(AiTokenUsage)? onCacheUsage,
    void Function(String)? onReasoningDelta,
    void Function(AiResponseStatus)? onStatus,
    void Function(AiRequestRetry)? onRetry,
    void Function(Duration?, int)? onHeaderWait,
    int? maxTokens,
  }) async {
    if (maxTokens != null) {
      summaries++;
      summaryLimits.add(maxTokens);
      if (summaryError != null) {
        throw AiIncompleteResponseException(finishReason: summaryError);
      }
      return const AiCompletion(text: 'Summary.', toolCalls: []);
    }
    if (++turns == 1) {
      onStatus?.call(AiResponseStatus.thinking);
      onReasoningDelta?.call('Work in progress');
      thinking.complete();
      if (reason == 'stop') {
        return const AiCompletion(
          text: '',
          reasoning: 'Work in progress',
          finishReason: 'stop',
          toolCalls: [],
        );
      }
      if (reason == 'content_filter' || reason == 'SAFETY') {
        onTextDelta?.call('Filtered preview');
        if (throwFiltered) {
          await releaseFilter.future;
          if (reason == 'SAFETY') {
            throw const AiRequestException('blocked', code: 'SAFETY');
          }
          throw AiIncompleteResponseException(finishReason: reason);
        }
      }
      if (reason == null) {
        await abortTrigger!;
        aborted = true;
        // Simulate a last callback and a complete tool call racing cancellation.
        onReasoningDelta?.call('Late reasoning');
      }
      return AiCompletion(text: '', finishReason: reason, toolCalls: [_call]);
    }
    onTextDelta?.call('Recovered');
    return const AiCompletion(
      text: 'Recovered',
      finishReason: 'stop',
      toolCalls: [],
    );
  }
}

Future<AiAssistantProvider> _provider(_Client client) async {
  final theme = ThemeProvider();
  final language = LanguageProvider();
  final shell = AppShellProvider();
  final splitView = SplitViewProvider();
  final scope = await createAssistantTestScope(
    theme: theme,
    language: language,
    shell: shell,
    splitView: splitView,
    completionClient: client,
  );
  addTearDown(() {
    scope.dispose();
    theme.dispose();
    language.dispose();
    shell.dispose();
    splitView.dispose();
  });
  final provider = scope.provider;
  await provider.initialized;
  await provider.saveService(
    protocol: AiApiProtocol.openAiChatCompletions,
    name: 'Local fixture',
    baseUrl: 'https://example.test/v1',
    models: ['test-model'],
    apiKey: 'test',
  );
  provider.restoreWorkspaceConversation({
    'messages': <Object?>[],
    'history': [
      for (var i = 0; i < 16; i++)
        {
          'role': i.isEven ? 'user' : 'assistant',
          'content': 'Previous turn $i',
        },
    ],
  });
  provider.autoSaveMemory = false;
  return provider;
}

void main() {
  test(
    'a terminal reasoning-only response frees the turn and reports no answer',
    () async {
      final client = _Client(reason: 'stop');
      final provider = await _provider(client);
      await provider.sendMessage('First').timeout(const Duration(seconds: 3));
      final reply = provider.messages.last;
      expect(provider.busy, isFalse);
      expect(provider.isThinking(reply.id), isFalse);
      expect(reply.status, AiResponseStatus.failed);
      expect(
        reply.requestError,
        isA<AiConfigurationException>().having(
          (error) => error.problem,
          'problem',
          AiProblem.invalidResponse,
        ),
      );
      expect(client.turns, 1);
      await provider.sendMessage('Try again');
      expect(provider.messages.last.content, 'Recovered');
      expect(provider.messages.last.status, AiResponseStatus.completed);
    },
  );

  test(
    'manual compaction interrupts reasoning without waiting for text or EOF',
    () async {
      final client = _Client();
      final provider = await _provider(client);
      final turn = provider.sendMessage('Continue');
      await client.thinking.future;
      final id = provider.messages.last.id;
      expect(provider.messages.last.content, isEmpty);
      expect(provider.isThinking(id), isTrue);
      expect(
        await provider.compactContext().timeout(const Duration(seconds: 3)),
        AiContextCompactionOutcome.compacted,
      );
      await turn;
      expect(client.aborted, isTrue);
      expect(client.summaries, greaterThan(0));
      expect(client.turns, 2);
      expect(provider.messages.last.id, id);
      expect(provider.messages.last.status, AiResponseStatus.completed);
      expect(provider.messages.last.content, 'Recovered');
      expect(
        provider.messages.last.processingSteps.where(
          (step) => step.name == 'set_theme',
        ),
        isEmpty,
      );
      expect(
        provider.messages.last.processEvents.map((e) => e.text).join(),
        isNot(contains('Late reasoning')),
      );
      expect(provider.isThinking(id), isFalse);
      expect(provider.busy, isFalse);
    },
  );

  test(
    'only a truncated DeepSeek summary retries once with a larger limit',
    () async {
      final client = _Client(summaryError: 'length');
      final provider = await _provider(client);
      final service = await provider.saveService(
        name: 'Summary fixture',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://summary.example.test/v1',
        models: ['deepseek-flash'],
        apiKey: 'test',
      );
      provider.selectCompactionModel((
        serviceId: service,
        model: 'deepseek-flash',
        reasoningEffort: AiReasoningEffort.low,
        processingSpeed: null,
      ));
      provider.compactionFollowsChat = false;
      final turn = provider.sendMessage('Continue');
      await client.thinking.future;
      await expectLater(
        provider.compactContext().timeout(const Duration(seconds: 3)),
        throwsA(
          isA<AiCompactionException>().having(
            (e) => e.issue,
            'issue',
            AiCompactionIssue.outputLimit,
          ),
        ),
      );
      await turn;
      expect(client.summaryLimits, [
        client.summaryLimits.first,
        2 * client.summaryLimits.first,
      ]);
      expect(provider.messages.last.status, AiResponseStatus.failed);
      expect(client.turns, 1);
    },
  );

  for (final reason in ['content_filter', 'SAFETY']) {
    test(
      '$reason removes already rendered text and reasoning from saved conversation',
      () async {
        final client = _Client(reason: reason, throwFiltered: true);
        final provider = await _provider(client);
        final rendered = Completer<void>();
        provider.addListener(() {
          if (!rendered.isCompleted &&
              provider.messages.lastOrNull?.content == 'Filtered preview') {
            rendered.complete();
          }
        });
        final turn = provider.sendMessage('Start');
        await rendered.future.timeout(const Duration(seconds: 3));
        client.releaseFilter.complete();
        await turn;
        final reply = provider.messages.last;
        expect(reply.content, isEmpty);
        expect(reply.status, AiResponseStatus.failed);
        final snapshot = provider.snapshotWorkspaceConversation().toString();
        expect(snapshot, isNot(contains('Filtered preview')));
        expect(snapshot, isNot(contains('Work in progress')));
        expect(snapshot, contains('Previous turn 0'));
      },
    );
  }

  for (final reason in [
    'length',
    'aborted',
    'insufficient_system_resource',
    'max_output_tokens',
    'content_filter',
    'SAFETY',
  ]) {
    test(
      '$reason terminates before tool execution and allows the next turn',
      () async {
        final client = _Client(reason: reason);
        final provider = await _provider(client);
        await provider.sendMessage('Start').timeout(const Duration(seconds: 3));
        final reply = provider.messages.last;
        expect(reply.status, AiResponseStatus.failed);
        expect(
          reply.requestError,
          isA<AiIncompleteResponseException>().having(
            (e) => e.finishReason,
            'reason',
            reason,
          ),
        );
        expect(provider.isThinking(reply.id), isFalse);
        expect(reply.processingSteps, isEmpty);
        expect(client.turns, 1);
        await provider.sendMessage('Again');
        expect(provider.messages.last.status, AiResponseStatus.completed);
        expect(provider.messages.last.content, 'Recovered');
      },
    );
  }

  for (final (reason, issue) in [
    ('content_filter', 'filtered'),
    ('SAFETY', 'filtered'),
    ('max_output_tokens', 'outputLimit'),
    ('MAX_TOKENS', 'outputLimit'),
  ]) {
    test('thrown $reason is recorded as $issue by compaction', () async {
      final client = _Client(summaryError: reason);
      final provider = await _provider(client);
      final turn = provider.sendMessage('Continue');
      await client.thinking.future;
      await expectLater(
        provider.compactContext().timeout(const Duration(seconds: 3)),
        throwsA(isA<AiCompactionException>()),
      );
      await turn;
      expect(provider.messages.last.status, AiResponseStatus.failed);
      final event = provider.messages.last.processEvents.lastWhere(
        (e) => e.action?.name == 'compact_context',
      );
      expect(event.action!.arguments['compactionIssue'], issue);
      expect(client.summaries, 1);
      expect(client.turns, 1);
    });
  }
}
