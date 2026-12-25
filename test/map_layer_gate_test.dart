import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:replit/theme.dart';
import 'package:replit/widgets/map_layer_gate.dart';
import 'package:replit/widgets/map_marker.dart';

/// v1.12.50 (18 Nov 2026, Metro Manila's 3,100 points): "Only nearby, when
/// zoomed in". A layer's places are drawn from street level in; zoomed out,
/// the map says to zoom in. v2.0.4 (about 4,600 places): dots first, then
/// markers.
void main() {
  const centre = LatLng(14.5378, 121.0014);

  /// H-1 in the middle, H-0 and H-2 about 330 m to each side.
  LatLng at(int i) => LatLng(centre.latitude + (i - 1) * 0.003, 121.0014);

  late List<String> opened;
  late int mapTaps;
  setUp(() {
    opened = [];
    mapTaps = 0;
  });

  Future<MapController> show(
    WidgetTester tester,
    double zoom, {
    double turned = 0,
  }) async {
    final map = MapController();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: FlutterMap(
            mapController: map,
            options: MapOptions(
              initialCenter: centre,
              initialZoom: zoom,
              initialRotation: turned,
              onTap: (_, _) => mapTaps++,
            ),
            children: [
              ZoomGatedMarkers(
                places: [
                  for (var i = 0; i < 3; i++)
                    PlaceMarker(
                      point: at(i),
                      marker: MapMarker(
                        kind: MapMarkerKind.hydrant,
                        label: 'H-$i',
                        muted: i == 0,
                        works: const [null, true, false][i],
                        onTap: () => opened.add('H-$i'),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    return map;
  }

  final hint = find.byKey(const ValueKey('zoom-in-hint'));
  final dots = find.byKey(const ValueKey('place-dots'));

  /// A tap, and the wait in which the map would hear a second one.
  Future<void> tapAt(WidgetTester tester, Offset spot) async {
    await tester.tapAt(spot);
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('zoomed out: no places, and a hint to zoom in', (tester) async {
    await show(tester, 12);
    expect(find.byType(MapMarker), findsNothing);
    expect(dots, findsNothing);
    expect(
      find.text('Zoom in to see the places you turned on'),
      findsOneWidget,
    );
  });

  testWidgets('from street level in: dots, then the markers', (tester) async {
    final map = await show(tester, 12);
    map.move(centre, kLayerMinZoom);
    await tester.pump();
    expect(hint, findsNothing);
    expect(dots, findsOneWidget);
    expect(find.byType(MapMarker), findsNothing);

    map.move(centre, kMarkerMinZoom);
    await tester.pump();
    expect(dots, findsNothing);
    expect(find.byType(MapMarker), findsNWidgets(3));
  });

  testWidgets('a dot wears its marker\u2019s colour, and a slash when it '
      'does not work', (tester) async {
    await show(tester, 14);
    expect(
      dots,
      paints
        ..circle(color: Colors.white)
        ..circle(color: MapMarker.mutedSurface)
        ..circle(color: Colors.white)
        ..circle(color: AppColors.markerWaterSurface)
        ..circle(color: Colors.white)
        ..circle(color: AppColors.markerRisk)
        ..line(color: Colors.white),
    );
  });

  for (final turned in [0.0, 90.0]) {
    testWidgets('a tap opens the dot under it, on a map turned '
        '${turned.round()} degrees', (tester) async {
      final map = await show(tester, 14, turned: turned);
      final origin = tester.getTopLeft(find.byType(FlutterMap));
      Offset on(int i) => origin + map.camera.latLngToScreenOffset(at(i));
      // The two are well apart, so each tap has one answer.
      expect((on(2) - on(0)).distance, greaterThan(40));

      await tapAt(tester, on(2) + const Offset(3, 2));
      expect(opened, ['H-2']);
      await tapAt(tester, on(0));
      expect(opened, ['H-2', 'H-0']);
      expect(mapTaps, 0);

      // Far from them all, the tap is the map's own.
      final aside =
          on(1) +
          Offset.fromDirection(
            (on(2) - on(0)).direction + math.pi / 2,
            MapMarker.target,
          );
      await tapAt(tester, aside);
      expect(opened, hasLength(2));
      expect(mapTaps, 1);
    });
  }
}
