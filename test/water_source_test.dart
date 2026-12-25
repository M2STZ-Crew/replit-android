import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/api/session.dart';
import 'package:replit/models/water_source.dart';
import 'package:replit/navigation/nav_route.dart';
import 'package:replit/navigation/routing_service.dart';
import 'package:replit/navigation/voice_guide.dart';
import 'package:replit/screens/directions_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/coordinator_kit.dart';
import 'package:replit/widgets/design.dart' show SettingOption;
import 'package:replit/widgets/map_marker.dart';
import 'package:replit/widgets/place_sheet.dart';
import 'package:replit/widgets/water_source_sheet.dart';

import 'navigation_test.dart' as nt;

/// v1.12.55 (backend v1.12.43), 19 Nov 2026: water sources from the staff
/// map. Fire Volunteer and BFP coordinators and responders check a hydrant or
/// cistern, "unverified, functional, and non-functional only" (v2.0.4); their
/// coordinators change and switch off sources for an Admin to approve; every
/// staff member gets directions, by car. Adding one is in
/// water_resources_test.dart (v2.0.2).
String _ago(Duration d) => DateTime.now().subtract(d).toUtc().toIso8601String();

Map<String, dynamic> _hydrant([Map<String, dynamic> more = const {}]) => {
  'id': 'h1',
  'code': 'H-17',
  'latitude': 14.5378,
  'longitude': 121.0014,
  'address': 'F. Victor Street, Pasay',
  'bfp_status': 'unknown',
  'effective_status': 'non_operational',
  'verified': true,
  'ground_truth_at': _ago(const Duration(hours: 2)),
  'ground_truth_notes': 'The valve is stuck.',
  'checked_by_name': 'Ana Cruz',
  'checked_by_org': 'BFP Pasay',
  ...more,
};

Map<String, dynamic> _cistern([Map<String, dynamic> more = const {}]) => {
  'id': 'c1',
  'code': 'C-03',
  'name': 'Barangay 76 cistern',
  'latitude': 14.5366,
  'longitude': 121.0009,
  'address': 'Taft Avenue, Barangay 76',
  'status': 'unknown',
  'verified': false,
  'capacity_liters': 40000,
  ...more,
};

Map<String, dynamic> _water() => {
  'id': 'w1',
  'name': 'Tripa de Gallina',
  'water_type': 'river',
  'latitude': 14.536,
  'longitude': 121.004,
  'is_accessible': true,
};

WaterPowers _as(String role, String? agency) =>
    WaterPowers.of({'role': role, 'agency_type': agency});

/// An API that answers every request with [reply], and keeps what was sent.
({ApiClient api, List<http.Request> sent}) _server([
  Map<String, dynamic> reply = const {'id': 'r1', 'status': 'pending'},
]) {
  final sent = <http.Request>[];
  final api = ApiClient(
    client: MockClient((request) async {
      sent.add(request);
      return http.Response(jsonEncode(reply), 201);
    }),
  );
  return (api: api, sent: sent);
}

