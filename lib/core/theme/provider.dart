/*
 * @Description: 维护三态基础主题与可配置强调色，统一驱动平滑渐变并支持减少动画。
 */

import 'package:material_ui/material_ui.dart';

import '../storage/preferences.dart';
import 'definition.dart';
import 'material_palette.dart';

export 'definition.dart';

class ThemeProvider with ChangeNotifier {
  ThemeProvider({TickerProvider? vsync, AppPreferences? preferences})
    : _preferences = preferences {
    _currentTheme = initialTheme(preferences);
    _accent = initialAccent(preferences);
    _customAccent = initialCustomAccent(preferences);
    _rebuildThemes();
    final savedFontChoice = preferences?.stringValue('font', 'system');
    _fontChoice = _supportedFontChoices.contains(savedFontChoice)
        ? savedFontChoice!
        : 'system';
    if (vsync != null) {
      _transition = AnimationController(
        vsync: vsync,
        duration: transitionDuration,
        value: 1,
      )..addListener(_onTransition);
    }
  }

  static const defaultTheme = ThemeType.light;
  static const defaultAccent = ThemeAccent.purple;

  static ThemeType initialTheme(AppPreferences? preferences) {
    final saved = preferences?.stringValue('theme', defaultTheme.name);
    for (final type in ThemeType.values) {
      if (type.name == saved) return type;
    }
    return defaultTheme;
  }

  static ThemeAccent initialAccent(AppPreferences? preferences) {
    final saved = preferences?.stringValue('accent', defaultAccent.name);
    for (final item in ThemeAccent.values) {
      if (item.name == saved) return item;
    }
    return defaultAccent;
  }

  static Color? initialCustomAccent(AppPreferences? preferences) {
    final raw = preferences?.stringValue('customAccent', '');
    return parseHexColor(raw ?? '');
  }

  /// 解析 `#RRGGBB` 或 `RRGGBB` 十六进制颜色字符串。
  static Color? parseHexColor(String input) {
    final clean = input.trim().replaceFirst('#', '');
    if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(clean)) return null;
    return Color(int.parse('FF$clean', radix: 16));
  }

  /// 将颜色格式化为大写 `#RRGGBB`。
  static String formatHexColor(Color color) {
    final rgb = color.toARGB32() & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  final AppPreferences? _preferences;

  static const transitionDuration = Duration(milliseconds: 180);
  static const _supportedFontChoices = {
    'system',
    'googleSansFlex',
    'inter',
    'roboto',
  };
  AnimationController? _transition;
  AppTheme? _displayedTheme;
  AppTheme? _transitionStart;
  bool _disableAnimations = false;

  ThemeType _currentTheme = defaultTheme;
  ThemeAccent _accent = defaultAccent;
  Color? _customAccent;
  late String _fontChoice;
  late Map<ThemeType, AppTheme> _themes;

  void _rebuildThemes() {
    _themes = {
      for (final type in ThemeType.values)
        type: MaterialPalette.create(
          type,
          accent: _accent,
          customAccent: _customAccent,
        ),
    };
  }

  void _onTransition() {
    _displayedTheme = AppTheme.lerp(
      _transitionStart!,
      _themes[_currentTheme]!,
      Curves.easeInOut.transform(_transition!.value),
    );
    notifyListeners();
  }

  void _animateToCurrent() {
    final target = _themes[_currentTheme]!;
    if (_transition == null || _disableAnimations) {
      _transition?.stop();
      _displayedTheme = target;
    } else {
      _transition!.forward(from: 0);
    }
    notifyListeners();
  }

  void setDisableAnimations(bool value) {
    _disableAnimations = value;
    if (value && (_transition?.isAnimating ?? false)) {
      _transition!.value = 1;
    }
  }

  ThemeType get currentTheme => _currentTheme;
  ThemeAccent get accent => _accent;
  Color? get customAccent => _customAccent;
  AppTheme get themeData => _displayedTheme ?? _themes[_currentTheme]!;
  List<AppTheme> get allThemes => _themes.values.toList();
  String get fontChoice => _fontChoice;
  String? get fontFamily => switch (_fontChoice) {
    'googleSansFlex' => 'LilygoBoxGoogleSansFlex',
    'inter' => 'LilygoBoxInter',
    'roboto' => 'LilygoBoxRoboto',
    _ => null,
  };

  void setFontChoice(String choice) {
    if (!_supportedFontChoices.contains(choice) || _fontChoice == choice) {
      return;
    }
    _fontChoice = choice;
    _preferences?.setValue('font', choice);
    notifyListeners();
  }

  void cycleTheme() {
    final nextTheme = (_currentTheme.index + 1) % ThemeType.values.length;
    setTheme(ThemeType.values[nextTheme]);
  }

  void setTheme(ThemeType themeType) {
    if (_currentTheme == themeType) return;
    // 连续切换时从当前屏幕配色接续，不跳回上一次主题端点。
    _transitionStart = themeData;
    _currentTheme = themeType;
    _preferences?.setValue('theme', themeType.name);
    _animateToCurrent();
  }

  void setAccent(ThemeAccent accent) {
    if (_accent == accent) return;
    _transitionStart = themeData;
    _accent = accent;
    _preferences?.setValue('accent', accent.name);
    _rebuildThemes();
    _animateToCurrent();
  }

  void setCustomAccent(Color color) {
    final normalized = Color(color.toARGB32() | 0xFF000000);
    if (_accent == ThemeAccent.custom && _customAccent == normalized) return;
    _transitionStart = themeData;
    _accent = ThemeAccent.custom;
    _customAccent = normalized;
    _preferences?.setValue('accent', ThemeAccent.custom.name);
    _preferences?.setValue('customAccent', formatHexColor(normalized));
    _rebuildThemes();
    _animateToCurrent();
  }

  /// 恢复默认基础主题与强调色（保留字体独立语义）。
  void resetAppearanceDefaults() {
    _transitionStart = themeData;
    _currentTheme = defaultTheme;
    _accent = defaultAccent;
    _customAccent = null;
    _preferences?.setValue('theme', defaultTheme.name);
    _preferences?.setValue('accent', defaultAccent.name);
    _preferences?.setValue('customAccent', '');
    _rebuildThemes();
    _animateToCurrent();
  }

  @override
  void dispose() {
    _transition?.dispose();
    super.dispose();
  }
}
