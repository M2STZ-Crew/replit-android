import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/location/last_place.dart';
import 'package:replit/location/live_position.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/location/responder_tracker.dart';
import 'package:replit/screens/coordinator/codes_tab.dart';
import 'package:replit/screens/responder/responder_incident_screen.dart';
import 'package:replit/screens/responder/responder_shell.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/field_ops.dart';
import 'package:replit/updates/app_updates.dart';
import 'package:replit/updates/update_nudge.dart';
import 'package:replit/widgets/coordinator_kit.dart';
import 'package:replit/widgets/map_layers.dart';
import 'package:replit/widgets/you_are_here.dart';

/// A location service that answers but never moves: sharing can start, and
/// nothing is sent unless a test feeds it.
class _QuietGeo extends GeolocatorPlatform {
  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      StreamController<Position>().stream;
}

/// The Responder app (REPLIT (MAIN) 07): one bar with the same disc as every
/// role, Duty listing what needs the unit, the brief and "I am going", the
/// run from on the way to stood down, the field map's legend, and Profile.
void main() {
  const me = {
    'id': 'me',
    'role': 'response_team',
    'agency_type': 'fire_volunteer',
    'organization_name': 'Tanker 1',
    'full_name': 'J. Pineda',
  };

  final now = DateTime.now().toUtc();
  String ago(int minutes) =>
      now.subtract(Duration(minutes: minutes)).toIso8601String();

  Map<String, dynamic> area(String id, String designation, String status) => {
    'id': id,
    'designation': designation,
    'status': status,
    'centroid_lat': 14.5378,
    'centroid_lng': 121.0014,
    'report_count': 3,
    'confidence_score': 0.46,
    'confidence_band': 'medium',
    'active_dispatch_count': status == 'en_route' ? 1 : 0,
    'reported_at': ago(3),
    'verified_at': status == 'reported' ? null : ago(2),
    'arrived_at': const {'arrived', 'fire_out'}.contains(status)
        ? ago(1)
        : null,
    'resolved_at': status == 'fire_out' ? ago(0) : null,
    'requested_agencies': ['fire_volunteer', 'medical'],
    'accepted_agencies': status == 'reported' ? [] : ['fire_volunteer'],
  };

  late List<String> posted;
  late List<Map<String, dynamic>> hydrants;
  late List<Map<String, dynamic>> shelters;
  late Map<String, Map<String, dynamic>> incidents;
  late List<Map<String, dynamic>> dispatches;

  /// The page opened in a second without a signal.
  late bool noCodes;

  /// GET /incidents/{id}/roll-call (backend v1.12.55); null answers 404.
  Map<String, dynamic>? rollCall;

  setUpAll(() {
    // The maps' tile cache asks for a cache folder; tests have no plugin.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => Directory.systemTemp.path,
        );
  });

  setUp(() {
    hydrants = [];
    shelters = [];
    SharedPreferences.setMockInitialValues({});
    GeolocatorPlatform.instance = _QuietGeo();
    PlaceNames.clear();
    PlaceNames.lookUp = (_, _) async => const PlaceName(
      street: 'F. Victor Street',
      place: 'Barangay 76, Pasay City',
    );
    posted = [];
    dispatches = [];
    noCodes = false;
    rollCall = null;
    HelpAlertCard.actedOn.clear();
    incidents = {
      'a1': area('a1', 'Area 1.2', 'reported'),
      'a2': area('a2', 'Area 2.1', 'verified'),
    };
  });

  tearDown(() => ResponderTracker.instance.stop());

  ApiClient api() => ApiClient(
    client: MockClient((req) async {
      final path = req.url.path;
      http.Response json(Object body) => http.Response(jsonEncode(body), 200);
      if (req.method == 'POST') {
        posted.add(path);
        final id = path.split('/').length > 2 ? path.split('/')[2] : '';
        if (path.endsWith('/verify')) incidents[id]?['status'] = 'verified';
        if (path.endsWith('/self-dispatch')) {
          incidents[id]?['status'] = 'en_route';
          dispatches.add({
            'id': 'd-$id',
            'responder_id': 'me',
            'status': 'active',
          });
        }
        return json(incidents[id] ?? {'message': 'ok'});
      }
      if (path == '/incidents') return json(incidents.values.toList());
      if (path == '/incidents/stats') {
        return json({
          'active_incidents': 2,
          'pending_verify': 1,
          'units_deployed': 3,
          'units_standby': 4,
          'pending_reports': 0,
        });
      }
      if (path.endsWith('/dispatches')) return json(dispatches);
      if (path.endsWith('/roll-call')) {
        return rollCall == null
            ? http.Response('{"detail":"Not Found"}', 404)
            : json(rollCall!);
      }
      if (path.endsWith('/reports')) {
        return json([
          {
            'id': 'r1',
            'reporter_name': 'Ana',
            'photo_url': null,
            'device_lat': 14.5378,
            'device_lng': 121.0014,
            'user_verified_percent': 100,
            'selected_agencies': ['fire_volunteer'],
            'created_at': ago(3),
          },
        ]);
      }
      if (path == '/fire-codes') {
        if (noCodes) throw const SocketException('no signal');
        return json([
          {'id': 'c6', 'code_number': 'FC-6'},
          {'id': 'c7', 'code_number': 'FC-7'},
          {'id': 'c3', 'code_number': 'FC-3'},
        ]);
      }
      if (path.startsWith('/incidents/')) {
        return json(incidents[path.split('/')[2]] ?? {});
      }
      if (path == '/map/hydrants') return json(hydrants);
      if (path == '/map/evacuation-sites') return json(shelters);
      return json([]);
    }),
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<ApiClient> pump(
    WidgetTester tester,
    Widget Function(ApiClient) home,
  ) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = api();
    ResponderTracker.instance.api = client;
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: home(client)),
    );
    await settle(tester);
    return client;
  }

  Future<void> shell(WidgetTester tester) =>
      pump(tester, (client) => ResponderShell(me: me, api: client));

  /// Tears the screen down so its polls stop before the test ends.
  Future<void> done(WidgetTester tester) async {
    await ResponderTracker.instance.stop();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> tab(WidgetTester tester, String label) async {
    await tester.tap(find.bySemanticsLabel(RegExp('^$label, tab ')));
    await settle(tester);
  }

  group('the bar', () {
    // v1.12.58: Report took Alerts' slot ("put the report a fire in the nav
    // bar below"); Alerts is the bell on Duty. v1.12.71 (Figma RES-12): the
    // server lists a responder's runs, so Runs takes the fourth slot; Report
    // a fire stays on the field map (Figma RES-20).
    testWidgets('Duty, Map, the RUN disc, Runs and Profile', (tester) async {
      await shell(tester);
      for (final (i, label) in ['Duty', 'Map', 'Runs', 'Profile'].indexed) {
        final position = i < 2 ? i + 1 : i + 2;
        expect(
          find.bySemanticsLabel('$label, tab $position of 5'),
          findsOneWidget,
          reason: label,
        );
      }
      expect(
        find.bySemanticsLabel('Run — the fire you are going to'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(RegExp('^Report, tab ')), findsNothing);
      await done(tester);
    });
  });

  group('Duty', () {
    // 8 November: Duty is a responder's home screen.
    testWidgets('"There\'s a new update!" above Duty, not on the other '
        'tabs', (tester) async {
      addTearDown(UpdateNudge.reset);
      UpdateNudge.waiting.value = const AvailableRelease(
        version: '1.12.31',
        build: 53,
      );
      await shell(tester);
      expect(tester.takeException(), isNull);
      final banner = find.text("There's a new update!");
      expect(banner, findsOneWidget);
      await tab(tester, 'Profile');
      expect(banner, findsNothing);
      await tab(tester, 'Duty');
      expect(banner, findsOneWidget);
      await done(tester);
    });

    testWidgets('what needs the unit, newest first, and the counters', (
      tester,
    ) async {
      await shell(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('TANKER 1 — FIRE VOLUNTEER'), findsOneWidget);
      expect(find.text('DUTY'), findsOneWidget);
      expect(find.text('Location sharing is off'), findsOneWidget);
      expect(find.text('NEEDS A UNIT'), findsOneWidget);
      expect(find.text('2 INCIDENTS'), findsOneWidget);
      expect(find.text('REVIEW'), findsNWidgets(2));

      // Below the fold: the counters /incidents/stats returns, none invented.
      for (final label in [
        'METRO MANILA NOW',
        'Live now',
        'To verify',
        'Units out',
      ]) {
        expect(find.text(label, skipOffstage: false), findsOneWidget);
      }
      await done(tester);
    });

    testWidgets('nothing waiting says what will arrive (R02)', (tester) async {
      incidents.clear();
      await shell(tester);
      expect(find.text('NO INCIDENT NEEDS TANKER 1'), findsOneWidget);
      expect(
        find.textContaining('Incidents that ask for Fire Volunteer'),
        findsOneWidget,
      );
      expect(find.text('REVIEW'), findsNothing);
      await done(tester);
    });
  });

  group('the brief', () {
    testWidgets('a Reported Area: I am going verifies, then responds (R03, '
        'R04)', (tester) async {
      await shell(tester);
      await tester.tap(find.text('REVIEW').first);
      await settle(tester);
      expect(find.text('AREA 1.2'), findsOneWidget);
      // Figma RES-03: the brief is the "Fire report".
      expect(find.text('FIRE REPORT'), findsOneWidget);
      expect(find.text('3 citizens'), findsOneWidget);
      expect(find.text('Fire, Medical', skipOffstage: false), findsOneWidget);
      expect(find.text('I AM GOING'), findsOneWidget);
      expect(find.text('VERIFY, WITHOUT GOING'), findsOneWidget);

      await tester.tap(find.text('I AM GOING'));
      await settle(tester);
      expect(find.text('Go to Area 1.2?'), findsOneWidget);
      expect(find.textContaining('You go as Tanker 1'), findsOneWidget);
      expect(
        find.textContaining('Going verifies this incident'),
        findsOneWidget,
      );
      await tester.tap(find.text('I AM GOING').last);
      await settle(tester);
      expect(posted, ['/incidents/a1/verify', '/incidents/a1/self-dispatch']);
      await done(tester);
    });

    testWidgets('Reports opens every report', (tester) async {
      await pump(
        tester,
        (client) => ResponderIncidentScreen(
          incidentId: 'a2',
          myId: 'me',
          agency: 'fire_volunteer',
          unit: 'Tanker 1',
          api: client,
        ),
      );
      expect(find.text('BACK TO DUTY'), findsOneWidget);
      // Under the alarm status since v1.12.60: scrolled to.
      await tester.scrollUntilVisible(
        find.text('Reports'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Reports'));
      await settle(tester);
      await tester.tap(find.text('Reports'));
      await settle(tester);
      expect(find.text('1 report'), findsOneWidget);
      expect(find.text('Citizen · 100% verified'), findsOneWidget);
      await done(tester);
    });
  });

  group('the run', () {
    Future<void> run(WidgetTester tester, String status, {bool active = true}) {
      incidents['a3'] = area('a3', 'Area 3.1', status);
      dispatches.add({
        'id': 'd1',
        'responder_id': 'me',
        'status': active ? 'active' : 'completed',
        'vehicle_name': 'Tanker 1',
        'crew_role': 'driver',
        'responder_name': 'J. Pineda',
        // Their own arrival, not the first crew's (v2.0.17).
        if (status == 'arrived') 'arrived_at': ago(3),
      });
      return pump(
        tester,
        (client) => ResponderIncidentScreen(
          incidentId: 'a3',
          myId: 'me',
          agency: 'fire_volunteer',
          unit: 'Tanker 1',
          api: client,
        ),
      ).then((_) {});
    }

    // 16 Dec 2026 ("Coordinator and units on scene"): the units going see
    // who needs help, as the Coordinator does, and the roll call.
    testWidgets('a citizen who needs help, and the roll call', (tester) async {
      rollCall = {
        'safe': 5,
        'need_help': 1,
        'not_in_area': 2,
        'updated_at': ago(1),
        'help_visible': true,
        'help': [
          {
            'user_id': 'u9',
            'name': 'Maria',
            'phone': '+639171230142',
            'lat': 14.5382,
            'lng': 121.0018,
            'raised_at': ago(2),
          },
        ],
        'fire_out_votes': 0,
        'fire_out_window_minutes': 10,
      };
      await run(tester, 'en_route');
      expect(find.textContaining('NEED HELP ·'), findsOneWidget);
      expect(find.text('Citizen needs help'), findsOneWidget);
      expect(find.text('•••• ••• 0142'), findsOneWidget);
      expect(find.textContaining('north-east of the fire'), findsOneWidget);
      expect(find.text('SAFETY ROLL CALL · 100 M'), findsOneWidget);
      await tester.ensureVisible(find.byType(SafetyRollCallStrip));
      await settle(tester);
      expect(find.bySemanticsLabel(RegExp(r'\b5 Safe\b')), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(r'\b2 Not in area\b')),
        findsOneWidget,
      );
      await done(tester);
    });

    testWidgets('on the way: navigate, at the scene, and the codes', (
      tester,
    ) async {
      await run(tester, 'en_route');
      expect(find.text('AREA 3.1 — ON ROUTE'), findsOneWidget);
      expect(find.text('ON THE WAY'), findsOneWidget);
      expect(find.text('NAVIGATE'), findsOneWidget);
      // A server before v1.12.56 takes no decline: the old confirm (R08).
      await tester.tap(find.text('I’M AT THE SCENE'));
      await settle(tester);
      expect(find.text('Mark arrived?'), findsOneWidget);
      await tester.tap(find.text('MARK ARRIVED').last);
      await settle(tester);
      expect(posted, ['/incidents/a3/arrived']);
      // Further down: the unit and the codes a crew sends command.
      for (final row in [
        'Tanker 1',
        'Need water',
        'Need assistance',
        'Escalate to BFP',
      ]) {
        await tester.scrollUntilVisible(find.text(row), 150);
        expect(find.text(row), findsOneWidget, reason: row);
      }
      await done(tester);
    });

    testWidgets('on scene: what happens next, and telling command it is out '
        '(R09)', (tester) async {
      await run(tester, 'arrived');
      expect(find.text('ON SCENE'), findsOneWidget);
      // Below the on-scene requests (Figma RES-18).
      await tester.scrollUntilVisible(find.text('WHAT HAPPENS NEXT'), 200);
      expect(find.text('WHAT HAPPENS NEXT'), findsOneWidget);
      expect(find.textContaining('Arrived '), findsOneWidget);
      expect(find.text('Your location is still shared'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Fire is out'), 200);
      await tester.tap(find.text('Fire is out'));
      await settle(tester);
      // A shortcut asks first (v1.12.59).
      expect(posted, isEmpty);
      await settle(tester); // Send arms after half a second
      await tester.tap(find.text('SEND FC-3'));
      await settle(tester);
      expect(posted, ['/fire-codes/c3/press']);
      await done(tester);
    });

    // v2.0.18: "Need water is unavailable", for the whole run.
    testWidgets('a page opened without a signal asks for the codes again', (
      tester,
    ) async {
      noCodes = true;
      await run(tester, 'arrived');
      await tester.scrollUntilVisible(find.text('Fire is out'), 200);
      await tester.tap(find.text('Fire is out'));
      await settle(tester);
      expect(find.text('Could not send. Check your signal.'), findsOneWidget);
      noCodes = false;
      await tester.tap(find.text('Fire is out'));
      await settle(tester);
      await settle(tester); // Send arms after half a second
      await tester.tap(find.text('SEND FC-3'));
      await settle(tester);
      expect(posted, ['/fire-codes/c3/press']);
      await done(tester);
    });

    testWidgets("the run has the coordinator's Fire codes drawer (v1.12.59)", (
      tester,
    ) async {
      await run(tester, 'arrived');
      await tester.scrollUntilVisible(find.text('Fire codes'), 150);
      await tester.ensureVisible(find.text('Fire codes'));
      await settle(tester);
      await tester.tap(find.text('Fire codes'));
      await settle(tester);
      expect(find.byType(FireCodesSheet), findsOneWidget);
      expect(
        find.textContaining('are pressed by Fire Volunteer'),
        findsNothing,
      );
      expect(posted, isEmpty);
      await done(tester);
    });

    testWidgets('stood down after fire out (R10)', (tester) async {
      await run(tester, 'fire_out', active: false);
      expect(find.text('STOOD DOWN'), findsOneWidget);
      expect(find.text('Location sharing stopped'), findsOneWidget);
      expect(find.text('WHAT HAPPENED'), findsOneWidget);
      expect(find.text('Need water'), findsNothing, reason: 'the run is over');
      await tester.scrollUntilVisible(find.text('BACK TO DUTY'), 200);
      expect(find.text('BACK TO DUTY'), findsOneWidget);
      await done(tester);
    });

    testWidgets('RUN with no run says how one starts', (tester) async {
      await shell(tester);
      await tester.tap(
        find.bySemanticsLabel('Run — the fire you are going to'),
      );
      await settle(tester);
      expect(find.text('NO RUN'), findsOneWidget);
      await tester.tap(find.text('OPEN DUTY'));
      await settle(tester);
      expect(find.text('NEEDS A UNIT'), findsOneWidget);
      await done(tester);
    });
  });

  group('the field map', () {
    testWidgets('its legend: Areas coral, risk zones red, as every map', (
      tester,
    ) async {
      await shell(tester);
      await tab(tester, 'Map');
      // The chip row scrolls sideways; the later chips are past its edge.
      MapLayerChip chip(String label) => tester.widget<MapLayerChip>(
        find.byWidgetPredicate(
          (w) => w is MapLayerChip && w.label == label,
          skipOffstage: false,
        ),
      );
      final pal = AppPalette.dark;
      expect(chip('Fires').tone, pal.accentInk);
      expect(chip('Fires').on, isTrue);
      expect(chip('Hydrants').tone, pal.water);
      expect(chip('Shelters').tone, pal.ok);
      await tester.drag(
        find.byWidgetPredicate(
          (w) => w is MapLayerChip && w.label == 'Shelters',
          skipOffstage: false,
        ),
        const Offset(-300, 0),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(chip('Risk zones').tone, pal.live);

      // The Areas' circles; the ripple over them is its own layer (v1.12.58).
      final circles = tester
          .widgetList<CircleLayer>(find.byType(CircleLayer))
          .first
          .circles;
      expect(circles, isNotEmpty);
      expect(circles.first.color, pal.incidentTint);
      expect(find.text('TANKER 1'), findsOneWidget);
      expect(find.text('Location sharing is off'), findsOneWidget);
      expect(find.text('AROUND YOU'), findsOneWidget);
      await done(tester);
    });

    // Figma RES-11: the crew stands in the part of the map over the sheet.
    testWidgets('opens on the last spot, clear of the sheet', (tester) async {
      const here = LatLng(14.5378, 121.0014);
      LastPlace.remember(here);
      await shell(tester);
      await tab(tester, 'Map');
      final cover = tester.widget<MapCover>(find.byType(MapCover)).cover;
      final camera = MapCamera.of(
        tester.element(find.byType(MarkerLayer).first),
      );
      expect(cover.value, greaterThan(100));
      expect(
        metresBetween(middleInView(camera, cover.value), here),
        lessThan(25),
      );
      await done(tester);
    });

    testWidgets('around you: what is near, nearest first', (tester) async {
      LivePosition.instance.offer(const LatLng(14.5378, 121.0014));
      await shell(tester);
      await tab(tester, 'Map');
      expect(find.text('WITHIN 500 M'), findsOneWidget);
      await done(tester);
    });

    testWidgets('around you: no hydrant that a check found not working, and a '
        'court without a roof says so', (tester) async {
      Map<String, dynamic> hydrant(String code, String status, double north) =>
          {
            'id': code,
            'code': code,
            'latitude': 14.5378 + north / 111195,
            'longitude': 121.0014,
            'effective_status': status,
            'verified': status != 'unknown',
            'ground_truth_at': status == 'unknown' ? null : ago(60),
          };
      hydrants = [
        hydrant('H-1', 'non_operational', 40),
        hydrant('H-2', 'operational', 80),
        hydrant('H-3', 'unknown', 120),
      ];
      shelters = [
        {
          'id': 's1',
          'name': null,
          'latitude': 14.5378 + 200 / 111195,
          'longitude': 121.0014,
          'is_active': true,
          'has_roof': false,
        },
      ];
      LivePosition.instance.offer(const LatLng(14.5378, 121.0014));
      await shell(tester);
      await tab(tester, 'Map');
      await settle(tester);
      expect(find.text('40 m', skipOffstage: false), findsNothing);
      expect(find.text('80 m', skipOffstage: false), findsOneWidget);
      expect(
        find.textContaining('Functional', skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.textContaining('Unverified', skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.textContaining('No roof', skipOffstage: false),
        findsOneWidget,
      );
      await done(tester);
    });
  });

  group('Profile', () {
    testWidgets('settings, and what a responder can do (R13, R14)', (
      tester,
    ) async {
      await shell(tester);
      await tab(tester, 'Profile');
      expect(find.text('PROFILE'), findsOneWidget);
      expect(find.text('Responder — Fire Volunteer, Tanker 1'), findsOneWidget);
      expect(find.text('Incident sounds'), findsOneWidget);
      expect(find.text('Voice directions'), findsOneWidget);
      expect(find.text('Map rotation'), findsOneWidget);
      // More comes right after the settings, as Figma RES-13 draws it.
      final more = find.widgetWithText(ListRow, 'What you can do');
      final register = find.widgetWithText(ListRow, 'Affiliate registration');
      expect(more, findsOneWidget);
      expect(register, findsOneWidget);
      // The Account rows every staff Profile has, last.
      await tester.scrollUntilVisible(
        find.text('Change password'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Language'), findsOneWidget);
      expect(find.text('Theme'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Language')).dy,
        greaterThan(tester.getTopLeft(register).dy),
      );
      await tester.scrollUntilVisible(
        more,
        -200,
        scrollable: find.byType(Scrollable).last,
      );
      // The row may sit under the bar at this size; open it as a tap would.
      tester.widget<ListRow>(more).onTap!();
      await settle(tester);
      expect(find.text('WHAT YOU CAN DO'), findsOneWidget);
      expect(
        find.text('Reject an incident', skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.text('Coordinators only', skipOffstage: false),
        findsOneWidget,
      );
      await done(tester);
    });
  });
}
