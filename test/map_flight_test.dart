import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_location_marker/flutter_map_location_marker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:replit/theme.dart';
import 'package:replit/widgets/map_flight.dart';
import 'package:replit/widgets/you_are_here.dart';

/// Notes which tiles a map loads. (It makes one for each it has a place for,
/// without loading it: [getImage] alone asks for nothing.)
class _Tiles extends TileProvider {
  final List<TileCoordinates> asked = [];

  @override
  ImageProvider getImage(TileCoordinates at, TileLayer options) =>
      _Tile(at, asked);
}

class _Tile extends ImageProvider<_Tile> {
  const _Tile(this.at, this.asked);

  final TileCoordinates at;
  final List<TileCoordinates> asked;

  @override
  Future<_Tile> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_Tile key, ImageDecoderCallback decode) {
    asked.add(at);
    return OneFrameImageStreamCompleter(Completer<ImageInfo>().future);
  }
}

/// "The map flies" (v2.0.9; 25 Dec 2026): to you, to a fire, to a route.
void main() {
  const pasay = LatLng(14.5378, 121.0014);
  const novaliches = LatLng(14.7215, 121.0419);

  late MapController map;
  late _Tiles tiles;

  Future<MapFlight> pump(
    WidgetTester tester, {
    double zoom = 16,
    List<Widget> layers = const [],
    MapEventCallback? onMapEvent,
  }) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    map = MapController();
    tiles = _Tiles();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: FlutterMap(
            mapController: map,
            options: MapOptions(
              initialCenter: pasay,
              initialZoom: zoom,
              minZoom: 4,
              maxZoom: 19,
              interactionOptions: kMapGestures,
              onMapEvent: onMapEvent,
            ),
            children: [
              TileLayer(
                tileProvider: tiles,
                tileDisplay: const TileDisplay.instantaneous(),
                tileUpdateTransformer: MapFlight.tiles,
              ),
              ...layers,
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    final flight = MapFlight(tester);
    addTearDown(flight.dispose);
    return flight;
  }

  /// Lets it fly to its end, and says what the map did on the way.
  Future<List<MapCamera>> watch(WidgetTester tester, MapFlight flight) async {
    final way = <MapCamera>[];
    for (var i = 0; i < 90 && flight.flying; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      way.add(map.camera);
    }
    expect(flight.flying, isFalse, reason: 'a flight takes 1.1 s at most');
    return way;
  }

  void at(LatLng place, double zoom, {double within = 0.00002}) {
    expect(map.camera.center.latitude, closeTo(place.latitude, within));
    expect(map.camera.center.longitude, closeTo(place.longitude, within));
    expect(map.camera.zoom, closeTo(zoom, 0.0001));
  }

  testWidgets('far away: out, across and in again', (tester) async {
    final flight = await pump(tester);
    final landed = flight.to(map, novaliches, 17);
    final way = await watch(tester, flight);
    expect(await landed, isTrue);
    at(novaliches, 17);

    final widest = way.map((c) => c.zoom).reduce(math.min);
    expect(widest, lessThan(13.5), reason: '21 km do not fit at street level');
    expect(widest, greaterThan(9), reason: 'and never the whole country');
    // It goes north all of the way, and does not jump.
    var before = 0.0;
    for (final c in way) {
      expect(c.center.latitude, greaterThanOrEqualTo(before - 1e-9));
      before = c.center.latitude;
    }
    const steps = Distance();
    for (var i = 1; i < way.length; i++) {
      // In what is on screen, a step is never more than a part of it.
      final metres = steps(way[i - 1].center, way[i].center);
      final across =
          402 *
          156543.034 *
          math.cos(14.6 * math.pi / 180) /
          math.pow(2, way[i].zoom);
      expect(metres / across, lessThan(0.6), reason: 'step $i');
      expect((way[i].zoom - way[i - 1].zoom).abs(), lessThan(0.6));
    }
  });

  testWidgets('next door: straight there', (tester) async {
    final flight = await pump(tester);
    const near = LatLng(14.5392, 121.0026);
    final landed = flight.to(map, near, 16);
    final way = await watch(tester, flight);
    expect(await landed, isTrue);
    at(near, 16);
    expect(way.map((c) => c.zoom).reduce(math.min), greaterThan(15.7));
    expect(way.length, inInclusiveRange(15, 70));
  });

  testWidgets('only a zoom, and nothing at all', (tester) async {
    final flight = await pump(tester, zoom: 12);
    unawaited(flight.to(map, pasay, 17));
    final way = await watch(tester, flight);
    at(pasay, 17);
    for (var i = 1; i < way.length; i++) {
      expect(way[i].zoom, greaterThanOrEqualTo(way[i - 1].zoom - 1e-9));
    }

    expect(await flight.to(map, pasay, 17), isTrue);
    expect(flight.flying, isFalse, reason: 'already there');
  });

  testWidgets('never past the closest or the widest the map goes', (
    tester,
  ) async {
    final flight = await pump(tester);
    unawaited(flight.to(map, novaliches, 25));
    await watch(tester, flight);
    at(novaliches, 19);
  });

  testWidgets('to a place that is not in the middle, north up or not', (
    tester,
  ) async {
    final flight = await pump(tester);
    const place = LatLng(14.5450, 121.0090);
    for (final turned in [0.0, 70.0]) {
      map.rotate(turned);
      unawaited(flight.to(map, place, 17, offset: const Offset(0, -150)));
      await watch(tester, flight);
      final on = map.camera.latLngToScreenOffset(place);
      expect(on.dx, closeTo(201, 0.5));
      expect(on.dy, closeTo(437 - 150, 0.5));
      expect(map.camera.rotation, turned);
    }
  });

  testWidgets('all of a route in view, turned north on the way', (
    tester,
  ) async {
    final flight = await pump(tester);
    map.rotate(200);
    final fit = CameraFit.coordinates(
      coordinates: const [pasay, LatLng(14.5995, 120.9842)],
      padding: const EdgeInsets.fromLTRB(60, 120, 60, 320),
    );
    unawaited(flight.fit(map, fit, north: true));
    final way = await watch(tester, flight);
    expect(map.camera.rotation % 360, closeTo(0, 0.001));
    expect(
      way[way.length ~/ 2].rotation,
      isNot(closeTo(200, 1)),
      reason: 'it turns as it flies',
    );
    for (final end in const [pasay, LatLng(14.5995, 120.9842)]) {
      final on = map.camera.latLngToScreenOffset(end);
      expect(on.dx, inInclusiveRange(59, 343));
      expect(on.dy, inInclusiveRange(119, 555));
    }
  });

  testWidgets('a finger ends it, and the map stays where it was put', (
    tester,
  ) async {
    final flight = await pump(tester);
    final landed = flight.to(map, novaliches, 17);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final finger = await tester.startGesture(const Offset(200, 400));
    for (var i = 0; i < 6; i++) {
      await finger.moveBy(const Offset(0, 12));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(flight.flying, isFalse);
    expect(await landed, isFalse);
    final held = map.camera.center;
    await tester.pump(const Duration(seconds: 2));
    expect(map.camera.center, held);
    await finger.up();
    await tester.pumpAndSettle();
    expect(map.camera.center.latitude, lessThan(14.7));
  });

  testWidgets('a wheel ends it too', (tester) async {
    final flight = await pump(tester);
    final landed = flight.to(map, novaliches, 17);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 200));
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    mouse.hover(const Offset(200, 400));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -40)));
    await tester.pump();
    expect(flight.flying, isFalse);
    expect(await landed, isFalse);
  });

  testWidgets('one flight on a map at a time', (tester) async {
    final flight = await pump(tester);
    final other = MapFlight(tester);
    addTearDown(other.dispose);
    final first = flight.to(map, novaliches, 17);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 200));
    const near = LatLng(14.5450, 121.0090);
    final second = other.to(map, near, 16);
    expect(flight.flying, isFalse);
    expect(await first, isFalse);
    await watch(tester, other);
    expect(await second, isTrue);
    at(near, 16);

    // And someone who moves the map themselves can end whichever it is.
    unawaited(flight.to(map, novaliches, 17));
    await tester.pump(const Duration(milliseconds: 16));
    MapFlight.endOn(map);
    expect(flight.flying, isFalse);
    MapFlight.endOn(map);
  });

  testWidgets('at once where nothing may move', (tester) async {
    final flight = await pump(tester);
    expect(await flight.to(map, novaliches, 17, still: true), isTrue);
    expect(flight.flying, isFalse);
    at(novaliches, 17);
  });

  testWidgets('gone with its screen', (tester) async {
    final flight = await pump(tester);
    final landed = flight.to(map, novaliches, 17);
    await tester.pump(const Duration(milliseconds: 16));
    flight.dispose();
    expect(await landed, isFalse);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('loads the tiles of where it lands and of its widest view, '
      'and none of those between', (tester) async {
    final flight = await pump(tester);
    tiles.asked.clear();
    unawaited(flight.to(map, novaliches, 17));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    final asked = {for (final t in tiles.asked) t.z};
    expect(asked, contains(17), reason: 'where it lands, from the start on');
    expect(asked.length, 2, reason: 'and one level for the way');
    final wide = asked.firstWhere((z) => z != 17);
    expect(wide, inInclusiveRange(9, 13));

    final way = await watch(tester, flight);
    await tester.pump();
    final all = {for (final t in tiles.asked) t.z};
    expect(all, asked, reason: 'no others on the way');
    expect(tiles.asked.length, lessThan(90));
    // The view it lands in is all there.
    final n = 1 << 17;
    final x = ((novaliches.longitude + 180) / 360 * n).floor();
    final lat = novaliches.latitude * math.pi / 180;
    final y =
        ((1 - math.log(math.tan(lat) + 1 / math.cos(lat)) / math.pi) / 2 * n)
            .floor();
    expect(tiles.asked, contains(TileCoordinates(x, y, 17)));
    expect(way, isNotEmpty);
  });

  testWidgets('a map moved by hand goes on loading as ever', (tester) async {
    await pump(tester);
    tiles.asked.clear();
    await tester.drag(find.byType(FlutterMap), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(tiles.asked, isNotEmpty);
    expect({for (final t in tiles.asked) t.z}, {16});
  });

  group('the location button', () {
    late StreamController<LocationMarkerPosition?> gps;
    late MapFollow follow;

    Future<void> open(
      WidgetTester tester, {
      ValueNotifier<double>? cover,
      bool still = false,
    }) async {
      gps = StreamController.broadcast();
      follow = MapFollow(positions: gps.stream, headings: const Stream.empty());
      addTearDown(follow.dispose);
      await pump(
        tester,
        zoom: 13,
        onMapEvent: follow.onMapEvent,
        layers: [
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: still),
              child: Stack(
                children: [
                  YouAreHereLayer(follow: follow, cover: cover),
                  MapLocationButtons(follow: follow),
                ],
              ),
            ),
          ),
        ],
      );
      gps.add(
        LocationMarkerPosition(
          latitude: novaliches.latitude,
          longitude: novaliches.longitude,
          accuracy: 5,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('flies to you, then stays with you', (tester) async {
      await open(tester);
      follow.follow();
      await tester.pump(const Duration(milliseconds: 16));
      var widest = 20.0;
      for (var i = 0; i < 80; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        widest = math.min(widest, map.camera.zoom);
      }
      expect(widest, lessThan(12.9), reason: 'out first, then in');
      at(novaliches, MapFollow.followZoom);
      expect(follow.mode, FollowMode.follow);

      gps.add(
        LocationMarkerPosition(
          latitude: 14.7300,
          longitude: 121.0450,
          accuracy: 5,
        ),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      at(const LatLng(14.7300, 121.0450), MapFollow.followZoom);
    });

    testWidgets('to where you are by then, if you moved on the way', (
      tester,
    ) async {
      await open(tester);
      follow.follow();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 300));
      gps.add(
        LocationMarkerPosition(
          latitude: 14.7222,
          longitude: 121.0424,
          accuracy: 5,
        ),
      );
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      at(const LatLng(14.7222, 121.0424), MapFollow.followZoom);
    });

    testWidgets('into the middle of what a drawer leaves, moving or not', (
      tester,
    ) async {
      final cover = ValueNotifier<double>(200);
      addTearDown(cover.dispose);
      await open(tester, cover: cover);
      // The drawer comes down from 600 to 300 as the map flies.
      cover.value = 600;
      follow.follow(covered: 300);
      for (final covered in [500.0, 400.0, 300.0]) {
        await tester.pump(const Duration(milliseconds: 80));
        cover.value = covered;
      }
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final on = map.camera.latLngToScreenOffset(novaliches);
      expect(on.dy, closeTo((874 - 300) / 2, 2));
      expect(map.camera.zoom, closeTo(MapFollow.followZoom, 0.001));
    });

    testWidgets('a drag on the way lets go of you', (tester) async {
      await open(tester);
      follow.follow();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.drag(find.byType(FlutterMap), const Offset(0, 120));
      await tester.pump(const Duration(milliseconds: 400));
      expect(follow.mode, FollowMode.free);
      final put = map.camera.center;
      await tester.pump(const Duration(seconds: 2));
      expect(map.camera.center.latitude, closeTo(put.latitude, 0.01));
      expect(map.camera.center.latitude, isNot(closeTo(14.7215, 0.001)));
    });

    testWidgets('with animations removed it is there at once', (tester) async {
      await open(tester, still: true);
      follow.follow();
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      at(novaliches, MapFollow.followZoom);
    });

    testWidgets('north up again turns around you', (tester) async {
      await open(tester);
      follow.follow();
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      map.rotate(300);
      follow.turnNorth(map);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 100));
      expect(map.camera.rotation % 360, inExclusiveRange(300, 360));
      at(novaliches, MapFollow.followZoom);
      await tester.pump(const Duration(milliseconds: 400));
      expect(map.camera.rotation % 360, closeTo(0, 0.001));
      at(novaliches, MapFollow.followZoom);
    });
  });
}
