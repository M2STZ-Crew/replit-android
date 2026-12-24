import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_icons.dart';

/// The arrow for a turn-by-turn maneuver (PRD v12 §4.9.3, "visual arrow"):
/// straight, bear, turn, sharp turn, U-turn or roundabout, left or right.
///
/// From the app's one icon family, as Figma's Maneuver banner draws it. The
/// family's roundabouts leave only to the left or the right, so those are
/// drawn here, in the same line, with the arrow at the exit's own angle.
/// Decorative — the instruction beside it says the same in words.
class ManeuverArrow extends StatelessWidget {
  const ManeuverArrow({
    super.key,
    required this.type,
    this.modifier,
    this.size = 44,
    this.color = Colors.white,
  });

  final String type;
  final String? modifier;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final roundabout =
        (type.contains('roundabout') || type.contains('rotary')) &&
        modifier != 'uturn';
    final Widget child = switch (type) {
      'arrive' => Icon(AppIcons.flag, size: size * 0.8, color: color),
      'depart' => Icon(AppIcons.navigation, size: size * 0.8, color: color),
      _ when roundabout => CustomPaint(
        size: Size.square(size),
        painter: _RoundaboutPainter(angle: turnAngle(modifier), color: color),
      ),
      _ => Icon(turnIcon(modifier), size: size, color: color),
    };
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: Center(child: child),
      ),
    );
  }

  /// The arrow for a turn, by the provider's word for it. A U-turn goes round
  /// to the left: traffic keeps right here.
  static IconData turnIcon(String? modifier) => switch (modifier) {
    'slight left' => AppIcons.turnSlightLeft,
    'left' => AppIcons.turnLeft,
    'sharp left' => AppIcons.turnSharpLeft,
    'slight right' => AppIcons.turnSlightRight,
    'right' => AppIcons.turnRight,
    'sharp right' => AppIcons.turnSharpRight,
    'uturn' => AppIcons.uTurnLeft,
    _ => AppIcons.straight,
  };

  /// Degrees clockwise from straight ahead: right is positive.
  static double turnAngle(String? modifier) => switch (modifier) {
    'slight right' => 40,
    'right' => 90,
    'sharp right' => 135,
    'slight left' => -40,
    'left' => -90,
    'sharp left' => -135,
    _ => 0,
  };
}

/// Up into the ring and out of it at [angle], in the icon family's line (2 px
/// at 24) with its open arrowhead.
class _RoundaboutPainter extends CustomPainter {
  _RoundaboutPainter({required this.angle, required this.color});

  final double angle;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s / 12
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final centre = Offset(s * 0.5, s * 0.5);
    final radius = s * 0.2;
    canvas
      ..drawCircle(centre, radius, stroke)
      ..drawLine(Offset(s * 0.5, s * 0.95), centre + Offset(0, radius), stroke);
    final rad = angle * math.pi / 180;
    Offset out(double far) =>
        centre + Offset(math.sin(rad), -math.cos(rad)) * far;
    final tip = out(s * 0.45);
    canvas.drawLine(out(radius), tip, stroke);
    for (final side in const [-math.pi / 4, math.pi / 4]) {
      final a = rad + math.pi + side;
      canvas.drawLine(
        tip,
        tip + Offset(math.sin(a), -math.cos(a)) * (s * 0.16),
        stroke,
      );
    }
  }

  @override
  bool shouldRepaint(_RoundaboutPainter old) =>
      old.angle != angle || old.color != color;
}
