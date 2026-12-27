/*
 * @Description: 定义 AI 服务配置、会话消息与待确认的设置操作。
 */

import 'dart:typed_data';

import 'reasoning.dart';
import 'web_failure.dart';

class AiImageAttachment {
  const AiImageAttachment({
    required this.name,
    required this.bytes,
    required this.mimeType,
    this.mediaFile,
  });

  final String name;
  final Uint8List bytes;
  final String mimeType;

  /// 当图片已持久化在本地媒体目录（`data/media/images/`）时保存其裸文件名；
  /// 序列化会话时仅写入此引用，不重复写入 base64 字节。
  final String? mediaFile;

  bool get isStoredLocally => mediaFile != null && mediaFile!.isNotEmpty;
}

enum AiApiProtocol { openAiChatCompletions, openAiResponses, googleGemini }

typedef AiModelSelection = ({
  String serviceId,
  String model,
  AiReasoningEffort? reasoningEffort,
  AiProcessingSpeed? processingSpeed,
});
typedef AiAuxiliaryModels = ({
  AiModelSelection? approval,
  AiModelSelection? compaction,
  AiModelSelection? memory,
});

/// 未声明不等于不支持；第三方模型不根据名称猜测图片能力。
enum AiImageInput { unknown, supported, unsupported }

class AiModelCatalog {
  AiModelCatalog({
    required List<String> models,
    required Map<String, AiImageInput> imageInputs,
    Map<String, List<String>> serviceTiers = const {},
  }) : models = List.unmodifiable(models),
       imageInputs = Map.unmodifiable(imageInputs),
       serviceTiers = Map.unmodifiable({
         for (final entry in serviceTiers.entries)
           entry.key: List<String>.unmodifiable(entry.value),
       });
  final List<String> models;
  final Map<String, List<String>> serviceTiers;
  final Map<String, AiImageInput> imageInputs;
}

/// 显式选择官方预设；已有服务不会因域名相同而自动切换类型。
enum AiServicePreset {
  custom,
  deepSeek,
  openAi,
  googleGemini;

  String? get baseUrl => switch (this) {
    custom => null,
    deepSeek => 'https://api.deepseek.com',
    openAi => 'https://api.openai.com/v1',
    googleGemini => 'https://generativelanguage.googleapis.com/v1beta',
  };

  AiApiProtocol? get protocol => switch (this) {
    custom => null,
    deepSeek => AiApiProtocol.openAiChatCompletions,
    openAi => AiApiProtocol.openAiResponses,
    googleGemini => AiApiProtocol.googleGemini,
  };
}

class AiServiceConfiguration {
  const AiServiceConfiguration({
    this.serviceId,
    this.protocol = AiApiProtocol.openAiChatCompletions,
    this.baseUrl = '',
    this.model = '',
    this.reasoningEffort,
    this.processingSpeed = AiProcessingSpeed.standard,
    this.serviceTiers,
    this.maxConcurrency,
    this.rpmLimit,
  });

  final String? serviceId;
  final AiApiProtocol protocol;
  final String baseUrl;
  final String model;
  final AiReasoningEffort? reasoningEffort;
  final AiProcessingSpeed processingSpeed;
  final List<String>? serviceTiers;
  final int? maxConcurrency;
  final int? rpmLimit;

  AiReasoningEffort? get effectiveReasoningEffort =>
      AiReasoningCapabilities.forModel(model).supportedEffort(reasoningEffort);

  AiProcessingSpeed? get effectiveProcessingSpeed => processingSpeedsForModel(
    model,
    responses: protocol == AiApiProtocol.openAiResponses,
    gemini: protocol == AiApiProtocol.googleGemini,
    serviceTiers: serviceTiers,
  ).contains(processingSpeed) ? processingSpeed : null;

  AiServiceConfiguration copyWith({
    String? serviceId,
    AiApiProtocol? protocol,
    String? baseUrl,
    String? model,
    AiReasoningEffort? reasoningEffort,
    AiProcessingSpeed? processingSpeed,
    List<String>? serviceTiers,
    int? maxConcurrency,
    int? rpmLimit,
  }) => AiServiceConfiguration(
    serviceId: serviceId ?? this.serviceId,
    protocol: protocol ?? this.protocol,
    baseUrl: baseUrl ?? this.baseUrl,
    model: model ?? this.model,
    reasoningEffort: reasoningEffort ?? this.reasoningEffort,
    processingSpeed: processingSpeed ?? this.processingSpeed,
    serviceTiers: serviceTiers ?? this.serviceTiers,
    maxConcurrency: maxConcurrency ?? this.maxConcurrency,
    rpmLimit: rpmLimit ?? this.rpmLimit,
  );
}

