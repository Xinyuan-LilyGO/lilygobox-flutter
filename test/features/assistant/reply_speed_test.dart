import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/features/assistant/data/chat_completion_client.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';

import 'assistant_test_scope.dart';

List<int> _sse(Object event) => utf8.encode('data: ${jsonEncode(event)}\n\n');

Map<String, Object?> _chatDelta(Map<String, Object?> delta) => {
  'choices': [
    {'delta': delta},
  ],
};

void main() {
  for (final protocol in AiApiProtocol.values) {
    test('$protocol uses arrival times of output chunks only', () async {
      final started = Completer<void>();
      final stream = StreamController<List<int>>(onListen: started.complete);
      final client = ChatCompletionClient(
        client: MockClient.streaming((request, body) async {
          await body.drain<void>();
          return http.StreamedResponse(stream.stream, 200);
        }),
      );
      addTearDown(client.close);
      final cacheReported = Completer<AiTokenUsage>();
      final future = client.complete(
        configuration: AiServiceConfiguration(
          protocol: protocol,
          baseUrl: 'https://example.test/v1',
          model: 'test',
        ),
        apiKey: 'key',
        tools: const [],
        messages: const [],
        onCacheUsage: cacheReported.complete,
      );
      await started.future;
      Map<String, Object?> delta(String text, {bool thought = false}) =>
          switch (protocol) {
            AiApiProtocol.openAiResponses => {
              'type': thought
                  ? 'response.reasoning_text.delta'
                  : 'response.output_text.delta',
              'delta': text,
            },
            AiApiProtocol.openAiChatCompletions => _chatDelta({
              (thought ? 'reasoning_content' : 'content'): text,
            }),
            AiApiProtocol.googleGemini => {
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {'text': text, if (thought) 'thought': true},
                    ],
                  },
                },
              ],
            },
          };
      final wall = Stopwatch()..start();
      await Future<void>.delayed(const Duration(milliseconds: 45));
      stream.add(_sse(delta('R', thought: true)));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      stream.add(_sse(delta('A')));
      await Future<void>.delayed(const Duration(milliseconds: 45));
      stream.add(
        _sse(switch (protocol) {
          AiApiProtocol.openAiResponses => {
            'type': 'response.completed',
            'response': {
              'output': [],
              'usage': {
                'output_tokens': 15,
                'input_tokens': 50,
                'input_tokens_details': {'cached_tokens': 10},
              },
            },
          },
          AiApiProtocol.openAiChatCompletions => {
            'choices': [],
            'usage': {
              'completion_tokens': 15,
              'prompt_tokens': 50,
              'prompt_tokens_details': {'cached_tokens': 10},
            },
          },
          AiApiProtocol.googleGemini => {
            'candidates': [
              {'finishReason': 'STOP'},
            ],
            'usageMetadata': {
              'candidatesTokenCount': 15,
              'promptTokenCount': 50,
              'cachedContentTokenCount': 10,
            },
          },
        }),
      );
      expect(
        (await cacheReported.future.timeout(const Duration(seconds: 5)))
            .cacheHitRatio,
        .2,
      );
      if (protocol == AiApiProtocol.openAiChatCompletions) {
        stream.add(utf8.encode('data: [DONE]\n\n'));
      }
      await stream.close();
      final result = await future;
      expect(result.usage?.outputTokens, 15);
      expect(result.streamedOutputChunks, 2);
      expect(
        result.streamedOutputDuration.inMilliseconds,
        greaterThanOrEqualTo(10),
      );
      expect(
        wall.elapsed - result.streamedOutputDuration,
        greaterThanOrEqualTo(const Duration(milliseconds: 70)),
      );
    });
  }

  test('publishes live estimate separately, then final speed for the matching model and service', () async {
    final theme = ThemeProvider();
    final language = LanguageProvider();
    final shell = AppShellProvider();
    final split = SplitViewProvider();
    var requestCount = 0;
    final lastStarted = Completer<void>();
    final startReply = Completer<void>();
    final endReply = Completer<void>();
    final sampledTime = Stopwatch();
    Stream<List<int>> respond(int index) async* {
      if (index == 1) {
        yield _sse(
          _chatDelta({
            'tool_calls': [
              {
                'index': 0,
                'id': 'one',
                'function': {'name': 'search_chat_history', 'arguments': '{'},
              },
            ],
          }),
        );
        await Future<void>.delayed(const Duration(milliseconds: 15));
        yield _sse(
          _chatDelta({
            'tool_calls': [
              {
                'index': 0,
                'function': {'arguments': '"query":"fixture"}'},
              },
            ],
          }),
        );
      } else if (index == 2) {
        lastStarted.complete();
        await startReply.future;
        sampledTime.start();
        yield _sse(_chatDelta({'content': 'A'}));
        await Future<void>.delayed(const Duration(milliseconds: 550));
        yield _sse(_chatDelta({'content': 'B'}));
        await Future<void>.delayed(const Duration(milliseconds: 550));
        sampledTime.stop();
        yield _sse(_chatDelta({'content': 'C'}));
        await endReply.future;
      } else if (index == 4) {
        for (final part in ['Short', ' buffered', ' burst']) {
          yield _sse(_chatDelta({'content': part}));
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      } else if (index == 5) {
        yield _sse(_chatDelta({'content': 'First chunk'}));
        await Future<void>.delayed(const Duration(milliseconds: 1050));
        yield _sse(_chatDelta({'content': 'Second chunk'}));
      } else {
        yield [
          ..._sse(_chatDelta({'content': 'Batch'})),
          ..._sse(_chatDelta({'content': 'ed'})),
        ];
      }
      yield _sse({
        'choices': [],
        'usage': {
          'completion_tokens': index == 1 ? 200 : 5,
          if (index == 1) 'prompt_tokens': 100,
          if (index == 1) 'prompt_tokens_details': {'cached_tokens': 25},
        },
      });
      yield utf8.encode('data: [DONE]\n\n');
    }

    final scope = await createAssistantTestScope(
      theme: theme,
      language: language,
      shell: shell,
      splitView: split,
      client: MockClient.streaming((request, body) async {
        await body.drain<void>();
        return http.StreamedResponse(respond(++requestCount), 200);
      }),
    );
    addTearDown(() {
      scope.dispose();
      theme.dispose();
      language.dispose();
      shell.dispose();
      split.dispose();
    });
    final provider = scope.provider;
    await provider.initialized;
    for (final name in ['First', 'Second']) {
      await provider.saveService(
        name: name,
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['test', 'other'],
        apiKey: 'key',
      );
    }
    final first = provider.services.first.id;
    final second = provider.services.last.id;
    await provider.selectModel(first, 'test');
    final observed = <double?>[null];
    provider.addListener(() {
      final value = provider.latestReplySpeed;
      if (value != observed.last) {
        expect(provider.busy, isFalse);
        observed.add(value);
      }
    });
    final liveSeen = Completer<double>();
    final liveChanges = <double?>[];
    provider.liveReplySpeed.addListener(() {
      final value = provider.liveReplySpeed.value;
      liveChanges.add(value);
      if (value != null && !liveSeen.isCompleted) liveSeen.complete(value);
    });
    final pending = provider.sendMessage('Test');
    await lastStarted.future.timeout(const Duration(seconds: 6));
    expect(provider.latestReplySpeed, isNull);
    expect(provider.latestCacheUsage?.cacheHitRatio, .25);
    expect(provider.liveReplySpeed.value, isNull);
    startReply.complete();
    try {
      expect(
        await liveSeen.future.timeout(const Duration(seconds: 6)),
        greaterThan(0),
      );
      expect(provider.busy, isTrue);
      expect(provider.latestReplySpeed, isNull);
      await Future<void>.delayed(const Duration(milliseconds: 650));
      expect(liveChanges, hasLength(1), reason: 'no refresh during a stall');
    } finally {
      endReply.complete();
    }
    await pending;
    expect(liveChanges, [isNotNull, null]);
    expect(provider.latestCacheUsage?.cacheHitRatio, isNull);
    final rate = provider.latestReplySpeed;
    final expectedRate =
        5 * Duration.microsecondsPerSecond / sampledTime.elapsedMicroseconds;
    expect(rate, closeTo(expectedRate, expectedRate * .35));
    expect(observed, [null, rate]);
    await provider.selectModel(first, 'other');
    expect(provider.latestReplySpeed, isNull);
    await provider.selectModel(second, 'test');
    expect(provider.latestReplySpeed, isNull);
    await provider.selectModel(first, 'test');
    expect(provider.latestReplySpeed, rate);
    await provider.sendMessage('One buffered chunk');
    expect(provider.latestReplySpeed, isNull);
    await provider.sendMessage('Short buffered burst');
    expect(provider.latestReplySpeed, isNull);
    await provider.sendMessage('Only two chunks');
    expect(provider.latestReplySpeed, isNull);
  });
}
