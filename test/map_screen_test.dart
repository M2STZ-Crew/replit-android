import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/widgets/map_cards.dart';
import 'package:replit/widgets/map_marker.dart';
import 'package:replit/api/api_client.dart';
import 'package:replit/api/report_queue.dart';
import 'package:replit/location/closed_alerts.dart';
import 'package:replit/location/live_position.dart';
import 'package:replit/location/last_place.dart';
import 'package:replit/widgets/responsive_frame.dart';
import 'package:replit/widgets/skeleton.dart';
import 'package:replit/models/hotline.dart';
import 'package:replit/screens/map_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/updates/app_updates.dart';
import 'package:replit/updates/update_nudge.dart';
import 'package:replit/widgets/map_layers.dart';
import 'package:replit/widgets/you_are_here.dart';

/// The citizen map ("04 Map" and "05 Map — offline queue"): what the sheet
/// says with signal, and what it says without.

/// Let the areas sheet fold or unfold: the first frame only starts the clock.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  // The map flies to where it goes (v2.0.9).
  await tester.pump(const Duration(milliseconds: 1200));
  await tester.pump();
}

/// A phone standing at Pasay City centre with a 4 m fix.
class _HereGeo extends GeolocatorPlatform {
  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => Position(
    latitude: 14.5378,
    longitude: 121.0014,
    timestamp: DateTime.now(),
    accuracy: 4,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

/// A phone whose GPS has not answered yet.
class _WaitingGeo extends _HereGeo {
  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) =>
      Completer<Position>().future;
}

/// A phone with location switched off.
class _OffGeo extends _HereGeo {
  @override
  Future<bool> isLocationServiceEnabled() async => false;
}

/// A phone whose owner said no to location.
class _RefusedGeo extends _HereGeo {
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.denied;

  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.denied;
}

/// Location is switched off, or RepLiT may not use it, until the person puts
/// that right on the page of the phone's settings that the card opens.
class _SettingsGeo extends _HereGeo {
  _SettingsGeo({required this.switchedOn, required this.allowed});

  bool switchedOn;
  bool allowed;

  /// The pages that were opened.
  final List<String> opened = [];

  @override
  Future<bool> isLocationServiceEnabled() async => switchedOn;

  @override
  Future<LocationPermission> checkPermission() async => allowed
      ? LocationPermission.whileInUse
      : LocationPermission.deniedForever;

  @override
  Future<bool> openLocationSettings() async {
    opened.add('location');
    return true;
  }

  @override
  Future<bool> openAppSettings() async {
    opened.add('app');
    return true;
  }

  @override
  Stream<ServiceStatus> getServiceStatusStream() => const Stream.empty();

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => null;

