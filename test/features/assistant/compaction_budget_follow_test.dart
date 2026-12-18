import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/state/agent_workspace_provider.dart';

import 'assistant_test_scope.dart';

void main() {
  test(
    'compaction budget follows chat and retains independent values',
    () async {
      final scope = await createAssistantTestScope(
        theme: ThemeProvider(),
        language: LanguageProvider(),
        shell: AppShellProvider(),
        splitView: SplitViewProvider(),
      );
      addTearDown(scope.dispose);
      final p = scope.provider;
      await p.initialized;
      p.contextBudgetTokens = 10000;
      p.contextCompactionPercent = 80;
      p.compactionModelContextWindowTokens = 5000;
      p.compactionModelContextPercent = 60;
      expect(p.compactionModelRequestBudget, 8000);
      p.contextBudgetTokens = 12000;
      p.contextCompactionPercent = 75;
      expect(p.compactionModelRequestBudget, 9000);
      p.compactionFollowsChat = false;
      expect(p.compactionModelRequestBudget, 3000);
      final saved = p.snapshotWorkspaceConversation();
      final restored = p.forkForWorkspace();
      addTearDown(restored.dispose);
      restored.restoreWorkspaceConversation(saved);
      expect(restored.compactionModelRequestBudget, 3000);
      restored.compactionFollowsChat = true;
      expect(restored.compactionModelRequestBudget, 9000);
      restored.compactionFollowsChat = false;
      expect(restored.compactionModelRequestBudget, 3000);
    },
  );
  test(
    'creation saves switches and independent budgets for primary and child',
    () async {
      final theme = ThemeProvider();
      final language = LanguageProvider();
      final shell = AppShellProvider();
      final split = SplitViewProvider();
      final scope = await createAssistantTestScope(
        theme: theme,
        language: language,
        shell: shell,
        splitView: split,
      );
      await scope.provider.initialized;
      await scope.provider.saveService(
        name: 'Test',
        baseUrl: 'https://example.test/v1',
        protocol: AiApiProtocol.openAiChatCompletions,
        models: ['test-model'],
        apiKey: 'test',
      );
      final workspaces = AiWorkspaceProvider(scope.provider);
      addTearDown(() {
        workspaces.dispose();
        scope.dispose();
        theme.dispose();
        language.dispose();
        shell.dispose();
        split.dispose();
      });
      for (final field in ['approval', 'memory', 'compaction']) {
        await expectLater(
          workspaces.createPrimary(
            title: 'Missing', task: '',
            approvalFollowsChat: field != 'approval',
            memoryFollowsChat: field != 'memory',
            compactionFollowsChat: field != 'compaction',
          ),
          throwsStateError,
        );
      }
      expect(workspaces.sessions, isEmpty);
      final invalid = (
        serviceId: scope.provider.selectedService!.id,
        model: 'missing-model',
        reasoningEffort: null,
        processingSpeed: null,
      );
      await expectLater(
        workspaces.createPrimary(
          title: 'Unavailable', task: '', approvalFollowsChat: false,
          auxiliaryModels: (approval: invalid, memory: null, compaction: null),
        ),
        throwsStateError,
      );
      expect(workspaces.sessions, isEmpty);
      final selection = (
        serviceId: scope.provider.selectedService!.id,
        model: 'test-model',
        reasoningEffort: null,
        processingSpeed: null,
      );
      final root = await workspaces.createPrimary(
        auxiliaryModels: (approval: selection, memory: selection, compaction: selection),
        title: 'Root',
        task: '',
        contextBudgetTokens: 10000,
        contextCompactionPercent: 80,
        approvalFollowsChat: false,
        memoryFollowsChat: false,
        compactionFollowsChat: false,
        compactionModelContextWindowTokens: 6000,
        compactionModelContextPercent: 50,
      );
      await expectLater(
        workspaces.create(
          title: 'Invalid child', task: 'Work', parentId: root.id,
          startImmediately: false,
          auxiliaryModels: (approval: null, memory: selection, compaction: selection),
        ),
        throwsStateError,
      );
      expect(workspaces.sessions, hasLength(1));
      expect(root.assistant.approvalFollowsChat, isFalse);
      expect(root.assistant.memoryFollowsChat, isFalse);
      expect(root.assistant.compactionFollowsChat, isFalse);
      expect(root.assistant.compactionModelRequestBudget, 3000);
      final child = await workspaces.create(
        title: 'Child',
        task: 'Work',
        parentId: root.id,
        startImmediately: false,
        compactionFollowsChat: true,
        compactionModelContextWindowTokens: 7000,
        compactionModelContextPercent: 60,
      );
      expect(child.assistant.approvalFollowsChat, isFalse);
      expect(child.assistant.memoryFollowsChat, isFalse);
      expect(child.assistant.compactionModelRequestBudget, 8000);
      child.assistant.compactionFollowsChat = false;
      expect(child.assistant.compactionModelRequestBudget, 4200);
      final snapshot = child.assistant.snapshotWorkspaceConversation();
      final restored = child.assistant.forkForWorkspace();
      addTearDown(restored.dispose);
      restored.restoreWorkspaceConversation(snapshot);
      expect(restored.compactionFollowsChat, isFalse);
      expect(restored.compactionModelRequestBudget, 4200);
      await expectLater(
        workspaces.createPrimary(
          title: 'Invalid',
          task: '',
          compactionModelContextPercent: 101,
        ),
        throwsRangeError,
      );
    },
  );
}
