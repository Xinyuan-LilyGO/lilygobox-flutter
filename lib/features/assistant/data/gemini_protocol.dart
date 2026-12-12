part of 'chat_completion_client.dart';

Map<String, Object?> _geminiRequest(
  AiServiceConfiguration configuration,
  List<Map<String, Object?>> messages,
  List<Map<String, Object?>> tools,
  int? maxTokens,
) {
  final instructions = <String>[];
  final contents = <Map<String, Object?>>[];
  final calls = <String, ({String name, String? id})>{};
  final results = <Map<String, Object?>>[];

  void flushResults() {
    if (results.isEmpty) return;
    contents.add({
      'role': 'user',
      'parts': [...results],
    });
    results.clear();
  }

  for (final message in messages) {
    final role = message['role'];
    final content = message['content'];
    if (role == 'system') {
      if (content is String && content.isNotEmpty) instructions.add(content);
      continue;
    }
    if (role == 'tool') {
      final call = calls[message['tool_call_id']];
      final parts = content is List ? _geminiInputParts(content) : null;
      results.add({
        'functionResponse': {
          'id': ?call?.id,
          'name': call?.name ?? message['name'] ?? 'tool',
          'response': content is Map
              ? content
              : {
                  'result': parts == null
                      ? content ?? ''
                      : parts
                            .map((p) => p['text'])
                            .whereType<String>()
                            .join('\n'),
                },
          if (parts != null && parts.any((p) => !p.containsKey('text')))
            'parts': parts.where((p) => !p.containsKey('text')).toList(),
        },
      });
      continue;
    }
    flushResults();
    if (role == 'user') {
      final parts = _geminiInputParts(content);
      if (parts.isNotEmpty) contents.add({'role': 'user', 'parts': parts});
      continue;
    }
    if (role != 'assistant') continue;
    calls.clear();
    final rawCalls = message['tool_calls'];
    final history = message['response_items'];
    // Gemini Part 没有 OpenAI 的 type 判别字段。整个列表原样回放，
    // 保留签名所在的位置，包括空文本、代码、文件和未来新增的 Part。
    final native =
        history is List &&
        history.isNotEmpty &&
        history.every((p) => p is Map && !p.containsKey('type'));
    final parts = <Map<String, Object?>>[];
    if (native) {
      for (final part in history) {
        parts.add(Map<String, Object?>.from(part as Map));
      }
    } else {
      if (content is String && content.isNotEmpty) parts.add({'text': content});
      if (rawCalls is List) {
        for (final call in rawCalls.whereType<Map>()) {
          final fn = call['function'];
          if (fn is! Map || fn['name'] is! String) continue;
          var args = fn['arguments'];
          if (args is String && args.isNotEmpty) {
            try {
              args = jsonDecode(args);
            } on FormatException {
              args = null;
            }
          }
          parts.add({
            'functionCall': {
              'name': fn['name'],
              'args': args is Map ? args : const {},
            },
          });
        }
      }
    }
    // 仅服务端明确给出的 id 可以回传；旧历史和无 id 的响应只在本地关联。
    var index = 0;
    for (final part in parts) {
      final fn = part['functionCall'];
      if (fn is! Map || fn['name'] is! String) continue;
      final name = fn['name'] as String;
      final id = _geminiCallId(fn);
      final raw = rawCalls is List && index < rawCalls.length
          ? rawCalls[index]
          : null;
      final localId = raw is Map ? raw['id'] : null;
      final ref = (name: name, id: id);
      calls[id ?? 'call_${index}_$name'] = ref;
      if (localId is String) calls[localId] = ref;
      index++;
    }
    if (parts.isNotEmpty) contents.add({'role': 'model', 'parts': parts});
  }
  flushResults();

  final generationConfig = <String, Object?>{
    'maxOutputTokens': ?maxTokens,
    ...AiReasoningCapabilities.forModel(configuration.model).requestParameters(
      configuration.reasoningEffort,
      responses: false,
      gemini: true,
    ),
  };
  final declarations = [
    for (final tool in tools)
      if (tool['function'] case final Map fn)
        {
          'name': fn['name'],
          'description': ?fn['description'],
          if (fn['parameters'] != null)
            'parameters': _sanitizeGeminiSchema(fn['parameters']),
        },
  ];
  return {
    if (instructions.isNotEmpty)
      'systemInstruction': {
        'parts': [
          {'text': instructions.join('\n\n')},
        ],
      },
    'contents': contents,
    ...processingSpeedParameters(
      configuration.model,
      configuration.processingSpeed,
      responses: false,
      gemini: true,
      serviceTiers: configuration.serviceTiers,
    ),
    if (declarations.isNotEmpty)
      'tools': [
        {'functionDeclarations': declarations},
      ],
    if (generationConfig.isNotEmpty) 'generationConfig': generationConfig,
  };
}

