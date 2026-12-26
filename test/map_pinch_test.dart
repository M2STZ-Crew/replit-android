import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:replit/theme.dart';
import 'package:replit/widgets/app_map.dart';
import 'package:replit/widgets/barangay_layer.dart';
import 'package:replit/widgets/map_flight.dart';
import 'package:replit/widgets/map_tiles.dart';
import 'package:replit/widgets/you_are_here.dart';

import 'asked_tiles.dart';
import 'fingers.dart';

/// v2.0.11. 26 Dec 2026, with a video of the citizen's map: "we need to check
/// the zooming in and zooming out because it bugs. please fix". Two fingers
/// let go of the map almost together, and all of it went gray until its page
/// was opened again.

const _home = LatLng(14.5995, 120.9842);

class _Opened {
  _Opened(this.map, this.follow, this.images);

  final MapController map;
  final MapFollow follow;
  final AskedTiles images;

  MapCamera get camera => map.camera;

  /// Where on the screen the home is.
  Offset get home => camera.latLngToScreenOffset(_home);
}

/// A map with the layers the app's own have, and nobody on it.
Future<_Opened> _open(
  WidgetTester tester, {
  double zoom = 15,
  void Function(MapEvent)? onEvent,
  VoidCallback? onHome,
}) async {
  tester.view
    ..physicalSize = const Size(400, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final map = MapController();
  final follow = MapFollow(
    positions: const Stream.empty(),
    headings: const Stream.empty(),
  );
  final images = AskedTiles();
  addTearDown(map.dispose);
  addTearDown(follow.dispose);
  const block = [
    LatLng(14.597, 120.981),
    LatLng(14.602, 120.981),
    LatLng(14.602, 120.988),
    LatLng(14.597, 120.988),
  ];
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: AppMap(
        controller: map,
        center: _home,
        zoom: zoom,
        follow: follow,
        onEvent: onEvent,
        children: [
          TileLayer(
            tileProvider: images,
            tileUpdateTransformer: MapFlight.tiles,
          ),
          PolygonLayer(
            polygons: [Polygon(points: block, color: Colors.red.withAlpha(60))],
          ),
          PolylineLayer(polylines: [Polyline(points: block, strokeWidth: 3)]),
          const CircleLayer(
            circles: [
              CircleMarker(point: _home, radius: 32, useRadiusInMeter: true),
            ],
          ),
          MarkerLayer(
            rotate: true,
            markers: [
              Marker(
                point: _home,
                child: onHome == null
                    ? const Icon(Icons.home)
                    : GestureDetector(
                        onTap: onHome,
                        child: const Icon(Icons.home),
                      ),
              ),
            ],
          ),
          YouAreHereLayer(follow: follow),
          MapLocationButtons(follow: follow),
        ],
      ),
    ),
  );
  await tester.pump();
  return _Opened(map, follow, images);
}

void _expectAMap(WidgetTester tester, _Opened on) {
  expect(tester.takeException(), isNull);
  final camera = on.camera;
  expect(camera.center.latitude.isFinite, isTrue, reason: 'latitude');
  expect(camera.center.longitude.isFinite, isTrue, reason: 'longitude');
  expect(camera.rotation.isFinite, isTrue, reason: 'rotation');
  expect(camera.zoom, inInclusiveRange(AppMap.farthest, AppMap.closest));
}

/// How far from north the map is, -180 to 180.
double _off(_Opened on) => (on.camera.rotation + 180) % 360 - 180;

