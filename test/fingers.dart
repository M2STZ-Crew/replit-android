import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

/// The middle of the screen the tests with fingers have, 400 by 800.
const middle = Offset(200, 400);

/// Fingers on the glass, as a phone reports them: a touch every 8 ms.
class Hand {
  Hand(this.tester, {this.meanwhile});

  final WidgetTester tester;

  /// What else goes on as time passes: the GPS, say.
  final void Function(Duration at)? meanwhile;

  Duration at = Duration.zero;
  final Map<int, TestPointer> fingers = {};
  static int _next = 1;

  Future<void> wait([int ms = 8]) async {
    at += Duration(milliseconds: ms);
    meanwhile?.call(at);
    await tester.pump(Duration(milliseconds: ms));
  }

  Future<void> down(int finger, Offset where) => tester.sendEventToBinding(
    (fingers[finger] = TestPointer(_next++)).down(where, timeStamp: at),
  );

  Future<void> move(int finger, Offset where) =>
      tester.sendEventToBinding(fingers[finger]!.move(where, timeStamp: at));

  Future<void> up(int finger) =>
      tester.sendEventToBinding(fingers[finger]!.up(timeStamp: at));
}

Offset around(double radius, double degrees) =>
    middle + Offset.fromDirection(degrees * math.pi / 180, radius);

/// Two fingers across from each other: [from] to [to] pixels from the middle,
/// turning [turn] degrees on the way, in [steps] touches.
Future<Hand> pinch(
  WidgetTester tester, {
  required double from,
  required double to,
  double turn = 0,
  double angle = 40,
  int steps = 12,
  Hand? hand,
}) async {
  final h = hand ?? Hand(tester);
  await h.down(1, around(from, angle));
  await h.down(2, around(from, angle + 180));
  for (var i = 1; i <= steps; i++) {
    final t = i / steps;
    final radius = from + (to - from) * t;
    await h.wait();
    await h.move(1, around(radius, angle + turn * t));
    await h.move(2, around(radius, angle + 180 + turn * t));
  }
  return h;
}
