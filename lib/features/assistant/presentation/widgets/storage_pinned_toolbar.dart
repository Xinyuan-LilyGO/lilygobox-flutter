import 'package:flutter/rendering.dart'
    show RenderProxyBox, RenderAbstractViewport;
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/definition.dart';
import '../../../../core/widgets/dialog_style.dart';

/// 回收站与长期记忆共用搜索工具栏，背景仅覆盖卡片宽度。
class StoragePinnedToolbar extends StatelessWidget {
  const StoragePinnedToolbar({
    super.key,
    required this.theme,
    required this.child,
  });
  final AppTheme theme;
  final Widget child;

  @override
  Widget build(BuildContext context) => PinnedHeaderSliver(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: ColoredBox(
        color: AppDialogStyle.backgroundColor(theme),
        child: Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 8),
          child: _ToolbarVisibility(child: child),
        ),
      ),
    ),
  );
}

/// 吸顶后输入框已在视口内，光标请求不应让列表滚回搜索栏的原始位置。
class _ToolbarVisibility extends SingleChildRenderObjectWidget {
  const _ToolbarVisibility({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderToolbarVisibility();
}

class _RenderToolbarVisibility extends RenderProxyBox {
  @override
  void showOnScreen({
    RenderObject? descendant,
    Rect? rect,
    Duration duration = Duration.zero,
    Curve curve = Curves.ease,
  }) {
    final viewport = RenderAbstractViewport.of(this);
    final top = localToGlobal(Offset.zero, ancestor: viewport).dy;
    if (top >= 0 && top + size.height <= viewport.paintBounds.height) return;
    super.showOnScreen(
      descendant: descendant,
      rect: rect,
      duration: duration,
      curve: curve,
    );
  }
}
