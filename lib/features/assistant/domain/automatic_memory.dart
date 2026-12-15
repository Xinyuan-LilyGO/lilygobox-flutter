import 'dart:convert';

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

bool _automatic(Object? source) {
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
  List<Map<String, Object?>> found,
) {
  final selected = <Map<String, Object?>>[];
  final keys = <String>{};
  final topics = <String>{};
  final automatic = found.where((row) => _automatic(row['source'])).toList()
    ..sort(
      (a, b) => (b['updated'] as String? ?? '').compareTo(
        a['updated'] as String? ?? '',
      ),
    );
  final keep = <Map<String, Object?>>{};
  for (final row in [
    ...found.where((row) => !_automatic(row['source'])),
    ...automatic,
  ]) {
    final fact = row['content'] as String;
    final key = _key(fact);
    final topic = _topic(key);
    if (_automatic(row['source']) &&
        (_transient.hasMatch(fact) ||
            keys.contains(key) ||
            (topic != null && topics.contains(topic)))) {
      continue;
    }
    keys.add(key);
    if (topic != null) topics.add(topic);
    keep.add(row);
  }
  for (final row in found) {
    if (keep.contains(row)) selected.add(row);
    if (selected.length == 8) break;
  }
  return selected;
}
