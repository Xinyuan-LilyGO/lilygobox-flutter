/*
 * @Description: 集中维护三套材质基础主题（素白/暖笺/石墨）、6 组精选强调色及 MD3 语义角色映射。
 */
import 'package:material_ui/material_ui.dart';

import 'definition.dart';

/// 软件艺术美学 × Google MD3 语义架构：
/// - 主内容区（canvas）对比度最高、最清透，侧栏/顶栏（sidebar）退后半级；
/// - 卡片/气泡（card）与控件（control）以柔和中性/暖纸明度差自然浮起；
/// - 强调色可自由配置（默认鸢尾紫），表面绝不混入发脏的淡紫洗色。
class MaterialPalette {
  static const successGreen = Color(0xFF3FB950);
  static const terminalIndicatorGreen = successGreen;
  static const lightSurface = Color(0xFFFFFFFF);
  static const darkSurface = Color(0xFF151517);
  static const paperSurface = Color(0xFFFAF7EE);

  /// 设置页展示的 6 组精选预设强调色（不含 `custom`）。
  static const List<ThemeAccent> presetAccents = [
    ThemeAccent.purple,
    ThemeAccent.blue,
    ThemeAccent.teal,
    ThemeAccent.terracotta,
    ThemeAccent.rose,
    ThemeAccent.graphite,
  ];

  /// 供缩略圆点使用的代表色（按当前基础主题解析）。
  static Color resolveAccent(
    ThemeAccent preset,
    ThemeType type, {
    Color? customColor,
  }) {
    final isDark = type == ThemeType.dark;
    final isPaper = type == ThemeType.paper;
    return switch (preset) {
      ThemeAccent.purple => isDark
          ? const Color(0xFF8B78E0)
          : (isPaper ? const Color(0xFF634EB8) : const Color(0xFF6D58C4)),
      ThemeAccent.blue => isDark
          ? const Color(0xFF609BF7)
          : (isPaper ? const Color(0xFF1D63C2) : const Color(0xFF1A73E8)),
      ThemeAccent.teal => isDark
          ? const Color(0xFF34BFA9)
          : (isPaper ? const Color(0xFF0E6A63) : const Color(0xFF0F766E)),
      ThemeAccent.terracotta => isDark
          ? const Color(0xFFE58567)
          : (isPaper ? const Color(0xFFA84426) : const Color(0xFFB84F30)),
      ThemeAccent.rose => isDark
          ? const Color(0xFFE474A2)
          : (isPaper ? const Color(0xFF9E2354) : const Color(0xFFB22960)),
      ThemeAccent.graphite => isDark
          ? const Color(0xFFE4E4E7)
          : (isPaper ? const Color(0xFF38322B) : const Color(0xFF27272A)),
      ThemeAccent.custom => customColor ??
          resolveAccent(ThemeAccent.purple, type),
    };
  }

  /// 计算给定背景上的最高对比度前景文字色（白字或深墨黑）。
  static Color readableForeground(Color background) {
    final whiteRatio = _contrast(Colors.white, background);
    const darkInk = Color(0xFF18181B);
    final darkRatio = _contrast(darkInk, background);
    return darkRatio >= whiteRatio ? darkInk : Colors.white;
  }

  static double _contrast(Color a, Color b) {
    final la = a.computeLuminance() + 0.05;
    final lb = b.computeLuminance() + 0.05;
    return la > lb ? la / lb : lb / la;
  }

  /// 按当前基础主题与强调色构建完整 [AppTheme]。
  static AppTheme create(
    ThemeType type, {
    ThemeAccent accent = ThemeAccent.purple,
    Color? customAccent,
  }) {
    final resolvedAccent = resolveAccent(
      accent,
      type,
      customColor: customAccent,
    );
    final onAccent = readableForeground(resolvedAccent);

    return switch (type) {
      ThemeType.dark => _buildDark(accent, customAccent, resolvedAccent, onAccent),
      ThemeType.paper => _buildPaper(accent, customAccent, resolvedAccent, onAccent),
      ThemeType.light => _buildLight(accent, customAccent, resolvedAccent, onAccent),
    };
  }

