/*
 * @Description: 为主页提供右键菜单风格的服务分组模型菜单与设备风格搜索框。
 */

import 'dart:math' as math;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/widgets/app_capsule_slider.dart';
import '../../../../core/widgets/app_scroll_behavior.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/interaction_decoration.dart';
import '../../../../core/widgets/menu_item_surface.dart';
import '../../../../core/widgets/popup_menu_surface.dart';
import '../../../../core/widgets/popup_menu_transition.dart';
import '../../../../core/widgets/settings/search_field.dart';
import '../../../../generated/l10n/app_localizations.dart';
import '../../domain/models.dart';
import '../../domain/reasoning.dart';
import '../../state/provider.dart';
import 'error_text.dart';
import 'model_brand_icon.dart';
import 'reasoning_effort_label.dart';

class ModelSelector extends StatefulWidget {
  const ModelSelector({
    super.key,
    required this.theme,
    required this.assistant,
    this.selectedServiceId,
    this.selectedModel,
    this.onSelected,
    this.auxiliarySelection,
    this.auxiliaryFollowsChat = true,
    this.onAuxiliarySelected,
    this.fieldSurfaceColor,
    this.wrapLabel = false,
    this.compact = false,
    this.showReasoning = true,
    this.dropdownTapRegionGroupId,
    this.triggerKey,
    this.transparentTrigger = false,
  }) : assert(onAuxiliarySelected == null || onSelected == null);
  final AppTheme theme;
  final AiAssistantProvider assistant;

  /// 外部选择使用调用者提供的独立草稿，并复用完整模型／强度页面。
  final String? selectedServiceId;
  final String? selectedModel;
  final void Function(String serviceId, String model)? onSelected;
  final AiModelSelection? auxiliarySelection;
  final bool auxiliaryFollowsChat;
  final ValueChanged<AiModelSelection>? onAuxiliarySelected;
  final Color? fieldSurfaceColor;
  final bool wrapLabel;
  final bool compact;
  final bool showReasoning;
  final Object? dropdownTapRegionGroupId;
  final Key? triggerKey;
  final bool transparentTrigger;

  static const compactWidth = 32.0;
  static const labelChromeWidth = 22.0;

  static String labelFor(
    AppLocalizations l10n,
    String? model,
    AiReasoningEffort? effort,
  ) => model == null
      ? l10n.aiSelectModel
      : effort == null
      ? model
      : '$model · ${reasoningEffortLabel(l10n, effort)}';

  @override
  State<ModelSelector> createState() => _ModelSelectorState();
}

class _ModelSelectorState extends State<ModelSelector> {
  final _menu = MenuController();
  final _dismissGroup = Object();
  final _buttonKey = GlobalKey();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  ScrollController _scroll = ScrollController();
  final _selectedModelKey = GlobalKey();
  final _serviceHeaderKeys = <String, GlobalKey>{};
  bool _revealSelected = false;
  final _pinnedService = ValueNotifier<String?>(null);
  List<({double offset, String name})> _headerOffsets = const [];
  double? _selectedTargetOffset;
  Object? _error;
  int _openRevision = 0;
  double? _fieldMenuHeight;
  String? _reasoningModel;
  int _effortIndex = 0;

  bool get _auxiliary => widget.onAuxiliarySelected != null;
  bool get _external => _auxiliary || widget.onSelected != null;
  bool get _followsChatModel =>
      _auxiliary && widget.auxiliarySelection == null && widget.auxiliaryFollowsChat;
  String? get _selectedServiceId => _auxiliary && !_followsChatModel
      ? widget.auxiliarySelection?.serviceId
      : widget.onSelected != null
      ? widget.selectedServiceId
      : widget.assistant.selectedService?.id;
  String? get _selectedModel => _auxiliary && !_followsChatModel
      ? widget.auxiliarySelection?.model
      : widget.onSelected != null
      ? widget.selectedModel
      : widget.assistant.selectedModel;
  AiReasoningEffort? get _selectedEffort => _auxiliary && !_followsChatModel
      ? switch (widget.auxiliarySelection) {
          final selection? => widget.assistant.auxiliaryModelEffort(selection),
          null => null,
        }
      : widget.assistant.reasoningEffort;
  List<AiProcessingSpeed> get _selectedSpeeds =>
      _auxiliary && !_followsChatModel
      ? widget.assistant.processingSpeedsFor(_selectedServiceId, _selectedModel)
      : widget.assistant.processingSpeeds;
  AiProcessingSpeed get _selectedSpeed => _auxiliary && !_followsChatModel
      ? switch (widget.auxiliarySelection) {
          final selection? => widget.assistant.auxiliaryModelSpeed(selection),
          null => AiProcessingSpeed.standard,
        }
      : widget.assistant.processingSpeed;
  Iterable<AiModelService> get _services => widget.assistant.services.where(
    (service) => !_external || widget.assistant.hasServiceKey(service.id),
  );
  bool get _canSelect => _external || widget.assistant.canChangeService;

