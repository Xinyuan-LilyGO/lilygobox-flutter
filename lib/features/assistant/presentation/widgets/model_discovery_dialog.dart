import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/keyboard/shortcut_modifiers.dart';
import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/widgets/action_button.dart';
import '../../../../core/widgets/app_scroll_behavior.dart';
import '../../../../core/widgets/confirmation_dialog.dart';
import '../../../../core/widgets/desktop_card_selection.dart';
import '../../../../core/widgets/dialog_style.dart';
import '../../domain/models.dart';
import 'error_text.dart';

typedef ModelCatalogLoader = Future<AiModelCatalog> Function(
  Future<void> abort,
  ValueChanged<AiRequestRetry> onRetry,
  VoidCallback onRetryEnd,
);

class ModelDiscoveryDialog extends StatefulWidget {
  const ModelDiscoveryDialog({
    super.key,
    required this.theme,
    required this.existingModels,
    required this.load,
  });

  final AppTheme theme;
  final Set<String> existingModels;
  final ModelCatalogLoader load;

  @override
  State<ModelDiscoveryDialog> createState() => _ModelDiscoveryDialogState();
}

class _ModelDiscoveryDialogState extends State<ModelDiscoveryDialog> {
  final _abort = Completer<void>();
  AiModelCatalog? _catalog;
  Object? _error;
  AiRequestRetry? _retry;
  Timer? _countdown;
  int _seconds = 0;
  final _selection = DesktopCardSelection();
  final _selectionFocus = FocusNode();
  Set<String> get _selectedModels => _selection.selected;

  @override
  void initState() {
    super.initState();
    _selectionFocus.requestFocus();
    unawaited(_load());
  }

  bool get _loading =>
      !_abort.isCompleted && _catalog == null && _error == null;

