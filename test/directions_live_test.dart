import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:async';

import 'package:replit/api/api_client.dart';
import 'package:replit/api/live_hub.dart';
import 'package:replit/api/live_refresh.dart';
import 'package:replit/location/last_place.dart';
import 'package:replit/location/live_position.dart';
import 'package:replit/location/responder_tracker.dart';
import 'package:replit/location/route_progress.dart';
import 'package:replit/navigation/nav_route.dart';
import 'package:replit/navigation/routing_service.dart';
import 'package:replit/navigation/voice_guide.dart';
import 'package:replit/screens/directions_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/app_icons.dart';
import 'package:replit/widgets/coordinator_kit.dart' show RadioRing;
import 'package:replit/widgets/design.dart' show AppButton;
import 'package:replit/widgets/drag_down_sheet.dart';
import 'package:replit/widgets/map_marker.dart';
import 'package:replit/widgets/you_are_here.dart';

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

/// A phone inside a building: its location is on, and it finds nothing. It may
/// still know where it [last] was.
class _LostGeo extends _StartGeo {
  _LostGeo({this.last});

  final LatLng? last;

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) =>
      Completer<Position>().future;

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => switch (last) {
    null => null,
    final at => Position(
      latitude: at.latitude,
      longitude: at.longitude,
      timestamp: DateTime.now().subtract(const Duration(minutes: 40)),
      accuracy: 20,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    ),
  };
}

/// The server's live line, in the test's hands.
class _Line implements LiveFeed {
  final StreamController<Map<String, dynamic>> _in =
      StreamController.broadcast();

  void say(Map<String, dynamic> message) => _in.add(message);

  @override
  final ValueNotifier<bool> live = ValueNotifier(true);

  @override
  final ValueNotifier<bool> denied = ValueNotifier(false);

  @override
  Stream<Map<String, dynamic>> get messages => _in.stream;

  @override
  void start() {}

  @override
  void pause() {}

  @override
  void resume() {}

