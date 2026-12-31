import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

import '../../../../core/context_menu/right_click_menu.dart';
import '../../../../core/context_menu/text_selection_menu.dart';
import '../../../../core/files/zstd_file.dart';
import '../../../../core/keyboard/shortcut_modifiers.dart';
import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/widgets/action_button.dart';
import '../../../../core/widgets/app_notice.dart';
import '../../../../core/widgets/app_scroll_behavior.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/card_selection.dart';
import '../../../../core/widgets/confirmation_dialog.dart';
import '../../../../core/widgets/desktop_card_selection.dart';
import '../../../../core/widgets/dialog_style.dart';
import '../../../../core/widgets/interaction_decoration.dart';
import '../../../../core/widgets/menu_item_surface.dart';
import '../../../../core/widgets/settings/compact_switch.dart';
import '../../../../core/widgets/settings/fields.dart';
import '../../../../core/widgets/settings/search_field.dart';
import '../../../../core/widgets/settings/select.dart';
import '../../../../core/widgets/title_bar_icon_button.dart';
import '../../../../generated/l10n/app_localizations.dart';
import '../../../settings/presentation/widgets/content_layout.dart';
import '../../../speech/domain/speech_model.dart';
import '../../../speech/state/speech_provider.dart';
import '../../data/media_image_store.dart';
import '../../domain/agent_package_progress.dart';
import '../../state/agent_workspace_provider.dart';
import '../../state/provider.dart' show AiContextCompactionOutcome;
import '../../state/storage_controller.dart';
import 'agent_direct_transfer.dart';
import 'agent_transfer_error.dart';
import 'agent_transfer_progress_dialog.dart';
import 'memory_import_review.dart';
import 'model_selector.dart';
import 'recycle_bin_dialog.dart';
import 'storage_pinned_toolbar.dart';
import 'usage_chart_colors.dart';

enum _StorageManager { memory, context, backup }

const _activityIndicator = SizedBox.square(
  dimension: 18,
  child: CircularProgressIndicator(strokeWidth: 2),
);

class AgentStorageContent extends StatefulWidget {
  const AgentStorageContent({super.key, required this.theme, this.owner})
    : _manager = null;

  const AgentStorageContent._manager({
    required this.theme,
    required this.owner,
    required this._manager,
  });

  final _StorageManager? _manager;
  final AppTheme theme;
  final String? owner;
  @override
  State<AgentStorageContent> createState() => _AgentStorageContentState();
}

