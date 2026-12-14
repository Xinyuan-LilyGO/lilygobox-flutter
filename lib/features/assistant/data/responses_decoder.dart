part of 'chat_completion_client.dart';

/// Decodes one Responses request. Transport framing, EOF and cancellation are
/// handled by the caller. Item/part done events are snapshots, not permission
/// to execute a tool or terminate the HTTP request.
final class _ResponsesDecoder {
  _ResponsesDecoder({
    required this.onText,
    required this.onReasoning,
    required this.onTools,
    required this.onProgress,
    required this.parseUsage,
    required this.retryAfter,
  });

  final Duration? retryAfter;
  final void Function(String) onText, onReasoning;
  final void Function() onTools, onProgress;
  final AiTokenUsage? Function(Object?) parseUsage;

  final _indexed = <int, _ResponseItemState>{};
  final _identified = <String, _ResponseItemState>{};
  final _states = <_ResponseItemState>[];
  final _text = StringBuffer(), _reasoning = StringBuffer();

  static Never _invalid() =>
      throw const AiConfigurationException(AiProblem.invalidResponse);

  void _check(Map response, [String? eventStatus]) {
    final error = response['error'];
    if (error != null) {
      if (error is! Map) _invalid();
      final code = _modelErrorCode(error);
      throw AiRequestException(
        error['message']?.toString() ?? code ?? 'Response failed',
        code: code,
        retryAfter: retryAfter,
      );
    }
    for (final status in [eventStatus, response['status']]) {
      if (status == null || status == 'completed') continue;
      if (status == 'incomplete') {
        throw AiIncompleteResponseException(
          finishReason: switch (response['incomplete_details']) {
            {'reason': final String reason} => reason,
            _ => 'incomplete',
          },
          usage: parseUsage(response['usage']),
        );
      }
      if (status == 'failed' || status == 'cancelled') {
        throw AiRequestException('Response $status', code: status.toString());
      }
      _invalid(); // e.g. a queued/in_progress object is not a completion.
    }
  }

  static String? _partText(String kind, Map part) {
    final value = switch (kind) {
      'refusal' => part['refusal'],
      'reasoning_text' => part['text'] ?? part['reasoning_text'],
      _ => part['text'],
    };
    return value is String ? value : null;
  }

  static bool _isReasoning(String kind) =>
      kind == 'summary_text' || kind == 'reasoning_text';

  static Iterable<(int, String, String)> _itemParts(Map item) sync* {
    final reasoning = item['type'] == 'reasoning';
    if (!reasoning && item['type'] != 'message') return;
    for (final field in [if (reasoning) 'summary', 'content']) {
      final parts = item[field];
      if (parts is! List) continue;
      for (var i = 0; i < parts.length; i++) {
        final part = parts[i];
        if (part is! Map) continue;
        final kind =
            part['type'] ?? (field == 'summary' ? 'summary_text' : null);
        if (kind is! String) continue;
        if (reasoning
            ? !_isReasoning(kind)
            : kind != 'output_text' && kind != 'refusal') {
          continue;
        }
        final text = _partText(kind, part);
        if (text != null) yield (i, kind, text);
      }
    }
  }

  AiCompletion parse(Map<String, dynamic> response) {
    _check(response);
    final output = response['output'];
    if (output is! List) _invalid();
    final text = StringBuffer(), reasoning = StringBuffer();
    final calls = <AiToolCall>[], items = <Map<String, Object?>>[];
    final callIds = <String>{};
    for (final item in output) {
      if (item is! Map<String, dynamic>) _invalid();
      _check(item);
      items.add(
        Map<String, Object?>.of(item),
      ); // Keep phase, IDs, encrypted content, etc. for replay.
      for (final (_, kind, value) in _itemParts(item)) {
        (_isReasoning(kind) ? reasoning : text).write(value);
      }
      if (item['type'] != 'function_call') continue;
      final name = item['name'], id = item['call_id'];
      if (name is! String ||
          name.trim().isEmpty ||
          id is! String ||
          id.trim().isEmpty ||
          !callIds.add(id)) {
        _invalid();
      }
      final raw = item['arguments'];
      Object? args;
      try {
        args = raw is String ? jsonDecode(raw) : raw;
      } on FormatException {
        _invalid();
      }
      if (args is! Map<String, dynamic>) _invalid();
      calls.add(
        AiToolCall(
          id: id,
          name: name,
          arguments: Map<String, Object?>.of(args),
        ),
      );
    }
    return AiCompletion(
      text: text.toString(),
      reasoning: reasoning.toString(),
      toolCalls: calls,
      responseItems: items,
      usage: parseUsage(response['usage']),
    );
  }

  void _emit(String kind, String value) {
    if (value.isEmpty) return;
    onProgress();
    if (_isReasoning(kind)) {
      _reasoning.write(value);
      onReasoning(value);
    } else {
      _text.write(value);
      onText(value);
    }
  }

  void _piece(
    _ResponseItemState item,
    int part,
    String kind,
    Object? value, {
    required bool snapshot,
  }) {
    if (value is! String || value.isEmpty) return;
    final buf = item.parts.putIfAbsent((part, kind), () => StringBuffer());
    var tail = value;
    if (snapshot) {
      if (value.length <= buf.length || !value.startsWith(buf.toString())) {
        return;
      }
      tail = value.substring(buf.length);
    }
    buf.write(tail);
    _emit(kind, tail);
  }

