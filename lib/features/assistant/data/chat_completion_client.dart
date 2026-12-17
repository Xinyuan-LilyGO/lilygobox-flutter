/*
 * @Description: 共用 HTTP、取消、重试和 SSE 传输；按协议独立编解码。
 */

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import '../domain/models.dart';
import '../domain/reasoning.dart';
import 'model_request_scheduler.dart';
import 'reasoning_text_filter.dart';

part 'chat_decoder.dart';
part 'gemini_protocol.dart';
part 'model_retry.dart';
part 'openai_request.dart';
part 'responses_decoder.dart';

enum AiRetryStop { output, limit, serverDelay, notTransient }

class AiRequestException implements Exception, RequestPressure {
  @override
  int? get pressureStatus {
    if (!_transientModelFailure(this)) return null;
    final key = code?.trim().toLowerCase();
    final status = statusCode ?? int.tryParse(key ?? '');
    if (status != null && status >= 400) return status;
    if (const {
      'rate_limit_exceeded',
      'rate_limit_error',
      'resource_exhausted',
    }.contains(key)) {
      return 429;
    }
    return key == 'overloaded_error' || _wrappedOverload.hasMatch(message)
        ? 503
        : null;
  }

  const AiRequestException(
    this.message, {
    this.statusCode,
    this.retryAfter,
    this.code,
    this.retryStop,
  });
  final AiRetryStop? retryStop;

  AiRequestException _stopped(AiRetryStop reason) => AiRequestException(
    message,
    statusCode: statusCode,
    code: code,
    retryAfter: retryAfter,
    retryStop: reason,
  );
  final String message;
  final int? statusCode;
  @override
  final Duration? retryAfter;
  final String? code;

  // 代理有时把上下文超限包装成 5xx，交由压缩逻辑处理，不重发原始输入。
  bool get isContextLimit {
    final text = '${code ?? ''} $message'.toLowerCase();
    return text.contains('context_length_exceeded') ||
        text.contains('context window') ||
        text.contains('maximum context') ||
        text.contains('too many tokens') ||
        text.contains('prompt is too long');
  }

  @override
  String toString() => message;
}

class AiIncompleteResponseException extends AiRequestException {
  const AiIncompleteResponseException({this.finishReason, this.usage})
    : super(finishReason ?? 'Incomplete response', code: finishReason);

  final String? finishReason;
  final AiTokenUsage? usage;
}

class ChatCompletionClient {
  ChatCompletionClient({
    http.Client? client,
    this.retryDelay = const Duration(milliseconds: 500),
    this.responsesStreamIdleTimeout = _bodyIdleTimeout,
  }) : _client = client ?? http.Client(),
       _headerHistory = {},
       _withoutStreamUsage = {},
       _ownsTransport = true;

  ChatCompletionClient._fork(ChatCompletionClient parent)
    : _client = parent._client,
      _headerHistory = parent._headerHistory,
      _withoutStreamUsage = parent._withoutStreamUsage,
      retryDelay = parent.retryDelay,
      responsesStreamIdleTimeout = parent.responsesStreamIdleTimeout,
      _ownsTransport = false;

  /// 每个对话拥有独立的流和取消状态，仅复用 HTTP 传输连接池。
  ChatCompletionClient fork() => ChatCompletionClient._fork(this);

  final bool _ownsTransport;
  final http.Client _client;
  final Set<({String baseUrl, String model})> _withoutStreamUsage;
  final Duration retryDelay;
  final Duration responsesStreamIdleTimeout;
  static const maxRetries = 9;
  static const _releaseVersion = String.fromEnvironment(
    'LILYGOBOX_RELEASE_VERSION',
  );
  static const userAgent = _releaseVersion == ''
      ? 'LilygoBox/1.0.0'
      : 'LilygoBox/$_releaseVersion';
  // Successful header latency in seconds, shared by forks, not persisted.
  final Map<(String, String, AiApiProtocol), double> _headerHistory;