/// A screen with a button that runs [open], pressed.
Future<void> _open(
  WidgetTester tester,
  Future<void> Function(BuildContext context) open,
) async {
  tester.view.physicalSize = const Size(402, 874);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => open(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String text) async {
  final target = find.text(text);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// A phone at H-17 with a 5 m fix.
class _Geo extends GeolocatorPlatform {
  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => Position(
    latitude: 14.5378,
    longitude: 121.0014,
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

class _Voice extends VoiceGuide {
  @override
  Future<void> speak(String text) async {}

  @override
  Future<void> stop() async {}
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Session.instance.clear();
    Session.instance.accessToken = 'token';
  });

  test('who may do what with water', () {
    final fv = _as('sub_admin', 'fire_volunteer');
    expect((fv.check, fv.propose), (true, true));
    final bfp = _as('sub_admin', 'bfp');
    expect((bfp.check, bfp.propose), (true, true));
    final crew = _as('response_team', 'bfp');
    expect((crew.check, crew.propose), (true, false));
    for (final (role, agency) in [
      ('sub_admin', 'police'),
      ('response_team', 'medical'),
      ('general_user', null),
    ]) {
      final none = _as(role, agency);
      expect((none.check, none.propose), (false, false), reason: role);
    }
  });

  test('a source reads its kind, status and who checked it', () {
    final hydrant = WaterSource.from(WaterKind.hydrant, _hydrant())!;
    expect(hydrant.title, 'H-17');
    expect(hydrant.status, WaterStatus.nonFunctional);
    expect((hydrant.stateWord, hydrant.works), ('Non-functional', false));
    expect(hydrant.checkedBy, 'BFP Pasay');
    final cistern = WaterSource.from(
      WaterKind.cistern,
      _cistern({'status': 'operational', 'verified': true}),
    )!;
    expect((cistern.stateWord, cistern.works), ('Functional', true));
    final water = WaterSource.from(WaterKind.water, _water())!;
    expect((water.title, water.status), ('Tripa de Gallina', null));
    expect((water.stateWord, water.works), ('Accessible', null));
    expect(WaterSource.from(WaterKind.water, {'id': 'w2'}), isNull);
    expect(WaterKind.ofLayer('cisterns'), WaterKind.cistern);
    expect(WaterKind.ofLayer('evac'), isNull);
    expect(WaterStatus.parse('something new'), WaterStatus.unverified);
    expect(WaterStatus.values.map((s) => s.word), [
      'Unverified',
      'Functional',
      'Non-functional',
    ]);
  });

  test('a check older than 6 months no longer counts', () {
    final old = WaterSource.from(
      WaterKind.hydrant,
      _hydrant({'verified': false}),
    )!;
    expect((old.stateWord, old.works), ('Unverified', null));
  });

  for (final (who, powers, buttons) in [
    ('a police coordinator', _as('sub_admin', 'police'), ['DIRECTIONS']),
    (
      'a BFP responder',
      _as('response_team', 'bfp'),
      ['DIRECTIONS', 'CHECK THIS HYDRANT'],
    ),
    (
      'a Fire Volunteer coordinator',
      _as('sub_admin', 'fire_volunteer'),
      ['DIRECTIONS', 'CHECK THIS HYDRANT', 'EDIT DETAILS', 'SWITCH OFF'],
    ),
  ]) {
    testWidgets('the hydrant sheet offers $who only what they may do', (
      tester,
    ) async {
      final source = WaterSource.from(WaterKind.hydrant, _hydrant())!;
      await _open(
        tester,
        (context) => showFrameSheet<WaterAction>(
          context,
          builder: (_) => WaterSourceSheet(source: source, powers: powers),
        ),
      );
      expect(find.text('Non-functional'), findsOneWidget);
      expect(find.text('Checked 2 hours ago by BFP Pasay'), findsOneWidget);
      expect(find.text('The valve is stuck.'), findsOneWidget);
      for (final label in [
        'DIRECTIONS',
        'CHECK THIS HYDRANT',
        'EDIT DETAILS',
        'SWITCH OFF',
      ]) {
        expect(
          find.text(label),
          buttons.contains(label) ? findsOneWidget : findsNothing,
          reason: label,
        );
      }
    });
  }

  for (final (kind, row, words, path, status) in [
    (
      WaterKind.hydrant,
      _hydrant({'verified': false, 'ground_truth_at': null}),
      'CHECK THIS HYDRANT',
      '/map/hydrants/h1/ground-truth',
      'effective_status',
    ),
    (
      WaterKind.cistern,
      _cistern(),
      'CHECK THIS CISTERN',
      '/map/underground-cisterns/c1/ground-truth',
      'status',
    ),
  ]) {
    testWidgets('a BFP responder checks a ${kind.name}: two answers, saved at '
        'once', (tester) async {
      final answer = {...row, status: 'operational', 'verified': true};
      final server = _server(answer);
      Map<String, dynamic>? checked;
      await _open(tester, (context) async {
        checked = await openWaterSource(
          context,
          source: WaterSource.from(kind, row)!,
          powers: _as('response_team', 'bfp'),
          api: server.api,
        );
      });
      expect(find.text('Unverified'), findsOneWidget);
      expect(find.text('Nobody has checked it yet'), findsOneWidget);
      await _tap(tester, words);
      expect(find.byType(SettingOption), findsNWidgets(2));
      expect(find.text('Water comes out'), findsOneWidget);
      expect(find.text('Dry, broken or blocked'), findsOneWidget);
      expect(find.text('CHOOSE A STATUS'), findsOneWidget);
      await _tap(tester, 'Functional');
      await tester.enterText(find.byType(TextField), 'Weak flow at 8 PM.');
      await _tap(tester, 'SAVE: FUNCTIONAL');

      final request = server.sent.single;
      expect(request.url.path, endsWith(path));
      expect(jsonDecode(request.body), {
        'status': 'operational',
        'notes': 'Weak flow at 8 PM.',
      });
      expect(find.text('Saved. Every map shows it now.'), findsOneWidget);
      expect(checked, answer, reason: 'the map draws the answer');
    });
  }

  testWidgets('a check that fails says why and keeps the answer', (
    tester,
  ) async {
    final api = ApiClient(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({'error': 'forbidden', 'message': 'Not your hydrant.'}),
          403,
        ),
      ),
    );
    await _open(
      tester,
      (context) => showFrameSheet<Map<String, dynamic>>(
        context,
        builder: (_) => WaterCheckSheet(
          source: WaterSource.from(WaterKind.hydrant, _hydrant())!,
          api: api,
        ),
      ),
    );
    await _tap(tester, 'Non-functional');
    await _tap(tester, 'SAVE: NON-FUNCTIONAL');
    expect(find.text('Not your hydrant.'), findsOneWidget);
    expect(find.text('SAVE: NON-FUNCTIONAL'), findsOneWidget);
  });

  testWidgets('one checked long ago says why it is unverified again', (
    tester,
  ) async {
    await _open(
      tester,
      (context) => openWaterSource(
        context,
        source: WaterSource.from(
          WaterKind.hydrant,
          _hydrant({
            'verified': false,
            'ground_truth_at': _ago(const Duration(days: 200)),
          }),
        )!,
        powers: _as('sub_admin', 'police'),
        api: _server().api,
      ),
    );
    expect(find.text('Unverified'), findsOneWidget);
    expect(
      find.text(
        'Checked 200 days ago by BFP Pasay. A check counts for 6 months.',
      ),
      findsOneWidget,
    );
    expect(
      find.text('View only. Fire Volunteer and BFP teams check it.'),
      findsOneWidget,
    );
  });

  testWidgets('switching water off says why and waits for an Admin', (
    tester,
  ) async {
    final server = _server();
    await _open(tester, (context) async {
      await openWaterSource(
        context,
        source: WaterSource.from(WaterKind.water, _water())!,
        powers: _as('sub_admin', 'fire_volunteer'),
        api: server.api,
      );
    });
    expect(find.textContaining('CHECK THIS'), findsNothing, reason: 'a river');
    expect(find.text('Accessible'), findsOneWidget);
    await _tap(tester, 'SWITCH OFF');
    expect(find.text('SAY WHY TO SEND'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Dried up since October.');
    await tester.pump();
    await _tap(tester, 'SEND FOR APPROVAL');

    final request = server.sent.single;
    expect(request.url.path, endsWith('/map-layer-requests'));
    expect(jsonDecode(request.body), {
      'layer_type': 'bodies_of_water',
      'operation': 'update',
      'target_id': 'w1',
      'proposed_data': {'is_active': false},
      'reason': 'Dried up since October.',
    });
    expect(find.text('Sent to an Admin to approve.'), findsOneWidget);
  });

  testWidgets('an edit sends only what changed', (tester) async {
    final server = _server();
    await _open(
      tester,
      (context) => showFrameSheet<bool>(
        context,
        builder: (_) => WaterDetailsSheet(
          source: WaterSource.from(WaterKind.hydrant, _hydrant())!,
          api: server.api,
        ),
      ),
    );
    expect(find.text('CHANGE SOMETHING TO SEND'), findsOneWidget);
    // Code, then address, then the note for the Admin.
    await tester.enterText(
      find.byType(TextField).at(1),
      'F. Victor Street corner Taft Avenue',
    );
    await tester.pump();
    await _tap(tester, 'SEND FOR APPROVAL');

    expect(jsonDecode(server.sent.single.body), {
      'layer_type': 'hydrant',
      'operation': 'update',
      'target_id': 'h1',
      'proposed_data': {'address': 'F. Victor Street corner Taft Avenue'},
    });
  });

  testWidgets('staff tap a shelter for its details and car directions', (
    tester,
  ) async {
    GeolocatorPlatform.instance = _Geo();
    await _open(
      tester,
      (context) => openPlace(context, MapMarkerKind.shelter, {
        'id': 's1',
        'name': 'Pasay Sports Complex',
        'latitude': 14.5450,
        'longitude': 121.0014,
        'address': 'P. Burgos Street',
        'city': 'Pasay City',
        'capacity': 300,
        'has_roof': true,
      }),
    );
    expect(find.text('SHELTER'), findsOneWidget);
    expect(find.text('No roof'), findsNothing);
    expect(find.text('Pasay Sports Complex'), findsOneWidget);
    expect(find.text('P. Burgos Street, Pasay City'), findsOneWidget);
    expect(find.text('300 people'), findsOneWidget);
    await tester.tap(find.text('DIRECTIONS'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final screen = tester.widget<DirectionsScreen>(
      find.byType(DirectionsScreen),
    );
    expect(screen.to, DirectionsTo.place);
    expect(screen.placeKind, MapMarkerKind.shelter);
    expect(screen.destName, 'Pasay Sports Complex');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  // v2.0.4: stations, hospitals and courts of every city.
  for (final (kind, row, eyebrow, name) in [
    (
      MapMarkerKind.openCourt,
      {'name': 'Basketball court', 'address': 'Rizal Street, Barangay 5'},
      'SHELTER',
      'Basketball court',
    ),
    (MapMarkerKind.openCourt, {'name': null}, 'SHELTER', 'Evacuation site'),
    (
      MapMarkerKind.fireStation,
      {'name': 'Tondo Fire Station', 'city': 'Manila'},
      'FIRE STATION',
      'Tondo Fire Station',
    ),
    (
      MapMarkerKind.police,
      {'city': 'Makati'},
      'POLICE STATION',
      'Police station',
    ),
    (MapMarkerKind.hospital, {'city': 'Pasig'}, 'HOSPITAL', 'Hospital'),
  ]) {
    testWidgets('a tap on a ${kind.name} says what it is: $name', (
      tester,
    ) async {
      await _open(
        tester,
        (context) => openPlace(context, kind, {
          'id': 'p1',
          'latitude': 14.5450,
          'longitude': 121.0014,
          ...row,
        }),
      );
      expect(find.text(eyebrow), findsOneWidget);
      expect(find.text(name), findsOneWidget);
      expect(
        find.text('No roof'),
        kind == MapMarkerKind.openCourt ? findsOneWidget : findsNothing,
      );
      expect(find.text('DIRECTIONS'), findsOneWidget);
    });
  }

  testWidgets('directions to a hydrant are by car', (tester) async {
    GeolocatorPlatform.instance = _Geo();
    Future<RouteSet> fetch(
      LatLng from,
      LatLng to, {
      double? headingDeg,
    }) async => RouteSet(
      routes: parseRoutes(
        nt.answer([
          (
            points: [from, to],
            steps: [
              nt.step('depart', from, distance: 800, duration: 120),
              nt.step('arrive', to),
            ],
            duration: 120,
            summary: '',
            congestion: null,
            typical: null,
          ),
        ]),
      ),
      provider: 'mapbox',
      trafficAware: true,
    );
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: DirectionsScreen(
          destLat: 14.5450,
          destLng: 121.0014,
          destName: 'H-17',
          to: DirectionsTo.place,
          placeKind: MapMarkerKind.hydrant,
          fetchRoute: fetch,
          voice: _Voice(),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(tester.takeException(), isNull);
    expect(find.text('DRIVING DIRECTIONS'), findsOneWidget);
    expect(find.text('On foot'), findsNothing);
    expect(find.text('ROUTE TO SAFETY'), findsNothing);
  });
}