  @override
  Stream<Position> getPositionStream({
    LocationSettings? locationSettings,
  }) async* {
    yield await getCurrentPosition();
  }
}

void main() {
  late bool reachable;
  late Directory dir;

  /// What GET /areas answers with, and (when set) what it waits for first.
  late List<Map<String, dynamic>> served;
  late int areasStatus;

  /// What the layers' endpoints answer with, by path, and what was asked.
  late Map<String, List<Map<String, dynamic>>> places;
  late List<String> asked;
  Completer<void>? areasGate;

  // One area ~5 km away, one ~350 m away. The server sends the newest first,
  // so the far one leads until the phone knows where it is.
  String ago(int minutes) => DateTime.now()
      .toUtc()
      .subtract(Duration(minutes: minutes))
      .toIso8601String();
  Map<String, dynamic> area(
    String name, {
    required double lat,
    required int minutes,
    String status = 'en_route',
    int reports = 3,
    String band = 'medium',
  }) => {
    'id': name,
    'designation': name,
    'status': status,
    'centroid_lat': lat,
    'centroid_lng': 121.0014,
    'report_count': reports,
    'confidence_band': band,
    'reported_at': ago(minutes),
  };
  final areas = [
    area('Area 9.1', lat: 14.5830, minutes: 5),
    area(
      'Area 1.2',
      lat: 14.5410,
      minutes: 20,
      status: 'reported',
      reports: 1,
      band: 'low',
    ),
  ];

  /// Twelve fires, a kilometre and more apart, the farthest reported last.
  List<Map<String, dynamic>> twelve() => [
    for (var i = 12; i >= 1; i--)
      area('Fire $i', lat: 14.5378 + i * 0.01, minutes: 13 - i),
  ];

  /// The middle of what the sheet leaves of the map.
  LatLng middle(WidgetTester tester) {
    final cover = tester.widget<MapCover>(find.byType(MapCover)).cover;
    final camera = MapCamera.of(tester.element(find.byType(MarkerLayer).first));
    return middleInView(camera, cover.value);
  }

  /// The names in the list, from the top.
  List<String> listed(WidgetTester tester) {
    final rows = tester
        .widgetList<MapRow>(find.byType(MapRow))
        .where((r) => r.signal is AreaSignal)
        .toList();
    double top(MapRow r) => tester.getTopLeft(find.byWidget(r)).dy;
    rows.sort((x, y) => top(x).compareTo(top(y)));
    return [for (final r in rows) r.title];
  }

  ApiClient api() => ApiClient(
    client: MockClient((req) async {
      if (!reachable) throw http.ClientException('no route to host');
      final path = req.url.path;
      asked.add(path);
      if (places[path] case final rows?) {
        return http.Response(jsonEncode(rows), 200);
      }
      if (path.endsWith('/areas')) {
        await areasGate?.future;
        return http.Response(jsonEncode(served), areasStatus);
      }
      if (path.endsWith('/map/evacuation-sites')) {
        return http.Response(
          jsonEncode([
            {
              'id': 's1',
              'name': 'Pasay Sports Complex',
              'latitude': 14.5390,
              'longitude': 121.0030,
              'capacity': 480,
              'city': 'Pasay City',
              'outside_pasay': false,
              'is_active': true,
            },
          ]),
          200,
        );
      }
      return http.Response('[]', 200);
    }),
  );

  setUp(() {
    // The notice for fire alerts with the app closed (v1.12.67) was offered
    // already: it opens over the map once, which its own test below checks.
    SharedPreferences.setMockInitialValues({ClosedAlerts.offeredKey: true});
    GeolocatorPlatform.instance = _HereGeo();
    // A fix an earlier test's map offered must not stand in for this one's.
    LivePosition.instance.here.value = null;
    reachable = true;
    served = areas;
    places = {};
    asked = [];
    areasStatus = 200;
    areasGate = null;
    dir = Directory.systemTemp.createTempSync('map_screen_test');
    ReportQueue.instance.reset();
    ReportQueue.instance.configureForTest(api: api(), dir: dir);
  });

  tearDown(() {
    ReportQueue.instance.reset();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  Future<void> pump(
    WidgetTester tester, {
    double scale = 1,
    Size size = const Size(402, 874),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: MapScreen(api: api()),
          ),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  for (final scale in <double>[1.0, 1.5]) {
    testWidgets('with signal: every incident, the nearest first, at '
        '${scale}x', (tester) async {
      await pump(tester, scale: scale);
      expect(tester.takeException(), isNull);

      expect(find.text("WHAT'S HAPPENING"), findsOneWidget);
      expect(find.text('NEAREST FIRST'), findsOneWidget);
      expect(listed(tester), ['Area 1.2', 'Area 9.1']);
      expect(find.text('354 m away · 20 min ago'), findsOneWidget);
      expect(find.text('5.0 km away · 5 min ago'), findsOneWidget);
      expect(find.text('REPORTED'), findsOneWidget);
      expect(find.text('1 REPORT'), findsOneWidget);
      expect(find.text('Evacuation site open'), findsOneWidget);
      expect(find.text('SPACE FOR 480'), findsOneWidget);
      expect(find.text('GPS accurate to 4 m'), findsOneWidget);
      // Gone while there is signal (v1.12.58: "remove the 'reponders
      // watching pasay' in citizen because it is redundant").
      expect(find.text('WATCHING PASAY'), findsNothing);
      expect(find.byKey(const ValueKey('map-offline-note')), findsNothing);
    });

    testWidgets(
      'no signal, one report queued: saved on this phone, at ${scale}x',
      (tester) async {
        await tester.runAsync(
          () => ReportQueue.instance.enqueue(
            lat: 14.5378,
            lng: 121.0014,
            agencies: const ['fire_volunteer'],
            notes: '',
            photoBytes: const [0xFF, 0xD8, 0xFF, 0xD9],
          ),
        );
        reachable = false;

        await pump(tester, scale: scale);
        expect(tester.takeException(), isNull);

        expect(find.text('1 REPORT WAITING'), findsOneWidget);
        expect(find.text('NO SIGNAL — QUEUED'), findsOneWidget);
        expect(find.text('SAVED ON THIS PHONE'), findsOneWidget);
        // QA G-12 (v1.12.44): offline is said in words.
        expect(find.byKey(const ValueKey('map-offline-note')), findsOneWidget);
        expect(find.text('Fire report'), findsOneWidget);
        expect(find.text('QUEUED'), findsOneWidget);
        expect(find.text('All ${kHotlines.length} hotlines'), findsOneWidget);
        expect(find.text('TRY NOW'), findsOneWidget);
        expect(find.text('CALL 911'), findsOneWidget);
        // The queue card takes the layer chips' place.
        expect(find.text('HYDRANTS'), findsNothing);
        ReportQueue.instance.reset();
      },
    );
  }

  // v1.12.67: Google Play asks that the notice show in the app's normal
  // use, not only in a settings screen.
  testWidgets('location allowed while in use: the notice for fire alerts '
      'with the app closed, once', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await pump(tester);
    await tester.pump(const Duration(milliseconds: 400));
    final notice = find.byKey(const ValueKey('closed-alerts-notice'));
    expect(notice, findsOneWidget);
    expect(
      find.textContaining('even when the app is closed or not in use'),
      findsOneWidget,
    );
    await tester.tap(find.text('Not now'));
    // The dialog's way out, frame by frame (the map never settles).
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(notice, findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(ClosedAlerts.offeredKey), isTrue);
  });

  // 8 November: the map is the resident's home screen.
  testWidgets('"There\'s a new update!" above the chips while one is '
      'waiting', (tester) async {
    addTearDown(UpdateNudge.reset);
    UpdateNudge.waiting.value = const AvailableRelease(
      version: '1.12.31',
      build: 53,
    );
    await pump(tester);
    expect(tester.takeException(), isNull);
    final banner = find.text("There's a new update!");
    expect(banner, findsOneWidget);
    // The locality pill shows only offline since v1.12.58: the banner leads.
    expect(
      tester.getTopLeft(banner).dy,
      lessThan(tester.getTopLeft(find.byType(MapLayerChip).first).dy),
    );
    UpdateNudge.waiting.value = null;
    await tester.pump();
    expect(banner, findsNothing);
  });

  // v2.0.18, on the file of the old download page. Its card is high, and a short
  // phone had the chips and "You're here" lying on the list under it.
  testWidgets('"outdated" stands above the chips, or in their place on a short '
      'phone', (tester) async {
    addTearDown(UpdateNudge.reset);
    final card = find.byKey(const ValueKey('outdated-copy'));
    final chips = find.byType(MapLayerChip);
    final here = find.byType(MapPlaceCard);

    UpdateNudge.outdated.value = true;
    await pump(tester);
    expect(tester.takeException(), isNull);
    expect(
      tester.getBottomLeft(card).dy,
      lessThan(tester.getTopLeft(chips.first).dy),
    );
    expect(here, findsOneWidget);

    await pump(tester, size: const Size(360, 690));
    expect(tester.takeException(), isNull);
    expect(card, findsOneWidget);
    expect(chips, findsNothing);
    expect(here, findsNothing);
    await tester.tap(
      find.descendant(of: card, matching: find.byTooltip('Close')),
    );
    await tester.pump();
    expect(card, findsNothing);
    expect(chips, findsWidgets);
    expect(here, findsOneWidget);
  });

  testWidgets('the list drags down out of the way, and comes back', (
    tester,
  ) async {
    await pump(tester);
    if (find.text('Got it').evaluate().isNotEmpty) {
      await tester.tap(find.text('Got it'));
      await tester.pump();
    }
    final title = find.text("WHAT'S HAPPENING");
    final row = find.text('Area 1.2');
    final open = tester.getTopLeft(title).dy;
    expect(row.hitTestable(), findsOneWidget);

    // Anywhere on the sheet drags it — here, a row.
    await tester.drag(row, const Offset(0, 300));
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(tester.getTopLeft(title).dy, greaterThan(open + 100));
    expect(title.hitTestable(), findsOneWidget, reason: 'the title stays');
    expect(row.hitTestable(), findsNothing, reason: 'the rows fold away');

    // Tapping the title opens it again.
    await tester.tap(title);
    await settle(tester);
    expect(tester.getTopLeft(title).dy, moreOrLessEquals(open, epsilon: 1));
    expect(row.hitTestable(), findsOneWidget);

    // And a drag up from folded does too.
    await tester.drag(row, const Offset(0, 300));
    await settle(tester);
    await tester.drag(title, const Offset(0, -300));
    await settle(tester);
    expect(row.hitTestable(), findsOneWidget);
  });

  // v2.0.4: every layer covers Metro Manila, in one row of chips.
  group('the layers of the citizen map', () {
    Map<String, dynamic> at(double north, Map<String, dynamic> more) => {
      'id': 'p$north',
      'latitude': 14.5378 + north / 111195,
      'longitude': 121.0014,
      ...more,
    };

    Future<void> tapChip(WidgetTester tester, String label) async {
      final chip = find.byWidgetPredicate(
        (w) => w is MapLayerChip && w.label == label,
        skipOffstage: false,
      );
      for (var i = 0; i < 12 && chip.evaluate().isEmpty; i++) {
        await tester.drag(
          find.ancestor(
            of: find.byType(MapLayerChip).first,
            matching: find.byType(ListView),
          ),
          const Offset(-200, 0),
        );
        await tester.pump(const Duration(milliseconds: 300));
      }
      tester.widget<MapLayerChip>(chip).onTap();
      await settle(tester);
    }

    MapMarker marker(WidgetTester tester, MapMarkerKind kind) =>
        tester.widget<MapMarker>(
          find.byWidgetPredicate(
            (w) => w is MapMarker && w.kind == kind,
            skipOffstage: false,
          ),
        );

    testWidgets('stations and hospitals: three chips over one answer, each '
        'with car directions', (tester) async {
      places['/map/facilities'] = [
        at(60, {
          'kind': 'fire_station',
          'name': 'Pasay Central Fire Station',
          'city': 'Pasay City',
        }),
        at(120, {
          'kind': 'police_station',
          'name': 'Sub-Station 5',
          'city': 'Pasay City',
        }),
        at(180, {
          'kind': 'hospital',
          'name': 'Pasay City General Hospital',
          'address': 'P. Burgos Street, Barangay 71',
          'city': 'Pasay City',
        }),
      ];
      await pump(tester);
      for (final (chip, kind, name, tag) in [
        (
          'Hospitals',
          MapMarkerKind.hospital,
          'Pasay City General Hospital',
          'HOSPITAL',
        ),
        (
          'Fire stations',
          MapMarkerKind.fireStation,
          'Pasay Central Fire Station',
          'FIRE STATION',
        ),
        (
          'Police stations',
          MapMarkerKind.police,
          'Sub-Station 5',
          'POLICE STATION',
        ),
      ]) {
        await tapChip(tester, chip);
        marker(tester, kind).onTap!();
        await settle(tester);
        expect(find.text(name.toUpperCase()), findsOneWidget);
        expect(find.text(tag), findsOneWidget);
        expect(find.text('DIRECTIONS'), findsOneWidget);
        await tester.tapAt(const Offset(200, 40));
        await settle(tester);
      }
      expect(asked.where((p) => p == '/map/facilities'), hasLength(1));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a court without a roof says so', (tester) async {
      places['/map/evacuation-sites'] = [
        at(100, {
          'name': 'Basketball court',
          'city': 'Pasay City',
          'is_active': true,
          'has_roof': false,
        }),
      ];
      await pump(tester);
      await settle(tester);
      expect(
        find.text(
          'Basketball court · Pasay City · No roof',
          skipOffstage: false,
        ),
        findsOneWidget,
      );
      marker(tester, MapMarkerKind.openCourt).onTap!();
      await settle(tester);
      expect(find.text('ROOF'), findsOneWidget);
      expect(find.text('No roof'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a hydrant is blue once a check found it working, else gray, '
        'and never says more', (tester) async {
      places['/map/hydrants'] = [
        at(80, {
          'code': 'H-1',
          'effective_status': 'unknown',
          'verified': true,
        }),
        at(160, {
          'code': 'H-2',
          'effective_status': 'unknown',
          'verified': false,
        }),
      ];
      await pump(tester);
      await tapChip(tester, 'Hydrants');
      final drawn = tester
          .widgetList<MapMarker>(
            find.byWidgetPredicate(
              (w) => w is MapMarker && w.kind == MapMarkerKind.hydrant,
              skipOffstage: false,
            ),
          )
          .toList();
      expect([for (final m in drawn) m.muted], [false, true]);
      expect([for (final m in drawn) m.works], [null, null]);
      drawn.last.onTap!();
      await settle(tester);
      expect(find.text('H-2'), findsOneWidget);
      for (final word in ['Unverified', 'Functional', 'Non-functional']) {
        expect(find.text(word), findsNothing);
      }
      await tester.pumpWidget(const SizedBox());
    });
  });

  // v2.0.8 (25 December 2026: "we need what's happening (so include all of
  // the incidents on that but with a proper sort nearest to furthest)").
  group("what's happening", () {
    final incidentMarkers = find.byWidgetPredicate(
      (w) => w is MapMarker && w.kind == MapMarkerKind.incident,
    );

    testWidgets('before the GPS answers: checking, then the newest first', (
      tester,
    ) async {
      GeolocatorPlatform.instance = _WaitingGeo();
      await pump(tester);
      expect(tester.takeException(), isNull);

      // v1.12.23: signing in showed two Areas in the wrong order for a
      // moment, so the list waits for the GPS first.
      expect(_checking(), findsOneWidget);
      expect(listed(tester), isEmpty);
      expect(find.text('Evacuation site open'), findsNothing);
      expect(find.text('NEAREST FIRST'), findsOneWidget);
      // The records themselves stay on the map.
      expect(incidentMarkers, findsNWidgets(2));

      // But not for long: a phone indoors can take a while.
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(_checking(), findsNothing);
      expect(listed(tester), ['Area 9.1', 'Area 1.2']);
      expect(find.text('NEWEST FIRST'), findsOneWidget);
      expect(find.text('5 min ago'), findsOneWidget);
      expect(find.text('LOCATING YOU'), findsOneWidget, reason: 'still trying');
      // Which shelter is the nearest is not known either.
      expect(find.text('Evacuation site open'), findsNothing);
    });

    testWidgets('before the server answers: checking, then the Areas', (
      tester,
    ) async {
      areasGate = Completer<void>();
      await pump(tester);
      expect(_checking(), findsOneWidget);
      expect(find.text('Area 1.2'), findsNothing);

      areasGate!.complete();
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(tester.takeException(), isNull);
      expect(_checking(), findsNothing);
      expect(listed(tester), ['Area 1.2', 'Area 9.1']);
    });

    testWidgets('an incident far away is listed too', (tester) async {
      // Across Metro Manila, and older than the one 5 km away.
      served = [areas.first, area('Area 77', lat: 14.7600, minutes: 90)];
      await pump(tester);
      expect(tester.takeException(), isNull);
      expect(listed(tester), ['Area 9.1', 'Area 77']);
      expect(find.text('24.6 km away · 1 hour ago'), findsOneWidget);
      // Two incidents leave the third row to the nearest open shelter.
      expect(find.text('Evacuation site open'), findsOneWidget);
    });

    testWidgets('none anywhere: says so, and the shelter still', (
      tester,
    ) async {
      served = [];
      await pump(tester);
      expect(tester.takeException(), isNull);

      expect(find.text('NO INCIDENTS RIGHT NOW'), findsOneWidget);
      expect(
        find.text('Reports appear here as soon as they come in.'),
        findsOneWidget,
      );
      expect(find.text('Evacuation site open'), findsOneWidget);
    });

    testWidgets('location off: the newest first, and how to turn it on', (
      tester,
    ) async {
      GeolocatorPlatform.instance = _OffGeo();
      await pump(tester);
      expect(tester.takeException(), isNull);

      expect(
        find.text('Location is off. Turn it on to see the nearest first.'),
        findsOneWidget,
      );
      expect(find.text('LOCATION OFF'), findsOneWidget);
      expect(find.text('Tap to turn on'), findsOneWidget);
      expect(find.text('NEWEST FIRST'), findsOneWidget);
      expect(listed(tester), ['Area 9.1', 'Area 1.2']);
      expect(find.textContaining('away'), findsNothing);
      expect(incidentMarkers, findsNWidgets(2));
    });

    testWidgets('location refused: the newest first, and how to allow it', (
      tester,
    ) async {
      GeolocatorPlatform.instance = _RefusedGeo();
      await pump(tester);
      expect(tester.takeException(), isNull);

      expect(
        find.text(
          'Location permission is off. Allow it to see the nearest first.',
        ),
        findsOneWidget,
      );
      expect(listed(tester), ['Area 9.1', 'Area 1.2']);
    });

    for (final (page, geo) in [
      ('location', _SettingsGeo(switchedOn: false, allowed: true)),
      ('app', _SettingsGeo(switchedOn: true, allowed: false)),
    ]) {
      testWidgets('a tap on "Location off" opens the $page settings, and '
          'back from them the nearest come first', (tester) async {
        GeolocatorPlatform.instance = geo;
        await pump(tester);
        expect(geo.opened, isEmpty, reason: 'nobody asked for it');
        expect(listed(tester), ['Area 9.1', 'Area 1.2']);

        await tester.tap(find.text('LOCATION OFF'));
        await settle(tester);
        expect(geo.opened, [page]);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        geo
          ..switchedOn = true
          ..allowed = true;
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('NEAREST FIRST'), findsOneWidget);
        expect(listed(tester), ['Area 1.2', 'Area 9.1']);
        expect(find.text('GPS accurate to 4 m'), findsOneWidget);
        // Give or take the sheet, whose rows change in the same moment.
        expect(
          metresBetween(middle(tester), const LatLng(14.5378, 121.0014)),
          lessThan(100),
          reason: 'the map goes there too',
        );
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets('a late fix leaves the map where the person dragged it', (
      tester,
    ) async {
      final geo = _SettingsGeo(switchedOn: false, allowed: true);
      GeolocatorPlatform.instance = geo;
      await pump(tester);
      await tester.dragFrom(const Offset(200, 300), const Offset(-150, 80));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final there = middle(tester);
      expect(
        metresBetween(there, const LatLng(14.5378, 121.0014)),
        greaterThan(2000),
      );

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      geo.switchedOn = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
      expect(listed(tester), ['Area 1.2', 'Area 9.1']);
      // The sheet's height moves its middle, at this zoom by a lot of metres.
      expect(
        MapCamera.of(tester.element(find.byType(MarkerLayer).first)).zoom,
        metroManilaZoom,
      );
      expect(metresBetween(middle(tester), there), lessThan(4000));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('many of them scroll, and the map keeps its room', (
      tester,
    ) async {
      served = twelve();
      await pump(tester);
      expect(tester.takeException(), isNull);
      expect(listed(tester).take(3), ['Fire 1', 'Fire 2', 'Fire 3']);
      final title = find.text("WHAT'S HAPPENING");
      expect(
        tester.getTopLeft(title).dy,
        greaterThan(874 / 2 - 60),
        reason: 'about half the screen is the map',
      );

      await tester.scrollUntilVisible(
        find.text('Fire 12'),
        200,
        scrollable: find.descendant(
          of: find.byKey(const ValueKey('incident-list')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Fire 12').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('on a short phone the location button stays above them '
        '(v2.0.14)', (tester) async {
      served = twelve();
      await pump(tester, size: const Size(360, 640));
      final cover = tester.widget<MapCover>(find.byType(MapCover)).cover.value;
      expect(cover, greaterThan(300));
      expect(
        tester.getRect(find.byType(MapControlButton).last).bottom,
        lessThanOrEqualTo(640 - cover),
      );
      // map_sheet_credit_test.dart
      expect(find.byType(CreditedHandle), findsOneWidget);
    });

    testWidgets('pulled down from its top, the list folds the sheet', (
      tester,
    ) async {
      served = twelve();
      await pump(tester);
      final title = find.text("WHAT'S HAPPENING");
      final open = tester.getTopLeft(title).dy;
      await tester.drag(find.text('Fire 2'), const Offset(0, 300));
      await settle(tester);
      expect(tester.getTopLeft(title).dy, greaterThan(open + 100));
      expect(find.text('Fire 1').hitTestable(), findsNothing);

      // Folded, a drag up on the title brings it back.
      await tester.drag(title, const Offset(0, -300));
      await settle(tester);
      expect(tester.getTopLeft(title).dy, moreOrLessEquals(open, epsilon: 1));
      expect(find.text('Fire 1').hitTestable(), findsOneWidget);
    });

    testWidgets('the server failing is not "nothing active"', (tester) async {
      areasStatus = 500;
      await pump(tester);
      expect(tester.takeException(), isNull);

      expect(find.text("Couldn't load this list"), findsOneWidget);
      expect(
        find.text('Check your connection, then try again.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('map-areas-retry')), findsOneWidget);
      expect(find.text('NO INCIDENTS RIGHT NOW'), findsNothing);
    });
  });

  // v1.12.43 (13 November 2026: "the map still locates pasay, what if the map
  // stays still where the user is or was. and it has "LOCATING YOU""; "create
  // a skeleton loading on that map screen"). The map opens where the resident
  // last was, and says LOCATING YOU over a skeleton until the fix answers.
  group('the map opens where the citizen last was', () {
    const lastSpot = LatLng(14.5520, 121.0050);

    MapOptions optionsOf(WidgetTester tester) =>
        tester.widget<FlutterMap>(find.byType(FlutterMap)).options;

    testWidgets('on the last spot, at street level, LOCATING YOU over a '
        'skeleton until the GPS answers', (tester) async {
      LastPlace.remember(lastSpot, street: 'Concha Street');
      GeolocatorPlatform.instance = _WaitingGeo();
      await pump(tester);
      expect(tester.takeException(), isNull);

      expect(optionsOf(tester).initialCenter, lastSpot);
      expect(optionsOf(tester).initialZoom, greaterThan(15));
      expect(find.text('LOCATING YOU'), findsOneWidget);
      // Not a made-up place: the card and the sheet show their shape.
      expect(
        find.text('Showing Metro Manila until a fix arrives'),
        findsNothing,
      );
      expect(find.byType(SkeletonShimmer), findsNWidgets(2));
      expect(_checking(), findsOneWidget);
    });

    // Figma CIT-04: in the part of the map over the sheet, and still there
    // once the GPS says the resident has not moved (v2.0.2).
    testWidgets('in the middle of what the sheet leaves in view', (
      tester,
    ) async {
      const here = LatLng(14.5378, 121.0014);
      LastPlace.remember(here);
      GeolocatorPlatform.instance = _WaitingGeo();
      await pump(tester);
      expect(metresBetween(middle(tester), here), lessThan(25));
    });

    testWidgets('the last street names a fix on the same spot at once', (
      tester,
    ) async {
      // The fake GPS answers at Pasay's centre: the street found there.
      LastPlace.remember(
        const LatLng(14.5378, 121.0014),
        street: 'Concha Street',
      );
      await pump(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('CONCHA STREET'), findsOneWidget);
      expect(find.text('LOCATING YOU'), findsNothing);
      expect(find.byType(SkeletonShimmer), findsNothing);
    });

    // 17 Dec 2026: "replit is now in metro manila".
    testWidgets('a phone that never had a fix starts on all of Metro Manila', (
      tester,
    ) async {
      GeolocatorPlatform.instance = _WaitingGeo();
      await pump(tester);
      expect(optionsOf(tester).initialCenter, const LatLng(14.5800, 121.0300));
      expect(optionsOf(tester).initialZoom, 11);
      expect(find.text('LOCATING YOU'), findsOneWidget);
    });

    testWidgets('the fix is kept as the last spot for the next time', (
      tester,
    ) async {
      await pump(tester);
      expect(LastPlace.value, const LatLng(14.5378, 121.0014));
    });

    testWidgets('on a tablet the map fills the screen; its sheet keeps the '
        'column', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: MapScreen(api: api()),
        ),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(FlutterMap)).width, 1280);
      final sheet = tester.getTopLeft(find.text("WHAT'S HAPPENING")).dx;
      expect(
        sheet,
        greaterThanOrEqualTo((1280 - ResponsiveFrame.maxWidth) / 2),
        reason: 'the sheet is the column, centred',
      );
    });
  });
}

/// Figma CIT-04 Loading shows no words; the skeleton tells a screen reader
/// that the map is checking.
Finder _checking() => find.byWidgetPredicate(
  (w) => w is SkeletonShimmer && w.label == 'Checking what is happening…',
);
