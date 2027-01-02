import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:replit/api/api_client.dart';
import 'package:replit/api/live_hub.dart';
import 'package:replit/api/live_refresh.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/location/responder_tracker.dart';
import 'package:replit/models/post_incident_report.dart';
import 'package:replit/screens/coordinator/area_decision_screen.dart';
import 'package:replit/screens/coordinator/coordinator_feed.dart';
import 'package:replit/screens/coordinator/live_incident.dart';
import 'package:replit/screens/responder/responder_incident_screen.dart';
import 'package:replit/screens/responder/responder_shell.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/design.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'hold.dart';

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

/// v2.0.17, with a server that keeps backend v1.12.74's rules: nobody goes to
/// two fires, whoever can't go says so until their own arrival, and nobody
/// rejects a report they have not seen.
/// The live line to one fire, up or down.
class _Feed implements LiveFeed {
  _Feed({required bool live}) : live = ValueNotifier(live);

  @override
  final ValueNotifier<bool> live;
  @override
  final ValueNotifier<bool> denied = ValueNotifier(false);
  @override
  Stream<Map<String, dynamic>> get messages => const Stream.empty();
  @override
  void start() {}
  @override
  void pause() {}
  @override
  void resume() {}
  @override
  Future<void> dispose() async {}
}

void main() {
  const crew = {
    'id': 'me',
    'role': 'response_team',
    'agency_type': 'fire_volunteer',
    'organization_name': 'Hercules',
    'primary_org_id': 'ours',
    'full_name': 'J. Pineda',
  };
  final captain = {...crew, 'role': 'sub_admin', 'full_name': 'R. Alonzo'};

  final now = DateTime.now().toUtc();
  String ago(int minutes) =>
      now.subtract(Duration(minutes: minutes)).toIso8601String();

  Map<String, dynamic> fire(String id, String name, String status) => {
    'id': id,
    'designation': name,
    'status': status,
    'centroid_lat': 14.5378,
    'centroid_lng': 121.0014,
    'report_count': 1,
    'confidence_score': 0.46,
    'confidence_band': 'medium',
    'reported_at': ago(5),
    'verified_at': status == 'reported' ? null : ago(4),
    'arrived_at': status == 'arrived' ? ago(1) : null,
    'requested_agencies': ['fire_volunteer'],
    'accepted_agencies': status == 'reported' ? [] : ['fire_volunteer'],
    'accepted_organization_ids': status == 'reported' ? [] : ['ours'],
    'updated_at': ago(1),
  };

  Map<String, dynamic> going(
    String who, {
    String org = 'ours',
    String? vehicle,
    String? arrivedAt,
  }) => {
    'id': 'd-$who',
    'responder_id': who,
    'responder_name': who,
    'organization_id': org,
    'organization_name': org == 'ours' ? 'Hercules' : 'BFP Pasay',
    'status': 'active',
    'vehicle_name': ?vehicle,
    'arrived_at': ?arrivedAt,
  };

  late Map<String, Map<String, dynamic>> fires;

  /// Who is going to each fire.
  late Map<String, List<Map<String, dynamic>>> crews;
  late List<(String, Map<String, dynamic>)> posted;

  /// Whose crews the app asked for.
  late List<String> asked;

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
    fires = {'f1': fire('f1', 'Area 1', 'en_route')};
    crews = {};
    posted = [];
    asked = [];
  });

  tearDown(() => ResponderTracker.instance.stop());

  List<Map<String, dynamic>> active(String id) => [
    for (final d in crews[id] ?? const <Map<String, dynamic>>[])
      if (d['status'] == 'active') d,
  ];

  Map<String, dynamic> row(String id) => {
    ...fires[id]!,
    'active_dispatch_count': active(id).length,
    'going_organization_ids': {
      for (final d in active(id)) d['organization_id'],
    }.toList(),
  };

  http.Response json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status);

  http.Response act(String id, String what, Map<String, dynamic> body) {
    final mine = active(id).where((d) => d['responder_id'] == 'me').firstOrNull;
    switch (what) {
      case 'self-dispatch':
        for (final MapEntry(key: other, value: all) in crews.entries) {
          for (final d in all) {
            if (other != id && d['responder_id'] == 'me') {
              d['status'] = 'withdrawn';
            }
          }
        }
        crews.putIfAbsent(id, () => []).add(going('me'));
        fires[id]!['status'] = 'en_route';
      case 'withdraw':
        if (mine == null) {
          return json({'error': 'not_going', 'message': 'In English'}, 409);
        }
        if (mine['arrived_at'] != null) {
          return json({'error': 'already_there', 'message': 'English'}, 409);
        }
        mine['status'] = 'withdrawn';
        if (active(id).isEmpty) fires[id]!['status'] = 'verified';
      case 'arrived':
        mine!['arrived_at'] = ago(0);
        fires[id]!['status'] = 'arrived';
      case 'reject':
        if ((body['reports_seen'] as int? ?? 99) <
            (fires[id]!['report_count'] as int)) {
          return json({'error': 'new_report', 'message': 'In English'}, 409);
        }
        const steps = ['reported', 'verified', 'en_route'];
        if (steps.indexOf('${fires[id]!['status']}') >
            steps.indexOf('${body['status_seen']}')) {
          return json({'error': 'moved_on', 'message': 'In English'}, 409);
        }
        fires[id]!['status'] = 'rejected';
    }
    return json(row(id));
  }

  ApiClient api() => ApiClient(
    client: MockClient((req) async {
      final parts = req.url.pathSegments;
      if (req.method == 'POST') {
        final body = req.body.isEmpty
            ? <String, dynamic>{}
            : jsonDecode(req.body) as Map<String, dynamic>;
        posted.add((req.url.path, body));
        return parts.first == 'incidents' && fires.containsKey(parts[1])
            ? act(parts[1], parts.last, body)
            : json({'message': 'ok'});
      }
      if (req.url.path == '/incidents') {
        return json([
          for (final id in fires.keys)
            if (fires[id]!['status'] != 'rejected') row(id),
        ]);
      }
      if (parts.last == 'dispatches') {
        asked.add(parts[1]);
        return json(crews[parts[1]] ?? []);
      }
      if (parts.last == 'reports') {
        return json([
          for (var i = 0; i < (fires[parts[1]]!['report_count'] as int); i++)
            {
              'id': 'r$i',
              'photo_url': null,
              'device_lat': 14.5378,
              'device_lng': 121.0014,
              'selected_agencies': ['fire_volunteer'],
              'created_at': ago(3),
            },
        ]);
      }
      if (parts.last == 'roll-call') return json({}, 404);
      if (parts.first == 'incidents' && parts.length == 2) {
        final it = fires[parts[1]];
        return it == null ? json({}) : json(row(parts[1]));
      }
      return json([]);
    }),
  );

  List<String> sent() => [for (final (path, _) in posted) path];

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> show(
    WidgetTester tester,
    Widget Function(ApiClient api) home,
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
  }

  Widget runPage(ApiClient api, {String id = 'f1', VoidCallback? back}) =>
      ResponderIncidentScreen(
        incidentId: id,
        myId: 'me',
        agency: 'fire_volunteer',
        unit: 'Hercules',
        api: api,
        onBackToDuty: back,
      );

  Widget live(ApiClient api, {String id = 'f1'}) => Scaffold(
    body: LiveIncidentView(areaId: id, me: captain, api: api),
  );

  Future<void> bring(WidgetTester tester, Finder what) async {
    if (what.evaluate().isEmpty) {
      await tester.dragUntilVisible(
        what,
        find.byType(ListView).last,
        const Offset(0, -150),
      );
    }
    await tester.ensureVisible(what);
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await bring(tester, what);
    await tester.tap(what);
    await settle(tester);
  }

  Future<void> done(WidgetTester tester) async {
    await ResponderTracker.instance.stop();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  final cannotGo = find.text("I can't go");
  final onAnother = find.text('You are on another fire now');

  group('"I can\'t go"', () {
    testWidgets('a responder: asked first, then off the run and on Duty '
        'again', (tester) async {
      crews['f1'] = [going('me', vehicle: 'Tanker 1')];
      await show(tester, (api) => ResponderShell(me: crew, api: api));
      // Sharing picked the run up by itself: the disc leads to it.
      expect(ResponderTracker.instance.sharingFor.value, 'f1');
      await tap(
        tester,
        find.bySemanticsLabel('Run — the fire you are going to'),
      );
      await tap(tester, cannotGo);
      expect(find.text("Can't go to Area 1?"), findsOneWidget);
      expect(
        find.textContaining('its stations are alerted again'),
        findsOneWidget,
      );
      await tap(tester, find.text('CANCEL, GO BACK'));
      expect(posted, isEmpty);

      await tap(tester, cannotGo);
      await tap(tester, find.text("I CAN'T GO"));
      expect(sent(), ['/incidents/f1/withdraw']);
      expect(find.text('You are no longer going.'), findsOneWidget);
      expect(ResponderTracker.instance.isSharing, isFalse);
      // Duty offers it to them again, as to everyone else.
      expect(find.text('NEEDS A UNIT'), findsOneWidget);
      expect(find.text('REVIEW'), findsOneWidget);
      await done(tester);
    });

    testWidgets('a run withdrawn elsewhere is no run any more', (tester) async {
      crews['f1'] = [going('me')];
      await show(tester, (api) => ResponderShell(me: crew, api: api));
      expect(ResponderTracker.instance.sharingFor.value, 'f1');
      // Their Coordinator turned the account's run off; the server refuses
      // the next position, and sharing stops.
      crews['f1']!.single['status'] = 'withdrawn';
      await ResponderTracker.instance.stop();
      await tester.pump(const Duration(seconds: 11));
      await settle(tester);
      expect(find.text('REVIEW'), findsOneWidget);
      await done(tester);
    });

    testWidgets('a coordinator: LIVE stays, and offers going again', (
      tester,
    ) async {
      crews['f1'] = [going('me'), going('other', org: 'theirs')];
      await show(tester, live);
      await tap(tester, cannotGo);
      await tap(tester, find.text("I CAN'T GO"));
      expect(sent(), ['/incidents/f1/withdraw']);
      expect(find.text('You are no longer going.'), findsOneWidget);
      await bring(tester, find.text('I AM GOING'));
      expect(cannotGo, findsNothing);
      await done(tester);
    });

    testWidgets('refused once there: said in words', (tester) async {
      crews['f1'] = [going('me')];
      await show(tester, live);
      // The GPS marked them as arrived while the sheet was open.
      await tap(tester, cannotGo);
      crews['f1']!.single['arrived_at'] = ago(0);
      fires['f1']!['status'] = 'arrived';
      await tap(tester, find.text("I CAN'T GO"));
      expect(
        find.text(
          'You are at the fire already. Its Coordinator marks it fire out.',
        ),
        findsOneWidget,
      );
      expect(cannotGo, findsNothing);
      await done(tester);
    });
  });

  group('the own arrival, not the first crew\'s', () {
    testWidgets('a responder finds the way though others are there', (
      tester,
    ) async {
      fires['f1'] = fire('f1', 'Area 1', 'arrived');
      crews['f1'] = [
        going('other', org: 'theirs', arrivedAt: ago(1)),
        going('me', vehicle: 'Tanker 1'),
      ];
      await show(tester, runPage);
      // Above what is asked on scene, and nobody asks a driver what burns.
      expect(find.text('ON THE WAY'), findsOneWidget);
      expect(find.text('NAVIGATE'), findsOneWidget);
      expect(find.text('Is there a fire?'), findsNothing);
      await bring(tester, find.text('I’M AT THE SCENE'));
      expect(cannotGo, findsOneWidget);
      await tap(tester, find.text('I’M AT THE SCENE'));
      await tap(tester, find.text('MARK ARRIVED').last);
      expect(sent(), ['/incidents/f1/arrived']);
      expect(find.text('ON SCENE'), findsOneWidget);
      expect(find.text('NAVIGATE'), findsNothing);
      expect(find.text('I’M AT THE SCENE'), findsNothing);
      expect(cannotGo, findsNothing);
      await done(tester);
    });

    testWidgets('a coordinator marks their own', (tester) async {
      fires['f1'] = fire('f1', 'Area 1', 'arrived');
      crews['f1'] = [
        going('other', org: 'theirs', arrivedAt: ago(1)),
        going('me'),
      ];
      await show(tester, live);
      await bring(tester, find.text('MARK ARRIVED'));
      crews['f1']!.last['arrived_at'] = ago(0);
      await tester.pump(const Duration(seconds: 7));
      await settle(tester);
      await bring(tester, find.text('ROUTE TO THE FIRE'));
      expect(find.text('MARK ARRIVED'), findsNothing);
      await done(tester);
    });
  });

  group('one fire at a time', () {
    testWidgets('a responder is told that they leave the other', (
      tester,
    ) async {
      fires['f2'] = fire('f2', 'Area 2', 'verified');
      crews['f1'] = [going('me')];
      await show(tester, (api) => runPage(api, id: 'f2'));
      await ResponderTracker.instance.start(
        incidentId: 'f1',
        dispatchId: 'd-me',
      );
      await tap(tester, find.text('I AM GOING'));
      expect(onAnother, findsOneWidget);
      expect(find.text('Going to this one takes you off it.'), findsOneWidget);
      await done(tester);
    });

    testWidgets('a coordinator too, while going is picked', (tester) async {
      fires['f2'] = fire('f2', 'Area 2', 'reported');
      crews['f1'] = [going('me')];
      await show(
        tester,
        (api) => AreaDecisionScreen(areaId: 'f2', me: captain, api: api),
      );
      await ResponderTracker.instance.start(
        incidentId: 'f1',
        dispatchId: 'd-me',
      );
      await tap(tester, find.text('ACCEPT'));
      expect(onAnother, findsNothing);
      await tap(tester, find.text('I am going too'));
      expect(onAnother, findsOneWidget);
      await done(tester);
    });

    testWidgets('nobody on a fire is told so', (tester) async {
      fires['f1'] = fire('f1', 'Area 1', 'verified');
      await show(tester, runPage);
      await tap(tester, find.text('I AM GOING'));
      expect(find.text('Go to Area 1?'), findsOneWidget);
      expect(onAnother, findsNothing);
      await done(tester);
    });
  });

  group('rejecting', () {
    testWidgets('says how many reports it was decided on; a new one stops it', (
      tester,
    ) async {
      fires['f1'] = fire('f1', 'Area 1', 'reported');
      await show(
        tester,
        (api) => AreaDecisionScreen(areaId: 'f1', me: captain, api: api),
      );
      await tap(tester, find.text('REJECT THIS INCIDENT'));
      // The neighbour who proves it, while the sheet is open.
      fires['f1']!['report_count'] = 2;
      await tap(tester, find.text('False alarm — no fire found'));
      await tester.ensureVisible(find.text('HOLD TO REJECT'));
      await settle(tester);
      await holdOn(tester, find.text('HOLD TO REJECT'));
      await settle(tester);
      expect(posted.last.$1, '/incidents/f1/reject');
      expect(posted.last.$2['reports_seen'], 1);
      expect(fires['f1']!['status'], 'reported');
      expect(
        find.text('A new report came in. Look at it before you reject.'),
        findsOneWidget,
      );
      expect(find.textContaining('2 reports'), findsWidgets);
      await done(tester);
    });

    testWidgets('a crew that left meanwhile is not called off', (tester) async {
      fires['f1'] = fire('f1', 'Area 1', 'reported');
      await show(
        tester,
        (api) => AreaDecisionScreen(areaId: 'f1', me: captain, api: api),
      );
      await tap(tester, find.text('REJECT THIS INCIDENT'));
      fires['f1'] = fire('f1', 'Area 1', 'en_route');
      crews['f1'] = [going('mate')];
      await tap(tester, find.text('False alarm — no fire found'));
      await tester.ensureVisible(find.text('HOLD TO REJECT'));
      await settle(tester);
      await holdOn(tester, find.text('HOLD TO REJECT'));
      await settle(tester);
      expect(posted.last.$2['status_seen'], 'reported');
      expect(fires['f1']!['status'], 'en_route');
      expect(
        find.text(
          "The incident's status changed. Look at it before you reject.",
        ),
        findsOneWidget,
      );
      // And it is there to look at.
      expect(find.widgetWithText(LifecycleChip, 'On route'), findsOneWidget);
      expect(find.text('OPEN LIVE'), findsOneWidget);
      expect(find.text('REJECT THIS INCIDENT'), findsNothing);
      await done(tester);
    });

    for (final live in [false, true]) {
      testWidgets('the page is seconds behind at most, live line: $live', (
        tester,
      ) async {
        final feedFor = LiveRefresh.feedFor;
        LiveRefresh.feedFor = (_) => _Feed(live: live);
        addTearDown(() => LiveRefresh.feedFor = feedFor);
        fires['f1'] = fire('f1', 'Area 1', 'reported');
        await show(
          tester,
          (api) => AreaDecisionScreen(areaId: 'f1', me: captain, api: api),
        );
        asked.clear();
        await tester.pump(const Duration(seconds: 6));
        await settle(tester);
        // The server says by itself what changes: asked only now and then.
        expect(asked, live ? isEmpty : ['f1']);
        await tester.pump(const Duration(seconds: 12));
        await settle(tester);
        expect(asked, live ? ['f1'] : hasLength(greaterThan(1)));
        await done(tester);
      });
    }
  });

  group('a run after the app was closed', () {
    test(
      'a coordinator shares again, and only their fires are asked',
      () async {
        fires = {
          'f1': fire('f1', 'Area 1', 'en_route'),
          'f2': fire('f2', 'Area 2', 'en_route'),
          'f3': fire('f3', 'Area 3', 'verified'),
        };
        crews = {
          'f1': [going('other', org: 'theirs')],
          'f2': [going('mate'), going('me')],
        };
        final client = api();
        ResponderTracker.instance.api = client;
        final feed = CoordinatorFeed(me: captain, api: client);
        addTearDown(feed.dispose);
        await feed.load();
        await pumpEventQueue();
        expect(ResponderTracker.instance.sharingFor.value, 'f2');
        // f1 is another organization's, and nobody is going to f3.
        expect(asked, ['f2']);
        await feed.load();
        await pumpEventQueue();
        expect(asked, ['f2'], reason: 'it is known while they share');
      },
    );
  });

  group('two organizations with a truck of the same name', () {
    testWidgets('are two units', (tester) async {
      crews['f1'] = [
        going('ben', vehicle: 'Tanker 1'),
        going('cy', vehicle: 'Tanker 1'),
        going('dee', vehicle: 'Tanker 1', org: 'theirs'),
      ];
      await show(tester, live);
      expect(find.text('2 UNITS RESPONDING'), findsOneWidget);
      await done(tester);
    });

    test('and a report begins with its own people only', () {
      final ours = PostIncidentPrefill.fromDispatches([
        going('ben', vehicle: 'Tanker 1'),
        {...going('dee', vehicle: 'Engine 9', org: 'theirs')},
        {...going('eve', vehicle: 'Engine 9', org: 'theirs')},
      ], team: 'ours');
      expect(ours.truckLabel, 'Tanker 1');
      expect(ours.roster, hasLength(1));
    });
  });
}
