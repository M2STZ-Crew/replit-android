import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/alerts/fire_on_screen.dart';
import 'package:replit/api/api_client.dart';
import 'package:replit/api/last_answer.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/models/area_view.dart' show clockText;
import 'package:replit/screens/area_detail_screen.dart';
import 'package:replit/screens/bfp/bfp_alarm_requests_screen.dart';
import 'package:replit/screens/coordinator/area_decision_screen.dart';
import 'package:replit/screens/coordinator/coordinator_shell.dart';
import 'package:replit/screens/responder/responder_incident_screen.dart';
import 'package:replit/screens/responder/responder_shell.dart';
import 'package:replit/theme.dart';
import 'package:replit/updates/app_updates.dart';
import 'package:replit/updates/update_nudge.dart';
import 'package:replit/widgets/no_connection.dart';

import 'citizen_flow_test.dart' show FakeGeo;
import 'real_font.dart';

/// v2.0.17: without a signal a crew's list stood still and went on saying "No
/// incident needs you", for hours if need be.
void main() {
  const coordinator = {
    'id': 'me',
    'full_name': 'Ana Cruz',
    'role': 'sub_admin',
    'agency_type': 'bfp',
    'organization_name': 'BFP Pasay',
    'primary_org_id': 'org',
  };
  final responder = {...coordinator, 'role': 'response_team'};

  late bool reachable;
  late int asked;

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => Directory.systemTemp.path,
        );
    await loadAppFont();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GeolocatorPlatform.instance = FakeGeo();
    PlaceNames.clear();
    PlaceNames.lookUp = (_, _) async => PlaceName.none;
    ShowsFire.forget();
    CrewLine.lostSince.value = null;
    reachable = true;
    asked = 0;
    addTearDown(() {
      LanguageChoice.current.value = AppLanguage.en;
      UpdateNudge.waiting.value = null;
      CrewLine.lostSince.value = null;
    });
  });

  final fire = {
    'id': 'a1',
    'designation': 'Near Tramo Street, Barangay 76, Pasay',
    'place_line': 'Near Tramo Street, Barangay 76, Pasay',
    'status': 'reported',
    'centroid_lat': 14.5378,
    'centroid_lng': 121.0014,
    'report_count': 1,
    'confidence_score': 0.4,
    'confidence_band': 'low',
    'reported_at': DateTime.now().toUtc().toIso8601String(),
    'requested_agencies': ['bfp'],
    'accepted_agencies': <String>[],
  };

  ApiClient api() => ApiClient(
    client: MockClient((req) async {
      final path = req.url.path;
      if (path == '/incidents/a1') asked++;
      if (!reachable) throw const SocketException('no route');
      http.Response json(Object body) => http.Response(jsonEncode(body), 200);
      if (path == '/incidents') return json([fire]);
      if (path == '/incidents/stats') return json(<String, dynamic>{});
      if (path == '/incidents/a1' || path == '/areas/a1') return json(fire);
      if (path.endsWith('/roll-call')) return http.Response('{}', 404);
      return json([]);
    }),
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> open(
    WidgetTester tester,
    Widget page, {
    Size size = const Size(402, 874),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: page));
    await settle(tester);
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }

  /// Three readings of the list later.
  Future<void> wait(WidgetTester tester, [int seconds = 30]) async {
    for (var i = 0; i < seconds; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await settle(tester);
  }

  final line = find.byType(CrewOffline);
  final said = find.textContaining('No connection since');

  for (final crew in [false, true]) {
    Widget shell() => crew
        ? ResponderShell(me: responder, api: api())
        : CoordinatorShell(me: coordinator, api: api());

    group(crew ? "a crew's tabs" : "a coordinator's tabs", () {
      testWidgets('say since when there is no connection, on every tab, until '
          'it is back', (tester) async {
        final at = DateTime.now();
        await open(tester, shell());
        expect(line, findsNothing);

        reachable = false;
        await tester.pump(const Duration(seconds: 10));
        await settle(tester);
        // One that is missing says nothing yet.
        expect(line, findsNothing);
        await wait(tester);
        // The minute may turn while the pages are drawn.
        final since = [
          for (final time in [at, DateTime.now()])
            'No connection since ${clockText(time)}',
        ];
        expect(
          find.byWidgetPredicate((w) => w is Text && since.contains(w.data)),
          findsOneWidget,
        );
        expect(find.text('New incidents cannot reach you.'), findsOneWidget);

        for (final tab
            in crew
                ? [ResponderTab.runs, ResponderTab.profile, ResponderTab.run]
                : [
                    CoordinatorTab.map,
                    CoordinatorTab.live,
                    CoordinatorTab.profile,
                  ]) {
          crew
              ? tester
                    .state<ResponderShellState>(find.byType(ResponderShell))
                    .show(tab as ResponderTab)
              : tester
                    .state<CoordinatorShellState>(find.byType(CoordinatorShell))
                    .show(tab as CoordinatorTab);
          await settle(tester);
          expect(said.hitTestable(), findsOneWidget, reason: '$tab');
        }

        reachable = true;
        await wait(tester, 12);
        expect(line, findsNothing);
        await done(tester);
      });

      testWidgets('not for a list that never came: that says so itself', (
        tester,
      ) async {
        reachable = false;
        await open(tester, shell());
        await wait(tester);
        expect(line, findsNothing);
        await done(tester);
      });

      testWidgets('a new version waits until the connection is back', (
        tester,
      ) async {
        UpdateNudge.waiting.value = const AvailableRelease.fromPlay(99);
        await open(tester, shell());
        expect(find.text("There's a new update!"), findsOneWidget);
        reachable = false;
        await wait(tester);
        expect(said, findsOneWidget);
        expect(find.text("There's a new update!"), findsNothing);
        reachable = true;
        await wait(tester, 12);
        expect(find.text("There's a new update!"), findsOneWidget);
        await done(tester);
      });

      for (final language in AppLanguage.values) {
        testWidgets('on a narrow phone, ${language.name}', (tester) async {
          LanguageChoice.current.value = language;
          await open(tester, shell(), size: const Size(360, 640));
          reachable = false;
          await wait(tester);
          expect(tester.takeException(), isNull);
          expect(
            find.text(t('New incidents cannot reach you.')),
            findsOneWidget,
          );
          await done(tester);
        });
      }
    });
  }

  group('a page opened over them', () {
    /// A page lies over the crew's list, which goes on asking underneath.
    Future<void> over(WidgetTester tester, Widget page) async {
      await open(tester, CoordinatorShell(me: coordinator, api: api()));
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      nav.push(MaterialPageRoute<void>(builder: (_) => page));
      await settle(tester);
      await settle(tester);
    }

    for (final (name, page) in <(String, Widget Function())>[
      (
        'the decision',
        () => AreaDecisionScreen(areaId: 'a1', me: coordinator, api: api()),
      ),
      (
        'the brief',
        () => ResponderIncidentScreen(
          incidentId: 'a1',
          myId: 'me',
          agency: 'bfp',
          unit: 'Tanker 1',
          api: api(),
        ),
      ),
      ('the alarm escalations', () => BfpAlarmRequestsScreen(api: api())),
    ]) {
      testWidgets('$name says that it is from then', (tester) async {
        await over(tester, page());
        expect(said, findsNothing);
        reachable = false;
        await wait(tester);
        expect(said.hitTestable(), findsOneWidget);
        expect(find.text('This page is from then.'), findsOneWidget);
        reachable = true;
        await wait(tester, 12);
        expect(said, findsNothing);
        await done(tester);
      });
    }

    testWidgets('the decision reads the fire again without the live line', (
      tester,
    ) async {
      await over(
        tester,
        AreaDecisionScreen(areaId: 'a1', me: coordinator, api: api()),
      );
      final before = asked;
      await wait(tester, 16);
      expect(asked, greaterThan(before));
      await done(tester);
    });
  });

  testWidgets("a citizen's page of a fire says it too", (tester) async {
    await open(tester, AreaDetailScreen(areaId: 'a1', api: api()));
    expect(said, findsNothing);
    reachable = false;
    await wait(tester, 32);
    expect(said, findsOneWidget);
    reachable = true;
    await wait(tester, 16);
    expect(said, findsNothing);
    await done(tester);
  });
}
