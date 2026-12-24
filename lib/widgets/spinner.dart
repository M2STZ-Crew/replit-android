import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'motion.dart';

/// Work under way, for nobody knows how long (Figma Spinner, 380:2): a coral
/// arc 252° long on a faint ring, turning once every 900 ms.
///
/// It always stands beside words. When the phone asks for no animations it
/// stays still, and the words carry the state. Where the words are not on
/// screen (a photo still loading), [label] gives them to a screen reader.
class Spinner extends StatefulWidget {
  const Spinner({super.key, this.size = 20, this.color, this.label});

  final double size;

  /// The arc: brand coral, unless it stands on a button.
  final Color? color;

  final String? label;

  @override
  State<Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<Spinner> with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.of(context).reduced) {
      _turn
        ..stop()
        ..value = 0;
    } else if (!_turn.isAnimating) {
      _turn.repeat();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ring = RepaintBoundary(
      child: RotationTransition(
        turns: _turn,
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _ArcPainter(
            track: context.pal.spinnerTrack,
            arc: widget.color ?? AppColors.gradientStart,
          ),
        ),
      ),
    );
    final label = widget.label;
    return label == null
        ? ExcludeSemantics(child: ring)
        : Semantics(label: label, child: ring);
  }
}

class _ArcPainter extends CustomPainter {
  const _ArcPainter({required this.track, required this.arc});

  final Color track;
  final Color arc;

  @override
  void paint(Canvas canvas, Size size) {
    // 2.2 px of a 20 px ring, inside the box.
    final width = size.shortestSide * 0.11;
    final ring = (Offset.zero & size).deflate(width / 2);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    canvas
      ..drawOval(ring, pen..color = track)
      ..drawArc(
        ring,
        -math.pi / 2,
        252 * math.pi / 180,
        false,
        pen..color = arc,
      );
  }

  @override
  bool shouldRepaint(_ArcPainter old) => old.track != track || old.arc != arc;
}
