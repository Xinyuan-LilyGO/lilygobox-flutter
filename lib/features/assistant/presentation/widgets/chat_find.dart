/*
 * @Description: 聊天页可见正文的页内搜索索引、高亮覆盖层与精确定位滚动。
 */

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/definition.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../speech/domain/speech_reply_text.dart';
import '../../domain/models.dart';
import 'chat_find_markers.dart';
import 'chat_history_window.dart';
import 'chat_text_segments.dart';
import 'message_content.dart';

class ChatFindOptions {
  const ChatFindOptions({
    this.matchCase = false,
    this.wholeWord = false,
    this.useRegex = false,
  });

  final bool matchCase;
  final bool wholeWord;
  final bool useRegex;

  ChatFindOptions copyWith({
    bool? matchCase,
    bool? wholeWord,
    bool? useRegex,
  }) => ChatFindOptions(
    matchCase: matchCase ?? this.matchCase,
    wholeWord: wholeWord ?? this.wholeWord,
    useRegex: useRegex ?? this.useRegex,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatFindOptions &&
          other.matchCase == matchCase &&
          other.wholeWord == wholeWord &&
          other.useRegex == useRegex;

  @override
  int get hashCode => Object.hash(matchCase, wholeWord, useRegex);
}

class ChatFindMatch {
  const ChatFindMatch({
    required this.messageId,
    required this.segmentPath,
    required this.occurrenceInSegment,
    required this.fractionInMessage,
  });

  final String messageId;
  final List<int> segmentPath;
  final int occurrenceInSegment;
  final double fractionInMessage;
}

final _leadingWordCharPattern = RegExp(r'^[\p{L}\p{N}_]', unicode: true);
final _trailingWordCharPattern = RegExp(r'[\p{L}\p{N}_]$', unicode: true);

({RegExp? pattern, String? error}) compileChatFindPattern(
  String query,
  ChatFindOptions options,
) {
  if (query.isEmpty) return (pattern: null, error: null);
  var source = options.useRegex ? query : RegExp.escape(query);
  if (options.wholeWord) {
    if (options.useRegex) {
      source = '(?<![\\p{L}\\p{N}_])(?:$source)(?![\\p{L}\\p{N}_])';
    } else {
      final left = _leadingWordCharPattern.hasMatch(query)
          ? '(?<![\\p{L}\\p{N}_])'
          : '';
      final right = _trailingWordCharPattern.hasMatch(query)
          ? '(?![\\p{L}\\p{N}_])'
          : '';
      source = '$left$source$right';
    }
  }
  try {
    return (
      pattern: RegExp(
        source,
        caseSensitive: options.matchCase,
        unicode: options.wholeWord,
      ),
      error: null,
    );
  } on FormatException catch (error) {
    return (pattern: null, error: error.message);
  }
}

class _SearchableSegment {
  const _SearchableSegment({
    required this.path,
    required this.blocks,
    required this.fractionStart,
    required this.fractionEnd,
  });

  final List<int> path;
  final List<String> blocks;
  final double fractionStart;
  final double fractionEnd;
}

class ChatFindTextCache {
  final _entries = <String, _CachedMessageSegments>{};
}

class _CachedMessageSegments {
  const _CachedMessageSegments({
    required this.content,
    required this.role,
    required this.allowExternalContent,
    required this.segments,
  });

