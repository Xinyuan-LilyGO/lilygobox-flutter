import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/domain/reasoning.dart';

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
        processingSpeed: null,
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
      processingSpeed: AiProcessingSpeed.fast,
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

  test(
    'auxiliary models preserve independent processingSpeed per role',
    () async {
      final p = scope.provider;
      final id = await p.saveService(
        name: 'Responses',
        protocol: AiApiProtocol.openAiResponses,
        baseUrl: 'https://api.example.test/v1',
        models: ['gpt-6.2-sol'],
        apiKey: 'test-key',
      );
      final approval = (
        serviceId: id,
        model: 'gpt-6.2-sol',
        reasoningEffort: AiReasoningEffort.low,
        processingSpeed: AiProcessingSpeed.ultrafast,
      );
    final memory = (
      serviceId: id,
      model: 'gpt-6.2-sol',
      reasoningEffort: AiReasoningEffort.medium,
      processingSpeed: AiProcessingSpeed.standard,
    );
    final compaction = (
      serviceId: id,
      model: 'gpt-6.2-sol',
      reasoningEffort: AiReasoningEffort.high,
      processingSpeed: AiProcessingSpeed.fast,
    );
    p.selectApprovalModel(approval);
    p.selectMemoryModel(memory);
    p.selectCompactionModel(compaction);
    expect(p.auxiliaryModelSpeed(approval), AiProcessingSpeed.ultrafast);
    expect(p.auxiliaryModelSpeed(memory), AiProcessingSpeed.standard);
    expect(p.auxiliaryModelSpeed(compaction), AiProcessingSpeed.fast);

    final copy = p.forkForWorkspace();
    addTearDown(copy.dispose);
    copy.restoreWorkspaceConversation(p.snapshotWorkspaceConversation());
    expect(copy.auxiliaryModels.approval, approval);
    expect(copy.auxiliaryModels.memory, memory);
    expect(copy.auxiliaryModels.compaction, compaction);
  });

  test(
    'creationModelsAvailable ignores memory model when autoSaveMemory is off',
    () async {
      final p = scope.provider;
      final id = await p.saveService(
        name: 'Chat',
        protocol: AiApiProtocol.openAiResponses,
        baseUrl: 'https://api.example.test/v1',
        models: ['gpt-6.2-sol'],
        apiKey: 'test-key',
      );
      await p.selectModel(id, 'gpt-6.2-sol');
      p.memoryFollowsChat = false;
      p.selectMemoryModel((
        serviceId: 'missing',
        model: 'missing',
        reasoningEffort: null,
        processingSpeed: null,
      ));
      expect(p.creationModelsAvailable, isFalse);
      p.autoSaveMemory = false;
      expect(p.creationModelsAvailable, isTrue);
    },
  );
}
