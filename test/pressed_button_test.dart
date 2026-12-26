// The circle turns on the button that was pressed; the others only wait
// (v2.0.11). Until then "Reject this incident" turned it on ACCEPT, "Keep them
// separate" on MERGE, and whatever was pressed on LIVE turned it on "Hold for
// fire out" as well.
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
import 'package:replit/screens/bfp/bfp_alarm_requests_screen.dart';
import 'package:replit/screens/coordinator/area_decision_screen.dart';
import 'package:replit/screens/coordinator/coordinator_feed.dart';
import 'package:replit/screens/coordinator/live_incident.dart';
import 'package:replit/screens/coordinator/overlap_screen.dart';
import 'package:replit/screens/phone_verify_screen.dart';
import 'package:replit/screens/responder/responder_incident_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/design.dart';
import 'package:replit/widgets/hold_button.dart';

import 'hold.dart';

/// A phone that never says where it is.
class _QuietGeo extends GeolocatorPlatform {
  @override
  Future<bool> isLocationServiceEnabled() async => false;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.denied;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      StreamController<Position>().stream;
}

void main() {
  const coordinator = {
    'id': 'me',
    'role': 'sub_admin',
    'agency_type': 'fire_volunteer',
    'organization_name': 'Hercules Fire & Rescue',
    'full_name': 'R. Alonzo',
  };

  final now = DateTime.now().toUtc();
  String ago(int minutes) =>
      now.subtract(Duration(minutes: minutes)).toIso8601String();

  Map<String, dynamic> fire(String id, String name, String status) => {
    'id': id,
    'designation': name,
    'status': status,
    'alarm_level': 'first_alarm',
    'centroid_lat': 14.5378,
    'centroid_lng': 121.0014,
    'report_count': 3,
    'confidence_score': 0.46,
    'confidence_band': 'medium',
    'reported_at': ago(5),
    'verified_at': status == 'reported' ? null : ago(4),
    'requested_agencies': ['fire_volunteer'],
    'accepted_agencies': status == 'reported' ? [] : ['fire_volunteer'],
    'updated_at': ago(1),
  };

  late Map<String, Map<String, dynamic>> incidents;
  late List<Map<String, dynamic>> dispatches;
  late List<Map<String, dynamic>> requests;
  late List<String> posted;

  /// What was sent waits for this: the server's status, and its words.
  late Completer<(int, Map<String, dynamic>)> answer;

  setUpAll(() {
    // The maps' tile cache asks for a cache folder; tests have no plugin.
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
    incidents = {};
    dispatches = [];
    requests = [];
    posted = [];
  });

  ApiClient api() => ApiClient(
    client: MockClient((req) async {
      final path = req.url.path;
      http.Response json(Object body, [int code = 200]) =>
          http.Response(jsonEncode(body), code);
      if (req.method == 'POST') {
        // Opening an incident is seeing it: nobody pressed that.
        if (path.endsWith('/seen')) return json({'message': 'ok'});
        posted.add(path);
        final (code, body) = await answer.future;
        return json(body, code);
      }
      if (path == '/alarm-requests') return json(requests);
      if (path == '/incidents') return json([...incidents.values]);
      if (path.endsWith('/dispatches')) return json(dispatches);
      final parts = path.split('/');
      if (parts.length == 3 && parts[1] == 'incidents') {
        return json(incidents[parts[2]] ?? {});
      }
      return json([]);
    }),
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Tall, so that all of a page's buttons are there at once.
  Future<void> open(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(402, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Made here, in the test's own time: one made in setUp would never answer.
    answer = Completer();
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: home));
    await settle(tester);
  }

  /// Tears the page down so its polls stop before the test ends.
  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await ResponderTracker.instance.stop();
    await tester.pump(const Duration(seconds: 5));
  }

  Future<void> tap(WidgetTester tester, String words) async {
    await tester.tap(find.text(words).last);
    await settle(tester);
  }

  /// The server says no, so the page stays and the next button can be tried.
  Future<void> refuse(WidgetTester tester) async {
    answer.complete((409, {'error': 'conflict', 'message': 'Not now.'}));
    await settle(tester);
    answer = Completer();
    posted.clear();
  }

  /// The buttons a circle turns on.
  Set<String> turning() => {
    for (final circle in find.byType(Spinner, skipOffstage: false).evaluate())
      circle.findAncestorWidgetOfExactType<AppButton>()?.label ??
          circle.findAncestorWidgetOfExactType<HoldButton>()?.label ??
          'something else',
  };

  testWidgets('a report: Reject, then Accept', (tester) async {
    incidents = {'a1': fire('a1', 'Near Tramo Street', 'reported')};
    await open(
      tester,
      AreaDecisionScreen(areaId: 'a1', me: coordinator, api: api()),
    );
    expect(turning(), isEmpty);

    await tap(tester, 'REJECT THIS INCIDENT');
    await tap(tester, 'False alarm — no fire found');
    await holdOn(tester, find.byType(HoldButton));
    await settle(tester);
    expect(posted, ['/incidents/a1/reject']);
    expect(turning(), {'Reject this incident'});
    await refuse(tester);
    expect(turning(), isEmpty);

    await tap(tester, 'ACCEPT');
    await tap(tester, 'ACCEPT');
    expect(posted, ['/incidents/a1/verify']);
    expect(turning(), {'Accept'});
    await refuse(tester);
    expect(turning(), isEmpty);
    await done(tester);
  });

  testWidgets('an accepted one: Reject, then I am going', (tester) async {
    incidents = {'a2': fire('a2', 'Near Tramo Street', 'verified')};
    await open(
      tester,
      AreaDecisionScreen(areaId: 'a2', me: coordinator, api: api()),
    );
    await tap(tester, 'REJECT THIS INCIDENT');
    await tap(tester, 'False alarm — no fire found');
    await holdOn(tester, find.byType(HoldButton));
    await settle(tester);
    expect(posted, ['/incidents/a2/reject']);
    expect(turning(), {'Reject this incident'});
    await refuse(tester);

    await tap(tester, 'I AM GOING');
    await tap(tester, 'I AM GOING');
    expect(posted, ['/incidents/a2/self-dispatch']);
    expect(turning(), {'I am going'});
    await refuse(tester);
    expect(turning(), isEmpty);
    await done(tester);
  });

  testWidgets('LIVE: arriving, or asking BFP, never looks like a fire out', (
    tester,
  ) async {
    incidents = {
      'a3': {
        ...fire('a3', 'Near Tramo Street', 'en_route'),
        'fire_type': 'structural',
      },
    };
    dispatches = [
      {'id': 'd1', 'responder_id': 'me', 'status': 'active'},
    ];
    await open(
      tester,
      LiveIncidentScreen(areaId: 'a3', me: coordinator, api: api()),
    );
    final hold = find.byKey(const ValueKey('hold-for-fire-out'));
    expect(hold, findsOneWidget);
    expect(turning(), isEmpty);

    await tap(tester, 'MARK ARRIVED');
    expect(posted, ['/incidents/a3/arrived']);
    expect(turning(), {'Mark arrived'});
    // It waits: gray, and a hold on it does nothing.
    expect(tester.widget<HoldButton>(hold).onHeld, isNull);
    await holdOn(tester, hold);
    expect(posted, ['/incidents/a3/arrived']);
    await refuse(tester);
    expect(turning(), isEmpty);
    expect(tester.widget<HoldButton>(hold).onHeld, isNotNull);

    await tap(tester, 'Alarm level');
    await tap(tester, '2nd alarm');
    await tap(tester, 'SEND ESCALATION REQUEST');
    expect(posted, ['/alarm-requests']);
    expect(turning(), isEmpty);
    await refuse(tester);

    await holdOn(tester, hold);
    await settle(tester);
    expect(posted, ['/incidents/a3/resolve']);
    expect(turning(), {'Hold for fire out'});
    await refuse(tester);
    expect(turning(), isEmpty);
    await done(tester);
  });

  testWidgets('LIVE: I am going', (tester) async {
    incidents = {'a3': fire('a3', 'Near Tramo Street', 'en_route')};
    await open(
      tester,
      LiveIncidentScreen(areaId: 'a3', me: coordinator, api: api()),
    );
    await tap(tester, 'I AM GOING');
    await tap(tester, 'I AM GOING');
    expect(posted, ['/incidents/a3/self-dispatch']);
    expect(turning(), {'I am going'});
    await refuse(tester);
    expect(turning(), isEmpty);
    await done(tester);
  });

  testWidgets('two fires that may be one: keep apart, then merge', (
    tester,
  ) async {
    incidents = {
      'a1': fire('a1', 'Near Tramo Street', 'reported'),
      'a2': fire('a2', 'Near F. Victor Street', 'reported'),
    };
    final feed = CoordinatorFeed(me: coordinator, api: api());
    addTearDown(feed.dispose);
    await open(
      tester,
      OverlapScreen(
        feed: feed,
        overlap: {
          'id': 'o1',
          'area_a_id': 'a1',
          'area_b_id': 'a2',
          'area_a_designation': 'Near Tramo Street',
          'area_b_designation': 'Near F. Victor Street',
          'distance_m': 80,
          'expires_at': now.add(const Duration(minutes: 4)).toIso8601String(),
        },
      ),
    );
    await tap(tester, 'KEEP THEM SEPARATE');
    expect(posted, hasLength(1));
    expect(turning(), {'Keep them separate'});
    await refuse(tester);
    expect(turning(), isEmpty);

    await tap(tester, 'MERGE INTO NEAR TRAMO STREET');
    expect(posted, hasLength(1));
    expect(turning(), {'Merge into Near Tramo Street'});
    await refuse(tester);
    expect(turning(), isEmpty);
    await done(tester);
  });

  testWidgets("BFP's requests: decline, then set, on that request only", (
    tester,
  ) async {
    Map<String, dynamic> request(String id, String level) => {
      'id': id,
      'area_id': 'a3',
      'area_designation': 'Near Tramo Street',
      'area_status': 'en_route',
      'area_alarm_level': 'first_alarm',
      'area_centroid_lat': 14.5378,
      'area_centroid_lng': 121.0014,
      'requested_by': 'fv1',
      'requested_by_name': 'R. Alonzo',
      'requested_by_organization_name': 'Hercules Fire & Rescue',
      'requested_alarm_level': level,
      'justification': 'Spreading',
      'status': 'pending',
      'created_at': ago(2),
      'updated_at': ago(2),
    };
    requests = [request('q1', 'second_alarm'), request('q2', 'third_alarm')];
    await open(tester, BfpAlarmRequestsScreen(api: api()));
    final one = find.byKey(const ValueKey('alarm-request-q1'));

    Finder on(String words) =>
        find.descendant(of: one, matching: find.text(words));
    await tester.tap(on('DECLINE'));
    await settle(tester);
    // The sheet's own Decline.
    await tap(tester, 'DECLINE');
    expect(posted, hasLength(1));
    expect(turning(), {'Decline'});
    expect(
      find.descendant(of: one, matching: find.byType(Spinner)),
      findsOneWidget,
    );
    expect(find.byType(Spinner), findsOneWidget);
    await refuse(tester);
    expect(turning(), isEmpty);

    await tester.tap(on('SET 2ND ALARM'));
    await settle(tester);
    await tap(tester, 'SET 2ND ALARM');
    expect(posted, hasLength(1));
    expect(turning(), {'Set 2nd alarm'});
    await refuse(tester);
    expect(turning(), isEmpty);
    await done(tester);
  });

  testWidgets('a responder: verify without going, I am going, at the scene', (
    tester,
  ) async {
    incidents = {'a1': fire('a1', 'Near Tramo Street', 'reported')};
    Widget page() => ResponderIncidentScreen(
      key: UniqueKey(),
      incidentId: 'a1',
      myId: 'me',
      agency: 'fire_volunteer',
      unit: 'Tanker 1',
      api: api(),
    );
    await open(tester, page());
    await tap(tester, 'VERIFY, WITHOUT GOING');
    expect(posted, ['/incidents/a1/verify']);
    expect(turning(), {'Verify, without going'});
    await refuse(tester);
    expect(turning(), isEmpty);

    await tap(tester, 'I AM GOING');
    await tap(tester, 'I AM GOING');
    expect(posted, ['/incidents/a1/verify']);
    expect(turning(), {'I am going'});
    await refuse(tester);
    expect(turning(), isEmpty);

    incidents = {'a1': fire('a1', 'Near Tramo Street', 'en_route')};
    dispatches = [
      {'id': 'd1', 'responder_id': 'me', 'status': 'active'},
    ];
    await open(tester, page());
    await tap(tester, 'I’M AT THE SCENE');
    await tap(tester, 'MARK ARRIVED');
    expect(posted, ['/incidents/a1/arrived']);
    expect(turning(), {'I’m at the scene'});
    await refuse(tester);
    expect(turning(), isEmpty);
    await done(tester);
  });

  testWidgets('a phone number: asking for another code checks nothing', (
    tester,
  ) async {
    await open(
      tester,
      PhoneVerifyScreen(initialPhone: '+639171234567', api: api()),
    );
    await tap(tester, 'SEND CODE');
    expect(turning(), {'Send code'});
    expect(find.text('SENDING…'), findsOneWidget);
    final sent = {
      'message': 'We texted a code.',
      'phone': '+639171234567',
      'sent': true,
      'resend_after_seconds': 0,
    };
    answer.complete((200, sent));
    await settle(tester);
    answer = Completer();
    posted.clear();

    await tap(tester, 'Send the code again');
    expect(posted, hasLength(1));
    expect(turning(), isEmpty);
    expect(find.text('Sending…'), findsOneWidget);
    expect(find.text('CHECKING…'), findsNothing);
    answer.complete((200, sent));
    await settle(tester);
    answer = Completer();
    posted.clear();
    expect(find.text('Send the code again'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, '123456');
    await tap(tester, 'VERIFY CODE');
    expect(posted, hasLength(1));
    expect(turning(), {'Verify code'});
    expect(find.text('CHECKING…'), findsOneWidget);
    await refuse(tester);
    expect(turning(), isEmpty);
    await done(tester);
  });
}