/// 已确认保存的模型服务，模型标识由服务端发现或用户手动填写。
class AiModelService {
  static const int maxLimitValue = 1000000;

  static int? parseOptionalLimit(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final parsed = int.tryParse(trimmed);
    if (parsed == null || parsed < 1 || parsed > maxLimitValue) return null;
    return parsed;
  }

  static int? _validateLimit(int? value, String name) {
    if (value == null) return null;
    if (value < 1 || value > maxLimitValue) {
      throw RangeError.range(value, 1, maxLimitValue, name);
    }
    return value;
  }

  static int? _readLimit(Object? value) {
    if (value == null) return null;
    if (value is! int || value < 1 || value > maxLimitValue) {
      throw const FormatException('Invalid AI service rate limit.');
    }
    return value;
  }

  AiModelService({
    required this.id,
    required this.name,
    required this.protocol,
    required this.baseUrl,
    required List<String> models,
    this.preset = AiServicePreset.custom,
    Map<String, AiImageInput> imageInputs = const {},
    Map<String, List<String>> serviceTiers = const {},
    int? maxConcurrency,
    int? rpmLimit,
  }) : models = List.unmodifiable(models),
       serviceTiers = Map.unmodifiable({
         for (final model in models)
           if (serviceTiers.containsKey(model))
             model: List<String>.unmodifiable(serviceTiers[model]!),
       }),
       imageInputs = Map.unmodifiable({
         for (final model in models)
           if (imageInputs.containsKey(model)) model: imageInputs[model]!,
       }),
       maxConcurrency = _validateLimit(maxConcurrency, 'maxConcurrency'),
       rpmLimit = _validateLimit(rpmLimit, 'rpmLimit');

  final String id;
  final String name;
  final AiApiProtocol protocol;
  final String baseUrl;
  final List<String> models;
  final AiServicePreset preset;
  final Map<String, List<String>> serviceTiers;
  final Map<String, AiImageInput> imageInputs;

  /// 服务级最大并发请求数；为空表示不额外限制（沿用调度器自适应策略）。
  final int? maxConcurrency;

  /// 服务级每分钟请求数（RPM）上限；为空表示不限制。
  final int? rpmLimit;

  AiImageInput imageInputFor(String model) =>
      imageInputs[model] ?? AiImageInput.unknown;

  String get host => Uri.parse(baseUrl).authority;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'protocol': protocol.name,
    'baseUrl': baseUrl,
    'models': models,
    'preset': preset.name,
    'serviceTiers': serviceTiers,
    'discoveredImageInputs': {
      for (final entry in imageInputs.entries) entry.key: entry.value.name,
    },
    'maxConcurrency': ?maxConcurrency,
    'rpmLimit': ?rpmLimit,
  };

  factory AiModelService.fromJson(Map<String, dynamic> json) {
    final protocolName = json['protocol'] as String?;
    final protocol = switch (protocolName) {
      'openAiResponses' => AiApiProtocol.openAiResponses,
      'openAiChatCompletions' => AiApiProtocol.openAiChatCompletions,
      'googleGemini' => AiApiProtocol.googleGemini,
      _ => throw const FormatException('Unknown AI API protocol.'),
    };
    return AiModelService(
      id: json['id'] as String,
      name: json['name'] as String,
      protocol: protocol,
      baseUrl: json['baseUrl'] as String,
      models: (json['models'] as List).cast<String>(),
      serviceTiers: {
        if (json['serviceTiers'] case final Map entries)
          for (final entry in entries.entries)
            if (entry.key is String &&
                entry.value is List &&
                (entry.value as List).every((value) => value is String))
              entry.key as String: (entry.value as List).cast<String>(),
      },
      imageInputs: {
        if (json['discoveredImageInputs'] case final Map entries)
          for (final entry in entries.entries)
            if (entry.key is String)
              entry.key as String: AiImageInput.values.firstWhere(
                (value) => value.name == entry.value,
                orElse: () => AiImageInput.unknown,
              ),
      },
      preset: AiServicePreset.values.firstWhere(
        (preset) => preset.name == json['preset'],
        orElse: () => AiServicePreset.custom,
      ),
      maxConcurrency: _readLimit(json['maxConcurrency']),
      rpmLimit: _readLimit(json['rpmLimit']),
    );
  }
}

