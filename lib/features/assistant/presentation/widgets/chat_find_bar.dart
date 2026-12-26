/*
 * @Description: 聊天页右上角浮层页内搜索栏，沿用本应用菜单浮层、胶囊输入框与图标按钮规范。
 */

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/context_menu/text_selection_menu.dart';
import '../../../../core/keyboard/shortcut_modifiers.dart';
import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/interaction_decoration.dart';
import '../../../../core/widgets/menu_item_surface.dart';
import '../../../../core/widgets/popup_menu_surface.dart';
import '../../../../core/widgets/title_bar_icon_button.dart';
import 'ai_duration.dart';
import 'chat_find.dart';

class ChatFindBar extends StatefulWidget {
  const ChatFindBar({
    super.key,
    required this.controller,
    required this.textController,
    required this.inputFocusNode,
    required this.theme,
    required this.onClose,
  });

  final ChatFindController controller;
  final TextEditingController textController;
  final FocusNode inputFocusNode;
  final AppTheme theme;
  final VoidCallback onClose;

  @override
  State<ChatFindBar> createState() => _ChatFindBarState();
}

class _ChatFindBarState extends State<ChatFindBar> {
  static const _inputHeight = 28.0;
  static const _barPadding = 6.0;
  static const _maxBarWidth = 448.0;
  static final _barBorderRadius = AppCornerRadius.outsetUniformRadius(
    capsuleRadiusForHeight(_inputHeight),
    _barPadding,
  );

  bool _inputFocused = false;

  @override
  void initState() {
    super.initState();
    _inputFocused = widget.inputFocusNode.hasFocus;
    widget.inputFocusNode.addListener(_handleFocusChanged);
  }

