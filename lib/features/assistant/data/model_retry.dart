part of 'chat_completion_client.dart';

final _retryRandom = math.Random();

String? _modelErrorCode(Map error) =>
    (error['status'] ?? error['code'] ?? error['type'])?.toString();

// Retry-After 可以是秒数或 HTTP 日期。过长的指令由调用方直接结束，不能截短后提前请求。
Duration? _parseRetryAfter(String? value) {
  if (value == null) return null;
  final text = value.trim();
  if (RegExp(r'^[0-9]+$').hasMatch(text)) {
    final seconds = int.tryParse(text);
    if (seconds == null || seconds > 86400) return const Duration(days: 1);
    return Duration(seconds: seconds);
  }
  try {
    final difference = HttpDate.parse(text).difference(DateTime.now().toUtc());
    return difference.isNegative ? Duration.zero : difference;
  } on HttpException {
    return null;
  } on FormatException {
    return null;
  }
}

bool _transientModelFailure(Object error) {
  if (error is http.RequestAbortedException ||
      error is AiIncompleteResponseException) {
    return false;
  }
  if (error is AiRequestException) {
    if (error.isContextLimit) return false;
    final code = error.code?.trim().toLowerCase();
    if (const {
      'insufficient_quota',
      'billing_hard_limit_reached',
      'billing_not_active',
      'insufficient_balance',
      'quota_exhausted',
      'invalid_api_key',
      'model_not_found',
      'invalid_argument',
      'permission_denied',
      'unauthenticated',
      'invalid_request_error',
    }.contains(code)) {
      return false;
    }
    final status = error.statusCode ?? int.tryParse(code ?? '');
    if (status != null) {
      return const {
        408,
        429,
        500,
        502,
        503,
        504,
        520,
        521,
        522,
        523,
        524,
        529,
      }.contains(status);
    }
    // 有些代理在 HTTP 200 的 SSE 帧或响应正文中才报告临时故障。
    return const {
      'server_error',
      'internal',
      'internal_error',
      'overloaded_error',
      'rate_limit_exceeded',
      'rate_limit_error',
      'unavailable',
      'service_unavailable',
      'model_unavailable',
      'deadline_exceeded',
      'resource_exhausted',
    }.contains(code);
  }
  return switch (error) {
    TimeoutException() ||
    SocketException() ||
    http.ClientException() ||
    AiConfigurationException(
      problem: AiProblem.connection || AiProblem.streamInterrupted,
    ) => true,
    _ => false,
  };
}

/// 仅在可安全重放时调用。每次请求独立计数，封顶后仍保留抖动以错开并发智能体。
Duration? _retryWait(Object error, Duration initial, int attempt) {
  if (!_transientModelFailure(error)) return null;
  final server = error is AiRequestException ? error.retryAfter : null;
  if (server != null && server > const Duration(minutes: 5)) return null;
  final ceiling = math.min(
    (initial * (1 << attempt)).inMicroseconds,
    const Duration(seconds: 30).inMicroseconds,
  );
  final local = Duration(
    microseconds: ceiling - _retryRandom.nextInt(ceiling ~/ 5 + 1),
  );
  return server != null && server > local ? server : local;
}

Future<void> _waitForRetry(Duration delay, Future<void> abort) async {
  final waiting = Completer<void>();
  final timer = Timer(delay, () => waiting.complete());
  try {
    await Future.any<void>([waiting.future, abort]);
  } finally {
    timer.cancel();
  }
}