  final String content;
  final String role;
  final bool allowExternalContent;
  final List<_SearchableSegment> segments;
}

final _leadingSpacesPattern = RegExp(r'^ *');
final _softLineBreakPattern = RegExp(r' ?\n *');
final _trailingSingleNewlinePattern = RegExp(r'\r?\n$');

List<ChatFindMatch> scanChatMessagesForMatches(
  List<AiMessage> messages,
  RegExp pattern, {
  ChatFindTextCache? cache,
}) {
  final matches = <ChatFindMatch>[];
  for (final message in messages) {
    final segments = _extractMessageSegments(message, cache: cache);
    for (final segment in segments) {
      final totalLen = segment.blocks.fold<int>(
        0,
        (sum, block) => sum + block.length,
      );
      var prefixLen = 0;
      var occurrenceInSegment = 0;
      for (final block in segment.blocks) {
        if (block.isNotEmpty) {
          for (final m in pattern.allMatches(block)) {
            if (m.start == m.end) continue;
            final center = prefixLen + (m.start + m.end) / 2;
            final within = totalLen <= 0 ? 0.0 : (center / totalLen).clamp(0.0, 1.0);
            final fraction =
                segment.fractionStart +
                (segment.fractionEnd - segment.fractionStart) * within;
            matches.add(
              ChatFindMatch(
                messageId: message.id,
                segmentPath: segment.path,
                occurrenceInSegment: occurrenceInSegment,
                fractionInMessage: fraction.clamp(0.0, 0.999999),
              ),
            );
            occurrenceInSegment++;
          }
        }
        prefixLen += block.length;
      }
    }
  }
  return matches;
}

/// 仅提取主聊天正文的可见文本段，刻意排除折叠过程卡、时间戳与操作栏，保持索引与渲染树一致。
List<_SearchableSegment> _extractMessageSegments(
  AiMessage message, {
  ChatFindTextCache? cache,
}) {
  if (isStandaloneAgentInputMessage(message)) return const [];
  final allowExternal = !message.isRoleplayOpening;
  final cached = cache?._entries[message.id];
  if (cached != null &&
      cached.content == message.content &&
      cached.role == message.role &&
      cached.allowExternalContent == allowExternal) {
    return cached.segments;
  }

  late final List<_SearchableSegment> segments;
  if (message.role == 'user') {
    if (message.content.isEmpty) {
      segments = const [];
    } else {
      final parts = splitChatTextForWindow(message.content);
      if (parts.length == 1) {
        segments = [
          _SearchableSegment(
            path: const [],
            blocks: [message.content],
            fractionStart: 0,
            fractionEnd: 1,
          ),
        ];
      } else {
        segments = [
          for (var i = 0; i < parts.length; i++)
            _SearchableSegment(
              path: [i],
              blocks: [
                i < parts.length - 1 && parts[i].endsWith('\r')
                    ? parts[i].substring(0, parts[i].length - 1)
                    : parts[i],
              ],
              fractionStart: i / parts.length,
              fractionEnd: (i + 1) / parts.length,
            ),
        ];
      }
    }
  } else {
    final contentText = message.role == 'assistant'
        ? parseSpeechReply(message.content).body
        : message.content;
    if (contentText.isEmpty) {
      segments = const [];
    } else if (isHtmlChatMessage(contentText)) {
      if (contentText.length >= 4096) {
        final codeParts = splitChatText(contentText);
        if (codeParts.length > 1) {
          segments = [
            for (var i = 0; i < codeParts.length; i++)
              _SearchableSegment(
                path: [i],
                blocks: [codeParts[i]],
                fractionStart: i / codeParts.length,
                fractionEnd: (i + 1) / codeParts.length,
              ),
          ];
        } else {
          segments = [
            _SearchableSegment(
              path: const [],
              blocks: [contentText],
              fractionStart: 0,
              fractionEnd: 1,
            ),
          ];
        }
      } else {
        segments = [
          _SearchableSegment(
            path: const [],
            blocks: [contentText],
            fractionStart: 0,
            fractionEnd: 1,
          ),
        ];
      }
    } else {
      final nodes = parseChatMarkdownNodes(contentText);
      if (!shouldWindowChatMarkdown(contentText, nodes)) {
        final extractor = _MarkdownTextExtractor(
          allowExternalContent: allowExternal,
          basePath: const [],
          fractionStart: 0,
          fractionEnd: 1,
          splitLongCodeBlocks: false,
        );
        extractor.visitNodes(nodes);
        segments = extractor.finish();
      } else {
        final mdSegments = buildChatMarkdownSegments(
          nodes,
          includeHtmlNodes: false,
        );
        final out = <_SearchableSegment>[];
        for (var i = 0; i < mdSegments.length; i++) {
          final extractor = _MarkdownTextExtractor(
            allowExternalContent: allowExternal,
            basePath: [i],
            fractionStart: i / mdSegments.length,
            fractionEnd: (i + 1) / mdSegments.length,
            splitLongCodeBlocks: true,
          );
          extractor.visitNode(mdSegments[i].node);
          out.addAll(extractor.finish());
        }
        segments = out;
      }
    }
  }

  if (cache != null) {
    if (cache._entries.length > 500) cache._entries.clear();
    cache._entries[message.id] = _CachedMessageSegments(
      content: message.content,
      role: message.role,
      allowExternalContent: allowExternal,
      segments: segments,
    );
  }
  return segments;
}

class _MarkdownTextExtractor {
  _MarkdownTextExtractor({
    required this.allowExternalContent,
    required this.basePath,
    required this.fractionStart,
    required this.fractionEnd,
    required this.splitLongCodeBlocks,
  });

  final bool allowExternalContent;
  final List<int> basePath;
  final double fractionStart;
  final double fractionEnd;
  final bool splitLongCodeBlocks;

  final _segments = <_SearchableSegment>[];
  final _pendingBlocks = <String>[];
  final _inlineBuffer = StringBuffer();
  final _listStack = <(String tag, int nextIndex)>[];
  String? _lastVisitedTag;

  static const _blockTags = {
    'p',
    'blockquote',
    'ul',
    'ol',
    'li',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'hr',
    'pre',
    'table',
    'thead',
    'tbody',
    'tr',
  };

  void _flushInline() {
    if (_inlineBuffer.isNotEmpty) {
      _pendingBlocks.add(_inlineBuffer.toString());
      _inlineBuffer.clear();
    }
  }

  void _flushSegment() {
    _flushInline();
    if (_pendingBlocks.isEmpty) return;
    _segments.add(
      _SearchableSegment(
        path: basePath,
        blocks: List.of(_pendingBlocks),
        fractionStart: fractionStart,
        fractionEnd: fractionEnd,
      ),
    );
    _pendingBlocks.clear();
  }

