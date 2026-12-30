/*
 * @Description: 在独立弹窗中编辑模型服务，支持读取模型列表并在确认后提交。
 */

import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/widgets/action_button.dart';
import '../../../../core/widgets/app_scroll_behavior.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/confirmation_dialog.dart';
import '../../../../core/widgets/dialog_style.dart';
import '../../../../core/widgets/settings/fields.dart';
import '../../../../core/widgets/settings/select.dart';
import '../../../../core/widgets/title_bar_icon_button.dart';
import '../../data/model_service_repository.dart';
import '../../domain/models.dart';
import '../../state/provider.dart';
import 'error_text.dart';
import 'model_discovery_dialog.dart';

class ServiceEditorDialog extends StatefulWidget {
  const ServiceEditorDialog({
    super.key,
    required this.theme,
    required this.assistant,
    this.service,
  });
  final AppTheme theme;
  final AiAssistantProvider assistant;
  final AiModelService? service;

  @override
  State<ServiceEditorDialog> createState() => _ServiceEditorDialogState();
}

class _ServiceEditorDialogState extends State<ServiceEditorDialog> {
  late final TextEditingController _name;
  late final TextEditingController _address;
  late final TextEditingController _models;
  late final TextEditingController _maxConcurrency;
  late final TextEditingController _rpmLimit;
  final _key = TextEditingController();
  final _formScrollController = ScrollController();
  final Map<String, AiImageInput> _imageInputs = {};
  final Map<String, List<String>> _serviceTiers = {};
  late String _capabilityAddress;
  late AiApiProtocol _protocol;
  late AiServicePreset _preset;
  bool _working = false;
  bool _showApiKey = false;
  Object? _error;
  final Set<String> _touched = {};

  bool get _validAddress {
    try {
      ModelServiceRepository.validateAddress(_baseUrl);
      return true;
    } on AiConfigurationException {
      return false;
    }
  }

  bool get _hasModel => _models.text
      .split(RegExp(r'[,，\n\r]+'))
      .any((model) => model.trim().isNotEmpty);

  bool _validOptionalLimit(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return true;
    final parsed = int.tryParse(trimmed);
    return parsed != null &&
        parsed >= 1 &&
        parsed <= AiModelService.maxLimitValue;
  }

  bool _invalid(String key) => switch (key) {
    'name' => _name.text.trim().isEmpty,
    'address' => !_validAddress,
    'key' => _key.text.trim().isEmpty && !_canReuseKey,
    'models' => !_hasModel,
    'maxConcurrency' => !_validOptionalLimit(_maxConcurrency.text),
    'rpmLimit' => !_validOptionalLimit(_rpmLimit.text),
    _ => false,
  };

