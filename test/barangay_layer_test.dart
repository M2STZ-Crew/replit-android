import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:replit/api/map_cache.dart';
import 'package:replit/models/area_view.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/barangay_layer.dart';
import 'package:replit/widgets/map_layer_gate.dart';
import 'package:replit/widgets/map_marker.dart';
import 'package:replit/widgets/map_notes.dart';

/// v1.12.57 (backend v1.12.45), 19 Nov 2026: every fire in its barangay, and
/// "barangay map outline ... displayed as a clean layer so you can
/// color-code and highlight fire risk zones", with Pasay's eight High zones,
/// research-based, never a BFP designation. v2.0.4 (backend v1.12.60): an
/// estimate for the rest of Metro Manila, which says that it is one.
const _centre = LatLng(14.5378, 121.0014);
const _estimated = LatLng(14.5328, 121.0014);

String _square(LatLng c, [double d = 0.0025]) => jsonEncode({
  'type': 'MultiPolygon',
  'coordinates': [
    [
      [
        [c.longitude - d, c.latitude - d],
        [c.longitude + d, c.latitude - d],
        [c.longitude + d, c.latitude + d],
        [c.longitude - d, c.latitude + d],
        [c.longitude - d, c.latitude - d],
      ],
    ],
  ],
});

Map<String, dynamic> _barangay(
  String number,
  int zone,
  LatLng at, {
  Map<String, dynamic>? risk,
}) => {
  'pcode': 'PH13076050$number',
  'name': 'Barangay $number',
  'kind': 'numbered',
  'number': number,
  'zone': zone,
  'district': null,
  'city': 'Pasay',
  'area_geojson': _square(at),
  'fire_risk': risk,
};

final _rows = [
  _barangay('76', 10, _centre),
  _barangay(
    '51',
    8,
    const LatLng(14.5428, 121.0014),
    risk: {
      'level': 'High',
      'estimate': false,
      'label': 'High fire-risk zone (research-based)',
    },
  ),
  {
    'pcode': 'PH1303901001',
    'name': 'Barangay 1',
    'kind': 'numbered',
    'number': '1',
    'zone': 1,
    'district': 'Tondo',
    'city': 'Manila',
    'area_geojson': _square(_estimated),
    'fire_risk': {
      'level': 'High',
      'estimate': true,
      'label': 'High fire risk (estimate, not from BFP)',
    },
  },
];