class _AgentStorageContentState extends State<AgentStorageContent> {
  late final AgentStorageController controller;
  final search = TextEditingController();
  Timer? _searchDebounce;
  final _memorySelection = DesktopCardSelection();
  final _multi = CardSelection<String>();
  final _memoryScroll = ScrollController();
  final _memoryListFocus = FocusNode(debugLabel: 'memory card selection');
  String? _memorySelectionOwner;
  List<Map<String, Object?>>? _memorySource;
  List<String> _memoryIds = const [];
  Object? _memoryEnvironment;
  final _memoryViews = DesktopCardViewCache();
  final _contextBudget = TextEditingController();
  final _contextPercent = TextEditingController();
  final _compactionBudget = TextEditingController();
  final _compactionPercent = TextEditingController();
  String? _compactionOwner;
  int? _savedCompactionBudget;
  int? _savedCompactionPercent;
  bool _invalidCompactionBudget = false;
  bool _invalidCompactionPercent = false;
  int? _savedPercent;
  bool _invalidPercent = false;
  String? _budgetOwner;
  int? _savedBudget;
  bool _invalidBudget = false;
  String _packageType = 'workflow';
  String? _exportTarget = 'workflow';
  bool _importMode = false;
  bool _includeChildren = false;
  bool _choosingFile = false;
  Future<void>? _overviewRead;
  @override
  void initState() {
    super.initState();
    controller = AgentStorageController(context.read<AiWorkspaceProvider>())
      ..owner = widget.owner ?? ''
      ..resolveOwner();
    controller.addListener(_changed);
    _multi.addListener(_changed);
    if (widget._manager == null) {
      _refreshOverview();
      return;
    }
    if (widget._manager == _StorageManager.memory) {
      _memoryScroll.addListener(_prefetchMemories);
      _refreshMemories();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await controller.workspaces.initialized;
      if (!mounted) return;
      controller.resolveOwner();
      setState(() {});
    });
  }

  Future<void> _openManager(_StorageManager manager) async {
    final owner = await showDialog<String>(
      context: context,
      builder: (_) => AgentStorageContent._manager(
        theme: widget.theme,
        owner: controller.owner,
        manager: manager,
      ),
    );
    if (!mounted) return;
    if (owner != null) controller.owner = owner;
    await _refreshOverview();
  }

  Future<void> _refreshOverview({bool flush = false}) async {
    final read = (_overviewRead ?? Future<void>.value()).then((_) async {
      if (!mounted) return;
      try {
        await controller.workspaces.initialized;
        if (!mounted) return;
        controller.resolveOwner();
        if (flush) await controller.workspaces.flush();
        if (mounted) {
          await controller.refreshStats(
            force: flush,
            readSpeechBytes: context.read<SpeechProvider?>()?.readStorageBytes,
          );
        }
      } catch (error) {
        if (mounted) setState(() => controller.error = error);
      }
    });
    setState(() {
      _overviewRead = read;
      controller.error = null;
    });
    await read;
    if (mounted && identical(_overviewRead, read)) {
      setState(() => _overviewRead = null);
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    controller.removeListener(_changed);
    controller.dispose();
    _searchDebounce?.cancel();
    search.dispose();
    _memoryScroll.dispose();
    _memoryListFocus.dispose();
    _multi.dispose();
    _contextBudget.dispose();
    _contextPercent.dispose();
    _compactionBudget.dispose();
    _compactionPercent.dispose();
    super.dispose();
  }

  Future<void> _refreshMemories({String query = ''}) =>
      controller.refresh(query: query);

  void _prefetchMemories() {
    // 仅监听记忆列表本身。距末尾约两三张卡片时预取一页，失败后由用户重试。
    if (!controller.hasMore ||
        controller.appendingMemories ||
        controller.busy ||
        controller.memoryReadError != null ||
        _memoryScroll.position.extentAfter > 200) {
      return;
    }
    unawaited(controller.loadMore());
  }

  Future<void> _run(Future<void> Function() work) async {
    if (controller.busy) return;
    setState(() {
      controller.busy = true;
      controller.error = null;
    });
    try {
      await work();
    } on AgentPackageCancelled {
      if (mounted) {
        showAppNotice(
          ScaffoldMessenger.of(context),
          context.l10n.agentStorageTransferCancelled,
        );
      }
    } catch (e) {
      controller.error = e;
    } finally {
      if (mounted) {
        setState(() {
          controller.busy = false;
        });
      }
    }
  }

  Future<void> _clean() => _run(() async {
    final l = context.l10n;
    try {
      await controller.workspaces.flush();
      final result =
          await controller.workspaces.main.storage!.request('clean') as Map;
      final refs = await controller.workspaces.main.storage!.request(
        'referencedMediaFiles',
      ) as List;
      final mediaPruned = await MediaImageStore.instance.pruneUnreferenced(
        refs.whereType<String>().toSet(),
      );
      await controller.refreshStats();
      if (!mounted) return;
      final count = (result['objectsRemoved'] as int) + mediaPruned.filesRemoved;
      final bytes = (result['bytesFreed'] as int) + mediaPruned.bytesFreed;
      final message = count > 0
          ? l.agentStorageCleanResult(count, _StorageOverview._size(bytes))
          : bytes > 0
          ? l.agentStorageCleanSpaceResult(_StorageOverview._size(bytes))
          : l.agentStorageCleanNothing;
      showAppNotice(ScaffoldMessenger.of(context), message);
    } catch (_) {
      if (mounted) {
        showAppNotice(ScaffoldMessenger.of(context), l.agentStorageCleanFailed);
      }
      rethrow;
    }
  });

  Future<void> _compact(AiAgentWorkspace selected) => _run(() async {
    final l = context.l10n;
    final before = selected.assistant.estimatedContextTokens;
    try {
      final outcome = await selected.assistant.compactContext();
      if (!mounted) return;
      final message = switch (outcome) {
        AiContextCompactionOutcome.compacted => l.agentStorageCompactResult(
          before,
          selected.assistant.estimatedContextTokens,
        ),
        AiContextCompactionOutcome.insufficientHistory =>
          l.agentStorageCompactTooShort,
        AiContextCompactionOutcome.unavailableModel =>
          l.agentStorageCompactUnavailable,
        AiContextCompactionOutcome.busy => l.aiContextCompactionBusy,
        AiContextCompactionOutcome.cancelled => l.agentStorageCompactCancelled,
        AiContextCompactionOutcome.unchanged => l.agentStorageCompactUnchanged,
      };
      showAppNotice(ScaffoldMessenger.of(context), message);
    } catch (_) {
      if (mounted) {
        showAppNotice(
          ScaffoldMessenger.of(context),
          l.agentStorageCompactFailed,
        );
      }
      rethrow;
    }
  });

  Future<T> _transfer<T>(Future<T> Function() work) async {
    try {
      return await showAgentTransferProgress<T>(
        context: context,
        theme: widget.theme,
        controller: controller,
        work: work,
      );
    } on AgentPackageCancelled {
      rethrow;
    } catch (error) {
      if (mounted) {
        showAppNotice(
          ScaffoldMessenger.of(context),
          agentTransferFailureMessage(context, error),
        );
      }
      rethrow;
    }
  }

  Future<void> _withFilePicker(Future<void> Function() work) async {
    if (_choosingFile || controller.busy) return;
    _choosingFile = true;
    try {
      // 原生对话框已阻止所属窗口交互，无需改变选中颜色。
      await work();
    } catch (error) {
      if (mounted) {
        setState(() => controller.error = error);
        showAppNotice(
          ScaffoldMessenger.of(context),
          agentTransferFailureMessage(context, error),
        );
      }
    } finally {
      _choosingFile = false;
    }
  }

  Future<void> _export(String type, {bool children = false}) => _withFilePicker(
    () async {
      final l = context.l10n;
      final destination = await getSaveLocation(
        suggestedName: controller.suggestedExportName(type, children: children),
        acceptedTypeGroups: [ZstdFile.typeGroup(l.agentStoragePackageType)],
      );
      if (destination == null || !mounted) return;
      await _run(() async {
        await _transfer(
          () => controller.export(destination.path, type, children: children),
        );
        if (mounted) {
          showAppNotice(
            ScaffoldMessenger.of(context),
            l.agentStorageExportSuccess,
          );
        }
      });
    },
  );

  Future<void> _chooseImportPackage() async {
    if (controller.workspaces.sessions.any((s) => s.busy)) {
      showAppNotice(
        ScaffoldMessenger.of(context),
        context.l10n.agentStorageImportAgentsRunning,
      );
      return;
    }
    await _withFilePicker(_readImportPackage);
  }

  Future<void> _readImportPackage() async {
    final l = context.l10n;
    final file = await openFile(
      acceptedTypeGroups: [ZstdFile.typeGroup(l.agentStoragePackageType)],
    );
    if (file == null || !mounted) return;
    await _run(() async {
      var package = await _transfer(() => controller.inspect(file.path));
      if (!mounted) return;
      if (package['type'] == 'memory') {
        final target = await showDialog<String>(
          context: context,
          builder: (_) => _MemoryImportDestination(
            theme: widget.theme,
            workspaces: controller.workspaces,
            owner: controller.owner,
          ),
        );
        if (target == null || !mounted) return;
        if (target == _MemoryImportDestination.newAgent) {
          package = controller.memoryPackageForNewAgent(
            package,
            title: l.agentStorageImportedMemoryAgent,
          );
        } else {
          controller.owner = target;
        }
      }
      await _importSelectedPackage(package);
    });
  }

  Future<void> _importSelectedPackage(Map<String, dynamic> package) async {
    final l = context.l10n;
    final speech = context.read<SpeechProvider?>();
    final plan = await _transfer(() => controller.plan(package));
    if (!mounted) return;
    if (package['type'] == 'memory' &&
        plan.isNotEmpty &&
        !await reviewMemoryImport(context, widget.theme, plan)) {
      return;
    }
    if (!mounted) return;
    await _transfer(() async {
      if (speech != null && !speech.loaded) {
        await speech.load();
      }
      await controller.import(
        package,
        plan: plan,
        speechLibrary: speech?.library ?? SpeechLibrary(),
      );
    });
    if (mounted) {
      showAppNotice(ScaffoldMessenger.of(context), l.agentStorageImportSuccess);
    }
  }

  Future<void> _edit([Map<String, Object?>? memory]) async {
    final owner = controller.owner;
    final value = await showDialog<String>(
      context: context,
      builder: (_) => _MemoryEditor(
        theme: widget.theme,
        initial: memory?['content'] as String? ?? '',
        memoryId: memory?['id'] as String?,
      ),
    );
    if (mounted && value != null && value.trim().isNotEmpty) {
      await _run(
        () => controller.saveMemory(
          value,
          id: memory?['id'] as String?,
          expectedOwner: owner,
        ),
      );
    }
  }

  Widget _button(
    String text,
    IconData icon,
    VoidCallback callback, {
    bool enabled = true,
    bool destructive = false,
    EdgeInsetsGeometry? padding,
  }) => AppActionButton(
    destructive: destructive,
    padding: padding,
    theme: widget.theme,
    label: text,
    icon: icon,
    onPressed: controller.busy || !enabled ? null : callback,
  );
  String _packageLabel(String type) {
    final l = context.l10n;
    return switch (type) {
      'memory' => l.agentStorageMemoryPackage,
      'chat' => l.agentStorageChatPackage,
      'agent' => l.agentStorageAgentPackage,
      'workflow' => l.agentStorageWorkflowPackage,
      _ => throw ArgumentError.value(type, 'type'),
    };
  }

  String _packageDescription(String type) {
    final l = context.l10n;
    return switch (type) {
      'memory' => l.agentStorageMemoryPackageHint,
      'chat' => l.agentStorageChatPackageHint,
      'agent' => l.agentStorageAgentPackageHint,
      'workflow' => l.agentStorageWorkflowPackageHint,
      _ => throw ArgumentError.value(type, 'type'),
    };
  }

  Widget _scopeField(
    AiWorkspaceProvider workspaces, {
    bool forContext = false,
    bool forMemory = false,
  }) {
    final l = context.l10n;
    final theme = widget.theme;
    final selected = workspaces.find(controller.owner);
    final title = forMemory
        ? l.agentStorageScope
        : forContext
        ? l.agentStorageContextScope
        : l.agentStorageAgentTarget;
    final emptyLabel = forMemory || forContext
        ? l.agentStorageNoManagedAgents
        : l.agentStorageNoExportAgents;
    return SettingsField(
      theme: theme,
      title: title,
      description: forMemory ? l.agentStorageMemoryScopeHint : '',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingSelect<String>(
            key: const ValueKey('storage-owner-select'),
            theme: theme,
            surfaceColor: AppDialogStyle.backgroundColor(theme),
            value: selected != null ? controller.owner : '',
            items: [
              if (selected == null)
                DropdownMenuItem(
                  value: '',
                  enabled: false,
                  child: Text(
                    workspaces.sessions.isEmpty
                        ? emptyLabel
                        : l.agentStorageChooseAgent,
                  ),
                ),
              for (final session in workspaces.sessions)
                DropdownMenuItem(
                  value: session.id,
                  child: Text(
                    '${session.id} · ${session.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: controller.busy || workspaces.sessions.isEmpty
                ? null
                : (value) {
                    if (value != null && value.isNotEmpty) {
                      if (controller.owner != value) {
                        _includeChildren = false;
                        _memorySelection.clear();
                        _multi.exit();
                      }
                      controller.owner = value;
                      if (forMemory) {
                        _refreshMemories(query: search.text);
                      } else {
                        setState(() {});
                      }
                    }
                  },
          ),
        ],
      ),
    );
  }

  bool _canIncludeChildren(AiWorkspaceProvider workspaces) =>
      _exportTarget == 'agent' &&
      _packageType == 'agent' &&
      workspaces.childrenOf(controller.owner).isNotEmpty;

  Widget _exportFields(AiWorkspaceProvider workspaces) {
    final l = context.l10n;
    final theme = widget.theme;
    final hasWorkflow = workspaces.sessions.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsField(
          theme: theme,
          title: l.agentStorageExportTarget,
          description: _exportTarget == 'workflow'
              ? '${_packageDescription(_packageType)} ${l.agentStoragePackageKindHint} ${l.agentStorageSensitiveHint}'
              : _packageDescription(_packageType),
          child: SettingSelect<String>(
            key: const ValueKey('storage-export-target'),
            theme: theme,
            surfaceColor: AppDialogStyle.backgroundColor(theme),
            value: _exportTarget ?? '',
            items: [
              DropdownMenuItem(
                value: 'agent',
                child: Text(l.agentStorageAgentTarget),
              ),
              DropdownMenuItem(
                value: 'workflow',
                enabled: hasWorkflow,
                child: Text(
                  hasWorkflow
                      ? l.aiTopologyTitle
                      : l.agentStorageNoExportWorkflow,
                ),
              ),
            ],
            onChanged: controller.busy
                ? null
                : (target) {
                    if (target == null || target.isEmpty) return;
                    setState(() {
                      _exportTarget = target;
                      _packageType = target == 'agent' ? 'agent' : 'workflow';
                      _includeChildren = false;
                    });
                  },
          ),
        ),
        if (_exportTarget == 'agent') ...[
          const SizedBox(height: 20),
          _scopeField(workspaces),
          const SizedBox(height: 20),
          SettingsField(
            theme: theme,
            title: l.agentStoragePackageKind,
            description:
                '${l.agentStoragePackageKindHint} ${l.agentStorageSensitiveHint}',
            child: SettingSelect<String>(
              key: const ValueKey('storage-package-type'),
              theme: theme,
              surfaceColor: AppDialogStyle.backgroundColor(theme),
              value: _packageType,
              items: [
                for (final type in ['agent', 'chat', 'memory'])
                  DropdownMenuItem(
                    value: type,
                    child: Text(
                      type == 'agent'
                          ? l.agentStorageBackupPackage
                          : _packageLabel(type),
                    ),
                  ),
              ],
              onChanged: controller.busy
                  ? null
                  : (type) {
                      if (type != null) {
                        setState(() {
                          _packageType = type;
                          _includeChildren = false;
                        });
                      }
                    },
            ),
          ),
        ],
        if (_canIncludeChildren(workspaces)) ...[
          const SizedBox(height: 12),
          MergeSemantics(
            key: const ValueKey('storage-include-children'),
            child: Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(
                        l.agentStorageIncludeChildren,
                        style: AppDialogStyle.fieldTitleStyle(theme),
                      ),
                      Text(
                        l.agentStorageIncludeChildrenDescription,
                        style: AppDialogStyle.descriptionStyle(theme),
                      ),
                    ],
                  ),
                ),
                CompactSettingSwitch(
                  controlKey: const ValueKey('storage-include-children-switch'),
                  theme: theme,
                  surface: AppDialogStyle.backgroundColor(theme),
                  value: _includeChildren,
                  onChanged: controller.busy
                      ? null
                      : (value) => setState(() => _includeChildren = value),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// 多项分段采用 MD3 Expressive 独立圆角卡片：首尾外角复用 settingsPanel（16 px），
  /// 组内相邻内角复用 formControl（4 px），项间留 2 px 缝隙替代分割线。
  Widget _panel(List<Widget> children) {
    if (children.length == 1) {
      return SettingsPanel(theme: widget.theme, child: children.single);
    }
    final outer = AppCornerRadius.settingsPanel.topLeft;
    final inner = AppCornerRadius.formControl.topLeft;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(height: 2),
          SettingsPanel(
            theme: widget.theme,
            borderRadius: BorderRadius.vertical(
              top: i == 0 ? outer : inner,
              bottom: i == children.length - 1 ? outer : inner,
            ),
            child: children[i],
          ),
        ],
      ],
    );
  }

  Widget _managementRow({
    required String title,
    required String description,
    required String label,
    required VoidCallback? onPressed,
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final text = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: widget.theme.textColorPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              description,
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: widget.theme.textColorTertiary,
              ),
            ),
          ],
        );
        final action = AppActionButton.settings(
          theme: widget.theme,
          label: label,
          onPressed: onPressed,
        );
        return constraints.maxWidth < 360
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [text, const SizedBox(height: 10), action],
              )
            : Row(
                children: [
                  Expanded(child: text),
                  const SizedBox(width: 20),
                  action,
                ],
              );
      },
    ),
  );

  Future<void> _saveContextBudget(AiAgentWorkspace selected) async {
    if (!mounted ||
        controller.busy ||
        controller.workspaces.find(selected.id) != selected) {
      return;
    }
    final value = int.tryParse(_contextBudget.text.trim());
    if (value == null || value <= 0) {
      setState(() => _invalidBudget = true);
      return;
    }
    setState(() {
      _invalidBudget = false;
      selected.assistant.contextBudgetTokens = value;
      _savedBudget = value;
    });
    await _run(controller.workspaces.flush);
  }

  Future<void> _saveContextPercent(AiAgentWorkspace selected) async {
    if (!mounted ||
        controller.busy ||
        controller.workspaces.find(selected.id) != selected) {
      return;
    }
    final value = int.tryParse(_contextPercent.text.trim());
    if (value == null || value < 1 || value > 100) {
      setState(() => _invalidPercent = true);
      return;
    }
    setState(() {
      _invalidPercent = false;
      selected.assistant.contextCompactionPercent = value;
      _savedPercent = value;
    });
    await _run(controller.workspaces.flush);
  }

  Future<void> _saveCompactionBudget(AiAgentWorkspace selected) async {
    if (!mounted ||
        controller.busy ||
        controller.workspaces.find(selected.id) != selected) {
      return;
    }
    final value = int.tryParse(_compactionBudget.text.trim());
    if (value == null || value <= 0) {
      setState(() => _invalidCompactionBudget = true);
      return;
    }
    setState(() {
      _invalidCompactionBudget = false;
      selected.assistant.compactionModelContextWindowTokens = value;
      _savedCompactionBudget = value;
    });
    await _run(controller.workspaces.flush);
  }

  Future<void> _saveCompactionPercent(AiAgentWorkspace selected) async {
    if (!mounted ||
        controller.busy ||
        controller.workspaces.find(selected.id) != selected) {
      return;
    }
    final value = int.tryParse(_compactionPercent.text.trim());
    if (value == null || value < 1 || value > 100) {
      setState(() => _invalidCompactionPercent = true);
      return;
    }
    setState(() {
      _invalidCompactionPercent = false;
      selected.assistant.compactionModelContextPercent = value;
      _savedCompactionPercent = value;
    });
    await _run(controller.workspaces.flush);
  }

  Widget _contextControls(
    AiWorkspaceProvider workspaces,
    AiAgentWorkspace? selected,
  ) {
    final l = context.l10n;
    final theme = widget.theme;
    if (selected != null &&
        (_budgetOwner != selected.id ||
            _savedBudget != selected.assistant.contextBudgetTokens)) {
      _budgetOwner = selected.id;
      _savedBudget = selected.assistant.contextBudgetTokens;
      _contextBudget.text = _savedBudget.toString();
      _invalidBudget = false;
      _savedPercent = selected.assistant.contextCompactionPercent;
      _contextPercent.text = _savedPercent.toString();
      _invalidPercent = false;
    }
    if (selected != null &&
        _savedPercent != selected.assistant.contextCompactionPercent) {
      _savedPercent = selected.assistant.contextCompactionPercent;
      _contextPercent.text = _savedPercent.toString();
      _invalidPercent = false;
    }
    if (selected != null &&
        (_compactionOwner != selected.id ||
            _savedCompactionBudget !=
                selected.assistant.compactionModelContextWindowTokens)) {
      _compactionOwner = selected.id;
      _savedCompactionBudget =
          selected.assistant.compactionModelContextWindowTokens;
      _compactionBudget.text = _savedCompactionBudget.toString();
      _invalidCompactionBudget = false;
      _savedCompactionPercent =
          selected.assistant.compactionModelContextPercent;
      _compactionPercent.text = _savedCompactionPercent.toString();
      _invalidCompactionPercent = false;
    }
    if (selected != null &&
        _savedCompactionPercent !=
            selected.assistant.compactionModelContextPercent) {
      _savedCompactionPercent =
          selected.assistant.compactionModelContextPercent;
      _compactionPercent.text = _savedCompactionPercent.toString();
      _invalidCompactionPercent = false;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _scopeField(workspaces, forContext: true),
        if (selected != null) ...[
          const SizedBox(height: 16),
          SettingsField(
            theme: theme,
            title: l.agentStorageChatContextTitle,
            description: l.agentStorageChatContextDescription,
          ),
          const SizedBox(height: 16),
          Text(
            l.agentStorageTokens(selected.assistant.estimatedContextTokens),
            key: const ValueKey('storage-current-context-tokens'),
            style: AppDialogStyle.fieldTitleStyle(theme),
          ),
          const SizedBox(height: 4),
          Text(
            l.agentStorageContextUsageHint,
            style: AppDialogStyle.descriptionStyle(theme),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SettingsField(
                  theme: theme,
                  title: l.agentStorageContextBudget,
                  description: '',
                  child: Focus(
                    onFocusChange: (focused) {
                      if (!focused &&
                          _contextBudget.text != _savedBudget.toString()) {
                        _saveContextBudget(selected);
                      }
                    },
                    child: SettingControlledTextField(
                      key: const ValueKey('storage-context-budget'),
                      theme: theme,
                      controller: _contextBudget,
                      enabled: !controller.busy,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      suffixIcon: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Center(
                          widthFactor: 1,
                          child: Text(
                            'token',
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.textColorTertiary,
                            ),
                          ),
                        ),
                      ),
                      onSubmitted: (_) => _saveContextBudget(selected),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SettingsField(
                  theme: theme,
                  title: l.agentStorageContextPercent,
                  description: '',
                  child: Focus(
                    onFocusChange: (focused) {
                      if (!focused &&
                          _contextPercent.text != _savedPercent.toString()) {
                        _saveContextPercent(selected);
                      }
                    },
                    child: SettingControlledTextField(
                      key: const ValueKey('storage-context-percent'),
                      theme: theme,
                      controller: _contextPercent,
                      enabled: !controller.busy,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      suffixIcon: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Center(
                          widthFactor: 1,
                          child: Text(
                            '%',
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.textColorTertiary,
                            ),
                          ),
                        ),
                      ),
                      onSubmitted: (_) => _saveContextPercent(selected),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l.agentStorageContextTriggerTokens(
              selected.assistant.contextCompactionThresholdTokens,
            ),
            style: TextStyle(fontSize: 12, color: theme.textColorSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            l.agentStorageContextHint,
            style: TextStyle(
              fontSize: 11,
              height: 1.4,
              color: theme.textColorTertiary,
            ),
          ),
          if (_invalidPercent) ...[
            const SizedBox(height: 4),
            Text(
              l.agentStorageContextPercentInvalid,
              style: TextStyle(fontSize: 11, color: theme.materialColors.error),
            ),
          ],
          if (selected.assistant.contextCompactionPercent >= 95) ...[
            const SizedBox(height: 4),
            Text(
              l.agentStorageContextPercentWarning,
              style: TextStyle(
                fontSize: 11,
                height: 1.4,
                color: theme.materialColors.error,
              ),
            ),
          ],
          if (_invalidBudget) ...[
            const SizedBox(height: 4),
            Text(
              l.agentStorageContextInvalid,
              style: TextStyle(fontSize: 11, color: theme.materialColors.error),
            ),
          ],
          const SizedBox(height: 16),
          SettingsField(
            theme: theme,
            title: l.agentStorageCompact,
            description: l.agentStorageCompactHint,
            trailing: _button(
              l.agentStorageCompactNow,
              Symbols.compress,
              () => _compact(selected),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              enabled: !selected.assistant.stopRequested,
            ),
          ),
          const SizedBox(height: 16),
          ListenableBuilder(
            listenable: selected.assistant,
            builder: (context, _) {
              final assistant = selected.assistant;
              return Column(
                children: [
                  SettingsField(
                    theme: theme,
                    title: l.aiCompactionFollowChat,
                    description: l.aiAuxiliaryFollowMainHelp,
                    trailing: _memorySwitch(
                      key: const ValueKey('storage-compaction-follow-switch'),
                      label: l.aiAuxiliaryFollowMain,
                      value: assistant.compactionFollowsChat,
                      onChanged: (value) => setState(
                        () => assistant.compactionFollowsChat = value,
                      ),
                    ),
                  ),
                  if (!assistant.compactionFollowsChat) ...[
                    const SizedBox(height: 12),
                    SettingsField(
                      theme: theme,
                      title: l.agentStorageCompactionModel,
                      description: assistant.auxiliaryModels.compaction == null
                          ? l.aiAuxiliarySelectRequired
                          : l.agentStorageCompactionModelHint,
                      trailing: Flexible(
                        child: ModelSelector(
                          key: ValueKey(
                            'storage-compaction-model-${selected.id}',
                          ),
                          theme: theme,
                          assistant: assistant,
                          auxiliarySelection:
                              assistant.auxiliaryModels.compaction,
                          auxiliaryFollowsChat: false,
                          fieldSurfaceColor: AppDialogStyle.backgroundColor(
                            theme,
                          ),
                          onAuxiliarySelected: assistant.selectCompactionModel,
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          if (!selected.assistant.compactionFollowsChat) ...[
            const SizedBox(height: 16),
            SettingsField(
              theme: theme,
              title: l.agentStorageCompactionContextTitle,
              description: l.agentStorageCompactionContextDescription,
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: SettingsField(
                    theme: theme,
                    title: l.agentStorageCompactionSize,
                    description: '',
                    child: Focus(
                      onFocusChange: (focused) {
                        if (!focused &&
                            _compactionBudget.text !=
                                _savedCompactionBudget.toString()) {
                          _saveCompactionBudget(selected);
                        }
                      },
                      child: SettingControlledTextField(
                        key: const ValueKey('storage-compaction-budget'),
                        theme: theme,
                        controller: _compactionBudget,
                        enabled: !controller.busy,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        suffixIcon: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Center(
                            widthFactor: 1,
                            child: Text(
                              'token',
                              style: TextStyle(
                                fontSize: 12,
                                color: theme.textColorTertiary,
                              ),
                            ),
                          ),
                        ),
                        onSubmitted: (_) => _saveCompactionBudget(selected),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SettingsField(
                    theme: theme,
                    title: l.agentStorageCompactionPercent,
                    description: '',
                    child: Focus(
                      onFocusChange: (focused) {
                        if (!focused &&
                            _compactionPercent.text !=
                                _savedCompactionPercent.toString()) {
                          _saveCompactionPercent(selected);
                        }
                      },
                      child: SettingControlledTextField(
                        key: const ValueKey('storage-compaction-percent'),
                        theme: theme,
                        controller: _compactionPercent,
                        enabled: !controller.busy,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        suffixIcon: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Center(
                            widthFactor: 1,
                            child: Text(
                              '%',
                              style: TextStyle(
                                fontSize: 12,
                                color: theme.textColorTertiary,
                              ),
                            ),
                          ),
                        ),
                        onSubmitted: (_) => _saveCompactionPercent(selected),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              l.agentStorageCompactionRequestBudget(
                selected.assistant.compactionModelRequestBudget,
              ),
              style: TextStyle(fontSize: 12, color: theme.textColorSecondary),
            ),
            const SizedBox(height: 4),
            Text(
              l.agentStorageCompactionRequestBudgetHint,
              style: TextStyle(
                fontSize: 11,
                height: 1.4,
                color: theme.textColorTertiary,
              ),
            ),
            if (_invalidCompactionBudget) ...[
              const SizedBox(height: 4),
              Text(
                l.agentStorageContextInvalid,
                style: TextStyle(
                  fontSize: 11,
                  color: theme.materialColors.error,
                ),
              ),
            ],
            if (_invalidCompactionPercent) ...[
              const SizedBox(height: 4),
              Text(
                l.agentStorageContextPercentInvalid,
                style: TextStyle(
                  fontSize: 11,
                  color: theme.materialColors.error,
                ),
              ),
            ],
          ],
          const SizedBox(height: 16),
          Divider(height: 1, color: theme.dividerColor),
          const SizedBox(height: 16),
          SettingsField(
            theme: theme,
            title: l.agentStorageChatDataTitle,
            description: l.agentStorageDeleteChatHint,
            trailing: _button(
              l.delete,
              Symbols.delete_sweep,
              () async {
                if (selected.busy) return;
                final yes = await showAppConfirmation(
                  constraints: const BoxConstraints(maxWidth: 440),
                  context: context,
                  theme: theme,
                  actionKey: 'delete-chat',
                  destructive: true,
                  title: l.agentStorageDeleteChat,
                  description: l.agentStorageDeleteChatHint,
                  confirmLabel: l.delete,
                );
                if (yes) {
                  selected.assistant.clearConversation();
                  await _run(workspaces.flush);
                }
              },
              enabled: !selected.busy,
              destructive: true,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _deleteSelectedMemories([String? singleId]) async {
    if (controller.busy || controller.replacingMemories) return;
    final owner = controller.owner;
    final ids = singleId == null
        ? (_multi.active ? _multi.selected : _memorySelection.selected.toSet())
        : {singleId};
    if (ids.isEmpty || controller.workspaces.find(owner) == null) return;
    final l = context.l10n;
    final confirmed = await showAppConfirmation(
      context: context,
      theme: widget.theme,
      constraints: const BoxConstraints(maxWidth: 440),
      actionKey: singleId == null ? 'delete-selected-memory' : 'delete-memory',
      destructive: true,
      title: l.agentStorageDeleting,
      description: singleId == null
          ? l.agentStorageDeleteSelectedHint(ids.length)
          : l.agentStorageDeleteMemoryHint,
      confirmLabel: singleId == null
          ? l.agentStorageDeleteSelected(ids.length)
          : l.delete,
    );
    if (!confirmed ||
        !mounted ||
        controller.busy ||
        controller.owner != owner ||
        controller.replacingMemories ||
        controller.workspaces.find(owner) == null) {
      return;
    }
    await _run(() async {
      await controller.deleteMemories(ids);
      if (mounted) _multi.exit();
      _memorySelection.clear();
    });
  }

  Widget _memoryCards(
    AiWorkspaceProvider workspaces, {
    required Widget controls,
    required Object? failure,
  }) {
    final theme = widget.theme;
    final l = context.l10n;
    final sourceChanged = !identical(_memorySource, controller.memories);
    if (sourceChanged) {
      _memorySource = controller.memories;
      _memoryIds = controller.memories.map((m) => m['id'] as String).toList();
      _memoryViews.clear();
    }
    final ids = _memoryIds;
    final memories = controller.memories;
    final loading =
        controller.replacingMemories || controller.appendingMemories;
    final readFailed = controller.memoryReadError != null;
    final showStatus = memories.isEmpty || loading || readFailed;
    final ownerChanged = _memorySelectionOwner != controller.owner;
    if (ownerChanged) {
      _multi.sync(const []);
      _memorySelectionOwner = controller.owner;
      _memorySelection.clear();
    }
    final canAdd =
        !controller.busy && workspaces.find(controller.owner) != null;
    final enabled = canAdd && !controller.replacingMemories;
    if (ownerChanged || sourceChanged) _multi.sync(ids);
    final checked = _multi.active ? _multi.selected : _memorySelection.selected;
    final environment = (theme, l, enabled, controller.owner, _multi.active);
    if (_memoryEnvironment != environment) {
      _memoryEnvironment = environment;
      _memoryViews.clear();
    }
    return DesktopCardSelectionRegion(
      focusNode: _memoryListFocus,
      selection: _memorySelection,
      ids: ids,
      enabled: enabled && !_multi.active,
      onChanged: () => setState(() {}),
      onDelete: enabled ? () => _deleteSelectedMemories() : null,
      child: ScrollbarTheme(
        data: ScrollbarTheme.of(context).copyWith(
          crossAxisMargin: AppScrollBehavior.scrollbarEdgeInset,
          mainAxisMargin: AppScrollBehavior.scrollbarEdgeInset,
        ),
        child: CustomScrollView(
          key: const ValueKey('storage-memory-list-scroll'),
          controller: _memoryScroll,
          primary: false,
          shrinkWrap: true,
          semanticChildCount: memories.length + (showStatus ? 1 : 0),
          slivers: [
            SliverToBoxAdapter(child: controls),
            StoragePinnedToolbar(
              theme: theme,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final searchField = CardSelectionTarget<String>(
                    selection: _multi,
                    child: DesktopCardSelectionTarget(
                      child: Semantics(
                        label: l.agentStorageSearch,
                        child: SettingSearchField(
                          key: const ValueKey('storage-memory-search'),
                          theme: theme,
                          controller: search,
                          // 与弹窗底色分层：浅色/纸张使用 control，深色使用 secondary。
                          backgroundColor: theme.adaptiveColor(
                            dark: theme.secondary,
                            light: theme.control,
                          ),
                          enabled: !controller.busy,
                          onClear: () {
                            _searchDebounce?.cancel();
                            search.clear();
                            _refreshMemories();
                          },
                          hintText: l.agentStorageSearch,
                          onChanged: (value) {
                            setState(() {});
                            _searchDebounce?.cancel();
                            _searchDebounce = Timer(
                              const Duration(milliseconds: 180),
                              () {
                                if (mounted) _refreshMemories(query: value);
                              },
                            );
                          },
                          onSubmitted: (value) {
                            _searchDebounce?.cancel();
                            _refreshMemories(query: value);
                          },
                        ),
                      ),
                    ),
                  );
                  if (_multi.active) {
                    final bar = CardSelectionBar<String>(
                      selection: _multi,
                      theme: theme,
                      inline: true,
                      onDelete: enabled ? () => _deleteSelectedMemories() : null,
                    );
                    if (constraints.maxWidth < 560) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          searchField,
                          const SizedBox(height: 6),
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: bar,
                          ),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: searchField),
                        const SizedBox(width: 8),
                        bar,
                      ],
                    );
                  }
                  final zh = Localizations.localeOf(context).languageCode == 'zh';
                  final hasMemorySelection = _memorySelection.selected.isNotEmpty;
                  final allMemoriesSelected =
                      ids.isNotEmpty &&
                      ids.every(_memorySelection.selected.contains);
                  final canRangeSelect = _memorySelection.canSelectRange(
                    ids,
                  );
                  final addButton = hasMemorySelection
                      ? null
                      : AppActionButton(
                          theme: theme,
                          label: l.agentStorageAdd,
                          icon: Symbols.add_rounded,
                          iconSize: 16,
                          iconSpacing: 6,
                          fontSize: 12,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 7,
                          ),
                          onPressed: canAdd ? () => _edit() : null,
                        );
                  final deleteButton = !hasMemorySelection
                      ? null
                      : AppActionButton(
                          key: const ValueKey('storage-memory-delete-selected'),
                          theme: theme,
                          label: l.agentStorageDeleteSelected(
                            _memorySelection.selected.length,
                          ),
                          destructive: true,
                          fontSize: 12,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 7,
                          ),
                          onPressed: enabled
                              ? () => _deleteSelectedMemories()
                              : null,
                        );
                  final actions = DesktopCardSelectionTarget(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      alignment: WrapAlignment.end,
                      children: hasMemorySelection
                          ? [
                              AppActionButton.compact(
                                theme: theme,
                                label: zh ? '取消' : 'Cancel',
                                onPressed: () =>
                                    setState(_memorySelection.clear),
                              ),
                              AppActionButton.compact(
                                theme: theme,
                                label: zh ? '区间选择' : 'Select range',
                                onPressed: canRangeSelect
                                    ? () => setState(
                                        () => _memorySelection.selectRange(
                                          ids,
                                        ),
                                      )
                                    : null,
                              ),
                              AppActionButton.compact(
                                theme: theme,
                                label: allMemoriesSelected
                                    ? (zh ? '取消全选' : 'Deselect all')
                                    : (zh ? '全选' : 'Select all'),
                                onPressed: ids.isEmpty
                                    ? null
                                    : () => setState(() {
                                        if (allMemoriesSelected) {
                                          _memorySelection.clear();
                                        } else {
                                          _memorySelection.selectAll(
                                            ids,
                                          );
                                        }
                                      }),
                              ),
                              ?deleteButton,
                            ]
                          : [?addButton],
                    ),
                  );
                  double labelWidth(String label, FontWeight weight) {
                    final painter = TextPainter(
                      text: TextSpan(
                        text: label,
                        style: DefaultTextStyle.of(context).style
                            .copyWith(fontSize: 12, fontWeight: weight),
                      ),
                      textDirection: Directionality.of(context),
                      textScaler: MediaQuery.textScalerOf(context),
                    )..layout();
                    final width = painter.width;
                    painter.dispose();
                    return width;
                  }

                  final actionsWidth = hasMemorySelection
                      ? labelWidth(zh ? '取消' : 'Cancel', FontWeight.w400) +
                            labelWidth(
                              zh ? '区间选择' : 'Select range',
                              FontWeight.w400,
                            ) +
                            labelWidth(
                              allMemoriesSelected
                                  ? (zh ? '取消全选' : 'Deselect all')
                                  : (zh ? '全选' : 'Select all'),
                              FontWeight.w400,
                            ) +
                            labelWidth(
                              l.agentStorageDeleteSelected(
                                _memorySelection.selected.length,
                              ),
                              FontWeight.w600,
                            ) +
                            170
                      : labelWidth(l.agentStorageAdd, FontWeight.w400) + 38;
                  // 为搜索框保留可用宽度；当操作按钮的
                  // 本地化文字和字体无法同排容纳时，将按钮移到下方。
                  if (actionsWidth + 8 + (hasMemorySelection ? 220 : 140) >
                      constraints.maxWidth) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        searchField,
                        const SizedBox(height: 8),
                        actions,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: searchField),
                      const SizedBox(width: 8),
                      actions,
                    ],
                  );
                },
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              sliver: SuperSliverList.builder(
                itemCount: memories.length + (showStatus ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == memories.length && loading) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Semantics(
                        liveRegion: true,
                        child: Row(
                          children: [
                            _activityIndicator,
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                l.agentStorageMemoriesLoading,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: theme.textColorSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  if (index == memories.length && readFailed) {
                    return DesktopCardSelectionTarget(
                      child: AppActionButton(
                        key: const ValueKey('storage-memory-retry'),
                        theme: theme,
                        label: l.retry,
                        icon: Symbols.refresh_rounded,
                        onPressed: controller.busy
                            ? null
                            : controller.retryMemoryRead,
                      ),
                    );
                  }
                  if (memories.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        l.agentStorageEmpty,
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.textColorSecondary,
                        ),
                      ),
                    );
                  }
                  final memory = memories[index];
                  final id = memory['id'] as String;
                  final selected = checked.contains(id);
                  if (_memoryViews.lookup(id, selected) case final view?) {
                    return view;
                  }
                  return _memoryViews.store(
                    id,
                    selected,
                    _memoryCard(memory, ids, enabled),
                  );
                },
              ),
            ),
            if (failure != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                  child: SelectableText(
                    agentTransferFailureMessage(context, failure),
                    contextMenuBuilder: AppTextSelectionMenu.build,
                    style: TextStyle(color: theme.textColorPrimary),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _memoryCard(
    Map<String, Object?> memory,
    List<String> ids,
    bool enabled,
  ) {
    final theme = widget.theme;
    final l = context.l10n;
    final id = memory['id'] as String;
    final selected = _memorySelection.selected.contains(id);
    void start() {
      _memorySelection.clear();
      _multi.start(id);
    }
    final card = DesktopCardSelectionMenu(
        key: ValueKey(id),
        theme: theme,
        id: id,
        topExtraItems: (close) => [_copyMemoryIdItem(l, id, close)],
        extraItems: (close) => [
          if (enabled) ...[
            RightClickMenuItem(
              key: const ValueKey('storage-memory-multi'),
              showDivider: true,
              label: Localizations.localeOf(context).languageCode == 'zh'
                  ? '多选'
                  : 'Multi-select',
              icon: Symbols.select_all_rounded,
              onTap: () {
                close();
                start();
              },
            ),
            RightClickMenuItem(
              key: const ValueKey('storage-memory-delete'),
              label: l.delete,
              icon: Symbols.delete,
              onTap: () {
                close();
                _deleteSelectedMemories(id);
              },
            ),
          ],
        ],
        child: Semantics(
          selected: selected,
          child: _MemoryHoverMaterial(
            theme: theme,
            selected: selected,
            enabled: enabled,
            child: Theme(
              data: Theme.of(context)
                  .copyWith(highlightColor: Colors.transparent),
              child: ListTile(
                key: ValueKey('storage-memory-card-$id'),
                selected: selected,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                horizontalTitleGap: 8,
                hoverColor: Colors.transparent,
                focusColor: Colors.transparent,
                splashColor: Colors.transparent,
                selectedTileColor: Colors.transparent,
                title: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.agentStorageMemoryId(id),
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.textColorTertiary,
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      memory['content'] as String,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: theme.textColorPrimary,
                      ),
                    ),
                  ],
                ),
                onTap: !enabled
                    ? null
                    : () {
                        final modifiers = AppShortcutModifiers.instance;
                        final focused = FocusManager.instance.primaryFocus != null;
                        final control = focused && modifiers.isPrimaryPressed;
                        final shift = focused && modifiers.isShiftPressed;
                        if (!control &&
                            !shift &&
                            _memorySelection.selected.isEmpty) {
                          return;
                        }
                        setState(
                          () => _memorySelection.select(
                            id,
                            ids,
                            control: control,
                            shift: shift,
                          ),
                        );
                        _memoryListFocus.requestFocus();
                      },
                onLongPress: enabled ? start : null,
                trailing: _MemoryActionButton(
                  theme: theme,
                  tooltip: l.agentStorageEditMemory,
                  icon: Symbols.edit_rounded,
                  onPressed: enabled ? () => _edit(memory) : null,
                ),
              ),
            ),
          ),
        ),
      );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: _multi.active ? SelectableCard<String>(
        selection: _multi, id: id, theme: theme, enabled: enabled, child: card,
      ) : card,
    );
  }

  Widget _memorySwitch({
    required Key key,
    required String label,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    final theme = widget.theme;
    return Semantics(
      label: label,
      child: CompactSettingSwitch(
        controlKey: key,
        theme: theme,
        surface: AppDialogStyle.backgroundColor(theme),
        value: value,
        onChanged: onChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final workspaces = context.watch<AiWorkspaceProvider>();
    final theme = widget.theme;
    final selected = workspaces.find(controller.owner);
    final hasWorkflow = workspaces.sessions.isNotEmpty;
    if (widget._manager case final manager?) {
      final failure = controller.error ?? controller.memoryReadError;
      return AppDialog(
        constraints: BoxConstraints(
          maxWidth: manager == _StorageManager.backup ? 440 : 540,
        ),
        theme: theme,
        title: switch (manager) {
          _StorageManager.memory => l.agentStorageMemories,
          _StorageManager.context => l.agentStorageContextTitle,
          _StorageManager.backup => l.agentStorageBackupTitle,
        },
        contentPadding: const EdgeInsets.fromLTRB(0, 20, 0, 24),
        content: ConstrainedBox(
          constraints: manager == _StorageManager.backup
              ? BoxConstraints(
                  maxHeight: (MediaQuery.sizeOf(context).height * .65).clamp(
                    160.0,
                    640.0,
                  ),
                )
              : const BoxConstraints(),
          child: SizedBox(
            width: manager == _StorageManager.backup ? 440 : 540,
            child: manager == _StorageManager.memory
                ? _memoryCards(
                    workspaces,
                    controls: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _scopeField(workspaces, forMemory: true),
                          if (selected != null) ...[
                            const SizedBox(height: 16),
                            SettingsField(
                              theme: theme,
                              title: l.agentStorageMemoryEnabled,
                              description: l.agentStorageMemoryHint,
                              trailing: _memorySwitch(
                                key: const ValueKey(
                                  'storage-use-memory-switch',
                                ),
                                label: l.agentStorageMemoryEnabled,
                                value: selected.assistant.useMemory,
                                onChanged: (value) => setState(
                                  () => selected.assistant.useMemory = value,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            SettingsField(
                              theme: theme,
                              title: l.agentStorageAutoMemoryTitle,
                              description: l.agentStorageAutoMemoryHint,
                              trailing: _memorySwitch(
                                key: const ValueKey(
                                  'storage-auto-memory-switch',
                                ),
                                label: l.agentStorageAutoMemoryTitle,
                                value: selected.assistant.autoSaveMemory,
                                onChanged: (value) => setState(
                                  () =>
                                      selected.assistant.autoSaveMemory = value,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            ListenableBuilder(
                              listenable: selected.assistant,
                              builder: (context, _) {
                                final assistant = selected.assistant;
                                final autoMemoryEnabled =
                                    assistant.autoSaveMemory;
                                return Column(
                                  children: [
                                    SettingsField(
                                      theme: theme,
                                      title: l.aiMemoryFollowChat,
                                      description: l.aiAuxiliaryFollowMainHelp,
                                      trailing: _memorySwitch(
                                        key: const ValueKey(
                                          'storage-memory-follow-switch',
                                        ),
                                        label: l.aiAuxiliaryFollowMain,
                                        value: assistant.memoryFollowsChat,
                                        onChanged: autoMemoryEnabled
                                            ? (value) =>
                                                  assistant.memoryFollowsChat =
                                                      value
                                            : null,
                                      ),
                                    ),
                                    if (!assistant.memoryFollowsChat) ...[
                                      const SizedBox(height: 12),
                                      SettingsField(
                                        theme: theme,
                                        title: l.agentStorageMemoryModel,
                                        description:
                                            assistant.auxiliaryModels.memory ==
                                                null
                                            ? l.aiAuxiliarySelectRequired
                                            : l.agentStorageMemoryModelHint,
                                        trailing: Flexible(
                                          child: ExcludeFocus(
                                            excluding: !autoMemoryEnabled,
                                            child: IgnorePointer(
                                              ignoring: !autoMemoryEnabled,
                                              child: Opacity(
                                                opacity: autoMemoryEnabled
                                                    ? 1
                                                    : .5,
                                                child: ModelSelector(
                                                  key: ValueKey(
                                                    'storage-memory-model-${selected.id}',
                                                  ),
                                                  theme: theme,
                                                  assistant: assistant,
                                                  auxiliarySelection: assistant
                                                      .auxiliaryModels
                                                      .memory,
                                                  auxiliaryFollowsChat: false,
                                                  fieldSurfaceColor:
                                                      AppDialogStyle.backgroundColor(
                                                        theme,
                                                      ),
                                                  onAuxiliarySelected: assistant
                                                      .selectMemoryModel,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                );
                              },
                            ),
                          ],
                          const SizedBox(height: 12),
                        ],
                      ),
                    ),
                    failure: failure,
                  )
                : SingleChildScrollView(
                    key: const ValueKey('storage-manager-scroll'),
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (manager == _StorageManager.context)
                          _contextControls(workspaces, selected)
                        else ...[
                          Row(
                            children: [
                              Expanded(
                                child: AppActionButton.dialog(
                                  theme: theme,
                                  label: l.agentStorageExportTab,
                                  primary: !_importMode,
                                  onPressed: controller.busy
                                      ? null
                                      : () =>
                                            setState(() => _importMode = false),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: AppActionButton.dialog(
                                  theme: theme,
                                  label: l.agentStorageImportTab,
                                  primary: _importMode,
                                  onPressed: controller.busy
                                      ? null
                                      : () =>
                                            setState(() => _importMode = true),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          if (_importMode) ...[
                            SettingsField(
                              theme: theme,
                              title: l.agentStorageImportFile,
                              description: l.agentStorageImportAutoHint,
                              child: const SizedBox.shrink(),
                            ),
                          ] else ...[
                            _exportFields(workspaces),
                          ],
                        ],
                        if (failure != null) ...[
                          const SizedBox(height: 12),
                          SelectableText(
                            agentTransferFailureMessage(context, failure),
                            contextMenuBuilder: AppTextSelectionMenu.build,
                            style: TextStyle(color: theme.textColorPrimary),
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
        ),
        actions: [
          AppActionButton.dialog(
            theme: theme,
            label: l.close,
            onPressed: controller.busy
                ? null
                : () => Navigator.pop(context, controller.owner),
          ),
          if (manager == _StorageManager.backup)
            AppActionButton.dialog(
              key: const ValueKey('storage-transfer-action'),
              theme: theme,
              primary: true,
              label: _importMode
                  ? l.agentStorageChoosePackage
                  : l.agentStorageExportTab,
              onPressed:
                  controller.busy ||
                      (!_importMode &&
                          (_exportTarget == null ||
                              _exportTarget == 'workflow' && !hasWorkflow ||
                              ['chat', 'agent'].contains(_packageType) &&
                                  selected == null ||
                              _packageType == 'memory' &&
                                  controller.owner.isEmpty))
                  ? null
                  : _importMode
                  ? _chooseImportPackage
                  : () => _export(
                      _packageType,
                      children:
                          _canIncludeChildren(workspaces) && _includeChildren,
                    ),
            ),
        ],
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 32),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 40),
                child: Text(
                  l.agentStorageTitle,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: theme.textColorPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                l.agentStorageDescription,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: theme.textColorTertiary,
                ),
              ),
              const SizedBox(height: 14),
              Divider(height: 1, color: SettingsColors(theme).divider),
              const SizedBox(height: 14),
              _StorageOverview(
                theme: theme,
                stats: controller.stats,
                speechBytes: controller.speechBytes,
                loading: _overviewRead != null,
                path: workspaces.main.storage?.databasePath,
                onRefresh: controller.busy || _overviewRead != null
                    ? null
                    : () => _refreshOverview(flush: true),
              ),
              const SizedBox(height: 28),
              _panel([
                _managementRow(
                  title: l.agentStorageMemories,
                  description: l.agentStorageManageHint,
                  label: l.agentStorageManageAction,
                  onPressed: () => _openManager(_StorageManager.memory),
                ),
                _managementRow(
                  title: l.agentStorageContextTitle,
                  description: l.agentStorageContextManageHint,
                  label: l.agentStorageManageAction,
                  onPressed: () => _openManager(_StorageManager.context),
                ),
              ]),
              const SizedBox(height: 12),
              _panel([
                _managementRow(
                  title: l.agentStorageBackupTitle,
                  description: l.agentStorageBackupHint,
                  label: l.agentStorageManageAction,
                  onPressed: () => _openManager(_StorageManager.backup),
                ),
              ]),
              const SizedBox(height: 12),
              _panel([
                _managementRow(
                  title: l.agentStorageClean,
                  description: l.agentStorageCleanHint,
                  label: l.agentStorageCleanAction,
                  onPressed: controller.busy ? null : _clean,
                ),
                _managementRow(
                  title: l.agentRecycleBin,
                  description: l.agentRecycleHint,
                  label: l.agentStorageManageAction,
                  onPressed: () async {
                    await showAgentRecycleBin(context, theme);
                    if (mounted) await _refreshOverview();
                  },
                ),
              ]),
              if (controller.error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: SelectableText(
                    agentTransferFailureMessage(context, controller.error!),
                    contextMenuBuilder: AppTextSelectionMenu.build,
                    style: TextStyle(color: theme.textColorPrimary),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StorageOverview extends StatelessWidget {
  const _StorageOverview({
    required this.theme,
    required this.stats,
    required this.speechBytes,
    required this.loading,
    required this.path,
    required this.onRefresh,
  });
  final AppTheme theme;
  final Map<String, Object?> stats;
  final int? speechBytes;
  final bool loading;
  final String? path;
  final VoidCallback? onRefresh;

  static String _size(num bytes) {
    if (bytes < 1024) return '${bytes.round()} B';
    if (bytes < 1048576) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1073741824) return '${(bytes / 1048576).toStringAsFixed(1)} MB';
    return '${(bytes / 1073741824).toStringAsFixed(2)} GB';
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final databaseBytes = (stats['bytes'] as num? ?? 0).toInt();
    final total = databaseBytes + (speechBytes ?? 0);
    final parts = stats['breakdown'] as Map? ?? const {};
    int value(String key) => (parts[key] as num? ?? 0).toInt();
    final stateParts = stats['stateBreakdown'] as Map? ?? const {};
    int stateValue(String key) => (stateParts[key] as num? ?? 0).toInt();
    final content = value('objects');
    final roleplayObjects = value('roleplayObjects');
    final memory = value('memories');
    final other =
        (databaseBytes - content - roleplayObjects - value('state') - memory)
            .clamp(0, databaseBytes);
    final categories = [
      (
        l.agentStorageChatDataTitle,
        content + stateValue('conversations') + stateValue('context'),
        UsageChartColors.green,
      ),
      (
        l.agentStorageWorkflowCategory,
        stateValue('workflow'),
        UsageChartColors.blue,
      ),
      (
        l.aiRoleplayCard,
        stateValue('roleplayLibrary') + roleplayObjects,
        theme.basePrimary,
      ),
      if (speechBytes case final bytes?)
        (l.agentStorageSpeechCategory, bytes, UsageChartColors.teal),
      (l.agentRecycleBin, stateValue('recycleBin'), const Color(0xffef748e)),
      (l.agentStorageMemoryCategory, memory, const Color(0xffffcd36)),
      (
        l.agentStorageOtherCategory,
        other,
        theme.adaptiveColor(
          dark: const Color(0xff808080),
          light: const Color(0xffa0a0a0),
        ),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.agentStorageDevice,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: theme.textColorPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l.agentStorageDeviceHint,
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.textColorTertiary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            AppActionButton.settings(
              theme: theme,
              label: l.refresh,
              onPressed: onRefresh,
            ),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            if (loading) ...[_activityIndicator, const SizedBox(width: 12)],
            Expanded(
              child: Text(
                loading
                    ? l.agentStorageUsageLoading
                    : stats.containsKey('bytes') || speechBytes != null
                    ? '${l.agentStorageUsage} ${_size(total)}'
                    : l.agentStorageUsage,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: theme.textColorPrimary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Semantics(
          label: categories.map((c) => '${c.$1}: ${_size(c.$2)}').join(', '),
          child: ClipRRect(
            borderRadius: AppCornerRadius.full,
            child: SizedBox(
              height: 16,
              width: double.infinity,
              child: total == 0
                  ? ColoredBox(color: theme.dividerColor)
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final c in categories)
                          if (c.$2 > 0)
                            Expanded(
                              flex: c.$2,
                              child: ColoredBox(color: c.$3),
                            ),
                      ],
                    ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 22,
          runSpacing: 10,
          children: [
            for (final c in categories)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: c.$3,
                          shape: BoxShape.circle,
                        ),
                        child: const SizedBox(width: 6, height: 6),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        c.$1,
                        style: TextStyle(
                          fontSize: 11,
                          color: theme.textColorSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _size(c.$2),
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.textColorTertiary,
                    ),
                  ),
                ],
              ),
          ],
        ),
        if (path != null) ...[
          const SizedBox(height: 14),
          Text(
            l.agentStorageDatabaseLocation,
            style: TextStyle(fontSize: 11, color: theme.textColorSecondary),
          ),
          const SizedBox(height: 3),
          SelectableText(
            File(path!).parent.path,
            contextMenuBuilder: AppTextSelectionMenu.build,
            style: TextStyle(
              fontSize: 11,
              height: 1.4,
              color: theme.textColorTertiary,
            ),
          ),
        ],
      ],
    );
  }
}

Future<void> showAgentContextStorage(
  BuildContext context,
  AppTheme theme,
  String owner,
) => showDialog<void>(
  context: context,
  builder: (_) => AgentStorageContent._manager(
    theme: theme,
    owner: owner,
    manager: _StorageManager.context,
  ),
);

Future<void> showAgentStorage(
  BuildContext context,
  AppTheme theme,
  String owner, {
  String? action,
  Set<String>? selectedIds,
}) async {
  if (action != null) {
    await runDirectAgentTransfer(
      context,
      theme,
      owner,
      action,
      selectedIds: selectedIds,
    );
    return;
  }
  await showDialog<void>(
    context: context,
    builder: (_) => AgentStorageContent._manager(
      theme: theme,
      owner: owner,
      manager: _StorageManager.memory,
    ),
  );
}

class _MemoryImportDestination extends StatefulWidget {
  const _MemoryImportDestination({
    required this.theme,
    required this.workspaces,
    required this.owner,
  });
  static const newAgent = 'new-memory-import-agent';
  final AppTheme theme;
  final AiWorkspaceProvider workspaces;
  final String owner;
  @override
  State<_MemoryImportDestination> createState() =>
      _MemoryImportDestinationState();
}

class _MemoryImportDestinationState extends State<_MemoryImportDestination> {
  late String target = widget.workspaces.find(widget.owner) != null
      ? widget.owner
      : _MemoryImportDestination.newAgent;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AppDialog(
      key: const ValueKey('storage-memory-import-destination'),
      theme: widget.theme,
      constraints: const BoxConstraints(maxWidth: 440),
      title: l.agentStorageImportMemory,
      content: SizedBox(
        width: 392,
        child: SettingsField(
          theme: widget.theme,
          title: l.agentStorageMemoryDestination,
          description: l.agentStorageMemoryDestinationHint,
          child: SettingSelect<String>(
            key: const ValueKey('storage-memory-import-target'),
            theme: widget.theme,
            surfaceColor: AppDialogStyle.backgroundColor(widget.theme),
            value: target,
            items: [
              DropdownMenuItem(
                value: _MemoryImportDestination.newAgent,
                child: Text(l.agentStorageNewAgent),
              ),
              for (final session in widget.workspaces.sessions)
                DropdownMenuItem(
                  value: session.id,
                  child: Text(
                    '${session.id} · ${session.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => target = value);
            },
          ),
        ),
      ),
      actions: [
        AppActionButton.dialog(
          key: const ValueKey('storage-memory-import-target-cancel'),
          theme: widget.theme,
          label: l.settingsCancel,
          onPressed: () => Navigator.pop(context),
        ),
        AppActionButton.dialog(
          key: const ValueKey('storage-memory-import-target-confirm'),
          theme: widget.theme,
          primary: true,
          label: l.agentStorageImportTab,
          onPressed: () => Navigator.pop(context, target),
        ),
      ],
    );
  }
}

class _MemoryEditor extends StatefulWidget {
  const _MemoryEditor({
    required this.theme,
    required this.initial,
    this.memoryId,
  });
  final AppTheme theme;
  final String initial;
  final String? memoryId;
  @override
  State<_MemoryEditor> createState() => _MemoryEditorState();
}

class _MemoryEditorState extends State<_MemoryEditor> {
  late final input = TextEditingController(text: widget.initial);
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AppDialog(
      constraints: const BoxConstraints(maxWidth: 440),
      theme: widget.theme,
      title: l.agentStorageContent,
      content: SizedBox(
        width: 392,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.memoryId case final id?) ...[
              DefaultTextStyle.merge(
                style: TextStyle(
                  fontSize: 11,
                  color: widget.theme.textColorTertiary,
                  fontWeight: FontWeight.normal,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(l.agentStorageMemoryIdLabel),
                    const SizedBox(width: 4),
                    Flexible(
                      child: SelectableText(
                        id,
                        key: const ValueKey('storage-memory-editor-id'),
                        contextMenuBuilder: AppTextSelectionMenu.build,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
            SettingControlledTextField(
              theme: widget.theme,
              controller: input,
              minLines: 3,
              maxLines: 8,
              autofocus: true,
            ),
          ],
        ),
      ),
      actions: [
        AppActionButton.dialog(
          theme: widget.theme,
          label: MaterialLocalizations.of(context).cancelButtonLabel,
          onPressed: () => Navigator.pop(context),
        ),
        AppActionButton.dialog(
          theme: widget.theme,
          label: l.aiSaveService,
          primary: true,
          onPressed: () => Navigator.pop(context, input.text),
        ),
      ],
    );
  }
}

RightClickMenuItem _copyMemoryIdItem(
  AppLocalizations l10n,
  String id,
  VoidCallback close,
) => RightClickMenuItem(
  key: const ValueKey('storage-memory-context-copy-id'),
  label: l10n.agentStorageCopyMemoryId,
  icon: Symbols.content_copy_rounded,
  onTap: () async {
    close();
    await Clipboard.setData(ClipboardData(text: id));
  },
);

class _MemoryActionButton extends StatelessWidget {
  const _MemoryActionButton({
    required this.theme,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });
  final AppTheme theme;
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => AppTooltip(
    message: tooltip,
    child: Semantics(
      label: tooltip,
      button: true,
      enabled: onPressed != null,
      child: TitleBarIconButton(
        theme: theme,
        onPressed: onPressed,
        isFocused: true,
        icon: icon,
        iconSize: 18,
        size: 30,
        backgroundColor: Colors.transparent,
        surfaceColor: theme.adaptiveColor(
          dark: theme.secondary,
          light: theme.card,
        ),
        // 卡片悬停时会抬升一层状态色，内部图标按钮再叠加一层避免与悬停卡片融色。
        hoverColor: theme.interactionHoverColor(
          theme.interactionHoverColor(
            theme.adaptiveColor(dark: theme.secondary, light: theme.card),
          ),
        ),
        iconColor: theme.textColorSecondary,
      ),
    ),
  );
}

class _MemoryHoverMaterial extends StatefulWidget {
  const _MemoryHoverMaterial({
    required this.theme,
    required this.selected,
    required this.enabled,
    required this.child,
  });

  final AppTheme theme;
  final bool selected;
  final bool enabled;
  final Widget child;

  @override
  State<_MemoryHoverMaterial> createState() => _MemoryHoverMaterialState();
}

class _MemoryHoverMaterialState extends State<_MemoryHoverMaterial> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final baseColor = widget.theme.adaptiveColor(
      dark: widget.theme.secondary,
      light: widget.theme.card,
    );
    final targetColor = _hovered && widget.enabled
        ? widget.theme.interactionHoverColor(baseColor)
        : baseColor;
    // Material 在设置 shape 时走 _MaterialInterior，不会对 color 做补间动画，需由 InteractionDecoration 驱动平滑过渡。
    return MouseRegion(
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: InteractionDecoration.color(
        palette: widget.theme,
        color: targetColor,
        duration: MenuItemSurface.animationDuration,
        curve: MenuItemSurface.animationCurve,
        builder: (context, animatedColor) => Material(
          animationDuration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 167),
          color: animatedColor,
          shape: RoundedRectangleBorder(
            borderRadius: AppCornerRadius.mediumCard,
            side: BorderSide(
              color: widget.selected
                  ? widget.theme.basePrimary
                  : Colors.transparent,
              width: 1,
            ),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
