/*
 * @Description: 统一的更新状态按钮（圆形进度环 + 状态胶囊），用于软件更新和设备固件更新。
 */

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_corner_radius.dart';
import '../theme/definition.dart';
import 'app_tooltip.dart';
import 'menu_item_surface.dart';

class UpdateStatusButton extends StatelessWidget {
  const UpdateStatusButton({
    super.key,
    required this.theme,
    required this.semanticsLabel,
    required this.tooltip,
    required this.badgeText,
    required this.highlighted,
    required this.checking,
    required this.progressActive,
    required this.readyToInstall,
    required this.onPressed,
    this.progress,
    this.installing = false,
    this.badgeFirst = false,
    this.enabled = true,
  });

  final AppTheme theme;
  final String semanticsLabel;
  final String tooltip;
  final String badgeText;
  final bool highlighted;
  final bool checking;
  final bool progressActive;
  final double? progress;
  final bool readyToInstall;
  final bool installing;
  final bool badgeFirst;
  final bool enabled;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final neutralBackground = Color.alphaBlend(
      theme.secondary.withValues(alpha: .6),
      theme.primary,
    );
    final buttonForeground = highlighted
        ? Colors.white
        : theme.textColorSecondary;
    final showSpinner = checking || installing;
    final button = AppTooltip(
      message: tooltip,
      child: SizedBox(
        width: 28,
        height: 28,
        child: MenuItemSurface(
          theme: theme,
          onPressed: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(14),
          backgroundColor: highlighted
              ? const Color(0xFF4B9AF5)
              : neutralBackground,
          foregroundColor: buttonForeground,
          hoverColor: highlighted
              ? const Color(0xFF367FCF)
              : theme.secondaryTextHoverColor,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Center(
                child: showSpinner
                    ? SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            buttonForeground,
                          ),
                        ),
                      )
                    : Icon(
                        readyToInstall
                            ? Symbols.download_done_rounded
                            : highlighted
                            ? Symbols.download
                            : Symbols.refresh,
                        size: progressActive ? 14 : 18,
                      ),
              ),
              if (progressActive)
                IgnorePointer(
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 2,
                      strokeCap: StrokeCap.round,
                      backgroundColor: Colors.white.withValues(alpha: .28),
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: highlighted
            ? theme.adaptiveSurface(
                dark: const Color(0xFF1F3147),
                light: const Color(0xFFE8F1FF),
                paper: const Color(0xFFE3EBF5),
              )
            : theme.control,
        borderRadius: AppCornerRadius.full,
      ),
      child: Text(
        badgeText,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: highlighted
              ? theme.adaptiveSurface(
                  dark: const Color(0xFF7CB8FF),
                  light: const Color(0xFF2878D4),
                  paper: const Color(0xFF1F63B5),
                )
              : theme.textColorSecondary,
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticsLabel,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: badgeFirst
            ? [Flexible(child: badge), const SizedBox(width: 6), button]
            : [button, const SizedBox(width: 6), badge],
      ),
    );
  }
}
