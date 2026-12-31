import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:replit/theme.dart';
import 'package:replit/widgets/design.dart';
import 'package:replit/widgets/map_cards.dart';
import 'package:replit/widgets/map_tiles.dart';

import 'real_font.dart';

/// The head of the citizen map's sheet: its handle, and who the map is by.
/// Up to v2.0.15 the credit ran into the handle on a 360 px phone, and with
/// larger text on every phone.
void main() {
  setUpAll(loadAppFont);

  const mapbox = ['© Mapbox', '© OpenStreetMap'];
  const whole = '© Mapbox © OpenStreetMap';

  Future<void> open(
    WidgetTester tester,
    double width, {
    double text = 1,
    List<String> credits = mapbox,
  }) async {
    tester.view.physicalSize = Size(width, 700);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: CreditedHandle(credits: credits),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  }

  Rect handle(WidgetTester tester) => tester.getRect(find.byType(SheetHandle));

  for (final text in [1.0, 1.15, 1.3, 1.5, 2.0]) {
    testWidgets('the credit never meets the handle, at ${text}x', (
      tester,
    ) async {
      for (var width = 320.0; width <= 430; width += 5) {
        await open(tester, width, text: text);
        final grip = handle(tester);
        expect(grip.center.dx, moreOrLessEquals(width / 2, epsilon: 0.01));
        final names = find.byType(Text);
        // All of it, whichever way it stands.
        expect(
          tester.widgetList<Text>(names).map((name) => name.data).join(' '),
          whole,
        );
        for (final name in names.evaluate()) {
          final at = tester.getRect(find.byWidget(name.widget));
          final reason = '${(name.widget as Text).data} on $width';
          expect(at.left, greaterThanOrEqualTo(24 - 0.01), reason: reason);
          expect(
            at.right,
            lessThanOrEqualTo(width - 24 + 0.01),
            reason: reason,
          );
          expect(
            at.right <= grip.left - CreditedHandle.gap + 0.01 ||
                at.left >= grip.right + CreditedHandle.gap - 0.01,
            isTrue,
            reason: reason,
          );
          // On one line, and in the size it was asked for.
          expect(at.height, lessThan(9 * text * 1.5), reason: reason);
          if (text <= 1.3 && width >= 360) {
            final drawn = tester.getSize(find.byWidget(name.widget));
            expect(at.height, moreOrLessEquals(drawn.height), reason: reason);
          }
        }
      }
    });
  }

  testWidgets('in Figma’s frame it stands on the right, on one line', (
    tester,
  ) async {
    await open(tester, 402);
    final credit = tester.getRect(find.text(whole));
    expect(credit.right, moreOrLessEquals(402 - 24));
    expect(credit.center.dy, handle(tester).center.dy);
  });

  testWidgets('on a 360 px phone a name stands at either end', (tester) async {
    await open(tester, 360);
    expect(tester.getRect(find.text(mapbox.first)).left, 24);
    expect(
      tester.getRect(find.text(mapbox.last)).right,
      moreOrLessEquals(360 - 24),
    );
    for (final name in mapbox) {
      expect(
        tester.getRect(find.text(name)).center.dy,
        handle(tester).center.dy,
      );
    }
  });

  testWidgets('one name alone stays on the right', (tester) async {
    await open(tester, 320, text: 1.3, credits: const ['© OpenStreetMap']);
    expect(
      tester.getRect(find.text('© OpenStreetMap')).right,
      moreOrLessEquals(320 - 24),
    );
  });

  test('the names are the credit', () {
    expect(MapTiles.credits.join(' '), MapTiles.credit);
    expect(MapTiles.credits, contains('© OpenStreetMap'));
  });
}