String? _geminiCallId(Map call) {
  final id = call['id'];
  return id is String && id.isNotEmpty ? id : null;
}

List<Map<String, Object?>> _geminiInputParts(Object? content) {
  if (content == null) return [];
  if (content is! List) {
    return [
      {'text': content.toString()},
    ];
  }
  final parts = <Map<String, Object?>>[];
  for (final part in content.whereType<Map>()) {
    if (part['text'] is String) {
      parts.add({'text': part['text']});
    } else if (part['fileData'] is Map || part['inlineData'] is Map) {
      parts.add(Map<String, Object?>.from(part));
    } else if (part['type'] == 'image_url') {
      final image = part['image_url'];
      final url = image is Map ? image['url'] : image;
      final uri = url is String ? Uri.tryParse(url) : null;
      final data = uri?.data;
      if (data != null && data.isBase64) {
        parts.add({
          'inlineData': {'mimeType': data.mimeType, 'data': data.contentText},
        });
      } else if (uri != null &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty &&
          (uri.scheme == 'https' || uri.scheme == 'gs')) {
        parts.add({
          'fileData': {'fileUri': url, 'mimeType': ?part['mimeType']},
        });
      } else {
        throw const AiConfigurationException(AiProblem.imageUnsupported);
      }
    }
  }
  return parts;
}

Object? _sanitizeGeminiSchema(Object? value) {
  if (value is List) return value.map(_sanitizeGeminiSchema).toList();
  if (value is! Map) return value;
  final result = <String, Object?>{};
  for (final entry in value.entries) {
    final key = entry.key.toString();
    if (key == 'additionalProperties' || key == r'$schema') continue;
    final field = entry.value;
    if (key == 'type' && field is List) {
      final types = field.whereType<String>().where((t) => t != 'null');
      if (types.length == 1) result['type'] = types.single;
      if (types.length > 1) {
        result['anyOf'] = [
          for (final t in types) {'type': t},
        ];
      }
      if (field.contains('null')) result['nullable'] = true;
    } else if (key == 'properties' && field is Map) {
      result[key] = field.map((k, v) => MapEntry(k, _sanitizeGeminiSchema(v)));
    } else {
      result[key] = _sanitizeGeminiSchema(field);
    }
  }
  return result;
}

/// 一个请求仅生成一个候选；流和完整 JSON 共用同一终态与工具校验路径。
final class _GeminiDecoder {
  _GeminiDecoder({
    required this.onText,
    required this.onReasoning,
    required this.onTools,
    required this.onProgress,
    required this.onUsage,
  });

  final void Function(String) onText;
  final void Function(String) onReasoning;
  final void Function() onTools;
  final void Function() onProgress;
  final void Function(AiTokenUsage?) onUsage;

  final _text = StringBuffer();
  final _reasoning = StringBuffer();
  final _parts = <Map<String, Object?>>[];
  final _calls = <AiToolCall>[];
  final _ids = <String>{};
  String? _reason;
  AiRequestException? _failure;
  AiTokenUsage? _usage;
  int? _candidateTokens;
  int? _thoughtTokens;

  bool get finished => _reason != null || _failure != null;

  void add(Map<String, dynamic> event) => _read(event, stream: true);

  AiCompletion parse(Map<String, dynamic> body) {
    _read(body, stream: false);
    // 部分兼容网关的完整 JSON 文本没有 finishReason；工具必须明确 STOP。
    if (!finished && (_parts.isEmpty || _calls.isNotEmpty)) {
      throw const AiConfigurationException(AiProblem.invalidResponse);
    }
    return finish();
  }