  static Color _accentHover(Color accent, {required bool isDark}) {
    final hsl = HSLColor.fromColor(accent);
    final target = isDark
        ? (hsl.lightness + 0.08).clamp(0.0, 0.94)
        : (hsl.lightness - 0.07).clamp(0.08, 1.0);
    return hsl.withLightness(target).toColor();
  }

  static AppTheme _buildDark(
    ThemeAccent preset,
    Color? customAccent,
    Color accent,
    Color onAccent,
  ) {
    const sidebar = Color(0xFF1E1E21);
    const canvas = Color(0xFF151517);
    const card = Color(0xFF202024);
    const popup = Color(0xFF26262B);
    const control = Color(0xFF29292F);
    const tertiary = Color(0xFF303037);
    const text1 = Color(0xFFECECEF);
    const text2 = Color(0xFFA8A8B3);
    const text3 = Color(0xFF91919E);
    const divider = Color(0xFF323238);
    const error = Color(0xFFF47474);
    const onError = Color(0xFF18181B);
    const success = Color(0xFF4CC366);
    const warning = Color(0xFFF59E0B);

    final accentHover = _accentHover(accent, isDark: true);
    final accentMuted = Color.lerp(text2, accent, 0.25)!;
    final accentFg = Color.lerp(accent, text1, 0.28)!;

    return AppTheme(
      type: ThemeType.dark,
      accentPreset: preset,
      customAccent: customAccent,
      nameKey: 'theme_dark',
      sidebar: sidebar,
      canvas: canvas,
      card: card,
      popup: popup,
      control: control,
      onAccent: onAccent,
      errorColor: error,
      onErrorColor: onError,
      successColor: success,
      warningColor: warning,
      accentMutedColor: accentMuted,
      accentForegroundColor: accentFg,
      // 卡片/气泡使用 card，主阅读区/画布使用 canvas。
      primary: card,
      secondary: canvas,
      tertiary: tertiary,
      textColorPrimary: text1,
      textColorSecondary: text2,
      textColorTertiary: text3,
      primaryTextHoverColor: const Color(0xFF2B2B31),
      primaryTextSelectedColor: const Color(0xFF34343C),
      secondaryTextBackgroundColor: const Color(0xFF26262B),
      secondaryTextHoverColor: const Color(0xFF232328),
      secondaryTextHoverColorAlt: const Color(0xFF36363F),
      secondaryTextSelectedColor: const Color(0xFF3E3E48),
      tertiaryTextBackgroundColor: control,
      tertiaryTextHoverColor: const Color(0xFF34343C),
      tertiaryTextHighlightColor: const Color(0xFF3E3E47),
      tertiaryTextSplashColor: const Color(0xFF32323A),
      tertiarySurfaceButtonBackgroundColor: const Color(0xFF37373F),
      tertiarySurfaceButtonHoverColor: const Color(0xFF42424B),
      tertiarySurfaceButtonPressedColor: const Color(0xFF4D4D57),
      tertiarySurfaceButtonHighlightColor: const Color.fromARGB(
        72,
        255,
        255,
        255,
      ),
      tertiarySurfaceButtonSplashColor: const Color.fromARGB(
        96,
        255,
        255,
        255,
      ),
      appTitleTextColor: text1,
      inactiveTextColor: text1.withValues(alpha: 0.38),
      iconColor: text2,
      iconBackgroundColor: const Color(0xFF2F2F36),
      iconHoverColor: const Color(0xFF3D3D46),
      iconHighlightColor: const Color(0xFF474752),
      iconSplashColor: const Color(0xFF565663),
      inactiveIconColor: text1.withValues(alpha: 0.38),
      sidebarIconColor: text2,
      sidebarHoverIconColor: text1,
      sidebarHoverIconColor2: success,
      sidebarIconBackgroundColor: const Color(0xFF2B2B31),
      sidebarIndicatorColor: text1,
      dividerColor: divider,
      dividerColorNormal: accent,
      basePrimary: accent,
      baseSecondary: accent,
      baseTertiary: accentHover,
    );
  }

