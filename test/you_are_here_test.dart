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
import 'package:replit/widgets/app_icons.dart';

/// The Google-Maps map: it can be turned, it follows the person as they walk,
/// it can turn with them, and a drag lets go.
void main() {
  late StreamController<LocationMarkerPosition?> gps;
  late StreamController<LocationMarkerHeading?> compass;
  late MapController map;
  late MapFollow follow;

  setUp(() {
    gps = StreamController.broadcast();
    compass = StreamController.broadcast();
    MapLocationSource.positions = () => gps.stream;
    MapLocationSource.headings = () => compass.stream;
  });

  tearDown(() {
    MapLocationSource.positions = dotPositions;
    MapLocationSource.headings = () => const Stream.empty();
  });

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(402, 874),
    ValueNotifier<double>? cover,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    map = MapController();
    follow = MapFollow();
    addTearDown(follow.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: AppMap(
            controller: map,
            center: const LatLng(14.5378, 121.0014),
            zoom: 15,
            follow: follow,
            children: [
              YouAreHereLayer(follow: follow),
              MapLocationButtons(
                follow: follow,
                alignment: const Alignment(1, -0.1),
                cover: cover,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> walkTo(WidgetTester tester, double lat, double lng) async {
    gps.add(LocationMarkerPosition(latitude: lat, longitude: lng, accuracy: 5));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tapButton(WidgetTester tester, IconData icon) async {
    await tester.tap(find.byIcon(icon));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('the location button never lies under the drawer', (
    tester,
  ) async {
    final cover = ValueNotifier<double>(0);
    addTearDown(cover.dispose);
    await pump(tester, size: const Size(360, 640), cover: cover);
    Rect button() => tester.getRect(
      find.ancestor(
        of: find.byIcon(AppIcons.locationSearching),
        matching: find.byType(MapControlButton),
      ),
    );
    final usual = button();

    // The citizen's drawer on a short phone (v2.0.14): it hid half of it.
    cover.value = 351;
    await tester.pump();
    expect(usual.bottom, greaterThan(640 - 351));
    expect(button().bottom, 640 - 351 - 16);
    expect(button().left, usual.left);

    // Folded down again, it is where it always is.
    cover.value = 120;
    await tester.pump();
    expect(button(), usual);

    // And never off the top.
    cover.value = 640;
    await tester.pump();
    expect(button().top, 16);
  });

  testWidgets('the location button follows you as you move', (tester) async {
    await pump(tester);
    await walkTo(tester, 14.5500, 121.0100);
    // Free: the dot moves, the map does not.
    expect(map.camera.center.latitude, closeTo(14.5378, 1e-4));

    await tapButton(tester, AppIcons.locationSearching);
    expect(follow.mode, FollowMode.follow);
    expect(map.camera.center.latitude, closeTo(14.5500, 1e-4));
    expect(map.camera.zoom, closeTo(MapFollow.followZoom, 1e-6));

    await walkTo(tester, 14.5600, 121.0200);
    expect(map.camera.center.latitude, closeTo(14.5600, 1e-4));
    expect(map.camera.center.longitude, closeTo(121.0200, 1e-4));
  });

  testWidgets('a second tap turns the map with you; a third puts north back', (
    tester,
  ) async {
    await pump(tester);
    await walkTo(tester, 14.5500, 121.0100);
    await tapButton(tester, AppIcons.locationSearching);
    await tapButton(tester, AppIcons.myLocation);
    expect(follow.mode, FollowMode.compass);

    // Facing east: the map turns so east is up.
    compass.add(LocationMarkerHeading(heading: math.pi / 2, accuracy: 0.1));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(map.camera.rotation.abs() % 360, isNot(closeTo(0, 1)));
    expect(find.byIcon(AppIcons.navigation), findsOneWidget, reason: 'compass');

    await tapButton(tester, AppIcons.explore);
    expect(follow.mode, FollowMode.follow);
    expect(map.camera.rotation % 360, closeTo(0, 1e-6));
  });

  /// 24 Dec 2026: the card over directions with no road grew over the person,
  /// who stayed behind it until they had walked a few metres.
  for (final navigating in [false, true]) {
    testWidgets('a drawer that grows over you makes room, even while you stand '
        'still${navigating ? ', on the way' : ''}', (tester) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final cover = ValueNotifier<double>(0);
      addTearDown(cover.dispose);
      follow = MapFollow();
      addTearDown(follow.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: AppMap(
              center: const LatLng(14.5378, 121.0014),
              zoom: 15,
              follow: follow,
              children: [
                YouAreHereLayer(
                  follow: follow,
                  cover: cover,
                  navigating: navigating,
                ),
              ],
            ),
          ),
        ),
      );
      Future<void> settle() async {
        for (var i = 0; i < 14; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      double dot() => tester.getCenter(find.byType(YouDot)).dy;
      final share = navigating ? 0.7 : 0.5;
      navigating ? follow.navigate() : follow.follow();
      await tester.pump();
      gps.add(
        LocationMarkerPosition(
          latitude: 14.5381,
          longitude: 121.0017,
          accuracy: 5,
        ),
      );
      await settle();
      expect(dot(), closeTo(874 * share, 2));

      cover.value = 360;
      await settle();
      expect(dot(), closeTo((874 - 360) * share, 2));
      cover.value = 90;
      await settle();
      expect(dot(), closeTo((874 - 90) * share, 2));

      follow.release();
      cover.value = 500;
      await settle();
      expect(
        dot(),
        closeTo((874 - 90) * share, 2),
        reason: 'a map looked around by hand stays where it was put',
      );
    });
  }

  testWidgets('dragging the map lets go of you, as in Google Maps', (
    tester,
  ) async {
    await pump(tester);
    await walkTo(tester, 14.5500, 121.0100);
    await tapButton(tester, AppIcons.locationSearching);
    expect(follow.mode, FollowMode.follow);

    await tester.drag(find.byType(FlutterMap), const Offset(0, 200));
    await tester.pump(const Duration(milliseconds: 300));
    expect(follow.mode, FollowMode.free);
    final after = map.camera.center;

    await walkTo(tester, 14.5700, 121.0300);
    expect(map.camera.center, after, reason: 'no longer following');
  });

  testWidgets('a turned map shows a compass; tapping it points north up', (
    tester,
  ) async {
    await pump(tester);
    expect(find.byIcon(AppIcons.navigation), findsNothing);

    map.rotate(40);
    await tester.pump();
    expect(find.byIcon(AppIcons.navigation), findsOneWidget);

    await tapButton(tester, AppIcons.navigation);
    expect(map.camera.rotation % 360, closeTo(0, 1e-6));
    expect(find.byIcon(AppIcons.navigation), findsNothing);
  });
}
