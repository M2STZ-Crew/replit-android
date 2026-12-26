import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'motion.dart';

/// The SOS button's beat (v2.0.9; 25 Dec 2026: "the SOS button (navigation)
/// pulsing is faster and make it really obvious (and if they are on the SOS
/// button page the whole circle SOS button pulse too").
///
/// A beat takes 1.2 seconds, three times as fast as the ring that breathed
/// before it. The button swells and settles in the first half second, and two
/// waves leave its edge, half a beat apart. Slower than the three flashes a
/// second that can harm someone.
///
/// The pill in the bar and the dial on the SOS page beat as one, and a change
/// of page does not break the beat: both read the time of the frame itself.
///
/// [builder] draws with the place in the beat, from 0 to 1. It holds still, at
/// 0, while [beating] is false, on a page that is not in front, and when the
/// phone is set to remove animations.
class SosBeat extends StatefulWidget {
  const SosBeat({super.key, required this.builder, this.beating = true});

  final Widget Function(BuildContext context, ValueListenable<double> beat)
  builder;
  final bool beating;

  static const Duration period = Duration(milliseconds: 1200);

  /// Where the beat is in the frame being drawn.
  static double get now {
    final at = SchedulerBinding.instance.currentFrameTimeStamp.inMicroseconds;
    return (at % period.inMicroseconds) / period.inMicroseconds;
  }

  /// How far the button has swelled at [t] of a beat: up by 0.18, down by
  /// 0.4, then at rest.
  static double swell(double t) {
    if (t < 0.18) return Curves.easeOut.transform(t / 0.18);
    if (t < 0.40) return 1 - Curves.easeInOut.transform((t - 0.18) / 0.22);
    return 0;
  }

  @override
  State<SosBeat> createState() => _SosBeatState();
}

class _SosBeatState extends State<SosBeat> with SingleTickerProviderStateMixin {
  final ValueNotifier<double> _beat = ValueNotifier(0);
  late final Ticker _ticker = createTicker((_) => _beat.value = SosBeat.now);

  void _follow() {
    final beats = widget.beating && !Motion.of(context).reduced;
    if (beats == _ticker.isActive) return;
    if (beats) {
      _ticker.start();
    } else {
      _ticker.stop();
      _beat.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(SosBeat old) {
    super.didUpdateWidget(old);
    _follow();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _beat);
}

/// [child] swelling with the beat, by [by] of its size.
class SosSwell extends StatelessWidget {
  const SosSwell({
    super.key,
    required this.beat,
    required this.by,
    required this.child,
  });

  final ValueListenable<double> beat;
  final double by;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: beat,
    builder: (context, t, child) =>
        Transform.scale(scale: 1 + by * SosBeat.swell(t), child: child),
    child: child,
  );
}

/// The two waves that leave the button with each beat: rings of its own shape,
/// from [near] to [far] px outside its edge, thinner and fainter as they go.
class SosWaves extends CustomPainter {
  SosWaves({
    required this.beat,
    required this.color,
    this.near = 0,
    required this.far,
    this.radius,
    this.under,
    this.still = false,
  }) : super(repaint: beat);

  final ValueListenable<double> beat;
  final Color color;
  final double near;
  final double far;

  /// The corners of the button; null when it is round.
  final double? radius;

  /// How far below the button's edge the words begin: the waves fade out
  /// before they get there. Null when there are none.
  final double? under;

  /// With animations removed: one ring, a little outside the button.
  final bool still;

  /// A wave that left [t] of a beat ago: how far out it is (0 to 1), how
  /// strong and how thick.
  static ({double out, double strength, double width}) wave(double t) {
    final out = Curves.easeOut.transform(t);
    return (out: out, strength: 0.85 * (1 - t), width: 3 - 2 * t);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final words = under == null ? null : size.height + under!;
    void ring(double out, double strength, double width) {
      final ink = color.withValues(alpha: strength);
      final pen = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width;
      if (words == null) {
        pen.color = ink;
      } else {
        pen.shader = ui.Gradient.linear(
          Offset(0, words - 20),
          Offset(0, words - 2),
          [ink, color.withValues(alpha: 0)],
        );
      }
      final edge = (Offset.zero & size).inflate(out);
      final corners = radius;
      if (corners == null) {
        canvas.drawOval(edge, pen);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(edge, Radius.circular(corners + out)),
          pen,
        );
      }
    }

    if (still) return ring(near + 4, 0.55, 1.5);
    for (final behind in const [0.0, 0.5]) {
      final w = wave((beat.value + behind) % 1);
      ring(near + (far - near) * w.out, w.strength, w.width);
    }
  }

  @override
  bool shouldRepaint(SosWaves old) =>
      old.beat != beat ||
      old.color != color ||
      old.near != near ||
      old.far != far ||
      old.radius != radius ||
      old.under != under ||
      old.still != still;
}