  static AppTheme _buildLight(
    ThemeAccent preset,
    Color? customAccent,
    Color accent,
    Color onAccent,
  ) {
    const sidebar = Color(0xFFF4F4F6);
    const canvas = Color(0xFFFFFFFF);
    const card = Color(0xFFF4F4F6);
    const popup = Color(0xFFFFFFFF);
    const control = Color(0xFFECECEF);
    const tertiary = Color(0xFFE6E6EA);
    const text1 = Color(0xFF18181B);
    const text2 = Color(0xFF52525B);
    const text3 = Color(0xFF686870);
    const divider = Color(0xFFE4E4E7);
    const error = Color(0xFFC5221F);
    const onError = Colors.white;
    const success = Color(0xFF136F34);
    const warning = Color(0xFFA64B00);

    final accentHover = _accentHover(accent, isDark: false);
    final accentMuted = Color.lerp(text2, accent, 0.25)!;
    final accentFg = Color.lerp(accent, text1, 0.22)!;

    return AppTheme(
      type: ThemeType.light,
      accentPreset: preset,
      customAccent: customAccent,
      nameKey: 'theme_light',
      sidebar: sidebar,
      canvas: canvas,
      card: card,
      popup: popup,
      control: control,
      onAccent: onAccent,
      errorColor: error,
      onErrorColor: onError,
      successColor: success,
      warningColor: warning,
      accentMutedColor: accentMuted,
      accentForegroundColor: accentFg,
      primary: card,
      secondary: canvas,
      tertiary: tertiary,
      textColorPrimary: text1,
      textColorSecondary: text2,
      textColorTertiary: text3,
      primaryTextHoverColor: const Color(0xFFE8E8EC),
      primaryTextSelectedColor: const Color(0xFFDFDFE5),
      secondaryTextBackgroundColor: const Color(0xFFEEEEF1),
      secondaryTextHoverColor: const Color(0xFFF0F0F3),
      secondaryTextHoverColorAlt: const Color(0xFFE2E2E7),
      secondaryTextSelectedColor: const Color(0xFFDADAE1),
      tertiaryTextBackgroundColor: control,
      tertiaryTextHoverColor: const Color(0xFFDFDFE5),
      tertiaryTextHighlightColor: const Color.fromARGB(80, 0, 0, 0),
      tertiaryTextSplashColor: const Color.fromARGB(60, 0, 0, 0),
      tertiarySurfaceButtonBackgroundColor: const Color(0xFFD9D9DF),
      tertiarySurfaceButtonHoverColor: const Color(0xFFCECED6),
      tertiarySurfaceButtonPressedColor: const Color(0xFFC2C2CB),
      tertiarySurfaceButtonHighlightColor: const Color.fromARGB(40, 0, 0, 0),
      tertiarySurfaceButtonSplashColor: const Color.fromARGB(56, 0, 0, 0),
      appTitleTextColor: text1,
      inactiveTextColor: text1.withValues(alpha: 0.38),
      iconColor: text2,
      iconBackgroundColor: const Color(0xFFE7E7EB),
      iconHoverColor: const Color(0xFFDADAE0),
      iconHighlightColor: const Color(0xFFCDCDD4),
      iconSplashColor: const Color(0xFFC0C0C8),
      inactiveIconColor: text1.withValues(alpha: 0.38),
      sidebarIconColor: text2,
      sidebarHoverIconColor: text1,
      sidebarHoverIconColor2: success,
      sidebarIconBackgroundColor: const Color(0xFFE7E7EB),
      sidebarIndicatorColor: text1,
      dividerColor: divider,
      dividerColorNormal: accent,
      basePrimary: accent,
      baseSecondary: accent,
      baseTertiary: accentHover,
    );
  }

