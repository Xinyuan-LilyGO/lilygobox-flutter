/*
 * @Description: 展示可排序的模型服务列表，并通过弹窗添加或编辑服务。
 */

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/widgets/action_button.dart';
import '../../../../core/widgets/app_notice.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/confirmation_dialog.dart';
import '../../../../core/widgets/desktop_card_selection.dart';
import '../../../settings/presentation/widgets/content_layout.dart';
import '../../data/model_service_configuration_file_service.dart';
import '../../domain/models.dart';
import '../../state/provider.dart';
import 'error_text.dart';
import 'service_editor_dialog.dart';

class AiServiceSettingsContent extends StatefulWidget {
  const AiServiceSettingsContent({super.key, required this.theme});
  final AppTheme theme;

  @override
  State<AiServiceSettingsContent> createState() =>
      _AiServiceSettingsContentState();
}

class _AiServiceSettingsContentState extends State<AiServiceSettingsContent> {
  final _selection = DesktopCardSelection();
  final _selectionFocus = FocusNode();
  Object? _error;
  bool _transferring = false;
  bool _deleting = false;

  @override
  void dispose() {
    _selectionFocus.dispose();
    super.dispose();
  }

  Future<void> _edit(
    AiAssistantProvider assistant, [
    AiModelService? service,
  ]) async {
    final id = await showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (_) => ServiceEditorDialog(
        theme: widget.theme,
        assistant: assistant,
        service: service,
      ),
    );
    if (mounted && id != null) {
      setState(() {
        _error = null;
      });
    }
  }

  Future<void> _delete(
    AiAssistantProvider assistant,
    List<AiModelService> services, {
    bool batch = false,
  }) async {
    if (_deleting ||
        _transferring ||
        !assistant.canChangeService ||
        services.isEmpty) {
      return;
    }
    final l10n = context.l10n;
    final confirmed = await showAppConfirmation(
      context: context,
      theme: widget.theme,
      actionKey: 'ai-service',
      destructive: true,
      title: batch
          ? l10n.settingsDeleteSelected(services.length)
          : l10n.aiDeleteService,
      description: batch
          ? l10n.aiDeleteServicesMessage
          : l10n.aiDeleteServiceMessage(services.single.name),
      confirmLabel: batch ? l10n.delete : l10n.aiDeleteService,
    );
    if (!confirmed || !mounted) return;
    setState(() => _deleting = true);
    try {
      await assistant.removeServices(services.map((service) => service.id));
      if (mounted) {
        setState(() {
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  Future<void> _reorder(
    AiAssistantProvider assistant,
    int oldIndex,
    int newIndex,
  ) async {
    if (!assistant.canChangeService || oldIndex == newIndex) {
      return;
    }
    try {
      await assistant.reorderServices(oldIndex, newIndex);
      if (mounted) setState(() => _error = null);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _transferConfiguration(
    AiAssistantProvider assistant, {
    required bool importing,
  }) async {
    if (_transferring || !assistant.canChangeService) return;
    final l10n = context.l10n;
    setState(() => _transferring = true);
    try {
      if (importing) {
        final source =
            await ModelServiceConfigurationFileService.importConfiguration(
              fileTypeLabel: l10n.aiServiceConfigurationFileType,
            );
        if (source == null || !mounted) return;
        final confirmed = await showAppConfirmation(
          context: context,
          theme: widget.theme,
          actionKey: 'import-model-services',
          title: l10n.aiServiceConfigurationImportTitle,
          description: l10n.aiServiceConfigurationImportHelp,
          confirmLabel: l10n.configurationImport,
        );
        if (!confirmed || !mounted) return;
        await assistant.importServiceConfiguration(source);
      } else {
        final source = await assistant.exportServiceConfiguration();
        if (!mounted) return;
        final exported =
            await ModelServiceConfigurationFileService.exportConfiguration(
              source,
              fileTypeLabel: l10n.aiServiceConfigurationFileType,
            );
        if (!exported) return;
      }
      if (!mounted) return;
      setState(() => _error = null);
      _showTransferMessage(
        importing
            ? l10n.configurationImportSucceeded
            : l10n.configurationExportSucceeded,
      );
    } on FormatException {
      if (mounted) _showTransferMessage(l10n.aiServiceConfigurationInvalid);
    } catch (_) {
      if (mounted) {
        _showTransferMessage(
          importing
              ? l10n.configurationImportFailed
              : l10n.configurationExportFailed,
        );
      }
    } finally {
      if (mounted) setState(() => _transferring = false);
    }
  }

  void _showTransferMessage(String message) {
    showAppNotice(ScaffoldMessenger.of(context), message);
  }

  @override
  Widget build(BuildContext context) {
    final assistant = context.watch<AiAssistantProvider>();
    final theme = widget.theme;
    final l10n = context.l10n;
    final busy = _transferring || _deleting || !assistant.canChangeService;
    final ids = assistant.services.map((service) => service.id).toList();
    _selection.retain(ids);
    void deleteSelected() => _delete(
      assistant,
      assistant.services
          .where((service) => _selection.selected.contains(service.id))
          .toList(),
      batch: true,
    );
    return DesktopCardSelectionRegion(
      focusNode: _selectionFocus,
      selection: _selection,
      ids: ids,
      enabled: !busy,
      onChanged: () => setState(() {}),
      onDelete: busy ? null : deleteSelected,
      child: SettingsReorderableScrollView(
        listKey: const ValueKey('ai-service-list'),
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
                      SettingsContentHeader(
                        theme: theme,
                        title: l10n.aiServiceTitle,
                        description: l10n.aiServiceDescription,
                      ),
                      SettingsSection(
                        theme: theme,
                        title: l10n.aiServiceConfiguration,
                        description: l10n.aiServiceConfigurationHelp,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            AppActionButton.settings(
                              key: const ValueKey('ai-export-services'),
                              theme: theme,
                              label: l10n.configurationExport,
                              onPressed: busy || assistant.services.isEmpty
                                  ? null
                                  : () => _transferConfiguration(
                                      assistant,
                                      importing: false,
                                    ),
                            ),
                            AppActionButton.settings(
                              key: const ValueKey('ai-import-services'),
                              theme: theme,
                              label: l10n.configurationImport,
                              onPressed: busy
                                  ? null
                                  : () => _transferConfiguration(
                                      assistant,
                                      importing: true,
                                    ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      if (!assistant.credentialLoaded)
                        const Center(child: CircularProgressIndicator())
                      else ...[
                        DesktopCardSelectionTarget(
                          child: SettingsCollectionHeader(
                            theme: theme,
                            title: l10n.aiAddedServices,
                            description: l10n.aiAddedServicesHelp,
                            actionKey: const ValueKey('ai-add-service'),
                            actionLabel: l10n.aiAddModelService,
                            onAction: busy ? null : () => _edit(assistant),
                            extraAction: _selection.selected.isEmpty
                                ? null
                                : AppActionButton.compact(
                                    key: const ValueKey(
                                      'ai-delete-selected-services',
                                    ),
                                    theme: theme,
                                    label: l10n.settingsDeleteSelected(
                                      _selection.selected.length,
                                    ),
                                    destructive: true,
                                    onPressed: busy ? null : deleteSelected,
                                  ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (assistant.services.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 32),
                            child: Center(
                              child: Text(
                                l10n.aiNoServices,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: theme.textColorTertiary,
                                ),
                              ),
                            ),
                          ),
                      ],
                      if (_error ?? assistant.configurationError
                          case final error?) ...[
                        const SizedBox(height: 12),
                        Text(
                          aiErrorText(l10n, error),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    if (assistant.credentialLoaded &&
                        assistant.services.isNotEmpty)
                      const SizedBox(height: 12),
                  ],
                ),
        itemCount: assistant.credentialLoaded
            ? assistant.services.length
            : 0,
        onReorderStart: (index) {
          final id = ids[index];
          _selectionFocus.requestFocus();
          if (!_selection.selected.contains(id)) {
            setState(() => _selection.select(id, ids));
          }
        },
        onReorderItem: (oldIndex, newIndex) =>
            _reorder(assistant, oldIndex, newIndex),
        itemBuilder: (context, index) {
          final service = assistant.services[index];
          return RepaintBoundary(
            key: ValueKey(service.id),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: DesktopSelectableCard(
                id: service.id,
                theme: theme,
                selectedOutsideRegion: true,
                child: _serviceRow(
                  assistant: assistant,
                  service: service,
                  index: index,
                  busy: busy,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _serviceRow({
    required AiAssistantProvider assistant,
    required AiModelService service,
    required int index,
    required bool busy,
  }) {
    final l10n = context.l10n;
    final theme = widget.theme;
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          service.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: theme.textColorPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${l10n.aiBaseUrlLabel}: ${service.baseUrl}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11, color: theme.textColorSecondary),
        ),
      ],
    );
    final actions = Wrap(
      spacing: 4,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        AppActionButton(
          theme: theme,
          label: l10n.aiEditService,
          onPressed: busy ? null : () => _edit(assistant, service),
        ),
        AppActionButton(
          key: ValueKey('ai-delete-service-${service.id}'),
          theme: theme,
          destructive: true,
          label: l10n.delete,
          icon: Symbols.delete_outline_rounded,
          iconSize: 16,
          iconSpacing: 6,
          fontSize: 12,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          onPressed: busy ? null : () => _delete(assistant, [service]),
        ),
      ],
    );
    final canDrag = !busy && assistant.services.length > 1;
    return Material(
      key: ValueKey('ai-service-card-${service.id}'),
      color: theme.primary,
      borderRadius: AppCornerRadius.settingsPanel,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Semantics(
              label: l10n.aiDragService,
              enabled: canDrag,
              onIncrease: canDrag && index < assistant.services.length - 1
                  ? () => _reorder(assistant, index, index + 1)
                  : null,
              onDecrease: canDrag && index > 0
                  ? () => _reorder(assistant, index, index - 1)
                  : null,
              child: AppTooltip(
                message: l10n.aiDragService,
                child: MouseRegion(
                  cursor: canDrag
                      ? SystemMouseCursors.grab
                      : SystemMouseCursors.basic,
                  child: ReorderableDragStartListener(
                    key: ValueKey('ai-drag-service-${service.id}'),
                    index: index,
                    enabled: canDrag,
                    child: Container(
                      color: Colors.transparent,
                      width: 28,
                      height: 28,
                      child: Icon(
                        Symbols.drag_indicator_rounded,
                        size: 20,
                        color: theme.iconColor,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth <
                      620 * MediaQuery.textScalerOf(context).scale(1)) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        details,
                        const SizedBox(height: 8),
                        Align(alignment: Alignment.centerRight, child: actions),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: details),
                      const SizedBox(width: 12),
                      actions,
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