  void visitNodes(List<md.Node> nodes) {
    for (final node in nodes) {
      visitNode(node);
    }
  }

  void visitNode(md.Node node) {
    if (node is md.Text) {
      var text = node.text;
      if (_lastVisitedTag == 'ul' ||
          _lastVisitedTag == 'ol' ||
          _lastVisitedTag == 'li' ||
          _lastVisitedTag == 'p' ||
          _lastVisitedTag == 'br') {
        text = text.replaceAll(_leadingSpacesPattern, '');
      }
      _inlineBuffer.write(text.replaceAll(_softLineBreakPattern, ' '));
      _lastVisitedTag = null;
      return;
    }
    if (node is! md.Element) return;
    final tag = node.tag;
    _lastVisitedTag = tag;

    if (tag == 'pre') {
      _flushInline();
      final raw = node.textContent;
      final display = raw.replaceFirst(_trailingSingleNewlinePattern, '');
      if (splitLongCodeBlocks && display.length >= 4096) {
        final parts = splitChatText(display);
        if (parts.length > 1) {
          _flushSegment();
          final span = fractionEnd - fractionStart;
          for (var j = 0; j < parts.length; j++) {
            _segments.add(
              _SearchableSegment(
                path: [...basePath, j],
                blocks: [parts[j]],
                fractionStart: fractionStart + span * (j / parts.length),
                fractionEnd: fractionStart + span * ((j + 1) / parts.length),
              ),
            );
          }
          return;
        }
      }
      if (display.isNotEmpty) {
        _pendingBlocks.add(display);
      }
      return;
    }

    if (tag == 'br') {
      _inlineBuffer.write('\n');
      return;
    }

    if (tag == 'img') {
      _flushInline();
      if (!allowExternalContent) {
        final alt = node.attributes['alt'] ?? '';
        if (alt.isNotEmpty) _pendingBlocks.add(alt);
      }
      return;
    }

    if (tag == 'code') {
      _flushInline();
      if (node.textContent.isNotEmpty) {
        _pendingBlocks.add(node.textContent);
      }
      return;
    }

    if (tag == 'input') {
      return;
    }

    final isBlock = _blockTags.contains(tag);
    if (isBlock) {
      _flushInline();
    }

    if (tag == 'ul' || tag == 'ol') {
      final start = int.tryParse(node.attributes['start'] ?? '') ?? 1;
      _listStack.add((tag, start));
      visitNodes(node.children ?? const []);
      _flushInline();
      _listStack.removeLast();
      return;
    }

    if (tag == 'li') {
      final listInfo = _listStack.isEmpty ? null : _listStack.last;
      final firstChild = node.children?.firstOrNull;
      final isCheckbox =
          firstChild is md.Element &&
          firstChild.attributes.containsKey('type') &&
          firstChild.attributes['type'] == 'checkbox';
      if (listInfo != null && listInfo.$1 == 'ol' && !isCheckbox) {
        _pendingBlocks.add('${listInfo.$2}.');
        _listStack[_listStack.length - 1] = (listInfo.$1, listInfo.$2 + 1);
      } else if (listInfo != null) {
        _listStack[_listStack.length - 1] = (listInfo.$1, listInfo.$2 + 1);
      }
      visitNodes(node.children ?? const []);
      _flushInline();
      return;
    }

    if (tag == 'th' || tag == 'td') {
      _flushInline();
      visitNodes(node.children ?? const []);
      _flushInline();
      return;
    }

    visitNodes(node.children ?? const []);
    if (isBlock) {
      _flushInline();
    }
  }

  List<_SearchableSegment> finish() {
    _flushSegment();
    return _segments;
  }
}

class ChatFindController extends ChangeNotifier {
  ChatFindController({
    required this.historyWindowKey,
    required this.scopeKey,
    required this.paintKey,
    this.onNavigate,
  });

  final GlobalKey<ChatHistoryWindowState> historyWindowKey;
  final GlobalKey scopeKey;
  final GlobalKey paintKey;
  final VoidCallback? onNavigate;

  final repaintNotifier = _RepaintTickNotifier();
  final _cache = ChatFindTextCache();

  bool _isOpen = false;
  bool _paused = false;
  bool _disposed = false;
  String _query = '';
  ChatFindOptions _options = const ChatFindOptions();
  RegExp? _pattern;
  String? _patternError;
  List<AiMessage> _messages = const [];
  List<ChatFindMatch> _matches = const [];
  int _activeIndex = -1;
  int _navigationToken = 0;
  int? _settlingToken;
  ChatFindMatch? _settlingTarget;
  Timer? _settlingTimer;
  bool _settlingScheduled = false;
  int _settlingRealignCount = 0;
  bool _settlingReRevealed = false;

  bool get isOpen => _isOpen;
  String get query => _query;
  ChatFindOptions get options => _options;
  RegExp? get pattern => _pattern;
  String? get patternError => _patternError;
  List<ChatFindMatch> get matches => _matches;
  int get activeIndex => _activeIndex;
  ChatFindMatch? get activeMatch =>
      _activeIndex >= 0 && _activeIndex < _matches.length
      ? _matches[_activeIndex]
      : null;

