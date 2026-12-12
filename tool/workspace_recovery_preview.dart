/// 独立的卡片恢复演示。只使用内存数据库、内存偏好和测试凭证存储。
library;

import 'package:lilygobox/app/navigation/provider.dart';
import 'package:lilygobox/app/shell/state/provider.dart';
import 'package:lilygobox/core/l10n/delegates.dart';
import 'package:lilygobox/core/l10n/language_provider.dart';
import 'package:lilygobox/core/layout/split_view_provider.dart';
import 'package:lilygobox/core/theme/material_palette.dart';
import 'package:lilygobox/core/theme/provider.dart';
import 'package:lilygobox/features/assistant/data/agent_storage.dart';
import 'package:lilygobox/features/assistant/data/conversation_codec.dart';
import 'package:lilygobox/features/assistant/domain/models.dart';
import 'package:lilygobox/features/assistant/presentation/pages/task_topology_page.dart';
import 'package:lilygobox/features/assistant/state/agent_workspace_provider.dart';
import 'package:lilygobox/generated/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../test/features/assistant/assistant_test_scope.dart';

class _DemoStorage extends AgentStorage {
  _DemoStorage() : super(path: ':memory:');

  int _failures = 2;

  @override
  Future<Object?> request(
    String operation, [
    Map<String, Object?> args = const {},
  ]) async {
    final data = await super.request(operation, args);
    // 只在启动和第一次重读时向解码器返回重复的消息 ID，不破坏底层记录。
    if (_failures > 0 && data is Map) {
      final conversation = switch (operation) {
        'readWorkflowData' when args['isolateConversations'] == true =>
          (data['sessions'] as List).first['conversation'] as Map,
        'readConversation' when args['id'] == '100-0' => data,
        _ => null,
      };
      if (conversation != null) {
        _failures--;
        final messages = conversation['messages'] as List;
        conversation['messages'] = [...messages, messages.first];
      }
    }
    return data;
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final theme = ThemeProvider();
  final language = LanguageProvider();
  final shell = AppShellProvider();
  final split = SplitViewProvider();
  final storage = _DemoStorage();
  const titles = ['恢复测试 · 主卡', '恢复测试 · 下级', '正常对照卡'];
  await storage.saveWorkflow({
    'version': 1,
    'connections': [],
    'canvas': {
      '100-0': [160, 140],
      '100-1': [550, 140],
      '100-2': [160, 360],
    },
    'sessions': [
      for (final (i, title) in titles.indexed)
        {
          'id': '100-$i',
          'title': title,
          'kind': i == 1 ? 'permanent' : 'primary',
          'parentId': i == 1 ? '100-0' : null,
          'task': '',
          'conversation': {
            'serviceId': '',
            'model': '',
            'messages': [
              ConversationCodec.message(
                AiMessage(
                  id: 'demo-$i',
                  role: 'assistant',
                  content: '$title：这是预先保存的测试消息。',
                ),
              ),
            ],
            'history': [],
          },
        },
    ],
  });
  final scope = await createAssistantTestScope(
    theme: theme,
    language: language,
    shell: shell,
    splitView: split,
    storage: storage,
  );
  final workspace = AiWorkspaceProvider(scope.provider);
  await workspace.initialized;
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: theme),
        ChangeNotifierProvider.value(value: shell),
        ChangeNotifierProvider.value(value: split),
        ChangeNotifierProvider.value(value: language),
        ChangeNotifierProvider.value(value: scope.preferences),
        ChangeNotifierProvider.value(value: scope.provider),
        ChangeNotifierProvider.value(value: workspace),
        ChangeNotifierProvider(create: (_) => AppNavigationProvider()),
      ],
      child: MaterialApp(
        theme: ThemeData(colorScheme: theme.themeData.materialColors),
        debugShowCheckedModeBanner: false,
        localizationsDelegates: appLocalizationDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: const Scaffold(
          body: Column(
            children: [
              Padding(
                padding: EdgeInsets.all(10),
                child: Text(
                  '隔离演示 · 关闭即清空　｜　主卡第一次重载仍失败，第二次连同下级恢复。右键空白处可测试导入。',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13),
                ),
              ),
              Expanded(child: TaskTopologyPage()),
            ],
          ),
        ),
      ),
    ),
  );
}
