/*
 * @Description: 展示外观设置，支持三态基础主题预览卡片、6 组强调色预设与自定义 HEX 主题色。
 */

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/theme/provider.dart';
import '../../../../core/widgets/action_button.dart';
import '../../../../core/widgets/dialog_style.dart';
import '../../../../core/widgets/menu_item_surface.dart';
import '../../../../core/widgets/settings/fields.dart';
import '../../../../core/widgets/settings/select.dart';
import 'content_layout.dart';
import 'theme_picker.dart';

class PersonalizationContent extends StatefulWidget {
  const PersonalizationContent({super.key, required this.theme});

  final AppTheme theme;

  @override
  State<PersonalizationContent> createState() => _PersonalizationContentState();
}

class _PersonalizationContentState extends State<PersonalizationContent> {
  String _accentLabel(BuildContext context, ThemeAccent accent) {
    final l10n = context.l10n;
    return switch (accent) {
      ThemeAccent.purple => l10n.accentPurple,
      ThemeAccent.blue => l10n.accentBlue,
      ThemeAccent.teal => l10n.accentTeal,
      ThemeAccent.terracotta => l10n.accentTerracotta,
      ThemeAccent.rose => l10n.accentRose,
      ThemeAccent.graphite => l10n.accentGraphite,
      ThemeAccent.custom => l10n.accentCustom,
    };
  }