  bool _isSelectedModel(AiModelService service, String model) =>
      _selectedServiceId == service.id && _selectedModel == model;

  // 吸顶标题保留半透明底色，让下方经过的模型项仍能被看见。
  Color get _serviceHeadingColor =>
      widget.theme.popupSurfaceColor.withValues(alpha: 0.86);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_updatePinnedService);
    _lastAssistantSelection = _assistantSelection;
    widget.assistant.addListener(_assistantSelectionChanged);
  }

  Object? _lastAssistantSelection;
  Object get _assistantSelection => (
    widget.assistant.selectedService?.id,
    widget.assistant.selectedModel,
    widget.assistant.reasoningEffort,
    widget.assistant.processingSpeed,
  );

  void _assistantSelectionChanged() {
    final selection = _assistantSelection;
    if (!mounted || _lastAssistantSelection == selection) return;
    setState(() {
      _lastAssistantSelection = selection;
      if (_reasoningModel != _selectedModel) _reasoningModel = null;
    });
  }

  @override
  void didUpdateWidget(covariant ModelSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assistant != widget.assistant) {
      oldWidget.assistant.removeListener(_assistantSelectionChanged);
      widget.assistant.addListener(_assistantSelectionChanged);
      _lastAssistantSelection = _assistantSelection;
    }
  }

  void _updatePinnedService() {
    if (!mounted || !_scroll.hasClients) return;
    final scrollOffset = _scroll.offset;
    String? name;
    for (final header in _headerOffsets) {
      if (header.offset <= scrollOffset + 1 || name == null) {
        name = header.name;
      }
    }
    if (name != _pinnedService.value) _pinnedService.value = name;
  }

  void _resetScrollController(double initialOffset) {
    _scroll.removeListener(_updatePinnedService);
    _scroll.dispose();
    _scroll = ScrollController(initialScrollOffset: initialOffset)
      ..addListener(_updatePinnedService);
  }

  void _positionModelList() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_menu.isOpen || !_scroll.hasClients) return;
      if (_revealSelected && _search.text.isEmpty) {
        if (_selectedTargetOffset case final target?) {
          _revealSelected = false;
          final clamped = target.clamp(
            _scroll.position.minScrollExtent,
            _scroll.position.maxScrollExtent,
          );
          if ((_scroll.offset - clamped).abs() > 0.5) {
            _scroll.jumpTo(clamped);
          }
        }
      }
      _updatePinnedService();
    });
  }

  void _showModels() {
    setState(() {
      _reasoningModel = null;
      _revealSelected = true;
      _pinnedService.value = null;
    });
  }

  Widget _serviceHeading(
    String name, {
    Key? key,
    double? height,
    double topBleed = 0,
    double startInset = 0,
    double endInset = 0,
    bool showText = true,
    Color? backgroundColor,
  }) {
    final child = ColoredBox(
      key: key,
      color: backgroundColor ?? _serviceHeadingColor,
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          startInset,
          8 + topBleed,
          endInset,
          8,
        ),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: showText
              ? Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.3,
                    fontWeight: FontWeight.w500,
                    color: widget.theme.textColorTertiary,
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ),
    );
    return height == null
        ? child
        : SizedBox(height: height + topBleed, child: child);
  }

  @override
  void dispose() {
    widget.assistant.removeListener(_assistantSelectionChanged);
    _search.dispose();
    _searchFocus.dispose();
    _scroll.dispose();
    _pinnedService.dispose();
    super.dispose();
  }

  Future<void> _select(AiModelService service, String model) async {
    if (widget.onAuxiliarySelected case final pick?) {
      final sameModel =
          _selectedServiceId == service.id && _selectedModel == model;
      final speeds = widget.assistant.processingSpeedsFor(service.id, model);
      final effort = sameModel
          ? _selectedEffort
          : widget.assistant.auxiliaryModelEffort((
              serviceId: service.id,
              model: model,
              reasoningEffort: null,
              processingSpeed: null,
            ));
      final speed = speeds.isEmpty
          ? null
          : sameModel
          ? _selectedSpeed
          : widget.assistant.auxiliaryModelSpeed((
              serviceId: service.id,
              model: model,
              reasoningEffort: null,
              processingSpeed: null,
            ));
      pick((
        serviceId: service.id,
        model: model,
        reasoningEffort: effort,
        processingSpeed: speed,
      ));
      final options = widget.showReasoning
          ? AiReasoningCapabilities.forModel(model).levels
          : const <AiReasoningEffort>[];
      if (options.isEmpty) {
        _menu.close();
      } else {
        _searchFocus.unfocus();
        setState(() {
          _reasoningModel = model;
          _effortIndex = options.indexWhere((option) => option == effort);
        });
      }
      return;
    }
    try {
      await widget.assistant.selectModel(service.id, model);
      if (!mounted) return;
      widget.onSelected?.call(service.id, model);
      if (AiReasoningCapabilities.forModel(model).levels.isEmpty) {
        _menu.close();
      }
      setState(() {
        _error = null;
        _reasoningModel = AiReasoningCapabilities.forModel(model).levels.isEmpty
            ? null
            : model;
        _effortIndex = _effortOptions.indexWhere(
          (effort) => effort == widget.assistant.reasoningEffort,
        );
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  List<AiReasoningEffort> get _effortOptions =>
      AiReasoningCapabilities.forModel(_reasoningModel ?? '').levels;

  Future<void> _saveEffort() async {
    if (widget.onAuxiliarySelected case final pick?) {
      final serviceId = _selectedServiceId;
      final model = _selectedModel;
      if (serviceId == null || model == null || model != _reasoningModel) {
        return;
      }
      final effort = _effortOptions[_effortIndex];
      if (_followsChatModel && effort == _selectedEffort) return;
      pick((
        serviceId: serviceId,
        model: model,
        reasoningEffort: effort,
        processingSpeed: _selectedSpeed,
      ));
      return;
    }
    try {
      await widget.assistant.setReasoningEffort(_effortOptions[_effortIndex]);
      if (mounted) setState(() => _error = null);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _effortIndex = _effortOptions.indexWhere(
            (effort) => effort == widget.assistant.reasoningEffort,
          );
        });
      }
    }
  }

  Widget _processingSpeedToggle() {
    final assistant = widget.assistant;
    final theme = widget.theme;
    final l10n = context.l10n;
    final speeds = _selectedSpeeds;
    final speed = _selectedSpeed;
    final next = speeds[(math.max(0, speeds.indexOf(speed)) + 1) % speeds.length];
    final label = processingSpeedLabel(l10n, speed);
    final description = '${l10n.aiProcessingSpeed}: $label';
    final color = speed == AiProcessingSpeed.standard
        ? theme.textColorTertiary
        : theme.basePrimary;
    return AppTooltip(
      message: label,
      child: Semantics(
        label: description,
        button: true,
        child: MenuItemSurface(
          key: const ValueKey('ai-processing-speed-toggle'),
          theme: theme,
          backgroundColor: theme.popupSurfaceColor,
          borderRadius: BorderRadius.circular(16),
          onPressed: _auxiliary || assistant.canChangeService
              ? () async {
                  if (widget.onAuxiliarySelected case final pick?) {
                    final serviceId = _selectedServiceId;
                    final model = _selectedModel;
                    if (serviceId == null || model == null) return;
                    if (_followsChatModel && next == _selectedSpeed) return;
                    pick((
                      serviceId: serviceId,
                      model: model,
                      reasoningEffort: _selectedEffort,
                      processingSpeed: next,
                    ));
                    return;
                  }
                  try {
                    await assistant.setProcessingSpeed(next);
                    if (mounted) setState(() => _error = null);
                  } catch (error) {
                    if (mounted) setState(() => _error = error);
                  }
                }
              : null,
          child: SizedBox(
            width: 32,
            height: 32,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: speed == AiProcessingSpeed.ultrafast
                  ? Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned(
                          left: 0,
                          child: Icon(
                            Symbols.bolt_rounded,
                            fill: 1,
                            size: 18,
                            color: color,
                          ),
                        ),
                        Positioned(
                          right: 0,
                          child: Icon(
                            Symbols.bolt_rounded,
                            fill: 1,
                            size: 18,
                            color: color,
                          ),
                        ),
                      ],
                    )
                  : Icon(
                      Symbols.bolt_rounded,
                      fill: speed == AiProcessingSpeed.standard ? 0 : 1,
                      size: 19,
                      color: color,
                    ),
            ),
          ),
        ),
      ),
    );
  }

  static const _reasoningPanelInset = 10.0;
  static const _reasoningHeaderFontSize = 13.0;
  static const _reasoningHeaderLineHeight = 1.2;
  static const _reasoningHeaderVerticalPadding = 6.0;

  Widget _reasoningContent(double headerHeight, BorderRadius headerRadius) {
    final theme = widget.theme;
    final l10n = context.l10n;
    final options = _effortOptions;
    final index = _effortIndex.clamp(0, options.length - 1);
    return SizedBox(
      key: const ValueKey('ai-reasoning-panel'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MenuItemSurface(
            key: const ValueKey('ai-reasoning-models'),
            theme: theme,
            backgroundColor: theme.popupSurfaceColor,
            borderRadius: headerRadius,
            onPressed: _showModels,
            child: Container(
              height: headerHeight,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                children: [
                  IconTheme.merge(
                    data: IconThemeData(color: theme.textColorPrimary),
                    child: ModelBrandIcon(model: _reasoningModel),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      _reasoningModel!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: _reasoningHeaderFontSize,
                        height: _reasoningHeaderLineHeight,
                        color: theme.textColorPrimary,
                      ),
                    ),
                  ),
                  const Icon(Symbols.chevron_right_rounded, size: 16),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 32,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 34),
                  child: Text(
                    l10n.aiReasoningEffort,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.textColorTertiary,
                    ),
                  ),
                ),
                if (_selectedSpeeds.isNotEmpty)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: _processingSpeedToggle(),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            reasoningEffortLabel(l10n, options[index]),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: theme.basePrimary,
            ),
          ),
          const SizedBox(height: 14),
          AppCapsuleSlider(
            key: const ValueKey('ai-reasoning-slider'),
            theme: theme,
            value: index / (options.length - 1),
            divisions: options.length - 1,
            icon: Symbols.neurology_rounded,
            snapToDivisions: true,
            label: l10n.aiReasoningEffort,
            semanticFormatter: (value) => reasoningEffortLabel(
              l10n,
              options[(value * (options.length - 1)).round()],
            ),
            onChanged: _auxiliary || widget.assistant.canChangeService
                ? (value) => setState(() {
                    _effortIndex = (value * (options.length - 1)).round();
                  })
                : null,
            onChangeEnd: (_) => _saveEffort(),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                reasoningEffortLabel(l10n, options.first),
                style: TextStyle(fontSize: 11, color: theme.textColorTertiary),
              ),
              Text(
                reasoningEffortLabel(l10n, options.last),
                style: TextStyle(fontSize: 11, color: theme.textColorTertiary),
              ),
            ],
          ),
          if (_error case final error?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                aiErrorText(l10n, error),
                style: TextStyle(
                  fontSize: 12,
                  color: theme.materialColors.error,
                ),
              ),
            ),
        ],
      ),
    );
  }

  static const _modelListInset = 10.0;
  static const _modelFontSize = 13.0;
  static const _modelLineHeight = 1.5;
  static const _modelRowPadding = EdgeInsets.symmetric(horizontal: 6, vertical: 4);

  double _modelRowHeight(BuildContext context) => math.max(
    28.0,
    (MediaQuery.textScalerOf(context).scale(_modelFontSize) * _modelLineHeight +
            _modelRowPadding.vertical)
        .ceilToDouble(),
  );

  Widget _menuContent(double menuWidth, double menuMaxHeight) {
    final l10n = context.l10n;
    final theme = widget.theme;
    final assistant = widget.assistant;
    final hoverForeground = theme.materialColors.onPrimary;
    final rowHeight = _modelRowHeight(context);
    final headingHeight =
        (MediaQuery.textScalerOf(context).scale(11.0) * 1.3).ceilToDouble() +
        16.0;
    final query = _search.text.trim().toLowerCase();
    final groups = [
      for (final service in _services)
        (
          service,
          service.models
              .where(
                (model) =>
                    '${service.name} $model'.toLowerCase().contains(query),
              )
              .toList(),
        ),
    ].where((group) => group.$2.isNotEmpty).toList();
    final entries = <({
      AiModelService? service,
      String? model,
      double height,
    })>[];
    final headerOffsets = <({double offset, String name})>[];
    double? selectedTargetOffset;
    var cursor = 0.0;
    for (final (service, models) in groups) {
      if (service != groups.first.$1) {
        entries.add((service: null, model: null, height: 8.0));
        cursor += 8.0;
      }
      headerOffsets.add((offset: cursor, name: service.name));
      entries.add((service: service, model: null, height: headingHeight));
      cursor += headingHeight;
      for (final model in models) {
        if (model != models.first) {
          entries.add((service: null, model: null, height: 4.0));
          cursor += 4.0;
        }
        if (_isSelectedModel(service, model)) {
          selectedTargetOffset = cursor - headingHeight;
        }
        entries.add((service: service, model: model, height: rowHeight));
        cursor += rowHeight;
      }
    }
    _headerOffsets = headerOffsets;
    _selectedTargetOffset = selectedTargetOffset;
    // Keep the full list height whenever the popup can fit it. A percentage
    // of the window made even long catalogs collapse on shorter desktops.
    final headerSpace = 48 + MediaQuery.textScalerOf(context).scale(32);
    final listMaxHeight = (menuMaxHeight - headerSpace).clamp(100.0, 280.0);
    if (!_scroll.hasClients && _revealSelected && _search.text.isEmpty) {
      final maxExtent = math.max(0.0, cursor - listMaxHeight);
      final initialOffset = (selectedTargetOffset ?? 0.0).clamp(
        0.0,
        maxExtent,
      );
      if (_scroll.initialScrollOffset != initialOffset) {
        _resetScrollController(initialOffset);
      }
    }
    _positionModelList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            _modelListInset + 6,
            0,
            _modelListInset + 6,
            8,
          ),
          child: Text(
            l10n.aiSelectModel,
            key: const ValueKey('ai-model-menu-title'),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: theme.textColorPrimary,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: _modelListInset),
          child: SettingSearchField(
            fieldKey: const ValueKey('ai-model-search'),
            theme: theme,
            controller: _search,
            focusNode: _searchFocus,
            hintText: l10n.aiSearchModels,
            backgroundColor: theme.primary,
            onChanged: (_) => setState(() {}),
            onClear: () => setState(_search.clear),
          ),
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: listMaxHeight),
          child: ScrollbarTheme(
            data: ScrollbarTheme.of(context).copyWith(
              crossAxisMargin: AppScrollBehavior.scrollbarEdgeInset,
            ),
            child: AppScrollDecoration(
              controller: _scroll,
              builder: (context, child) => Scrollbar(
                key: const ValueKey('ai-model-list-scrollbar'),
                controller: _scroll,
                child: child,
              ),
              child: ScrollConfiguration(
                behavior: const AppScrollBehavior(scrollbars: false),
                child: ValueListenableBuilder<String?>(
                  valueListenable: _pinnedService,
                  builder: (context, name, child) => Stack(
                    clipBehavior: Clip.none,
                    children: [
                      child!,
                      if (name != null)
                        Positioned(
                          top: -1,
                          left: 0,
                          right: 0,
                          child: IgnorePointer(
                            child: _serviceHeading(
                              name,
                              key: const ValueKey('ai-model-pinned-service'),
                              height: headingHeight,
                              topBleed: 1,
                              startInset: _modelListInset,
                              endInset: _modelListInset +
                                  AppScrollBehavior.scrollbarEdgeInset,
                            ),
                          ),
                        ),
                    ],
                  ),
                  child: NotificationListener<ScrollMetricsNotification>(
                        onNotification: (_) {
                          if (_revealSelected && _search.text.isEmpty) {
                            _positionModelList();
                          } else {
                            _updatePinnedService();
                          }
                          return false;
                        },
                        child: groups.isEmpty
                            ? SingleChildScrollView(
                                key: const ValueKey('ai-model-list-scroll'),
                                controller: _scroll,
                                primary: false,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 12,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Symbols.dns_rounded,
                                        size: 24,
                                        color: theme.textColorTertiary,
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        assistant.services.isEmpty
                                            ? l10n.aiNoServices
                                            : l10n.aiNoMatchingModels,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 12,
                                          height: 1.5,
                                          color: theme.textColorTertiary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : SizedBox(
                                width: menuWidth,
                                height: math.min(listMaxHeight, cursor),
                                child: ListView.builder(
                                  key: const ValueKey('ai-model-list-scroll'),
                                  controller: _scroll,
                                  primary: false,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: _modelListInset,
                                  ),
                                  itemExtentBuilder: (index, _) =>
                                      entries[index].height,
                                  itemCount: entries.length,
                                  itemBuilder: (context, index) {
                                  final entry = entries[index];
                                  final service = entry.service;
                                  final model = entry.model;
                                  if (service == null) {
                                    return SizedBox(height: entry.height);
                                  }
                                  if (model == null) {
                                    return ValueListenableBuilder<String?>(
                                      valueListenable: _pinnedService,
                                      builder: (context, pinnedName, _) {
                                        final isPinned =
                                            pinnedName == service.name;
                                        return _serviceHeading(
                                          service.name,
                                          key: _serviceHeaderKeys.putIfAbsent(
                                            service.id,
                                            GlobalKey.new,
                                          ),
                                          height: entry.height,
                                          showText: !isPinned,
                                          backgroundColor: isPinned
                                              ? Colors.transparent
                                              : null,
                                        );
                                      },
                                    );
                                  }
                                  final selected = _isSelectedModel(
                                    service,
                                    model,
                                  );
                                  return MenuItemSurface(
                                    key: ValueKey(
                                      'ai-model-${service.id}-$model',
                                    ),
                                    theme: theme,
                                    disableWhenSelected: false,
                                    backgroundColor: theme.popupSurfaceColor,
                                    surfaceColor: theme.popupSurfaceColor,
                                    selectedColor: theme.basePrimary,
                                    selectedHoverColor: theme.baseTertiary,
                                    hoverColor: theme.interactionHoverColor(
                                      theme.popupSurfaceColor,
                                    ),
                                    foregroundColor: selected
                                        ? hoverForeground
                                        : theme.textColorSecondary,
                                    hoverForegroundColor:
                                        theme.textColorPrimary,
                                    isSelected: selected,
                                    onPressed: _canSelect
                                        ? () => _select(service, model)
                                        : null,
                                    borderRadius: AppCornerRadius.full,
                                    child: SizedBox(
                                      key: selected ? _selectedModelKey : null,
                                      height: rowHeight,
                                      child: Padding(
                                        padding: _modelRowPadding,
                                        child: Row(
                                          children: [
                                            ModelBrandIcon(
                                              model: model,
                                              accentForegroundColor: selected
                                                  ? hoverForeground
                                                  : null,
                                            ),
                                            const SizedBox(width: 4),
                                            Expanded(
                                              child: Text(
                                                model,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: _modelFontSize,
                                                  height: _modelLineHeight,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            SizedBox(
                                              width: 17,
                                              child:
                                                  _isSelectedModel(
                                                    service,
                                                    model,
                                                  )
                                                  ? Icon(
                                                      Symbols.check_rounded,
                                                      size: 17,
                                                    )
                                                  : null,
                                            ),
                                            if (widget.showReasoning &&
                                                AiReasoningCapabilities.forModel(
                                                  model,
                                                ).levels.isNotEmpty)
                                              const Icon(
                                                Symbols.chevron_right_rounded,
                                                size: 16,
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                    ),
              ),
            ),
            ),
          ),
        ),
        if (_error case final error?)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              aiErrorText(l10n, error),
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
      ],
    );
  }

  Widget _dismissRegion(Widget child, {bool anchor = false}) {
    final inner = _auxiliary
        ? TapRegion(
            groupId: _dismissGroup,
            onTapOutside: anchor && _menu.isOpen ? (_) => _menu.close() : null,
            child: child,
          )
        : child;
    final outerGroup = widget.dropdownTapRegionGroupId;
    if (outerGroup == null || anchor) return inner;
    // 内层点击绘图卡片空白处可收起模型列表；点击模型列表内项仍算作外层卡片内部，不误关外层卡片。
    return TapRegion(groupId: outerGroup, child: inner);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = widget.theme;
    final assistant = widget.assistant;
    final selectedModel = _selectedModel;
    final effort = _selectedEffort;
    final unavailable =
        _auxiliary &&
        !_followsChatModel &&
        selectedModel != null &&
        !_services.any(
          (service) =>
              service.id == _selectedServiceId &&
              service.models.contains(selectedModel),
        );
    final label = unavailable
        ? (widget.showReasoning
              ? l10n.aiAuxiliaryModelUnavailable(selectedModel)
              : l10n.aiSelectModel)
        : ModelSelector.labelFor(
            l10n,
            selectedModel,
            widget.showReasoning ? effort : null,
          );
    final showsReasoning =
        widget.showReasoning &&
        _reasoningModel != null &&
        _reasoningModel == selectedModel;
    final headerHeight =
        math.max(
          16.0,
          (MediaQuery.textScalerOf(context).scale(_reasoningHeaderFontSize) *
                  _reasoningHeaderLineHeight)
              .ceilToDouble(),
        ) +
        2 * _reasoningHeaderVerticalPadding;
    final headerRadius = capsuleRadiusForHeight(headerHeight);
    final available = MediaQuery.sizeOf(context);
    final menuMaxHeight = widget.fieldSurfaceColor == null
        ? (available.height - 80).clamp(0.0, 440.0)
        : _fieldMenuHeight ?? 440.0;
    const edgeGap = 16.0;
    final menuWidth = (available.width - edgeGap * 4).clamp(0.0, 280.0);
    return MenuAnchor(
      controller: _menu,
      clipBehavior: Clip.none,
      // bottomEnd 是弹窗起点，不是右沿对齐；连同安全留白整体向左移。
      alignmentOffset: Offset(
        widget.fieldSurfaceColor == null ? -menuWidth - edgeGap * 2 : -edgeGap,
        widget.fieldSurfaceColor == null
            ? 0
            : PopupMenuSurface.fieldAnchorGap - edgeGap,
      ),
      crossAxisUnconstrained: true,
      style: MenuStyle(
        alignment: widget.fieldSurfaceColor == null
            ? AlignmentDirectional.bottomEnd
            : AlignmentDirectional.bottomStart,
        backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(0),
        shadowColor: const WidgetStatePropertyAll(Colors.transparent),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      onOpen: () => setState(() {
        if (widget.fieldSurfaceColor != null) {
          final box = _buttonKey.currentContext?.findRenderObject();
          final overlay = Overlay.of(context).context.findRenderObject();
          if (box is RenderBox && overlay is RenderBox) {
            final top = box.localToGlobal(Offset.zero, ancestor: overlay).dy;
            final bottom = box
                .localToGlobal(Offset(0, box.size.height), ancestor: overlay)
                .dy;
            final below = overlay.size.height - bottom;
            final space = _auxiliary ? math.max(top, below) : below;
            _fieldMenuHeight = (space - edgeGap * 2).clamp(0.0, 440.0);
          }
        }
        _openRevision++;
        _revealSelected = true;
        _pinnedService.value = null;
        _search.clear();
        _searchFocus.unfocus();
        _error = null;
        final model = _selectedModel;
        _reasoningModel =
            widget.showReasoning &&
                !unavailable &&
                model != null &&
                AiReasoningCapabilities.forModel(model).levels.isNotEmpty
            ? model
            : null;
        _effortIndex = _effortOptions.indexWhere(
          (effort) => effort == _selectedEffort,
        );
      }),
      onClose: () {
        if (mounted) setState(() {});
      },
      menuChildren: [
        // 留白参与菜单碰撞布局，贴近窗口边缘时也为卡片和阴影保留空间。
        Padding(
          padding: const EdgeInsets.all(edgeGap),
          child: PopupMenuTransition(
            key: ValueKey(_openRevision),
            alignment: widget.fieldSurfaceColor == null
                ? Alignment.bottomRight
                : Alignment.topLeft,
            fadeKey: const ValueKey('ai-model-menu-fade'),
            child: SizedBox(
              key: const ValueKey('ai-model-menu-surface'),
              width: menuWidth,
              child: _dismissRegion(
                PopupMenuSurface(
                  theme: theme,
                  borderRadius: AppCornerRadius.settingsPanel,
                  padding: showsReasoning
                      ? const EdgeInsets.all(_reasoningPanelInset)
                      : const EdgeInsets.fromLTRB(0, _modelListInset, 0, 8),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: menuMaxHeight),
                    child: ListenableBuilder(
                      listenable: assistant,
                      builder: (context, _) => AnimatedSize(
                        key: const ValueKey('ai-model-menu-size-transition'),
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : PopupMenuTransition.duration,
                        curve: InteractionDecoration.animationCurve,
                        alignment: widget.fieldSurfaceColor == null
                            ? Alignment.bottomRight
                            : Alignment.topLeft,
                        child: showsReasoning
                            ? SingleChildScrollView(
                                primary: false,
                                child: PopupMenuPageTransition(
                                  child: _reasoningContent(
                                    headerHeight,
                                    headerRadius,
                                  ),
                                ),
                              )
                            : PopupMenuPageTransition(
                                child: KeyedSubtree(
                                  key: const ValueKey('ai-model-list-panel'),
                                  child: _menuContent(menuWidth, menuMaxHeight),
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
      builder: (context, controller, _) {
        final triggerSurface = widget.fieldSurfaceColor == null
            ? theme.assistantQueueSurfaceColor
            : widget.transparentTrigger
            ? widget.fieldSurfaceColor!
            : theme.selectControlColorForSurface(widget.fieldSurfaceColor!);
        final trigger = MenuItemSurface(
          key: widget.triggerKey ?? const ValueKey('ai-model-selector'),
          borderRadius: AppCornerRadius.full,
          theme: theme,
          surfaceColor: triggerSurface,
          backgroundColor: widget.transparentTrigger
              ? triggerSurface.withValues(alpha: 0)
              : triggerSurface,
          hoverColor: widget.transparentTrigger
              ? theme.interactionHoverColor(triggerSurface)
              : null,
          onPressed: assistant.credentialLoaded
              ? () => controller.isOpen ? controller.close() : controller.open()
              : null,
          child: Padding(
            key: _buttonKey,
            padding: EdgeInsets.symmetric(
              horizontal: widget.fieldSurfaceColor == null ? 8 : 6,
              vertical: 5,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 20),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconTheme.merge(
                    data: IconThemeData(color: theme.textColorSecondary),
                    child: ModelBrandIcon(model: selectedModel),
                  ),
                  if (!widget.compact) ...[
                    const SizedBox(width: 4),
                    Flexible(
                      fit: FlexFit.loose,
                      child: Text(
                        label,
                        maxLines: widget.wrapLabel ? null : 1,
                        overflow: widget.wrapLabel
                            ? TextOverflow.clip
                            : TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.textColorSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 3),
                    AnimatedRotation(
                      key: const ValueKey('ai-model-selector-arrow'),
                      turns: widget.fieldSurfaceColor == null
                          ? (controller.isOpen ? 0.5 : 0)
                          : (controller.isOpen ? 0 : -.25),
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : PopupMenuTransition.duration,
                      curve: widget.fieldSurfaceColor == null
                          ? Curves.easeInOut
                          : Curves.linear,
                      child: Icon(
                        widget.fieldSurfaceColor == null
                            ? Symbols.keyboard_arrow_down_rounded
                            : Symbols.expand_more_rounded,
                        size: widget.fieldSurfaceColor == null ? 15 : 14,
                        color: widget.fieldSurfaceColor == null
                            ? theme.textColorTertiary
                            : theme.textColorSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
        return _dismissRegion(
          widget.compact
              ? AppTooltip(
                  message: selectedModel == null
                      ? label
                      : '${l10n.aiSelectModel} · $label',
                  child: trigger,
                )
              : trigger,
          anchor: true,
        );
      },
    );
  }
}