  static AppTheme _buildPaper(
    ThemeAccent preset,
    Color? customAccent,
    Color accent,
    Color onAccent,
  ) {
    const sidebar = Color(0xFFF1ECDB);
    const canvas = Color(0xFFFAF7EE);
    const card = Color(0xFFF2EDDD);
    const popup = Color(0xFFFFFDF8);
    const control = Color(0xFFEAE3CF);
    const tertiary = Color(0xFFE4DCC6);
    const text1 = Color(0xFF2B2620);
    const text2 = Color(0xFF5A5146);
    const text3 = Color(0xFF6A6155);
    const divider = Color(0xFFDFD8C2);
    const error = Color(0xFFB3261E);
    const onError = Colors.white;
    const success = Color(0xFF176B35);
    const warning = Color(0xFF9A4300);

    final accentHover = _accentHover(accent, isDark: false);
    final accentMuted = Color.lerp(text2, accent, 0.25)!;
    final accentFg = Color.lerp(accent, text1, 0.22)!;

    return AppTheme(
      type: ThemeType.paper,
      accentPreset: preset,
      customAccent: customAccent,
      nameKey: 'theme_paper',
      sidebar: sidebar,
      canvas: canvas,
      card: card,
      popup: popup,
      control: control,
      onAccent: onAccent,
      errorColor: error,
      onErrorColor: onError,
      successColor: success,
      warningColor: warning,
      accentMutedColor: accentMuted,
      accentForegroundColor: accentFg,
      primary: card,
      secondary: canvas,
      tertiary: tertiary,
      textColorPrimary: text1,
      textColorSecondary: text2,
      textColorTertiary: text3,
      primaryTextHoverColor: const Color(0xFFE7DFC7),
      primaryTextSelectedColor: const Color(0xFFE0D7BC),
      secondaryTextBackgroundColor: const Color(0xFFF0EAD9),
      secondaryTextHoverColor: const Color(0xFFEFEAD9),
      secondaryTextHoverColorAlt: const Color(0xFFE1D9C0),
      secondaryTextSelectedColor: const Color(0xFFD8CFB4),
      tertiaryTextBackgroundColor: control,
      tertiaryTextHoverColor: const Color(0xFFE0D7BD),
      tertiaryTextHighlightColor: const Color.fromARGB(64, 0x5C, 0x4D, 0x35),
      tertiaryTextSplashColor: const Color.fromARGB(52, 0x5C, 0x4D, 0x35),
      tertiarySurfaceButtonBackgroundColor: const Color(0xFFD9D0B6),
      tertiarySurfaceButtonHoverColor: const Color(0xFFCFC5A7),
      tertiarySurfaceButtonPressedColor: const Color(0xFFC4B896),
      tertiarySurfaceButtonHighlightColor: const Color.fromARGB(
        38,
        0x5C,
        0x4D,
        0x35,
      ),
      tertiarySurfaceButtonSplashColor: const Color.fromARGB(
        52,
        0x5C,
        0x4D,
        0x35,
      ),
      appTitleTextColor: text1,
      inactiveTextColor: text1.withValues(alpha: 0.38),
      iconColor: text2,
      iconBackgroundColor: const Color(0xFFE6DFC9),
      iconHoverColor: const Color(0xFFDBD2B8),
      iconHighlightColor: const Color(0xFFCFC5A7),
      iconSplashColor: const Color(0xFFC4B895),
      inactiveIconColor: text1.withValues(alpha: 0.38),
      sidebarIconColor: text2,
      sidebarHoverIconColor: text1,
      sidebarHoverIconColor2: success,
      sidebarIconBackgroundColor: const Color(0xFFE6DFC9),
      sidebarIndicatorColor: text1,
      dividerColor: divider,
      dividerColorNormal: accent,
      basePrimary: accent,
      baseSecondary: accent,
      baseTertiary: accentHover,
    );
  }

