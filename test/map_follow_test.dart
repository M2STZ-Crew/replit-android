import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_location_marker/flutter_map_location_marker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:replit/theme.dart';
import 'package:replit/widgets/app_map.dart';
import 'package:replit/widgets/you_are_here.dart';

import 'fingers.dart';

/// v2.0.11. 26 Dec 2026: "we need to check the zooming in and zooming out
/// because it bugs. please fix". While the map followed the person, every fix
/// from the GPS put back the zoom it had at that fix, for as long as the map
/// was on its way there: on a run that is all of the time.
class _Walk {
  _Walk(this.tester, {required this.navigating, this.every = 1000});

  final WidgetTester tester;
  final bool navigating;

  /// Milliseconds from one fix to the next.
  final int every;

  /// On foot this is 1.5 m, on a run it is 11: a fix is due every second.
  double step = 0.0001;

  final MapController map = MapController();
  final gps = StreamController<LocationMarkerPosition?>.broadcast();
  final compass = StreamController<LocationMarkerHeading?>.broadcast();
  late final MapFollow follow = MapFollow(
    positions: gps.stream,
    headings: compass.stream,
  );
  late final Hand hand = Hand(tester, meanwhile: _pass);
  LatLng here = const LatLng(14.5995, 120.9842);
  int _due = 0;

  double get zoom => map.camera.zoom;

  /// Where on the screen the dot is drawn, and where it is to be.
  Offset get dot => tester.getCenter(find.byType(YouDot));
  Offset get place => Offset(200, navigating ? 560 : 400);

  void _pass(Duration at) {
    if (at.inMilliseconds < _due) return;
    _due += every;
    here = LatLng(here.latitude + step, here.longitude);
    fix();
  }

  void fix() => gps.add(
    LocationMarkerPosition(
      latitude: here.latitude,
      longitude: here.longitude,
      accuracy: 5,
    ),
  );

  Future<void> open({double zoom = 15}) async {
    tester.view
      ..physicalSize = const Size(400, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(follow.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: AppMap(
          controller: map,
          center: here,
          zoom: zoom,
          follow: follow,
          children: [YouAreHereLayer(follow: follow, navigating: navigating)],
        ),
      ),
    );
    await tester.pump();
  }

  /// On the way for [seconds].
  Future<void> go(double seconds) async {
    for (var i = 0; i < seconds * 1000 / 16; i++) {
      await hand.wait(16);
    }
  }

  Future<void> start() async {
    navigating ? follow.navigate() : follow.follow();
    await go(3.1);
    expect(
      zoom,
      closeTo(
        navigating ? MapFollow.navigationZoom : MapFollow.followZoom,
        1e-6,
      ),
    );
    expect((dot - place).distance, lessThan(3));
  }

  FollowMode get mode => navigating ? FollowMode.compass : FollowMode.follow;

  void head(double degrees) => compass.add(
    LocationMarkerHeading(
      heading: degrees % 360 * math.pi / 180,
      accuracy: 0.1,
    ),
  );

  double get turned => (map.camera.rotation + 180) % 360 - 180;

  Future<void> twoTaps(Offset at) async {
    for (var i = 0; i < 2; i++) {
      await hand.down(1, at);
      await hand.wait(40);
      await hand.up(1);
      await hand.wait(80);
    }
  }
}

