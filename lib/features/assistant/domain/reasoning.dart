/*
 * @Description: 定义模型可用的思考强度与不同 API 的参数映射。
 */
enum AiReasoningEffort { none, minimal, low, medium, high, xhigh, max, ultra }

/// 以模型名称中连续出现的已知标识识别能力，不依赖服务端扩展字段。
class AiReasoningCapabilities {
  const AiReasoningCapabilities(
    this.levels, {
    this.deepSeek = false,
    this.geminiBudget = false,
    this.geminiLevel = false,
  });

  final List<AiReasoningEffort> levels;
  final bool deepSeek;
  final bool geminiBudget;
  final bool geminiLevel;

  AiReasoningEffort? get initialEffort =>
      levels.length > 1 ? levels[1] : levels.firstOrNull;

  AiReasoningEffort? supportedEffort(AiReasoningEffort? effort) =>
      levels.contains(effort) ? effort : null;

  static const _standard = [
    AiReasoningEffort.low,
    AiReasoningEffort.medium,
    AiReasoningEffort.high,
  ];
  static const _maxLevels = [
    ..._standard,
    AiReasoningEffort.xhigh,
    AiReasoningEffort.max,
  ];
  static const _extended = AiReasoningCapabilities([
    ..._maxLevels,
    AiReasoningEffort.ultra,
  ]);
  static const _upToMax = AiReasoningCapabilities(_maxLevels);
  static const _offToMax = AiReasoningCapabilities([
    AiReasoningEffort.none,
    ..._maxLevels,
  ]);
  static const _offToUltra = AiReasoningCapabilities([
    AiReasoningEffort.none,
    ..._maxLevels,
    AiReasoningEffort.ultra,
  ]);
  static const _gpt5Pro = AiReasoningCapabilities([
    AiReasoningEffort.medium,
    AiReasoningEffort.high,
    AiReasoningEffort.xhigh,
  ]);
  static const _gpt5 = AiReasoningCapabilities([
    AiReasoningEffort.minimal,
    ..._standard,
  ]);
  static const _deepSeek = AiReasoningCapabilities([
    AiReasoningEffort.none,
    AiReasoningEffort.low,
    AiReasoningEffort.high,
    AiReasoningEffort.max,
  ], deepSeek: true);
  static const _gemini25Pro = AiReasoningCapabilities(
    _standard,
    geminiBudget: true,
  );
  static const _gemini25Flash = AiReasoningCapabilities([
    AiReasoningEffort.none,
    ..._standard,
  ], geminiBudget: true);
  static const _gemini3Pro = AiReasoningCapabilities([
    AiReasoningEffort.low,
    AiReasoningEffort.high,
  ], geminiLevel: true);
  static const _gemini3Standard = AiReasoningCapabilities(
    _standard,
    geminiLevel: true,
  );
  static const _gemini3Minimal = AiReasoningCapabilities([
    AiReasoningEffort.minimal,
    ..._standard,
  ], geminiLevel: true);
  static const _gemini4XHigh = AiReasoningCapabilities([
    ..._standard,
    AiReasoningEffort.xhigh,
  ], geminiLevel: true);
  static const _models = <String, AiReasoningCapabilities>{
    'deepseek-flash': _deepSeek,
    'deepseek-v4-flash': _deepSeek,
    'deepseek-v4-pro': _deepSeek,
    'gpt-6.3-astra': _upToMax,
    'gpt-6.2-astra': _upToMax,
    'gpt-6.2-sol': _upToMax,
    'gpt-6-sol': _offToUltra,
    'gpt-6.1-sol': _extended,
    'gpt-6.1-terra': _offToMax,
    'gpt-5.6': _offToMax,
    // 当前 gpt-6-astra 接口拒绝 ultra，带前后缀时也保持最高 max。
    'gpt-6-astra': _upToMax,
    'gpt-6-luna': _offToMax,
    'gpt-5.6-luna': _offToMax,
    'gpt-5.5-pro': _gpt5Pro,
    'gpt-5.4-pro': _gpt5Pro,
    'gpt-5.2-pro': _gpt5Pro,
    'gpt-5.5': AiReasoningCapabilities([..._standard, AiReasoningEffort.xhigh]),
    'o1': AiReasoningCapabilities(_standard),
    'o3': AiReasoningCapabilities(_standard),
    'o3-mini': AiReasoningCapabilities(_standard),
    'o4-mini': AiReasoningCapabilities(_standard),
    'gpt-5': _gpt5,
    'gpt-5-mini': _gpt5,
    'gpt-5-nano': _gpt5,
    'gpt-5.1': AiReasoningCapabilities([AiReasoningEffort.none, ..._standard]),
    'gpt-5.2': AiReasoningCapabilities([
      AiReasoningEffort.none,
      ..._standard,
      AiReasoningEffort.xhigh,
    ]),
    'gpt-5.4': AiReasoningCapabilities([
      AiReasoningEffort.none,
      ..._standard,
      AiReasoningEffort.xhigh,
    ]),
    'gemini-4-hydrogen': _gemini4XHigh,
    'gemini-4-neon': _gemini4XHigh,
    'gemini-4-carbon': _gemini3Standard,
    'gemini-4-argon': _gemini3Standard,
    'gemini-3.8-flash': _gemini3Standard,
    'gemini-3.6-flash': _gemini3Minimal,
    'gemini-3.5-flash': _gemini3Minimal,
    'gemini-3.1-flash-lite-image': AiReasoningCapabilities([
      AiReasoningEffort.minimal,
      AiReasoningEffort.high,
    ], geminiLevel: true),
    'gemini-nano-banana-3': AiReasoningCapabilities([
      AiReasoningEffort.minimal,
      AiReasoningEffort.medium,
      AiReasoningEffort.high,
    ], geminiLevel: true),
    'gemini-robotics-er-2-preview': _gemini3Minimal,
    'gemini-3.1-flash-lite': _gemini3Minimal,
    'gemini-3.1-pro': _gemini3Standard,
    'gemini-3-flash': _gemini3Minimal,
    'gemini-3-pro': _gemini3Pro,
    'gemini-2.5-pro': _gemini25Pro,
    'gemini-2.5-flash': _gemini25Flash,
    'gemini-2.5': _gemini25Pro,
  };
  static final _gemini3Pattern = RegExp(
    r'(?:^|[^a-z0-9])gemini-3(?:\.\d+)?(?:[-.]|$)',
  );
  static final _gemini4Pattern = RegExp(
    r'(?:^|[^a-z0-9])gemini-[4-9]\d*(?:\.\d+)?(?:[-.]|$)',
  );
  static final _modelIdentifiers = _models.keys.toList()
    ..sort((a, b) {
      final byLength = b.length.compareTo(a.length);
      return byLength != 0 ? byLength : a.compareTo(b);
    });
  static final _gatewayGpt62 = RegExp(
    r'^(?:auto|group|magicai)/gpt-6\.2-(?:astra|sol)(?:[-_]|$)',
  );
  static final _gatewayGpt6 = RegExp(
    r'^(?:auto|group|magicai)/gpt-6(?:-\d{4}-\d{2}-\d{2})?$',
  );
  static final _gatewayTerra = RegExp(
    r'^(?:auto|group|magicai)/gpt-6\.1-terra(?:[-_]|$)',
  );
  static final _gpt56Variants = RegExp(r'gpt-5\.6-(?:sol|terra)(?:[-_]|$)');
  static final _gpt5Version = RegExp(r'gpt-5(?:\d|\.\d)');

