import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show precisionErrorTolerance;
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
    super.style,
    super.textAlign,
    super.textScaler,
    super.strutStyle,
  }) : super.rich();

  @override
  Widget build(BuildContext context) {
    final registrar = SelectionContainer.maybeOf(context);
    if (registrar == null) return super.build(context);
    final defaults = DefaultTextStyle.of(context);
    final selectionStyle = DefaultSelectionStyle.of(context);
    var effectiveStyle = defaults.style.merge(style);
    if (MediaQuery.boldTextOf(context)) {
      effectiveStyle = effectiveStyle.copyWith(fontWeight: FontWeight.bold);
    }
    final lineHeight = MediaQuery.maybeLineHeightScaleFactorOverrideOf(context);
    final spacing = TextStyle(
      height: lineHeight,
      letterSpacing: MediaQuery.maybeLetterSpacingOverrideOf(context),
      wordSpacing: MediaQuery.maybeWordSpacingOverrideOf(context),
    );
    final span = textSpan;
    final root = TextSpan(
      text: data,
      style: effectiveStyle,
      children: span == null ? null : [span],
    );
    Widget paragraph(BuildContext context) => _LineSelectionRichText(
      text: spacing == const TextStyle() ? root : _applySpacing(root, spacing),
      strutStyle: strutStyle?.merge(StrutStyle(height: lineHeight)),
      textAlign: textAlign ?? defaults.textAlign ?? TextAlign.start,
      textWidthBasis: defaults.textWidthBasis,
      maxLines: defaults.maxLines,
      overflow: effectiveStyle.overflow ?? defaults.overflow,
      softWrap: softWrap ?? defaults.softWrap,
      textScaler: textScaler ?? MediaQuery.textScalerOf(context),
      selectionRegistrar: SelectionContainer.maybeOf(context),
      selectionColor:
          selectionStyle.selectionColor ?? DefaultSelectionStyle.defaultColor,
      textHeightBehavior:
          defaults.textHeightBehavior ??
          DefaultTextHeightBehavior.maybeOf(context),
    );
    final hasInlineWidget =
        span != null && !span.visitChildren((part) => part is TextSpan);
    return MouseRegion(
      cursor: selectionStyle.mouseCursor ?? SystemMouseCursors.text,
      child: hasInlineWidget
          ? _InlineSelectionGroup(builder: paragraph)
          : paragraph(context),
    );
  }
}

// A WidgetSpan and the text on either side form one selectable paragraph.
// Order its fragments by their first line, not by their union: wrapped text
// after a chip can have a union that reaches left of the chip.
class _InlineSelectionGroup extends StatefulWidget {
  const _InlineSelectionGroup({required this.builder});

  final WidgetBuilder builder;

  @override
  State<_InlineSelectionGroup> createState() => _InlineSelectionGroupState();
}

class _InlineSelectionGroupState extends State<_InlineSelectionGroup> {
  final _delegate = _InlineSelectionDelegate();

  @override
  void dispose() {
    _delegate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SelectionContainer(
    delegate: _delegate,
    child: Builder(builder: widget.builder),
  );
}

class _InlineSelectionDelegate extends StaticSelectionContainerDelegate {
  @override
  SelectionResult handleSelectParagraph(SelectParagraphSelectionEvent event) {
    // A paragraph selection in a chip includes its surrounding text, and vice
    // versa. Leave selections outside the paragraph to the normal delegate.
    final inside = selectables.any((selectable) {
      final transform = selectable.getTransformTo(null);
      return selectable.boundingBoxes.any(
        (box) => MatrixUtils.transformRect(
          transform,
          box,
        ).contains(event.globalPosition),
      );
    });
    if (!inside && !event.absorb) return super.handleSelectParagraph(event);
    handleSelectAll(const SelectAllSelectionEvent());
    return event.absorb ? SelectionResult.next : SelectionResult.end;
  }

  @override
  Comparator<Selectable> get compareOrder => (a, b) {
    final first = MatrixUtils.transformRect(
      a.getTransformTo(null),
      a.boundingBoxes.first,
    );
    final second = MatrixUtils.transformRect(
      b.getTransformTo(null),
      b.boundingBoxes.first,
    );
    // As in Flutter's selectable Text, allow for differently sized glyphs and
    // the small vertical offset of a centered inline widget on the same line.
    const tolerance = 3.0;
    final top = first.top - second.top;
    final bottom = first.bottom - second.bottom;
    final overlaps =
        (top < tolerance && bottom > -tolerance) ||
        (top > -tolerance && bottom < tolerance);
    if (!overlaps) {
      return top.abs() > tolerance ? top.compareTo(0) : bottom.compareTo(0);
    }
    final left = first.left - second.left;
    if (left.abs() > precisionErrorTolerance) return left.compareTo(0);
    return second.right.compareTo(first.right);
  };
}

// Match Text's spacing overrides on nested styles without replacing WidgetSpan
// children (their own Text reads the inherited MediaQuery).
TextSpan _applySpacing(TextSpan span, TextStyle spacing) => TextSpan(
  text: span.text,
  style: span.style?.merge(spacing) ?? spacing,
  children: span.children?.map((child) {
    return child is TextSpan && child.runtimeType == TextSpan
        ? _applySpacing(child, spacing)
        : child;
  }).toList(),
  recognizer: span.recognizer,
  mouseCursor: span.mouseCursor,
  onEnter: span.onEnter,
  onExit: span.onExit,
  semanticsLabel: span.semanticsLabel,
  semanticsIdentifier: span.semanticsIdentifier,
  locale: span.locale,
  spellOut: span.spellOut,
);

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
