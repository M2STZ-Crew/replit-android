import 'package:flutter/material.dart';

import 'app_icons.dart';

/// An icon of the app's family ([AppIcons]).
///
/// Figma draws six of them as 2 px round strokes at every size, because an
/// outline reads faster than a filled shape when it is small: check, close,
/// plus, minus and the two chevrons (378:135, Icon). A font glyph thins out as
/// it shrinks, so those six are drawn here; the rest are the font's own.
///
/// It is an [Icon], so an icon theme, a finder and a screen reader see no
/// difference. Use it wherever one of the six is drawn, and in any widget
/// that takes its icon as a value.
class AppIcon extends Icon {
  const AppIcon(
    super.icon, {
    super.key,
    super.size,
    super.color,
    super.semanticLabel,
  });

  /// The strokes of the six on Figma's 24 px grid, each as the points it
  /// joins; null for an icon the font draws.
  static List<List<Offset>>? strokesOf(IconData? icon) => switch (icon) {
    AppIcons.check => const [
      [Offset(5, 12.5), Offset(9.5, 17), Offset(19, 7.5)],
    ],
    AppIcons.close => const [
      [Offset(6, 6), Offset(18, 18)],
      [Offset(18, 6), Offset(6, 18)],
    ],
    AppIcons.add => const [
      [Offset(12, 5), Offset(12, 19)],
      [Offset(5, 12), Offset(19, 12)],
    ],
    AppIcons.remove => const [
      [Offset(5, 12), Offset(19, 12)],
    ],
    AppIcons.chevronLeft => const [
      [Offset(15, 5), Offset(8, 12), Offset(15, 19)],
    ],
    AppIcons.chevronRight => const [
      [Offset(9, 5), Offset(16, 12), Offset(9, 19)],
    ],
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final strokes = strokesOf(icon);
    if (strokes == null) return super.build(context);
    // As Icon reads them.
    final theme = IconTheme.of(context);
    final side = size ?? theme.size ?? 24;
    final ink = color ?? theme.color ?? const Color(0xFF000000);
    final opacity = theme.opacity ?? 1;
    return Semantics(
      label: semanticLabel,
      child: ExcludeSemantics(
        child: CustomPaint(
          size: Size.square(side),
          painter: _StrokePainter(
            strokes,
            side,
            opacity == 1 ? ink : ink.withValues(alpha: ink.a * opacity),
          ),
        ),
      ),
    );
  }
}

class _StrokePainter extends CustomPainter {
  const _StrokePainter(this.strokes, this.side, this.color);

  final List<List<Offset>> strokes;
  final double side;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // A box that fills its icon (a disc, a button) does not stretch it: it
    // keeps its own size, in the middle, as a font glyph would.
    final k = side / 24;
    final at = size.center(Offset(-side / 2, -side / 2));
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final points in strokes) {
      canvas.drawPath(
        Path()..addPolygon([for (final p in points) at + p * k], false),
        pen,
      );
    }
  }

  @override
  bool shouldRepaint(_StrokePainter old) =>
      old.color != color ||
      old.side != side ||
      !identical(old.strokes, strokes);
}
