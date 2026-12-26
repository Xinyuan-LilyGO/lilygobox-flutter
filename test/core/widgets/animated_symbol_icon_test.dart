/*
 * @Description: 验证 AnimatedSymbolIcon 按 MD3 规则在 fill 0 与 1 之间平滑过渡并响应减少动画。
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/core/widgets/animated_symbol_icon.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('transitions fill between 0 and 1 on selection change', (
    tester,
  ) async {
    Future<void> pump({
      required bool filled,
      bool disableAnimations = false,
    }) => tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: AnimatedSymbolIcon(Symbols.info_rounded, filled: filled),
        ),
      ),
    );

    await pump(filled: false);
    expect(tester.widget<Icon>(find.byType(Icon)).fill, 0);

    await pump(filled: true);
    await tester.pump(const Duration(milliseconds: 90));
    final mid = tester.widget<Icon>(find.byType(Icon)).fill!;
    expect(mid, greaterThan(0));
    expect(mid, lessThan(1));

    await tester.pumpAndSettle();
    expect(tester.widget<Icon>(find.byType(Icon)).fill, 1);

    await pump(filled: false, disableAnimations: true);
    await tester.pump();
    expect(tester.widget<Icon>(find.byType(Icon)).fill, 0);
  });
}
