/*
 * @Description: 将 AI 配置与请求错误映射为当前语言的可恢复提示。
 */

import 'dart:async';
import 'dart:io' show SocketException;

import 'package:http/http.dart' as http;

import '../../../../generated/l10n/app_localizations.dart';
import '../../data/chat_completion_client.dart';
import '../../domain/command_policy.dart';
import '../../domain/models.dart';
import '../../domain/web_failure.dart';
import 'command_policy_text.dart';

bool _queueTimedOut(String message) {
  final text = message.toLowerCase();
  return text.contains('等待可用容量已达到排队时限') ||
      (text.contains('capacity') &&
          text.contains('queue') &&
          (text.contains('timed out') ||
              text.contains('timeout') ||
              text.contains('time limit')));
}

String aiErrorText(AppLocalizations l10n, Object error) => switch (error) {
  AiCommandPolicyFailure(:final problem) => aiCommandPolicyFailureText(
    l10n,
    problem,
  ),
  AiCompactionException(:final issue) => aiCompactionIssueText(l10n, issue),
  AiConfigurationException(:final problem) => switch (problem) {
    AiProblem.invalidAddress => l10n.aiInvalidAddress,
    AiProblem.nameRequired => l10n.aiNameRequired,
    AiProblem.modelsRequired => l10n.aiModelsRequired,
    AiProblem.keyRequired => l10n.aiKeyRequired,
    AiProblem.storage => l10n.aiStorageError,
    AiProblem.noService => l10n.aiNoServices,
    AiProblem.busy => l10n.aiServiceBusy,
    AiProblem.invalidResponse => l10n.aiInvalidResponse,
    AiProblem.request => l10n.aiRequestFailed,
    AiProblem.contextCompaction => l10n.agentStorageCompactFailed,
    AiProblem.timeout => l10n.aiRequestTimeout,
    AiProblem.connection => l10n.aiModelConnectionInterrupted,
    AiProblem.streamInterrupted => l10n.aiModelStreamInterrupted,
    AiProblem.tls => l10n.aiWebTls,
    AiProblem.imageUnsupported => l10n.aiImageUnsupported,
  },
  AiWebFailure(:final problem, :final statusCode) => switch (problem) {
    AiWebProblem.invalidUrl => l10n.aiWebInvalidUrl,
    AiWebProblem.unsupportedScheme => l10n.aiWebUnsupportedScheme,
    AiWebProblem.unsupportedPort => l10n.aiWebUnsupportedPort,
    AiWebProblem.credentialsNotAllowed => l10n.aiWebCredentialsNotAllowed,
    AiWebProblem.blockedAddress => l10n.aiWebBlockedAddress,
    AiWebProblem.dns => l10n.aiWebDns,
    AiWebProblem.connection => l10n.aiWebConnection,
    AiWebProblem.timeout => l10n.aiWebTimeout,
    AiWebProblem.tls => l10n.aiWebTls,
    AiWebProblem.httpStatus => switch (statusCode) {
      401 => l10n.aiWebUnauthorized,
      403 => l10n.aiWebForbidden,
      404 => l10n.aiWebNotFound,
      429 => l10n.aiWebRateLimited,
      final code? when code >= 500 => l10n.aiWebServerError(code),
      _ => l10n.aiWebHttpStatus(statusCode ?? 0),
    },
    AiWebProblem.invalidRedirect => l10n.aiWebInvalidRedirect,
    AiWebProblem.redirectLoop => l10n.aiWebRedirectLoop,
    AiWebProblem.tooManyRedirects => l10n.aiWebTooManyRedirects,
    AiWebProblem.contentType => l10n.aiWebContentType,
    AiWebProblem.encoding => l10n.aiWebEncoding,
    AiWebProblem.tooLarge => l10n.aiWebTooLarge,
    AiWebProblem.emptyContent => l10n.aiWebEmptyContent,
    AiWebProblem.cancelled => l10n.aiWebCancelled,
  },
  TimeoutException() => l10n.aiRequestTimeout,
  AiRequestException(code: 'tools_require_responses') =>
    l10n.aiToolsRequireResponses,
  // 服务端错误保留原文；本地错误始终使用本地化消息。
  AiRequestException(:final message, :final statusCode, :final retryStop) => [
    if (_queueTimedOut(message))
      l10n.aiQueueTimeout
    else if (statusCode == null || message == 'HTTP $statusCode')
      message
    else
      'HTTP $statusCode: $message',
    if (retryStop == AiRetryStop.output) l10n.aiRetryStopOutput,
    if (retryStop == AiRetryStop.limit) l10n.aiRetryStopLimit,
  ].join('\n'),
  http.RequestAbortedException() => l10n.aiResponseStopped,
  http.ClientException() => l10n.aiModelConnectionInterrupted,
  _ => l10n.aiRequestFailed,
};

// 自动重试已经在进行，不提示用户再手动重试；最终失败仍使用完整的恢复建议。
String aiRetryReason(AppLocalizations l10n, Object error) => switch (error) {
  TimeoutException() ||
  AiConfigurationException(problem: AiProblem.timeout) => l10n.aiRetryTimeout,
  AiConfigurationException(problem: AiProblem.connection) ||
  SocketException() ||
  http.ClientException() => l10n.aiRetryConnection,
  AiRequestException(:final message) when _queueTimedOut(message) =>
    l10n.aiRetryQueueTimeout,
  _ => aiErrorText(l10n, error),
};

String aiCompactionIssueText(AppLocalizations l10n, AiCompactionIssue issue) =>
    switch (issue) {
      AiCompactionIssue.outputLimit => l10n.aiCompactionOutputLimitReached,
      AiCompactionIssue.reasoningOnly => l10n.aiCompactionReasoningOnly,
      AiCompactionIssue.emptySummary => l10n.aiCompactionEmptySummary,
      AiCompactionIssue.unexpectedToolCall =>
        l10n.aiCompactionUnexpectedToolCall,
      AiCompactionIssue.filtered => l10n.aiCompactionFiltered,
      AiCompactionIssue.noTokenSavings => l10n.aiCompactionNoTokenSavings,
    };

String aiCompactionFailureText(AppLocalizations l10n, AiProcessingStep step) {
  final args = step.arguments;
  final issue = switch (args['providerCode']) {
    'max_output_tokens' => AiCompactionIssue.outputLimit,
    'content_filter' => AiCompactionIssue.filtered,
    _ =>
      AiCompactionIssue.values
          .where((issue) => issue.name == args['compactionIssue'])
          .firstOrNull,
  };
  if (issue != null) return aiCompactionIssueText(l10n, issue);
  final problem = AiProblem.values
      .where((problem) => problem.name == args['requestProblem'])
      .firstOrNull;
  if (problem != null) {
    return aiErrorText(l10n, AiConfigurationException(problem));
  }
  return step.output.isEmpty ? l10n.aiCompactionNoRecordedReason : step.output;
}
