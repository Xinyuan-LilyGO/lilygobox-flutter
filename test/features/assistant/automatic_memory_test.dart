import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/features/assistant/domain/automatic_memory.dart';

Map<String, Object?> row(
  String content,
  String updated, {
  bool manual = false,
}) => {
  'content': content,
  'updated': updated,
  'source': manual ? '' : '{"automatic":true}',
};
void main() {
  test('临时进度、普通问答与一次性尺寸不自动保存', () {
    expect(retainAutomaticMemory('已完成测试', '检查测试'), isFalse);
    expect(retainAutomaticMemory('支持中文', '支持什么语言？'), isFalse);
    expect(retainAutomaticMemory('间距 4px', '改一下间距'), isFalse);
    expect(retainAutomaticMemory('间距 4px', '以后统一用 4px'), isTrue);
    expect(retainAutomaticMemory('间距 4px', '不用记住默认间距'), isFalse);
  });
  test('常见同义表达合并，保留不同值和否定', () {
    expect(coveredAutomaticFact('用户希望缺省启用通知。', ['默认开启通知']), isTrue);
    expect(coveredAutomaticFact('间距 4px', ['间距 6px']), isFalse);
    expect(coveredAutomaticFact('不启用通知', ['启用通知']), isFalse);
  });
  test('自动默认值按更新时间选取且不修改输入', () {
    final old = row('默认开启通知', '2025'),
        recent = row('默认关闭通知', '2026'),
        other = row('默认开启声音', '2024');
    final rows = [old, other, recent];
    expect(selectMemoryReferences(rows), [other, recent]);
    expect(rows, [old, other, recent]);
    expect(old['content'], '默认开启通知');
  });
  test('手动来源优先，仅过滤自动进度', () {
    final manual = row('通知默认开启', '2024', manual: true),
        progress = row('已完成测试', '2024', manual: true);
    expect(
      selectMemoryReferences([
        row('通知默认关闭', '2026'),
        row('已修复问题', '2026'),
        manual,
        progress,
      ]),
      [manual, progress],
    );
  });
}