  /// 已知网关档位优先，其余按不区分大小写的最长连续标识匹配。
  static AiReasoningCapabilities forModel(String model) {
    final id = model.toLowerCase();
    if (_gatewayGpt62.hasMatch(id)) return _extended;
    if (_gatewayGpt6.hasMatch(id)) return _offToMax;
    if (_gatewayTerra.hasMatch(id) || _gpt56Variants.hasMatch(id)) {
      return _offToUltra;
    }
    for (final identifier in _modelIdentifiers) {
      if (identifier == 'gpt-5' && _gpt5Version.hasMatch(id)) continue;
      if (id.contains(identifier)) return _models[identifier]!;
    }
    if (_gemini4Pattern.hasMatch(id) || _gemini3Pattern.hasMatch(id)) {
      return _gemini3Standard;
    }
    return const AiReasoningCapabilities([]);
  }

  Map<String, Object?> requestParameters(
    AiReasoningEffort? effort, {
    required bool responses,
    bool gemini = false,
  }) {
    if (effort == null || !levels.contains(effort)) return const {};
    if (gemini) {
      if (geminiLevel) {
        return {
          'thinkingConfig': {
            'includeThoughts': true,
            'thinkingLevel': effort.name.toUpperCase(),
          },
        };
      }
      if (!geminiBudget) return const {};
      return {
        'thinkingConfig': {
          'includeThoughts': effort != AiReasoningEffort.none,
          'thinkingBudget': switch (effort) {
            AiReasoningEffort.none => 0,
            AiReasoningEffort.minimal => 512,
            AiReasoningEffort.low => 1024,
            AiReasoningEffort.medium => 8192,
            AiReasoningEffort.high => 24576,
            AiReasoningEffort.xhigh ||
            AiReasoningEffort.max ||
            AiReasoningEffort.ultra => 32768,
          },
        },
      };
    }
    if (responses) {
      return {
        'reasoning': {'effort': effort.name},
      };
    }
    if (deepSeek) {
      return {
        'thinking': {
          'type': effort == AiReasoningEffort.none ? 'disabled' : 'enabled',
        },
        if (effort != AiReasoningEffort.none) 'reasoning_effort': effort.name,
      };
    }
    return {'reasoning_effort': effort.name};
  }
}