  /// 内置 Material 3 控件使用语义角色，所有常规表面固定为纯中性/暖纸色阶，无淡紫洗色。
  static ColorScheme colorSchemeFor(AppTheme theme) {
    final isDark = theme.isDark;
    final inverseSurface = isDark
        ? const Color(0xFFF4F4F6)
        : (theme.type == ThemeType.paper
            ? const Color(0xFF2B2620)
            : const Color(0xFF1E1E21));
    final onInverseSurface = isDark
        ? const Color(0xFF18181B)
        : (theme.type == ThemeType.paper
            ? const Color(0xFFFAF7EE)
            : const Color(0xFFF4F4F6));
    return ColorScheme.fromSeed(
      seedColor: theme.basePrimary,
      brightness: isDark ? Brightness.dark : Brightness.light,
    ).copyWith(
      primary: theme.basePrimary,
      onPrimary: theme.onAccent,
      // 去除 MD3 自动种子产生的淡紫/淡彩容器底色，统一保持干净中性/暖纸容器。
      primaryContainer: theme.control,
      onPrimaryContainer: theme.textColorPrimary,
      secondary: theme.baseSecondary,
      onSecondary: theme.onAccent,
      secondaryContainer: theme.secondaryTextSelectedColor,
      onSecondaryContainer: theme.textColorPrimary,
      tertiary: theme.baseTertiary,
      onTertiary: theme.onAccent,
      tertiaryContainer: theme.primaryTextSelectedColor,
      onTertiaryContainer: theme.textColorPrimary,
      surface: theme.canvas,
      surfaceDim: isDark ? theme.canvas : theme.tertiary,
      surfaceBright: isDark ? theme.tertiary : theme.canvas,
      surfaceContainerLowest: theme.canvas,
      surfaceContainerLow: theme.sidebar,
      surfaceContainer: theme.card,
      surfaceContainerHigh: theme.control,
      surfaceContainerHighest: theme.tertiary,
      onSurface: theme.textColorPrimary,
      onSurfaceVariant: theme.textColorTertiary,
      outline: theme.dividerColor,
      outlineVariant: theme.dividerColor,
      inverseSurface: inverseSurface,
      onInverseSurface: onInverseSurface,
      inversePrimary: resolveAccent(
        theme.accentPreset,
        isDark ? ThemeType.light : ThemeType.dark,
        customColor: theme.customAccent,
      ),
      surfaceTint: Colors.transparent,
      error: theme.errorColor,
      onError: theme.onErrorColor,
    );
  }
}

Color _shiftLightness(Color surface, double delta) {
  final hsl = HSLColor.fromColor(surface);
  // 近白暖色表面（如纸张弹窗 #FFFDF8）在 HSL 中饱和度虚高至 100%，直接降明度会偏黄过艳；
  // 仅对高明度浅底色限制饱和度上限，既避免暖纸发灰，也防止弹窗/画布悬停发黄。
  final saturation = hsl.lightness > 0.85 && hsl.saturation > 0.35
      ? 0.35
      : hsl.saturation;
  return hsl
      .withSaturation(saturation)
      .withLightness((hsl.lightness + delta).clamp(0.0, 1.0))
      .toColor();
}

/// 语义角色扩展：直接从当前插值后的 [AppTheme] 字段取值，天然支持三态平滑渐变。
extension MaterialThemeRoles on AppTheme {
  /// 下拉控件从承载背景派生底色；浅色/纸张按 HSL 仅降明度以保留原色相与饱和度。
  Color selectControlColorForSurface(Color surface) =>
      surface.computeLuminance() > 0.5
      ? _shiftLightness(surface, -0.045)
      : Color.lerp(surface, textColorPrimary, 0.10)!;

  /// 设置页普通按钮、下拉控件和服务卡片共用的表面底色。
  Color get settingsControlBackgroundColor => control;

  ButtonStateColors buttonColorsForSurface(Color surface) =>
      ButtonStateColors.forSurface(surface);

  ButtonStateColors get buttonStateColors => ButtonStateColors(
    background: control,
    hover: iconBackgroundColor,
    pressed: iconHighlightColor,
    selected: primaryTextSelectedColor,
  );

  /// 第三层背景卡片上的文字操作按钮，复用对应层级的主题状态色。
  ButtonStateColors get tertiarySurfaceButtonColors => ButtonStateColors(
    background: tertiarySurfaceButtonBackgroundColor,
    hover: tertiarySurfaceButtonHoverColor,
    pressed: tertiarySurfaceButtonPressedColor,
    selected: tertiarySurfaceButtonPressedColor,
  );

  /// 页面内小型图标操作按钮使用的高对比底色。
  Color get deepestControlColor => control;

  /// 聊天输入框外层底板：三套主题统一复用 `card`，配合四边 MD3 悬浮阴影与主画布、内层工作面自然分层。
  Color get assistantFrameColor => card;