enum AiProblem {
  invalidAddress,
  nameRequired,
  modelsRequired,
  keyRequired,
  storage,
  noService,
  busy,
  invalidResponse,
  request,
  contextCompaction,
  timeout,
  connection,
  streamInterrupted,
  tls,
  imageUnsupported,
}

class AiConfigurationException implements Exception {
  const AiConfigurationException(this.problem);
  final AiProblem problem;
}

enum AiCompactionIssue {
  outputLimit,
  reasoningOnly,
  emptySummary,
  unexpectedToolCall,
  filtered,
  noTokenSavings,
}

class AiCompactionException implements Exception {
  const AiCompactionException(
    this.issue, {
    this.outputTokens,
    this.outputLimit,
    this.finishReason,
  });

  final AiCompactionIssue issue;
  final int? outputTokens;
  final int? outputLimit;
  final String? finishReason;

  @override
  String toString() => issue.name;
}

enum AiResponseStatus {
  connecting,
  awaitingReply,
  thinking,
  streaming,
  preparingTools,
  executingTools,
  accessingWeb,
  awaitingApproval,
  manualApprovalGranted,
  manualApprovalDenied,
  manualApprovalCancelled,
  manualApprovalTimedOut,
  customApprovalGranted,
  customApprovalNotGranted,
  reviewingPermission,
  permissionReviewApproved,
  permissionReviewDenied,
  permissionReviewFailed,
  permissionReviewSkipped,
  permissionReviewCancelled,
  awaitingUserInput,
  retrying,
  completed,
  failed,
  stopped,
}

class AiRequestRetry {
  const AiRequestRetry(this.attempt, this.error, {this.total, this.delay});
  final int attempt;
  final Object error;
  final int? total;
  final Duration? delay;

  int remainingSeconds(Duration elapsedSinceRetry) {
    final remaining = (delay ?? Duration.zero) - elapsedSinceRetry;
    return remaining > Duration.zero
        ? (remaining.inMicroseconds + Duration.microsecondsPerSecond - 1) ~/
              Duration.microsecondsPerSecond
        : 0;
  }
}

enum AiProcessEventType { status, reasoning, action, retry }

class AiProcessEvent {
  const AiProcessEvent({
    required this.type,
    required this.elapsed,
    this.status,
    this.toolName,
    this.operationId,
    this.toolArguments,
    this.model,
    this.reasoningEffort,
    this.processingSpeed,
    this.text = '',
    this.action,
    this.retry,
  });

  final AiProcessEventType type;
  final Duration elapsed;
  final AiResponseStatus? status;
  final String? toolName;
  final String? operationId;
  final Map<String, Object?>? toolArguments;
  final String? model;
  final AiReasoningEffort? reasoningEffort;
  final AiProcessingSpeed? processingSpeed;
  final String text;
  final AiProcessingStep? action;
  final AiRequestRetry? retry;
}

class AiMessage {
  const AiMessage({
    required this.id,
    required this.role,
    required this.content,
    this.continuesReply = false,
    this.isRoleplayOpening = false,
    this.createdAt,
    this.finishedAt,
    this.toolName,
    this.toolArguments,
    this.toolDecision,
    this.elapsed,
    this.flowInputId,
    this.previousReplyId,
    this.nextReplyId,
    this.flowElapsed,
    this.flowWallElapsed,
    this.model,
    this.reasoningEffort,
    this.processingSpeed,
    this.protocol,
    this.processingSteps = const [],
    this.status,
    this.interrupted = false,
    this.requestError,
    this.retries = const [],
    this.processEvents = const [],
    this.attachments = const [],
  });

  final String id;
  final String role;
  final String content;
  final bool continuesReply;
  final bool isRoleplayOpening;
  final DateTime? createdAt;
  final DateTime? finishedAt;
  final String? toolName;
  final Map<String, Object?>? toolArguments;
  final bool? toolDecision;
  final Duration? elapsed;

  /// 同一任务的原始输入与相邻回复段；历史消息可能没有关联信息。
  final String? flowInputId;
  final String? previousReplyId;
  final String? nextReplyId;

  /// 各段累计执行时间，不含任务暂挂期间。
  final Duration? flowElapsed;

  /// 从任务开始至当前段的实际经过时间，包含暂挂期间。
  final Duration? flowWallElapsed;

