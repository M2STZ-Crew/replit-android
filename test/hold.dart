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
