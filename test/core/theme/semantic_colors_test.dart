import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/core/theme/definition.dart';
import 'package:lilygobox/core/theme/material_palette.dart';
import 'package:material_ui/material_ui.dart';

double _contrast(Color a, Color b) {
  final first = a.computeLuminance() + .05;
  final second = b.computeLuminance() + .05;
  return first > second ? first / second : second / first;
}

void main() {
  for (final type in ThemeType.values) {
    test('$type 状态文字和危险按钮达到 4.5:1 对比度', () {
      final theme = MaterialPalette.create(type);
      final scheme = theme.materialColors;
      final roles = {
        'error': scheme.error,
        'success': theme.successColor,
        'warning': theme.warningColor,
      };
      expect(roles.values.toSet(), hasLength(3));
      expect(theme.taskSuccessIndicatorColor, theme.successColor);
      expect(theme.permissionWarningColor, theme.warningColor);
      for (final role in roles.entries) {
        for (final surface in {
          theme.primary,
          theme.secondary,
          theme.tertiary,
          theme.popupSurfaceColor,
          scheme.surfaceContainer,
          scheme.surfaceContainerHigh,
        }) {
          expect(
            _contrast(role.value, surface),
            greaterThanOrEqualTo(4.5),
            reason: '${role.key} on $surface',
          );
        }
      }
      expect(
        _contrast(scheme.onError, scheme.error),
        greaterThanOrEqualTo(4.5),
      );
    });
  }
}
