import 'package:flutter_test/flutter_test.dart';
import 'package:lilygobox/features/devices/presentation/widgets/device_product_image.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('only T-Display-P4 v1.0 displays the product image', (
    tester,
  ) async {
    for (final model in [
      'T-Display-P4 v1.0',
      'T-Display-P4 v2.0',
      'T-Display-P4 v1.1',
      'T-Display-P4',
      'T-Display-P4-Air v1.0',
      'T-Glasses-P4 v1.0',
      null,
    ]) {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: DeviceProductImage(
              model: model,
              placeholderColor: Colors.grey,
              size: 112,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final supported = model == 'T-Display-P4 v1.0';
      expect(find.byType(Image), supported ? findsOneWidget : findsNothing);
      expect(
        find.byIcon(Symbols.blur_on),
        supported ? findsNothing : findsOneWidget,
      );
      if (supported) {
        final image = tester.widget<Image>(find.byType(Image));
        expect(
          (image.image as AssetImage).assetName,
          'assets/images/devices/t_display_p4.webp',
        );
      }
      expect(tester.takeException(), isNull);
    }
  });
}