  void open() {
    if (_isOpen) return;
    _isOpen = true;
    _recomputeMatches(navigate: _matches.isEmpty);
    notifyListeners();
  }

  void _clearSettling() {
    _settlingToken = null;
    _settlingTarget = null;
    _settlingScheduled = false;
    _settlingRealignCount = 0;
    _settlingReRevealed = false;
    _settlingTimer?.cancel();
    _settlingTimer = null;
  }

  /// 用户主动滚动时立即取消跳后稳态对齐，避免干扰手动浏览位置。
  void cancelPostJumpSettling() => _clearSettling();

  void close() {
    if (!_isOpen) return;
    _isOpen = false;
    _matches = const [];
    _activeIndex = -1;
    _navigationToken++;
    _clearSettling();
    historyWindowKey.currentState?.endFindSeek();
    notifyListeners();
    repaintNotifier.tick();
  }

  /// 页面离开或失活时静默收起搜索状态，避免离场与返场过渡帧重绘导致窗口动画掉帧。
  void closeQuietly() {
    if (!_isOpen) return;
    _isOpen = false;
    _matches = const [];
    _activeIndex = -1;
    _navigationToken++;
    _clearSettling();
    historyWindowKey.currentState?.endFindSeek();
  }

  /// 页面暂挂（切出但保留状态）时暂停自动滚动与视口重绘通知，返回后再恢复。
  void setPaused(bool paused) {
    if (_paused == paused) return;
    _paused = paused;
    if (_paused) {
      _navigationToken++;
      _clearSettling();
      historyWindowKey.currentState?.endFindSeek();
    } else if (_isOpen && _pattern != null && _matches.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed && !_paused && _isOpen && _matches.isNotEmpty) {
          repaintNotifier.tick();
        }
      });
    }
  }

  void updateMessages(List<AiMessage> messages) {
    if (identical(_messages, messages)) return;
    _messages = messages;
    if (!_isOpen) return;
    _recomputeMatches(navigate: false);
    notifyListeners();
    repaintNotifier.tick();
  }

  void setQuery(String query) {
    if (_query == query) return;
    _query = query;
    _recomputeMatches(navigate: true);
    notifyListeners();
    repaintNotifier.tick();
  }

  void toggleMatchCase() => _setOptions(
    _options.copyWith(matchCase: !_options.matchCase),
  );

  void toggleWholeWord() => _setOptions(
    _options.copyWith(wholeWord: !_options.wholeWord),
  );

  void toggleUseRegex() => _setOptions(
    _options.copyWith(useRegex: !_options.useRegex),
  );

  void _setOptions(ChatFindOptions next) {
    if (_options == next) return;
    _options = next;
    _recomputeMatches(navigate: true);
    notifyListeners();
    repaintNotifier.tick();
  }

  void nextMatch() {
    if (_matches.isEmpty) return;
    _activeIndex = (_activeIndex + 1) % _matches.length;
    notifyListeners();
    repaintNotifier.tick();
    _navigateToActiveMatch();
  }

  void previousMatch() {
    if (_matches.isEmpty) return;
    _activeIndex = _activeIndex <= 0 ? _matches.length - 1 : _activeIndex - 1;
    notifyListeners();
    repaintNotifier.tick();
    _navigateToActiveMatch();
  }

  void notifyViewportChanged() {
    if (_paused || !_isOpen || _pattern == null || _matches.isEmpty) return;
    repaintNotifier.tick();
  }

  /// 跳转释放窗口锁定后的连续补载或相邻长消息展开若把命中词顶出安全可视带，自动拉回一次直至布局收敛。
  void notifyLayoutChanged() {
    if (_disposed || _paused || !_isOpen) return;
    if (_pattern != null && _matches.isNotEmpty) {
      repaintNotifier.tick();
    }
    final token = _settlingToken;
    final target = _settlingTarget;
    if (token == null ||
        target == null ||
        token != _navigationToken ||
        _settlingRealignCount >= 16) {
      return;
    }
    _armSettlingTimer(token);
    if (_settlingScheduled) return;
    _settlingScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _settlingScheduled = false;
      if (_disposed ||
          _paused ||
          !_isOpen ||
          token != _settlingToken ||
          token != _navigationToken ||
          _settlingRealignCount >= 16) {
        return;
      }
      final scopeContext = scopeKey.currentContext;
      final compiled = _pattern;
      if (scopeContext == null || compiled == null) return;
      final resolved = _locateMatchElement(scopeContext, compiled, target);
      if (resolved == null || resolved.boxes.isEmpty) {
        if (!_settlingReRevealed) {
          _settlingReRevealed = true;
          _settlingRealignCount++;
          final history = historyWindowKey.currentState;
          if (history != null) {
            history.revealMessageMatch(
              target.messageId,
              target.fractionInMessage,
              onSettled: () {
                if (token != _navigationToken || !_isOpen || _paused) return;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _scrollToResolvedMatch(target, token: token);
                });
              },
            );
          }
        }
        return;
      }
      final moved = _scrollParagraphRectIntoView(
        resolved.paragraph,
        resolved.boxes,
        resolved.scrollables,
        adjustHorizontal: true,
      );
      if (moved) {
        _settlingRealignCount++;
        _armSettlingTimer(token);
        repaintNotifier.tick();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _armSettlingTimer(int token) {
    _settlingTimer?.cancel();
    _settlingTimer = Timer(const Duration(milliseconds: 450), () {
      if (_disposed || token != _settlingToken) return;
      _clearSettling();
    });
  }

  void _startSettling(int token, ChatFindMatch target) {
    _settlingToken = token;
    _settlingTarget = target;
    _settlingScheduled = false;
    _settlingRealignCount = 0;
    _settlingReRevealed = false;
    _armSettlingTimer(token);
  }

  void _recomputeMatches({required bool navigate}) {
    final compiled = compileChatFindPattern(_query, _options);
    _pattern = compiled.pattern;
    _patternError = compiled.error;
    if (_pattern == null) {
      _matches = const [];
      _activeIndex = -1;
      return;
    }
    final previousActive = activeMatch;
    _matches = scanChatMessagesForMatches(_messages, _pattern!, cache: _cache);
    if (_matches.isEmpty) {
      _activeIndex = -1;
      return;
    }
    if (!navigate && previousActive != null) {
      final preserved = _matches.indexWhere(
        (m) =>
            m.messageId == previousActive.messageId &&
            listEquals(m.segmentPath, previousActive.segmentPath) &&
            m.occurrenceInSegment == previousActive.occurrenceInSegment,
      );
      if (preserved >= 0) {
        _activeIndex = preserved;
        return;
      }
    }
    _activeIndex = 0;
    if (navigate) {
      _navigateToActiveMatch();
    }
  }

  void _navigateToActiveMatch() {
    final target = activeMatch;
    if (target == null || !_isOpen || _paused) return;
    final token = ++_navigationToken;
    _clearSettling();
    onNavigate?.call();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (token != _navigationToken || !_isOpen || _paused) return;
      final history = historyWindowKey.currentState;
      if (history != null &&
          history.revealMessageMatch(
            target.messageId,
            target.fractionInMessage,
            onSettled: () {
              if (token != _navigationToken || !_isOpen || _paused) return;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (token != _navigationToken || !_isOpen || _paused) return;
                _scrollToResolvedMatch(target, token: token);
              });
            },
          )) {
        return;
      }
      _scrollToResolvedMatch(target, token: token);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _scrollToResolvedMatch(
    ChatFindMatch target, {
    required int token,
    int attempt = 0,
  }) {
    if (token != _navigationToken || !_isOpen || _paused) return;
    final scopeContext = scopeKey.currentContext;
    final compiled = _pattern;
    if (scopeContext == null || compiled == null) return;
    final resolved = _locateMatchElement(scopeContext, compiled, target);
    if (resolved == null || resolved.boxes.isEmpty) {
      if (attempt < 5) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _scrollToResolvedMatch(target, token: token, attempt: attempt + 1);
        });
        WidgetsBinding.instance.ensureVisualUpdate();
        return;
      }
      _startSettling(token, target);
      historyWindowKey.currentState?.endFindSeek();
      repaintNotifier.tick();
      return;
    }
    final moved = _scrollParagraphRectIntoView(
      resolved.paragraph,
      resolved.boxes,
      resolved.scrollables,
      adjustHorizontal: true,
    );
    if (moved && attempt < 2) {
      repaintNotifier.tick();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToResolvedMatch(target, token: token, attempt: attempt + 1);
      });
      WidgetsBinding.instance.ensureVisualUpdate();
      return;
    }
    _startSettling(token, target);
    historyWindowKey.currentState?.endFindSeek();
    repaintNotifier.tick();
    // 释放窗口锁定后在首帧立即复核，并在随后的补载周期内持续由 notifyLayoutChanged() 兜底。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (token != _navigationToken || !_isOpen || _paused) return;
      final retryScope = scopeKey.currentContext;
      final retryPattern = _pattern;
      if (retryScope == null || retryPattern == null) return;
      final latest = _locateMatchElement(retryScope, retryPattern, target);
      if (latest == null || latest.boxes.isEmpty) return;
      _scrollParagraphRectIntoView(
        latest.paragraph,
        latest.boxes,
        latest.scrollables,
        adjustHorizontal: false,
      );
      repaintNotifier.tick();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  static bool _scrollParagraphRectIntoView(
    RenderParagraph paragraph,
    List<TextBox> boxes,
    List<ScrollableState> scrollables, {
    required bool adjustHorizontal,
  }) {
    var localRect = boxes.first.toRect();
    for (var i = 1; i < boxes.length; i++) {
      localRect = localRect.expandToInclude(boxes[i].toRect());
    }
    var moved = false;
    var accumulatedDx = 0.0;
    var accumulatedDy = 0.0;
    final ordered = scrollables.reversed.toList(growable: false);
    for (var i = 0; i < ordered.length; i++) {
      final scrollable = ordered[i];
      if (!scrollable.mounted) continue;
      final isHorizontal =
          scrollable.axisDirection == AxisDirection.left ||
          scrollable.axisDirection == AxisDirection.right;
      if (isHorizontal && !adjustHorizontal) continue;
      final viewportRender = scrollable.context.findRenderObject();
      if (viewportRender is! RenderBox || !viewportRender.hasSize) continue;
      final position = scrollable.position;
      if (!position.hasPixels || !position.hasContentDimensions) continue;
      final viewportSize = viewportRender.size;
      final rawRect = MatrixUtils.transformRect(
        paragraph.getTransformTo(viewportRender),
        localRect,
      );
      final shiftedRect = rawRect.shift(Offset(accumulatedDx, accumulatedDy));
      final isOutermost = i == ordered.length - 1;
      if (isHorizontal) {
        const margin = 28.0;
        if (shiftedRect.left >= margin &&
            shiftedRect.right <= viewportSize.width - margin) {
          continue;
        }
        final delta = shiftedRect.center.dx - viewportSize.width * 0.35;
        final next = (position.pixels + delta).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        );
        final actualDelta = next - position.pixels;
        if (actualDelta.abs() > 0.5) {
          position.jumpTo(next);
          accumulatedDx -= actualDelta;
          moved = true;
        }
      } else {
        final topMargin = isOutermost ? 76.0 : 20.0;
        final bottomMargin = isOutermost ? 56.0 : 20.0;
        if (shiftedRect.top >= topMargin &&
            shiftedRect.bottom <= viewportSize.height - bottomMargin) {
          continue;
        }
        final desiredFraction = isOutermost ? 0.38 : 0.45;
        final delta = shiftedRect.center.dy - viewportSize.height * desiredFraction;
        final next = (position.pixels + delta).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        );
        final actualDelta = next - position.pixels;
        if (actualDelta.abs() > 0.5) {
          position.jumpTo(next);
          accumulatedDy -= actualDelta;
          moved = true;
        }
      }
    }
    return moved;
  }

  @override
  void dispose() {
    _disposed = true;
    _navigationToken++;
    _clearSettling();
    historyWindowKey.currentState?.endFindSeek();
    repaintNotifier.dispose();
    super.dispose();
  }
}

