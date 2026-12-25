import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:replit/api/map_cache.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/models/area_view.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/barangay_layer.dart';
import 'package:replit/widgets/map_layer_gate.dart';
import 'package:replit/widgets/map_marker.dart';
import 'package:replit/widgets/map_notes.dart';

/// v1.12.57 (backend v1.12.45), 19 Nov 2026: every fire in its barangay, and
/// "barangay map outline ... displayed as a clean layer so you can
/// color-code and highlight fire risk zones". v2.0.9 (backend v1.12.63), 25
/// Dec 2026: every barangay by its level, "high = red, medium = orange, low =
/// yellow", and no "estimate, not from BFP" over the map.
const _low = LatLng(14.5378, 121.0014);
const _high = LatLng(14.5428, 121.0014);
const _medium = LatLng(14.5328, 121.0014);

/// Nobody was counted there: no level.
const _none = LatLng(14.5278, 121.0014);

String _square(LatLng c, {double d = 0.0025, double hole = 0}) {
  List<List<double>> ring(double d) => [
    [c.longitude - d, c.latitude - d],
    [c.longitude + d, c.latitude - d],
    [c.longitude + d, c.latitude + d],
    [c.longitude - d, c.latitude + d],
    [c.longitude - d, c.latitude - d],
  ];
  return jsonEncode({
    'type': 'MultiPolygon',
    'coordinates': [
      // Both rings the same way round: the hole must be one all the same.
      [ring(d), if (hole > 0) ring(hole)],
    ],
  });
}

Map<String, dynamic> _barangay(
  String number,
  int zone,
  LatLng at,
  String? level, {
  double hole = 0,
}) => {
  'pcode': 'PH13076050$number',
  'name': 'Barangay $number',
  'kind': 'numbered',
  'number': number,
  'zone': zone,
  'district': null,
  'city': 'Pasay',
  'area_geojson': _square(at, hole: hole),
  'fire_level': level,
};

final _rows = [
  _barangay('76', 10, _low, 'low'),
  _barangay('51', 8, _high, 'high', hole: 0.001),
  {
    'pcode': 'PH1303901001',
    'name': 'Barangay 1',
    'kind': 'numbered',
    'number': '1',
    'zone': 1,
    'district': 'Tondo',
    'city': 'Manila',
    'area_geojson': _square(_medium),
    'fire_level': 'medium',
  },
  _barangay('90', 11, _none, null),
];

/// A spot of the high one that is not in its hole.
const _inHigh = LatLng(14.5428, 121.0014 + 0.0018);

