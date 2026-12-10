import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/state/agent_history_page.dart';

void main() {
  test(
    'history pages return bounded text and an exact continuation cursor',
    () {
      final messages = [
        AiMessage(id: 'one', role: 'user', content: 'x' * 4001),
        AiMessage(id: 'two', role: 'assistant', content: 'done'),
      ];
      final first = agentHistoryPage(
        messages,
        messageIndex: 0,
        characterOffset: 0,
      );
      final part = (first['messages'] as List).single as Map;
      expect((part['content'] as String).length, 4000);
      expect(first['next_cursor'], {
        'message_index': 0,
        'character_offset': 4000,
      });
      final second = agentHistoryPage(
        messages,
        messageIndex: 0,
        characterOffset: 4000,
      );
      expect(((second['messages'] as List).single as Map)['content'], 'x');
      expect(second['next_cursor'], {
        'message_index': 1,
        'character_offset': 0,
      });
      final last = agentHistoryPage(
        messages,
        messageIndex: 1,
        characterOffset: 0,
      );
      expect(((last['messages'] as List).single as Map)['content'], 'done');
      expect(last['next_cursor'], isNull);
      expect(
        () =>
            agentHistoryPage(messages, messageIndex: 0, characterOffset: 5000),
        throwsFormatException,
      );
    },
  );
}
