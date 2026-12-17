import 'package:flutter/painting.dart';

abstract final class AppCornerRadius {
  static const extraLargeCard = BorderRadius.all(Radius.circular(34));
  static const largeCard = BorderRadius.all(Radius.circular(28));
  static const standardDialog = largeCard;
  static const singleLineField = full;
  static const actionButton = full;
  static const sidebarNavigation = full;
  static const linearProgress = full;
  static const contextMenuRowHeight = 28.0;
  static const contextMenuPanelInset = 5.0;
  static final contextMenuRow = capsuleRadiusForHeight(contextMenuRowHeight);
  static final contextMenuPanel = outsetUniformRadius(
    contextMenuRow,
    contextMenuPanelInset,
  );
  static const canvasViewControlHeight = 24.0;
  static const canvasViewToolbarInset = 5.0;
  static final canvasViewControl = capsuleRadiusForHeight(
    canvasViewControlHeight,
  );
  static final canvasViewToolbar = outsetUniformRadius(
    canvasViewControl,
    canvasViewToolbarInset,
  );
  static const selectTriggerHeight = 32.0;
  static final selectTrigger = capsuleRadiusForHeight(selectTriggerHeight);
  static const selectRowHeight = 28.0;
  static const selectPanelInset = 5.0;
  static final selectRow = capsuleRadiusForHeight(selectRowHeight);
  static final selectPanel = outsetUniformRadius(selectRow, selectPanelInset);

  /// An equal inset and radius delta keep the inner and outer arcs concentric.
  static BorderRadius outsetUniformRadius(BorderRadius inner, double inset) =>
      BorderRadius.circular(inner.topLeft.x + inset);

  static const formControl = BorderRadius.all(Radius.circular(4));
  static const compactControl = BorderRadius.all(Radius.circular(8));
  static const desktopPanel = BorderRadius.all(Radius.circular(12));

  static const chatCodePanel = BorderRadius.all(Radius.circular(16));
  static const settingsPanel = BorderRadius.all(Radius.circular(16));
  static const mediumCard = BorderRadius.all(Radius.circular(22));
  static const chatThumbnail = desktopPanel;
  static BorderRadius chatInlineCodeForLineHeight(double singleLineHeight) =>
      capsuleRadiusForHeight(singleLineHeight);

  /// Full tracks the actual bounds; use [capsuleRadiusForHeight] when the
  /// radius should stay the same as the content grows.
  static const full = BorderRadius.all(Radius.circular(999));
}

/// A capsule radius based on a control's reference height. The same radius
/// can be retained when the control grows taller than that reference.
BorderRadius capsuleRadiusForHeight(double referenceHeight) =>
    BorderRadius.circular(referenceHeight / 2);
