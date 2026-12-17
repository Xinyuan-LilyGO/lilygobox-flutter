import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lilygobox/features/assistant/data/chat_completion_client.dart';
import 'package:lilygobox/features/assistant/data/model_request_scheduler.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';

const _base = 'https://scheduler.test/v1';
final _endpoint = Uri.parse(_base);
final _aborted = throwsA(isA<http.RequestAbortedException>());

Future<AiCompletion> _request(
  ChatCompletionClient client,
  String name, {
  Future<void>? abort,
  void Function(AiRequestRetry)? onRetry,
}) => client.complete(
  configuration: AiServiceConfiguration(baseUrl: _base, model: name),
  apiKey: 'fixture',
  messages: const [],
  tools: const [],
  abortTrigger: abort,
  onRetry: onRetry,
);

http.Response _ok() =>
    http.Response('{"choices":[{"message":{"content":"OK"}}]}', 200);

void main() {
  testWidgets('adaptive windows grow only under saturated demand', (
    tester,
  ) async {
    final pool = ModelRequestScheduler.adaptive();
    final hold = Completer<void>();
    final jobs = [
      for (var i = 0; i < 32; i++)
        pool.run(
          _endpoint,
          Completer<void>(),
          () => i < 4 ? Future<void>.value() : hold.future,
        ),
    ];
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    expect(pool.limitFor(_endpoint), 6);
    expect(pool.runningCount, 6);
    hold.complete();
    await Future.wait(jobs);
    final gate = Completer<void>();
    final many = [
      for (var i = 0; i < 30; i++)
        pool.run(
          Uri.https('s$i.test', '/'),
          Completer<void>(),
          () => i == 0 ? Future<void>.value() : gate.future,
        ),
    ];
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    expect(pool.globalLimit, 24);
    gate.complete();
    await Future.wait(many);
    pool.dispose();
  });
  testWidgets(
    '429 holds only its own lane and cancelled work stays cancelled',
    (tester) async {
      final pool = ModelRequestScheduler.adaptive();
      await expectLater(
        pool.run<void>(
          _endpoint,
          Completer<void>(),
          () async => throw const AiRequestException(
            'busy',
            statusCode: 429,
            retryAfter: Duration(seconds: 3),
          ),
        ),
        throwsA(isA<AiRequestException>()),
      );
      expect(pool.limitFor(_endpoint), 2);
      final abort = Completer<void>();
      final cancelled = expectLater(
        pool.run<void>(_endpoint, abort, () async => fail('cancelled')),
        _aborted,
      );
      final pending = pool.run(_endpoint, Completer<void>(), () async => 1);
      abort.complete();
      await cancelled;
      await pool.run(
        Uri.parse('http://localhost/'),
        Completer<void>(),
        () async {},
      );
      await tester.pump(const Duration(seconds: 2));
      expect(pool.waitingCount, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(await pending, 1);
      pool.dispose();
    },
  );
  test(
    'global capacity skips saturated endpoints and exposes live counts',
    () async {
      final scheduler = ModelRequestScheduler();
      expect(scheduler.globalLimit, 4);
      scheduler.globalLimit = 1;
      scheduler.setLimit(_endpoint, 1);
      final changes = <(int, int)>[];
      scheduler.addListener(
        () => changes.add((scheduler.runningCount, scheduler.waitingCount)),
      );
      final gates = List.generate(4, (_) => Completer<void>());
      final started = <int>[];
      Future<void> launch(int i, Uri endpoint, [Completer<void>? abort]) =>
          scheduler.run(endpoint, abort ?? Completer<void>(), () {
            started.add(i);
            return gates[i].future;
          });
      final one = launch(0, _endpoint);
      final blocked = launch(1, _endpoint);
      final other = launch(2, Uri.parse('https://other.test/v1'));
      final cancel = Completer<void>();
      final cancelled = expectLater(
        launch(3, Uri.parse('https://third.test/v1'), cancel),
        _aborted,
      );
      expect(changes.last, (1, 3));
      expect(started, [0]);
      cancel.complete();
      await cancelled;
      expect(changes.last, (1, 2));
      scheduler.globalLimit = 2;
      await Future<void>.delayed(Duration.zero);
      expect(changes.last, (2, 1));
      expect(started, [0, 2]);
      // 缩容后即使本端点已经空闲，仍需等全局占用低于新上限。
      scheduler.globalLimit = 1;
      gates[0].complete();
      await one;
      expect(changes.last, (1, 1));
      expect(started, [0, 2]);
      gates[2].complete();
      await other;
      // 先分配名额，队列中的请求在下一次微任务中继续。
      await Future<void>.delayed(Duration.zero);
      expect(started, [0, 2, 1]);
      expect(changes.last, (1, 0));
      gates[1].complete();
      await blocked;
      expect(changes.last, (0, 0));
      expect(() => scheduler.globalLimit = 0, throwsRangeError);
      scheduler.dispose();
    },
  );

  test('Zone priority survives await, preserves FIFO and bounds background starvation', () async {
    final scheduler = ModelRequestScheduler(defaultLimit: 1);
    final hold = Completer<void>();
    final active = scheduler.run(
      _endpoint,
      Completer<void>(),
      () => hold.future,
    );
    final started = <String>[];
    Future<void> submit(String name) =>
        scheduler.run(_endpoint, Completer<void>(), () async {
          started.add(name);
        });
    final background = ModelRequestScheduler.runWithPriority(
      ModelRequestPriority.background,
      () async {
        await Future<void>.value();
        await Future.wait([submit('b1'), submit('b2')]);
      },
    );
    await Future<void>.delayed(Duration.zero);
    final foreground = [for (var i = 1; i <= 7; i++) submit('f$i')];
    expect(started, isEmpty);
    hold.complete();
    await Future.wait([active, background, ...foreground]);
    expect(started, ['f1', 'f2', 'f3', 'b1', 'f4', 'f5', 'f6', 'b2', 'f7']);
  });

  test(
    'endpoint limits can grow and shrink without preempting existing work',
    () async {
      final scheduler = ModelRequestScheduler(defaultLimit: 1);
      final alias = Uri.parse('https://SCHEDULER.test:443/v1///?x=1#part');
      final entered = <int>[];
      final gates = List.generate(3, (_) => Completer<void>());
      Future<void> submit(int i) =>
          scheduler.run(i == 0 ? alias : _endpoint, Completer<void>(), () {
            entered.add(i);
            return gates[i].future;
          });
      final jobs = [for (var i = 0; i < gates.length; i++) submit(i)];
      await scheduler.run(
        Uri.parse('https://other.test/v1'),
        Completer<void>(),
        () async => entered.add(10),
      );
      expect(entered, [0, 10]);
      scheduler.setLimit(alias, 2);
      await Future<void>.delayed(Duration.zero);
      expect(entered, [0, 10, 1]);
      scheduler.setLimit(_endpoint, null);
      gates[0].complete();
      await jobs[0];
      expect(entered, [0, 10, 1]);
      scheduler.defaultLimit = 2;
      await Future<void>.delayed(Duration.zero);
      expect(entered, [0, 10, 1, 2]);
      gates[1].complete();
      gates[2].complete();
      await Future.wait(jobs);
      expect(() => scheduler.setLimit(alias, 0), throwsRangeError);
      expect(() => scheduler.defaultLimit = -1, throwsRangeError);
    },
  );

  test('cancellation racing a grant releases exactly once, including on synchronous failure', () async {
    final scheduler = ModelRequestScheduler(defaultLimit: 1);
    final hold = Completer<void>();
    final active = scheduler.run(
      _endpoint,
      Completer<void>(),
      () => hold.future,
    );
    final abort = Completer<void>();
    final cancelled = expectLater(
      scheduler.run<void>(
        _endpoint,
        abort,
        () => fail('cancelled attempt started'),
      ),
      _aborted,
    );
    // 扩容同步预留名额，但请求在后续微任务才开始。
    scheduler.setLimit(_endpoint, 2);
    abort.complete();
    await cancelled;
    await expectLater(
      scheduler.run<void>(
        _endpoint,
        Completer<void>(),
        () => throw StateError('fixture'),
      ),
      throwsStateError,
    );
    final second = Completer<void>();
    final next = scheduler.run(
      _endpoint,
      Completer<void>(),
      () => second.future,
    );
    var started = false;
    final last = scheduler.run(_endpoint, Completer<void>(), () async {
      started = true;
    });
    await Future<void>.delayed(Duration.zero);
    expect(started, isFalse);
    hold.complete();
    await Future.wait([active, last]);
    expect(started, isTrue);
    second.complete();
    await next;
  });

  group('shared model transport', () {
    setUp(() {
      ModelRequestScheduler.shared.setLimit(_endpoint, 1);
      addTearDown(() => ModelRequestScheduler.shared.setLimit(_endpoint, null));
    });

    test('fork and independent clients share capacity, priority and cancellable queues', () async {
      final hold = Completer<void>();
      final sent = <String>[];
      ChatCompletionClient create() {
        final client = ChatCompletionClient(
          client: MockClient((request) async {
            final model = jsonDecode(request.body)['model'] as String;
            sent.add(model);
            if (model == 'holder') await hold.future;
            return _ok();
          }),
        );
        addTearDown(client.close);
        return client;
      }

      final root = create();
      final other = create();
      final fork = root.fork();
      addTearDown(fork.close);
      final active = _request(root, 'holder');
      final bg = ModelRequestScheduler.runWithPriority(
        ModelRequestPriority.background,
        () => _request(other, 'background'),
      );
      final stopped = expectLater(_request(fork, 'closed'), _aborted);
      final abort = Completer<void>();
      final cancelled = expectLater(
        _request(other, 'cancelled', abort: abort.future),
        _aborted,
      );
      final fg = _request(other, 'foreground');
      abort.complete();
      await fork.close();
      await Future.wait([stopped, cancelled]);
      expect(sent, ['holder']);
      hold.complete();
      await Future.wait([active, bg, fg]);
      expect(sent, ['holder', 'foreground', 'background']);
    });

    test('backoff holds no permit and aborting a retry does not affect the next caller', () async {
      final retrying = Completer<void>();
      final abort = Completer<void>();
      final sent = <String>[];
      final client = ChatCompletionClient(
        client: MockClient((request) async {
          final name = jsonDecode(request.body)['model'] as String;
          sent.add(name);
          if (name == 'retry') {
            return http.Response('Busy', 503, headers: {'retry-after': '120'});
          }
          return _ok();
        }),
      );
      addTearDown(client.close);
      final retry = expectLater(
        _request(
          client,
          'retry',
          abort: abort.future,
          onRetry: (_) => retrying.complete(),
        ),
        _aborted,
      );
      await retrying.future;
      expect(ModelRequestScheduler.shared.runningCount, 0);
      expect(ModelRequestScheduler.shared.waitingCount, 0);
      expect((await _request(client, 'next')).text, 'OK');
      abort.complete();
      await retry;
      expect(sent, ['retry', 'next']);
    });

    test(
      'an open body keeps the slot until stop, then a catalog page can run',
      () async {
        final transport = _StreamingTransport();
        final client = ChatCompletionClient(client: transport);
        addTearDown(client.close);
        final abort = Completer<void>();
        final active = expectLater(
          _request(client, 'stream', abort: abort.future),
          _aborted,
        );
        await transport.listening.future;
        final catalog = client.listModels(
          baseUrl: '$_base/',
          apiKey: 'fixture',
        );
        await Future<void>.delayed(Duration.zero);
        expect(transport.methods, ['POST']);
        abort.complete();
        await active;
        expect(await catalog, ['available']);
        expect(transport.methods, ['POST', 'GET']);
        expect(transport.stream.hasListener, isFalse);
        await transport.stream.close();
      },
    );

    test('service scope isolates concurrency limits on identical endpoints', () async {
      final pool = ModelRequestScheduler(globalLimit: 8, defaultLimit: 4);
      addTearDown(pool.dispose);
      final holdA = Completer<void>();
      final holdB = Completer<void>();
      final started = <String>[];

      final a1 = pool.run(
        _endpoint,
        Completer<void>(),
        () {
          started.add('a1');
          return holdA.future;
        },
        scope: 'svc-a',
        maxConcurrency: 1,
      );
      final a2 = pool.run(
        _endpoint,
        Completer<void>(),
        () {
          started.add('a2');
          return Future<void>.value();
        },
        scope: 'svc-a',
        maxConcurrency: 1,
      );
      final b1 = pool.run(
        _endpoint,
        Completer<void>(),
        () {
          started.add('b1');
          return holdB.future;
        },
        scope: 'svc-b',
        maxConcurrency: 2,
      );
      final b2 = pool.run(
        _endpoint,
        Completer<void>(),
        () {
          started.add('b2');
          return Future<void>.value();
        },
        scope: 'svc-b',
        maxConcurrency: 2,
      );

      await Future<void>.delayed(Duration.zero);
      expect(started, ['a1', 'b1', 'b2']);
      expect(pool.limitFor(_endpoint, scope: 'svc-a'), 1);
      expect(pool.limitFor(_endpoint, scope: 'svc-b'), 2);
      expect(pool.waitingCount, 1);

      holdA.complete();
      holdB.complete();
      await Future.wait([a1, a2, b1, b2]);
      expect(started, ['a1', 'b1', 'b2', 'a2']);
    });

    testWidgets(
      'rpm limit enforces rolling 60s window and dispatches queued requests when window expires',
      (tester) async {
        var now = DateTime(2026, 1, 1, 12, 0, 0);
        final pool = ModelRequestScheduler(
          globalLimit: 8,
          defaultLimit: 4,
          clock: () => now,
        );
        addTearDown(pool.dispose);
        final ran = <int>[];

        final f1 = pool.run(
          _endpoint,
          Completer<void>(),
          () async => ran.add(1),
          scope: 'svc-rpm',
          rpmLimit: 2,
        );
        now = now.add(const Duration(seconds: 5));
        final f2 = pool.run(
          _endpoint,
          Completer<void>(),
          () async => ran.add(2),
          scope: 'svc-rpm',
          rpmLimit: 2,
        );
        await Future.wait([f1, f2]);
        expect(ran, [1, 2]);
        expect(pool.rpmLimitFor(_endpoint, scope: 'svc-rpm'), 2);

        now = now.add(const Duration(seconds: 5)); // t = 10s
        final f3 = pool.run(
          _endpoint,
          Completer<void>(),
          () async => ran.add(3),
          scope: 'svc-rpm',
          rpmLimit: 2,
        );
        final f4 = pool.run(
          _endpoint,
          Completer<void>(),
          () async => ran.add(4),
          scope: 'svc-rpm',
          rpmLimit: 2,
        );
        await tester.pump();
        expect(ran, [1, 2]);
        expect(pool.waitingCount, 2);

        // First request started at t=0s -> expires at t=60s (50s from t=10s).
        now = now.add(const Duration(seconds: 49));
        await tester.pump(const Duration(seconds: 49));
        expect(ran, [1, 2]);

        now = now.add(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        expect(ran, [1, 2, 3]);
        expect(pool.waitingCount, 1);

        // Second request started at t=5s -> expires at t=65s (5s from t=60s).
        now = now.add(const Duration(seconds: 5));
        await tester.pump(const Duration(seconds: 5));
        await Future.wait([f3, f4]);
        expect(ran, [1, 2, 3, 4]);
        expect(pool.waitingCount, 0);
      },
    );

    testWidgets(
      'clearing service limits wakes queued requests immediately',
      (tester) async {
        var now = DateTime(2026, 1, 1, 12, 0, 0);
        final pool = ModelRequestScheduler(
          globalLimit: 8,
          defaultLimit: 4,
          clock: () => now,
        );
        addTearDown(pool.dispose);
        final ran = <int>[];

        await pool.run(
          _endpoint,
          Completer<void>(),
          () async => ran.add(1),
          scope: 'svc-clear',
          maxConcurrency: 1,
          rpmLimit: 1,
        );

        final queued = pool.run(
          _endpoint,
          Completer<void>(),
          () async => ran.add(2),
          scope: 'svc-clear',
          maxConcurrency: 1,
          rpmLimit: 1,
        );
        await tester.pump();
        expect(pool.waitingCount, 1);

        pool.setLimits(
          _endpoint,
          scope: 'svc-clear',
          maxConcurrency: null,
          rpmLimit: null,
        );
        await tester.pump();
        await queued;
        expect(ran, [1, 2]);
        expect(pool.rpmLimitFor(_endpoint, scope: 'svc-clear'), isNull);
        expect(pool.limitFor(_endpoint, scope: 'svc-clear'), 4);
      },
    );

    testWidgets(
      'aborting an rpm-queued request cancels cleanly without affecting later work',
      (tester) async {
        var now = DateTime(2026, 1, 1, 12, 0, 0);
        final pool = ModelRequestScheduler(
          globalLimit: 8,
          defaultLimit: 4,
          clock: () => now,
        );
        addTearDown(pool.dispose);

        await pool.run(
          _endpoint,
          Completer<void>(),
          () async => 'first',
          scope: 'svc-abort-rpm',
          rpmLimit: 1,
        );

        final abort = Completer<void>();
        final cancelled = expectLater(
          pool.run(
            _endpoint,
            abort,
            () async => fail('cancelled before rpm slot'),
            scope: 'svc-abort-rpm',
            rpmLimit: 1,
          ),
          _aborted,
        );
        await tester.pump();
        expect(pool.waitingCount, 1);
        abort.complete();
        await cancelled;
        expect(pool.waitingCount, 0);

        now = now.add(const Duration(minutes: 1));
        final next = await pool.run(
          _endpoint,
          Completer<void>(),
          () async => 'after-window',
          scope: 'svc-abort-rpm',
          rpmLimit: 1,
        );
        expect(next, 'after-window');
      },
    );

    test('ChatCompletionClient applies service concurrency limit per serviceId', () async {
      final firstStarted = Completer<void>();
      final releaseFirst = Completer<void>();
      var inFlight = 0;
      var peak = 0;
      final modelsSent = <String>[];
      final client = ChatCompletionClient(
        client: MockClient((request) async {
          inFlight++;
          if (inFlight > peak) peak = inFlight;
          final name = jsonDecode(request.body)['model'] as String;
          modelsSent.add(name);
          if (name == 'first' && !firstStarted.isCompleted) {
            firstStarted.complete();
            await releaseFirst.future;
          }
          inFlight--;
          return _ok();
        }),
      );
      addTearDown(() {
        ModelRequestScheduler.shared.setLimits(
          _endpoint,
          scope: 'svc-client-limit',
          maxConcurrency: null,
          rpmLimit: null,
        );
        client.close();
      });

      const config = AiServiceConfiguration(
        serviceId: 'svc-client-limit',
        baseUrl: _base,
        model: 'first',
        maxConcurrency: 1,
      );
      final req1 = client.complete(
        configuration: config,
        apiKey: 'fixture',
        messages: const [],
        tools: const [],
      );
      await firstStarted.future;
      final req2 = client.complete(
        configuration: config.copyWith(model: 'second'),
        apiKey: 'fixture',
        messages: const [],
        tools: const [],
      );
      await Future<void>.delayed(Duration.zero);
      expect(modelsSent, ['first']);
      expect(peak, 1);

      releaseFirst.complete();
      await Future.wait([req1, req2]);
      expect(modelsSent, ['first', 'second']);
    });
  });
}

// 返回响应头后保持正文打开，验证流尚未结束时不能提前归还名额。
class _StreamingTransport extends http.BaseClient {
  final methods = <String>[];
  final listening = Completer<void>();
  late final stream = StreamController<List<int>>(
    onListen: () => listening.complete(),
  );

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    methods.add(request.method);
    if (request.method == 'POST') {
      return http.StreamedResponse(stream.stream, 200);
    }
    return http.StreamedResponse(
      Stream.value(utf8.encode('{"data":[{"id":"available"}]}')),
      200,
    );
  }
}
