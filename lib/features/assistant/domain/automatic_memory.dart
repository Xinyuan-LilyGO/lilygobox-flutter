import 'dart:convert';

import '../data/context_compaction.dart';

/// Keep automatic extraction conservative. Explicit saves bypass this policy.
final _transient = RegExp(
  r'尚未完成|暂不执行|待验证|已修复|已完成|已通过|本次修改|下一步|当前进度|等待测试|'
  r'\b(?:work in progress|tests? passed|just fixed|pending verification|not yet complete|this turn)\b',
  caseSensitive: false,
);
final _detail = RegExp(
  r'\d+(?:\.\d+)?\s*(?:px|ms|毫秒)|FontWeight\.w\d+|\.dart:\d+',
  caseSensitive: false,
);
final _lasting = RegExp(
  r'记住|以后|始终|长期|统一规范|默认|偏好|\b(?:remember|always|prefer|default|future)\b',
  caseSensitive: false,
);

bool retainAutomaticMemory(String fact, String userText) {
  if (_transient.hasMatch(fact)) return false;
  if (RegExp(r'不要记住|不用记住|别记住|只问|只是问|问一下|问下|先不改|不改代码').hasMatch(userText)) {
    return false;
  }
  if (_lasting.hasMatch(userText)) return true;
  if (_detail.hasMatch(fact)) return false;
  return !RegExp(r'[？?]$').hasMatch(userText.trim());
}

// Preserve numbers, negations and code punctuation: different values are not duplicates.
String _key(String text) => text
    .trim()
    .replaceFirst(RegExp(r'[。.]$'), '')
    .replaceFirst(RegExp(r'^用户(?:希望|要求|偏好|喜欢)'), '')
    .replaceAll('缺省', '默认')
    .replaceAll('启用', '开启')
    .replaceAll('禁用', '关闭')
    .replaceAll(RegExp(r'\s+'), ' ');

bool coveredAutomaticFact(String fact, Iterable<String> known) {
  final key = _key(fact);
  return known.any((text) => _key(text) == key);
}

bool isAutomaticMemory(Object? source) {
  if (source is! String || !source.startsWith('{')) return false;
  try {
    final data = jsonDecode(source);
    return data is Map && data['automatic'] == true;
  } on FormatException {
    return false;
  }
}

// Only resolve explicit opposing defaults for an otherwise identical subject.
String? _topic(String key) {
  final match = RegExp(r'^([^，。；,;]{0,40})默认(?:开启|关闭)([^，。；,;]{0,40})$')
      .firstMatch(key);
  if (match == null || (match[1]!.isEmpty && match[2]!.isEmpty)) return null;
  return '${match[1]}默认*${match[2]}';
}

/// Collapse overlapping automatic references at read time, never edit stored rows.
List<Map<String, Object?>> selectMemoryReferences(
  List<Map<String, Object?>> found, {
  int limit = 24,
  int? tokenBudget,
}) {
  final selected = <Map<String, Object?>>[];
  final keys = <String>{};
  final topics = <String>{};
  final automatic =
      found.where((row) => isAutomaticMemory(row['source'])).toList()..sort(
        (a, b) => (b['updated'] as String? ?? '').compareTo(
          a['updated'] as String? ?? '',
        ),
      );
  final keep = <Map<String, Object?>>{};
  for (final row in [
    ...found.where((row) => !isAutomaticMemory(row['source'])),
    ...automatic,
  ]) {
    final fact = row['content'] as String;
    final key = _key(fact);
    final topic = _topic(key);
    if (isAutomaticMemory(row['source']) &&
        (_transient.hasMatch(fact) ||
            keys.contains(key) ||
            (topic != null && topics.contains(topic)))) {
      continue;
    }
    keys.add(key);
    if (topic != null) topics.add(topic);
    keep.add(row);
  }
  var remaining = tokenBudget;
  for (final row in found) {
    if (!keep.contains(row)) continue;
    final cost = estimateContextTokens('[${row['id']}] ${row['content']}');
    if (remaining != null && cost > remaining) continue;
    selected.add(row);
    if (remaining != null) remaining -= cost;
    if (selected.length >= limit) break;
  }
  return selected;
}

/// Bounded lexical terms shared by retrieval and continuation detection.
List<String> memorySearchTerms(String query) {
  final terms = <String>{};
  const common = {
    '的',
    '了',
    '吗',
    '呢',
    '吧',
    'the',
    'and',
    'for',
    'this',
    'that',
    'with',
    'you',
    'your',
    'can',
    'please',
    'is',
    'it',
    'to',
    'of',
    'a',
    'an',
    'i',
    'in',
    'on',
    'do',
    'what',
    'how',
    'we',
  };
  for (final match in RegExp(
    r'[A-Za-z0-9_]+|[一-鿿]+',
  ).allMatches(query.toLowerCase())) {
    final word = match.group(0)!;
    if (common.contains(word)) continue;
    if (RegExp(r'^[一-鿿]+$').hasMatch(word) && word.length > 3) {
      for (var i = 0; i <= word.length - 3 && terms.length < 128; i++) {
        terms.add(word.substring(i, i + 3));
      }
    } else {
      terms.add(word);
    }
    if (terms.length >= 128) break;
  }
  return terms.toList();
}

bool memoryContinuation(String text) =>
    memorySearchTerms(text).isEmpty ||
    RegExp(
      r'^(继续(?:吧|做|执行|刚才的任务)?|接着(?:做|来)?|好的?|行|可以|嗯+|对|没错|是的|continue|go ahead|ok(?:ay)?|yes|proceed)[\s。！!？?，,]*$',
      caseSensitive: false,
    ).hasMatch(text.trim());

bool explicitMemoryCorrection(String text) => RegExp(
  r'以后|今后|改为|改成|更正|纠正|现在默认|不再|不需要|不喜欢|不要再|记错|instead|from now on|no longer|change (?:to|my)|correction|actually|prefer',
  caseSensitive: false,
).hasMatch(text);

/// Require every source fact to remain recognizable in an automatic merge.
bool memoryMergePreserves(String replacement, Iterable<String> originals) {
  final normalized = _key(replacement);
  return originals.every((original) => normalized.contains(_key(original)));
}