void main() {
  testWidgets('both fingers let go of a quick pinch: the map is still there', (
    tester,
  ) async {
    final on = await _open(tester);
    final hand = await pinch(tester, from: 40, to: 170);
    // One finger leaves the glass a moment before the other, which is still
    // on its way: one more touch, and it is gone too.
    await hand.up(1);
    await hand.wait();
    await hand.move(2, around(181, 220));
    await hand.up(2);
    await tester.pumpAndSettle();

    _expectAMap(tester, on);
    expect(on.camera.zoom, closeTo(17.1, 0.2));
  });

  for (final (name, from, to) in [('in', 40.0, 170.0), ('out', 170.0, 40.0)]) {
    for (final late in [0, 1, 2, 5, 12]) {
      testWidgets('a quick pinch $name ends where the fingers leave it, the '
          'second one ${late * 8} ms later', (tester) async {
        final on = await _open(tester);
        final hand = await pinch(tester, from: from, to: to);
        final (home, zoom) = (on.home, on.camera.zoom);
        await hand.up(1);
        for (var i = 1; i <= late; i++) {
          await hand.wait();
          await hand.move(2, around(to + (to - from) / 12 * i, 220));
        }
        await hand.up(2);
        await tester.pumpAndSettle();

        _expectAMap(tester, on);
        // It slid 400 px on, a whole screen.
        expect((on.home - home).distance, lessThan(1));
        expect(on.camera.zoom, closeTo(zoom, 1e-6));
      });
    }
  }

  for (final (name, from, to) in [('in', 50.0, 150.0), ('out', 150.0, 50.0)]) {
    testWidgets('a slow pinch $name sets out from where the map is', (
      tester,
    ) async {
      final on = await _open(tester);
      final hand = Hand(tester);
      await hand.down(1, around(from, 40));
      await hand.down(2, around(from, 220));
      const steps = 240;
      var last = on.camera.zoom;
      var most = 0.0;
      for (var i = 1; i <= steps; i++) {
        final radius = from + (to - from) * i / steps;
        await hand.wait();
        await hand.move(1, around(radius, 40));
        await hand.move(2, around(radius, 220));
        // Less than half a pixel each. It leapt by half a level.
        final step = on.camera.zoom - last;
        expect(step * (to - from), greaterThanOrEqualTo(-1e-9));
        most = math.max(most, step.abs());
        last = on.camera.zoom;
        // The place between the fingers stays there.
        expect((on.home - middle).distance, lessThan(3));
      }
      expect(most, lessThan(0.02));
      // By as much as the fingers, less the wobble a tap may have.
      expect(last - 15, closeTo(math.log(to / from) / math.ln2, 0.12));
      // Back again, with the same fingers.
      for (var i = 1; i <= steps; i++) {
        final radius = to + (from - to) * i / steps;
        await hand.wait();
        await hand.move(1, around(radius, 40));
        await hand.move(2, around(radius, 220));
        expect((on.camera.zoom - last).abs(), lessThan(0.02));
        last = on.camera.zoom;
      }
      expect(last, closeTo(15, 0.12));
      await hand.up(1);
      await hand.up(2);
      await tester.pumpAndSettle();
      expect(on.camera.zoom, last);
      _expectAMap(tester, on);
    });
  }

  /// Half a second, and flutter_map took them for a long press.
  group('fingers that rest on the map first', () {
    testWidgets('zoom it', (tester) async {
      final on = await _open(tester);
      final hand = Hand(tester);
      for (final (from, to) in [(60.0, 120.0), (120.0, 60.0)]) {
        final before = on.camera.zoom;
        await hand.down(1, around(from, 40));
        await hand.wait(30);
        await hand.down(2, around(from, 220));
        await hand.wait(900);
        for (var i = 1; i <= 30; i++) {
          final radius = from + (to - from) * i / 30;
          await hand.move(1, around(radius, 40));
          await hand.move(2, around(radius, 220));
          await hand.wait();
        }
        expect(
          on.camera.zoom - before,
          closeTo(math.log(to / from) / math.ln2, 0.1),
        );
        await hand.up(2);
        await hand.up(1);
        await tester.pumpAndSettle();
      }
      _expectAMap(tester, on);
    });

    testWidgets('drag it', (tester) async {
      final on = await _open(tester);
      final events = <MapEvent>[];
      final hearing = on.map.mapEventStream.listen(events.add);
      on.follow.follow();
      final hand = Hand(tester);
      await hand.down(1, middle);
      await hand.wait(900);
      expect(events.last, isA<MapEventLongPress>());
      for (var i = 1; i <= 30; i++) {
        await hand.move(1, middle + Offset(0, 5.0 * i));
        await hand.wait();
      }
      expect(on.home.dy, closeTo(middle.dy + 150, 5));
      expect(on.follow.mode, FollowMode.free);
      await hand.up(1);
      await tester.pumpAndSettle();
      expect(on.home.dy, closeTo(middle.dy + 150, 5));
      expect(events.whereType<MapEventMoveStart>(), hasLength(1));
      expect(events.whereType<MapEventMoveEnd>(), hasLength(1));
      unawaited(hearing.cancel());

      // The next is any other.
      await tester.drag(find.byType(AppMap), const Offset(0, -150));
      await tester.pumpAndSettle();
      expect(on.home.dy, inInclusiveRange(395, 425));
    });

    testWidgets('zoom it, the one after a tap', (tester) async {
      final on = await _open(tester);
      final hand = Hand(tester);
      await hand.down(1, middle);
      await hand.wait(40);
      await hand.up(1);
      await hand.wait(80);
      await hand.down(1, middle);
      await hand.wait(900);
      // Down: closer.
      for (var i = 1; i <= 30; i++) {
        await hand.move(1, middle + Offset(0, 6.0 * i));
        await hand.wait();
      }
      expect(on.camera.zoom, closeTo(16.62, 0.02));
      expect((on.home - middle).distance, lessThan(0.01));
      await hand.up(1);
      await hand.wait(400);
      expect(on.camera.zoom, closeTo(16.62, 0.02));
    });

    testWidgets('leave it as it is, the one after a tap', (tester) async {
      final on = await _open(tester);
      final hand = Hand(tester);
      await hand.down(1, middle);
      await hand.wait(40);
      await hand.up(1);
      await hand.wait(80);
      await hand.down(1, middle);
      for (var i = 0; i < 60; i++) {
        await hand.wait(16);
        // It zoomed in by a level, with the finger still there.
        expect(on.camera.zoom, 15);
      }
      await hand.up(1);
      await hand.wait(800);
      expect(on.camera.zoom, 15);
      expect((on.home - middle).distance, lessThan(0.01));
    });
  });

  group('after a zoom with one finger', () {
    /// Tap, and off with the second touch at once.
    Future<(_Opened, Hand)> zoomed(WidgetTester tester) async {
      final on = await _open(tester);
      final hand = Hand(tester);
      await hand.down(1, middle);
      await hand.wait(40);
      await hand.up(1);
      await hand.wait(80);
      await hand.down(1, middle);
      for (var i = 1; i <= 20; i++) {
        await hand.wait();
        await hand.move(1, middle + Offset(0, 6.0 * i));
      }
      expect(on.camera.zoom, closeTo(16.02, 0.02));
      await hand.up(1);
      await hand.wait(2000);
      return (on, hand);
    }

    testWidgets('one tap does not zoom', (tester) async {
      final (on, hand) = await zoomed(tester);
      final zoom = on.camera.zoom;
      await hand.down(1, middle);
      await hand.wait(40);
      await hand.up(1);
      for (var i = 0; i < 40; i++) {
        await hand.wait(16);
        expect(on.camera.zoom, zoom);
      }
      // And two do.
      for (var i = 0; i < 2; i++) {
        await hand.down(1, middle);
        await hand.wait(40);
        await hand.up(1);
        await hand.wait(80);
      }
      await hand.wait(800);
      expect(on.camera.zoom, closeTo(zoom + 1, 1e-6));
    });

    for (final (where, at) in [
      ('there', middle),
      ('elsewhere', middle - const Offset(0, 200)),
    ]) {
      testWidgets('a finger that rests $where first drags the map', (
        tester,
      ) async {
        final (on, hand) = await zoomed(tester);
        final (home, zoom) = (on.home, on.camera.zoom);
        await hand.down(1, at);
        await hand.wait(900);
        for (var i = 1; i <= 30; i++) {
          await hand.move(1, at + Offset(0, 5.0 * i));
          await hand.wait();
        }
        expect(on.home.dy, closeTo(home.dy + 150, 5));
        expect(on.camera.zoom, zoom);
        await hand.up(1);
        await hand.wait(800);
        expect(on.home.dy, closeTo(home.dy + 150, 5));
        expect(on.camera.zoom, zoom);
      });
    }
  });

  testWidgets('a drag right after two taps is a drag', (tester) async {
    final on = await _open(tester);
    final hand = Hand(tester);
    for (var i = 0; i < 2; i++) {
      await hand.down(1, middle);
      await hand.wait(40);
      await hand.up(1);
      for (var t = 0; t < 16; t++) {
        await hand.wait(i == 0 ? 6 : 16);
      }
    }
    final zoom = on.camera.zoom;
    expect(zoom, closeTo(16, 1e-6));
    await hand.down(1, middle);
    for (var i = 1; i <= 30; i++) {
      await hand.wait();
      await hand.move(1, middle + Offset(0, 5.0 * i));
    }
    expect(on.camera.zoom, zoom);
    expect(on.home.dy, inInclusiveRange(middle.dy + 125, middle.dy + 151));
    await hand.up(1);
    await tester.pumpAndSettle();
    _expectAMap(tester, on);
  });

  testWidgets('a drag right after a tap elsewhere is a drag', (tester) async {
    final on = await _open(tester);
    final hand = Hand(tester);
    await hand.down(1, middle - const Offset(0, 250));
    await hand.wait(40);
    await hand.up(1);
    await hand.wait(100);
    await hand.down(1, middle);
    for (var i = 1; i <= 30; i++) {
      await hand.wait();
      await hand.move(1, middle + Offset(0, 5.0 * i));
    }
    expect(on.camera.zoom, 15);
    expect(on.home.dy, inInclusiveRange(middle.dy + 125, middle.dy + 151));
    await hand.up(1);
    await tester.pumpAndSettle();
    expect(on.camera.zoom, 15);
    _expectAMap(tester, on);
  });

  testWidgets('two taps zoom in where they are, four by two levels', (
    tester,
  ) async {
    final events = <MapEvent>[];
    final on = await _open(tester, onEvent: events.add);
    final hand = Hand(tester);
    const at = Offset(320, 180);
    final place = on.camera.screenOffsetToLatLng(at);
    var last = 15.0;
    Future<void> wait(int ms) async {
      for (var t = 0; t < ms; t += 8) {
        await hand.wait();
        expect(on.camera.zoom, greaterThanOrEqualTo(last));
        last = on.camera.zoom;
        // It went a way of its own to where the place is in the end.
        final there = on.camera.latLngToScreenOffset(place);
        expect((there - at).distance, lessThan(0.5));
      }
    }

    for (var i = 0; i < 2; i++) {
      await hand.down(1, at);
      await wait(40);
      await hand.up(1);
      await wait(80);
    }
    expect(on.camera.zoom, greaterThan(15.1));
    await wait(400);
    expect(on.camera.zoom, 16);
    expect(events.whereType<MapEventMoveStart>(), hasLength(1));
    expect(events.whereType<MapEventMoveEnd>(), hasLength(1));

    for (var i = 0; i < 4; i++) {
      await hand.down(1, at);
      await wait(24);
      await hand.up(1);
      await wait(32);
    }
    await wait(400);
    expect(on.camera.zoom, 18);
    expect(events.whereType<MapEventTap>(), isEmpty);
    _expectAMap(tester, on);
  });

  testWidgets('one tap is told, once it is clear that it is one', (
    tester,
  ) async {
    final taps = <MapEventTap>[];
    final on = await _open(
      tester,
      onEvent: (event) {
        if (event is MapEventTap) taps.add(event);
      },
    );
    final hand = Hand(tester);
    const at = Offset(120, 260);
    Future<void> tap(Offset at) async {
      await hand.down(1, at);
      await hand.wait(40);
      await hand.up(1);
    }

    await tap(at);
    await hand.wait(290);
    expect(taps, isEmpty);
    await hand.wait(20);
    expect(
      (on.camera.latLngToScreenOffset(taps.single.tapPosition) - at).distance,
      lessThan(0.5),
    );
    taps.clear();

    // Not the one a zoom with one finger begins with.
    await hand.wait(400);
    await tap(at);
    await hand.wait(80);
    await hand.down(1, at);
    for (var i = 1; i <= 40; i++) {
      await hand.wait();
      await hand.move(1, at + Offset(0, 2.0 * i));
    }
    await hand.up(1);
    await hand.wait(800);
    expect(taps, isEmpty);
    expect(on.camera.zoom, closeTo(15.62, 0.02));
  });

  testWidgets('taps on what lies on the map are not the map\'s', (
    tester,
  ) async {
    var home = 0;
    final events = <MapEvent>[];
    final on = await _open(tester, onHome: () => home++, onEvent: events.add);
    final hand = Hand(tester);
    for (var i = 0; i < 2; i++) {
      await hand.down(1, middle);
      await hand.wait(40);
      await hand.up(1);
      await hand.wait(80);
    }
    await hand.wait(800);
    expect(home, 2);
    expect(on.camera.zoom, 15);
    expect(events.whereType<MapEventTap>(), isEmpty);

    // A finger from there drags the map, right away too.
    await hand.down(1, middle);
    await hand.wait(40);
    await hand.up(1);
    await hand.wait(80);
    await hand.down(1, middle);
    for (var i = 1; i <= 30; i++) {
      await hand.wait();
      await hand.move(1, middle + Offset(0, 5.0 * i));
    }
    expect(on.camera.zoom, 15);
    expect(on.home.dy, inInclusiveRange(middle.dy + 125, middle.dy + 151));
    await hand.up(1);
    await tester.pumpAndSettle();
  });

  testWidgets('the second and the third of slow taps zoom', (tester) async {
    final on = await _open(tester);
    final hand = Hand(tester);
    for (final pause in [270, 100, 800]) {
      await hand.down(1, middle);
      await hand.wait(40);
      await hand.up(1);
      for (var t = 0; t < pause; t += 10) {
        await hand.wait(10);
      }
    }
    expect(on.camera.zoom, closeTo(16, 1e-6));
  });

  testWidgets('the map leaves under the fingers', (tester) async {
    await _open(tester);
    final hand = await pinch(tester, from: 60, to: 100);
    await tester.pumpWidget(const SizedBox());
    await hand.move(1, around(140, 40));
    await hand.move(2, around(140, 220));
    await hand.up(1);
    await hand.move(2, around(150, 220));
    await hand.up(2);
    await hand.wait(400);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a touch stops a slide', (tester) async {
    final on = await _open(tester);
    await tester.fling(find.byType(AppMap), const Offset(120, 0), 2000);
    await tester.pump(const Duration(milliseconds: 16));
    final sliding = on.home;
    await tester.pump(const Duration(milliseconds: 32));
    expect(on.home.dx, greaterThan(sliding.dx + 1));

    final hand = Hand(tester);
    await hand.down(1, middle);
    final stopped = on.home;
    await hand.wait(100);
    expect((on.home - stopped).distance, lessThan(0.01));
    // And two of them have the map to themselves at once.
    await hand.up(1);
    await hand.wait(400);
    await tester.fling(find.byType(AppMap), const Offset(120, 0), 2000);
    await tester.pump(const Duration(milliseconds: 16));
    await pinch(tester, from: 60, to: 60, turn: 20, hand: hand);
    final held = on.home;
    await hand.wait(100);
    expect((on.home - held).distance, lessThan(0.01));
    await hand.up(1);
    await hand.up(2);
    await tester.pumpAndSettle();
    _expectAMap(tester, on);
  });

  testWidgets('a hand that turns as it zooms leaves the map straight', (
    tester,
  ) async {
    final on = await _open(tester);
    for (final (from, to, turn, angle) in [
      (40.0, 170.0, 8.0, 40.0),
      (60.0, 170.0, 20.0, 40.0),
      (170.0, 60.0, -20.0, 40.0),
      // Side by side, the left one first: the line between them goes past
      // 180°, which flutter_map takes for most of a full turn.
      (60.0, 150.0, 10.0, 175.0),
      (150.0, 60.0, -10.0, 185.0),
    ]) {
      final hand = await pinch(
        tester,
        from: from,
        to: to,
        turn: turn,
        angle: angle,
      );
      await hand.up(1);
      await hand.up(2);
      await tester.pumpAndSettle();
      _expectAMap(tester, on);
      expect(on.camera.rotation, 0, reason: '$from to $to, $turn degrees');
    }
    expect(find.byTooltip('Point the map north'), findsNothing);
  });

  testWidgets('a deliberate twist turns it, and stops with the fingers', (
    tester,
  ) async {
    final on = await _open(tester);
    var hand = await pinch(tester, from: 120, to: 120, turn: 60, steps: 30);
    final turned = _off(on);
    // Less what it took to be sure of it.
    expect(turned, inInclusiveRange(40, 50));
    await hand.up(1);
    await hand.up(2);
    await tester.pumpAndSettle();
    expect(_off(on), closeTo(turned, 1e-6));
    expect(find.byTooltip('Point the map north'), findsOneWidget);

    // A pinch after it changes only the zoom.
    hand = await pinch(tester, from: 60, to: 90, turn: 6);
    await hand.up(1);
    await hand.up(2);
    await tester.pumpAndSettle();
    expect(_off(on), closeTo(turned, 1e-6));
    _expectAMap(tester, on);
  });

  testWidgets('a twist that zooms too does both', (tester) async {
    final on = await _open(tester);
    final hand = await pinch(tester, from: 80, to: 160, turn: 90, steps: 30);
    await hand.up(1);
    await hand.up(2);
    await tester.pumpAndSettle();
    _expectAMap(tester, on);
    expect(_off(on), inInclusiveRange(55, 70));
    expect(on.camera.zoom, closeTo(16, 0.15));
  });

  testWidgets('a pinch goes on following, the finger it leaves behind too', (
    tester,
  ) async {
    final on = await _open(tester);
    on.follow.follow();
    await tester.pump();
    var hand = await pinch(tester, from: 40, to: 110);
    await hand.up(1);
    for (var i = 1; i <= 8; i++) {
      await hand.wait();
      await hand.move(2, around(110 + 9.0 * i, 220));
    }
    await hand.up(2);
    await tester.pumpAndSettle();
    expect(on.follow.mode, FollowMode.follow);

    // One that stays and drags the map does end it, and the map comes along.
    hand = await pinch(tester, from: 40, to: 110, hand: hand);
    await hand.up(1);
    final home = on.home;
    for (var i = 1; i <= 40; i++) {
      await hand.wait();
      await hand.move(2, around(110, 220) + Offset(0, 5.0 * i));
    }
    expect(on.follow.mode, FollowMode.free);
    expect(on.home.dy - home.dy, inInclusiveRange(60, 160));
    await hand.wait(300);
    await hand.up(2);
    await tester.pumpAndSettle();
    _expectAMap(tester, on);
  });

  testWidgets('one finger still drags the map, and flicks it on', (
    tester,
  ) async {
    final on = await _open(tester);
    await tester.drag(find.byType(AppMap), const Offset(0, 120));
    await tester.pumpAndSettle();
    expect(on.home.dy, inInclusiveRange(480, 521));

    final before = on.home;
    await tester.fling(find.byType(AppMap), const Offset(120, 0), 2000);
    await tester.pumpAndSettle();
    expect(on.home.dx - before.dx, greaterThan(300));
    _expectAMap(tester, on);

    // A pinch does not take the next flick away.
    final hand = await pinch(tester, from: 130, to: 80);
    await hand.up(1);
    await hand.up(2);
    await tester.pumpAndSettle();
    final again = on.home;
    await tester.fling(find.byType(AppMap), const Offset(-120, 0), 2000);
    await tester.pumpAndSettle();
    expect(on.home.dx - again.dx, lessThan(-300));
  });

  testWidgets('a zoom with one finger loads the images for it, and ends a '
      'flight', (tester) async {
    final events = <MapEvent>[];
    final on = await _open(tester, onEvent: events.add);
    final hand = Hand(tester);
    Future<void> tapAndHold() async {
      await hand.down(1, middle);
      await hand.wait(40);
      await hand.up(1);
      await hand.wait(80);
      await hand.down(1, middle);
      await hand.wait();
    }

    on.images.asked.clear();
    await tapAndHold();
    // Up: farther away.
    for (var i = 1; i <= 20; i++) {
      await hand.move(1, middle - Offset(0, 15.0 * i));
      await hand.wait();
    }
    final zoom = on.camera.zoom;
    expect(zoom, inInclusiveRange(12, 12.4));
    expect(
      on.images.asked.map((c) => c.z).toSet(),
      containsAll([14, 13, zoom.round()]),
    );
    // Where it was, to the millimetre.
    expect((on.home - middle).distance, lessThan(0.01));
    await hand.up(1);
    await hand.wait(400);
    expect(on.camera.zoom, zoom);

    // A flight gives way to it.
    final flight = MapFlight(tester);
    addTearDown(flight.dispose);
    await tapAndHold();
    final landed = flight.to(on.map, const LatLng(14.7, 121.05), 16);
    await hand.wait();
    expect(flight.flying, isTrue);
    for (var i = 1; i <= 10; i++) {
      await hand.move(1, middle + Offset(0, 5.0 * i));
      await hand.wait();
    }
    expect(flight.flying, isFalse);
    expect(await landed, isFalse);
    await hand.up(1);
    await tester.pumpAndSettle();
    _expectAMap(tester, on);
  });

  testWidgets('a pinch right after a tap zooms as any other', (tester) async {
    final on = await _open(tester);
    final hand = Hand(tester);
    for (final (from, to, zoomed) in [(60.0, 180.0, 1), (180.0, 60.0, -1)]) {
      await hand.down(1, middle);
      await hand.wait(40);
      await hand.up(1);
      await hand.wait(60);
      final before = on.camera.zoom;
      on.images.asked.clear();
      // Its middle goes up, which zoomed out whatever the fingers did.
      await hand.down(1, around(from, 40));
      await hand.down(2, around(from, 220));
      for (var i = 1; i <= 12; i++) {
        final radius = from + (to - from) * i / 12;
        await hand.wait();
        await hand.move(1, around(radius, 40) - Offset(0, 4.0 * i));
        await hand.move(2, around(radius, 220) - Offset(0, 4.0 * i));
      }
      // Without a jump, and without the first stretch, which is how flutter
      // tells a pinch from a tap.
      expect(
        (on.camera.zoom - before) * zoomed,
        inInclusiveRange(0.8, 1.6),
        reason: '$from to $to',
      );
      expect(on.images.asked.map((c) => c.z), contains(on.camera.zoom.round()));
      final zoom = on.camera.zoom;
      await hand.up(1);
      await hand.up(2);
      await tester.pumpAndSettle();
      expect(on.camera.zoom, zoom);
      _expectAMap(tester, on);
      await hand.wait(400);
    }
  });

  testWidgets('no zoom goes past the last images, or past the country', (
    tester,
  ) async {
    final on = await _open(tester);
    for (var i = 0; i < 6; i++) {
      final hand = await pinch(tester, from: 30, to: 180, steps: 6);
      await hand.up(2);
      await hand.up(1);
      await tester.pumpAndSettle();
    }
    expect(on.camera.zoom, AppMap.closest);
    for (var i = 0; i < 9; i++) {
      final hand = await pinch(tester, from: 180, to: 30, steps: 6);
      await hand.up(2);
      await hand.up(1);
      await tester.pumpAndSettle();
    }
    expect(on.camera.zoom, AppMap.farthest);
    _expectAMap(tester, on);

    // Small ones get to the end too.
    for (final (from, to, end) in [
      (100.0, 132.0, AppMap.closest),
      (100.0, 72.0, AppMap.farthest),
    ]) {
      on.map.move(_home, end == AppMap.closest ? 18.6 : 4.4);
      for (var i = 0; i < 5; i++) {
        final before = on.camera.zoom;
        final hand = await pinch(tester, from: from, to: to, steps: 40);
        await hand.up(1);
        await hand.up(2);
        await tester.pumpAndSettle();
        if (before != end) expect(on.camera.zoom, isNot(before));
      }
      expect(on.camera.zoom, end);
    }
    expect(MapTiles.layer().maxNativeZoom, AppMap.closest);
  });

  testWidgets('any fingers, any way: the map is always somewhere', (
    tester,
  ) async {
    final on = await _open(tester);
    final chance = math.Random(26122026);
    final hand = Hand(tester);
    Offset spot() =>
        Offset(chance.nextDouble() * 400, chance.nextDouble() * 800);
    for (var round = 0; round < 260; round++) {
      final many = chance.nextInt(10) < 7 ? 2 : 1 + chance.nextInt(3);
      final at = [for (var i = 0; i < many; i++) spot()];
      final pace = [
        for (var i = 0; i < many; i++)
          Offset(chance.nextDouble() - 0.5, chance.nextDouble() - 0.5) *
              (chance.nextBool() ? 60 : 12),
      ];
      for (var i = 0; i < many; i++) {
        await hand.down(i, at[i]);
        if (chance.nextBool()) await hand.wait();
      }
      final steps = chance.nextInt(12);
      for (var s = 0; s < steps; s++) {
        for (var i = 0; i < many; i++) {
          at[i] += pace[i];
          await hand.move(i, at[i]);
        }
        await hand.wait();
      }
      // They leave one by one, some still moving, some not at all.
      for (final i in [for (var i = 0; i < many; i++) i]..shuffle(chance)) {
        await hand.up(i);
        for (var more = chance.nextInt(3); more > 0; more--) {
          for (var j = 0; j < many; j++) {
            if (!hand.fingers[j]!.isDown) continue;
            at[j] += pace[j] * (chance.nextBool() ? 1 : 0);
            await hand.move(j, at[j]);
          }
          if (chance.nextBool()) await hand.wait();
        }
      }
      await hand.wait(chance.nextInt(300));
      _expectAMap(tester, on);
      // Not out of sight of the layers for good.
      if (round % 20 == 19) on.map.move(_home, 10 + chance.nextDouble() * 8);
    }
    // flutter_map waits this long for a second tap.
    await hand.wait(300);
    await tester.pumpAndSettle();
    _expectAMap(tester, on);
  });

  /// The faults of 2.0.10 were states the map did not come out of: after a
  /// tap, a rest or a pinch it did nothing with the next fingers.
  testWidgets('whatever came before, the map does what the next fingers do', (
    tester,
  ) async {
    var under = 0;
    final on = await _open(
      tester,
      onEvent: (event) {
        if (event is MapEventMoveStart) under++;
        if (event is MapEventMoveEnd) under--;
      },
    );
    final chance = math.Random(2011);
    final hand = Hand(tester);
    double some(double least, double most) =>
        least + chance.nextDouble() * (most - least);
    Offset above() => Offset(some(60, 340), some(80, 260));
    Offset below() => Offset(some(120, 280), some(420, 560));
    Future<void> wait(int ms) async {
      for (var t = 0; t < ms; t += 16) {
        await hand.wait(math.min(16, ms - t));
      }
    }

    Future<void> tap(Offset at) async {
      await hand.down(1, at);
      await wait(chance.nextInt(120));
      await hand.move(1, at + Offset(some(-5, 5), some(-5, 5)));
      await hand.up(1);
    }

    Future<void> drag(Offset at, Offset by, {int rest = 0}) async {
      await hand.down(1, at);
      await wait(rest);
      for (var i = 1; i <= 15; i++) {
        await hand.wait();
        await hand.move(1, at + by * (i / 15));
      }
    }

    final before = <String, Future<void> Function()>{
      'a tap': () => tap(above()),
      'two taps': () async {
        final at = above();
        await tap(at);
        await wait(100);
        await tap(at);
        await wait(280);
      },
      'a long press': () async {
        await hand.down(1, above());
        await wait(some(480, 900).round());
        await hand.up(1);
      },
      'a zoom with one finger': () async {
        final at = above();
        await tap(at);
        await wait(some(20, 200).round());
        final by = some(40, 150) * (chance.nextBool() ? 1 : -1);
        await drag(at, Offset(0, by), rest: chance.nextInt(700));
        await hand.up(1);
      },
      'a flick': () async {
        await drag(above(), Offset(some(-200, 200), some(-60, 200)));
        await hand.up(1);
      },
      'a pinch': () async {
        await pinch(
          tester,
          from: some(20, 150),
          to: some(20, 150),
          turn: some(-60, 60),
          angle: some(0, 360),
          hand: hand,
        );
        await hand.up(1);
        await wait(chance.nextInt(400));
        await hand.move(2, middle);
        await hand.up(2);
      },
      'a second finger that only taps': () async {
        await hand.down(1, above());
        await wait(chance.nextInt(600));
        await hand.down(2, below());
        await hand.wait();
        await hand.up(2);
        await wait(chance.nextInt(300));
        await hand.up(1);
      },
    };

    for (var round = 0; round < 160; round++) {
      final was = <String>[];
      for (var i = chance.nextInt(3); i >= 0; i--) {
        final name = before.keys.elementAt(chance.nextInt(before.length));
        was.add(name);
        await before[name]!();
        final pause = [0, 8, 60, 120, 200, 255, 290, 310, 500];
        await wait(pause[chance.nextInt(pause.length)]);
      }
      final next = round % 4;
      final reason = 'round $round, ${was.join(', ')}, then $next';
      // Some taps are two in one place, and still zoom.
      while (under > 0) {
        await wait(16);
      }
      // Two taps in different places are two taps: not of interest here.
      if (next > 1) await wait(700);

      final at = below();
      switch (next) {
        case 0:
          final place = on.camera.screenOffsetToLatLng(at);
          final zoom = on.camera.zoom;
          final by = Offset(some(-90, 90), some(60, 120));
          final rest = chance.nextBool() ? 0 : some(100, 900).round();
          await drag(at, by, rest: rest);
          expect(
            (on.camera.latLngToScreenOffset(place) - at - by).distance,
            // What tells a drag from a tap, and a touch more.
            lessThan(18 + 10),
            reason: '$reason, resting $rest ms',
          );
          expect(on.camera.zoom, closeTo(zoom, 1e-6), reason: reason);
          await wait(200);
          await hand.up(1);
        case 1:
          final zoom = on.camera.zoom;
          final place = on.camera.screenOffsetToLatLng(middle);
          final by = chance.nextBool() ? 1 : -1;
          await pinch(
            tester,
            from: by > 0 ? 60 : 120,
            to: by > 0 ? 120 : 60,
            steps: some(5, 100).round(),
            hand: hand,
          );
          expect(
            on.camera.zoom,
            closeTo((zoom + by).clamp(AppMap.farthest, AppMap.closest), 0.15),
            reason: reason,
          );
          expect(
            (on.camera.latLngToScreenOffset(place) - middle).distance,
            lessThan(8),
            reason: reason,
          );
          await hand.up(2);
          await hand.up(1);
        case 2:
          final zoom = on.camera.zoom;
          await tap(at);
          await wait(700);
          expect(on.camera.zoom, zoom, reason: reason);
        case 3:
          final zoom = on.camera.zoom;
          await tap(at);
          await wait(some(20, 200).round());
          await tap(at);
          await wait(700);
          expect(
            on.camera.zoom,
            closeTo(math.min(zoom + 1, AppMap.closest), 1e-6),
            reason: reason,
          );
      }
      expect(under, 0, reason: reason);
      _expectAMap(tester, on);
      // Well within the zooms there are, for the next.
      if (on.camera.zoom < 9 || on.camera.zoom > 16) on.map.move(_home, 13);
    }
    await wait(400);
    await tester.pumpAndSettle();
  });

  test('every map of the app is this one', () {
    final own = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final path = file.path.replaceAll(r'\', '/');
      if (path == 'lib/widgets/app_map.dart') continue;
      final text = file.readAsStringSync();
      if (RegExp(r'\b(FlutterMap|MapOptions)\(').hasMatch(text)) own.add(path);
    }
    expect(own, isEmpty);
  });

  test('the risk zones wait for someone to turn them on', () {
    for (final path in [
      'lib/screens/map_screen.dart',
      'lib/screens/coordinator/map_tab.dart',
      'lib/screens/responder/field_map_tab.dart',
    ]) {
      final on = RegExp(
        r'final Set<String> _on = \{([^}]*)\}',
      ).firstMatch(File(path).readAsStringSync());
      expect(on, isNotNull, reason: path);
      expect(on![1], contains("'incidents'"), reason: path);
      expect(on[1], isNot(contains('kRiskLayer')), reason: path);
      expect(on[1], isNot(contains("'$kRiskLayer'")), reason: path);
    }
  });
}
