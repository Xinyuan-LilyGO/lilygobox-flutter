part of 'chat_completion_client.dart';

// Match provider-qualified IDs, not arbitrary substrings such as "foo3".
final _openAiChatModel = RegExp(
  r'(?:^|[^a-z0-9])(?:gpt-\d|chatgpt-|o[134](?![a-z0-9]))',
  caseSensitive: false,
);
final _summaryModel = RegExp(
  r'(?:^|[^a-z0-9])(?:gpt-[56](?!\d)|o3(?!-mini)|o4-mini)(?![a-z0-9])',
  caseSensitive: false,
);

// Only apply the documented restrictions to OpenAI. Compatible gateways
// can provide their own tool routing, model names and optional tiers.
final _responsesOnlyTools = RegExp(
  r'^gpt-6(?:-astra|\.1-(?:sol|terra)|\.2-(?:astra|sol))(?:-\d{4}-\d{2}-\d{2})?$',
);
final _nonReasoningChatTools = RegExp(
  r'^gpt-6-(?:sol|luna)(?:-\d{4}-\d{2}-\d{2})?$',
);

Map<String, Object?> _openAiRequest(
  AiServiceConfiguration configuration,
  List<Map<String, Object?>> messages,
  List<Map<String, Object?>> tools,
  int? maxTokens, {
  required bool includeUsage,
}) {
  final responses = configuration.protocol == AiApiProtocol.openAiResponses;
  final model = configuration.model;
  final host = Uri.parse(configuration.baseUrl).host;
  final capabilities = AiReasoningCapabilities.forModel(model);
  final deepSeek =
      host == 'api.deepseek.com' ||
      (host != 'api.openai.com' &&
          (capabilities.deepSeek || model.toLowerCase().contains('deepseek-')));
  // The official endpoint also accepts aliases. Keep the selected model ID.
  final reasoning =
      deepSeek && !capabilities.deepSeek && host == 'api.deepseek.com'
      ? AiReasoningCapabilities.forModel('deepseek-flash')
      : capabilities;
  // Ultra is a gateway extension. Omit an unsupported saved selection
  // rather than silently changing the user's chosen effort to another tier.
  final effort =
      host == 'api.openai.com' &&
          configuration.reasoningEffort == AiReasoningEffort.ultra
      ? null
      : configuration.reasoningEffort;
  final parameters = reasoning.requestParameters(effort, responses: responses);
  if (!responses &&
      host == 'api.openai.com' &&
      tools.isNotEmpty &&
      (_responsesOnlyTools.hasMatch(model) ||
          (_nonReasoningChatTools.hasMatch(model) &&
              parameters['reasoning_effort'] != 'none'))) {
    throw const AiRequestException(
      'This model and reasoning setting require OpenAI Responses for tools.',
      code: 'tools_require_responses',
    );
  }
  final openAi =
      !deepSeek &&
      (host == 'api.openai.com' || _openAiChatModel.hasMatch(model));
  final summary =
      responses &&
      openAi &&
      _summaryModel.hasMatch(model) &&
      !model.toLowerCase().contains('-chat') &&
      parameters['reasoning'] != null &&
      effort != AiReasoningEffort.none;
  return {
    'model': model,
    'stream': true,
    if (!deepSeek)
      ...processingSpeedParameters(
        model,
        configuration.processingSpeed,
        responses: responses,
        serviceTiers: configuration.serviceTiers,
      ),
    if (summary)
      'reasoning': {
        ...parameters['reasoning'] as Map<String, Object?>,
        'summary': 'auto',
      }
    else
      ...parameters,
    if (responses) ...{
      ..._responseHistory(messages, deepSeek: deepSeek),
      'max_output_tokens': ?maxTokens,
      if (!deepSeek) ...{
        'store': false,
        'include': ['reasoning.encrypted_content'],
      },
    } else ...{
      'messages': [
        for (final message in messages)
          _chatMessage(message, deepSeek: deepSeek),
      ],
      // DeepSeek Chat supports include_usage, but attaches usage to the
      // finish_reason chunk instead of emitting a separate usage-only chunk.
      if (includeUsage) 'stream_options': {'include_usage': true},
      (openAi ? 'max_completion_tokens' : 'max_tokens'): ?maxTokens,
    },
    if (tools.isNotEmpty) ...{
      'tools': responses
          ? [for (final tool in tools) _responseTool(tool, deepSeek: deepSeek)]
          : tools,
      'tool_choice': 'auto',
    },
  };
}

