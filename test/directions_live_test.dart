import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/location/live_position.dart';
import 'package:replit/location/route_progress.dart';
import 'package:replit/navigation/nav_route.dart';
import 'package:replit/navigation/routing_service.dart';
import 'package:replit/navigation/voice_guide.dart';
import 'package:replit/screens/directions_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/app_icons.dart';
import 'package:replit/widgets/drag_down_sheet.dart';

import 'navigation_test.dart' as nt;

const _start = LatLng(14.5378, 121.0014);

/// [north] metres north of the start, [east] metres east (as navigation_test).
LatLng at(double north, {double east = 0}) => nt.at(north, east: east);

/// A phone standing at the start with a 5 m fix.
class _StartGeo extends GeolocatorPlatform {
  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => Position(
    latitude: _start.latitude,
    longitude: _start.longitude,
    timestamp: DateTime.now(),
    accuracy: 5,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

/// Says nothing aloud; remembers what it would have said.
class _Voice extends VoiceGuide {
  final List<String> said = [];

  @override
  Future<void> speak(String text) async => said.add(text);

  @override
  Future<void> stop() async {}
}

/// Directions as Google Maps gives them.
void main() {
  group('where you are along a route', () {
    // An L-shaped walk: 1 km north, then 1 km east.
    final route = [at(0), at(1000), at(1000, east: 1000)];

    test('at the start the whole route is left', () {
      final p = RouteProgress.of(route, at(0));
      expect(p.remainingMetres, closeTo(2000, 10));
      expect(p.offRouteMetres, closeTo(0, 1));
    });

    test('halfway up the first leg, 1.5 km are left', () {
      final p = RouteProgress.of(route, at(500));
      expect(p.remainingMetres, closeTo(1500, 10));
      expect(p.segment, 0);
    });

    test('on the second leg, only its rest counts', () {
      final p = RouteProgress.of(route, at(1000, east: 700));
      expect(p.remainingMetres, closeTo(300, 10));
      expect(p.segment, 1);
    });

    test('off to the side, the step back is counted and measured', () {
      final p = RouteProgress.of(route, at(500, east: 120));
      expect(p.offRouteMetres, closeTo(120, 3));
      expect(p.remainingMetres, closeTo(1500 + 120, 12));
    });

    test('the walked part and the part ahead meet where you are', () {
      final p = RouteProgress.of(route, at(500));
      expect(p.behind(route).last, p.ahead(route).first);
      expect(p.ahead(route).last, route.last);
    });

    test('a search window keeps a place on the part of the route searched', () {
      // A route that comes back past its own start: 1 km north and back.
      final there = [at(0), at(1000), at(0, east: 20)];
      final p = RouteProgress.of(there, at(100), fromSegment: 1, toSegment: 1);
      expect(p.segment, 1, reason: 'not pulled back onto the way out');
    });
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> moveTo(WidgetTester tester, LatLng p) async {
    LivePosition.instance.offer(p, accuracy: 5, speed: 8, heading: 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  group('to a shelter, on foot', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      GeolocatorPlatform.instance = _StartGeo();
    });

    /// A straight 2 km walk north, at walking pace.
    Future<RouteSet> fetch(LatLng from, LatLng to, {double? headingDeg}) async {
      return RouteSet(
        routes: parseRoutes(
          nt.answer([
            (
              points: [from, to],
              steps: [
                nt.step('depart', from, distance: 2000, duration: 2000 / 1.39),
                nt.step('arrive', to),
              ],
              duration: 2000 / 1.39,
              summary: '',
              congestion: null,
              typical: null,
            ),
          ]),
        ),
        provider: 'mapbox',
        trafficAware: false,
      );
    }

    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final dest = at(2000);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: DirectionsScreen(
            destLat: dest.latitude,
            destLng: dest.longitude,
            destName: 'Pasay Sports Complex',
            originLat: _start.latitude,
            originLng: _start.longitude,
            fetchRoute: fetch,
            voice: _Voice(),
          ),
        ),
      );
      await settle(tester);
    }

    testWidgets('the distance and minutes count down as you walk', (
      tester,
    ) async {
      await pump(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('2.0 km'), findsOneWidget);
      expect(find.text('~24 min'), findsOneWidget);

      await moveTo(tester, at(800));
      expect(find.text('1.2 km'), findsOneWidget);
      expect(find.text('~15 min'), findsOneWidget);

      await moveTo(tester, at(1700));
      expect(find.text('300 m'), findsOneWidget);
    });

    testWidgets('the part already walked fades behind you', (tester) async {
      await pump(tester);
      await moveTo(tester, at(800));
      final layer = tester.widget<PolylineLayer>(find.byType(PolylineLayer));
      expect(layer.polylines, hasLength(2), reason: 'walked + ahead');
      expect(layer.polylines.last.points.last, at(2000));
    });

    testWidgets('off the route, it says so', (tester) async {
      await pump(tester);
      await moveTo(tester, at(600, east: 200));
      expect(
        find.text('You are off the route. We will find you a new one.'),
        findsOneWidget,
      );
    });

    testWidgets('Start follows and turns with you; Stop lets go', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.text('START'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('STOP'), findsOneWidget);
      expect(find.text('ON YOUR WAY'), findsOneWidget);
      expect(find.byIcon(AppIcons.explore), findsOneWidget, reason: 'compass');

      await tester.tap(find.text('STOP'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('START'), findsOneWidget);
      expect(find.byIcon(AppIcons.locationSearching), findsOneWidget);
    });

    testWidgets('at the shelter it says you have arrived', (tester) async {
      await pump(tester);
      await moveTo(tester, at(1985));
      expect(find.text('YOU HAVE ARRIVED'), findsOneWidget);
      expect(find.text('START'), findsNothing);
    });
  });

