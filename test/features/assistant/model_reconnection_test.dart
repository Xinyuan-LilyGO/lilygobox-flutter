import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:http/testing.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/features/assistant/data/chat_completion_client.dart';
import 'package:lilygobox/features/assistant/data/conversation_codec.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';

import 'assistant_test_scope.dart';

void main() {
  final connectionError = isA<AiConfigurationException>().having(
    (error) => error.problem,
    'problem',
    AiProblem.connection,
  );

  for (final recover in [true, false]) {
    test('header connection retry is bounded (recover=$recover)', () async {
      var requests = 0;
      final retries = <int>[];
      final client = ChatCompletionClient(
        retryDelay: Duration.zero,
        client: MockClient((_) async {
          if (++requests <= 2 || !recover) {
            throw http.ClientException('private transport details');
          }
          return http.Response(
            '{"choices":[{"message":{"content":"OK"}}]}',
            200,
          );
        }),
      );
      addTearDown(client.close);
      final result = client.complete(
        configuration: const AiServiceConfiguration(),
        apiKey: 'test',
        messages: const [],
        tools: const [],
        onRetry: (retry) {
          retries.add(retry.attempt);
          expect(retry.error, connectionError);
          expect(retry.total, 9);
        },
      );
      if (recover) {
        expect((await result).text, 'OK');
        expect(requests, 3);
        expect(retries, [1, 2]);
      } else {
        await expectLater(result, throwsA(connectionError));
        expect(requests, 10);
        expect(retries, [for (var i = 1; i <= 9; i++) i]);
      }
    });
  }

  test('stop cancels connection backoff before another request', () async {
    var requests = 0;
    final abort = Completer<void>();
    final client = ChatCompletionClient(
      client: MockClient((_) async {
        requests++;
        throw http.ClientException('offline');
      }),
    );
    addTearDown(client.close);
    await expectLater(
      client.complete(
        configuration: const AiServiceConfiguration(),
        apiKey: 'test',
        messages: const [],
        tools: const [],
        abortTrigger: abort.future,
        onRetry: (_) => abort.complete(),
      ),
      throwsA(isA<http.RequestAbortedException>()),
    );
    expect(requests, 1);
  });

  testWidgets('catalog headers and page body each get sixty seconds', (
    tester,
  ) async {
    final transport = _CatalogTimeoutClient();
    final client = ChatCompletionClient(client: transport);
    addTearDown(client.close);
    final retries = <AiRequestRetry>[];
    AiModelCatalog? catalog;
    final result = client.discoverModelCatalog(
      baseUrl: 'https://example.test/v1',
      apiKey: 'test',
      onRetry: retries.add,
    );
    unawaited(result.then<void>((value) => catalog = value));
    await tester.pump();
    await tester.pump(const Duration(seconds: 59));
    expect(retries, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(transport.firstAborted, isTrue);
    expect(retries.single.error, isA<TimeoutException>());
    await tester.pump(retries.single.delay!);
    await tester.pump(const Duration(seconds: 50));
    expect(transport.body.hasListener, isTrue);
    await tester.pump(const Duration(seconds: 59));
    transport.body.add(utf8.encode('{'));
    await tester.pump();
    expect(retries, hasLength(1));
    await tester.pump(const Duration(seconds: 1));
    expect(transport.body.hasListener, isFalse);
    expect(retries, hasLength(2));
    await tester.pump(retries.last.delay!);
    await tester.pump();
    expect(catalog?.models, ['model-a']);
    unawaited(transport.body.close());
  });

  testWidgets('header deadline aborts the old request before retry', (
    tester,
  ) async {
    final transport = _HeaderTimeoutClient();
    final client = ChatCompletionClient(client: transport);
    addTearDown(client.close);
    final result = client.complete(
      configuration: const AiServiceConfiguration(),
      apiKey: 'test',
      messages: const [],
      tools: const [],
    );
    await tester.pump();
    expect(transport.requests, 1);
    await tester.pump(const Duration(seconds: 59));
    expect(transport.firstAborted, isFalse);
    expect(transport.requests, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(transport.firstAborted, isTrue);
    expect(transport.requests, 1);
    await tester.pump(const Duration(seconds: 1));
    expect((await result).text, 'OK');
    expect(transport.requests, 2);
  });

  test(
    'a peer closing a real TLS handshake triggers connection retries',
    () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      var connections = 0;
      server.listen((socket) {
        connections++;
        socket.listen((_) => socket.destroy());
      });
      final client = ChatCompletionClient(
        retryDelay: Duration.zero,
        client: IOClient(_LoopbackHttpOverrides().createHttpClient(null)),
      );
      addTearDown(client.close);
      final retries = <int>[];
      await expectLater(
        client.complete(
          configuration: AiServiceConfiguration(
            baseUrl: 'https://127.0.0.1:${server.port}/v1',
          ),
          apiKey: 'test',
          messages: const [],
          tools: const [],
          onRetry: (retry) => retries.add(retry.attempt),
        ),
        throwsA(connectionError),
      ).timeout(const Duration(seconds: 5));
      expect(connections, 10);
      expect(retries, [for (var i = 1; i <= 9; i++) i]);
    },
  );

  test(
    'a socket error after response headers retries before any output',
    () async {
      var requests = 0;
      final retries = <AiRequestRetry>[];
      final client = ChatCompletionClient(
        retryDelay: Duration.zero,
        client: MockClient.streaming((_, body) async {
          await body.drain<void>();
          return http.StreamedResponse(
            ++requests == 1
                ? Stream.error(const SocketException('Connection reset'))
                : Stream.value(utf8.encode('data: [DONE]\n\n')),
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        }),
      );
      addTearDown(client.close);
      await client.complete(
        configuration: const AiServiceConfiguration(),
        apiKey: 'test',
        messages: const [],
        tools: const [],
        onRetry: retries.add,
      );
      expect(requests, 2);
      expect(retries.single.total, ChatCompletionClient.maxRetries);
      expect(
        retries.single.error,
        isA<AiConfigurationException>().having(
          (e) => e.problem,
          'problem',
          AiProblem.streamInterrupted,
        ),
      );
    },
  );

  for (final protocol in [
    AiApiProtocol.openAiChatCompletions,
    AiApiProtocol.googleGemini,
  ]) {
    for (final partial in [false, true]) {
      test('real SSE EOF ($protocol, partial=$partial)', () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        final gemini = protocol == AiApiProtocol.googleGemini;
        final fragment = gemini
            ? '{"candidates":[{"content":{"parts":[{"text":"Partial"}]}}]}'
            : '{"choices":[{"delta":{"content":"Partial"}}]}';
        var requests = 0;
        server.listen((request) async {
          await request.drain<void>();
          request.response.headers.contentType = ContentType(
            'text',
            'event-stream',
          );
          if (++requests == 1) {
            request.response.write(
              partial ? 'data: $fragment\n\n' : ': keepalive\n\n',
            );
          } else {
            request.response.write(
              gemini
                  ? 'data: {"candidates":[{"finishReason":"STOP","content":{"parts":[{"text":"OK"}]}}]}\n\n'
                  : 'data: {"choices":[{"finish_reason":"stop","delta":{"content":"OK"}}]}\n\n',
            );
          }
          await request.response.close();
        });
        final client = ChatCompletionClient(
          retryDelay: Duration.zero,
          client: IOClient(_LoopbackHttpOverrides().createHttpClient(null)),
        );
        addTearDown(client.close);
        final deltas = <String>[];
        final result = client
            .complete(
              configuration: AiServiceConfiguration(
                protocol: protocol,
                baseUrl: 'http://127.0.0.1:${server.port}/v1',
              ),
              apiKey: 'test',
              messages: const [],
              tools: const [],
              onTextDelta: deltas.add,
            )
            .timeout(const Duration(seconds: 5));
        if (partial) {
          await expectLater(
            result,
            throwsA(
              isA<AiConfigurationException>().having(
                (e) => e.problem,
                'problem',
                AiProblem.streamInterrupted,
              ),
            ),
          );
          expect(deltas, ['Partial']);
          expect(requests, 1);
        } else {
          expect((await result).text, 'OK');
          expect(requests, 2);
        }
      });
    }
  }

  for (final error in [
    const HandshakeException('CERTIFICATE_VERIFY_FAILED'),
    const CertificateException('certificate not trusted'),
  ]) {
    test(
      'TLS certificate failures are not retried (${error.runtimeType})',
      () async {
        var requests = 0;
        final client = ChatCompletionClient(
          retryDelay: Duration.zero,
          client: MockClient((_) async {
            requests++;
            throw error;
          }),
        );
        addTearDown(client.close);
        await expectLater(
          client.complete(
            configuration: const AiServiceConfiguration(),
            apiKey: 'test',
            messages: const [],
            tools: const [],
          ),
          throwsA(
            isA<AiConfigurationException>().having(
              (e) => e.problem,
              'problem',
              AiProblem.tls,
            ),
          ),
        );
        expect(requests, 1);
      },
    );
  }

  test('header timeouts retain the standard retry limit', () async {
    var requests = 0;
    final client = ChatCompletionClient(
      retryDelay: Duration.zero,
      client: MockClient((_) async {
        requests++;
        throw TimeoutException('No response');
      }),
    );
    addTearDown(client.close);
    await expectLater(
      client.complete(
        configuration: const AiServiceConfiguration(),
        apiKey: 'test',
        messages: const [],
        tools: const [],
      ),
      throwsA(isA<TimeoutException>()),
    );
    expect(requests, 10);
  });

  test('an explicit quota error does not retry', () async {
    var requests = 0;
    final client = ChatCompletionClient(
      retryDelay: Duration.zero,
      client: MockClient((_) async {
        requests++;
        return http.Response('{"error":{"code":"insufficient_quota"}}', 429);
      }),
    );
    addTearDown(client.close);
    await expectLater(
      client.complete(
        configuration: const AiServiceConfiguration(),
        apiKey: 'test',
        messages: const [],
        tools: const [],
      ),
      throwsA(
        isA<AiRequestException>().having((e) => e.statusCode, 'status', 429),
      ),
    );
    expect(requests, 1);
  });

  test(
    'reconnect preserves the current turn and completed tool result',
    () async {
      final theme = ThemeProvider();
      final language = LanguageProvider();
      final shell = AppShellProvider();
      final splitView = SplitViewProvider();
      addTearDown(() {
        theme.dispose();
        language.dispose();
        shell.dispose();
        splitView.dispose();
      });
      final requests = <Map<String, dynamic>>[];
      final scope = await createAssistantTestScope(
        theme: theme,
        language: language,
        shell: shell,
        splitView: splitView,
        completionClient: ChatCompletionClient(
          retryDelay: Duration.zero,
          client: MockClient((request) async {
            requests.add(jsonDecode(request.body) as Map<String, dynamic>);
            if (requests.length == 2) throw http.ClientException('offline');
            return http.Response(
              requests.length == 1
                  ? '{"choices":[{"message":{"tool_calls":[{"id":"call-1","type":"function","function":{"name":"get_device_state","arguments":"{}"}}]}}]}'
                  : '{"choices":[{"message":{"content":"OK"}}]}',
              200,
            );
          }),
        ),
      );
      addTearDown(scope.dispose);
      final assistant = scope.provider;
      await assistant.initialized;
      await assistant.saveService(
        name: 'Test',
        protocol: AiApiProtocol.openAiChatCompletions,
        baseUrl: 'https://example.test/v1',
        models: ['test-model'],
        apiKey: 'test',
      );
      assistant.autoSaveMemory = false;
      assistant.workspaceToolDefinitions = [
        {
          'type': 'function',
          'function': {'name': 'get_device_state'},
        },
      ];
      var toolRuns = 0;
      assistant.workspaceToolHandler = (_, _) async => {'run': ++toolRuns};

      final activeRetries = <int>[];
      assistant.addListener(() {
        final message = assistant.messages.lastOrNull;
        final retry = message?.processEvents.lastOrNull?.retry;
        if (message?.status == AiResponseStatus.retrying && retry != null) {
          activeRetries.add(retry.attempt);
        }
      });
      await assistant
          .sendMessage('Read the device state')
          .timeout(const Duration(seconds: 5));

      expect(activeRetries, contains(1));
      expect(toolRuns, 1);
      expect(requests, hasLength(3));
      expect(requests[2], requests[1]);
      expect(
        requests[1]['messages'],
        contains(isA<Map>().having((m) => m['role'], 'role', 'tool')),
      );
      expect(assistant.messages.where((m) => m.role == 'user'), hasLength(1));
      final reply = assistant.messages.last;
      expect(reply.status, AiResponseStatus.completed);
      expect(reply.content, 'OK');
      expect(reply.requestError, isNull);
      expect(reply.retries.single.attempt, 1);
      final restored = ConversationCodec.read(ConversationCodec.message(reply));
      expect(restored.retries.single.error, connectionError);
    },
  );
}

class _HeaderTimeoutClient extends http.BaseClient {
  var requests = 0;
  var firstAborted = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (++requests == 1) {
      await (request as http.AbortableRequest).abortTrigger!;
      firstAborted = true;
      throw http.RequestAbortedException(request.url);
    }
    expectSync(firstAborted, isTrue);
    final body = utf8.encode('{"choices":[{"message":{"content":"OK"}}]}');
    return http.StreamedResponse(Stream.value(body), 200);
  }
}

class _LoopbackHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)..findProxy = (_) => 'DIRECT';
}

class _CatalogTimeoutClient extends _HeaderTimeoutClient {
  final body = StreamController<List<int>>();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (requests == 0) return super.send(request);
    if (++requests == 2) {
      await Future<void>.delayed(const Duration(seconds: 50));
      return http.StreamedResponse(body.stream, 200);
    }
    return http.StreamedResponse(
      Stream.value(utf8.encode('{"data":[{"id":"model-a"}]}')),
      200,
    );
  }
}