void main() {
  late MapNotes notes;
  late MapController map;

  setUp(() {
    notes = MapNotes();
    map = MapController();
  });
  tearDown(() {
    notes.dispose();
    map.dispose();
  });

  /// A map as the screens have it: its notes in their own column over it.
  Future<void> show(
    WidgetTester tester, {
    LatLng centre = _low,
    double zoom = 15,
    bool risk = true,
    bool outlines = false,
    List<Map<String, dynamic>>? rows,
    List<PlaceMarker> places = const [],
    Size size = const Size(402, 874),
    bool light = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final pal = light ? AppPalette.light : AppPalette.dark;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(pal),
        home: Scaffold(
          body: Stack(
            children: [
              RepaintBoundary(
                child: FlutterMap(
                  key: const ValueKey('map'),
                  mapController: map,
                  options: MapOptions(
                    initialCenter: centre,
                    initialZoom: zoom,
                    backgroundColor: Colors.black,
                  ),
                  children: [
                    if (outlines || risk)
                      BarangayLayer(
                        shapes: BarangayShapes.from(rows ?? _rows, pal),
                        outlines: outlines,
                        risk: risk,
                        notes: notes,
                      ),
                    ZoomGatedMarkers(places: places, notes: notes),
                  ],
                ),
              ),
              Positioned(
                left: 24,
                right: 86,
                top: 200,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: MapNotesView(notes),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// The colour the map has at a place, on its black ground.
  Future<Color> colourAt(WidgetTester tester, LatLng at) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find
          .ancestor(
            of: find.byKey(const ValueKey('map')),
            matching: find.byType(RepaintBoundary),
          )
          .first,
    );
    final spot = map.camera.latLngToScreenOffset(at);
    late ui.Image image;
    late ByteData bytes;
    await tester.runAsync(() async {
      image = await boundary.toImage();
      bytes = (await image.toByteData())!;
    });
    final i = (spot.dy.round() * image.width + spot.dx.round()) * 4;
    final colour = Color.fromARGB(
      255,
      bytes.getUint8(i),
      bytes.getUint8(i + 1),
      bytes.getUint8(i + 2),
    );
    image.dispose();
    return colour;
  }

  Color washed(FireRisk risk, AppPalette pal) => Color.alphaBlend(
    risk.tone(pal).withValues(alpha: risk.wash),
    const Color(0xFF000000),
  );

  void expectNear(Color seen, Color meant, String what) {
    for (final (a, b) in [
      (seen.r, meant.r),
      (seen.g, meant.g),
      (seen.b, meant.b),
    ]) {
      expect(a, closeTo(b, 0.02), reason: '$what: $seen, not $meant');
    }
  }

  final painted = find.byWidgetPredicate(
    (w) => w is CustomPaint && w.painter is RiskPainter,
  );
  Iterable<PolygonLayer> outlined(WidgetTester tester) =>
      tester.widgetList<PolygonLayer>(
        find.byWidgetPredicate((w) => w is PolygonLayer),
      );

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

  test('a level is what the server says; an older one names only the high', () {
    expect(FireRisk.ofBarangay({'fire_level': 'high'}), FireRisk.high);
    expect(FireRisk.ofBarangay({'fire_level': 'medium'}), FireRisk.medium);
    expect(FireRisk.ofBarangay({'fire_level': 'low'}), FireRisk.low);
    expect(FireRisk.ofBarangay({'fire_level': null}), isNull);
    // v1.12.60 to v1.12.62, and before that Pasay's alone.
    expect(
      FireRisk.ofBarangay({
        'fire_risk': {'level': 'High', 'estimate': true},
      }),
      FireRisk.high,
    );
    expect(
      FireRisk.ofBarangay({
        'risk': {'zone_id': 8, 'level': 'High'},
      }),
      FireRisk.high,
    );
    expect(FireRisk.of('critical'), FireRisk.high, reason: "an Admin's zone");
    expect(FireRisk.of('something else'), isNull);
  });

  test('each barangay is found by a spot in it, and not by its hole', () {
    final shapes = BarangayShapes.from(_rows, AppPalette.dark);
    expect(shapes.outlines, hasLength(4), reason: 'every one has a border');
    expect(shapes.outlines.first.color, isNull, reason: 'outlines only');
    expect(shapes.places, hasLength(3));
    expect(shapes.at(_low)!.place, 'Barangay 76 Zone 10, Pasay');
    expect(shapes.at(_medium)!.risk, FireRisk.medium);
    expect(shapes.at(_inHigh)!.risk, FireRisk.high);
    expect(shapes.at(_high), isNull, reason: 'the hole in it');
    expect(shapes.at(_none), isNull);
    expect(shapes.at(const LatLng(14.6, 121.1)), isNull);
  });

  for (final light in [false, true]) {
    testWidgets('high is red, medium orange and low yellow, at any zoom '
        '(${light ? 'light' : 'dark'})', (tester) async {
      final pal = light ? AppPalette.light : AppPalette.dark;
      for (final zoom in [12.0, 15.0]) {
        await show(tester, zoom: zoom, light: light);
        map.move(_low, zoom);
        await tester.pump();
        for (final (at, risk) in [
          (_low, FireRisk.low),
          (_medium, FireRisk.medium),
          (_inHigh, FireRisk.high),
        ]) {
          expectNear(
            await colourAt(tester, at),
            washed(risk, pal),
            '${risk.name} at zoom $zoom',
          );
        }
        expectNear(await colourAt(tester, _none), Colors.black, 'no level');
        expectNear(await colourAt(tester, _high), Colors.black, 'the hole');
      }
      // Red, orange and yellow, by hue.
      double hue(Color c) => HSVColor.fromColor(c).hue;
      expect(hue(pal.riskHigh), lessThan(8));
      expect(hue(pal.riskMedium), inInclusiveRange(28, 40));
      expect(hue(pal.riskLow), inInclusiveRange(46, 56));
    });
  }

  testWidgets('it stays on its streets when the map is turned', (tester) async {
    await show(tester);
    map.moveAndRotate(_low, 15, 40);
    await tester.pump();
    final pal = AppPalette.dark;
    expectNear(
      await colourAt(tester, _medium),
      washed(FireRisk.medium, pal),
      'medium, turned',
    );
    expectNear(
      await colourAt(tester, _inHigh),
      washed(FireRisk.high, pal),
      'high, turned',
    );
  });

  testWidgets('outlines wait for street level; the levels show always', (
    tester,
  ) async {
    await show(tester, zoom: 12, outlines: true);
    expect(painted, findsOneWidget);
    expect(outlined(tester), isEmpty);

    map.move(_low, 15);
    await tester.pump();
    expect(painted, findsOneWidget);
    expect(outlined(tester).single.polygons, hasLength(4));

    await show(tester, risk: false);
    expect(painted, findsNothing);
    expect(outlined(tester), isEmpty);
  });

  group('a tap', () {
    Future<void> tapAt(WidgetTester tester, LatLng at) async {
      await tester.tapAt(map.camera.latLngToScreenOffset(at));
      // The map waits this long for a second tap.
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
    }

    for (final (at, said) in [
      (_inHigh, 'Barangay 51 Zone 8, Pasay · High fire risk'),
      (_medium, 'Barangay 1 Zone 1, Tondo, Manila · Medium fire risk'),
      (_low, 'Barangay 76 Zone 10, Pasay · Low fire risk'),
    ]) {
      testWidgets('says "$said"', (tester) async {
        await show(tester);
        await tapAt(tester, at);
        expect(find.text(said), findsOneWidget);
      });
    }

    testWidgets('says nothing where there is no level, or with it off', (
      tester,
    ) async {
      await show(tester);
      await tapAt(tester, _none);
      expect(find.byType(SnackBar), findsNothing);
      await show(tester, risk: false, outlines: true);
      await tapAt(tester, _low);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('twice still zooms in, and says nothing', (tester) async {
      await show(tester);
      final at = map.camera.latLngToScreenOffset(_low);
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(map.camera.zoom, greaterThan(15.5));
      expect(find.byType(SnackBar), findsNothing);
    });
  });

  group('the legend', () {
    final legend = find.byType(RiskLegend);

    testWidgets('says what the colours mean while any is in view', (
      tester,
    ) async {
      await show(tester);
      expect(legend, findsOneWidget);
      for (final word in ['Fire risk', 'High', 'Medium', 'Low']) {
        expect(find.text(word), findsOneWidget);
      }
      expect(find.textContaining('BFP'), findsNothing);
      expect(find.textContaining('estimate'), findsNothing);

      map.move(const LatLng(14.4, 121.2), 15);
      await tester.pump();
      await tester.pump();
      expect(legend, findsNothing);

      map.move(_low, 15);
      await tester.pump();
      await tester.pump();
      expect(legend, findsOneWidget);
    });

    testWidgets('not while Risk zones is off, on its own or with Barangays', (
      tester,
    ) async {
      await show(tester);
      await show(tester, risk: false, outlines: true);
      expect(legend, findsNothing);

      await show(tester);
      expect(legend, findsOneWidget);
      await show(tester, risk: false);
      expect(legend, findsNothing);
    });

    testWidgets('under the hint to zoom in, which has its place there too', (
      tester,
    ) async {
      await show(
        tester,
        zoom: 12,
        places: [
          const PlaceMarker(
            point: _low,
            marker: MapMarker(kind: MapMarkerKind.shelter, label: 'S-1'),
          ),
        ],
      );
      expect(
        tester.getRect(find.byKey(const ValueKey('zoom-in-hint'))).bottom,
        lessThan(tester.getRect(legend).top),
      );
    });

    for (final language in AppLanguage.values) {
      testWidgets('fits the narrowest phone in ${language.name}', (
        tester,
      ) async {
        LanguageChoice.current.value = language;
        addTearDown(() => LanguageChoice.current.value = AppLanguage.en);
        await show(tester, size: const Size(320, 640));
        expect(tester.takeException(), isNull);
        expect(tester.getRect(legend).right, lessThanOrEqualTo(320 - 86));
        for (final risk in FireRisk.values) {
          expect(
            tester
                .renderObject<RenderParagraph>(
                  find.descendant(
                    of: find.text(risk.word),
                    matching: find.byType(RichText),
                  ),
                )
                .size
                .height,
            lessThan(24),
            reason: '"${risk.word}" stays on one line',
          );
        }
      });
    }

    testWidgets('a touch on it is the map’s', (tester) async {
      // The low one is under it.
      await show(tester, centre: const LatLng(14.5284, 121.0030));
      await tester.tapAt(tester.getCenter(legend));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.text('Barangay 76 Zone 10, Pasay · Low fire risk'), findsOne);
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