  Future<void> _showCustomAccentDialog(
    BuildContext context,
    ThemeProvider themeProvider,
  ) async {
    final l10n = context.l10n;
    final theme = widget.theme;
    final initial = themeProvider.customAccent ?? theme.basePrimary;
    final controller = TextEditingController(
      text: ThemeProvider.formatHexColor(initial),
    );
    String? error;

    final chosen = await showDialog<Color>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final parsed = ThemeProvider.parseHexColor(controller.text);
          final preview = parsed ?? initial;
          final dialogSurface = AppDialogStyle.backgroundColor(theme);
          return Dialog(
            backgroundColor: dialogSurface,
            shape: RoundedRectangleBorder(
              borderRadius: AppDialogStyle.borderRadius,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Padding(
                padding: AppDialogStyle.contentPadding,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.accentCustomDialogTitle,
                      style: AppDialogStyle.titleStyle(theme),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.accentCustomDialogHint,
                      style: AppDialogStyle.descriptionStyle(theme),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: preview,
                            shape: BoxShape.circle,
                            border: Border.all(color: theme.dividerColor),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SettingControlledTextField(
                            theme: theme,
                            controller: controller,
                            autofocus: true,
                            maxLength: 7,
                            hintText: '#6D58C4',
                            hasError: error != null,
                            onChanged: (_) =>
                                setDialogState(() => error = null),
                            onSubmitted: (_) {
                              final value = ThemeProvider.parseHexColor(
                                controller.text,
                              );
                              if (value == null) {
                                setDialogState(
                                  () => error = l10n.accentCustomInvalid,
                                );
                                return;
                              }
                              Navigator.of(dialogContext).pop(value);
                            },
                          ),
                        ),
                      ],
                    ),
                    if (error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        error!,
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.errorColor,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        AppActionButton(
                          theme: theme,
                          label: l10n.settingsCancel,
                          surfaceColor: dialogSurface,
                          backgroundColor: AppDialogStyle.neutralButtonColor(
                            theme,
                            dialogSurface,
                          ),
                          onPressed: () => Navigator.of(dialogContext).pop(),
                        ),
                        const SizedBox(width: 8),
                        AppActionButton(
                          theme: theme,
                          primary: true,
                          label: MaterialLocalizations.of(
                            dialogContext,
                          ).okButtonLabel,
                          onPressed: () {
                            final value = ThemeProvider.parseHexColor(
                              controller.text,
                            );
                            if (value == null) {
                              setDialogState(
                                () => error = l10n.accentCustomInvalid,
                              );
                              return;
                            }
                            Navigator.of(dialogContext).pop(value);
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    controller.dispose();
    if (chosen != null && mounted) {
      themeProvider.setCustomAccent(chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final currentThemeType = themeProvider.currentTheme;
    final currentAccent = themeProvider.accent;
    final theme = widget.theme;

    return SettingsContentLayout(
      theme: theme,
      title: context.l10n.personalization,
      description: context.l10n.appearanceSettingsDescription,
      children: [
        SettingsSection(
          theme: theme,
          stacked: true,
          title: context.l10n.theme,
          description: context.l10n.themeDescription,
          child: ThemePicker(
            theme: theme,
            value: currentThemeType,
            themes: themeProvider.allThemes,
            onChanged: themeProvider.setTheme,
          ),
        ),
        const SizedBox(height: 12),
        SettingsSection(
          theme: theme,
          stacked: true,
          title: context.l10n.themeAccent,
          description: context.l10n.themeAccentDescription,
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final preset in MaterialPalette.presetAccents)
                _AccentSwatch(
                  key: ValueKey('accent-choice-${preset.name}'),
                  theme: theme,
                  color: MaterialPalette.resolveAccent(
                    preset,
                    currentThemeType,
                  ),
                  label: _accentLabel(context, preset),
                  selected: currentAccent == preset,
                  onPressed: () => themeProvider.setAccent(preset),
                ),
              _AccentSwatch(
                key: const ValueKey('accent-choice-custom'),
                theme: theme,
                color: currentAccent == ThemeAccent.custom
                    ? (themeProvider.customAccent ?? theme.basePrimary)
                    : theme.control,
                icon: Symbols.palette_rounded,
                label: currentAccent == ThemeAccent.custom &&
                        themeProvider.customAccent != null
                    ? ThemeProvider.formatHexColor(themeProvider.customAccent!)
                    : _accentLabel(context, ThemeAccent.custom),
                selected: currentAccent == ThemeAccent.custom,
                onPressed: () =>
                    _showCustomAccentDialog(context, themeProvider),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SettingsSection(
          theme: theme,
          title: context.l10n.font,
          description: context.l10n.fontDescription,
          child: SizedBox(
            width: 220,
            child: SettingSelect<String>(
              theme: theme,
              surfaceColor: theme.card,
              value: themeProvider.fontChoice,
              items: [
                DropdownMenuItem(
                  value: 'system',
                  child: Text(context.l10n.fontSystem),
                ),
                DropdownMenuItem(
                  value: 'googleSansFlex',
                  child: Text(context.l10n.fontGoogleSansFlex),
                ),
                DropdownMenuItem(
                  value: 'inter',
                  child: Text(context.l10n.fontInter),
                ),
                DropdownMenuItem(
                  value: 'roboto',
                  child: Text(context.l10n.fontRoboto),
                ),
              ],
              onChanged: (value) {
                if (value != null) themeProvider.setFontChoice(value);
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _AccentSwatch extends StatelessWidget {
  const _AccentSwatch({
    super.key,
    required this.theme,
    required this.color,
    required this.label,
    required this.selected,
    required this.onPressed,
    this.icon,
  });

  final AppTheme theme;
  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final fg = icon == null
        ? MaterialPalette.readableForeground(color)
        : (selected
              ? MaterialPalette.readableForeground(color)
              : theme.textColorSecondary);

    final selectedSurface = theme.interactionSelectedColor(theme.card);
    return Semantics(
      button: true,
      label: label,
      child: MenuItemSurface(
        theme: theme,
        isSelected: selected,
        disableWhenSelected: icon == null,
        backgroundColor: Colors.transparent,
        surfaceColor: theme.card,
        hoverColor: theme.interactionHoverColor(theme.card),
        selectedColor: selectedSurface,
        selectedHoverColor: icon != null
            ? theme.interactionHoverColor(selectedSurface)
            : null,
        borderRadius: AppCornerRadius.full,
        onPressed: onPressed,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 5, 12, 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
                child: (selected || icon != null)
                    ? Icon(
                        selected && icon == null
                            ? Symbols.check_rounded
                            : (icon ?? Symbols.check_rounded),
                        size: 14,
                        color: fg,
                      )
                    : null,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: selected
                        ? theme.textColorPrimary
                        : theme.textColorSecondary,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
