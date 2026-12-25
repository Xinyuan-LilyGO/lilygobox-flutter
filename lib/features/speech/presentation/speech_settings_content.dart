/*
 * @Description: 提供设置中的离线语音模型库和音色试听。
 */

import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/context_menu/right_click_menu.dart';
import '../../../core/files/export_file_name.dart';
import '../../../core/files/package_transfer.dart';
import '../../../core/files/zstd_file.dart';
import '../../../core/files/zstd_tar.dart';
import '../../../core/l10n/language_provider.dart';
import '../../../core/storage/preferences.dart';
import '../../../core/theme/definition.dart';
import '../../../core/widgets/action_button.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/card_selection.dart';
import '../../../core/widgets/card_transfer_dialog.dart';
import '../../../core/widgets/dialog_style.dart';
import '../../../core/widgets/library_delete_dialog.dart';
import '../../../core/widgets/package_transfer_progress_dialog.dart';
import '../../../core/widgets/settings/compact_switch.dart';
import '../../../core/widgets/settings/row.dart';
import '../../assistant/state/agent_workspace_provider.dart';
import '../../settings/presentation/widgets/content_layout.dart';
import '../data/speech_aec3.dart';
import '../domain/speech_model.dart';
import '../state/speech_provider.dart';
import 'speech_labels.dart';
import 'speech_model_dialog.dart';

class SpeechSettingsContent extends StatefulWidget {
  const SpeechSettingsContent({super.key, required this.theme});

  final AppTheme theme;

  @override
  State<SpeechSettingsContent> createState() => _SpeechSettingsContentState();
}

class _SpeechSettingsContentState extends State<SpeechSettingsContent> {
  final _selection = CardSelection<String>();
  bool _pickingFile = false;

  AppTheme get theme => widget.theme;

  @override
  void initState() {
    super.initState();
    _selection.addListener(_refreshSelection);
  }