  Widget _validated(String key, Widget child) {
    final showError = _touched.contains(key) && _invalid(key);
    final l = context.l10n;
    final message = switch (key) {
      'name' => l.aiServiceNameRequired,
      'address' =>
        _address.text.trim().isEmpty
            ? l.aiServiceAddressRequired
            : l.aiServiceAddressInvalidHint,
      'key' => l.aiServiceKeyRequiredHint,
      'maxConcurrency' || 'rpmLimit' => l.aiServiceLimitInvalidHint,
      _ => l.aiServiceModelsRequiredHint,
    };
    return Focus(
      onFocusChange: (focused) {
        if (!focused && mounted) setState(() => _touched.add(key));
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          child,
          if (showError) ...[
            const SizedBox(height: 4),
            Text(
              message,
              key: ValueKey('ai-service-$key-error'),
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    final service = widget.service;
    _preset = service?.preset ?? AiServicePreset.custom;
    _protocol = service?.protocol ?? AiApiProtocol.openAiChatCompletions;
    _name = TextEditingController(text: service?.name ?? '');
    _address = TextEditingController(text: service?.baseUrl ?? '');
    _models = TextEditingController(text: service?.models.join('\n') ?? '');
    _maxConcurrency = TextEditingController(
      text: service?.maxConcurrency?.toString() ?? '',
    );
    _rpmLimit = TextEditingController(
      text: service?.rpmLimit?.toString() ?? '',
    );
    _imageInputs.addAll(service?.imageInputs ?? {});
    _serviceTiers.addAll(service?.serviceTiers ?? {});
    _capabilityAddress = _baseUrl;
    _address.addListener(_addressChanged);
    _name.addListener(_formChanged);
    _key.addListener(_formChanged);
    _models.addListener(_formChanged);
    _maxConcurrency.addListener(_formChanged);
    _rpmLimit.addListener(_formChanged);
  }

  void _formChanged() {
    if (mounted) setState(() {});
  }

  void _addressChanged() {
    if (_baseUrl == _capabilityAddress) return;
    setState(() {
      _imageInputs.clear();
      _serviceTiers.clear();
      _capabilityAddress = _baseUrl;
    });
  }

  String get _baseUrl => _preset.baseUrl ?? _address.text;
  AiApiProtocol get _apiProtocol => _preset.protocol ?? _protocol;

  bool get _canSave {
    if (_working || _name.text.trim().isEmpty) return false;
    return _validAddress &&
        _hasModel &&
        _validOptionalLimit(_maxConcurrency.text) &&
        _validOptionalLimit(_rpmLimit.text) &&
        (_key.text.trim().isNotEmpty || _canReuseKey);
  }

  bool get _mustEnterKey => switch (widget.service) {
    final service? => widget.assistant.hasServiceKey(service.id),
    null => false,
  };

  bool get _canReuseKey {
    final address = Uri.tryParse(_baseUrl);
    return widget.assistant.hasServiceKey(widget.service?.id) &&
        address != null &&
        ['https', 'http'].contains(address.scheme) &&
        address.host.isNotEmpty &&
        widget.service?.preset == _preset &&
        address.origin == Uri.parse(widget.service!.baseUrl).origin;
  }

  void _changePreset(AiServicePreset? preset) {
    if (preset == null || preset == _preset) return;
    setState(() {
      _preset = preset;
      _key.clear();
      _models.clear();
      _imageInputs.clear();
      _serviceTiers.clear();
      _capabilityAddress = _baseUrl;
      _error = null;
      _touched.remove('address');
      _touched.remove('key');
      _touched.remove('models');
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _models.dispose();
    _maxConcurrency.dispose();
    _rpmLimit.dispose();
    _key.dispose();
    _formScrollController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final id = await widget.assistant.saveService(
        id: widget.service?.id,
        name: _name.text,
        protocol: _apiProtocol,
        baseUrl: _baseUrl,
        preset: _preset,
        models: _models.text.split(RegExp(r'[,，\n\r]+')),
        apiKey: _key.text,
        imageInputs: _imageInputs,
        serviceTiers: _serviceTiers,
        maxConcurrency: AiModelService.parseOptionalLimit(_maxConcurrency.text),
        rpmLimit: AiModelService.parseOptionalLimit(_rpmLimit.text),
      );
      if (mounted) {
        setState(() => _working = false);
        Navigator.pop(context, id);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _working = false;
        });
      }
    }
  }

  Future<void> _discover() async {
    final existing = _models.text
        .split(RegExp(r'[,，\n\r]+'))
        .map((model) => model.trim())
        .where((model) => model.isNotEmpty)
        .toSet();
    final catalog = await showDialog<AiModelCatalog>(
      context: context,
      barrierDismissible: true,
      builder: (context) => ModelDiscoveryDialog(
        theme: widget.theme,
        existingModels: existing,
        load: (abort, onRetry, onRetryEnd) =>
            widget.assistant.discoverModelCatalog(
              baseUrl: _baseUrl,
              apiKey: _key.text,
              serviceId: _canReuseKey ? widget.service?.id : null,
              protocol: _apiProtocol,
              abortTrigger: abort,
              onRetry: onRetry,
              onRetryEnd: onRetryEnd,
            ),
      ),
    );
    if (!mounted || catalog == null) return;
    setState(() {
      for (final model in catalog.models) {
        _serviceTiers.remove(model);
        _imageInputs.remove(model);
      }
      _serviceTiers.addAll(catalog.serviceTiers);
      _imageInputs.addAll(catalog.imageInputs);
      _models.text = {...existing, ...catalog.models}.join('\n');
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = widget.theme;
    return PopScope(
      canPop: !_working,
      child: AppDialog(
        theme: theme,
        title: widget.service == null
            ? l10n.aiAddModelService
            : l10n.aiEditService,
        constraints: const BoxConstraints(maxWidth: 540),
        // 横向留白放入滚动内容，滑块才能靠近弹窗边缘。
        contentPadding: const EdgeInsets.fromLTRB(0, 20, 0, 24),
        content: SizedBox(
          width: 498,
          child: ScrollbarTheme(
            data: ScrollbarTheme.of(
              context,
            ).copyWith(crossAxisMargin: AppScrollBehavior.scrollbarEdgeInset),
            child: SingleChildScrollView(
              controller: _formScrollController,
              key: const ValueKey('ai-service-form-scroll'),
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _fieldSection(
                    l10n.aiServiceRequiredLabel(l10n.aiServiceName),
                    l10n.aiServiceNameDescription,
                    Semantics(
                      label: l10n.aiServiceName,
                      child: _validated(
                        'name',
                        _field(_name, 'ai-service-name', errorKey: 'name'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _fieldSection(
                    l10n.aiProviderLabel,
                    l10n.aiProviderDescription,
                    SettingSelect<AiServicePreset>(
                      key: const ValueKey('ai-service-preset'),
                      theme: theme,
                      surfaceColor: AppDialogStyle.backgroundColor(theme),
                      value: _preset,
                      items: [
                        DropdownMenuItem(
                          value: AiServicePreset.custom,
                          child: Text(l10n.aiProviderCustom),
                        ),
                        DropdownMenuItem(
                          value: AiServicePreset.deepSeek,
                          child: Text(l10n.aiProviderDeepseek),
                        ),
                        DropdownMenuItem(
                          value: AiServicePreset.openAi,
                          child: Text(l10n.aiProviderOpenAi),
                        ),
                        DropdownMenuItem(
                          value: AiServicePreset.googleGemini,
                          child: Text(l10n.aiProviderGemini),
                        ),
                      ],
                      onChanged: _working ? null : _changePreset,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_preset == AiServicePreset.custom) ...[
                    Text(
                      l10n.aiProtocolLabel,
                      style: AppDialogStyle.fieldTitleStyle(theme),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.aiProtocolDescription,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.4,
                        color: theme.textColorTertiary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SettingSelect<AiApiProtocol>(
                      key: const ValueKey('ai-service-protocol'),
                      theme: theme,
                      surfaceColor: AppDialogStyle.backgroundColor(theme),
                      value: _protocol,
                      items: [
                        DropdownMenuItem(
                          value: AiApiProtocol.openAiChatCompletions,
                          child: Text(l10n.aiProtocolChatCompletions),
                        ),
                        DropdownMenuItem(
                          value: AiApiProtocol.openAiResponses,
                          child: Text(l10n.aiProtocolResponses),
                        ),
                        DropdownMenuItem(
                          value: AiApiProtocol.googleGemini,
                          child: Text(l10n.aiProtocolGemini),
                        ),
                      ],
                      onChanged: _working
                          ? null
                          : (protocol) => setState(() {
                              if (protocol != null && protocol != _protocol) {
                                _protocol = protocol;
                                _imageInputs.clear();
                                _serviceTiers.clear();
                              }
                            }),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      l10n.aiServiceRequiredLabel(l10n.aiBaseUrlLabel),
                      style: AppDialogStyle.fieldTitleStyle(theme),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      l10n.aiBaseUrlDescription,
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.textColorTertiary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Semantics(
                      label: l10n.aiBaseUrlLabel,
                      child: _validated(
                        'address',
                        _field(
                          _address,
                          'ai-service-address',
                          errorKey: 'address',
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  Text(
                    l10n.aiServiceRequiredLabel(l10n.aiApiKeyLabel),
                    style: AppDialogStyle.fieldTitleStyle(theme),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _canReuseKey
                        ? l10n.aiApiKeyStored
                        : _mustEnterKey
                        ? l10n.aiKeyRequired
                        : l10n.aiApiKeyDescription,
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.textColorTertiary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Semantics(
                    label: l10n.aiApiKeyLabel,
                    child: _validated(
                      'key',
                      _field(
                        _key,
                        'ai-service-key',
                        secret: true,
                        errorKey: 'key',
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  LayoutBuilder(
                    builder: (context, constraints) => Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.aiServiceRequiredLabel(l10n.aiModelLabel),
                                style: AppDialogStyle.fieldTitleStyle(theme),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                l10n.aiModelsHint,
                                style: AppDialogStyle.descriptionStyle(theme),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: (constraints.maxWidth - 12) / 2,
                          ),
                          child: AppActionButton(
                            key: const ValueKey('ai-discover-models'),
                            theme: theme,
                            label: l10n.aiFetchModels,
                            onPressed: _working ? null : _discover,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Semantics(
                    label: l10n.aiModelLabel,
                    child: _validated(
                      'models',
                      SettingControlledTextField(
                        hasError:
                            _touched.contains('models') && _invalid('models'),
                        key: const ValueKey('ai-service-models'),
                        theme: theme,
                        controller: _models,
                        enabled: !_working,
                        minLines: 3,
                        maxLines: 5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.aiServiceRateLimitsLabel,
                    style: AppDialogStyle.fieldTitleStyle(theme),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.aiServiceRateLimitsDescription,
                    style: AppDialogStyle.descriptionStyle(theme),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              l10n.aiServiceMaxConcurrencyLabel,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: theme.textColorSecondary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Semantics(
                              label: l10n.aiServiceMaxConcurrencyLabel,
                              child: _validated(
                                'maxConcurrency',
                                _field(
                                  _maxConcurrency,
                                  'ai-service-max-concurrency',
                                  errorKey: 'maxConcurrency',
                                  hintText: l10n.aiServiceLimitUnlimited,
                                  numeric: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              l10n.aiServiceRpmLimitLabel,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: theme.textColorSecondary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Semantics(
                              label: l10n.aiServiceRpmLimitLabel,
                              child: _validated(
                                'rpmLimit',
                                _field(
                                  _rpmLimit,
                                  'ai-service-rpm-limit',
                                  errorKey: 'rpmLimit',
                                  hintText: l10n.aiServiceLimitUnlimited,
                                  numeric: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (_error case final error?)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        aiErrorText(l10n, error),
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          AppActionButton.dialog(
            theme: theme,
            label: l10n.settingsCancel,
            onPressed: _working ? null : () => Navigator.pop(context),
          ),
          AppActionButton.dialog(
            key: const ValueKey('ai-confirm-service'),
            theme: theme,
            label: widget.service == null
                ? l10n.aiAddModelService
                : l10n.aiSaveService,
            primary: true,
            onPressed: _canSave ? _save : null,
          ),
        ],
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String key, {
    bool secret = false,
    bool numeric = false,
    String? hintText,
    required String errorKey,
  }) => SettingControlledTextField(
    hasError: _touched.contains(errorKey) && _invalid(errorKey),
    key: ValueKey(key),
    theme: widget.theme,
    controller: controller,
    enabled: !_working,
    hintText: hintText,
    keyboardType: numeric ? TextInputType.number : null,
    inputFormatters: numeric ? [FilteringTextInputFormatter.digitsOnly] : null,
    obscureText: secret && !_showApiKey,
    suffixIcon: secret
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Semantics(
              button: true,
              toggled: _showApiKey,
              child: AppTooltip(
                message: _showApiKey
                    ? context.l10n.aiHideApiKey
                    : context.l10n.aiShowApiKey,
                child: TitleBarIconButton(
                  key: const ValueKey('ai-service-key-visibility'),
                  theme: widget.theme,
                  isFocused: true,
                  icon: _showApiKey
                      ? Symbols.visibility_rounded
                      : Symbols.visibility_off_rounded,
                  iconColor: widget.theme.iconColor,
                  backgroundColor: Colors.transparent,
                  surfaceColor: AppDialogStyle.backgroundColor(widget.theme),
                  onPressed: _working
                      ? null
                      : () => setState(() => _showApiKey = !_showApiKey),
                ),
              ),
            ),
          )
        : null,
  );

  Widget _fieldSection(String title, String description, Widget input) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: AppDialogStyle.fieldTitleStyle(widget.theme)),
          const SizedBox(height: 4),
          Text(
            description,
            style: AppDialogStyle.descriptionStyle(widget.theme),
          ),
          const SizedBox(height: 8),
          input,
        ],
      );
}