void main() {
  for (final navigating in [false, true]) {
    final when = navigating ? 'on the way' : 'while the map follows';

    testWidgets('a pinch goes by the fingers $when, and its zoom stays', (
      tester,
    ) async {
      final walk = _Walk(tester, navigating: navigating);
      await walk.open();
      await walk.start();
      for (final (from, to) in [(160.0, 60.0), (60.0, 100.0)]) {
        final before = walk.zoom;
        await walk.hand.down(1, around(from, 40));
        await walk.hand.down(2, around(from, 220));
        const steps = 150;
        var last = before;
        for (var i = 1; i <= steps; i++) {
          final radius = from + (to - from) * i / steps;
          await walk.hand.wait();
          await walk.hand.move(1, around(radius, 40));
          await walk.hand.move(2, around(radius, 220));
          // It took a second to hear of them, and then jumped 1.2 levels.
          expect((walk.zoom - last).abs(), lessThan(0.04));
          last = walk.zoom;
        }
        final asked = walk.zoom;
        expect(asked - before, closeTo(math.log(to / from) / math.ln2, 0.3));
        await walk.hand.up(1);
        await walk.hand.up(2);
        await walk.go(0.2);
        expect(walk.zoom, closeTo(asked, 1e-6));
        await walk.go(3);
        expect(walk.zoom, closeTo(asked, 1e-6));
        expect(walk.follow.mode, walk.mode);
        expect((walk.dot - walk.place).distance, lessThan(3));
      }
    });

    testWidgets('two taps zoom in $when', (tester) async {
      final walk = _Walk(tester, navigating: navigating);
      await walk.open();
      await walk.start();
      final before = walk.zoom;
      await walk.twoTaps(const Offset(260, 300));
      await walk.go(3);
      expect(walk.zoom, closeTo(before + 1, 1e-6));
      expect(walk.follow.mode, walk.mode);
      expect((walk.dot - walk.place).distance, lessThan(4));
    });

    testWidgets('one finger zooms $when', (tester) async {
      final walk = _Walk(tester, navigating: navigating);
      await walk.open();
      await walk.start();
      final before = walk.zoom;
      await walk.hand.down(1, middle);
      await walk.hand.wait(40);
      await walk.hand.up(1);
      await walk.hand.wait(80);
      await walk.hand.down(1, middle);
      var last = before;
      for (var i = 1; i <= 150; i++) {
        await walk.hand.wait();
        await walk.hand.move(1, middle - Offset(0, 1.2 * i));
        final step = walk.zoom - last;
        expect(step, inInclusiveRange(-0.02, 1e-9));
        last = walk.zoom;
      }
      expect(walk.zoom, closeTo(before - 1.62, 0.02));
      final asked = walk.zoom;
      await walk.hand.up(1);
      await walk.go(3);
      expect(walk.zoom, closeTo(asked, 1e-6));
      expect(walk.follow.mode, walk.mode);
      expect((walk.dot - walk.place).distance, lessThan(3));
    });

    testWidgets('a finger drags the map $when, and it stays where it is put', (
      tester,
    ) async {
      final walk = _Walk(tester, navigating: navigating);
      await walk.open();
      await walk.start();
      // A fix has just come: the map is on its way there.
      while (walk.hand.at.inMilliseconds % 1000 > 100) {
        await walk.hand.wait();
      }
      await walk.hand.down(1, middle);
      LatLng? held;
      for (var i = 1; i <= 140; i++) {
        await walk.hand.wait();
        final at = middle + Offset(0, 1.5 * i);
        await walk.hand.move(1, at);
        if (walk.follow.mode != FollowMode.free) continue;
        held ??= walk.map.camera.screenOffsetToLatLng(at);
        expect(
          (walk.map.camera.latLngToScreenOffset(held) - at).distance,
          lessThan(1),
          reason: 'under the finger',
        );
      }
      expect(held, isNotNull);
      // Still when it leaves: no flick.
      await walk.go(0.3);
      await walk.hand.up(1);
      final left = walk.map.camera.center;
      await walk.go(3);
      expect(walk.map.camera.center, left);
      expect(walk.follow.mode, FollowMode.free);
    });

    testWidgets('two fingers that go the same way look around $when', (
      tester,
    ) async {
      final walk = _Walk(tester, navigating: navigating);
      await walk.open();
      await walk.start();
      Future<void> both(Offset far, {required double wider}) async {
        await walk.hand.down(1, around(90, 40));
        await walk.hand.down(2, around(90, 220));
        for (var i = 1; i <= 60; i++) {
          final t = i / 60;
          await walk.hand.wait();
          await walk.hand.move(1, around(90 + wider * t, 40) + far * t);
          await walk.hand.move(2, around(90 + wider * t, 220) + far * t);
        }
        await walk.hand.up(1);
        await walk.hand.up(2);
      }

      // A pinch whose middle wanders is a pinch.
      await both(const Offset(60, 20), wider: 0);
      await walk.go(2);
      expect(walk.follow.mode, walk.mode);
      await both(const Offset(90, 30), wider: 60);
      await walk.go(2);
      expect(walk.follow.mode, walk.mode);
      expect((walk.dot - walk.place).distance, lessThan(3));

      await both(const Offset(30, 170), wider: 5);
      final left = walk.map.camera.center;
      expect(walk.follow.mode, FollowMode.free);
      await walk.go(2);
      expect(walk.map.camera.center, left);
    });
  }

  testWidgets('the way starts at its zoom, however often the GPS reports', (
    tester,
  ) async {
    final walk = _Walk(tester, navigating: true, every: 400);
    await walk.open(zoom: 12);
    // Before the first fix, which it then starts with.
    walk.follow.navigate(zoom: 16);
    await walk.go(5);
    expect(walk.zoom, closeTo(16, 0.02));
    expect((walk.dot - walk.place).distance, lessThan(6));

    // And a pinch is not undone, though the map had not quite got there.
    await pinch(tester, from: 160, to: 80, steps: 60, hand: walk.hand);
    final asked = walk.zoom;
    expect(asked, lessThan(15.3));
    await walk.hand.up(1);
    await walk.hand.up(2);
    await walk.go(3);
    expect(walk.zoom, closeTo(asked, 1e-6));
  });

  testWidgets('the location button brings the map closer once', (tester) async {
    final walk = _Walk(tester, navigating: false);
    await walk.open();
    await walk.start();
    await pinch(tester, from: 160, to: 60, steps: 60, hand: walk.hand);
    await walk.hand.up(1);
    await walk.hand.up(2);
    final asked = walk.zoom;
    expect(asked, lessThan(16));
    // Its second press only turns the map along.
    walk.follow.compass();
    await walk.go(2);
    expect(walk.zoom, closeTo(asked, 1e-6));
    walk.follow.follow();
    await walk.go(2);
    expect(walk.zoom, closeTo(asked, 1e-6));

    walk.follow.release();
    walk.follow.follow();
    await walk.go(3);
    expect(walk.zoom, closeTo(MapFollow.followZoom, 1e-6));
  });

  testWidgets('the map turns the way you go, and waits for a pinch', (
    tester,
  ) async {
    final walk = _Walk(tester, navigating: true);
    await walk.open();
    await walk.start();
    walk.head(90);
    await walk.go(1);
    expect(walk.turned, closeTo(-90, 1e-6));
    expect((walk.dot - walk.place).distance, lessThan(3));
    // The short way, past south.
    walk.head(170);
    await walk.go(1);
    walk.head(-170);
    await walk.go(0.25);
    expect(walk.turned.abs(), greaterThan(165));
    await walk.go(1);
    expect(walk.turned, closeTo(170, 1e-6));

    await walk.hand.down(1, around(100, 40));
    await walk.hand.down(2, around(100, 220));
    walk.head(-90);
    for (var i = 1; i <= 90; i++) {
      await walk.hand.wait();
      await walk.hand.move(1, around(100 + 0.5 * i, 40));
      await walk.hand.move(2, around(100 + 0.5 * i, 220));
    }
    expect(walk.turned, closeTo(170, 1e-6));
    await walk.hand.up(1);
    await walk.hand.up(2);
    await walk.go(3);
    expect(walk.turned, closeTo(90, 1e-6));
    expect(walk.follow.mode, FollowMode.compass);
    expect((walk.dot - walk.place).distance, lessThan(3));
  });

  testWidgets('two taps zoom in while the map turns', (tester) async {
    final walk = _Walk(tester, navigating: true);
    await walk.open();
    await walk.start();
    final before = walk.zoom;
    // Along with the person, which takes half a second.
    walk.head(90);
    await walk.twoTaps(const Offset(260, 300));
    await walk.go(3);
    expect(walk.zoom, closeTo(before + 1, 1e-6));
    expect(walk.turned, closeTo(-90, 1e-6));
    expect(walk.follow.mode, FollowMode.compass);

    // And to the north, from the compass on the map.
    walk.follow.follow();
    walk.follow.turnNorth(walk.map);
    await walk.twoTaps(const Offset(260, 300));
    await walk.go(3);
    expect(walk.zoom, closeTo(before + 1.5, 1e-6));
    expect(walk.turned, closeTo(0, 1e-6));
    expect(walk.follow.mode, FollowMode.follow);
  });

  testWidgets('fingers hold a map that was turning', (tester) async {
    final walk = _Walk(tester, navigating: true);
    await walk.open();
    await walk.start();
    walk.head(90);
    await walk.go(0.1);
    await walk.hand.down(1, around(100, 40));
    await walk.hand.down(2, around(100, 220));
    final between = walk.map.camera.screenOffsetToLatLng(middle);
    final turned = walk.turned;
    expect(turned, inExclusiveRange(-89, -1));
    for (var i = 1; i <= 90; i++) {
      await walk.hand.wait();
      await walk.hand.move(1, around(100 + 0.5 * i, 40));
      await walk.hand.move(2, around(100 + 0.5 * i, 220));
      final now = walk.map.camera.latLngToScreenOffset(between);
      expect((now - middle).distance, lessThan(1));
    }
    expect(walk.turned, closeTo(turned, 1e-6));
    await walk.hand.up(1);
    await walk.hand.up(2);
    await walk.go(3);
    expect(walk.turned, closeTo(-90, 1e-6));
    expect((walk.dot - walk.place).distance, lessThan(3));
  });

  testWidgets('it stays put for someone who stands still', (tester) async {
    final walk = _Walk(tester, navigating: false)..step = 0;
    await walk.open();
    await walk.start();
    var moves = 0;
    final hearing = walk.map.mapEventStream.listen((_) => moves++);
    // Less than two pixels each way, as a GPS wanders.
    for (var i = 0; i < 6; i++) {
      walk.here = LatLng(
        walk.here.latitude + (i.isEven ? 1e-5 : -1e-5),
        walk.here.longitude,
      );
      await walk.go(1);
    }
    expect(moves, 0);
    unawaited(hearing.cancel());
  });
}