  group('to a fire, by road', () {
    late List<LatLng> askedTo;
    late List<dynamic> offered;
    late bool traffic;
    late bool failing;
    late _Voice voice;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      GeolocatorPlatform.instance = _StartGeo();
      askedTo = [];
      offered = [nt.lRoute];
      traffic = true;
      failing = false;
      voice = _Voice();
    });

    Future<RouteSet> fetch(LatLng from, LatLng to, {double? headingDeg}) async {
      askedTo.add(to);
      if (failing) throw Exception('no route');
      return RouteSet(
        routes: parseRoutes(nt.answer(offered.cast())),
        provider: traffic ? 'mapbox' : 'osrm',
        trafficAware: traffic,
      );
    }

    Future<void> pump(
      WidgetTester tester, {
      Future<LatLng?> Function()? refresh,
      FireRun? run,
    }) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final fire = at(1000, east: 1000);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: DirectionsScreen(
            destLat: fire.latitude,
            destLng: fire.longitude,
            destName: 'Area 7',
            to: DirectionsTo.fire,
            fetchRoute: fetch,
            refreshDestination: refresh,
            voice: voice,
            run: run,
          ),
        ),
      );
      await settle(tester);
    }

    testWidgets('C10: the run starts at once, with no route to choose first', (
      tester,
    ) async {
      await pump(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Choose a route'), findsNothing);
      expect(find.text('START NAVIGATION'), findsNothing);
      expect(find.text('Turn right onto Gil Puyat Avenue'), findsOneWidget);
      expect(
        find.byType(CircleLayer),
        findsNWidgets(2),
        reason: 'the Area radius, and its 100 m ripple (v1.12.58)',
      );
      expect(voice.said, isNotEmpty, reason: 'guidance is on from the start');
      await moveTo(tester, at(1000));
      expect(find.text('1.0 km, about 2 min'), findsOneWidget);
    });

    testWidgets('the lanes for the turn show from 500 m out, and the driver '
        'hears them (V14 §4.9.2)', (tester) async {
      final steps = [...nt.lRoute.steps];
      steps[1] = {
        ...steps[1],
        'intersections': [
          {
            'lanes': [
              {
                'indications': ['straight'],
                'valid': false,
              },
              {
                'indications': ['straight', 'right'],
                'valid': true,
                'valid_indication': 'right',
              },
              {
                'indications': ['right'],
                'valid': true,
              },
            ],
          },
        ],
      };
      offered = [
        (
          points: nt.lRoute.points,
          steps: steps,
          duration: nt.lRoute.duration,
          summary: nt.lRoute.summary,
          congestion: nt.lRoute.congestion,
          typical: nt.lRoute.typical,
        ),
      ];
      await pump(tester);
      await tester.pump(const Duration(milliseconds: 100));
      await moveTo(tester, at(100));
      expect(find.byKey(const ValueKey('lane-strip')), findsNothing);
      await moveTo(tester, at(750));
      expect(find.byKey(const ValueKey('lane-strip')), findsOneWidget);
      expect(find.text('Use the right two lanes'), findsOneWidget);
      expect(
        voice.said.where((s) => s.contains('Stay in the right two lanes')),
        isNotEmpty,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('without traffic data, it says the times are estimates', (
      tester,
    ) async {
      traffic = false;
      await pump(tester);
      expect(
        find.text('No live traffic data — times are estimates.'),
        findsOneWidget,
      );
      expect(find.text('Times include live traffic.'), findsNothing);
      expect(
        find.textContaining('cannot check street width'),
        findsOneWidget,
        reason: 'the backup router has no truck width limit',
      );
    });

    testWidgets('R06: the quickest in coral, one other way in grey; one tap '
        'switches, and the old route turns grey (R06b)', (tester) async {
      offered = [nt.longRoute, nt.lRoute];
      await pump(tester);
      List<LatLng> grey() => tester
          .widget<PolylineLayer<bool>>(find.byType(PolylineLayer<bool>))
          .polylines
          .single
          .points;
      expect(grey().last, at(3000), reason: 'the long way, in grey');
      expect(find.text('+3 min · via EDSA'), findsOneWidget);
      expect(find.text('Tap the grey line to switch'), findsOneWidget);

      voice.said.clear();
      await tester.tap(find.byKey(const ValueKey('route-alternative')));
      await tester.pump();
      expect(find.text('Switched · 7 min via EDSA'), findsOneWidget);
      expect(find.text('The old route is now the grey line'), findsOneWidget);
      expect(grey().last, at(1000, east: 1000), reason: 'now the other');
      expect(voice.said, isNotEmpty, reason: 'guidance follows the new route');
    });

    testWidgets('the trip panel drags down out of the way, and back up', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      DragDownSheetState sheet() =>
          tester.state(find.byKey(const ValueKey('run-panel')));
      expect(sheet().isOpen, isTrue);

      await tester.fling(find.text('AREA 7'), const Offset(0, 300), 1200);
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 400));
      expect(sheet().isOpen, isFalse, reason: 'folded to its status row');
      expect(find.bySemanticsLabel('Show the trip details'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Show the trip details'));
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 400));
      expect(sheet().isOpen, isTrue);
      handle.dispose();
    });

    testWidgets('R06d: with one way only, it says to keep to it', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('No other route right now'), findsOneWidget);
      expect(find.text('Keep to the coral line'), findsOneWidget);
      expect(find.byType(PolylineLayer<bool>), findsNothing);
    });

    testWidgets('R06e: no road route — no line, where to head, and Try again', (
      tester,
    ) async {
      failing = true;
      await pump(tester);
      expect(find.text("Couldn't load a route"), findsOneWidget);
      expect(find.text('Head to Area 7'), findsOneWidget);
      expect(
        find.text('Turn-by-turn returns when a route loads'),
        findsOneWidget,
      );
      expect(find.textContaining('straight line'), findsOneWidget);
      expect(find.byType(PolylineLayer), findsNothing, reason: 'no line');

      failing = false;
      await tester.tap(find.text('Try again'));
      await settle(tester);
      expect(find.text("Couldn't load a route"), findsNothing);
      expect(find.text('Turn right onto Gil Puyat Avenue'), findsOneWidget);
    });

    testWidgets('Start: the next turn in the banner, counting down, then the '
        'next; the voice says each', (tester) async {
      await pump(tester);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Turn right onto Gil Puyat Avenue'), findsOneWidget);
      expect(find.text('1.0 km'), findsWidgets);
      expect(
        voice.said.first,
        'In 1.0 kilometres, turn right onto Gil Puyat Avenue',
      );

      await moveTo(tester, at(800));
      final distance = tester.widget<Text>(
        find.byKey(const ValueKey('maneuver-distance')),
      );
      expect(distance.data, '200 m');
      expect(
        voice.said.last,
        'In 200 metres, turn right onto Gil Puyat Avenue.',
      );

      await moveTo(tester, at(1000, east: 60));
      expect(find.text('You have arrived at the fire'), findsOneWidget);
    });

    testWidgets('looking around the map stops following; Re-centre brings the '
        'navigation view back', (tester) async {
      await pump(tester);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('recentre')), findsNothing);

      await tester.drag(find.byType(FlutterMap), const Offset(0, 140));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('recentre')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('recentre')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('recentre')), findsNothing);
      expect(
        find.byIcon(AppIcons.explore),
        findsOneWidget,
        reason: 'heading-up',
      );
    });

    testWidgets('the destination follows the incident as reports move it', (
      tester,
    ) async {
      final moved = at(1000, east: 1300);
      await pump(tester, refresh: () async => moved);
      expect(askedTo, [at(1000, east: 1000)]);
      await tester.pump(DirectionsScreen.destinationEvery);
      await tester.pump();
      expect(askedTo.last, moved);
    });

    testWidgets('within 100 m it says you are at the fire', (tester) async {
      await pump(tester);
      await moveTo(tester, at(1000, east: 920));
      expect(find.text('You are at the fire'), findsOneWidget);
    });

    group('the run panel (06 · C10)', () {
      late int arrivals;
      late String status;

      setUp(() {
        arrivals = 0;
        status = 'en_route';
      });

      FireRun run({bool responding = true}) => FireRun(
        areaId: 'a1',
        areaName: 'Area 1.2',
        place: 'F. Victor Street, Barangay 76',
        markArrived: responding ? () async => arrivals++ : null,
        readArea: () async => {
          'status': status,
          'centroid_lat': at(1000, east: 1000).latitude,
          'centroid_lng': at(1000, east: 1000).longitude,
        },
      );

      testWidgets('says where, how far and the Area, and I’m at the scene '
          'marks it', (tester) async {
        await pump(tester, run: run());
        await settle(tester);
        expect(find.bySemanticsLabel('Status: On route'), findsOneWidget);
        expect(find.text('F. VICTOR STREET, BARANGAY 76'), findsOneWidget);
        expect(find.text('2.0 km, about 4 min — Area 1.2'), findsOneWidget);
        expect(
          find.bySemanticsLabel('Heading up — tap for north up'),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel('Map layers'), findsOneWidget);
        expect(find.byKey(const ValueKey('maneuver-text')), findsOneWidget);
        expect(find.semantics.byLabel(RegExp('^Voice guidance')), findsOne);
        // Figma RES-06: "I'm at the scene" (a team that cannot decline is
        // marked on scene at once).
        await tester.tap(find.text('I’M AT THE SCENE'));
        await settle(tester);
        expect(arrivals, 1);
      });

      testWidgets('someone not responding has no I’m at the scene', (
        tester,
      ) async {
        await pump(tester, run: run(responding: false));
        await settle(tester);
        expect(find.text('I’M AT THE SCENE'), findsNothing);
        expect(find.text('END NAVIGATION'), findsOneWidget);
      });

      testWidgets('once the Area is on scene, Mark arrived goes', (
        tester,
      ) async {
        status = 'arrived';
        await pump(tester, run: run());
        await settle(tester);
        expect(find.bySemanticsLabel('Status: Arrived'), findsOneWidget);
        expect(find.text('MARK ARRIVED'), findsNothing);
      });

      /// The directions pushed over a page, as the app opens them, so
      /// leaving them can be seen.
      Future<void> pushOver(WidgetTester tester, FireRun run) async {
        tester.view.physicalSize = const Size(402, 874);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final fire = at(1000, east: 1000);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildAppTheme(),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => DirectionsScreen(
                          destLat: fire.latitude,
                          destLng: fire.longitude,
                          destName: 'Area 1.2',
                          to: DirectionsTo.fire,
                          fetchRoute: fetch,
                          voice: voice,
                          run: run,
                        ),
                      ),
                    ),
                    child: const Text('LIVE'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('LIVE'));
        await settle(tester);
        await settle(tester);
      }

      testWidgets('reaching the fire ends navigation and marks arrived by '
          'itself', (tester) async {
        await pushOver(tester, run());
        await settle(tester);
        await moveTo(tester, at(1000, east: 950));
        await settle(tester);
        expect(arrivals, 1, reason: 'nobody pressed Mark arrived');
        await tester.pumpAndSettle();
        expect(find.byType(DirectionsScreen), findsNothing, reason: 'it ends');
        expect(find.text('You are on scene. Marked arrived.'), findsOneWidget);
      });

      testWidgets('already on scene by the GPS check counts as arrived', (
        tester,
      ) async {
        await pushOver(
          tester,
          FireRun(
            areaId: 'a1',
            areaName: 'Area 1.2',
            markArrived: () async {
              status = 'arrived'; // the server moved it a moment ago
              throw ApiException(
                409,
                "Cannot move an incident from 'arrived' to 'arrived'.",
              );
            },
            readArea: () async => {
              'status': status,
              'centroid_lat': at(1000, east: 1000).latitude,
              'centroid_lng': at(1000, east: 1000).longitude,
            },
          ),
        );
        await settle(tester);
        await moveTo(tester, at(1000, east: 950));
        await settle(tester);
        await tester.pumpAndSettle();
        expect(find.byType(DirectionsScreen), findsNothing);
        expect(find.text('You are on scene.'), findsOneWidget);
      });

      testWidgets('someone not responding just stops at the fire', (
        tester,
      ) async {
        await pump(tester, run: run(responding: false));
        await settle(tester);
        await moveTo(tester, at(1000, east: 950));
        await settle(tester);
        expect(find.text('You are at the fire — Area 1.2'), findsOneWidget);
        expect(find.text('DONE'), findsOneWidget, reason: 'navigation ended');
        expect(arrivals, 0);
      });

      testWidgets('north up, then heading up again', (tester) async {
        await pump(tester, run: run());
        await settle(tester);
        await tester.tap(
          find.bySemanticsLabel('Heading up — tap for north up'),
        );
        await settle(tester);
        expect(
          find.bySemanticsLabel('North up — tap for heading up'),
          findsOneWidget,
        );
      });
    });
  });
}