Map<String, Object?> _chatMessage(
  Map<String, Object?> message, {
  required bool deepSeek,
}) {
  final result = Map<String, Object?>.of(message)..remove('phase');
  final items = result.remove('response_items');
  final reasoning = result.remove('reasoning_content');
  if (deepSeek && result['role'] == 'assistant') {
    // The UI's reasoning may be a Gemini thought or an OpenAI summary.
    // When raw items exist, trust only native DeepSeek reasoning blocks.
    if (items == null || items is List && items.isEmpty) {
      if (reasoning is String) result['reasoning_content'] = reasoning;
    } else if (items is List && items.every(_isResponseOutput)) {
      final text = StringBuffer();
      for (final item in items.cast<Map>().where(_isDeepSeekReasoning)) {
        for (final part in item['content'] as List) {
          text.write(part['text']);
        }
      }
      if (text.isNotEmpty) result['reasoning_content'] = text.toString();
    }
  } else {
    result.remove('server_tool_calls');
  }
  final calls = result['tool_calls'];
  if (calls is List) {
    result['tool_calls'] = [
      for (final call in calls)
        if (call is Map &&
            call['function'] is Map &&
            call['function']['arguments'] is Map)
          {
            ...call,
            'function': {
              ...call['function'] as Map,
              'arguments': jsonEncode(call['function']['arguments']),
            },
          }
        else
          call,
    ];
  }
  if (deepSeek) {
    // Chat has no developer role; system and assistant take plain text.
    if (result['role'] == 'developer') result['role'] = 'system';
    final content = result['content'];
    if (content is List) {
      if (result['role'] == 'system' || result['role'] == 'assistant') {
        result['content'] = content
            .whereType<Map>()
            .map((part) => part['text'])
            .whereType<String>()
            .join();
      } else {
        result['content'] = [
          for (final part in content)
            if (part case {'type': 'file', 'file': Map file})
              {
                'type': 'file',
                'file_id': ?file['file_id'],
                'file_data': ?file['file_data'],
                'filename': ?file['filename'],
              }
            else
              part,
        ];
      }
    }
  }
  return result;
}

Map<String, Object?> _responseTool(
  Map<String, Object?> tool, {
  required bool deepSeek,
}) {
  final function = tool['function'];
  if (function is! Map) return tool;
  return {
    'type': 'function',
    'name': function['name'],
    'description': ?function['description'],
    'parameters': ?function['parameters'],
    // OpenAI Responses otherwise defaults to strict schemas. DeepSeek
    // defaults to non-strict; don't inject an optional beta flag there.
    if (!deepSeek || function['strict'] == true)
      'strict': function['strict'] ?? false,
  };
}

// Only Responses output items belong in this history slot. In particular,
// neither a Gemini part nor a bare content block is a Responses input item.
const _replayableOutputTypes = {
  'message',
  'reasoning',
  'function_call',
  'web_search_call',
  'custom_tool_call',
  'tool_search_call',
  'tool_search_output',
  'compaction',
  'file_search_call',
  'code_interpreter_call',
  'computer_call',
  'image_generation_call',
  'mcp_call',
  'mcp_list_tools',
  'mcp_approval_request',
  'apply_patch_call',
  'shell_call',
  'shell_call_output',
};

bool _isResponseOutput(Object? item) =>
    item is Map && _replayableOutputTypes.contains(item['type']);

bool _isDeepSeekReasoning(Map item) {
  final content = item['content'];
  final summary = item['summary'];
  return item['type'] == 'reasoning' &&
      item['encrypted_content'] == null &&
      (summary == null || summary is List && summary.isEmpty) &&
      content is List &&
      content.every(
        (part) =>
            part is Map &&
            part['type'] == 'reasoning_text' &&
            part['text'] is String,
      );
}