  void _onRetry(AiRequestRetry retry) {
    if (!_loading) return;
    _countdown?.cancel();
    setState(() {
      _retry = retry;
      _seconds = retry.remainingSeconds(Duration.zero);
    });
    // 只刷新等待提示，实际重发和等待结束均由请求层控制。
    if (_seconds == 0) return;
    _countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
      final seconds = retry.remainingSeconds(Duration(seconds: timer.tick));
      if (seconds == 0) timer.cancel();
      setState(() => _seconds = seconds);
    });
  }

  void _onRetryEnd() {
    if (!_loading || _retry == null) return;
    _countdown?.cancel();
    setState(() => _retry = null);
  }

  void _cancel() {
    _countdown?.cancel();
    if (!_abort.isCompleted) _abort.complete();
  }

  Future<void> _load() async {
    try {
      final catalog = await widget.load(_abort.future, _onRetry, _onRetryEnd);
      if (mounted && !_abort.isCompleted) {
        setState(() {
          _catalog = catalog;
          _selectedModels.addAll(
            catalog.models.where(
              (model) => !widget.existingModels.contains(model),
            ),
          );
        });
      }
    } catch (error) {
      if (mounted && !_abort.isCompleted) setState(() => _error = error);
    } finally {
      _countdown?.cancel();
      _retry = null;
    }
  }

  @override
  void dispose() {
    _cancel();
    _selectionFocus.dispose();
    super.dispose();
  }

  void _selectModel(String model, List<String> models) {
    final modifiers = AppShortcutModifiers.instance;
    _selectionFocus.requestFocus();
    setState(() {
      _selection.select(
        model,
        models,
        control: modifiers.isPrimaryPressed,
        shift: modifiers.isShiftPressed,
      );
    });
  }

  AiModelCatalog _selectedCatalog(AiModelCatalog catalog) {
    final models = catalog.models
        .where(
          (model) =>
              widget.existingModels.contains(model) ||
              _selectedModels.contains(model),
        )
        .toList();
    final included = models.toSet();
    return AiModelCatalog(
      models: models,
      imageInputs: {
        for (final entry in catalog.imageInputs.entries)
          if (included.contains(entry.key)) entry.key: entry.value,
      },
      serviceTiers: {
        for (final entry in catalog.serviceTiers.entries)
          if (included.contains(entry.key)) entry.key: entry.value,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final catalog = _catalog;
    final added =
        catalog?.models
            .where((model) => !widget.existingModels.contains(model))
            .toList() ??
        const <String>[];
    final loading = catalog == null && _error == null;
    final retry = _retry;
    final total = retry?.total;
    final retryText = retry == null
        ? null
        : l10n.aiRetryWithReason(
            total == null
                ? l10n.aiRequestRetryRecord(retry.attempt)
                : _seconds > 0
                ? l10n.aiRetryCountdown(_seconds, retry.attempt, total)
                : l10n.aiRetryAttempt(retry.attempt, total),
            aiRetryReason(l10n, retry.error),
          );
    final dialog = DesktopCardSelectionRegion(
      focusNode: _selectionFocus,
      selection: _selection,
      ids: added,
      onChanged: () => setState(() {}),
      onDelete: null,
      child: AppDialog(
        key: const ValueKey('ai-model-discovery-dialog'),
        theme: widget.theme,
        title: l10n.aiFetchModels,
        constraints: const BoxConstraints(maxWidth: 520),
        contentPadding: const EdgeInsets.fromLTRB(0, 20, 0, 24),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 420),
          child: SizedBox(
            width: 468,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        key: const ValueKey('ai-model-discovery-summary'),
                        liveRegion: true,
                        child: Text(
                          loading
                              ? retryText ?? l10n.aiModelDiscoveryLoading
                              : _error != null
                              ? aiErrorText(l10n, _error!)
                              : catalog!.models.isEmpty
                              ? l10n.aiModelDiscoveryEmpty
                              : l10n.aiModelDiscoverySummary(
                                  catalog.models.length,
                                  added.length,
                                  catalog.models.length - added.length,
                                ),
                          style: TextStyle(
                            color: _error != null || retry != null
                                ? Theme.of(context).colorScheme.error
                                : widget.theme.textColorSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      if (loading)
                        const Padding(
                          padding: EdgeInsets.only(top: 16),
                          child: LinearProgressIndicator(),
                        ),
                      if (catalog != null &&
                          catalog.models.isNotEmpty &&
                          added.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(l10n.aiModelDiscoveryUnchanged),
                        ),
                      if (added.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(
                          l10n.aiModelDiscoveryNewModels,
                          key: const ValueKey(
                            'ai-model-discovery-list-heading',
                          ),
                          style: AppDialogStyle.fieldTitleStyle(widget.theme),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ),
                ),
                if (added.isNotEmpty)
                  Flexible(
                    child: ScrollbarTheme(
                      data: ScrollbarTheme.of(context).copyWith(
                        crossAxisMargin: AppScrollBehavior.scrollbarEdgeInset,
                        mainAxisMargin: AppScrollBehavior.scrollbarEdgeInset,
                      ),
                      child: SingleChildScrollView(
                        key: const ValueKey('ai-model-discovery-scroll'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 2,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final model in added)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: DesktopCardSelectionMenu(
                                  key: ValueKey(model),
                                  id: model,
                                  theme: widget.theme,
                                  child: Semantics(
                                    selected: _selectedModels.contains(model),
                                    button: true,
                                    child: _HoverableModelRow(
                                      rowKey: ValueKey(
                                        'ai-model-discovery-row-$model',
                                      ),
                                      theme: widget.theme,
                                      selected: _selectedModels.contains(model),
                                      model: model,
                                      onTap: () => _selectModel(model, added),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          DesktopCardSelectionTarget(
            child: AppActionButton.dialog(
              key: const ValueKey('ai-cancel-model-discovery'),
              theme: widget.theme,
              label: loading
                  ? l10n.aiModelDiscoveryCancel
                  : l10n.settingsCancel,
              onPressed: () => Navigator.pop(context),
            ),
          ),
          if (catalog != null && catalog.models.isNotEmpty)
            DesktopCardSelectionTarget(
              child: AppActionButton.dialog(
                key: const ValueKey('ai-apply-model-discovery'),
                theme: widget.theme,
                primary: true,
                label: added.isNotEmpty
                    ? l10n.aiModelDiscoveryAdd
                    : l10n.aiModelDiscoveryUpdate,
                onPressed:
                    added.isNotEmpty &&
                        _selectedModels.isEmpty &&
                        !catalog.models.any(widget.existingModels.contains)
                    ? null
                    : () => Navigator.pop(context, _selectedCatalog(catalog)),
              ),
            ),
        ],
      ),
    );
    // 点击取消、遮罩或按 Esc 均在退场动画开始时中止请求，不等 dispose。
    return PopScope<AiModelCatalog>(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _cancel();
      },
      child: dialog,
    );
  }
}

class _HoverableModelRow extends StatefulWidget {
  const _HoverableModelRow({
    required this.rowKey,
    required this.theme,
    required this.selected,
    required this.model,
    required this.onTap,
  });

  final Key rowKey;
  final AppTheme theme;
  final bool selected;
  final String model;
  final VoidCallback onTap;

  @override
  State<_HoverableModelRow> createState() => _HoverableModelRowState();
}

class _HoverableModelRowState extends State<_HoverableModelRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final baseColor = widget.theme.adaptiveColor(
      dark: widget.theme.secondary,
      light: widget.theme.card,
    );
    return MouseRegion(
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: GestureDetector(
        key: widget.rowKey,
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 167),
          curve: Curves.fastOutSlowIn,
          decoration: BoxDecoration(
            color: _hovered
                ? widget.theme.interactionHoverColor(baseColor)
                : baseColor,
            border: Border.all(
              color: widget.selected
                  ? widget.theme.basePrimary
                  : Colors.transparent,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Text(
              widget.model,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: widget.theme.textColorPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
