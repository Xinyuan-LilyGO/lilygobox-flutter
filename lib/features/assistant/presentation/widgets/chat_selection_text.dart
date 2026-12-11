import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

// Keep using the outer SelectionArea for dragging and copying. Only the
// height of the painted selection rectangles is different.
class ChatSelectionText extends Text {
  const ChatSelectionText(
    super.data, {
    super.key,
    required super.style,
    super.softWrap,
  });

  const ChatSelectionText.rich(
    super.textSpan, {
    super.key,
    super.textAlign,
    super.textScaler,
    super.strutStyle,
  }) : super.rich();

  @override
  Widget build(BuildContext context) {
    final registrar = SelectionContainer.maybeOf(context);
    if (registrar == null) return super.build(context);
    final span = textSpan;
    // Rich Markdown keeps Flutter's accessibility overrides when enabled.
    if (span != null &&
        (MediaQuery.maybeLineHeightScaleFactorOverrideOf(context) != null ||
            MediaQuery.maybeLetterSpacingOverrideOf(context) != null ||
            MediaQuery.maybeWordSpacingOverrideOf(context) != null)) {
      return super.build(context);
    }
    final defaults = DefaultTextStyle.of(context);
    final selectionStyle = DefaultSelectionStyle.of(context);
    var effectiveStyle = defaults.style.merge(style);
    if (MediaQuery.boldTextOf(context)) {
      effectiveStyle = effectiveStyle.copyWith(fontWeight: FontWeight.bold);
    }
    effectiveStyle = effectiveStyle.copyWith(
      height: MediaQuery.maybeLineHeightScaleFactorOverrideOf(context),
      letterSpacing: MediaQuery.maybeLetterSpacingOverrideOf(context),
      wordSpacing: MediaQuery.maybeWordSpacingOverrideOf(context),
    );
    return MouseRegion(
      cursor: selectionStyle.mouseCursor ?? SystemMouseCursors.text,
      child: _LineSelectionRichText(
        text: TextSpan(
          text: data,
          style: effectiveStyle,
          children: span == null ? null : [span],
        ),
        strutStyle: strutStyle,
        textAlign: textAlign ?? defaults.textAlign ?? TextAlign.start,
        textWidthBasis: defaults.textWidthBasis,
        maxLines: defaults.maxLines,
        overflow: effectiveStyle.overflow ?? defaults.overflow,
        softWrap: softWrap ?? defaults.softWrap,
        textScaler: textScaler ?? MediaQuery.textScalerOf(context),
        selectionRegistrar: registrar,
        selectionColor:
            selectionStyle.selectionColor ?? DefaultSelectionStyle.defaultColor,
        textHeightBehavior:
            defaults.textHeightBehavior ??
            DefaultTextHeightBehavior.maybeOf(context),
      ),
    );
  }
}

class _LineSelectionRichText extends RichText {
  _LineSelectionRichText({
    required super.text,
    required super.textAlign,
    required super.strutStyle,
    required super.textWidthBasis,
    required super.maxLines,
    required super.overflow,
    required super.softWrap,
    required super.textScaler,
    required super.selectionRegistrar,
    required super.selectionColor,
    required super.textHeightBehavior,
  });

  @override
  RenderParagraph createRenderObject(BuildContext context) =>
      _LineSelectionParagraph(
        text,
        textDirection: Directionality.of(context),
        textAlign: textAlign,
        strutStyle: strutStyle,
        textWidthBasis: textWidthBasis,
        maxLines: maxLines,
        overflow: overflow,
        softWrap: softWrap,
        textScaler: textScaler,
        locale: Localizations.maybeLocaleOf(context),
        registrar: selectionRegistrar,
        selectionColor: selectionColor,
        textHeightBehavior: textHeightBehavior,
        devicePixelRatio:
            MediaQuery.maybeDevicePixelRatioOf(context) ??
            View.maybeOf(context)?.devicePixelRatio ??
            1,
      );
}

class _LineSelectionParagraph extends RenderParagraph {
  _LineSelectionParagraph(
    super.text, {
    required super.textDirection,
    required super.textAlign,
    required super.strutStyle,
    required super.textWidthBasis,
    required super.maxLines,
    required super.overflow,
    required super.softWrap,
    required super.textScaler,
    required super.locale,
    required super.registrar,
    required super.selectionColor,
    required super.textHeightBehavior,
    required super.devicePixelRatio,
  });

  bool _painting = false;

  @override
  void paint(PaintingContext context, Offset offset) {
    _painting = true;
    try {
      super.paint(context, offset);
    } finally {
      _painting = false;
    }
  }

  @override
  List<ui.TextBox> getBoxesForSelection(
    TextSelection selection, {
    ui.BoxHeightStyle? boxHeightStyle,
    ui.BoxWidthStyle boxWidthStyle = ui.BoxWidthStyle.tight,
  }) => super.getBoxesForSelection(
    selection,
    boxHeightStyle:
        boxHeightStyle ??
        (_painting ? ui.BoxHeightStyle.max : ui.BoxHeightStyle.tight),
    boxWidthStyle: boxWidthStyle,
  );
}
