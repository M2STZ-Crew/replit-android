import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/location/responder_tracker.dart';
import 'package:replit/models/area_view.dart';
import 'package:replit/models/field_ops.dart';
import 'package:replit/models/runs.dart';
import 'package:replit/screens/coordinator/coordinator_shell.dart';
import 'package:replit/screens/coordinator/live_incident.dart';
import 'package:replit/screens/responder/decline_report_screen.dart';
import 'package:replit/screens/responder/responder_incident_screen.dart';
import 'package:replit/screens/responder/responder_shell.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/coordinator_kit.dart';
import 'package:replit/widgets/field_ops.dart' show FieldActions;
import 'package:replit/widgets/staff_shell.dart' show StaffAccount;

/// A location service that answers but never moves.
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

/// Location off: a coordinator's own run shares nothing in these tests.
class _NoLocation extends _QuietGeo {
  @override
  Future<bool> isLocationServiceEnabled() async => false;
}

/// v1.12.71 (Stage 3, Figma 07 · Responder J2 and J4): "I'm at the scene"
/// asks a fire team "Is there a fire?" first. Arrived marks them on scene and
/// the incident asks what is burning; declined sends the decline report,
/// which closes the incident as no emergency (server v1.12.56).
void main() {
  const me = {
    'id': 'me',
    'role': 'response_team',
    'agency_type': 'fire_volunteer',
    'organization_name': 'Tanker 1',
    'full_name': 'J. Pineda',
    'primary_org_id': 'o1',
  };

  final now = DateTime.now().toUtc();
  String ago(int minutes) =>
      now.subtract(Duration(minutes: minutes)).toIso8601String();

  /// An Area as server v1.12.56 sends it: `declined_at` says it takes a
  /// decline.
  Map<String, dynamic> area(String status, {bool declines = true}) => {
    'id': 'a5',
    'designation': 'Area 5.1',
    'status': status,
    'centroid_lat': 14.5381,
    'centroid_lng': 121.0014,
    'report_count': 2,
    'confidence_score': 0.46,
    'confidence_band': 'medium',
    'active_dispatch_count': 1,
    'reported_at': ago(9),
    'verified_at': ago(8),
    'arrived_at': status == 'arrived' ? ago(1) : null,
    'requested_agencies': ['fire_volunteer'],
    'accepted_agencies': ['fire_volunteer'],
    // The server asks what is burning (v1.12.34) ...
    'fire_type': null,
    // ... and takes a decline (v1.12.56).
    if (declines) 'declined_at': null,
  };

  late Map<String, dynamic> incident;
  late List<http.Request> sent;
  http.Response Function(http.Request req)? declineAnswer;
  FutureOr<http.Response> Function()? runsAnswer;

  /// The organisation's on-scene requests, newest first, and how the server
  /// answers a new one (v1.12.56).
  late List<Map<String, dynamic>> requests;
  http.Response Function(http.Request req)? requestAnswer;

  /// The hydrants on the map.
  late List<Map<String, dynamic>> hydrants;

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => Directory.systemTemp.path,
        );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GeolocatorPlatform.instance = _QuietGeo();
    PlaceNames.clear();
    PlaceNames.lookUp = (_, _) async => const PlaceName(
      street: 'F. Victor Street',
      place: 'Barangay 76, Pasay City',
    );
    StaffAccount.current = Map<String, dynamic>.of(me);
    ArrivalAnswers.clear();
    incident = area('en_route');
    sent = [];
    declineAnswer = null;
    runsAnswer = null;
    requests = [];
    requestAnswer = null;
    hydrants = [];
  });

  tearDown(() => ResponderTracker.instance.stop());

  ApiClient api() => ApiClient(
    client: MockClient((req) async {
      final path = req.url.path;
      http.Response json(Object body, [int code = 200]) => http.Response(
        jsonEncode(body),
        code,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
      if (req.method == 'POST') {
        sent.add(req);
        if (path.endsWith('/decline')) {
          final answer = declineAnswer;
          if (answer != null) return answer(req);
          incident = {
            ...incident,
            'status': 'declined',
            'declined_at': ago(0),
            'decline': {
              'category': 'other',
              'narrative': 'Steam from a dryer vent.',
              'has_photo': false,
              'declined_at': ago(0),
              'declined_by_name': 'J. Pineda',
              'declined_by_org': 'Tanker 1',
            },
          };
          return json(incident);
        }
        if (path.endsWith('/arrived')) {
          incident = {...incident, 'status': 'arrived', 'arrived_at': ago(0)};
        }
        if (path.endsWith('/requests')) {
          final answer = requestAnswer;
          if (answer != null) return answer(req);
          final asked = jsonDecode(utf8.decode(req.bodyBytes)) as Map;
          final item = <String, dynamic>{
            'id': 'q${requests.length + 1}',
            'area_id': 'a5',
            'kind': asked['kind'],
            'amount': asked['amount'],
            'equipment': asked['equipment'],
            'backup_agency': asked['backup_agency'],
            'urgency': asked['urgency'],
            'status': 'sent',
            'requested_by': 'me',
            'requested_by_name': 'J. Pineda',
            'organization_id': 'o1',
            'created_at': now.toIso8601String(),
          };
          requests = [item, ...requests];
          return json(item, 201);
        }
        if (path.endsWith('/water-readings')) {
          final reading = jsonDecode(utf8.decode(req.bodyBytes)) as Map;
          return json({
            'id': 'w1',
            'area_id': 'a5',
            ...reading,
            'created_at': now.toIso8601String(),
          }, 201);
        }
        return json(incident);
      }
      if (path == '/incidents/runs') {
        final answer = runsAnswer;
        return answer == null ? json({'runs': []}) : await answer();
      }
      if (path.endsWith('/dispatches')) {
        return json([
          {
            'id': 'd1',
            'responder_id': 'me',
            'status': 'active',
            'vehicle_name': 'Tanker 1',
            // The only crew: the fire was reached when it arrived.
            'arrived_at': incident['arrived_at'],
          },
        ]);
      }
      if (path.endsWith('/roll-call')) {
        return http.Response('{"detail":"Not Found"}', 404);
      }
      if (path.endsWith('/reports')) return json([]);
      if (path.endsWith('/requests')) return json(requests);
      if (path.startsWith('/incidents/')) return json(incident);
      if (path == '/map/hydrants') return json(hydrants);
      return json([]);
    }),
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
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

  Future<void> done(WidgetTester tester) async {
    // A unit on the way shares its location: stop it, as the run's end does.
    await ResponderTracker.instance.stop();
    await tester.pumpWidget(const SizedBox());
    // Snack bars and the brief's quiet reloads run out.
    await tester.pump(const Duration(seconds: 5));
  }

  Widget brief(ApiClient client) => ResponderIncidentScreen(
    incidentId: 'a5',
    myId: 'me',
    agency: 'fire_volunteer',
    orgId: 'o1',
    unit: 'Tanker 1',
    api: client,
  );

  String body(http.Request req) => utf8.decode(req.bodyBytes);

  group('Runs (RES-12)', () {
    /// One run as server v1.12.56 sends it.
    Map<String, dynamic> run(
      String id, {
      required String street,
      required int hoursAgo,
      String? type = 'structural',
      bool arrived = true,
      String status = 'closed',
      bool practice = false,
    }) {
      final went = now.subtract(Duration(hours: hoursAgo));
      return {
        'dispatch_id': 'd$id',
        'area_id': id,
        'designation': 'Near $street',
        'place_line': 'Near $street, Barangay 76 Zone 10, Pasay',
        'status': status,
        'is_practice': practice,
        'fire_type': type,
        'dispatch_status': arrived ? 'completed' : 'withdrawn',
        'dispatched_at': went.toIso8601String(),
        'arrived_at': arrived
            ? went.add(const Duration(minutes: 8)).toIso8601String()
            : null,
      };
    }

    http.Response json(Object body) => http.Response(
      jsonEncode(body),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

    Map<String, dynamic> three() => {
      'this_month': 2,
      'arrived': 1,
      'stood_down': 1,
      'runs': [
        run('r1', street: 'F. Victor Street', hoursAgo: 0, status: 'fire_out'),
        run(
          'r2',
          street: 'Tramo Street',
          hoursAgo: 0,
          type: 'grass',
          arrived: false,
        ),
        run('r3', street: 'Taft Avenue', hoursAgo: 24 * 40, type: 'rubbish'),
      ],
    };

    Widget runsTab(ApiClient client) =>
        ResponderShell(me: me, api: client, startOn: ResponderTab.runs);

    test('reads the counts and each run, and skips what it cannot read', () {
      final summary = RunsSummary.fromJson({
        'this_month': 3,
        'arrived': 2,
        'stood_down': 1,
        'runs': [
          run('r1', street: 'F. Victor Street', hoursAgo: 1),
          {
            ...run('r2', street: 'x', hoursAgo: 2, type: null),
            'designation': 'Taft Avenue corner Gil Puyat Avenue',
            'place_line':
                'Taft Avenue corner Gil Puyat Avenue, Barangay 76, Pasay',
            'status': 'declined',
          },
          run('r3', street: 'Tramo Street', hoursAgo: 3, arrived: false),
          {'dispatch_id': 'no area, no time'},
        ],
      });
      expect(summary.thisMonth, 3);
      expect(summary.stoodDown, 1);
      expect(summary.runs, hasLength(3));
      expect(summary.runs[0].title, 'Structural fire — F. Victor Street');
      expect(summary.runs[0].near, 'Near F. Victor Street');
      expect(summary.runs[0].arrived, isTrue);
      expect(
        summary.runs[1].title,
        'No fire found — Taft Avenue corner Gil Puyat Avenue',
      );
      expect(summary.runs[2].stoodDown, isTrue);
      expect(summary.runs[2].going, isFalse);
    });

    test('days and months are Manila time', () {
      final today = DateTime.utc(2026, 12, 17, 10);
      expect(runDay(DateTime.utc(2026, 12, 17, 1), now: today), 'Today');
      expect(runDay(DateTime.utc(2026, 12, 16, 23), now: today), 'Yesterday');
      expect(runDay(DateTime.utc(2026, 10, 12, 18), now: today), '12 October');
      expect(
        runDay(DateTime.utc(2025, 10, 12, 18), now: today),
        '12 October 2025',
      );
      expect(monthTitle(DateTime.utc(2026, 10, 1), now: today), 'October');
      expect(
        monthTitle(DateTime.utc(2025, 9, 1), now: today),
        'September 2025',
      );
      // 23:30 UTC on 30 November is 7:30 on 1 December in Manila.
      final manila = manilaTime(DateTime.utc(2026, 11, 30, 23, 30));
      expect((manila.month, manila.day, manila.hour), (12, 1, 7));
    });

    testWidgets('this month\'s counts, the runs by month, and the filter', (
      tester,
    ) async {
      runsAnswer = () => json(three());
      await pump(tester, runsTab);
      expect(find.text('RUNS'), findsOneWidget);
      expect(find.bySemanticsLabel('2 This month'), findsOneWidget);
      expect(find.bySemanticsLabel('1 Arrived'), findsOneWidget);
      expect(find.bySemanticsLabel('1 Stood down'), findsOneWidget);
      final thisMonth = monthTitle(manilaTime(now)).toUpperCase();
      expect(find.text(thisMonth), findsOneWidget);
      expect(find.text('2 RUNS'), findsOneWidget);
      expect(find.text('Structural fire — F. Victor Street'), findsOneWidget);
      expect(find.text('Grass fire — Tramo Street'), findsOneWidget);
      expect(find.text('Today — stood down before arrival'), findsOneWidget);
      expect(find.text('Fire out'), findsOneWidget);
      expect(find.text('1 RUN'), findsOneWidget, reason: 'an older month');

      await tester.tap(find.bySemanticsLabel('1 Stood down'));
      await settle(tester);
      expect(find.text('Grass fire — Tramo Street'), findsOneWidget);
      expect(find.text('Structural fire — F. Victor Street'), findsNothing);
      expect(find.text('Rubbish fire — Taft Avenue'), findsNothing);

      await tester.tap(find.bySemanticsLabel('1 Arrived'));
      await settle(tester);
      expect(find.text('Grass fire — Tramo Street'), findsNothing);
      expect(find.text('Structural fire — F. Victor Street'), findsOneWidget);
      expect(find.text('Rubbish fire — Taft Avenue'), findsOneWidget);
      await done(tester);
    });

    testWidgets('no runs: the empty card, never while loading', (tester) async {
      final answer = Completer<http.Response>();
      runsAnswer = () => answer.future;
      await pump(tester, runsTab);
      expect(find.bySemanticsLabel('Loading your runs…'), findsOneWidget);
      expect(find.bySemanticsLabel('This month'), findsOneWidget);
      expect(find.text('NO RUNS YET'), findsNothing);
      answer.complete(json({'this_month': 0, 'runs': []}));
      await settle(tester);
      expect(find.bySemanticsLabel('Loading your runs…'), findsNothing);
      expect(find.text('NO RUNS YET'), findsOneWidget);
      expect(find.text('Runs you go on appear here.'), findsOneWidget);
      await done(tester);
    });

    testWidgets('could not load: say so, and Try again loads it', (
      tester,
    ) async {
      runsAnswer = () => http.Response('{"detail":"down"}', 500);
      await pump(tester, runsTab);
      expect(find.text("Couldn't load this list"), findsOneWidget);
      expect(find.text('NO RUNS YET'), findsNothing);
      runsAnswer = () => json(three());
      await tester.tap(find.text('TRY AGAIN'));
      await settle(tester);
      expect(find.text("Couldn't load this list"), findsNothing);
      expect(find.text('Structural fire — F. Victor Street'), findsOneWidget);
      await done(tester);
    });

    testWidgets('a run opens its brief', (tester) async {
      runsAnswer = () => json(three());
      await pump(tester, runsTab);
      await tester.tap(find.text('Structural fire — F. Victor Street'));
      await settle(tester);
      expect(find.byType(ResponderIncidentScreen), findsOneWidget);
      await done(tester);
    });

    testWidgets('a practice run says so', (tester) async {
      runsAnswer = () =>
          json({
            'this_month': 1,
            'arrived': 0,
            'stood_down': 1,
            'runs': [
              run(
                'p1',
                street: 'F. Victor Street',
                hoursAgo: 0,
                arrived: false,
                practice: true,
              ),
            ],
          });
      await pump(tester, runsTab);
      expect(
        find.text('Practice · Today — stood down before arrival'),
        findsOneWidget,
      );
      await done(tester);
    });
  });

  group('the decline report, as the server sends it', () {
    test('reads the category, what was found and who sent it', () {
      final report = DeclineReport.fromJson({
        'category': 'wrong_address',
        'narrative': '  Nothing at this address.  ',
        'has_photo': true,
        'declined_at': '2026-12-17T13:51:00Z',
        'declined_by_name': 'J. Pineda',
        'declined_by_org': 'Tanker 1',
      })!;
      expect(report.category, DeclineCategory.wrongAddress);
      expect(report.narrative, 'Nothing at this address.');
      expect(report.hasPhoto, isTrue);
      expect(report.declinedAt, DateTime.utc(2026, 12, 17, 13, 51).toLocal());
      expect(report.declinedByOrg, 'Tanker 1');
    });

    test('nothing, or a category this build does not know, is no report', () {
      expect(DeclineReport.fromJson(null), isNull);
      expect(
        DeclineReport.fromJson({'category': 'aliens', 'narrative': 'x y z'}),
        isNull,
      );
      expect(DeclineCategory.fromWire('already_extinguished'), isNotNull);
    });

    test('an Area takes a decline only from a server that sends one', () {
      expect(AreaView(area('en_route')).offersDecline, isTrue);
      expect(
        AreaView(area('en_route', declines: false)).offersDecline,
        isFalse,
      );
    });
  });

  group('the lifecycle rail', () {
    testWidgets('a decline ends it at Declined, the fourth of four', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(body: LifecycleRail(status: 'declined')),
        ),
      );
      expect(find.text('Declined'), findsOneWidget);
      expect(find.text('Fire out'), findsNothing);
      expect(
        find.bySemanticsLabel('Progress: Declined, step 4 of 4'),
        findsOneWidget,
      );
    });
  });

  group('Is there a fire? (RES-08)', () {
    testWidgets('on the way, Arrived marks the unit on scene and remembers '
        'there is a fire', (tester) async {
      await pump(tester, brief);
      await tester.tap(find.text('I’M AT THE SCENE'));
      await settle(tester);
      expect(find.text('Is there a fire?'), findsOneWidget);
      expect(find.textContaining('NEAR F. VICTOR STREET · '), findsOneWidget);
      await tester.tap(find.text('ARRIVED — THERE IS A FIRE'));
      await settle(tester);
      expect(sent.map((r) => r.url.path), ['/incidents/a5/arrived']);
      expect(ArrivalAnswers.saidFire('a5'), isTrue);
      await done(tester);
    });

    testWidgets('on scene, said fire already: straight to what is burning', (
      tester,
    ) async {
      incident = area('arrived');
      ArrivalAnswers.thereIsAFire('a5');
      await pump(tester, brief);
      expect(find.text('Is there a fire?'), findsNothing);
      expect(find.text('What’s burning?'), findsWidgets);
      await done(tester);
    });

    testWidgets('on scene with nothing said, it asks first', (tester) async {
      incident = area('arrived');
      await pump(tester, brief);
      expect(find.text('Is there a fire?'), findsOneWidget);
      expect(find.textContaining('NEAR F. VICTOR STREET — ARRIVED'), findsOne);
      await done(tester);
    });

    testWidgets('a server before v1.12.56 keeps the old confirm', (
      tester,
    ) async {
      incident = area('en_route', declines: false);
      await pump(tester, brief);
      await tester.tap(find.text('I’M AT THE SCENE'));
      await settle(tester);
      expect(find.text('Is there a fire?'), findsNothing);
      expect(find.text('Mark arrived?'), findsOneWidget);
      await done(tester);
    });

    testWidgets('Declined opens the decline report; sent, the run is over', (
      tester,
    ) async {
      await pump(tester, brief);
      await tester.tap(find.text('I’M AT THE SCENE'));
      await settle(tester);
      await tester.tap(find.text('DECLINED — NO FIRE FOUND'));
      await settle(tester);
      expect(find.text('WHAT DID YOU FIND?'), findsOneWidget);
      await tester.tap(find.text('Other'));
      await tester.enterText(
        find.byType(TextField),
        'Steam from a dryer vent.',
      );
      await tester.tap(find.text('SEND DECLINE REPORT'));
      await settle(tester);
      await tester.tap(find.text('YES, CLOSE AS DECLINED'));
      await settle(tester);
      expect(find.text('CLOSED — NO FIRE FOUND'), findsOneWidget);
      await tester.tap(find.text('BACK TO DUTY'));
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(find.text('CLOSED — NO FIRE FOUND'), findsNothing);
      expect(sent.map((r) => r.url.path), ['/incidents/a5/decline']);
      await done(tester);
    });
  });

  group('the decline report (RES-15 to RES-17)', () {
    late bool? result;

    Widget opener(ApiClient client, {bool toQueue = false}) => Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () async {
              result = await openDeclineReport(
                context,
                area: AreaView(area('en_route')),
                api: client,
                street: 'F. Victor Street',
                place: 'F. Victor Street, Barangay 76',
                toQueue: toQueue,
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    setUp(() => result = null);

    testWidgets('says what is missing, beside it (RES-15v)', (tester) async {
      await pump(tester, opener);
      await tester.tap(find.text('open'));
      await settle(tester);
      expect(
        find.text('This closes the fire near F. Victor Street as no emergency'),
        findsOneWidget,
      );
      await tester.tap(find.text('SEND DECLINE REPORT'));
      await settle(tester);
      expect(find.text('Two things are missing'), findsOneWidget);
      expect(find.text('PICK ONE'), findsOneWidget);
      expect(
        find.text('Say what you found — a few words is enough.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Prank'));
      await tester.tap(find.text('SEND DECLINE REPORT'));
      await settle(tester);
      expect(find.text('One thing is missing'), findsOneWidget);
      expect(find.text('Say what you found, then send the report.'), findsOne);
      expect(sent, isEmpty);
      await done(tester);
    });

    testWidgets('Go back sends nothing; yes sends the category and what was '
        'found, then the receipt', (tester) async {
      await pump(tester, opener);
      await tester.tap(find.text('open'));
      await settle(tester);
      await tester.tap(find.text('Other'));
      await tester.enterText(
        find.byType(TextField),
        'Steam from a dryer vent.',
      );
      await tester.tap(find.text('SEND DECLINE REPORT'));
      await settle(tester);
      expect(
        find.text('Close Near F. Victor Street as declined?'),
        findsOneWidget,
      );
      await tester.tap(find.text('GO BACK'));
      await settle(tester);
      expect(sent, isEmpty);

      await tester.tap(find.text('SEND DECLINE REPORT'));
      await settle(tester);
      await tester.tap(find.text('YES, CLOSE AS DECLINED'));
      await settle(tester);
      final req = sent.single;
      expect(req.url.path, '/incidents/a5/decline');
      expect(req.headers['content-type'], startsWith('multipart/form-data'));
      expect(body(req), contains('name="category"\r\n\r\nother'));
      expect(
        body(req),
        contains('name="narrative"\r\n\r\nSteam from a dryer vent.'),
      );
      expect(body(req), isNot(contains('name="photo"')));

      expect(find.text('CLOSED — NO FIRE FOUND'), findsOneWidget);
      expect(find.text('Decline report saved'), findsOneWidget);
      expect(find.text('Steam from a dryer vent.'), findsOneWidget);
      expect(find.text('None added'), findsOneWidget);
      expect(find.text('No emergency found'), findsOneWidget);
      await tester.tap(find.text('BACK TO DUTY'));
      await settle(tester);
      expect(result, isTrue);
      await done(tester);
    });

    // Figma COO-21c: a Coordinator goes back to the Queue.
    testWidgets('a Coordinator\'s receipt leads to the Queue', (tester) async {
      await pump(tester, (client) => opener(client, toQueue: true));
      await tester.tap(find.text('open'));
      await settle(tester);
      await tester.tap(find.text('Prank'));
      await tester.enterText(find.byType(TextField), 'Nobody was here.');
      await tester.tap(find.text('SEND DECLINE REPORT'));
      await settle(tester);
      await tester.tap(find.text('YES, CLOSE AS DECLINED'));
      await settle(tester);
      expect(find.text('BACK TO DUTY'), findsNothing);
      await tester.tap(find.text('BACK TO QUEUE'));
      await settle(tester);
      expect(result, isTrue);
      await done(tester);
    });

    testWidgets('a refusal keeps the form and says why', (tester) async {
      declineAnswer = (_) => http.Response(
        jsonEncode({
          'detail': 'Another team said there is a fire.',
          'message': 'Another team said there is a fire.',
          'error_code': 'fire_confirmed',
        }),
        409,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
      await pump(tester, opener);
      await tester.tap(find.text('open'));
      await settle(tester);
      await tester.tap(find.text('Wrong address'));
      await tester.enterText(
        find.byType(TextField),
        'Nothing at this address.',
      );
      await tester.tap(find.text('SEND DECLINE REPORT'));
      await settle(tester);
      await tester.tap(find.text('YES, CLOSE AS DECLINED'));
      await settle(tester);
      expect(find.text('Another team said there is a fire.'), findsOneWidget);
      expect(find.text('WHAT DID YOU FIND?'), findsOneWidget);
      expect(find.text('CLOSED — NO FIRE FOUND'), findsNothing);
      await done(tester);
      expect(result, isNull);
    });
  });

  group('On-scene requests (RES-18)', () {
    /// On scene, and a fire team has said what is burning.
    Map<String, dynamic> burning() => {
      ...area('arrived'),
      'fire_type': 'structural',
      'fire_subtype': 'residential',
    };

    Future<void> reveal(WidgetTester tester, Finder finder) async {
      await tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await settle(tester);
    }

    Map<String, dynamic> sentBody() =>
        jsonDecode(body(sent.last)) as Map<String, dynamic>;

    testWidgets('the four asks replace the water, backup and alarm codes', (
      tester,
    ) async {
      incident = burning();
      await pump(tester, brief);
      expect(find.text('Unlocked · Structural — Residential'), findsOneWidget);
      for (final kind in ['water', 'equipment', 'backup', 'escalation']) {
        expect(find.byKey(ValueKey('field-action-$kind')), findsOneWidget);
      }
      expect(find.text('Request to your Admin'), findsOneWidget);
      expect(find.text('Ask BFP to raise it'), findsOneWidget);
      await reveal(tester, find.byKey(const ValueKey('used-a-hydrant')));
      await reveal(tester, find.text('Fire is out'));
      // The tiles ask for these now; the codes drawer still has them.
      expect(find.text('More water supply to this fire'), findsNothing);
      expect(find.text('Backup responders to this fire'), findsNothing);
      expect(find.text('Ask BFP to raise the alarm'), findsNothing);
      await done(tester);
    });

    testWidgets('Need water goes to the Admin, and the tile says it is sent', (
      tester,
    ) async {
      incident = burning();
      await pump(tester, brief);
      await tester.tap(find.byKey(const ValueKey('field-action-water')));
      await settle(tester);
      expect(find.text('Estimated amount'), findsOneWidget);
      expect(
        find.text('Goes to your Admin — Tanker 1 · incident attached'),
        findsOneWidget,
      );
      // Nothing typed: it says what is missing and sends nothing.
      await tester.tap(find.text('SEND REQUEST'));
      await settle(tester);
      expect(
        find.text('Enter an estimate, like 2,000 litres.'),
        findsOneWidget,
      );
      expect(sent, isEmpty);
      await tester.enterText(find.byType(TextField), '2,000 litres');
      await tester.tap(find.text('High'));
      await tester.tap(find.text('SEND REQUEST'));
      await settle(tester);
      expect(sent.last.url.path, '/incidents/a5/requests');
      expect(sentBody(), {
        'kind': 'water',
        'urgency': 'high',
        'amount': '2,000 litres',
      });
      expect(find.text('Estimated amount'), findsNothing);
      expect(find.text('Request sent to your Admin'), findsOneWidget);
      await settle(tester);
      expect(
        find.text('Sent ${clockText(now.toLocal())} · waiting on Admin'),
        findsOneWidget,
      );
      // The banner goes after a few seconds.
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
      expect(find.text('Request sent to your Admin'), findsNothing);
      await done(tester);
    });

    testWidgets('Need backup sends the agency picked', (tester) async {
      incident = burning();
      await pump(tester, brief);
      await tester.tap(find.byKey(const ValueKey('field-action-backup')));
      await settle(tester);
      await tester.tap(find.text('Medical'));
      await tester.tap(find.text('Medium'));
      await tester.tap(find.text('SEND REQUEST'));
      await settle(tester);
      expect(sentBody(), {
        'kind': 'backup',
        'urgency': 'medium',
        'backup_agency': 'medical',
      });
      await done(tester);
    });

    testWidgets('a refusal keeps the sheet and says why', (tester) async {
      incident = burning();
      requestAnswer = (_) => http.Response(
        jsonEncode({
          'detail': 'You just sent this request. Your Admin has it.',
          'message': 'You just sent this request. Your Admin has it.',
          'error_code': 'already_sent',
        }),
        409,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
      await pump(tester, brief);
      await tester.tap(find.byKey(const ValueKey('field-action-equipment')));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'Extension ladder, 10 m');
      await tester.tap(find.text('Low'));
      await tester.tap(find.text('SEND REQUEST'));
      await settle(tester);
      expect(
        find.text('You just sent this request. Your Admin has it.'),
        findsOneWidget,
      );
      expect(find.text('What do you need?'), findsOneWidget);
      expect(find.text('Request sent to your Admin'), findsNothing);
      await done(tester);
    });

    testWidgets('someone else on the team asked: the tile says who', (
      tester,
    ) async {
      incident = burning();
      requests = [
        {
          'id': 'q9',
          'area_id': 'a5',
          'kind': 'water',
          'amount': '1,000 litres',
          'urgency': 'medium',
          'status': 'acknowledged',
          'requested_by': 'other',
          'requested_by_name': 'R. Alonzo',
          'organization_id': 'o1',
          'answered_at': now.toIso8601String(),
          'created_at': ago(3),
        },
        {
          'id': 'q8',
          'area_id': 'a5',
          'kind': 'equipment',
          'equipment': 'Two SCBA sets',
          'urgency': 'high',
          'status': 'sent',
          'requested_by': 'other',
          'requested_by_name': 'R. Alonzo',
          'organization_id': 'o1',
          'created_at': now.toIso8601String(),
        },
      ];
      await pump(tester, brief);
      expect(
        find.text('Seen by your Admin ${clockText(now.toLocal())}'),
        findsOneWidget,
      );
      expect(
        find.text(
          'R. Alonzo asked ${clockText(now.toLocal())} · waiting on Admin',
        ),
        findsOneWidget,
      );
      await done(tester);
    });

    testWidgets('a medical unit: equipment and backup, locked until a fire '
        'team says what is burning', (tester) async {
      StaffAccount.current = {...me, 'agency_type': 'medical'};
      incident = area('arrived');
      await pump(
        tester,
        (client) => ResponderIncidentScreen(
          incidentId: 'a5',
          myId: 'me',
          agency: 'medical',
          orgId: 'o1',
          unit: 'Medic 2',
          api: client,
        ),
      );
      expect(
        find.byKey(const ValueKey('field-action-equipment')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('field-action-backup')), findsOneWidget);
      expect(find.byKey(const ValueKey('field-action-water')), findsNothing);
      expect(
        find.byKey(const ValueKey('field-action-escalation')),
        findsNothing,
      );
      expect(find.text('Locked'), findsOneWidget);
      expect(
        find.text('Requests unlock once a fire crew says what is burning.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('field-action-backup')));
      await settle(tester);
      expect(find.text('Which agency?'), findsNothing);
      expect(find.byKey(const ValueKey('used-a-hydrant')), findsNothing);
      expect(find.text('CALL FOR HELP'), findsNothing);
      await done(tester);
    });

    testWidgets('Used a hydrant: nearest first, then "Did it work?"', (
      tester,
    ) async {
      incident = burning();
      hydrants = [
        {
          'id': 'h2',
          'code': 'H-075',
          'name': 'Libertad hydrant',
          'latitude': 14.5420,
          'longitude': 121.0050,
        },
        {
          'id': 'h1',
          'code': 'H-074',
          'name': 'Taft Avenue hydrant',
          'latitude': 14.5384,
          'longitude': 121.0016,
        },
        // About 1.3 km away: not offered.
        {
          'id': 'h3',
          'code': 'H-090',
          'name': 'Far hydrant',
          'latitude': 14.5500,
          'longitude': 121.0014,
        },
      ];
      await pump(tester, brief);
      await reveal(tester, find.byKey(const ValueKey('used-a-hydrant')));
      await tester.tap(find.byKey(const ValueKey('used-a-hydrant')));
      await settle(tester);
      final near = tester
          .getTopLeft(find.text('H-074 · Taft Avenue hydrant'))
          .dy;
      final next = tester.getTopLeft(find.text('H-075 · Libertad hydrant')).dy;
      expect(near, lessThan(next));
      expect(find.textContaining('Far hydrant'), findsNothing);
      await tester.tap(find.text('H-074 · Taft Avenue hydrant'));
      await settle(tester);
      expect(find.text('Did it work?'), findsOneWidget);
      expect(find.text('H-074 · TAFT AVENUE HYDRANT'), findsOneWidget);
      // The wrong one: back to the list.
      await tester.tap(find.text('BACK'));
      await settle(tester);
      expect(find.text('Used a hydrant?'), findsWidgets);
      await tester.tap(find.text('H-074 · Taft Avenue hydrant'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('water-did-not-work')));
      await settle(tester);
      expect(sent.last.url.path, '/incidents/a5/water-readings');
      expect(sentBody(), {
        'source_type': 'hydrant',
        'source_id': 'h1',
        'worked': false,
      });
      expect(find.text('Did it work?'), findsNothing);
      expect(find.text('Saved for the CIAR'), findsOneWidget);
      await done(tester);
    });

    testWidgets('three asks: the last tile sits on its own', (tester) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      FieldRequestType? asked;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(24),
              child: FieldActions(
                fireType: FireClassification(FireType.fromWire('grass')!),
                types: const [
                  FieldRequestType.water,
                  FieldRequestType.equipment,
                  FieldRequestType.backup,
                ],
                onRequest: (type) => asked = type,
              ),
            ),
          ),
        ),
      );
      final water = tester.getSize(
        find.byKey(const ValueKey('field-action-water')),
      );
      final backup = tester.getSize(
        find.byKey(const ValueKey('field-action-backup')),
      );
      expect(backup.width, water.width);
      await tester.tap(find.byKey(const ValueKey('field-action-backup')));
      expect(asked, FieldRequestType.backup);
    });
  });
  // Figma COO-11c, COO-20, COO-20e: a coordinator on scene asks from Live,
  // as a responder does from the brief.
  group('On-scene requests on Live (COO-11c)', () {
    const fv = {
      'id': 'fv1',
      'role': 'sub_admin',
      'agency_type': 'fire_volunteer',
      'organization_name': 'Pasay Fire Volunteers',
      'primary_org_id': 'o-fv',
      'full_name': 'R. Alonzo',
    };
    const bfp = {
      'id': 'bfp1',
      'role': 'sub_admin',
      'agency_type': 'bfp',
      'organization_name': 'BFP Pasay',
      'primary_org_id': 'o-bfp',
      'full_name': 'C. Reyes',
    };
    const medical = {
      'id': 'md1',
      'role': 'sub_admin',
      'agency_type': 'medical',
      'organization_name': 'Pasay Rescue',
      'primary_org_id': 'o-md',
      'full_name': 'L. Cruz',
    };
    late Map<String, dynamic> live;
    late List<Map<String, dynamic>> asked;
    late List<http.Request> posts;
    // The coordinator's own run (it shares their location while going).
    var ownRun = false;

    setUp(() {
      final at = DateTime.now().toUtc();
      String ago(int minutes) =>
          at.subtract(Duration(minutes: minutes)).toIso8601String();
      live = {
        'id': 'c1',
        'designation': 'Near F. Victor Street',
        'status': 'arrived',
        'alarm_level': 'first_alarm',
        'centroid_lat': 14.5378,
        'centroid_lng': 121.0014,
        'report_count': 3,
        'reported_at': ago(20),
        'verified_at': ago(18),
        'arrived_at': ago(5),
        'requested_agencies': ['fire_volunteer', 'medical'],
        'accepted_agencies': ['fire_volunteer', 'medical'],
        'fire_type': 'structural',
        'fire_subtype': 'residential',
        'updated_at': ago(1),
      };
      asked = [];
      posts = [];
      ownRun = false;
      GeolocatorPlatform.instance = _NoLocation();
    });
    tearDown(() => GeolocatorPlatform.instance = _QuietGeo());

    ApiClient serverFor(Map<String, dynamic> me) => ApiClient(
      client: MockClient((req) async {
        final path = req.url.path;
        http.Response json(Object body, [int code = 200]) => http.Response(
          jsonEncode(body),
          code,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
        if (path == '/incidents') {
          return json(live['declined_at'] == null ? [live] : []);
        }
        if (req.method == 'POST') {
          posts.add(req);
          if (path == '/incidents/c1/decline') {
            final at = DateTime.now().toUtc().toIso8601String();
            live = {...live, 'status': 'rejected', 'declined_at': at};
            return json({
              ...live,
              'decline': {
                'id': 'x1',
                'category': 'prank',
                'narrative': 'Nobody was here.',
                'declined_at': at,
                'declined_by_name': 'R. Alonzo',
                'declined_by_org': 'Pasay Fire Volunteers',
              },
            });
          }
          if (path == '/incidents/c1/requests') {
            final b = jsonDecode(req.body) as Map<String, dynamic>;
            final item = {
              'id': 'r${asked.length + 1}',
              'kind': b['kind'],
              'status': 'sent',
              'urgency': b['urgency'],
              'requested_by': me['id'],
              'requested_by_name': me['full_name'],
              'created_at': DateTime.now().toUtc().toIso8601String(),
            };
            asked.insert(0, item);
            return json(item, 201);
          }
          return json({'message': 'ok'});
        }
        if (path == '/incidents/c1') return json(live);
        if (path == '/incidents/c1/dispatches' && ownRun) {
          return json([
            {
              'id': 'd-${me['id']}',
              'responder_id': me['id'],
              'organization_id': me['primary_org_id'],
              'status': 'active',
            },
          ]);
        }
        if (path == '/incidents/c1/dispatches') {
          // A unit of theirs is on scene; the coordinator follows from
          // Live (their own run would share their location).
          return json([
            {
              'id': 'd-unit',
              'responder_id': 'unit-7',
              'organization_id': me['primary_org_id'],
              'status': 'active',
            },
          ]);
        }
        if (path == '/incidents/c1/requests') return json(asked);
        return json([]);
      }),
    );

    Future<void> openLive(WidgetTester tester, Map<String, dynamic> me) async {
      StaffAccount.current = Map<String, dynamic>.of(me);
      await pump(
        tester,
        (_) => Scaffold(
          body: LiveIncidentView(areaId: 'c1', me: me, api: serverFor(me)),
        ),
      );
    }

    /// The coordinator going shares their location: stop it once Live is
    /// gone, as a poll may start it again while the tree comes down.
    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await ResponderTracker.instance.stop();
      // A start already under way finishes, then stops too.
      await tester.pump(const Duration(seconds: 1));
      await ResponderTracker.instance.stop();
      await tester.pump(const Duration(seconds: 5));
    }

    Future<void> toGrid(WidgetTester tester) async {
      await tester.dragUntilVisible(
        find.byKey(const ValueKey('field-action-backup')),
        find.byType(ListView).last,
        const Offset(0, -150),
      );
      await settle(tester);
    }

    testWidgets('a Fire Volunteer coordinator asks for water from Live', (
      tester,
    ) async {
      await openLive(tester, fv);
      await toGrid(tester);
      expect(find.text('Unlocked · Structural — Residential'), findsOneWidget);
      for (final kind in ['water', 'equipment', 'backup', 'escalation']) {
        expect(find.byKey(ValueKey('field-action-$kind')), findsOneWidget);
      }
      await tester.ensureVisible(
        find.byKey(const ValueKey('field-action-water')),
      );
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('field-action-water')));
      await settle(tester);
      expect(find.text('Estimated amount'), findsOneWidget);
      expect(
        find.text(
          'Goes to your Admin — Pasay Fire Volunteers · incident attached',
        ),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField).last, '2,000 litres');
      await tester.tap(find.text('High'));
      final sending = DateTime.now();
      await tester.tap(find.text('SEND REQUEST'));
      await settle(tester);
      expect(posts.last.url.path, '/incidents/c1/requests');
      expect(jsonDecode(posts.last.body), {
        'kind': 'water',
        'urgency': 'high',
        'amount': '2,000 litres',
      });
      expect(find.text('Request sent to your Admin'), findsOneWidget);
      await settle(tester);
      // The minute may have changed on the way here.
      expect(
        find.textContaining(
          RegExp(
            'Sent (${clockText(sending)}|${clockText(DateTime.now())}) · '
            'waiting on Admin',
          ),
        ),
        findsOneWidget,
      );
      await close(tester);
    });

    testWidgets('the escalation tile asks BFP, as Alarm level does', (
      tester,
    ) async {
      await openLive(tester, fv);
      await toGrid(tester);
      await tester.tap(find.byKey(const ValueKey('field-action-escalation')));
      await settle(tester);
      expect(find.text('Request alarm escalation'), findsOneWidget);
      expect(find.text('Goes to BFP · incident attached'), findsOneWidget);
      expect(posts, isEmpty);
      await close(tester);
    });

    testWidgets('BFP sets the alarm itself: no escalation tile', (
      tester,
    ) async {
      await openLive(tester, bfp);
      await toGrid(tester);
      expect(find.byKey(const ValueKey('field-action-water')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('field-action-escalation')),
        findsNothing,
      );
      await close(tester);
    });

    testWidgets('a medical coordinator waits for a fire crew to say what '
        'is burning, and never asks for water', (tester) async {
      live = {...live, 'fire_type': null, 'fire_subtype': null};
      await openLive(tester, medical);
      await toGrid(tester);
      expect(find.text('Locked'), findsOneWidget);
      expect(
        find.text('Requests unlock once a fire crew says what is burning.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('field-action-water')), findsNothing);
      expect(
        find.byKey(const ValueKey('field-action-escalation')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('field-action-backup')));
      await settle(tester);
      expect(find.text('SEND REQUEST'), findsNothing, reason: 'locked');
      await close(tester);
    });

    testWidgets('on the way, nothing to ask yet', (tester) async {
      live = {...live, 'status': 'en_route', 'arrived_at': null};
      await openLive(tester, fv);
      expect(find.text('On-scene requests'), findsNothing);
      expect(find.byKey(const ValueKey('field-action-water')), findsNothing);
      await close(tester);
    });
    // Figma COO-17: a coordinator going says first whether there is a fire.
    group('at the scene', () {
      setUp(() {
        ownRun = true;
        live = {
          ...live,
          'status': 'en_route',
          'arrived_at': null,
          'fire_type': null,
          'fire_subtype': null,
          'declined_at': null,
        };
      });

      Future<void> markArrived(WidgetTester tester) async {
        await tester.dragUntilVisible(
          find.text('MARK ARRIVED'),
          find.byType(ListView).last,
          const Offset(0, -150),
        );
        await settle(tester);
        await tester.tap(find.text('MARK ARRIVED'));
        await settle(tester);
      }

      testWidgets('no fire opens the decline report and marks nothing', (
        tester,
      ) async {
        await openLive(tester, fv);
        await markArrived(tester);
        expect(find.text('Is there a fire?'), findsOneWidget);
        await tester.tap(find.text('DECLINED — NO FIRE FOUND'));
        await settle(tester);
        expect(find.byType(DeclineReportScreen), findsOneWidget);
        expect(posts, isEmpty);
        await close(tester);
      });

      testWidgets('its receipt leads to the Queue, though LIVE has dropped '
          'the fire by then', (tester) async {
        StaffAccount.current = Map<String, dynamic>.of(fv);
        await pump(
          tester,
          (_) => CoordinatorShell(
            me: fv,
            api: serverFor(fv),
            startOn: CoordinatorTab.live,
          ),
        );
        await settle(tester);
        await markArrived(tester);
        await tester.tap(find.text('DECLINED — NO FIRE FOUND'));
        await settle(tester);
        await tester.tap(find.text('Prank'));
        await tester.enterText(find.byType(TextField), 'Nobody was here.');
        await tester.tap(find.text('SEND DECLINE REPORT'));
        await settle(tester);
        await tester.tap(find.text('YES, CLOSE AS DECLINED'));
        await settle(tester);
        await tester.pump(const Duration(seconds: 11));
        await settle(tester);
        expect(
          find.byType(LiveIncidentView, skipOffstage: false),
          findsNothing,
        );
        await tester.tap(find.text('BACK TO QUEUE'));
        await settle(tester);
        await settle(tester);
        expect(find.byType(DeclineReportScreen), findsNothing);
        expect(find.text('No incident is live'), findsNothing);
        expect(
          tester
              .state<CoordinatorShellState>(find.byType(CoordinatorShell))
              .tab,
          CoordinatorTab.queue,
        );
        await close(tester);
      });

      testWidgets('a fire marks them on scene', (tester) async {
        await openLive(tester, fv);
        await markArrived(tester);
        await tester.tap(find.text('ARRIVED — THERE IS A FIRE'));
        await settle(tester);
        expect(posts.single.url.path, '/incidents/c1/arrived');
        expect(ArrivalAnswers.saidFire('c1'), isTrue);
        await close(tester);
      });

      testWidgets('a medical coordinator is simply marked on scene', (
        tester,
      ) async {
        await openLive(tester, medical);
        // Medical follows: no run of its own to mark, nothing to decline.
        expect(find.text('Is there a fire?'), findsNothing);
        expect(find.text('MARK ARRIVED'), findsNothing);
        await close(tester);
      });
    });
  });
}