class _RepaintTickNotifier extends ChangeNotifier {
  void tick() => notifyListeners();
}

({
  RenderParagraph paragraph,
  List<TextBox> boxes,
  List<ScrollableState> scrollables,
})?
_locateMatchElement(
  BuildContext root,
  RegExp pattern,
  ChatFindMatch target,
) {
  final counters = <(String, String), int>{};
  final targetPathKey = target.segmentPath.join('.');
  ({
    RenderParagraph paragraph,
    List<TextBox> boxes,
    List<ScrollableState> scrollables,
  })?
  result;

  void visit(
    Element element,
    String? messageId,
    List<int> segmentPath,
    List<ScrollableState> scrollables,
  ) {
    if (result != null) return;
    final widget = element.widget;
    if (widget is Offstage && widget.offstage) return;
    var nextMessageId = messageId;
    var nextPath = segmentPath;
    if (widget is MetaData) {
      final meta = widget.metaData;
      if (meta is ChatFindIgnoreMarker) return;
      if (meta is ChatFindMessageMarker) {
        if (meta.messageId != target.messageId && nextMessageId == null) {
          // 跳过无关消息子树。
          return;
        }
        nextMessageId = meta.messageId;
        nextPath = const [];
      } else if (meta is ChatFindSegmentMarker) {
        nextPath = [...segmentPath, meta.segmentIndex];
      }
    }

    var nextScrollables = scrollables;
    if (element is StatefulElement && element.state is ScrollableState) {
      nextScrollables = [...scrollables, element.state as ScrollableState];
    }

    final renderObject = element.renderObject;
    if (nextMessageId == target.messageId && renderObject is RenderParagraph) {
      final pathKey = nextPath.join('.');
      if (pathKey == targetPathKey) {
        final text = renderObject.text.toPlainText();
        if (!_shouldIgnoreParagraph(renderObject, text)) {
          final key = (nextMessageId!, pathKey);
          for (final match in pattern.allMatches(text)) {
            if (match.start == match.end) continue;
            final occ = counters[key] ?? 0;
            counters[key] = occ + 1;
            if (occ == target.occurrenceInSegment) {
              final boxes = renderObject.getBoxesForSelection(
                TextSelection(baseOffset: match.start, extentOffset: match.end),
                boxHeightStyle: ui.BoxHeightStyle.tight,
                boxWidthStyle: ui.BoxWidthStyle.tight,
              );
              result = (
                paragraph: renderObject,
                boxes: boxes,
                scrollables: nextScrollables,
              );
              return;
            }
          }
        }
      }
    }

    element.visitChildren(
      (child) => visit(child, nextMessageId, nextPath, nextScrollables),
    );
  }

  if (root is! Element) return null;
  final fallbackCandidates =
      <
        ({
          RenderParagraph paragraph,
          List<TextBox> boxes,
          List<ScrollableState> scrollables,
        })
      >[];

  void collectFallback(
    Element element,
    String? messageId,
    List<ScrollableState> scrollables,
  ) {
    final widget = element.widget;
    if (widget is Offstage && widget.offstage) return;
    var nextMessageId = messageId;
    if (widget is MetaData) {
      final meta = widget.metaData;
      if (meta is ChatFindIgnoreMarker) return;
      if (meta is ChatFindMessageMarker) {
        if (meta.messageId != target.messageId && nextMessageId == null) return;
        nextMessageId = meta.messageId;
      }
    }
    var nextScrollables = scrollables;
    if (element is StatefulElement && element.state is ScrollableState) {
      nextScrollables = [...scrollables, element.state as ScrollableState];
    }
    final renderObject = element.renderObject;
    if (nextMessageId == target.messageId && renderObject is RenderParagraph) {
      final text = renderObject.text.toPlainText();
      if (!_shouldIgnoreParagraph(renderObject, text)) {
        for (final match in pattern.allMatches(text)) {
          if (match.start == match.end) continue;
          final boxes = renderObject.getBoxesForSelection(
            TextSelection(baseOffset: match.start, extentOffset: match.end),
            boxHeightStyle: ui.BoxHeightStyle.tight,
            boxWidthStyle: ui.BoxWidthStyle.tight,
          );
          if (boxes.isNotEmpty) {
            fallbackCandidates.add((
              paragraph: renderObject,
              boxes: boxes,
              scrollables: nextScrollables,
            ));
          }
        }
      }
    }
    element.visitChildren(
      (child) => collectFallback(child, nextMessageId, nextScrollables),
    );
  }

  visit(root, null, const [], const []);
  if (result != null) return result;
  collectFallback(root, null, const []);
  if (fallbackCandidates.isEmpty) return null;
  final idx = target.occurrenceInSegment.clamp(0, fallbackCandidates.length - 1);
  return fallbackCandidates[idx];
}

