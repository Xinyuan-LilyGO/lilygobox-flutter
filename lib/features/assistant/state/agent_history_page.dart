import '../domain/models.dart';

/// A bounded page of visible conversation text; it does not grant permissions.
Map<String, Object?> agentHistoryPage(
  List<AiMessage> messages, {
  required int messageIndex,
  required int characterOffset,
}) {
  if (messageIndex < 0 ||
      messageIndex > messages.length ||
      characterOffset < 0) {
    throw const FormatException('Invalid history cursor');
  }
  if (messageIndex == messages.length) {
    if (characterOffset != 0) {
      throw const FormatException('Invalid history cursor');
    }
    return {'messages': <Object>[], 'next_cursor': null};
  }
  final message = messages[messageIndex];
  if (characterOffset > message.content.length) {
    throw const FormatException('Invalid history cursor');
  }
  const pageSize = 4000;
  var end = (characterOffset + pageSize).clamp(0, message.content.length);
  if (end < message.content.length &&
      end > characterOffset &&
      message.content.codeUnitAt(end - 1) >= 0xD800 &&
      message.content.codeUnitAt(end - 1) <= 0xDBFF &&
      message.content.codeUnitAt(end) >= 0xDC00 &&
      message.content.codeUnitAt(end) <= 0xDFFF) {
    end--;
  }
  final nextIndex = end < message.content.length
      ? messageIndex
      : messageIndex + 1;
  return {
    'messages': [
      {
        'id': message.id,
        'role': message.role,
        'content': message.content.substring(characterOffset, end),
        'character_offset': characterOffset,
        'continued': end < message.content.length,
      },
    ],
    'next_cursor': nextIndex == messages.length
        ? null
        : {
            'message_index': nextIndex,
            'character_offset': nextIndex == messageIndex ? end : 0,
          },
  };
}