  @override
  Future<void> dispose() => _in.close();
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
        find.text('You are off the route. Finding a new one.'),
        findsOneWidget,
      );
    });

    testWidgets('Start follows and turns with you; ending lets go', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('ROUTE TO SAFETY'), findsOneWidget);
      expect(find.text('On foot'), findsOneWidget);
      // The only way there is no choice: no ring, no "Fastest".
      expect(find.byType(RadioRing), findsNothing);
      expect(find.text('Fastest'), findsNothing);

      await tester.tap(find.text('START'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('END NAVIGATION'), findsOneWidget);
      expect(find.text('ON YOUR WAY'), findsOneWidget);
      expect(find.text('PASAY SPORTS COMPLEX'), findsOneWidget);
      expect(
        find.textContaining(
          RegExp(r'^2\.0 km, about 24 min — arrive \d+:\d\d [AP]M$'),
        ),
        findsOneWidget,
      );
      expect(find.byIcon(AppIcons.explore), findsOneWidget, reason: 'compass');

      await tester.tap(find.text('END NAVIGATION'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('START'), findsOneWidget);
      expect(find.byIcon(AppIcons.locationSearching), findsOneWidget);
    });

    testWidgets('at the shelter it says you have arrived', (tester) async {
      await pump(tester);
      await moveTo(tester, at(1985));
      expect(find.text('YOU HAVE ARRIVED'), findsOneWidget);
      expect(find.text('START'), findsNothing);
      expect(find.text('DONE'), findsOneWidget);
    });

    testWidgets('the trip stays in view when its panel is folded', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.text('START'));
      await settle(tester);
      // A walker's panel does not fold by itself, as a driver's does.
      await tester.pump(const Duration(seconds: 4));
      await settle(tester);
      final panel = tester.state<DragDownSheetState>(
        find.byKey(const ValueKey('run-panel')),
      );
      expect(panel.isOpen, isTrue);
      await tester.fling(
        find.text('PASAY SPORTS COMPLEX'),
        const Offset(0, 300),
        1200,
      );
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 400));
      expect(panel.isOpen, isFalse);
      final screen = tester.view.physicalSize.height;
      expect(
        tester.getBottomLeft(find.textContaining('2.0 km, about 24 min')).dy,
        lessThan(screen),
      );
    });
  });

  group('to a fire, by road', () {
    late List<LatLng> askedFrom;
    late List<LatLng> askedTo;
    late List<dynamic> offered;
    late bool traffic;
    late bool failing;
    late _Voice voice;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      GeolocatorPlatform.instance = _StartGeo();
      LivePosition.instance.fix.value = null;
      LivePosition.instance.here.value = null;
      askedFrom = [];
      askedTo = [];
      offered = [nt.lRoute];
      traffic = true;
      failing = false;
      voice = _Voice();
    });

    Future<RouteSet> fetch(LatLng from, LatLng to, {double? headingDeg}) async {
      askedFrom.add(from);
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
      bool choose = false,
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
            choose: choose,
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
        findsNWidgets(3),
        reason:
            'the Area radius, its 100 m ripple (v1.12.58), and how sure the '
            'GPS is around you',
      );
      expect(voice.said, isNotEmpty, reason: 'guidance is on from the start');
      await moveTo(tester, at(1000));
      expect(find.text('1.0 km, about 2 min'), findsOneWidget);
    });

    group('a Coordinator chooses the road first (Figma COO-09)', () {
      bool chosen(WidgetTester tester, int i) => tester
          .widget<RadioRing>(
            find.descendant(
              of: find.byKey(ValueKey('route-$i')),
              matching: find.byType(RadioRing),
            ),
          )
          .selected;

      testWidgets('every road as a card, the quickest marked and chosen; '
          'nothing is said until Start', (tester) async {
        offered = [nt.longRoute, nt.lRoute];
        await pump(
          tester,
          choose: true,
          run: const FireRun(
            areaId: 'a1',
            areaName: 'Near F. Victor Street',
            street: 'F. Victor Street',
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('ROUTE TO THE FIRE'), findsOneWidget);
        expect(find.text('NEAR F. VICTOR STREET'), findsOneWidget);
        expect(find.text('~7 min'), findsOneWidget);
        expect(find.text('via EDSA'), findsOneWidget);
        expect(find.text('~4 min'), findsOneWidget);
        expect(find.text('via Taft Avenue, Gil Puyat Avenue'), findsOneWidget);
        expect(find.text('Fastest'), findsOneWidget);
        expect([chosen(tester, 0), chosen(tester, 1)], [false, true]);
        expect(voice.said, isEmpty);
        expect(find.byKey(const ValueKey('maneuver-text')), findsNothing);
        expect(find.bySemanticsLabel('Back'), findsOneWidget);
        expect(
          find.text('No live traffic data — times are estimates.'),
          findsNothing,
          reason: 'said only when it is so',
        );

        // The other road is dotted grey until its card is tapped.
        List<LatLng> grey() => tester
            .widget<PolylineLayer<int>>(find.byType(PolylineLayer<int>))
            .polylines
            .single
            .points;
        expect(grey().last, at(3000));
        await tester.tap(find.byKey(const ValueKey('route-0')));
        await settle(tester);
        expect([chosen(tester, 0), chosen(tester, 1)], [true, false]);
        expect(grey().last, at(1000, east: 1000));
        expect(voice.said, isEmpty);

        await tester.tap(find.text('START'));
        await settle(tester);
        expect(find.byKey(const ValueKey('maneuver-text')), findsOneWidget);
        expect(voice.said, isNotEmpty);
        expect(find.byKey(const ValueKey('route-sheet')), findsNothing);
        // Ending it brings the roads back, to choose again.
        await tester.tap(find.text('END NAVIGATION'));
        await settle(tester);
        expect(find.text('ROUTE TO THE FIRE'), findsOneWidget);
        expect(chosen(tester, 0), isTrue);
      });

      testWidgets('a screen reader hears each road as one choice', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        offered = [nt.longRoute, nt.lRoute];
        await pump(tester, choose: true);
        expect(
          tester.getSemantics(
            find.bySemanticsLabel(
              RegExp(r'^~4 min, 2\.0 km, Fastest, via Taft Avenue'),
            ),
          ),
          isSemantics(
            isButton: true,
            hasCheckedState: true,
            isChecked: true,
            isInMutuallyExclusiveGroup: true,
            hasTapAction: true,
          ),
        );
        handle.dispose();
      });

      testWidgets('without traffic data it says so under the title', (
        tester,
      ) async {
        traffic = false;
        await pump(tester, choose: true);
        expect(
          find.textContaining('No live traffic data — times are estimates.'),
          findsOneWidget,
        );
      });

      testWidgets('no road route: it says so, and Start still heads there', (
        tester,
      ) async {
        failing = true;
        await pump(tester, choose: true);
        expect(find.text("Couldn't load a route"), findsOneWidget);
        expect(find.byType(RadioRing), findsNothing);
        expect(find.byType(PolylineLayer), findsNothing, reason: 'no line');
        await tester.tap(find.text('START'));
        await settle(tester);
        expect(find.text('Head to Area 7'), findsOneWidget);
      });

      // The sheet once grew over the whole screen, Back included.
      testWidgets('the smallest phone at the largest text: Back and Start both '
          'stay in reach', (tester) async {
        offered = [nt.longRoute, nt.lRoute, nt.lRoute];
        await pump(tester, choose: true);
        tester.view.physicalSize = const Size(320, 568);
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await settle(tester);
        expect(tester.takeException(), isNull);
        final sheet = find.byKey(const ValueKey('route-sheet'));
        expect(
          tester.getRect(find.bySemanticsLabel('Back')).bottom,
          lessThanOrEqualTo(tester.getRect(sheet).top),
        );
        final start = find.widgetWithText(AppButton, 'START');
        expect(tester.getRect(start).bottom, lessThanOrEqualTo(568));
        // The roads scroll between them.
        await tester.dragUntilVisible(
          find.byKey(const ValueKey('route-2')),
          find.byKey(const ValueKey('route-0')),
          const Offset(0, -60),
        );
        expect(tester.takeException(), isNull);
        await tester.tap(start);
        await settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('run-panel')), findsOneWidget);
      });

      testWidgets('it drags down to its title, to see the roads', (
        tester,
      ) async {
        offered = [nt.longRoute, nt.lRoute];
        await pump(tester, choose: true);
        final sheet = tester.state<DragDownSheetState>(
          find.byKey(const ValueKey('route-sheet')),
        );
        await tester.fling(find.text('AREA 7'), const Offset(0, 300), 1200);
        await settle(tester);
        await tester.pump(const Duration(milliseconds: 400));
        expect(sheet.isOpen, isFalse);
        expect(
          tester.getBottomLeft(find.text('AREA 7')).dy,
          lessThan(tester.view.physicalSize.height),
        );
      });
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
          .widget<PolylineLayer<int>>(find.byType(PolylineLayer<int>))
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
      expect(find.byType(PolylineLayer<int>), findsNothing);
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
      expect(
        find.text('You will arrive at the fire'),
        findsOneWidget,
        reason: 'it is still 940 m away',
      );
    });

    double zoom(WidgetTester tester) =>
        MapCamera.of(tester.element(find.byType(YouDot))).zoom;

    /// A second and a half: the map has glided to where it was told to go.
    Future<void> glide(WidgetTester tester) async {
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('the run opens on you and the next streets, not on the whole '
        'way there', (tester) async {
      await pump(tester);
      expect(
        find.byType(YouDot),
        findsOneWidget,
        reason: 'the first fix is on the map, not only the next',
      );
      await glide(tester);
      expect(zoom(tester), closeTo(MapFollow.navigationZoom, 0.01));
    });

    testWidgets('with no road route the fire and you both stay in view, until '
        'one loads', (tester) async {
      failing = true;
      await pump(tester);
      await glide(tester);
      expect(zoom(tester), lessThan(MapFollow.navigationZoom - 1));
      // The banner's last line, and its 16 px under that.
      final top =
          tester
              .getRect(find.text('Turn-by-turn returns when a route loads'))
              .bottom +
          16;
      final bottom = tester
          .getRect(find.byKey(const ValueKey('route-failed')))
          .top;
      for (final (what, mark, half) in [
        ('you', find.byType(YouDot), 15),
        ('the fire', find.byType(MapMarker), 19),
      ]) {
        final at = tester.getCenter(mark);
        final reason = '$what is between the banner and the card';
        expect(at.dy - half, greaterThanOrEqualTo(top), reason: reason);
        expect(at.dy + half, lessThanOrEqualTo(bottom), reason: reason);
        expect(at.dx, inInclusiveRange(half, 402 - half), reason: reason);
      }

      failing = false;
      await tester.tap(find.text('Try again'));
      await glide(tester);
      expect(zoom(tester), closeTo(MapFollow.navigationZoom, 0.01));
    });

    testWidgets('R07: the signal lost, it says the position is an old one and '
        'gives no turns, until a new fix', (tester) async {
      offered = [nt.lRoute, nt.longRoute];
      await pump(tester);
      expect(find.byKey(const ValueKey('route-alternative')), findsOneWidget);
      double dot() => tester
          .widget<Opacity>(
            find.ancestor(
              of: find.byType(YouDot),
              matching: find.byType(Opacity),
            ),
          )
          .opacity;
      expect(dot(), 1);

      LivePosition.instance.offer(
        at(100),
        accuracy: 5,
        speed: 8,
        heading: 0,
        time: DateTime.now().subtract(const Duration(seconds: 20)),
      );
      await settle(tester);
      expect(find.text('GPS signal lost'), findsOneWidget);
      expect(
        find.text(
          'Showing your last known position. Directions resume when the '
          'signal returns.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('maneuver-text')), findsNothing);
      expect(find.byKey(const ValueKey('route-alternative')), findsNothing);
      expect(find.text('Last known: 1.9 km from the fire'), findsOneWidget);
      expect(find.textContaining('about'), findsNothing, reason: 'no times');
      expect(dot(), 0.5);
      final way = tester
          .widget<PolylineLayer>(find.byType(PolylineLayer))
          .polylines
          .single;
      expect(way.color, AppPalette.dark.routeAlt);
      expect(way.pattern, isNot(const StrokePattern.solid()));

      await moveTo(tester, at(120));
      expect(find.text('GPS signal lost'), findsNothing);
      expect(find.byKey(const ValueKey('maneuver-text')), findsOneWidget);
      expect(dot(), 1);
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
        markArrived: responding ? (_) async => arrivals++ : null,
        readArea: (_) async => {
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

      testWidgets('a place in the fire’s name is not said twice (v2.0.5)', (
        tester,
      ) async {
        await pump(
          tester,
          run: const FireRun(
            areaId: 'a1',
            areaName: 'Near F. Victor St., Brgy 76, Pasay',
            place: 'F. Victor Street, Barangay 76 Zone 10, Pasay',
            street: 'F. Victor Street',
          ),
        );
        await settle(tester);
        expect(
          find.text('F. VICTOR STREET, BARANGAY 76 ZONE 10, PASAY'),
          findsOneWidget,
        );
        expect(find.text('2.0 km, about 4 min'), findsOneWidget);
        expect(find.textContaining('Brgy 76'), findsNothing);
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
            markArrived: (_) async {
              status = 'arrived'; // the server moved it a moment ago
              throw ApiException(
                409,
                "Cannot move an incident from 'arrived' to 'arrived'.",
              );
            },
            readArea: (_) async => {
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

      group('the fire is over on the way (v2.0.18)', () {
        for (final (end, title, spoken) in [
          ('fire_out', 'The fire is out', 'The fire is out.'),
          ('closed', 'The fire is out', 'The fire is out.'),
          ('rejected', 'Rejected', 'A coordinator rejected this incident.'),
          ('declined', 'No fire found', 'A fire team found no fire.'),
        ]) {
          testWidgets('$end: the run ends, and the voice says why', (
            tester,
          ) async {
            await pump(tester, run: run());
            await settle(tester);
            expect(find.byKey(const ValueKey('maneuver-text')), findsOneWidget);
            // On the road the panel has folded itself away.
            await moveTo(tester, at(200));
            await tester.pump(const Duration(seconds: 4));
            final sharing = ResponderTracker.instance.sharingFor;
            addTearDown(() => sharing.value = null);
            sharing.value = 'a1';
            await settle(tester);
            expect(find.text('Sharing your location'), findsOneWidget);

            status = end;
            voice.said.clear();
            await tester.pump(DirectionsScreen.destinationEvery);
            await settle(tester);
            expect(
              find.descendant(
                of: find.byKey(const ValueKey('over')),
                matching: find.text(title),
              ),
              findsOneWidget,
            );
            expect(voice.said, ['$spoken Navigation has ended.']);
            expect(sharing.value, isNull, reason: 'nobody needs it any more');
            expect(find.text('Sharing your location'), findsNothing);
            expect(find.byKey(const ValueKey('maneuver-text')), findsNothing);
            expect(find.byType(PolylineLayer), findsNothing);
            expect(find.byType(PolylineLayer<int>), findsNothing);
            expect(find.text('I’M AT THE SCENE'), findsNothing);
            expect(find.text('END NAVIGATION'), findsNothing);
            expect(find.textContaining('about'), findsNothing);
            expect(
              tester.getBottomLeft(find.text('DONE')).dy,
              lessThan(874),
              reason: 'the panel is open again',
            );

            // Driving on, past the place: no new way, no turn, no arrival.
            final asked = askedFrom.length;
            await moveTo(tester, at(600, east: 400));
            await moveTo(tester, at(1000, east: 950));
            await settle(tester);
            expect(askedFrom, hasLength(asked));
            expect(voice.said, hasLength(1));
            expect(arrivals, 0);
            expect(tester.takeException(), isNull);
          });
        }

        testWidgets('the live line says so at once; opened again, it goes on', (
          tester,
        ) async {
          final line = _Line();
          final feedFor = LiveRefresh.feedFor;
          LiveRefresh.feedFor = (_) => line;
          addTearDown(() => LiveRefresh.feedFor = feedFor);
          await pump(tester, run: run());
          await settle(tester);

          status = 'rejected';
          line.say({'type': 'incident_rejected'});
          await tester.pump(const Duration(milliseconds: 300));
          await settle(tester);
          expect(find.text('Rejected'), findsWidgets);
          expect(find.byKey(const ValueKey('over')), findsOneWidget);

          status = 'en_route';
          voice.said.clear();
          line.say({'type': 'incident_reopened'});
          await tester.pump(const Duration(milliseconds: 300));
          await settle(tester);
          expect(find.byKey(const ValueKey('over')), findsNothing);
          expect(find.byKey(const ValueKey('maneuver-text')), findsOneWidget);
          expect(voice.said, isNotEmpty);
          expect(find.text('I’M AT THE SCENE'), findsOneWidget);
        });

        testWidgets('while the road is still being chosen nothing is said '
            'aloud', (tester) async {
          status = 'fire_out';
          await pump(tester, run: run(), choose: true);
          await settle(tester);
          expect(find.text('The fire is out'), findsOneWidget);
          expect(find.text('START'), findsNothing);
          expect(find.text('DONE'), findsOneWidget);
          expect(voice.said, isEmpty);
        });

        testWidgets('joined to its neighbour: the run goes on there', (
          tester,
        ) async {
          final there = at(1000, east: 1080);
          var merged = false;
          final read = <String>[];
          final marked = <String>[];
          await pushOver(
            tester,
            FireRun(
              areaId: 'a1',
              areaName: 'Near F. Victor St., Brgy 76, Pasay',
              place: 'F. Victor Street, Barangay 76 Zone 10, Pasay',
              street: 'F. Victor Street',
              markArrived: (id) async => marked.add(id),
              readArea: (id) async {
                read.add(id);
                return id == 'a1'
                    ? {
                        'id': 'a1',
                        'status': merged ? 'merged' : 'en_route',
                        'merged_into_area_id': merged ? 'b2' : null,
                        'centroid_lat': at(1000, east: 1000).latitude,
                        'centroid_lng': at(1000, east: 1000).longitude,
                      }
                    : {
                        'id': 'b2',
                        'status': 'en_route',
                        'designation': 'Near Taft Ave., Brgy 75, Pasay',
                        'place_line':
                            'Near Taft Avenue, Barangay 75 Zone 10, Pasay',
                        'centroid_lat': there.latitude,
                        'centroid_lng': there.longitude,
                      };
              },
            ),
          );
          merged = true;
          await tester.pump(DirectionsScreen.destinationEvery);
          await settle(tester);
          expect(
            find.text(
              'It was joined to a neighbouring incident. You go on to that '
              'one.',
            ),
            findsOneWidget,
          );
          expect(
            find.text('TAFT AVENUE, BARANGAY 75 ZONE 10, PASAY'),
            findsOneWidget,
          );
          expect(metresBetween(askedTo.last, there), lessThan(1));
          expect(find.byKey(const ValueKey('over')), findsNothing);
          expect(find.byKey(const ValueKey('maneuver-text')), findsOneWidget);

          await moveTo(tester, at(1000, east: 1050));
          await settle(tester);
          expect(marked, ['b2']);
          expect(read.last, 'b2');
          await tester.pumpAndSettle();
        });

        testWidgets('joined in the very moment of arriving: it arrives there', (
          tester,
        ) async {
          var merged = false;
          final marked = <String>[];
          await pushOver(
            tester,
            FireRun(
              areaId: 'a1',
              areaName: 'Area 1.2',
              markArrived: (id) async {
                marked.add(id);
                if (id == 'a1') {
                  merged = true;
                  throw ApiException(403, 'Only an assigned responder …');
                }
              },
              readArea: (id) async => {
                'id': id,
                'status': merged && id == 'a1' ? 'merged' : 'en_route',
                'merged_into_area_id': merged && id == 'a1' ? 'b2' : null,
                'designation': 'Area 1.2',
                'centroid_lat': at(1000, east: 1000).latitude,
                'centroid_lng': at(1000, east: 1000).longitude,
              },
            ),
          );
          await settle(tester);
          await moveTo(tester, at(1000, east: 950));
          await settle(tester);
          expect(marked, ['a1', 'b2']);
          await tester.pumpAndSettle();
          expect(find.byType(DirectionsScreen), findsNothing);
          expect(
            find.text('You are on scene. Marked arrived.'),
            findsOneWidget,
          );
        });
      });

      group('the phone does not find itself (v2.0.18)', () {
        testWidgets('the fire is on the map at once; then the way from where '
            'the phone last was, without turns; then from where it is', (
          tester,
        ) async {
          GeolocatorPlatform.instance = _LostGeo(last: at(-300));
          await pump(tester, run: run());
          expect(find.byType(FlutterMap), findsOneWidget);
          expect(find.byType(MapMarker), findsOneWidget);
          expect(askedFrom, isEmpty, reason: 'it may be found in a moment');
          expect(find.text('Finding your location…'), findsNothing);
          expect(find.textContaining('—'), findsNothing, reason: 'no numbers');

          await tester.pump(const Duration(seconds: 2));
          await settle(tester);
          expect(find.text('Finding your location…'), findsOneWidget);
          expect(
            find.text('Showing your last known position until then.'),
            findsOneWidget,
          );
          expect(metresBetween(askedFrom.single, at(-300)), lessThan(1));
          expect(
            find.text('Last known: 2.0 km from the fire at Area 1.2'),
            findsOneWidget,
          );
          expect(find.byKey(const ValueKey('maneuver-text')), findsNothing);
          expect(voice.said, isEmpty, reason: 'a turn from there is wrong');

          await tester.pump(const Duration(seconds: 18));
          await settle(tester);
          expect(
            find.text(
              'Showing your last known position until then. Go near a window '
              'or outside.',
            ),
            findsOneWidget,
          );

          await moveTo(tester, at(0));
          await settle(tester);
          expect(find.text('Finding your location…'), findsNothing);
          expect(metresBetween(askedFrom.last, at(0)), lessThan(1));
          expect(find.byKey(const ValueKey('maneuver-text')), findsOneWidget);
          expect(find.textContaining('about 4 min'), findsOneWidget);
          expect(voice.said, hasLength(1));
          expect(voice.said.single, isNot('Route updated.'));
        });

        testWidgets('with nowhere known the map still shows the fire', (
          tester,
        ) async {
          GeolocatorPlatform.instance = _LostGeo();
          await pump(tester, run: run());
          await tester.pump(const Duration(seconds: 2));
          await settle(tester);
          expect(find.byType(FlutterMap), findsOneWidget);
          expect(find.text('Finding your location…'), findsOneWidget);
          expect(
            find.text('The map shows the fire until then.'),
            findsOneWidget,
          );
          expect(askedFrom, isEmpty);
          expect(find.text('I’M AT THE SCENE'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('having last been at the fire is not arriving there', (
          tester,
        ) async {
          GeolocatorPlatform.instance = _LostGeo(last: at(1000, east: 990));
          await pump(tester, run: run());
          await tester.pump(const Duration(seconds: 2));
          await settle(tester);
          expect(askedFrom, hasLength(1));
          expect(arrivals, 0);
          expect(find.textContaining('You are at the fire'), findsNothing);
        });

        testWidgets('choosing a road: from the last place, and it says so', (
          tester,
        ) async {
          GeolocatorPlatform.instance = _LostGeo();
          await pump(tester, run: run(), choose: true);
          expect(find.text('Finding your location…'), findsOneWidget);
          expect(
            tester
                .widget<AppButton>(find.widgetWithText(AppButton, 'START'))
                .onPressed,
            isNull,
          );

          LastPlace.remember(at(-100));
          await tester.pump(const Duration(seconds: 2));
          await settle(tester);
          expect(
            find.text(
              'Finding your location… The directions start where you last '
              'were.',
            ),
            findsOneWidget,
          );
          expect(find.byKey(const ValueKey('route-0')), findsOneWidget);

          await moveTo(tester, at(0));
          await settle(tester);
          expect(
            find.textContaining('The directions start where'),
            findsNothing,
          );
          expect(askedFrom, hasLength(2));
          expect(voice.said, isEmpty);
        });

        testWidgets('a phone with a wrong clock has a signal all the same', (
          tester,
        ) async {
          GeolocatorPlatform.instance = _LostGeo();
          await pump(tester, run: run());
          Future<void> fix(double north, int second) async {
            LivePosition.instance.offer(
              at(north),
              accuracy: 5,
              speed: 8,
              heading: 0,
              time: DateTime.now().subtract(
                Duration(minutes: 3, seconds: -second),
              ),
            );
            await settle(tester);
          }

          await fix(0, 0);
          expect(askedFrom, isEmpty, reason: 'it could be an old one');
          await fix(8, 1);
          expect(askedFrom, hasLength(1));
          expect(find.byKey(const ValueKey('maneuver-text')), findsOneWidget);
          await fix(16, 2);
          expect(find.text('GPS signal lost'), findsNothing);
          expect(find.textContaining('about 4 min'), findsOneWidget);
          // One that is a minute older than the rest is old by any clock.
          await fix(24, -58);
          expect(find.text('GPS signal lost'), findsOneWidget);
        });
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
