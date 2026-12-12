part of 'chat_completion_client.dart';

/// OpenAI / DeepSeek Chat Completions. We request a single choice. A choice
/// may finish before a separate usage-only chunk and the transport sentinel.
final class _ChatDecoder {
  _ChatDecoder({
    required this.onText,
    required this.onReasoning,
    required this.onTools,
    required this.onProgress,
    required this.onUsage,
    required this.parseUsage,
  });

  final void Function(String) onText;
  final void Function(String) onReasoning;
  final void Function() onTools;
  final void Function() onProgress;
  final void Function(AiTokenUsage?) onUsage;
  final AiTokenUsage? Function(Object?) parseUsage;
  final _text = StringBuffer();
  final _reasoning = StringBuffer();
  final _calls = <int, _ChatCall>{};
  AiTokenUsage? _usage;
  String? _reason;
  bool get finished => _reason != null;

  void add(Map<String, dynamic> event) => _read(event, streaming: true);

  AiCompletion parse(Map<String, dynamic> body) {
    _read(body, streaming: false);
    return finish(trimText: true);
  }

  void _read(Map<String, dynamic> body, {required bool streaming}) {
    _usage = parseUsage(body['usage']) ?? _usage;
    if (streaming) onUsage(_usage);
    if (finished) return;
    final choices = body['choices'];
    final choice = choices is List
        ? choices
              .whereType<Map>()
              .where((c) => (c['index'] ?? 0) == 0)
              .firstOrNull
        : null;
    if (choice == null) {
      if (streaming && choices is List) return;
      throw const AiConfigurationException(AiProblem.invalidResponse);
    }
    if (choice['finish_reason'] case final String reason
        when reason.isNotEmpty) {
      _reason = reason;
    }
    final message = choice[streaming ? 'delta' : 'message'];
    if (message is! Map) {
      if (streaming && message == null) return;
      throw const AiConfigurationException(AiProblem.invalidResponse);
    }
    final reasoning = message['reasoning_content'] ?? message['reasoning'];
    if (reasoning is String && reasoning.isNotEmpty) {
      _reasoning.write(reasoning);
      if (streaming) {
        onProgress();
        onReasoning(reasoning);
      }
    }
    for (final text in [message['content'], message['refusal']]) {
      if (text is! String || text.isEmpty) continue;
      _text.write(text);
      if (streaming) {
        onProgress();
        onText(text);
      }
    }
    final tools = message['tool_calls'];
    final legacy = message['function_call'];
    if (tools != null && tools is! List || legacy != null && legacy is! Map) {
      throw const AiConfigurationException(AiProblem.invalidResponse);
    }
    if (legacy is Map) {
      if (tools is List && tools.isNotEmpty) {
        throw const AiConfigurationException(AiProblem.invalidResponse);
      }
      _append(0, 'legacy_call_0', legacy, streaming: streaming);
    } else if (tools is List) {
      for (final (position, tool) in tools.indexed) {
        if (tool is! Map || (tool['type'] ?? 'function') != 'function') {
          throw const AiConfigurationException(AiProblem.invalidResponse);
        }
        final index = streaming ? tool['index'] : position;
        if (index is! int || index < 0) {
          throw const AiConfigurationException(AiProblem.invalidResponse);
        }
        _append(index, tool['id'], tool['function'], streaming: streaming);
      }
    }
  }

  void _append(
    int index,
    Object? id,
    Object? function, {
    required bool streaming,
  }) {
    final call = _calls.putIfAbsent(index, _ChatCall.new);
    final progress = call.append(id, function);
    if (streaming && progress) {
      onProgress();
      if (_calls.length == 1 && !call.announced) onTools();
      call.announced = true;
    }
  }

  AiCompletion finish({bool trimText = false}) {
    // An apparently valid JSON prefix is not an executable call when the
    // service stopped for length, filtering, resource exhaustion or abort.
    if (_reason != null &&
        !const {'stop', 'tool_calls', 'function_call'}.contains(_reason)) {
      throw AiIncompleteResponseException(finishReason: _reason, usage: _usage);
    }
    if ((_reason == 'tool_calls' || _reason == 'function_call') &&
        _calls.isEmpty) {
      throw const AiConfigurationException(AiProblem.invalidResponse);
    }
    final calls = <AiToolCall>[];
    final ids = <String>{};
    for (var index = 0; index < _calls.length; index++) {
      final call = _calls[index]?.build();
      if (call == null || !ids.add(call.id)) {
        throw const AiConfigurationException(AiProblem.invalidResponse);
      }
      calls.add(call);
    }
    return AiCompletion(
      text: trimText ? _text.toString().trim() : _text.toString(),
      reasoning: _reasoning.toString(),
      toolCalls: calls,
      usage: _usage,
      finishReason: _reason,
    );
  }
}

final class _ChatCall {
  String? _id;
  String? _name;
  final _arguments = StringBuffer();
  bool announced = false;

  bool append(Object? id, Object? function) {
    var progress = false;
    if (id != null && id != '') {
      if (id is! String || (_id != null && _id != id)) {
        throw const AiConfigurationException(AiProblem.invalidResponse);
      }
      progress = _id == null;
      _id = id;
    }
    if (function == null) return progress;
    if (function is! Map) {
      throw const AiConfigurationException(AiProblem.invalidResponse);
    }
    final name = function['name'];
    if (name != null && name != '') {
      if (name is! String || (_name != null && _name != name)) {
        throw const AiConfigurationException(AiProblem.invalidResponse);
      }
      progress = progress || _name == null;
      _name = name;
    }
    final arguments = function['arguments'];
    if (arguments != null && arguments is! String) {
      throw const AiConfigurationException(AiProblem.invalidResponse);
    }
    if (arguments is String && arguments.isNotEmpty) {
      _arguments.write(arguments);
      progress = true;
    }
    return progress;
  }

  AiToolCall build() {
    final name = _name;
    final id = _id;
    if (name == null ||
        name.trim().isEmpty ||
        id == null ||
        id.trim().isEmpty) {
      throw const AiConfigurationException(AiProblem.invalidResponse);
    }
    try {
      final arguments = jsonDecode(_arguments.toString());
      if (arguments is Map<String, dynamic>) {
        return AiToolCall(id: id, name: name, arguments: arguments);
      }
    } on FormatException {
      // Never execute a subset of a malformed batch of parallel calls.
    }
    throw const AiConfigurationException(AiProblem.invalidResponse);
  }
}