bool _shouldIgnoreParagraph(RenderParagraph paragraph, String text) {
  if (text.isEmpty || text == '\u2022') return true;
  final span = paragraph.text;
  final font = span is TextSpan ? span.style?.fontFamily : null;
  if (font != null && font.contains('Material')) return true;
  var hasNonIconRune = false;
  for (final rune in text.runes) {
    if (rune < 0xE000 || rune > 0xF8FF) {
      hasNonIconRune = true;
      break;
    }
  }
  return !hasNonIconRune;
}

class ChatFindHighlightOverlay extends StatelessWidget {
  const ChatFindHighlightOverlay({
    super.key,
    required this.controller,
    required this.theme,
  });

  final ChatFindController controller;
  final AppTheme theme;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      if (!controller.isOpen ||
          controller.pattern == null ||
          controller.matches.isEmpty) {
        return const SizedBox.shrink();
      }
      return RepaintBoundary(
        child: CustomPaint(
          key: controller.paintKey,
          painter: _ChatFindHighlightPainter(
            controller: controller,
            theme: theme,
            repaint: Listenable.merge([
              controller,
              controller.repaintNotifier,
            ]),
          ),
          child: const SizedBox.expand(),
        ),
      );
    },
  );
}

class _ChatFindHighlightPainter extends CustomPainter {
  _ChatFindHighlightPainter({
    required this.controller,
    required this.theme,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final ChatFindController controller;
  final AppTheme theme;

  @override
  void paint(Canvas canvas, Size size) {
    final compiled = controller.pattern;
    if (!controller.isOpen ||
        compiled == null ||
        controller.matches.isEmpty ||
        size.isEmpty) {
      return;
    }
    final scopeRender = controller.scopeKey.currentContext?.findRenderObject();
    final overlayRender = controller.paintKey.currentContext?.findRenderObject();
    if (scopeRender == null ||
        overlayRender is! RenderBox ||
        !overlayRender.attached) {
      return;
    }

    final overlayBounds = Offset.zero & size;
    final active = controller.activeMatch;
    final isDark = theme.lightProgress < 0.5;
    final highlight = theme.warningColor;
    final matchFill = Paint()
      ..color = highlight.withValues(alpha: isDark ? 0.22 : 0.16);
    final activeFill = Paint()
      ..color = highlight.withValues(alpha: isDark ? 0.34 : 0.26);
    // 全橙色区分并沿用全应用统一的 1.0 描边粗细，避免与鼠标紫色划词选区混淆。
    final activeBorder = Paint()
      ..color = highlight
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final counters = <(String, String), int>{};

    void visit(
      RenderObject node,
      String? messageId,
      List<int> segmentPath,
      Rect clip,
    ) {
      if (node is RenderOffstage && node.offstage) return;
      var nextMessageId = messageId;
      var nextPath = segmentPath;
      if (node is RenderMetaData) {
        final meta = node.metaData;
        if (meta is ChatFindIgnoreMarker) return;
        if (meta is ChatFindMessageMarker) {
          if (node.hasSize) {
            final msgBounds = MatrixUtils.transformRect(
              node.getTransformTo(overlayRender),
              Offset.zero & node.size,
            );
            if (!msgBounds.overlaps(clip)) return;
          }
          nextMessageId = meta.messageId;
          nextPath = const [];
        } else if (meta is ChatFindSegmentMarker) {
          if (node.hasSize) {
            final segBounds = MatrixUtils.transformRect(
              node.getTransformTo(overlayRender),
              Offset.zero & node.size,
            );
            if (!segBounds.overlaps(clip)) return;
          }
          nextPath = [...segmentPath, meta.segmentIndex];
        }
      }

      var nextClip = clip;
      if (node is RenderBox && node.hasSize && _clipsContent(node)) {
        final nodeBounds = MatrixUtils.transformRect(
          node.getTransformTo(overlayRender),
          _clipRectForBox(node),
        );
        nextClip = clip.intersect(nodeBounds);
        if (nextClip.isEmpty) return;
      }

      if (nextMessageId != null && node is RenderParagraph) {
        if (!node.hasSize || node.size.isEmpty) return;
        final text = node.text.toPlainText();
        if (!_shouldIgnoreParagraph(node, text)) {
          final paraTransform = node.getTransformTo(overlayRender);
          final paraRect = MatrixUtils.transformRect(
            paraTransform,
            Offset.zero & node.size,
          );
          final visible = paraRect.overlaps(nextClip);
          final pathKey = nextPath.join('.');
          final key = (nextMessageId, pathKey);
          for (final match in compiled.allMatches(text)) {
            if (match.start == match.end) continue;
            final occ = counters[key] ?? 0;
            counters[key] = occ + 1;
            if (!visible) continue;
            final isActive =
                active != null &&
                active.messageId == nextMessageId &&
                listEquals(active.segmentPath, nextPath) &&
                active.occurrenceInSegment == occ;
            final boxes = node.getBoxesForSelection(
              TextSelection(baseOffset: match.start, extentOffset: match.end),
              boxHeightStyle: ui.BoxHeightStyle.tight,
              boxWidthStyle: ui.BoxWidthStyle.tight,
            );
            final mergedRects = mergeChatFindLineRects(boxes);
            if (mergedRects.isEmpty) continue;
            canvas.save();
            canvas.clipRect(nextClip);
            for (final localRect in mergedRects) {
              final rect = MatrixUtils.transformRect(paraTransform, localRect);
              final rrect = RRect.fromRectAndRadius(
                rect.inflate(0.5),
                const Radius.circular(3),
              );
              canvas.drawRRect(rrect, isActive ? activeFill : matchFill);
              if (isActive) {
                canvas.drawRRect(rrect, activeBorder);
              }
            }
            canvas.restore();
          }
        }
        return;
      }

      node.visitChildren(
        (child) => visit(child, nextMessageId, nextPath, nextClip),
      );
    }

    visit(scopeRender, null, const [], overlayBounds);
  }

  static bool _clipsContent(RenderBox box) {
    if (box is RenderClipRect) return box.clipBehavior != Clip.none;
    if (box is RenderClipRRect) return box.clipBehavior != Clip.none;
    if (box is RenderAbstractViewport) return true;
    return false;
  }

  static Rect _clipRectForBox(RenderBox box) {
    if (box is RenderClipRect && box.clipper != null) {
      return box.clipper!.getClip(box.size);
    }
    if (box is RenderClipRRect && box.clipper != null) {
      return box.clipper!.getClip(box.size).outerRect;
    }
    return Offset.zero & box.size;
  }

  @override
  bool shouldRepaint(_ChatFindHighlightPainter oldDelegate) =>
      !identical(oldDelegate.controller, controller) ||
      oldDelegate.theme != theme;
}

/// 将同一匹配在单行内被拆分成多段字形的 TextBox 合并为连续矩形，避免单字单独套框。
List<Rect> mergeChatFindLineRects(List<ui.TextBox> boxes) {
  final merged = <Rect>[];
  for (final box in boxes) {
    final rect = box.toRect();
    if (rect.width <= 0 || rect.height <= 0) continue;
    if (merged.isEmpty) {
      merged.add(rect);
      continue;
    }
    final prev = merged.last;
    final verticalOverlap =
        math.min(prev.bottom, rect.bottom) - math.max(prev.top, rect.top);
    final minHeight = math.min(prev.height, rect.height);
    if (verticalOverlap > minHeight * 0.4) {
      merged[merged.length - 1] = prev.expandToInclude(rect);
    } else {
      merged.add(rect);
    }
  }
  return merged;
}

/// 在无法获取具体高度时保底将矩形边界保持为有限值。
double clampFindOffset(double offset, double min, double max) =>
    math.min(max, math.max(min, offset));