  /// 队列、内层文字输入区及嵌入式批准/提问卡共用抬升洁净表面。
  Color get assistantQueueSurfaceColor => adaptiveSurface(
    dark: control,
    light: popup,
    paper: popup,
  );

  /// 为任意控件背景生成不会与背景融为一体的交互层；浅色/纸张按 HSL 降明度避免混灰。
  Color interactionHoverColor(Color background) =>
      background.computeLuminance() > 0.5
      ? _shiftLightness(background, -0.05)
      : Color.lerp(background, Colors.white, 0.12)!;

  Color interactionPressedColor(Color background) =>
      background.computeLuminance() > 0.5
      ? _shiftLightness(background, -0.105)
      : Color.lerp(background, Colors.white, 0.19)!;

  Color interactionSelectedColor(Color background) =>
      background.computeLuminance() > 0.5
      ? _shiftLightness(background, -0.075)
      : Color.lerp(background, Colors.white, 0.16)!;

  /// 按控件实际底色选择悬停层级，避免主背景的悬停色融入卡片或画布。
  Color hoverColorForBackground(Color background) {
    final surface = Color.alphaBlend(background, card);
    if (surface == card) return primaryTextHoverColor;
    if (surface == canvas) return secondaryTextHoverColor;
    return interactionHoverColor(surface);
  }

  /// 由当前插值后的 [AppTheme] 直接派生 Material 3 ColorScheme（平滑兼容三态主题与自定义强调色）。
  ColorScheme get materialColors => MaterialPalette.colorSchemeFor(this);

  /// 强调色容器上的辅助文字（随用户强调色动态计算）。
  Color get deviceAccentMutedColor => accentMutedColor;

  /// 强调色容器上的前景色（随用户强调色动态计算）。
  Color get deviceAccentForegroundColor => accentForegroundColor;

  /// 设置侧栏与主界面导航和窗口顶部栏使用一致的侧栏底色。
  Color get settingsSidebarColor => sidebar;

  /// 设置页搜索框使用略微独立的控件底色。
  Color get settingsSearchBackgroundColor => control;

  /// 悬停提示和应用通知共用的反色背景颜色。
  Color get noticeBackgroundColor => materialColors.inverseSurface;

  /// 设置导航复用侧栏背景的悬停色。
  Color get settingsHoverColor => buttonColorsForSurface(sidebar).hover;

  /// 浮层使用当前基础主题对应的抬升洁净表面。
  Color get popupSurfaceColor => popup;

  Color get taskSuccessIndicatorColor => successColor;
  Color get permissionWarningColor => warningColor;

  /// 正常电量使用绿色，亮暗/纸张主题分别保持清晰图形对比度。
  Color get batteryFillColor => adaptiveSurface(
    dark: const Color(0xFF43E06A),
    light: const Color(0xFF28B44D),
    paper: const Color(0xFF2A9D49),
  );
}

/// 应用共用背景上紧凑按钮的语义状态。
class ButtonStateColors {
  const ButtonStateColors({
    required this.background,
    required this.hover,
    required this.pressed,
    required this.selected,
  });

  final Color background;
  final Color hover;
  final Color pressed;
  final Color selected;

  /// 浅色/纸张表面按 HSL 仅降明度，保留原底色的色相与饱和度（避免暖纸色发灰）；
  /// 深色表面按白色提亮维持原有层次。
  factory ButtonStateColors.forSurface(Color surface) {
    if (surface.computeLuminance() > 0.5) {
      return ButtonStateColors(
        background: _shiftLightness(surface, -0.06),
        hover: _shiftLightness(surface, -0.045),
        pressed: _shiftLightness(surface, -0.125),
        selected: _shiftLightness(surface, -0.085),
      );
    }
    return ButtonStateColors(
      background: Color.lerp(surface, Colors.white, 0.14)!,
      hover: Color.lerp(surface, Colors.white, 0.10)!,
      pressed: Color.lerp(surface, Colors.white, 0.22)!,
      selected: Color.lerp(surface, Colors.white, 0.16)!,
    );
  }
}
