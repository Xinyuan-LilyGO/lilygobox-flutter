import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/menu_item_surface.dart';
import '../../domain/model_brand.dart';

class ModelBrandIcon extends StatelessWidget {
  const ModelBrandIcon({super.key, required this.model, this.menuHoverColor});

  final String? model;
  final Color? menuHoverColor;

  @override
  Widget build(BuildContext context) {
    final brand = modelBrandForId(model);
    const size = 16.0;
    if (brand == null) {
      return Icon(Symbols.blur_on, size: size, fill: 0);
    }
    final artworkSize = brand == 'openai' ? 14.0 : size;
    final color = switch (brand) {
      'deepseek' || 'gemini'
          when menuHoverColor != null && MenuItemSurface.isHoveredOf(context) =>
        menuHoverColor,
      'deepseek' || 'gemini' => null,
      _ =>
        IconTheme.of(context).color ?? Theme.of(context).colorScheme.onSurface,
    };
    return SizedBox.square(
      dimension: size,
      child: Center(
        child: SvgPicture.asset(
          'assets/images/model_brands/$brand.svg',
          key: ValueKey('ai-model-brand-$brand'),
          width: artworkSize,
          height: artworkSize,
          colorFilter: color == null
              ? null
              : ColorFilter.mode(color, BlendMode.srcIn),
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}