/// 服务处理档位独立于思考强度；目录声明优先，缺失时采用已知模型能力。
enum AiProcessingSpeed { standard, fast, ultrafast }

// Published model tiers are fallbacks for catalogs that only advertise IDs.
final _openAiModernFast = _modelTierPattern([
  'gpt-6.3-astra',
  'gpt-6.2-astra',
  'gpt-6.2-sol',
]);
final _openAiLegacyFast = _modelTierPattern([
  'gpt-6.1-sol',
  'gpt-6-astra',
  'gpt-6.1-terra',
  'gpt-6-luna',
  'gpt-6-sol',
  'gpt-5.6-sol',
  'gpt-5.6-terra',
  'gpt-5.6-luna',
]);
// These base IDs have sibling variants with different support; only accept
// the exact variant or a dated snapshot, not names such as gpt-5.4-nano.
final _openAiLegacyFastSnapshots = _modelTierPattern([
  'gpt-5.5',
  'gpt-5.4',
  'gpt-5.4-mini',
  'gpt-5.2',
  'gpt-5.1',
  'gpt-4.1',
  'gpt-4.1-mini',
  'gpt-4o',
  'gpt-4o-mini',
], endPattern: r'(?:-\d{4}-\d{2}-\d{2})?$');
final _openAiUltrafast = _modelTierPattern([
  'gpt-6.2-astra',
  'gpt-6.2-sol',
  'gpt-6.1-sol',
  'gpt-6-astra',
]);
final _noUltrafast = _modelTierPattern(['gpt-6.3-astra']);
final _geminiPriority = _modelTierPattern([
  'gemini-4-carbon',
  'gemini-4-argon',
  'gemini-4-neon',
  'gemini-4-hydrogen',
  'gemini-3.8-flash',
  'gemini-3.6-flash',
  'gemini-3.5-flash-lite',
  'gemini-3.1-flash-lite',
  'gemini-3.1-pro-preview',
  'gemini-3-flash-preview',
  'gemini-2.5-flash-lite',
]);

RegExp _modelTierPattern(
  List<String> ids, {
  String endPattern = r'(?![a-z0-9])',
}) => RegExp(
  '(?:^|[^a-z0-9])(?:${ids.map(RegExp.escape).join('|')})$endPattern',
  caseSensitive: false,
);

String? _fastTierForModel(
  String model,
  List<String>? serviceTiers,
  bool gemini,
) {
  if (gemini) {
    final available =
        serviceTiers?.contains('priority') ??
        (_geminiPriority.hasMatch(model) &&
            !model.toLowerCase().contains('-image'));
    return available ? 'priority' : null;
  }
  if (serviceTiers != null) {
    if (serviceTiers.contains('fast')) return 'fast';
    return serviceTiers.contains('priority') ? 'priority' : null;
  }
  if (_openAiModernFast.hasMatch(model)) return 'fast';
  return _openAiLegacyFast.hasMatch(model) ||
          _openAiLegacyFastSnapshots.hasMatch(model)
      ? 'priority'
      : null;
}

List<AiProcessingSpeed> processingSpeedsForModel(
  String model, {
  bool responses = true,
  bool gemini = false,
  List<String>? serviceTiers,
}) {
  final fast = _fastTierForModel(model, serviceTiers, gemini) != null;
  final ultra =
      !gemini &&
      responses &&
      !_noUltrafast.hasMatch(model) &&
      (serviceTiers?.contains('ultrafast') ?? _openAiUltrafast.hasMatch(model));
  if (!fast && !ultra) return const [];
  return [
    AiProcessingSpeed.standard,
    if (fast) AiProcessingSpeed.fast,
    if (ultra) AiProcessingSpeed.ultrafast,
  ];
}

Map<String, Object?> processingSpeedParameters(
  String model,
  AiProcessingSpeed speed, {
  bool responses = true,
  bool gemini = false,
  List<String>? serviceTiers,
}) {
  if (!processingSpeedsForModel(
    model,
    responses: responses,
    gemini: gemini,
    serviceTiers: serviceTiers,
  ).contains(speed)) {
    return const {};
  }
  return {
    (gemini ? 'serviceTier' : 'service_tier'): switch (speed) {
      AiProcessingSpeed.standard => gemini ? 'standard' : 'default',
      AiProcessingSpeed.fast => _fastTierForModel(model, serviceTiers, gemini)!,
      AiProcessingSpeed.ultrafast => 'ultrafast',
    },
  };
}