  // An arguments event identifies an output item, not a tool call. Gateways
  // may omit either identity until a later frame binds the two together.
  _ResponseItemState _state(Map event) {
    final rawItem = event['item'];
    final nestedId = rawItem is Map ? rawItem['id'] : null;
    final eventId = event['item_id'];
    if (nestedId != null && eventId != null && nestedId != eventId) _invalid();
    final id = nestedId ?? eventId;
    final index = event['output_index'] ?? (id == null ? 0 : null);
    if (index != null && (index is! int || index < 0)) _invalid();
    if (id != null && id is! String) _invalid();
    final byId = _identified[id], byIndex = _indexed[index];
    if (byId != null && byIndex != null && byId != byIndex) _invalid();
    final state = byId ?? byIndex ?? _ResponseItemState(_states.length);
    if (state.order == _states.length) _states.add(state);
    if (index is int) {
      if (state.index != null && state.index != index) _invalid();
      _indexed[index] = state;
      state.index = index;
    }
    if (id is String) {
      if (state.id != null && state.id != id) _invalid();
      _identified[id] = state;
      state.id = id;
    }
    return state;
  }

  List<Map<String, dynamic>> _doneOutput() {
    final states = [..._states]
      ..sort((a, b) => (a.index ?? a.order).compareTo(b.index ?? b.order));
    final items = <Map<String, dynamic>>[];
    for (final state in states) {
      final done = state.done;
      if (state.conflictingDone ||
          (state.isTool && (done == null || done['type'] != 'function_call'))) {
        _invalid();
      }
      if (done != null) items.add(done);
    }
    return items;
  }

  AiCompletion? add(String type, Map<String, dynamic> event) {
    if (type == 'response.failed' ||
        type == 'response.incomplete' ||
        type == 'response.cancelled') {
      final response = event['response'];
      _check(
        response is Map ? response : const {},
        type.substring('response.'.length),
      );
      _invalid();
    }
    if (type == 'response.completed') {
      final response = event['response'];
      if (response is! Map<String, dynamic>) _invalid();
      // Some Responses gateways put completed items only in output_item.done.
      // Never append local items to an authoritative nonempty output. Never
      // synthesize a tool from arguments.done/delta or output_item.added.
      final output = response['output'];
      _check(response);
      final emptyOutput = output is List && output.isEmpty;
      final finalValue = parse(
        emptyOutput ? {...response, 'output': _doneOutput()} : response,
      );
      for (final (kind, full, seen) in [
        ('summary_text', finalValue.reasoning, _reasoning.toString()),
        ('output_text', finalValue.text, _text.toString()),
      ]) {
        if (full.startsWith(seen)) _emit(kind, full.substring(seen.length));
      }
      return AiCompletion(
        text: emptyOutput && finalValue.text.isEmpty
            ? _text.toString()
            : finalValue.text,
        reasoning: emptyOutput && finalValue.reasoning.isEmpty
            ? _reasoning.toString()
            : finalValue.reasoning,
        toolCalls: finalValue.toolCalls,
        responseItems: finalValue.responseItems,
        usage: finalValue.usage,
      );
    }
    final rawItem = event['item'];
    late final item = _state(
      event,
    ); // Ignore lifecycle heartbeats/unknown events.
    final part = event['summary_index'] ?? event['content_index'] ?? 0;
    if (part is! int) return null;
    switch (type) {
      case 'response.output_text.delta':
      case 'response.output_text.done':
      case 'response.refusal.delta':
      case 'response.refusal.done':
      case 'response.reasoning_text.delta':
      case 'response.reasoning_text.done':
      case 'response.reasoning_summary_text.delta':
      case 'response.reasoning_summary_text.done':
        final kind = switch (type.split('.')[1]) {
          'reasoning_summary_text' => 'summary_text',
          final k => k,
        };
        final done = type.endsWith('.done');
        _piece(
          item,
          part,
          kind,
          done ? _partText(kind, event) : event['delta'],
          snapshot: done,
        );
      case 'response.reasoning_summary_part.added':
      case 'response.reasoning_summary_part.done':
      case 'response.content_part.added':
      case 'response.content_part.done':
        final value = event['part'];
        if (value is Map && value['type'] is String) {
          final kind = value['type'] as String;
          if (_isReasoning(kind) ||
              kind == 'output_text' ||
              kind == 'refusal') {
            _piece(item, part, kind, _partText(kind, value), snapshot: true);
          }
        }
      case 'response.output_item.added':
      case 'response.output_item.done':
        if (rawItem is Map<String, dynamic>) {
          if (rawItem['type'] == 'function_call') {
            if (!item.isTool) onTools();
            item.isTool = true;
          }
          if (type.endsWith('.done')) {
            if (item.done != null &&
                jsonEncode(item.done) != jsonEncode(rawItem)) {
              item.conflictingDone = true;
            }
            item.done = rawItem;
            for (final (i, kind, value) in _itemParts(rawItem)) {
              _piece(item, i, kind, value, snapshot: true);
            }
          }
        }
      case 'response.function_call_arguments.delta':
      case 'response.function_call_arguments.done':
        if (!item.isTool) onTools();
        item.isTool = true;
        // These frames only report progress. arguments.done has item_id and
        // arguments, not necessarily call_id. Repeated snapshots are not progress.
        if (type.endsWith('.delta')) {
          if (event['delta'] case final String delta when delta.isNotEmpty) {
            item.argumentLength += delta.length;
            onProgress();
          }
        } else if (event['arguments'] case final String args
            when args.length > item.argumentLength) {
          item.argumentLength = args.length;
          onProgress();
        }
    }
    return null;
  }
}

final class _ResponseItemState {
  _ResponseItemState(this.order);
  final int order;
  int? index;
  String? id;
  final parts = <(int, String), StringBuffer>{};
  bool isTool = false, conflictingDone = false;
  int argumentLength = 0;
  Map<String, dynamic>? done;
}
