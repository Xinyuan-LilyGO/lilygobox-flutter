import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/provider.dart';

import 'assistant_test_scope.dart';

void main() {
  late AssistantTestScope scope;
  setUp(() async {
    scope = await createAssistantTestScope(
      theme: ThemeProvider(),
      language: LanguageProvider(),
      shell: AppShellProvider(),
      splitView: SplitViewProvider(),
    );
    await scope.provider.initialized;
  });
  tearDown(() => scope.dispose());

  test(
    'follow defaults and independent choices survive switches and forks',
    () {
      final p = scope.provider;
      expect(
        [p.approvalFollowsChat, p.compactionFollowsChat, p.memoryFollowsChat],
        [true, true, true],
      );
      const selection = (
        serviceId: 'independent',
        model: 'model',
        reasoningEffort: null,
      );
      p.selectApprovalModel(selection);
      p.selectCompactionModel(selection);
      p.selectMemoryModel(selection);
      p.approvalFollowsChat = false;
      p.compactionFollowsChat = false;
      p.memoryFollowsChat = false;
      p.approvalFollowsChat = true;
      expect(p.auxiliaryModels.approval, selection);
      final child = p.forkForWorkspace();
      addTearDown(child.dispose);
      expect(
        [
          child.approvalFollowsChat,
          child.compactionFollowsChat,
          child.memoryFollowsChat,
        ],
        [true, false, false],
      );
      final branch = p.snapshotConversationFork();
      final restored = p.forkForWorkspace();
      addTearDown(restored.dispose);
      restored.restoreConversationFork(branch);
      expect(restored.auxiliaryModels, p.auxiliaryModels);
      expect(restored.memoryFollowsChat, false);
    },
  );

  test('snapshot round trip preserves switches and ignores legacy fields', () {
    final p = scope.provider;
    const selection = (
      serviceId: 'independent',
      model: 'model',
      reasoningEffort: null,
    );
    p.selectMemoryModel(selection);
    p.memoryFollowsChat = false;
    final copy = p.forkForWorkspace();
    addTearDown(copy.dispose);
    copy.restoreWorkspaceConversation(p.snapshotWorkspaceConversation());
    expect(copy.memoryFollowsChat, false);
    expect(copy.auxiliaryModels.memory, selection);
    final old = p.forkForWorkspace();
    addTearDown(old.dispose);
    old.restoreWorkspaceConversation({
      'messages': <Object>[],
      'history': <Object>[],
      'memoryModel': {'serviceId': 'old', 'model': 'old'},
    });
    expect(old.memoryFollowsChat, true);
    expect(old.auxiliaryModels.memory, isNull);
  });
}