Map<String, Object?> _responseHistory(
  List<Map<String, Object?>> messages, {
  required bool deepSeek,
}) {
  String? instructions;
  final input = <Map<String, Object?>>[];
  for (final message in messages) {
    final role = message['role'];
    final content = message['content'];
    if (role == 'system' &&
        instructions == null &&
        input.isEmpty &&
        content is String) {
      if (content.isNotEmpty) instructions = content;
      continue;
    }
    if (role == 'tool') {
      input.add({
        'type': 'function_call_output',
        'call_id': message['tool_call_id'],
        'output':
            _responseContent(content, deepSeek: deepSeek, role: 'tool') ?? '',
      });
      continue;
    }
    final calls = message['tool_calls'];
    if (role == 'assistant') {
      final items = message['response_items'];
      // Gemini parts share this storage slot. Never replay them (including
      // thoughtSignature) as Responses items, or duplicate canonical calls.
      if (items is List && items.isNotEmpty && items.every(_isResponseOutput)) {
        final replay = <Map<String, Object?>>[];
        for (final raw in items.cast<Map>()) {
          if (raw['type'] == 'reasoning') {
            // OpenAI replays opaque reasoning; DeepSeek uses reasoning_text.
            if (deepSeek && !_isDeepSeekReasoning(raw)) continue;
            if (!deepSeek &&
                raw['content'] != null &&
                raw['encrypted_content'] == null) {
              continue;
            }
          }
          if (!deepSeek &&
              raw['type'] == 'web_search_call' &&
              raw['kind'] != null) {
            continue;
          }
          final item = Map<String, Object?>.from(raw)..remove('created_by');
          if (item['type'] == 'function_call') item.remove('parsed_arguments');
          if (deepSeek && item['type'] == 'reasoning') {
            item.remove('encrypted_content');
            item.remove('summary');
          }
          replay.add(item);
        }
        if (replay.isNotEmpty) {
          input.addAll(replay);
          continue;
        }
      }
      // Switching from DeepSeek Chat: reconstruct only when no native
      // Responses/Gemini history is present. Never use a summary as raw input.
      if (deepSeek &&
          (items == null || items is List && items.isEmpty) &&
          message['reasoning_content'] is String) {
        input.add({
          'type': 'reasoning',
          'content': [
            {'type': 'reasoning_text', 'text': message['reasoning_content']},
          ],
        });
      }
    }
    if (role is String &&
        content != null &&
        !(calls is List && content == '')) {
      input.add({
        'role': role,
        'content': _responseContent(content, deepSeek: deepSeek, role: role),
        if (role == 'assistant') 'phase': ?message['phase'],
      });
    }
    if (role == 'assistant' && calls is List) {
      for (final call in calls.whereType<Map>()) {
        final function = call['function'];
        if (function is! Map) continue;
        final arguments = function['arguments'];
        input.add({
          'type': 'function_call',
          'call_id': call['id'],
          'name': function['name'],
          'arguments': arguments is String
              ? arguments
              : jsonEncode(arguments ?? {}),
        });
      }
    }
  }
  return {'instructions': ?instructions, 'input': input};
}

Object? _responseContent(
  Object? content, {
  required bool deepSeek,
  required String role,
}) {
  if (content is! List) return content;
  final images = !deepSeek || role != 'assistant';
  return [
    for (final part in content.whereType<Map>())
      if (part['type'] == 'text')
        {'type': 'input_text', 'text': part['text']}
      else if (images &&
          part['type'] == 'image_url' &&
          part['image_url'] is Map)
        {
          'type': 'input_image',
          'image_url': (part['image_url'] as Map)['url'],
          'detail': ?(part['image_url'] as Map)['detail'],
        }
      else if (part['type'] == 'file' || part['type'] == 'input_file')
        ?_responseFile(part, deepSeek: deepSeek, role: role)
      else if (part['type'] == 'input_text' ||
          images && part['type'] == 'input_image' ||
          deepSeek && part['type'] == 'output_text')
        part,
  ];
}

Map? _responseFile(Map part, {required bool deepSeek, required String role}) {
  // Chat nests files under `file` on OpenAI, but not on DeepSeek.
  if (!deepSeek && part['type'] == 'input_file') return part;
  final file = part['file'] is Map ? part['file'] as Map : part;
  final id = file['file_id'];
  final data = file['file_data'];
  if (id is String && (!deepSeek || role == 'user')) {
    return {'type': 'input_file', 'file_id': id};
  }
  if (data is! String) return null;
  if (deepSeek) {
    // Documents require uploaded IDs. Only images accept inline data URLs.
    if (role == 'assistant' || !data.startsWith('data:image/')) return null;
    return {'type': 'input_image', 'image_url': data};
  }
  return {
    'type': 'input_file',
    'file_data': data,
    'filename': ?file['filename'],
  };
}