Future<void> _pumpMap(
  WidgetTester tester, {
  required double zoom,
  required bool outlines,
  required bool risk,
  LatLng centre = _centre,
}) async {
  tester.view.physicalSize = const Size(402, 874);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final pal = AppPalette.dark;
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: FlutterMap(
          // A new map each time: a map keeps its first camera.
          key: UniqueKey(),
          options: MapOptions(initialCenter: centre, initialZoom: zoom),
          children: [
            BarangayLayer(
              shapes: BarangayShapes.from(_rows, pal),
              outlines: outlines,
              risk: risk,
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pump();
}

Iterable<PolygonLayer> _layers(WidgetTester tester) => tester
    .widgetList<PolygonLayer>(find.byWidgetPredicate((w) => w is PolygonLayer));

void main() {
  test('a barangay is said the way a fire’s full place says it', () {
    expect(barangayPlace(_rows.first), 'Barangay 76 Zone 10, Pasay');
    expect(
      barangayPlace({
        'name': 'Barangay 70',
        'kind': 'numbered',
        'zone': 6,
        'district': 'Tondo',
        'city': 'Manila',
      }),
      'Barangay 70 Zone 6, Tondo, Manila',
    );
    expect(
      barangayPlace({'name': 'Bel-Air', 'kind': 'named', 'city': 'Makati'}),
      'Bel-Air, Makati',
    );
  });

  test('every barangay has an outline; only those at High risk are filled, '
      'an estimate more faintly', () {
    final shapes = BarangayShapes.from(_rows, AppPalette.dark);
    expect(shapes.outlines, hasLength(3));
    expect(shapes.outlines.first.color, isNull, reason: 'outlines only');
    final [listed, estimated] = shapes.highRisk;
    expect(listed.hitValue, (
      place: 'Barangay 51 Zone 8, Pasay',
      estimate: false,
    ));
    expect(estimated.hitValue, (
      place: 'Barangay 1 Zone 1, Tondo, Manila',
      estimate: true,
    ));
    expect(estimated.color!.a, lessThan(listed.color!.a));
    expect(listed.pattern, const StrokePattern.solid());
    expect(estimated.pattern, isNot(const StrokePattern.solid()));
  });

  test("a server before v1.12.60 says it of Pasay's as `risk`", () {
    final row = _barangay('51', 8, _centre)
      ..remove('fire_risk')
      ..['risk'] = {'zone_id': 8, 'level': 'High'};
    final shapes = BarangayShapes.from([row], AppPalette.dark);
    expect(shapes.highRisk.single.hitValue!.estimate, isFalse);
  });

  testWidgets('outlines wait for street level; the High zones show always', (
    tester,
  ) async {
    await _pumpMap(tester, zoom: 12, outlines: true, risk: true);
    expect(_layers(tester).map((l) => l.polygons.length), [2]);

    await _pumpMap(tester, zoom: 15, outlines: true, risk: true);
    expect(_layers(tester).map((l) => l.polygons.length), [3, 2]);

    await _pumpMap(tester, zoom: 15, outlines: false, risk: false);
    expect(_layers(tester), isEmpty);
  });

  for (final (at, said) in [
    (
      const LatLng(14.5428, 121.0014),
      'Barangay 51 Zone 8, Pasay · High fire-risk zone (research-based)',
    ),
    (
      _estimated,
      'Barangay 1 Zone 1, Tondo, Manila · '
          'High fire risk (estimate, not from BFP)',
    ),
  ]) {
    testWidgets('a tap says what it is, and from whom: $said', (tester) async {
      await _pumpMap(tester, zoom: 15, outlines: false, risk: true, centre: at);
      await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
      await tester.pump();
      expect(find.text(said), findsOneWidget);
    });
  }

  group('an estimate in view says that it is one', () {
    const words = 'High fire risk (estimate, not from BFP)';
    late MapNotes notes;
    late MapController map;

    /// A map as the screens have it: its notes in their own column over it.
    Future<void> show(
      WidgetTester tester, {
      required LatLng centre,
      double zoom = 17,
      bool risk = true,
      bool outlines = false,
      List<PlaceMarker> places = const [],
    }) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Stack(
              children: [
                FlutterMap(
                  mapController: map,
                  options: MapOptions(initialCenter: centre, initialZoom: zoom),
                  children: [
                    if (outlines || risk)
                      BarangayLayer(
                        shapes: BarangayShapes.from(_rows, AppPalette.dark),
                        outlines: outlines,
                        risk: risk,
                        notes: notes,
                      ),
                    ZoomGatedMarkers(places: places, notes: notes),
                  ],
                ),
                Positioned(left: 24, top: 200, child: MapNotesView(notes)),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
    }

    setUp(() {
      notes = MapNotes();
      map = MapController();
    });
    tearDown(() {
      notes.dispose();
      map.dispose();
    });

    testWidgets('from the start, and only while one is in view', (
      tester,
    ) async {
      await show(tester, centre: _estimated);
      expect(find.text(words), findsOneWidget);
      expect(find.byType(EstimateMark), findsOneWidget);

      // Pasay's list is not an estimate.
      map.move(const LatLng(14.5490, 121.0014), 17);
      await tester.pump();
      await tester.pump();
      expect(find.text(words), findsNothing);

      map.move(_estimated, 17);
      await tester.pump();
      await tester.pump();
      expect(find.text(words), findsOneWidget);
    });

    testWidgets('not while Risk zones is off, on its own or with Barangays', (
      tester,
    ) async {
      await show(tester, centre: _estimated);
      await show(tester, centre: _estimated, risk: false, outlines: true);
      expect(find.text(words), findsNothing);

      await show(tester, centre: _estimated);
      expect(find.text(words), findsOneWidget);
      await show(tester, centre: _estimated, risk: false);
      expect(find.text(words), findsNothing);
    });

    testWidgets('under the hint to zoom in, which has its place there too', (
      tester,
    ) async {
      final hint = find.text('Zoom in to see the places you turned on');
      await show(
        tester,
        centre: _estimated,
        zoom: 12,
        places: [
          const PlaceMarker(
            point: _centre,
            marker: MapMarker(kind: MapMarkerKind.shelter, label: 'S-1'),
          ),
        ],
      );
      expect(hint, findsOneWidget);
      expect(
        tester.getRect(find.byKey(const ValueKey('zoom-in-hint'))).bottom,
        lessThan(
          tester.getRect(find.byKey(const ValueKey('risk-estimate-note'))).top,
        ),
      );

      map.move(_estimated, 14);
      await tester.pump();
      await tester.pump();
      expect(hint, findsNothing);
      expect(find.text(words), findsOneWidget);
    });

    testWidgets('a touch on it is the map’s', (tester) async {
      await show(tester, centre: _estimated);
      await tester.tapAt(tester.getCenter(find.text(words)));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Barangay 1 Zone 1, Tondo, Manila · $words'), findsOne);
    });
  });

  test('the layer is kept on the phone for offline maps', () {
    expect(MapCache.layers, contains('barangays'));
  });

  test("an incident's full place comes from the server when it has one", () {
    final named = AreaView({
      'id': 'a1',
      'designation': 'Near F. Victor St., Brgy 76, Pasay',
      'place_line': 'Near F. Victor Street, Barangay 76 Zone 10, Pasay',
    });
    expect(
      named.placeLine,
      'Near F. Victor Street, Barangay 76 Zone 10, Pasay',
    );
    expect(named.name, 'Near F. Victor St., Brgy 76, Pasay');
    final older = AreaView({'id': 'a2', 'designation': 'Near Taft Avenue'});
    expect(older.placeLine, isNull);
  });
}
