import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Text that never breaks a word. It wraps between its words like any other;
/// where one word alone is wider than the box (a longer language, larger
/// text, a narrow phone), all of it is drawn just small enough for that
/// word. Left to itself, Flutter writes "Acknowledge" over "d".
class WholeWords extends SingleChildRenderObjectWidget {
  const WholeWords({super.key, required Text super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderWholeWords();
}

class _RenderWholeWords extends RenderBox
    with RenderObjectWithChildMixin<RenderBox> {
  double _scale = 1;

  /// The width the text is laid out in to be drawn in [width]: at least its
  /// longest word's.
  double _wide(double width) => math.max(
    width,
    child!.getMinIntrinsicWidth(double.infinity).ceilToDouble(),
  );

  double _scaleFor(double width) =>
      width > 0 && width.isFinite ? width / _wide(width) : 1;

  BoxConstraints _inner(BoxConstraints box, double scale) => BoxConstraints(
    minWidth: math.min(box.minWidth / scale, _wide(box.maxWidth)),
    maxWidth: _wide(box.maxWidth),
  );

  @override
  void performLayout() {
    _scale = _scaleFor(constraints.maxWidth);
    child!.layout(_inner(constraints, _scale), parentUsesSize: true);
    size = constraints.constrain(child!.size * _scale);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final scale = _scaleFor(constraints.maxWidth);
    return constraints.constrain(
      child!.getDryLayout(_inner(constraints, scale)) * scale,
    );
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      child!.getMinIntrinsicWidth(double.infinity);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      child!.getMaxIntrinsicWidth(double.infinity);

  @override
  double computeMinIntrinsicHeight(double width) =>
      child!.getMinIntrinsicHeight(_wide(width)) * _scaleFor(width);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      child!.getMaxIntrinsicHeight(_wide(width)) * _scaleFor(width);

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) {
    final at = child!.getDistanceToActualBaseline(baseline);
    return at == null ? null : at * _scale;
  }

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) {
    final scale = _scaleFor(constraints.maxWidth);
    final at = child!.getDryBaseline(_inner(constraints, scale), baseline);
    return at == null ? null : at * scale;
  }

  Matrix4 get _transform => Matrix4.diagonal3Values(_scale, _scale, 1);

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_scale == 1) {
      layer = null;
      context.paintChild(child!, offset);
      return;
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      (context, offset) => context.paintChild(child!, offset),
      oldLayer: layer as TransformLayer?,
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.multiply(_transform);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintTransform(
        transform: _transform,
        position: position,
        hitTest: (result, position) =>
            child!.hitTest(result, position: position),
      );
}