  @override
  void didUpdateWidget(ChatFindBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.inputFocusNode, widget.inputFocusNode)) {
      oldWidget.inputFocusNode.removeListener(_handleFocusChanged);
      _inputFocused = widget.inputFocusNode.hasFocus;
      widget.inputFocusNode.addListener(_handleFocusChanged);
    }
  }

  void _handleFocusChanged() {
    if (!mounted) return;
    final focused = widget.inputFocusNode.hasFocus;
    if (focused != _inputFocused) {
      setState(() => _inputFocused = focused);
    }
  }

  @override
  void dispose() {
    widget.inputFocusNode.removeListener(_handleFocusChanged);
    super.dispose();
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      widget.onClose();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.f3) {
      if (AppShortcutModifiers.instance.isShiftPressed) {
        widget.controller.previousMatch();
      } else {
        widget.controller.nextMatch();
      }
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      if (AppShortcutModifiers.instance.isShiftPressed) {
        widget.controller.previousMatch();
      } else {
        widget.controller.nextMatch();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = widget.theme;
    final surfaceColor = PopupMenuSurface.backgroundColorFor(theme);
    final errorColor = Theme.of(context).colorScheme.error;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;

    return Focus(
      onKeyEvent: _handleKeyEvent,
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final hasPatternError = widget.controller.patternError != null;
          final query = widget.controller.query;
          final matches = widget.controller.matches;
          final activeIndex = widget.controller.activeIndex;
          final hasMatches = matches.isNotEmpty;

          final countText = hasPatternError
              ? l10n.aiFindInvalidRegex
              : query.isEmpty
              ? ''
              : hasMatches
              ? l10n.aiFindResultCount(activeIndex + 1, matches.length)
              : l10n.aiFindNoResults;

          final countLabel = countText.isEmpty
              ? const SizedBox.shrink()
              : Text(
                  countText,
                  key: const ValueKey('ai-find-count'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: hasPatternError
                        ? errorColor
                        : hasMatches
                        ? theme.textColorSecondary
                        : theme.textColorTertiary,
                    fontFeatures: aiTimeFigures,
                  ),
                );

          final pillColor = theme.settingsSearchBackgroundColor;
          final tickerEnabled = TickerMode.valuesOf(context).enabled;
          final borderColor = hasPatternError
              ? errorColor
              : _inputFocused
              ? theme.basePrimary
              : pillColor.withValues(alpha: 0);
          final inputPill = InteractionDecoration(
            palette: theme,
            duration: tickerEnabled
                ? InteractionDecoration.animationDuration
                : Duration.zero,
            curve: InteractionDecoration.animationCurve,
            decoration: BoxDecoration(
              color: pillColor,
              borderRadius: AppCornerRadius.full,
              border: Border.all(color: borderColor),
            ),
            child: SizedBox(
              height: _inputHeight,
              child: Row(
                children: [
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('ai-find-input'),
                      controller: widget.textController,
                      focusNode: widget.inputFocusNode,
                      contextMenuBuilder: AppTextSelectionMenu.build,
                      selectionWidthStyle: ui.BoxWidthStyle.tight,
                      maxLines: 1,
                      onChanged: widget.controller.setQuery,
                      style: TextStyle(
                        fontSize: 13,
                        color: theme.textColorPrimary,
                      ),
                      cursorColor: theme.basePrimary,
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 5),
                        hintText: l10n.aiFindInChatHint,
                        hintStyle: TextStyle(
                          fontSize: 12.5,
                          color: theme.textColorTertiary,
                        ),
                      ),
                    ),
                  ),
                  _FindOptionToggle(
                    buttonKey: const ValueKey('ai-find-match-case'),
                    label: 'Aa',
                    tooltip: l10n.aiFindMatchCase,
                    selected: widget.controller.options.matchCase,
                    surfaceColor: pillColor,
                    theme: theme,
                    onPressed: widget.controller.toggleMatchCase,
                  ),
                  const SizedBox(width: 2),
                  _FindOptionToggle(
                    buttonKey: const ValueKey('ai-find-whole-word'),
                    label: 'ab',
                    underline: true,
                    tooltip: l10n.aiFindWholeWord,
                    selected: widget.controller.options.wholeWord,
                    surfaceColor: pillColor,
                    theme: theme,
                    onPressed: widget.controller.toggleWholeWord,
                  ),
                  const SizedBox(width: 2),
                  _FindOptionToggle(
                    buttonKey: const ValueKey('ai-find-regex'),
                    label: '.*',
                    tooltip: l10n.aiFindRegex,
                    selected: widget.controller.options.useRegex,
                    surfaceColor: pillColor,
                    theme: theme,
                    onPressed: widget.controller.toggleUseRegex,
                  ),
                  const SizedBox(width: 3),
                ],
              ),
            ),
          );

          final prevButton = AppTooltip(
            message: l10n.aiFindPrevious,
            child: Semantics(
              label: l10n.aiFindPrevious,
              button: true,
              enabled: hasMatches,
              child: TitleBarIconButton(
                key: const ValueKey('ai-find-previous'),
                theme: theme,
                isFocused: true,
                icon: Symbols.arrow_upward_rounded,
                size: 26,
                iconSize: 15,
                backgroundColor: surfaceColor.withValues(alpha: 0),
                surfaceColor: surfaceColor,
                hoverColor: theme.interactionHoverColor(surfaceColor),
                iconColor: theme.textColorSecondary,
                onPressed: hasMatches ? widget.controller.previousMatch : null,
              ),
            ),
          );

          final nextButton = AppTooltip(
            message: l10n.aiFindNext,
            child: Semantics(
              label: l10n.aiFindNext,
              button: true,
              enabled: hasMatches,
              child: TitleBarIconButton(
                key: const ValueKey('ai-find-next'),
                theme: theme,
                isFocused: true,
                icon: Symbols.arrow_downward_rounded,
                size: 26,
                iconSize: 15,
                backgroundColor: surfaceColor.withValues(alpha: 0),
                surfaceColor: surfaceColor,
                hoverColor: theme.interactionHoverColor(surfaceColor),
                iconColor: theme.textColorSecondary,
                onPressed: hasMatches ? widget.controller.nextMatch : null,
              ),
            ),
          );

          final closeButton = AppTooltip(
            message: l10n.aiFindClose,
            child: Semantics(
              label: l10n.aiFindClose,
              button: true,
              child: TitleBarIconButton(
                key: const ValueKey('ai-find-close'),
                theme: theme,
                isFocused: true,
                icon: Symbols.close_rounded,
                size: 26,
                iconSize: 15,
                backgroundColor: surfaceColor.withValues(alpha: 0),
                surfaceColor: surfaceColor,
                hoverColor: theme.interactionHoverColor(surfaceColor),
                iconColor: theme.textColorSecondary,
                onPressed: widget.onClose,
              ),
            ),
          );

          return LayoutBuilder(
            builder: (context, constraints) {
              final maxAvailable = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : _maxBarWidth;
              final barWidth = math.min(maxAvailable, _maxBarWidth);
              final stacked = barWidth < 360 || textScale > 1.25;

              return SizedBox(
                width: barWidth,
                child: PopupMenuSurface(
                  key: const ValueKey('ai-find-bar'),
                  theme: theme,
                  padding: const EdgeInsets.all(_barPadding),
                  borderRadius: _barBorderRadius,
                  child: stacked
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            inputPill,
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                const SizedBox(width: 6),
                                Expanded(child: countLabel),
                                prevButton,
                                const SizedBox(width: 2),
                                nextButton,
                                const SizedBox(width: 2),
                                closeButton,
                              ],
                            ),
                          ],
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Expanded(child: inputPill),
                            if (countText.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 112),
                                child: countLabel,
                              ),
                            ],
                            const SizedBox(width: 4),
                            prevButton,
                            const SizedBox(width: 2),
                            nextButton,
                            const SizedBox(width: 2),
                            closeButton,
                          ],
                        ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _FindOptionToggle extends StatelessWidget {
  const _FindOptionToggle({
    required this.buttonKey,
    required this.label,
    required this.tooltip,
    required this.selected,
    required this.surfaceColor,
    required this.theme,
    required this.onPressed,
    this.underline = false,
  });

  final Key buttonKey;
  final String label;
  final String tooltip;
  final bool selected;
  final Color surfaceColor;
  final AppTheme theme;
  final VoidCallback onPressed;
  final bool underline;

  @override
  Widget build(BuildContext context) {
    final selectedBackground = theme.interactionHoverColor(surfaceColor);
    final selectedHover = theme.interactionSelectedColor(surfaceColor);
    final foreground = selected
        ? theme.textColorPrimary
        : theme.textColorSecondary;
    return AppTooltip(
      message: tooltip,
      child: Semantics(
        label: tooltip,
        button: true,
        toggled: selected,
        child: MenuItemSurface(
          key: buttonKey,
          theme: theme,
          isSelected: selected,
          disableWhenSelected: false,
          backgroundColor: surfaceColor.withValues(alpha: 0),
          surfaceColor: surfaceColor,
          hoverColor: selected ? selectedHover : selectedBackground,
          selectedColor: selectedBackground,
          borderRadius: AppCornerRadius.full,
          foregroundColor: foreground,
          hoverForegroundColor: selected ? theme.textColorPrimary : null,
          onPressed: onPressed,
          child: SizedBox(
            width: 22,
            height: 22,
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  height: 1.0,
                  color: foreground,
                  decoration: underline ? TextDecoration.underline : null,
                  decorationColor: foreground,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