  void _read(Map<String, dynamic> event, {required bool stream}) {
    final metadata = event['usageMetadata'];
    if (metadata is Map) {
      _updateUsage(metadata);
      if (stream) onUsage(_usage);
    }
    final feedback = event['promptFeedback'];
    if (feedback is Map) {
      final reason = feedback['blockReason'];
      if (reason is String &&
          reason.isNotEmpty &&
          reason != 'BLOCK_REASON_UNSPECIFIED') {
        _fail(reason, feedback);
        return;
      }
      if (_blocked(feedback)) {
        _fail('SAFETY', feedback);
        return;
      }
    }
    final candidates = event['candidates'];
    if (candidates is! List || candidates.isEmpty) return;
    final candidate = candidates
        .whereType<Map>()
        .where((c) => (c['index'] ?? 0) == 0)
        .firstOrNull;
    if (candidate == null) return;
    final reason = candidate['finishReason'];
    if (reason is String &&
        reason.isNotEmpty &&
        reason != 'FINISH_REASON_UNSPECIFIED' &&
        reason != 'STOP' &&
        reason != 'MAX_TOKENS' &&
        reason != 'CONTINUATION') {
      _fail(reason, candidate);
      return;
    }
    if (_blocked(candidate)) {
      _fail('SAFETY', candidate);
      return;
    }
    if (finished) return;
    if (reason == 'STOP' ||
        reason == 'MAX_TOKENS' ||
        reason == 'CONTINUATION') {
      _reason = reason as String;
    }
    final content = candidate['content'];
    final parts = content is Map ? content['parts'] : null;
    if (parts is! List) return;
    for (final part in parts.whereType<Map>()) {
      _parts.add(Map<String, Object?>.from(part));
      // 签名、空文本和元数据需要原样回放，但不能让心跳延长空闲超时。
      final text = part['text'];
      if (text is String && text.isNotEmpty) {
        if (stream) onProgress();
        if (part['thought'] == true) {
          _reasoning.write(text);
          if (stream) onReasoning(text);
        } else {
          _text.write(text);
          if (stream) onText(text);
        }
      }
      if (!part.containsKey('functionCall') || part['thought'] == true) {
        continue;
      }
      final call = part['functionCall'];
      if (call is! Map ||
          call['name'] is! String ||
          (call['name'] as String).trim().isEmpty ||
          (call['args'] != null && call['args'] is! Map)) {
        _fail('MALFORMED_FUNCTION_CALL', candidate);
        return;
      }
      final name = call['name'] as String;
      final id = _geminiCallId(call) ?? 'call_${_calls.length}_$name';
      if (!_ids.add(id)) {
        _fail('MALFORMED_FUNCTION_CALL', candidate);
        return;
      }
      if (stream) onProgress();
      _calls.add(
        AiToolCall(
          id: id,
          name: name,
          arguments: Map<String, Object?>.from(
            call['args'] as Map? ?? const {},
          ),
        ),
      );
      if (stream &&
          _calls.length == 1 &&
          (_reason == null || _reason == 'STOP')) {
        onTools();
      }
    }
  }

  static bool _blocked(Map source) {
    final ratings = source['safetyRatings'];
    return ratings is List &&
        ratings.whereType<Map>().any((r) => r['blocked'] == true);
  }

  void _fail(String reason, Map source) {
    final ratings = source['safetyRatings'];
    final details = [
      reason,
      if (source['finishMessage'] case final String message) message,
      if (ratings is List)
        for (final rating in ratings.whereType<Map>())
          if (rating['blocked'] == true && rating['category'] is String)
            rating['category'],
    ];
    _failure ??= AiRequestException(details.join(': '), code: reason);
  }

  void _updateUsage(Map raw) {
    int? count(Object? n) => n is int && n >= 0 ? n : null;
    // SSE 中是累计快照；末尾的局部更新不能清空以前的计数或重复累加。
    final input = count(raw['promptTokenCount']) ?? _usage?.inputTokens;
    final cached =
        count(raw['cachedContentTokenCount']) ?? _usage?.cachedTokens;
    _candidateTokens = count(raw['candidatesTokenCount']) ?? _candidateTokens;
    _thoughtTokens = count(raw['thoughtsTokenCount']) ?? _thoughtTokens;
    final output = _candidateTokens == null && _thoughtTokens == null
        ? null
        : (_candidateTokens ?? 0) + (_thoughtTokens ?? 0);
    if (input == null && cached == null && output == null) return;
    _usage = AiTokenUsage(
      inputTokens: input,
      cachedTokens: cached,
      outputTokens: output,
    );
  }

  AiCompletion finish() {
    if (_failure case final error?) throw error;
    // CONTINUATION 需要另一次携带 continuationToken 的请求，不能当作 STOP。
    if (_reason == 'MAX_TOKENS' || _reason == 'CONTINUATION') {
      throw AiIncompleteResponseException(
        finishReason: _reason == 'MAX_TOKENS' ? 'length' : _reason,
        usage: _usage,
      );
    }
    if (_parts.isEmpty || (_calls.isNotEmpty && _reason != 'STOP')) {
      throw const AiConfigurationException(AiProblem.invalidResponse);
    }
    return AiCompletion(
      text: _text.toString(),
      reasoning: _reasoning.toString(),
      toolCalls: _calls,
      responseItems: _parts,
      usage: _usage,
      finishReason: _reason == 'STOP' ? 'stop' : null,
    );
  }
}
