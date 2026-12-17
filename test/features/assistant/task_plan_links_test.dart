import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/domain/task_plan.dart';
import 'package:lilygobox/features/assistant/domain/task_plan_links.dart';

void main() {
  test('only verified creation is deletable; guidance shares a root, other tasks do not', () {
    const ops = [
      {'op': 'create', 'title': 'step'},
    ];
    final plan = const TaskPlan.empty().apply(
      ops,
      expectedRevision: 0,
      user: false,
      newGroupTitle: 'Test',
    );
    AiMessage input(String id, [String? parent]) =>
        AiMessage(id: id, role: 'user', content: 'task', flowInputId: parent);
    AiMessage reply(String id, {bool created = false, String? result}) =>
        AiMessage(
          id: 'r$id',
          role: 'assistant',
          content: '',
          flowInputId: id,
          processingSteps: [
            AiProcessingStep(
              name: 'manage_tasks',
              arguments: created
                  ? {'revision': 0, 'operations': ops}
                  : {'groupId': 'g1'},
              succeeded: true,
              output:
                  result ??
                  '{'
                      '"groupId":"g1","revision":2}',
            ),
          ],
        );
    final records = [
      input('u'),
      reply('u', created: true),
      input('g', 'u'),
      reply('g'),
    ];
    final links = TaskPlanLinks(records, plan);
    expect(links.plansFor('u').single.groupId, 'g1');
    expect(links.deletableFor('u'), {'g1'});
    final shared = TaskPlanLinks([...records, input('b'), reply('b')], plan);
    expect(shared.plansFor('b').single.groupId, 'g1');
    expect(shared.deletableFor('u'), isEmpty);
    expect(shared.deletableFor('b'), isEmpty);
    expect(
      TaskPlanLinks([
        ...records,
        input('x'),
        reply('x', result: 'truncated'),
      ], plan).deletableFor('u'),
      isEmpty,
    );
    expect(
      TaskPlanLinks([input('u'), reply('u')], plan).deletableFor('u'),
      isEmpty,
    );
  });
}