  void _refreshSelection() => setState(() {});

  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final speech = context.watch<SpeechProvider>();
    final l10n = context.l10n;
    final usage = context.select<AiWorkspaceProvider?, Map<String, int>>(
      (workspaces) => workspaces?.speechLibraryUsage ?? const {},
    );
    final canDelete = context.select<AiWorkspaceProvider?, bool>(
      (workspaces) => workspaces?.canDeleteSpeechModel ?? true,
    );
    final models = speech.library.models;
    final ids = [for (final model in models) model.id];
    _selection.sync(ids);
    final exportable = models.where((model) => model.available).toList();
    final blocked = speech.busy || !speech.loaded || _pickingFile;
    final canDeleteSelected =
        !blocked && canDelete && _selection.selected.isNotEmpty;
    void deleteSelected() => unawaited(
      _delete(speech, [
        for (final model in models)
          if (_selection.selected.contains(model.id)) model,
      ], batch: true),
    );
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsContentHeader(
          theme: theme,
          title: l10n.speechTitle,
          description: l10n.speechDescription,
        ),
        SettingsSection(
          theme: theme,
          title: l10n.speechLibraryTitle,
          description: l10n.speechLibraryDescription,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AppActionButton.settings(
                key: const ValueKey('speech-export'),
                theme: theme,
                label: l10n.speechExport,
                onPressed: blocked || exportable.isEmpty
                    ? null
                    : () => unawaited(_export(speech, exportable, usage)),
              ),
              AppActionButton.settings(
                key: const ValueKey('speech-import'),
                theme: theme,
                label: l10n.speechImport,
                onPressed: blocked ? null : () => unawaited(_import(speech)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _buildAudioProcessingSection(context),
        const SizedBox(height: 20),
        if (!speech.loaded) ...[
          Text(
            speech.busy ? l10n.speechLoading : l10n.speechStorageError,
            style: AppDialogStyle.descriptionStyle(theme),
          ),
          if (!speech.busy)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: AppActionButton.settings(
                theme: theme,
                label: l10n.preferencesRetry,
                onPressed: () => unawaited(speech.load()),
              ),
            ),
        ] else ...[
          SettingsCollectionHeader(
            theme: theme,
            title: l10n.speechImportedModels,
            description: l10n.speechImportedModelsDescription,
            extraAction: _selection.active
                ? CardSelectionBar<String>(
                    selection: _selection,
                    theme: theme,
                    inline: true,
                    onDelete: canDeleteSelected ? deleteSelected : null,
                  )
                : null,
          ),
          const SizedBox(height: 12),
          if (models.isEmpty)
            Text(
              l10n.speechNoModels,
              style: AppDialogStyle.descriptionStyle(theme),
            ),
        ],
      ],
    );
    return SettingsReorderableScrollView(
      listKey: const ValueKey('speech-model-list'),
      scrollCacheExtent: const ScrollCacheExtent.pixels(1200),
      header: header,
      itemCount: speech.loaded ? models.length : 0,
      onReorderStart: (_) {},
      onReorderItem: (oldIndex, newIndex) =>
          unawaited(_reorder(speech, oldIndex, newIndex)),
      itemBuilder: (context, index) => _modelRow(
        speech,
        models[index],
        index,
        models.length,
        usage[models[index].id] ?? 0,
        canDelete,
      ),
    );
  }

  Widget _buildAudioProcessingSection(BuildContext context) {
    final prefs = context.watch<AppPreferences?>();
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final hpf =
        prefs?.boolValue(
          WebRtcAec3Library.prefHighPassFilter,
          WebRtcAec3Library.defaultHpfEnabled,
        ) ??
        WebRtcAec3Library.defaultHpfEnabled;
    final agc2 =
        prefs?.boolValue(
          WebRtcAec3Library.prefAgc2,
          WebRtcAec3Library.defaultAgc2Enabled,
        ) ??
        WebRtcAec3Library.defaultAgc2Enabled;
    final ns =
        prefs?.boolValue(
          WebRtcAec3Library.prefNoiseSuppression,
          WebRtcAec3Library.defaultNsEnabled,
        ) ??
        WebRtcAec3Library.defaultNsEnabled;

    void update({bool? nextHpf, bool? nextAgc2, bool? nextNs}) {
      final h = nextHpf ?? hpf;
      final a = nextAgc2 ?? agc2;
      final n = nextNs ?? ns;
      WebRtcAec3Library.configureDefaultFeatures(
        hpfEnabled: h,
        agc2Enabled: a,
        nsEnabled: n,
      );
      if (nextHpf != null) {
        prefs?.setValue(WebRtcAec3Library.prefHighPassFilter, h);
      }
      if (nextAgc2 != null) {
        prefs?.setValue(WebRtcAec3Library.prefAgc2, a);
      }
      if (nextNs != null) {
        prefs?.setValue(WebRtcAec3Library.prefNoiseSuppression, n);
      }
      if (prefs == null) setState(() {});
    }

    final surface = theme.secondaryTextBackgroundColor;
    return SettingsSection(
      theme: theme,
      title: zh
          ? '实时音频增强（WebRTC AudioProcessing v2.1 / M131）'
          : 'Realtime Audio Processing (WebRTC v2.1 / M131)',
      description: zh
          ? '新版回声消除（AEC3）已默认启用；以下开关在下次开始语音采集时生效。'
          : 'Upgraded AEC3 is always active when echo cancellation is enabled. Changes apply on the next capture.',
      child: Column(
        children: [
          SettingsRow(
            theme: theme,
            title: zh ? '高通滤波（HPF）' : 'High-Pass Filter (HPF)',
            description: zh
                ? '滤除桌面震动、喷麦等低频嗡嗡声，开销极低，建议开启。'
                : 'Removes low-frequency rumble and plosives with minimal overhead.',
            modified: !hpf,
            onReset: () => update(nextHpf: true),
            control: CompactSettingSwitch(
              controlKey: const ValueKey('speech-apm-hpf'),
              theme: theme,
              surface: surface,
              value: hpf,
              onChanged: (v) => update(nextHpf: v),
            ),
          ),
          SettingsRow(
            theme: theme,
            title: zh ? '自动增益控制（AGC2）' : 'Auto Gain Control (AGC2)',
            description: zh
                ? '自动拉平说话音量忽大忽小的起伏，提升识别稳定性。'
                : 'Balances fluctuating speaking volume for steadier recognition.',
            modified: agc2,
            onReset: () => update(nextAgc2: false),
            control: CompactSettingSwitch(
              controlKey: const ValueKey('speech-apm-agc2'),
              theme: theme,
              surface: surface,
              value: agc2,
              onChanged: (v) => update(nextAgc2: v),
            ),
          ),
          SettingsRow(
            theme: theme,
            title: zh ? '噪声抑制（WebRTC NS）' : 'Noise Suppression (WebRTC NS)',
            description: zh
                ? '传统环境降噪；若已启用 GTCRN 神经降噪建议保持关闭，避免双重降噪发闷。'
                : 'Classic noise suppression; keep off when GTCRN neural denoising is enabled.',
            modified: ns,
            onReset: () => update(nextNs: false),
            control: CompactSettingSwitch(
              controlKey: const ValueKey('speech-apm-ns'),
              theme: theme,
              surface: surface,
              value: ns,
              onChanged: (v) => update(nextNs: v),
            ),
          ),
        ],
      ),
    );
  }

  Widget _modelRow(
    SpeechProvider speech,
    SpeechModel model,
    int index,
    int total,
    int boundCount,
    bool canDelete,
  ) {
    final l10n = context.l10n;
    final blocked = speech.busy || _pickingFile;
    final canDrag = !_selection.active && !blocked && total > 1;
    return RepaintBoundary(
      key: ValueKey(model.id),
      child: Padding(
        padding: EdgeInsets.only(bottom: index == total - 1 ? 0 : 8),
        child: SelectableCard<String>(
          selection: _selection,
          id: model.id,
          theme: theme,
          enabled: !blocked,
          menu: [
            RightClickMenuItem(
              key: ValueKey('speech-delete-${model.id}'),
              label: l10n.delete,
              icon: Symbols.delete_outline_rounded,
              isEnabled: !blocked && canDelete,
              onTap: () => _delete(speech, [model]),
            ),
          ],
          child: SettingsLibraryCard(
            key: ValueKey('speech-model-${model.id}'),
            theme: theme,
            leading: SettingsDragHandle(
              key: ValueKey('speech-drag-model-${model.id}'),
              theme: theme,
              index: index,
              total: total,
              enabled: canDrag,
              label: l10n.speechDragModel,
              onMove: (oldIndex, newIndex) =>
                  unawaited(_reorder(speech, oldIndex, newIndex)),
            ),
            details: SpeechModelInfo(
              theme: theme,
              model: model,
              boundCount: boundCount,
            ),
            actions: [
              AppActionButton(
                key: ValueKey('speech-details-${model.id}'),
                theme: theme,
                label: l10n.speechViewDetails,
                onPressed: blocked
                    ? null
                    : () => unawaited(_view(speech, model)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _view(SpeechProvider speech, SpeechModel model) =>
      showDialog<void>(
        context: context,
        builder: (_) =>
            SpeechModelDialog(theme: theme, speech: speech, model: model),
      );

  Future<void> _reorder(
    SpeechProvider speech,
    int oldIndex,
    int newIndex,
  ) async {
    if (oldIndex == newIndex) return;
    final reason = await speech.reorderModels(oldIndex, newIndex);
    if (reason != null && mounted) {
      _notice(speechErrorLabel(context.l10n, reason));
    }
  }

  Future<void> _import(SpeechProvider speech) async {
    if (_pickingFile || speech.busy) return;
    final l10n = context.l10n;
    setState(() => _pickingFile = true);
    try {
      final sources = await openFiles(
        acceptedTypeGroups: [
          XTypeGroup(
            label: l10n.speechArchiveTypes,
            extensions: const ['bz2', ZstdFile.extension],
            mimeTypes: const ['application/x-bzip2', ZstdFile.mimeType],
            uniformTypeIdentifiers: const [
              'public.bzip2-archive',
              ZstdFile.uniformTypeIdentifier,
            ],
          ),
        ],
      );
      if (sources.isEmpty || !mounted) return;
      if (sources.length == 1) {
        await _report(
          showLibraryTransferProgress(
            context: context,
            theme: theme,
            work: (transfer) =>
                speech.import(sources.single.path, transfer: transfer),
          ),
          success: l10n.speechImported,
        );
        return;
      }
      final summary = await showLibraryTransferProgress(
        context: context,
        theme: theme,
        work: (transfer) async {
          var imported = 0;
          var failed = 0;
          SpeechFailureReason? firstError;
          for (final (index, source) in sources.indexed) {
            transfer.check();
            transfer.reportBatch(completed: index, total: sources.length);
            final error = await speech.import(source.path, transfer: transfer);
            if (error == null) {
              imported++;
            } else {
              failed++;
              firstError ??= error;
            }
          }
          transfer.reportBatch(
            completed: sources.length,
            total: sources.length,
          );
          return (imported: imported, failed: failed, firstError: firstError);
        },
      );
      if (!mounted) return;
      if (summary.failed == 0) {
        _notice(l10n.speechImportedCount(summary.imported));
      } else if (summary.imported == 0) {
        final detail = speechErrorLabel(l10n, summary.firstError!);
        _notice(
          summary.failed == 1
              ? detail
              : l10n.speechImportBatchFailed(summary.failed, detail),
        );
      } else {
        _notice(
          l10n.speechImportBatchPartial(
            summary.imported,
            summary.failed,
            speechErrorLabel(l10n, summary.firstError!),
          ),
        );
      }
    } on PackageCancelled {
      if (mounted) _notice(l10n.agentStorageTransferCancelled);
    } catch (_) {
      if (mounted) _notice(l10n.speechStorageError);
    } finally {
      if (mounted) setState(() => _pickingFile = false);
    }
  }

  Future<void> _export(
    SpeechProvider speech,
    List<SpeechModel> models,
    Map<String, int> usage,
  ) async {
    if (_pickingFile || speech.busy) return;
    final l10n = context.l10n;
    setState(() => _pickingFile = true);
    try {
      final selected = await showDialog<List<SpeechModel>>(
        context: context,
        builder: (_) => CardTransferDialog<SpeechModel>(
          theme: theme,
          title: l10n.speechExport,
          description: l10n.speechExportSelection,
          items: models,
          idOf: (model) => model.id,
          buildInfo: (model) => SpeechModelInfo(
            theme: theme,
            model: model,
            boundCount: usage[model.id] ?? 0,
            iconBackground: theme.primary,
          ),
          confirmLabel: l10n.speechExportSelected,
          keyPrefix: 'speech-package',
        ),
      );
      if (selected == null || !mounted) return;
      final destination = await getSaveLocation(
        suggestedName: datedExportFileName(
          'lilygobox-voice-model-package${ZstdTar.suffix}',
          suffix: ZstdTar.suffix,
        ),
        acceptedTypeGroups: [ZstdFile.typeGroup(l10n.speechZstdType)],
      );
      if (destination == null || !mounted) return;
      await _report(
        showLibraryTransferProgress(
          context: context,
          theme: theme,
          work: (transfer) =>
              speech.export(selected, destination.path, transfer: transfer),
        ),
        success: l10n.speechExported,
      );
    } on PackageCancelled {
      if (mounted) _notice(l10n.agentStorageTransferCancelled);
    } catch (_) {
      if (mounted) _notice(l10n.speechExportFailed);
    } finally {
      if (mounted) setState(() => _pickingFile = false);
    }
  }

  Future<void> _delete(
    SpeechProvider speech,
    List<SpeechModel> models, {
    bool batch = false,
  }) async {
    if (models.isEmpty || speech.busy || _pickingFile) return;
    final l10n = context.l10n;
    final workspaces = context.read<AiWorkspaceProvider?>();
    if (workspaces?.canDeleteSpeechModel == false) return;
    final confirmedUsage = {
      for (final model in models)
        model:
            workspaces?.speechModelAgents(model) ??
            const <AiSpeechLibraryAgent>[],
    };
    final agents = confirmedUsage.values.expand((agents) => agents).toSet();
    final confirmed = await showLibraryDeleteDialog(
      context: context,
      theme: theme,
      actionKey: 'speech-delete',
      title: batch
          ? l10n.settingsDeleteSelected(models.length)
          : agents.isEmpty
          ? l10n.speechDeleteTitle(models.single.name)
          : l10n.aiRoleplayLibraryDeleteBoundTitle(
              models.single.name,
              agents.length,
            ),
      description: agents.isEmpty
          ? l10n.speechDeleteDescription
          : l10n.speechDeleteBoundDescription,
      agents: agents,
      items: batch
          ? (
              title: l10n.speechDeleteModelsHeading(models.length),
              names: [for (final model in models) model.name],
            )
          : null,
      confirmLabel: agents.isEmpty
          ? l10n.delete
          : l10n.aiRoleplayLibraryDeleteAndUnbind,
    );
    if (!mounted || confirmed != true) return;
    if (speech.busy || !models.every(speech.library.models.contains)) {
      _notice(l10n.speechDeleteUnavailable);
      return;
    }
    final ids = {for (final model in models) model.id};
    Future<bool> removeModels() async {
      final error = await speech.deleteModels(ids);
      if (error != null && mounted) {
        _notice(speechErrorLabel(context.l10n, error));
      }
      return error == null &&
          !speech.library.models.any((model) => ids.contains(model.id));
    }

    if (workspaces == null) {
      if (await removeModels() && batch && mounted) _selection.exit();
    } else if (!await workspaces.deleteSpeechModels(
          confirmedUsage,
          removeModels: removeModels,
        ) &&
        mounted) {
      _notice(
        workspaces.canDeleteSpeechModel
            ? l10n.speechDeleteBindingsChanged
            : l10n.speechDeleteUnavailable,
      );
    } else if (mounted && batch) {
      _selection.exit();
    }
  }

  Future<void> _report(
    Future<SpeechFailureReason?> pending, {
    String? success,
  }) async {
    final error = await pending;
    if (!mounted) return;
    if (error != null) {
      _notice(speechErrorLabel(context.l10n, error));
    } else if (success != null) {
      _notice(success);
    }
  }

  void _notice(String message) =>
      showAppNotice(ScaffoldMessenger.of(context), message);
}
