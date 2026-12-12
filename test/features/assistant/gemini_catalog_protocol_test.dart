import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lilygobox/features/assistant/data/chat_completion_client.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';

const _google = 'https://generativelanguage.googleapis.com';
const _deadline = Duration(seconds: 3);

Future<AiModelCatalog> _list(
  ChatCompletionClient client, {
  String base = '$_google/v1beta',
  String key = 'mock-key',
  Future<void>? abort,
}) => client.discoverModelCatalog(
  baseUrl: base,
  apiKey: key,
  protocol: AiApiProtocol.googleGemini,
  abortTrigger: abort,
);

Map<String, Object?> _model(
  String id, {
  List<String> methods = const ['generateContent'],
  List<String>? inputs,
}) => {
  'name': 'models/$id',
  'supportedGenerationMethods': methods,
  'inputModalities': ?inputs,
};

http.Response _page(List<Map<String, Object?>> models, {String? next}) =>
    http.Response(
      jsonEncode({'models': models, 'nextPageToken': ?next}),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

// A response whose JSON document is still in flight. The mock ignores the
// request abort signal, so abandoning the Future alone cannot pass this check.
class _OpenPage {
  _OpenPage() {
    body = StreamController<List<int>>.broadcast(
      onListen: listening.complete,
      onCancel: cancelled.complete,
    );
    addTearDown(body.close);
  }

  late final StreamController<List<int>> body;
  final listening = Completer<void>();
  final cancelled = Completer<void>();

  http.StreamedResponse response() => http.StreamedResponse(body.stream, 200);

  Future<void> startBody() async {
    await listening.future.timeout(_deadline);
    body.add(utf8.encode('{"models":['));
    await Future<void>.delayed(Duration.zero);
    expect(body.hasListener, isTrue);
  }

  Future<void> expectCancelled() async {
    await cancelled.future.timeout(_deadline);
    expect(body.isClosed, isFalse);
    expect(body.hasListener, isFalse);
  }
}

void main() {
  for (final version in ['v1', 'v1beta']) {
    test(
      '$version models.list authenticates every page and preserves opaque tokens',
      () async {
        const token = 'ab+/==&x=1?# %2B';
        final requests = <http.Request>[];
        final client = ChatCompletionClient(
          client: MockClient((request) async {
            requests.add(request);
            if (requests.length == 1) {
              return _page([
                _model('gemini-4-neon'),
                _model(
                  'embedding-001',
                  methods: ['embedContent', 'batchEmbedContents'],
                ),
                _model('alpha', methods: ['streamGenerateContent']),
              ], next: token);
            }
            return _page([
              _model('alpha'),
              _model('gemini-4-neon'),
              _model('beta', methods: ['countTokens', 'generateContent']),
              _model(
                'embed-only',
                methods: ['embedContent'],
                inputs: ['image'],
              ),
            ], next: '');
          }),
        );
        addTearDown(client.close);
        final catalog = await _list(client, base: '$_google/$version/');
        expect(requests, hasLength(2));
        for (final (index, request) in requests.indexed) {
          expect(request.method, 'GET');
          expect(request.bodyBytes, isEmpty);
          expect(request.headers['x-goog-api-key'], 'mock-key');
          expect(request.headers['Authorization'], isNull);
          expect(request.headers['Accept'], 'application/json');
          expect(request.url.origin, _google);
          expect(request.url.path, '/$version/models');
          expect(request.url.fragment, isEmpty);
          expect(request.url.queryParametersAll, {
            'pageSize': ['1000'],
            if (index == 1) 'pageToken': [token],
          });
        }
        expect(catalog.models, ['alpha', 'beta', 'gemini-4-neon']);
        expect(catalog.imageInputs, {'gemini-4-neon': AiImageInput.supported});
      },
    );
  }

  test(
    'rejects a non-adjacent page token cycle before fetching a repeated page',
    () async {
      final tokens = <String?>[];
      final client = ChatCompletionClient(
        client: MockClient((request) async {
          tokens.add(request.url.queryParameters['pageToken']);
          // A broken implementation must not spin indefinitely in the mock.
          if (tokens.length > 3) fail('Repeated page request: $tokens');
          return _page([_model('model')], next: tokens.length == 2 ? 'B' : 'A');
        }),
      );
      addTearDown(client.close);
      await expectLater(
        _list(client),
        throwsA(
          isA<AiConfigurationException>().having(
            (e) => e.problem,
            'problem',
            AiProblem.invalidResponse,
          ),
        ),
      );
      expect(tokens, [null, 'A', 'B']);
    },
  );

  test('image capability uses explicit inputs before official-host vision defaults', () async {
    final client = ChatCompletionClient(
      client: MockClient(
        (_) async => _page([
          _model('gemini-2.5-flash'),
          _model('gemini-3.1-pro-preview'),
          _model('gemini-4-hydrogen', inputs: ['text']),
          _model('gemini-3.8-flash-tts'),
          _model('unknown'),
          _model('custom-vision', inputs: ['image', 'text']),
          _model('custom-text', inputs: ['text']),
        ]),
      ),
    );
    addTearDown(client.close);
    final official = await _list(client);
    final proxy = await _list(
      client,
      base: 'https://generativelanguage.googleapis.com.proxy.test/v1',
    );
    expect(proxy.models, official.models);
    expect(official.models, containsAll(['unknown', 'gemini-3.8-flash-tts']));
    const declared = {
      'gemini-4-hydrogen': AiImageInput.unsupported,
      'custom-vision': AiImageInput.supported,
      'custom-text': AiImageInput.unsupported,
    };
    expect(proxy.imageInputs, declared);
    expect(official.imageInputs, {
      ...declared,
      'gemini-2.5-flash': AiImageInput.supported,
      'gemini-3.1-pro-preview': AiImageInput.supported,
    });
  });

  test(
    'abort before headers also cancels the late response subscription',
    () async {
      final gate = Completer<void>();
      final started = Completer<void>();
      final abort = Completer<void>();
      final latePage = _OpenPage();
      final client = ChatCompletionClient(
        client: MockClient.streaming((_, body) async {
          await body.drain<void>();
          started.complete();
          await gate.future;
          return latePage.response();
        }),
      );
      addTearDown(client.close);
      final cancelled = expectLater(
        _list(client, abort: abort.future),
        throwsA(isA<http.RequestAbortedException>()),
      );
      await started.future.timeout(_deadline);
      abort.complete();
      await cancelled.timeout(_deadline);
      expect(gate.isCompleted, isFalse);
      gate.complete();
      await latePage.expectCancelled();
    },
  );

  test('aborting a second-page body leaves a concurrent list on the same client intact', () async {
    final first = _OpenPage();
    final second = _OpenPage();
    final abort = Completer<void>();
    final pages = <String>[];
    final client = ChatCompletionClient(
      client: MockClient.streaming((request, body) async {
        await body.drain<void>();
        final key = request.headers['x-goog-api-key']!;
        final token = request.url.queryParameters['pageToken'];
        pages.add('$key:$token');
        if (token == null) {
          final page = _page([_model('$key-start')], next: 'shared-token');
          return http.StreamedResponse(Stream.value(page.bodyBytes), 200);
        }
        return (key == 'first' ? first : second).response();
      }),
    );
    addTearDown(client.close);
    final cancelled = expectLater(
      _list(client, key: 'first', abort: abort.future),
      throwsA(isA<http.RequestAbortedException>()),
    );
    final surviving = _list(client, key: 'second');
    await Future.wait([first.startBody(), second.startBody()]);
    abort.complete();
    await cancelled.timeout(_deadline);
    await first.expectCancelled();
    expect(second.body.hasListener, isTrue);
    second.body.add(utf8.encode('${jsonEncode(_model('second-end'))}]}'));
    await second.body.close().timeout(_deadline);
    expect((await surviving.timeout(_deadline)).models, [
      'second-end',
      'second-start',
    ]);
    expect(
      pages,
      unorderedEquals([
        'first:null',
        'second:null',
        'first:shared-token',
        'second:shared-token',
      ]),
    );
  });

  test(
    'close cancels all active bodies and rejects later catalog requests',
    () async {
      final active = [_OpenPage(), _OpenPage()];
      var sent = 0;
      final client = ChatCompletionClient(
        client: MockClient.streaming((_, body) async {
          await body.drain<void>();
          return active[sent++].response();
        }),
      );
      addTearDown(client.close);
      final aborted = [
        for (final version in ['v1', 'v1beta'])
          expectLater(
            _list(client, base: '$_google/$version'),
            throwsA(isA<http.RequestAbortedException>()),
          ),
      ];
      await Future.wait(active.map((page) => page.startBody()));
      await client.close().timeout(_deadline);
      await Future.wait(aborted).timeout(_deadline);
      await Future.wait(active.map((page) => page.expectCancelled()));
      await client.close().timeout(_deadline);
      await expectLater(
        _list(client),
        throwsA(isA<http.RequestAbortedException>()),
      );
      expect(sent, 2);
    },
  );
}
