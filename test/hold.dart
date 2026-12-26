import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:replit/widgets/hold_button.dart';

/// Holds a [HoldButton] for as long as it asks, or for [how] long, and lets
/// go of it.
Future<void> holdOn(WidgetTester tester, Finder button, {Duration? how}) async {
  final thumb = await tester.startGesture(tester.getCenter(button));
  await tester.pump();
  await tester.pump(HoldArea.rests);
  await tester.pump(
    (how ?? HoldButton.hold + const Duration(milliseconds: 20)) -
        HoldArea.rests,
  );
  await thumb.up();
  await tester.pump();
}

/// A finger that starts on [from] and moves by [by], a few px at a time, as a
/// phone sees it: there a scroll begins after 8 px, not after the 18 of a
/// test that does not say so.
Future<TestGesture> scrollFrom(
  WidgetTester tester,
  Finder from, {
  required Offset by,
}) async {
  tester.view.gestureSettings = GestureSettings(
    physicalTouchSlop: 8 * tester.view.devicePixelRatio,
  );
  addTearDown(tester.view.resetGestureSettings);
  await tester.pump();
  final finger = await tester.startGesture(tester.getCenter(from));
  const steps = 20;
  for (var i = 0; i < steps; i++) {
    await finger.moveBy(by / steps.toDouble());
    await tester.pump(const Duration(milliseconds: 8));
  }
  return finger;
}
