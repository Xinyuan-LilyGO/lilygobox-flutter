import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

/// Shared product artwork for device identity cards.
class DeviceProductImage extends StatelessWidget {
  const DeviceProductImage({
    super.key,
    required this.model,
    required this.placeholderColor,
    required this.size,
  });

  final String? model;
  final Color placeholderColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      // model is the complete LanDevice.modelLabel, including hardware version.
      child: model == 'T-Display-P4 v1.0'
          ? Image.asset(
              'assets/images/devices/t_display_p4.webp',
              fit: BoxFit.contain,
              excludeFromSemantics: true,
            )
          : Center(
              child: Icon(Symbols.blur_on, size: 80, color: placeholderColor),
            ),
    );
  }
}