  final String? model;
  final AiReasoningEffort? reasoningEffort;
  final AiProcessingSpeed? processingSpeed;
  final AiApiProtocol? protocol;
  final List<AiProcessingStep> processingSteps;
  final AiResponseStatus? status;
  final bool interrupted;
  final Object? requestError;
  final List<AiRequestRetry> retries;
  final List<AiProcessEvent> processEvents;
  final List<AiImageAttachment> attachments;

  AiMessage copyWith({
    DateTime? createdAt,
    DateTime? finishedAt,
    bool clearFinishedAt = false,
    String? content,
    Map<String, Object?>? toolArguments,
    bool? toolDecision,
    Duration? elapsed,
    String? flowInputId,
    String? previousReplyId,
    String? nextReplyId,
    Duration? flowElapsed,
    Duration? flowWallElapsed,
    String? model,
    AiReasoningEffort? reasoningEffort,
    AiProcessingSpeed? processingSpeed,
    bool clearProcessingSpeed = false,
    AiApiProtocol? protocol,
    List<AiProcessingStep>? processingSteps,
    AiResponseStatus? status,
    Object? requestError,
    List<AiRequestRetry>? retries,
    List<AiProcessEvent>? processEvents,
    List<AiImageAttachment>? attachments,
  }) => AiMessage(
    id: id,
    role: role,
    createdAt: createdAt ?? this.createdAt,
    finishedAt: clearFinishedAt ? null : finishedAt ?? this.finishedAt,
    content: content ?? this.content,
    continuesReply: continuesReply,
    isRoleplayOpening: isRoleplayOpening,
    toolName: toolName,
    toolArguments: toolArguments ?? this.toolArguments,
    toolDecision: toolDecision ?? this.toolDecision,
    elapsed: elapsed ?? this.elapsed,
    flowInputId: flowInputId ?? this.flowInputId,
    previousReplyId: previousReplyId ?? this.previousReplyId,
    nextReplyId: nextReplyId ?? this.nextReplyId,
    flowElapsed: flowElapsed ?? this.flowElapsed,
    flowWallElapsed: flowWallElapsed ?? this.flowWallElapsed,
    model: model ?? this.model,
    reasoningEffort: reasoningEffort ?? this.reasoningEffort,
    processingSpeed: clearProcessingSpeed ? null : processingSpeed ?? this.processingSpeed,
    protocol: protocol ?? this.protocol,
    processingSteps: processingSteps ?? this.processingSteps,
    status: status ?? this.status,
    interrupted: interrupted,
    requestError: requestError ?? this.requestError,
    retries: retries ?? this.retries,
    processEvents: processEvents ?? this.processEvents,
    attachments: attachments ?? this.attachments,
  );
}

class AiProcessingStep {
  AiProcessingStep({
    required this.name,
    required Map<String, Object?> arguments,
    required this.succeeded,
    this.webFailure,
    this.output = '',
  }) : arguments = Map.unmodifiable(arguments);

  final String name;
  final Map<String, Object?> arguments;
  final bool succeeded;
  final AiWebFailure? webFailure;
  final String output;
}

class AiToolCall {
  const AiToolCall({
    required this.id,
    required this.name,
    required this.arguments,
  });

  final String id;
  final String name;
  final Map<String, Object?> arguments;
}

class AiCompletion {
  const AiCompletion({
    required this.text,
    required this.toolCalls,
    this.responseItems = const [],
    this.reasoning = '',
    this.usage,
    this.streamedOutputDuration = Duration.zero,
    this.streamedOutputChunks = 0,
    this.finishReason,
  });

  final String text;
  final List<AiToolCall> toolCalls;
  final List<Map<String, Object?>> responseItems;
  final String reasoning;
  final AiTokenUsage? usage;
  final Duration streamedOutputDuration;
  final int streamedOutputChunks;
  final String? finishReason;
}

class AiTokenUsage {
  const AiTokenUsage({this.inputTokens, this.outputTokens, this.cachedTokens});

  final int? inputTokens;
  final int? outputTokens;
  final int? cachedTokens;

  int? get uncachedTokens {
    final input = inputTokens;
    final cached = cachedTokens;
    return input == null || cached == null || cached > input
        ? null
        : input - cached;
  }

  double? get cacheHitRatio {
    final input = inputTokens;
    return input == null || input == 0 || uncachedTokens == null
        ? null
        : cachedTokens! / input;
  }
}