  static const _bodyIdleTimeout = Duration(minutes: 5);
  // 目录按页计时，响应头和整页读取各有独立的等待时间。
  static const _catalogHeaderTimeout = Duration(seconds: 60);
  static const _catalogBodyTimeout = Duration(seconds: 60);
  static const _trailerTimeout = Duration(seconds: 2);
  final _activeRequests = <Completer<void>>{};
  bool _closed = false;

  Completer<void> _beginRequest(Future<void>? trigger) {
    if (_closed) throw http.RequestAbortedException();
    final abort = Completer<void>();
    _activeRequests.add(abort);
    void cancel() {
      if (!abort.isCompleted) abort.complete();
    }

    unawaited(
      trigger?.then<void>((_) => cancel(), onError: (Object _) => cancel()),
    );
    return abort;
  }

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
    final uri = Uri.parse(configuration.baseUrl.trim());
    final abort = _beginRequest(abortTrigger);
    try {
      final key = (
        uri
            .replace(userInfo: '', query: '', fragment: '')
            .toString()
            .replaceFirst(RegExp(r'/+$'), ''),
        configuration.model,
        configuration.protocol,
      );
      final average = _headerHistory[key];
      // 首次请求始终给足 60 秒，历史速度只决定重试起点。
      var budget = 60;
      var attempt = 0;
      while (true) {
        if (abort.isCompleted) throw http.RequestAbortedException(uri);
        var outputStarted = false;
        onStatus?.call(AiResponseStatus.connecting);
        void emitReasoning(String text) {
          if (text.isEmpty) return;
          onStatus?.call(AiResponseStatus.thinking);
          onReasoningDelta?.call(text);
        }

        final filter = ReasoningTextFilter(
          onText: (text) {
            if (text.isEmpty) return;
            outputStarted = true;
            onStatus?.call(AiResponseStatus.streaming);
            onTextDelta?.call(text);
          },
          onReasoning: emitReasoning,
        );
        try {
          late double headerSeconds;
          final scheduler = ModelRequestScheduler.shared;
          if (configuration.serviceId case final serviceId?) {
            scheduler.setLimits(
              uri,
              scope: serviceId,
              maxConcurrency: configuration.maxConcurrency,
              rpmLimit: configuration.rpmLimit,
            );
          }
          final completion = await scheduler.run(
            uri,
            abort,
            () => _completeOnce(
              configuration: configuration,
              apiKey: apiKey,
              messages: messages,
              tools: tools,
              abortTrigger: abort.future,
              maxTokens: maxTokens,
              onHeaderWait: onHeaderWait,
              onCacheUsage: onCacheUsage,
              retryAttempt: attempt,
              headerBudget: Duration(seconds: budget),
              recordHeaders: (time) =>
                  headerSeconds = time.inMicroseconds / 1e6,
              onReasoningDelta: emitReasoning,
              onStatus: (status) {
                if (status == AiResponseStatus.preparingTools) {
                  outputStarted = true;
                }
                onStatus?.call(status);
              },
              onTextDelta: filter.add,
            ),
            scope: configuration.serviceId,
            maxConcurrency: configuration.maxConcurrency,
            rpmLimit: configuration.rpmLimit,
          );
          final prior = _headerHistory.remove(key);
          if (_headerHistory.length >= 128) {
            _headerHistory.remove(_headerHistory.keys.first);
          }
          _headerHistory[key] = prior == null || headerSeconds > prior
              ? headerSeconds
              : prior * 0.75 + headerSeconds * 0.25;
          filter.finish();
          // Normalize the final value too: the provider replaces streamed UI
          // content with this completion and uses it for subsequent history.
          final text = StringBuffer();
          final inlineReasoning = StringBuffer();
          ReasoningTextFilter(
              onText: text.write,
              onReasoning: inlineReasoning.write,
            )
            ..add(completion.text)
            ..finish();
          return AiCompletion(
            text: text.toString(),
            reasoning: completion.reasoning + inlineReasoning.toString(),
            toolCalls: completion.toolCalls,
            // Keep original protocol items, including encrypted reasoning, for
            // Responses API continuation; they are never displayed as text.
            responseItems: completion.responseItems,
            usage: completion.usage,
            streamedOutputDuration: completion.streamedOutputDuration,
            streamedOutputChunks: completion.streamedOutputChunks,
            finishReason: completion.finishReason,
          );
        } on _StreamUsageUnsupported catch (error) {
          _withoutStreamUsage.add(error.endpoint);
        } catch (error) {
          // 仅思考或状态帧可安全重试。已输出正文或开始工具调用后禁止重放。
          if (abort.isCompleted) rethrow;
          final delay = _retryWait(
            error,
            retryDelay,
            attempt,
            outputStarted: outputStarted,
          );
          if (delay == null) rethrow;
          if (attempt == 0) {
            budget = average == null ? 15 : (average * 2).ceil().clamp(15, 60);
          } else if (error is _ModelHeaderTimeout) {
            budget = math.min(60, budget + 5);
          }
          attempt++;
          if (attempt == maxRetries) budget = 60;
          onRetry?.call(
            AiRequestRetry(attempt, error, total: maxRetries, delay: delay),
          );
          onStatus?.call(AiResponseStatus.retrying);
          if (delay > Duration.zero) await _waitForRetry(delay, abort.future);
        }
      }
    } finally {
      _activeRequests.remove(abort);
      if (!abort.isCompleted) abort.complete();
    }
  }

  Future<AiCompletion> _completeOnce({
    required int retryAttempt,
    required Duration headerBudget,
    required void Function(Duration) recordHeaders,
    required Future<void> abortTrigger,
    void Function(Duration?, int)? onHeaderWait,
    required AiServiceConfiguration configuration,
    required String apiKey,
    required List<Map<String, Object?>> messages,
    required List<Map<String, Object?>> tools,
    void Function(String)? onTextDelta,
    void Function(AiTokenUsage)? onCacheUsage,
    void Function(String)? onReasoningDelta,
    void Function(AiResponseStatus)? onStatus,
    int? maxTokens,
  }) async {
    final base = configuration.baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    final responses = configuration.protocol == AiApiProtocol.openAiResponses;
    final gemini = configuration.protocol == AiApiProtocol.googleGemini;
    final endpoint = (baseUrl: base, model: configuration.model);
    final includeUsage =
        !responses && !gemini && !_withoutStreamUsage.contains(endpoint);
    final uri = Uri.parse(
      gemini
          ? '$base/models/${Uri.encodeComponent(configuration.model.replaceFirst(RegExp(r'^models/'), ''))}:streamGenerateContent?alt=sse'
          : '$base/${responses ? 'responses' : 'chat/completions'}',
    );
    final headerTimeoutAbort = Completer<void>();
    final requestAbort = Future.any<void>([
      headerTimeoutAbort.future,
      abortTrigger,
    ]);
    final request =
        http.AbortableRequest('POST', uri, abortTrigger: requestAbort)
          ..headers.addAll({
            if (gemini)
              'x-goog-api-key': apiKey
            else
              'Authorization': 'Bearer $apiKey',
            'Content-Type': 'application/json; charset=utf-8',
            'Accept': 'text/event-stream, application/json',
            'User-Agent': userAgent,
          })
          ..body = jsonEncode(
            gemini
                ? _geminiRequest(configuration, messages, tools, maxTokens)
                : _openAiRequest(
                    configuration,
                    messages,
                    tools,
                    maxTokens,
                    includeUsage: includeUsage,
                  ),
          );
    onHeaderWait?.call(headerBudget, retryAttempt);
    final headerClock = Stopwatch()..start();
    final http.StreamedResponse response;
    try {
      response = await _sendCancellable(
        request,
        abortTrigger,
        headerTimeout: headerBudget,
        onHeaderTimeout: headerTimeoutAbort.complete,
      );
      recordHeaders(headerClock.elapsed);
    } on TimeoutException {
      if (!headerTimeoutAbort.isCompleted) rethrow;
      // 等待取消信号传给旧请求，再允许下一次尝试。
      await requestAbort;
      throw _ModelHeaderTimeout(headerBudget);
    } on http.RequestAbortedException {
      rethrow;
    } on HandshakeException catch (error) {
      // TLS 握手期间远端提前关闭连接，与证书校验或协议失败分开处理。
      if (error.message == 'Connection terminated during handshake') {
        throw const AiConfigurationException(AiProblem.connection);
      }
      throw const AiConfigurationException(AiProblem.tls);
    } on TlsException {
      throw const AiConfigurationException(AiProblem.tls);
    } on SocketException {
      throw const AiConfigurationException(AiProblem.connection);
    } on http.ClientException {
      // 不把底层异常中的地址等传输细节带进对话或历史记录。
      throw const AiConfigurationException(AiProblem.connection);
    }
    final successful = response.statusCode >= 200 && response.statusCode < 300;
    final contentType = response.headers['content-type']?.toLowerCase() ?? '';
    onHeaderWait?.call(null, retryAttempt);
    if (successful) onStatus?.call(AiResponseStatus.awaitingReply);

    // All mutable stream state belongs to this attempt. Closing a fork or
    // completing another request must never steal this subscription or timer.
    final completion = Completer<void>();
    final streamClock = Stopwatch()..start();
    var receivedAt = Duration.zero;
    Duration? firstOutputAt;
    Duration? lastOutputAt;
    var outputChunks = 0;
    Timer? idle;
    Timer? trailer;
    var jsonBody = !successful || contentType.startsWith('application/json');
    var sawSse = false;
    final raw = StringBuffer();
    AiCompletion? finalResponse;
    var chatDone = false;

    void done() {
      if (!completion.isCompleted) completion.complete();
    }

    void fail(Object error, StackTrace stack) {
      if (!completion.isCompleted) completion.completeError(error, stack);
    }

    void armIdle() {
      if (trailer != null || completion.isCompleted) return;
      final timeout = responses && !jsonBody
          ? responsesStreamIdleTimeout
          : _bodyIdleTimeout;
      idle?.cancel();
      idle = Timer(timeout, () {
        fail(
          TimeoutException('No response progress.', timeout),
          StackTrace.current,
        );
      });
    }

    void waitForTrailer() {
      // Chat can send a final usage-only chunk; Gemini can append metadata.
      // Do not let a proxy keep the connection open indefinitely afterwards.
      idle?.cancel();
      trailer ??= Timer(_trailerTimeout, done);
    }

    void markOutput() {
      if (receivedAt == lastOutputAt) return;
      armIdle();
      lastOutputAt = receivedAt;
      firstOutputAt ??= receivedAt;
      outputChunks++;
    }

    (int, int)? reportedCache;
    void reportCache(AiTokenUsage? usage) {
      if (onCacheUsage == null || usage == null) return;
      final input = usage.inputTokens;
      final cached = usage.cachedTokens;
      if (input == null || input <= 0 || cached == null) return;
      final counts = (input, cached);
      if (counts == reportedCache) return;
      reportedCache = counts;
      onCacheUsage(usage);
    }

    void emitText(String text) => onTextDelta?.call(text);
    void emitReasoning(String text) => onReasoningDelta?.call(text);
    void preparingTools() => onStatus?.call(AiResponseStatus.preparingTools);
    late final chat = _ChatDecoder(
      onText: emitText,
      onReasoning: emitReasoning,
      onTools: preparingTools,
      onProgress: markOutput,
      onUsage: reportCache,
      parseUsage: _parseUsage,
    );
    late final google = _GeminiDecoder(
      onText: emitText,
      onReasoning: emitReasoning,
      onTools: preparingTools,
      onProgress: markOutput,
      onUsage: reportCache,
    );
    late final retryAfter = _parseRetryAfter(response.headers['retry-after']);
    late final openAi = _ResponsesDecoder(
      retryAfter: retryAfter,
      onText: emitText,
      onReasoning: emitReasoning,
      onTools: preparingTools,
      onProgress: markOutput,
      parseUsage: (raw) => _parseUsage(raw, responses: true),
    );
    void processEvent(String event, String data) {
      if (completion.isCompleted || data.trim().isEmpty) return;
      if (data.trim() == '[DONE]') {
        if (!gemini && !responses) {
          chatDone = true;
          done();
        } else {
          // Not a successful terminal event in these protocols. Allow a
          // genuine terminal event immediately following a gateway sentinel.
          waitForTrailer();
        }
        return;
      }
      final decoded = _decode(data);
      _checkError(decoded, event: event, retryAfter: retryAfter);
      if (responses) {
        final type = decoded['type'];
        // The SSE event name and the typed payload must agree. In particular,
        // a failed event must never be interpreted as a successful tool batch.
        if (event.startsWith('response.') && type != null && type != event) {
          throw const AiConfigurationException(AiProblem.invalidResponse);
        }
        finalResponse = openAi.add(type?.toString() ?? event, decoded);
        if (finalResponse != null) {
          reportCache(finalResponse!.usage);
          done();
        }
      } else if (gemini) {
        google.add(decoded);
        if (google.finished) waitForTrailer();
      } else {
        chat.add(decoded);
        if (chat.finished) waitForTrailer();
      }
    }

    final frames = _SseFrames(processEvent);
    final lines = const LineSplitter().startChunkedConversion(frames);
    void receive(String chunk) {
      if (completion.isCompleted) return;
      try {
        receivedAt = streamClock.elapsed;
        // Some compatible gateways return plain JSON for stream:true, or
        // omit Content-Type. Keep only the current SSE frame, not the transcript.
        if (successful && !sawSse && raw.isEmpty) {
          final first = chunk.trimLeft();
          if (first.isEmpty) return;
          sawSse = !first.startsWith('{') && !first.startsWith('[');
          jsonBody = !sawSse;
        }
        if (sawSse) {
          lines.add(chunk);
        } else {
          raw.write(chunk);
          if (chunk.trim().isNotEmpty) armIdle();
        }
      } catch (error, stack) {
        fail(error, stack);
      }
    }

    void endOfBody() {
      if (completion.isCompleted) return;
      try {
        // Responses requires a fully delimited terminal event, not a
        // potentially truncated last line on a broken connection.
        if (sawSse && !responses) {
          lines.close();
          frames.dispatch();
        }
        done();
      } on AiConfigurationException {
        fail(
          const AiConfigurationException(AiProblem.streamInterrupted),
          StackTrace.current,
        );
      } catch (error, stack) {
        fail(error, stack);
      }
    }

    unawaited(
      abortTrigger.then<void>((_) {
        fail(http.RequestAbortedException(uri), StackTrace.current);
      }),
    );
    final subscription = response.stream
        .transform(utf8.decoder)
        .listen(receive, onError: fail, onDone: endOfBody, cancelOnError: true);
    armIdle();
    try {
      await completion.future;
    } on SocketException {
      throw const AiConfigurationException(AiProblem.streamInterrupted);
    } finally {
      idle?.cancel();
      trailer?.cancel();
      // A hanging transport cleanup must not block a finished turn.
      unawaited(subscription.cancel().catchError((Object _, StackTrace _) {}));
    }
    final body = raw.toString().trim();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (includeUsage &&
          (response.statusCode == 400 || response.statusCode == 422) &&
          const ['stream_options', 'include_usage'].any(body.contains)) {
        throw _StreamUsageUnsupported(endpoint);
      }
      String? detail;
      String? code;
      try {
        final error = _decode(body)['error'];
        detail = error is Map ? error['message']?.toString() : null;
        code = error is Map ? _modelErrorCode(error) : null;
        if (code != null && code.isNotEmpty) {
          detail = detail == null ? code : '$code: $detail';
        }
      } catch (_) {
        // 非 JSON 网关错误也保留 HTTP 状态，供重试策略判断。
      }
      throw AiRequestException(
        detail?.isNotEmpty == true ? detail! : 'HTTP ${response.statusCode}',
        statusCode: response.statusCode,
        retryAfter: _parseRetryAfter(response.headers['retry-after']),
        code: code,
      );
    }

    if (!sawSse) {
      if (body.isEmpty) {
        throw const AiConfigurationException(AiProblem.streamInterrupted);
      }
      final decoded = _decode(body);
      _checkError(decoded, retryAfter: retryAfter);
      final parsed = gemini
          ? google.parse(decoded)
          : responses
          ? openAi.parse(decoded)
          : chat.parse(decoded);
      reportCache(parsed.usage);
      if (parsed.reasoning.isNotEmpty) onReasoningDelta?.call(parsed.reasoning);
      if (parsed.text.isNotEmpty) onTextDelta?.call(parsed.text);
      return parsed;
    }
    final result = responses
        ? finalResponse
        : gemini
        ? (google.finished ? google.finish() : null)
        : (chatDone || chat.finished ? chat.finish() : null);
    if (result == null) {
      throw const AiConfigurationException(AiProblem.streamInterrupted);
    }
    return AiCompletion(
      text: result.text,
      reasoning: result.reasoning,
      toolCalls: result.toolCalls,
      responseItems: result.responseItems,
      usage: result.usage,
      finishReason: result.finishReason,
      streamedOutputDuration: outputChunks < 2
          ? Duration.zero
          : lastOutputAt! - firstOutputAt!,
      streamedOutputChunks: outputChunks,
    );
  }

  void _checkError(
    Map<String, dynamic> decoded, {
    String? event,
    Duration? retryAfter,
  }) {
    final error = decoded['error'];
    if (error == null && decoded['type'] != 'error' && event != 'error') return;
    final details = error is Map ? error : decoded;
    throw AiRequestException(
      details['message']?.toString() ??
          (error is String ? error : 'Invalid response'),
      code: _modelErrorCode(details),
      retryAfter: retryAfter,
    );
  }

  /// 只读取显式配置的服务地址，不根据模型列表猜测协议。
  Future<List<String>> listModels({
    required String baseUrl,
    required String apiKey,
    AiApiProtocol protocol = AiApiProtocol.openAiChatCompletions,
  }) async => (await discoverModelCatalog(
    baseUrl: baseUrl,
    apiKey: apiKey,
    protocol: protocol,
  )).models;

  Future<AiModelCatalog> discoverModelCatalog({
    required String baseUrl,
    required String apiKey,
    AiApiProtocol protocol = AiApiProtocol.openAiChatCompletions,
    void Function(AiRequestRetry)? onRetry,
    void Function()? onRetryEnd,
    Future<void>? abortTrigger,
  }) async {
    final base = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    final gemini = protocol == AiApiProtocol.googleGemini;
    final service = Uri.parse(base);
    final endpoint = Uri.parse('$base/models');
    final request = _beginRequest(abortTrigger);
    final abort = request.future;
    Future<Map<String, dynamic>> fetchPage(String? pageToken) async {
      if (request.isCompleted) throw http.RequestAbortedException(endpoint);
      final uri = gemini
          ? endpoint.replace(
              queryParameters: {'pageSize': '1000', 'pageToken': ?pageToken},
            )
          : endpoint;
      final headerTimeoutAbort = Completer<void>();
      final get =
          http.AbortableRequest(
              'GET',
              uri,
              abortTrigger: Future.any<void>([
                abort,
                headerTimeoutAbort.future,
              ]),
            )
            ..headers.addAll({
              if (gemini)
                'x-goog-api-key': apiKey
              else
                'Authorization': 'Bearer $apiKey',
              'Accept': 'application/json',
              'User-Agent': userAgent,
            });
      final response = await _sendCancellable(
        get,
        abort,
        headerTimeout: _catalogHeaderTimeout,
        onHeaderTimeout: headerTimeoutAbort.complete,
      );
      // An injected transport might not implement AbortableRequest. Cancel the
      // subscription itself on timeout or stop, including midway through a page.
      final buffer = StringBuffer();
      final finished = Completer<void>();
      final subscription = response.stream
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen(
            buffer.write,
            onError: finished.completeError,
            onDone: finished.complete,
            cancelOnError: true,
          );
      try {
        await Future.any<void>([finished.future, abort])
            .timeout(_catalogBodyTimeout);
        if (request.isCompleted) throw http.RequestAbortedException(uri);
      } finally {
        unawaited(
          subscription.cancel().catchError((Object _, StackTrace _) {}),
        );
      }
      final body = buffer.toString();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        Object? error;
        try {
          error = _decode(body)['error'];
        } on AiConfigurationException {
          // Preserve HTTP status even when a gateway returned a non-JSON body.
        }
        throw AiRequestException(
          error is Map && error['message'] is String
              ? error['message'] as String
              : 'HTTP ${response.statusCode}',
          statusCode: response.statusCode,
          retryAfter: _parseRetryAfter(response.headers['retry-after']),
          code: error is Map ? _modelErrorCode(error) : null,
        );
      }
      final decoded = _decode(body);
      _checkError(
        decoded,
        retryAfter: _parseRetryAfter(response.headers['retry-after']),
      );
      return decoded;
    }

    // 整个目录共享重试次数，成功的页不再读取。
    var retries = 0;
    Future<Map<String, dynamic>> page([String? token]) async {
      while (true) {
        try {
          return await ModelRequestScheduler.shared.run(
            service,
            request,
            () => fetchPage(token),
          );
        } catch (error) {
          if (request.isCompleted) rethrow;
          final delay = _retryWait(error, retryDelay, retries);
          if (delay == null) rethrow;
          retries++;
          onRetry?.call(
            AiRequestRetry(retries, error, total: maxRetries, delay: delay),
          );
          await _waitForRetry(delay, abort);
          if (request.isCompleted) throw http.RequestAbortedException(endpoint);
          onRetryEnd?.call();
        }
      }
    }

    final Map<String, dynamic> decoded;
    try {
      if (gemini) {
        final names = <String>{};
        final images = <String, AiImageInput>{};
        final tokens = <String>{};
        String? token;
        do {
          final result = await page(token);
          final data = result['models'];
          if (data is! List) {
            throw const AiConfigurationException(AiProblem.invalidResponse);
          }
          for (final item in data.whereType<Map>()) {
            final methods = item['supportedGenerationMethods'];
            if (methods is List &&
                !methods.contains('generateContent') &&
                !methods.contains('streamGenerateContent')) {
              continue;
            }
            final rawName = item['name'];
            if (rawName is! String) continue;
            final id = rawName.replaceFirst(RegExp(r'^models/'), '').trim();
            if (id.isEmpty) continue;
            names.add(id);
            final imageInput =
                _imageInputDeclaration(item) ??
                (endpoint.host == 'generativelanguage.googleapis.com' &&
                        _geminiVision.hasMatch(id)
                    ? AiImageInput.supported
                    : null);
            if (imageInput != null) images[id] = imageInput;
          }
          final next = result['nextPageToken'];
          if (next == null || next == '') break;
          if (next is! String || !tokens.add(next)) {
            throw const AiConfigurationException(AiProblem.invalidResponse);
          }
          token = next;
        } while (true);
        return AiModelCatalog(
          models: names.toList()..sort(),
          imageInputs: images,
        );
      }
      decoded = await page();
    } finally {
      _activeRequests.remove(request);
      if (!request.isCompleted) request.complete();
    }
    final data = decoded['data'];
    if (data is! List) {
      throw const AiConfigurationException(AiProblem.invalidResponse);
    }
    final models =
        data
            .whereType<Map>()
            .map((item) => item['id'])
            .whereType<String>()
            .map((model) => model.trim())
            .where((model) => model.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    return AiModelCatalog(
      models: models,
      serviceTiers: {
        for (final item in data.whereType<Map>())
          if (item['id'] case final String id)
            if (id.trim().isNotEmpty && item['service_tiers'] is List)
              id.trim(): [
                for (final tier in item['service_tiers'] as List)
                  if (tier is String)
                    tier
                  else if (tier is Map && tier['id'] is String)
                    tier['id'] as String,
              ],
      },
      imageInputs: {
        for (final item in data.whereType<Map>())
          if (item['id'] case final String id)
            if (id.trim().isNotEmpty) id.trim(): ?_imageInputDeclaration(item),
      },
    );
  }

  Future<http.StreamedResponse> _sendCancellable(
    http.BaseRequest request,
    Future<void>? abort, {
    required Duration headerTimeout,
    void Function()? onHeaderTimeout,
  }) async {
    var abandoned = false;
    final sending = _client.send(request).then((response) {
      if (abandoned) {
        unawaited(
          response.stream
              .listen(null)
              .cancel()
              .catchError((Object _, StackTrace _) {}),
        );
        throw http.RequestAbortedException(request.url);
      }
      return response;
    });
    try {
      return await Future.any<http.StreamedResponse>([
        sending,
        if (abort != null)
          abort.then<http.StreamedResponse>(
            (_) => throw http.RequestAbortedException(request.url),
          ),
      ]).timeout(
        headerTimeout,
        onTimeout: () {
          onHeaderTimeout?.call();
          throw TimeoutException(
            'No response headers received.',
            headerTimeout,
          );
        },
      );
    } finally {
      abandoned = true;
    }
  }

  // models.list does not declare image input for every generative model.
  // Use a conservative list for Google's own catalog, never for a proxy.
  static final _geminiVision = RegExp(
    r'^gemini-(?:2\.[05]-(?:pro|flash(?:-lite)?)|3(?:\.\d+)?-(?:pro|flash(?:-lite)?)|4-(?:hydrogen|neon|carbon|argon))(?:-preview|-latest|-\d{3})?$',
  );

  AiImageInput? _imageInputDeclaration(Map model) {
    final architecture = model['architecture'];
    final input =
        model['input_modalities'] ??
        model['inputModalities'] ??
        model['input'] ??
        (architecture is Map ? architecture['input_modalities'] : null);
    if (input is! List ||
        input.isEmpty ||
        input.any((value) => value is! String)) {
      return null;
    }
    final modalities = input.cast<String>().map((value) => value.toLowerCase());
    if (modalities.contains('image')) return AiImageInput.supported;
    if (modalities.contains('text')) return AiImageInput.unsupported;
    return null;
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    for (final abort in _activeRequests) {
      if (!abort.isCompleted) abort.complete();
    }
    if (_ownsTransport) _client.close();
  }

  Map<String, dynamic> _decode(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      // Replaced with a localized UI error by the caller.
    }
    throw const AiConfigurationException(AiProblem.invalidResponse);
  }

  AiTokenUsage? _parseUsage(Object? raw, {bool responses = false}) {
    if (raw is! Map) return null;
    int? tokens(Object? value) => value is int && value >= 0 ? value : null;

    final hit = tokens(raw['prompt_cache_hit_tokens']);
    final miss = tokens(raw['prompt_cache_miss_tokens']);
    final input =
        tokens(raw[responses ? 'input_tokens' : 'prompt_tokens']) ??
        tokens(raw[responses ? 'prompt_tokens' : 'input_tokens']) ??
        (hit != null && miss != null ? hit + miss : null);
    int? cachedIn(Object? details) =>
        details is Map ? tokens(details['cached_tokens']) : null;
    final cached = responses
        ? cachedIn(raw['input_tokens_details']) ??
              hit ??
              cachedIn(raw['prompt_tokens_details'])
        : hit ??
              cachedIn(raw['prompt_tokens_details']) ??
              cachedIn(raw['input_tokens_details']);
    final output = tokens(raw['output_tokens'] ?? raw['completion_tokens']);
    if (input == null && cached == null && output == null) return null;
    return AiTokenUsage(
      inputTokens: input,
      outputTokens: output,
      cachedTokens: cached,
    );
  }
}

class _StreamUsageUnsupported implements Exception {
  const _StreamUsageUnsupported(this.endpoint);

  final ({String baseUrl, String model}) endpoint;
}

/// LineSplitter handles CR, LF and split CRLF after incremental UTF-8 decoding.
final class _SseFrames implements Sink<String> {
  _SseFrames(this.onEvent);
  final void Function(String event, String data) onEvent;
  final _data = <String>[];
  String _event = '';

  @override
  void add(String line) {
    if (line.isEmpty) {
      dispatch();
      return;
    }
    final colon = line.indexOf(':');
    final field = colon < 0 ? line : line.substring(0, colon);
    if (field != 'data' && field != 'event') return;
    var value = colon < 0 ? '' : line.substring(colon + 1);
    if (value.startsWith(' ')) value = value.substring(1);
    if (field == 'data') {
      _data.add(value);
    } else {
      _event = value.trim();
    }
  }

  void dispatch() {
    final event = _event;
    _event = '';
    if (_data.isEmpty) return;
    final data = _data.join('\n');
    _data.clear();
    onEvent(event, data);
  }

  @override
  void close() {}
}
