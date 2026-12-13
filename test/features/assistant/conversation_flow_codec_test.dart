import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/features/assistant/data/conversation_codec.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';

void main() {
  const segment = AiMessage(
    id: 'reply-2',
    role: 'assistant',
    content: '继续处理',
    continuesReply: true,
    elapsed: Duration(microseconds: 789),
    processEvents: [
      AiProcessEvent(
        type: AiProcessEventType.status,
        status: AiResponseStatus.connecting,
        elapsed: Duration(microseconds: 1),
      ),
      AiProcessEvent(
        type: AiProcessEventType.status,
        status: AiResponseStatus.completed,
        elapsed: Duration(microseconds: 789),
      ),
    ],
  );

  test(
    'copyWith keeps flow links and separate clocks through JSON storage',
    () {
      final linked = segment.copyWith(
        flowInputId: 'input-1',
        previousReplyId: 'reply-1',
        nextReplyId: 'reply-3',
        flowElapsed: const Duration(microseconds: 1234567),
        flowWallElapsed: const Duration(microseconds: 6789123),
      );
      final updated = linked.copyWith(content: '已完成');
      final data =
          jsonDecode(jsonEncode(ConversationCodec.message(updated))) as Map;
      expect(data['flowElapsed'], 1234567);
      expect(data['flowWallElapsed'], 6789123);
      expect((data['events'] as List).map((e) => e['elapsed']), [1, 789]);
      final restored = ConversationCodec.read(data);
      expect(restored.id, 'reply-2');
      expect(restored.content, '已完成');
      expect(restored.continuesReply, isTrue);
      expect(restored.flowInputId, 'input-1');
      expect(restored.previousReplyId, 'reply-1');
      expect(restored.nextReplyId, 'reply-3');
      expect(restored.elapsed, segment.elapsed);
      expect(restored.flowElapsed, const Duration(microseconds: 1234567));
      expect(restored.flowWallElapsed, const Duration(microseconds: 6789123));
      expect(restored.processEvents.map((e) => e.elapsed.inMicroseconds), [
        1,
        789,
      ]);
    },
  );

  test('legacy messages do not invent flow links or elapsed totals', () {
    final legacy = ConversationCodec.message(segment);
    for (final key in [
      'flowInputId',
      'previousReplyId',
      'nextReplyId',
      'flowElapsed',
      'flowWallElapsed',
    ]) {
      expect(legacy.containsKey(key), isFalse);
    }
    final restored = ConversationCodec.read(legacy);
    expect(restored.flowInputId, isNull);
    expect(restored.previousReplyId, isNull);
    expect(restored.nextReplyId, isNull);
    expect(restored.flowElapsed, isNull);
    expect(restored.flowWallElapsed, isNull);
    expect(restored.elapsed, segment.elapsed);
    expect(restored.continuesReply, isTrue);
  });

  test('zero is distinct from missing or invalid flow durations', () {
    final data = ConversationCodec.message(
      segment.copyWith(
        flowInputId: 'input-1',
        flowElapsed: Duration.zero,
        flowWallElapsed: const Duration(microseconds: 5),
      ),
    );
    final restored = ConversationCodec.read(data);
    expect(restored.flowElapsed, Duration.zero);
    expect(restored.flowWallElapsed, const Duration(microseconds: 5));
    // 损坏的展示耗时不影响任务关联或正常的分段、事件计时。
    final invalid = ConversationCodec.read({
      ...data,
      'flowElapsed': -1,
      'flowWallElapsed': '5',
    });
    expect(invalid.flowElapsed, isNull);
    expect(invalid.flowWallElapsed, isNull);
    expect(invalid.flowInputId, 'input-1');
    expect(invalid.elapsed, segment.elapsed);
    expect(invalid.processEvents.last.elapsed, segment.elapsed);
  });
}
