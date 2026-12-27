import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/location/responder_tracker.dart';
import 'package:replit/models/area_view.dart';
import 'package:replit/screens/bfp/bfp_alarm_requests_screen.dart';
import 'package:replit/screens/coordinator/area_decision_screen.dart';
import 'package:replit/screens/coordinator/coordinator_shell.dart';
import 'package:replit/screens/coordinator/live_incident.dart';
import 'package:replit/screens/responder/responder_incident_screen.dart';
import 'package:replit/screens/responder/responder_shell.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/coordinator_kit.dart';
import 'package:replit/widgets/map_marker.dart';

import 'sent_names.dart';

/// v2.0.13 (27 Dec 2026): a new fire alerts its own city's stations first.
/// The others have it in their lists and on the map, marked with its city, but
/// not counted, until help is needed there.
void main() {
  final now = DateTime.now().toUtc();
  String ago(int minutes) =>
      now.subtract(Duration(minutes: minutes)).toIso8601String();

  Map<String, dynamic> fire(String id, String status, {int minutes = 3}) => {
    'id': id,
    'designation': 'Near $id Street, Brgy 76, Pasay',
    'place_line': 'Near $id Street, Barangay 76 Zone 10, Pasay',
    'status': status,
    'centroid_lat': 14.5378,
    'centroid_lng': 121.0014,
    'report_count': 2,
    'confidence_score': 0.46,
    'confidence_band': 'medium',
    'active_dispatch_count': status == 'arrived' ? 1 : 0,
    'reported_at': ago(minutes),
    'verified_at': status == 'reported' ? null : ago(minutes - 1),
    'arrived_at': status == 'arrived' ? ago(1) : null,
    'requested_agencies': ['fire_volunteer', 'bfp'],
    'accepted_agencies': status == 'reported' ? [] : ['fire_volunteer'],
    'city': 'Pasay',
    'alerted': true,
    'updated_at': ago(1),
  };

  /// The live fires, newest first, as the server lists them.
  late List<Map<String, dynamic>> fires;
  late List<Map<String, dynamic>> overlaps;
  late List<Map<String, dynamic>> alarms;

  /// The fires whose crews were asked for.
  late List<String> crewsOf;

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => Directory.systemTemp.path,
        );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PlaceNames.clear();
    PlaceNames.lookUp = (_, _) async => PlaceName.none;
    fires = [];
    overlaps = [];
    alarms = [];
    crewsOf = [];
    addTearDown(() => LanguageChoice.current.value = AppLanguage.en);
  });

  tearDown(() => ResponderTracker.instance.stop());

  ApiClient api() => ApiClient(
    client: MockClient((request) async {
      final path = request.url.path;
      http.Response json(Object body) => http.Response(jsonEncode(body), 200);
      if (path == '/incidents') return json(fires);
      if (path == '/incidents/stats') return json(<String, dynamic>{});
      if (path == '/areas/overlaps/pending') return json(overlaps);
      if (path == '/alarm-requests') return json(alarms);
      if (path.endsWith('/dispatches')) {
        crewsOf.add(path.split('/')[2]);
        return json([]);
      }
      if (path.startsWith('/incidents/') && path.split('/').length == 3) {
        final id = path.split('/')[2];
        return json(
          fires.where((f) => f['id'] == id).firstOrNull ?? <String, dynamic>{},
        );
      }
      return json([]);
    }),
  );

  final volunteers = <String, dynamic>{
    'id': 'me',
    'full_name': 'Ana Cruz',
    'role': 'sub_admin',
    'agency_type': 'fire_volunteer',
    'organization_name': 'Hercules Fire Brigade',
    'primary_org_id': 'org',
  };
  final bfp = <String, dynamic>{
    ...volunteers,
    'agency_type': 'bfp',
    'organization_name': 'BFP Pasay',
  };
  final crew = <String, dynamic>{
    ...volunteers,
    'role': 'response_team',
    'organization_name': 'Tanker 1',
  };

  Future<void> settle(WidgetTester tester, [int ms = 600]) async {
    for (var i = 0; i < ms ~/ 50; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> show(
    WidgetTester tester,
    Widget Function(ApiClient) page,
  ) async {
    // Tall: every row of a list is there to be found.
    tester.view.physicalSize = const Size(402, 1700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = api();
    ResponderTracker.instance.api = client;
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: page(client)),
    );
    await settle(tester);
    expect(tester.takeException(), isNull);
  }

  /// Tears the screen down so its polls stop before the test ends.
  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> showQueue(
    WidgetTester tester, {
    Map<String, dynamic>? me,
    CoordinatorTab tab = CoordinatorTab.queue,
  }) => show(
    tester,
    (c) => CoordinatorShell(me: me ?? volunteers, api: c, startOn: tab),
  );

  /// The list is read again, as when the server says that it changed.
  Future<void> read(WidgetTester tester) async {
    final shell = find.byType(CoordinatorShell);
    await tester.runAsync(
      () => shell.evaluate().isEmpty
          ? tester
                .state<ResponderShellState>(find.byType(ResponderShell))
                .feed
                .load()
          : tester.state<CoordinatorShellState>(shell).feed.load(),
    );
    await settle(tester, 1000);
  }

  final heading = find.text('IN OTHER CITIES');
  final chip = find.text('In Makati');

  /// How far down the page it stands.
  double top(WidgetTester tester, Finder what) => tester.getTopLeft(what).dy;

  group('the list the server sends', () {
    test('those that alerted this station come first, both newest first', () {
      final areas = areasOf([
        inMakati(fire('a', 'reported')),
        fire('b', 'reported'),
        inMakati(fire('c', 'arrived')),
        fire('d', 'arrived'),
      ]);
      expect([for (final a in areas) a.id], ['b', 'd', 'a', 'c']);
      expect([for (final a in areas) a.elsewhere], [false, false, true, true]);
      expect(areas.last.inCity, 'In Makati');
      expect(
        AreaView({...inMakati(fire('a', 'reported')), 'city': null}).inCity,
        'In another city',
      );
    });

    test('an older server never says so: it alerted everyone', () {
      final old = fire('a', 'reported')
        ..remove('alerted')
        ..remove('city');
      expect(areasOf([old]).single.elsewhere, isFalse);
    });

    test('a read that cannot tell calls nobody', () {
      final before = areasOf([
        inMakati(fire('a', 'reported')),
        fire('b', 'reported'),
      ]);
      Map<String, dynamic> untold(String id) => {
        ...fire(id, 'reported'),
        'alerted': null,
      };
      final after = areasOf([
        untold('a'),
        untold('b'),
        untold('new'),
      ], before: before);
      expect(
        {for (final a in after) a.id: a.elsewhere},
        {'a': true, 'b': false, 'new': false},
      );
      // And it stays so for as long as nobody can tell.
      final later = areasOf([untold('a')], before: after);
      expect(later.single.elsewhere, isTrue);
      expect(
        areasOf([
          {...untold('a'), 'alerted': true},
        ], before: later).single.elsewhere,
        isFalse,
      );
    });
  });

  group("a coordinator's queue", () {
    testWidgets('has it under a heading of its own, not in the counts', (
      tester,
    ) async {
      fires = [
        inMakati(fire('far', 'reported')),
        inMakati(fire('far on scene', 'arrived')),
        fire('ours', 'reported'),
      ];
      await showQueue(tester);
      expect(find.bySemanticsLabel('1 To decide'), findsOneWidget);
      expect(find.bySemanticsLabel('0 Active'), findsOneWidget);
      expect(heading, findsOneWidget);
      expect(
        find.text('They alert you only when more help is needed.'),
        findsOneWidget,
      );
      // Its own first, and only the other one says which city it is in.
      expect(
        top(tester, find.text('WAITING ON YOU')),
        lessThan(top(tester, heading)),
      );
      expect(chip, findsOneWidget);
      expect(top(tester, chip), greaterThan(top(tester, heading)));
      expect(find.text('DECIDE'), findsOneWidget);
      expect(find.text('OPEN'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('0 Active'));
      await settle(tester);
      expect(find.text('NOTHING UNDER WAY'), findsOneWidget);
      expect(heading, findsOneWidget);
      expect(chip, findsOneWidget);
      await done(tester);
    });

    testWidgets('is still empty when only other cities have a fire', (
      tester,
    ) async {
      fires = [inMakati(fire('far', 'reported'))];
      await showQueue(tester);
      expect(find.text('NOTHING WAITING RIGHT NOW'), findsOneWidget);
      expect(find.bySemanticsLabel('0 To decide'), findsOneWidget);
      expect(heading, findsOneWidget);
      await done(tester);
    });

    testWidgets('counts it from when it needs this station', (tester) async {
      fires = [inMakati(fire('far', 'reported')), fire('ours', 'reported')];
      await showQueue(tester);
      expect(find.bySemanticsLabel('1 To decide'), findsOneWidget);

      fires.first['alerted'] = true;
      await read(tester);
      expect(find.bySemanticsLabel('2 To decide'), findsOneWidget);
      expect(find.text('DECIDE'), findsNWidgets(2));
      expect(heading, findsNothing);
      expect(chip, findsNothing);
      await done(tester);
    });

    testWidgets('opens it, and says that nearer stations were alerted', (
      tester,
    ) async {
      fires = [inMakati(fire('far', 'reported'))];
      await showQueue(tester);
      await tester.tap(find.text('OPEN'));
      await settle(tester);
      expect(find.byType(AreaDecisionScreen), findsOneWidget);
      expect(find.byType(ElsewhereNote), findsOneWidget);
      expect(find.text('ACCEPT'), findsOneWidget, reason: 'they may still go');
      await done(tester);
    });

    testWidgets('leaves two of another city that overlap to its stations', (
      tester,
    ) async {
      fires = [
        inMakati(fire('m1', 'reported')),
        inMakati(fire('m2', 'reported')),
        fire('ours', 'reported'),
      ];
      Map<String, dynamic> pair(String a, String b) => {
        'id': '$a-$b',
        'area_a_id': a,
        'area_b_id': b,
        'area_a_designation': a,
        'area_b_designation': b,
        'distance_m': 60,
        'expires_at': now.add(const Duration(minutes: 2)).toIso8601String(),
      };
      overlaps = [pair('m1', 'm2')];
      await showQueue(tester);
      expect(find.text('m1 and m2 overlap'), findsNothing);

      // One across the border from their own is theirs too.
      overlaps = [pair('m1', 'm2'), pair('m1', 'ours')];
      await read(tester);
      expect(find.text('m1 and ours overlap'), findsOneWidget);
      await done(tester);
    });
  });

  group('LIVE', () {
    testWidgets('does not open on a fire of another city by itself', (
      tester,
    ) async {
      fires = [inMakati(fire('far', 'arrived'))];
      await showQueue(tester, tab: CoordinatorTab.live);
      expect(find.text('NO INCIDENT IS LIVE'), findsOneWidget);
      expect(find.byType(LiveIncidentView), findsNothing);
      await done(tester);
    });

    testWidgets('shows the one that was opened from the queue', (tester) async {
      fires = [inMakati(fire('far', 'arrived')), fire('ours', 'arrived')];
      await showQueue(tester);
      await tester.tap(find.bySemanticsLabel('1 Active'));
      await settle(tester);
      await tester.tap(find.text('OPEN').last);
      await settle(tester);
      final live = tester.widget<LiveIncidentView>(
        find.byType(LiveIncidentView),
      );
      expect(live.areaId, 'far');
      expect([for (final a in live.others) a.id], ['ours', 'far']);
      // It stays there when the list is read again.
      await read(tester);
      expect(
        tester.widget<LiveIncidentView>(find.byType(LiveIncidentView)).areaId,
        'far',
      );
      await done(tester);
    });
  });

  group("BFP's alarm requests", () {
    Map<String, dynamic> ask(String id, {bool? alerted, int minutes = 2}) => {
      'id': id,
      'area_id': id,
      'area_designation': 'Near $id Street',
      'area_status': 'arrived',
      'requested_alarm_level': 'second_alarm',
      'status': 'pending',
      'requested_by_name': 'Ben Reyes',
      'created_at': ago(minutes),
      'alerted': alerted,
    };

    testWidgets('of a fire that did not alert this station are not asked of '
        'it', (tester) async {
      alarms = [ask('far', alerted: false)];
      await showQueue(tester, me: bfp);
      expect(find.textContaining('asks for'), findsNothing);

      alarms = [ask('far', alerted: false, minutes: 1), ask('near')];
      await read(tester);
      expect(find.text('Near near Street asks for 2nd alarm'), findsOneWidget);
      await done(tester);
    });

    testWidgets('are all on its page, those of others last', (tester) async {
      alarms = [
        ask('far', alerted: false, minutes: 1),
        ask('near', alerted: true, minutes: 9),
      ];
      await show(tester, (c) => BfpAlarmRequestsScreen(api: c));
      expect(
        top(tester, find.textContaining('Near near Street').first),
        lessThan(top(tester, find.textContaining('Near far Street').first)),
      );
      await done(tester);
    });
  });

  group("a responder's Duty", () {
    Future<void> showDuty(WidgetTester tester) =>
        show(tester, (c) => ResponderShell(me: crew, api: c));

    testWidgets('has it under a heading of its own', (tester) async {
      fires = [inMakati(fire('far', 'arrived')), fire('ours', 'reported')];
      await showDuty(tester);
      final needs = find.text('NEEDS A UNIT');
      expect(needs, findsOneWidget);
      expect(find.text('1 INCIDENT'), findsNWidgets(2));
      expect(top(tester, needs), lessThan(top(tester, heading)));
      expect(chip, findsOneWidget);
      expect(top(tester, chip), greaterThan(top(tester, heading)));
      await done(tester);
    });

    testWidgets('says nothing needs them when only other cities have a fire, '
        'until one does', (tester) async {
      fires = [inMakati(fire('far', 'arrived'))];
      await showDuty(tester);
      expect(find.text('NO INCIDENT NEEDS TANKER 1'), findsOneWidget);
      expect(find.text('NEEDS A UNIT'), findsNothing);
      expect(heading, findsOneWidget);
      // Its crews are not looked up at every poll: a run would make it theirs.
      expect(crewsOf, isEmpty);

      fires.first['alerted'] = true;
      await settle(tester, 11000);
      expect(find.text('NO INCIDENT NEEDS TANKER 1'), findsNothing);
      expect(find.text('NEEDS A UNIT'), findsOneWidget);
      expect(heading, findsNothing);
      expect(crewsOf, contains('far'));
      await done(tester);
    });

    testWidgets('opens it, and says that nearer stations were alerted', (
      tester,
    ) async {
      fires = [inMakati(fire('far', 'reported'))];
      await showDuty(tester);
      await tester.tap(find.text('REVIEW'));
      await settle(tester);
      expect(find.byType(ResponderIncidentScreen), findsOneWidget);
      expect(find.byType(ElsewhereNote), findsOneWidget);
      expect(find.text('I AM GOING'), findsOneWidget);
      await done(tester);
    });
  });

  test('the note is gone once it alerted them, and once it is over', () {
    AreaView far(String status, {bool? alerted = false}) =>
        AreaView({...inMakati(fire('far', status)), 'alerted': alerted});
    expect(ElsewhereNote.isFor(far('reported')), isTrue);
    expect(ElsewhereNote.isFor(far('arrived')), isTrue);
    expect(ElsewhereNote.isFor(far('arrived', alerted: true)), isFalse);
    expect(ElsewhereNote.isFor(far('arrived', alerted: null)), isFalse);
    expect(ElsewhereNote.isFor(far('closed')), isFalse);
  });

  testWidgets("the map's list says which city it is in, after the others", (
    tester,
  ) async {
    fires = [inMakati(fire('far', 'reported')), fire('ours', 'reported')];
    await showQueue(tester, tab: CoordinatorTab.map);
    final far = find.text('In Makati · Fire');
    expect(far, findsOneWidget);
    expect(find.text('2 RUNNING NOW'), findsOneWidget);
    expect(
      tester
          .widgetList<MapMarker>(find.byType(MapMarker))
          .where((m) => m.label.contains('Makati')),
      isNotEmpty,
      reason: 'and it is on the map',
    );
    expect(
      top(tester, find.text('Near ours Street, Brgy 76, Pasay')),
      lessThan(top(tester, far)),
    );
    await done(tester);
  });

  testWidgets('and in Tagalog, on a narrow phone with large text', (
    tester,
  ) async {
    LanguageChoice.current.value = AppLanguage.tl;
    fires = [
      {...inMakati(fire('far', 'arrived')), 'alarm_level': 'third_alarm'},
      inMakati(fire('far', 'reported')),
    ];
    tester.view.physicalSize = const Size(320, 1700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final responder in [false, true]) {
      final client = api();
      ResponderTracker.instance.api = client;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: responder
              ? ResponderShell(me: crew, api: client)
              : CoordinatorShell(me: volunteers, api: client),
        ),
      );
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('SA IBANG LUNGSOD'), findsOneWidget);
      expect(find.text('Nasa Makati'), findsWidgets);
      await done(tester);
    }
  });
}
