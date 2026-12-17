/*
 * @Description: 用于聊天页内搜索定位与代码区头部分离的轻量渲染树标记。
 */

class ChatFindIgnoreMarker {
  const ChatFindIgnoreMarker();
}

class ChatFindMessageMarker {
  const ChatFindMessageMarker(this.messageId);

  final String messageId;
}

class ChatFindSegmentMarker {
  const ChatFindSegmentMarker(this.segmentIndex);

  final int segmentIndex;
}
