import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/api/session.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/i18n/tagalog.dart';
import 'package:replit/location/live_position.dart';
import 'package:replit/location/responder_tracker.dart';
import 'package:replit/models/active_report.dart';
import 'package:replit/models/ciar.dart';
import 'package:replit/models/resident_status.dart';
import 'package:replit/navigation/instructions.dart';
import 'package:replit/navigation/nav_route.dart';
import 'package:replit/screens/area_detail_screen.dart';
import 'package:replit/screens/live_update_screen.dart';
import 'package:replit/screens/my_reports_screen.dart';
import 'package:replit/screens/report_status_screen.dart';
import 'package:replit/screens/subadmin/post_incident_report_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/design.dart';
import 'package:replit/widgets/you_are_here.dart';

import 'caching_geo.dart';

/// v2.0.3 (25 Dec 2026): what trying 2.0.2 from the report to the CIAR with
/// the practice accounts turned up.
void main() {
  group('a map never costs a responder their foreground service', () {
    final tracker = ResponderTracker.instance;
    final live = LivePosition.instance;
    late CachingGeo geo;
    late List<Map<String, dynamic>> posted;

    setUp(() {
      live.debugReset();
      GeolocatorPlatform.instance = geo = CachingGeo();
      posted = [];
      tracker.api = ApiClient(
        client: MockClient((req) async {
          posted.add(jsonDecode(req.body) as Map<String, dynamic>);
          return http.Response('{"message": "Location recorded."}', 200);
        }),
      );
    });

    tearDown(() async {
      await tracker.stop();
      live.debugReset();
    });

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
    }

    /// A map with its blue dot, as every screen draws one.
    Future<MapFollow> openMap(WidgetTester tester) async {
      final follow = MapFollow();
      addTearDown(follow.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: FlutterMap(
              options: const MapOptions(initialCenter: LatLng(14.5, 121)),
              children: [YouAreHereLayer(follow: follow)],
            ),
          ),
        ),
      );
      await settle(tester);
      return follow;
    }

    Future<void> closeMap(WidgetTester tester) =>
        tester.pumpWidget(const SizedBox());

    testWidgets('one opened before the run', (tester) async {
      await openMap(tester);
      expect(service(geo.opened.single), isNull);

      await tracker.start(incidentId: 'a1', dispatchId: 'd1');
      expect(geo.reused, 0, reason: 'a reused stream keeps its old settings');
      expect(service(geo.opened.last), isNotNull);
      geo.add(at(14.5));
      await settle(tester);
      expect(posted, hasLength(1));
      expect(find.byType(YouDot), findsOneWidget, reason: 'the same fixes');

      // The run ends with the map still open: the notice goes with it.
      await tracker.stop();
      await settle(tester);
      expect(geo.opened, hasLength(3));
      expect(service(geo.opened.last), isNull);
      expect(geo.isOpen, isTrue);

      await closeMap(tester);
      expect(geo.isOpen, isFalse);
      expect(geo.reused, 0);
    });

    testWidgets('one opened during the run', (tester) async {
      await tester.pumpWidget(const SizedBox());
      await tracker.start(incidentId: 'a1', dispatchId: 'd1');
      geo.add(at(14.5));
      await tester.pump();

      await openMap(tester);
      expect(
        find.byType(YouDot),
        findsOneWidget,
        reason: 'where the phone is, without waiting for the next fix',
      );
      expect(geo.opened, hasLength(1), reason: 'the notice does not flicker');
      expect(service(geo.opened.single), isNotNull);

      await tracker.stop();
      await settle(tester);
      expect(service(geo.opened.last), isNull, reason: 'nor does it stay');
      await closeMap(tester);
      expect(geo.isOpen, isFalse);
      expect(geo.reused, 0);
    });

    testWidgets('put away, a map stops looking; a run does not', (
      tester,
    ) async {
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      await openMap(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(geo.isOpen, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(geo.isOpen, isTrue);

      await tracker.start(incidentId: 'a1', dispatchId: 'd1');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(geo.isOpen, isTrue);
      expect(service(geo.opened.last), isNotNull);
      await tracker.stop();
      expect(geo.isOpen, isFalse);
    });

    testWidgets('the dot: the last known place, then where the phone goes', (
      tester,
    ) async {
      geo.lastKnown = at(14.501); // in view
      final follow = await openMap(tester);
      expect(find.byType(YouDot), findsOneWidget);
      final seen = <double>[];
      final sub = follow.positions.listen((p) => seen.add(p!.latitude));
      geo.add(at(14.5));
      await settle(tester);
      expect(seen, [14.5]);
      unawaited(sub.cancel());
      await closeMap(tester);
    });

    testWidgets('no dot while location is switched off', (tester) async {
      await openMap(tester);
      geo.add(at(14.5));
      await settle(tester);
      expect(find.byType(YouDot), findsOneWidget);

      geo.switchOff();
      await settle(tester);
      expect(find.byType(YouDot), findsNothing);

      geo.switchOn();
      await settle(tester);
      expect(geo.isOpen, isTrue, reason: 'it looks again by itself');
      geo.add(at(14.501));
      await settle(tester);
      expect(find.byType(YouDot), findsOneWidget);
      await closeMap(tester);
    });

    testWidgets('allowed later, the dot appears', (tester) async {
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      geo.permission = LocationPermission.denied;
      await openMap(tester);
      expect(geo.asked, 1, reason: 'the map asks, as it always did');
      expect(geo.isOpen, isFalse);
      expect(find.byType(YouDot), findsNothing);

      // Allowed in the phone's settings, and back.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      geo.permission = LocationPermission.whileInUse;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      geo.add(at(14.5));
      await settle(tester);
      expect(find.byType(YouDot), findsOneWidget);
      await closeMap(tester);
      expect(geo.isOpen, isFalse);
    });
  });

  // A unit went, looked and found no fire. Up to 2.0.2 the page after SOS took
  // that for a report still waiting: SOS led back to it for twelve hours and no
  // new report could be sent.
  group('a report a unit closed with no fire found', () {
    const me = 'm.reyes@gmail.com';
    const lat = 14.5380, lng = 121.0016;
    final now = DateTime.now().toUtc();

    /// The Area as the server says it: 'rejected' with `declined_at` since
    /// v1.12.59, 'declined' before, and always in live tracking.
    late Map<String, dynamic> area;
    late Map<String, dynamic> tracking;
    late List<Map<String, dynamic>> mine;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      ActiveReportStore.reset();
      Session.instance.email = me;
      area = {
        'id': 'a1',
        'designation': 'Near F. Victor St.',
        'status': 'rejected',
        'declined_at': now.toIso8601String(),
        'report_count': 1,
        'centroid_lat': lat,
        'centroid_lng': lng,
        'reported_at': now
            .subtract(const Duration(minutes: 9))
            .toIso8601String(),
      };
      tracking = {
        'area_id': 'a1',
        'designation': 'Near F. Victor St.',
        'status': 'declined',
        'centroid_lat': lat,
        'centroid_lng': lng,
        'responders': <Object>[],
        'generated_at': now.toIso8601String(),
      };
      mine = [
        {
          'id': 'r1',
          'created_at': now.toIso8601String(),
          'device_lat': lat,
          'device_lng': lng,
          'selected_agencies': ['fire_volunteer'],
          'area_id': 'a1',
          'area_designation': 'Near F. Victor St.',
          'area_status': 'rejected',
          'area_declined_at': now.toIso8601String(),
        },
      ];
    });

    ApiClient api() => ApiClient(
      client: MockClient((req) async {
        final path = req.url.path;
        final Object body = path.endsWith('/tracking')
            ? tracking
            : path.endsWith('/reports/mine')
            ? mine
            : path.startsWith('/areas/')
            ? area
            : <Object>[];
        return http.Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );

    ActiveReport report() => ActiveReport(
      owner: me,
      reportId: 'r1',
      areaId: 'a1',
      designation: 'Near F. Victor St.',
      lat: lat,
      lng: lng,
      submittedAt: DateTime.now(),
      agencies: const ['fire_volunteer'],
    );

    Future<void> pump(WidgetTester tester, Widget home) async {
      tester.view.physicalSize = const Size(402, 1450);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: home));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    void expectNoFire() {
      expect(find.text('REPORT CLOSED'), findsOneWidget);
      expect(find.text('NO EMERGENCY FOUND'), findsOneWidget);
      expect(
        find.textContaining('checked the place and found no fire'),
        findsOneWidget,
      );
      expect(find.text('No fire found'), findsOneWidget);
      expect(find.text('Responders reached the scene'), findsOneWidget);
      expect(find.text('NOT CONFIRMED'), findsNothing);
      expect(find.textContaining('coordinator'), findsNothing);
      expect(find.text('Fire out'), findsNothing);
      expect(find.text('TRACK IT LIVE'), findsNothing);
      expect(find.text('DONE'), findsOneWidget);
    }

    test('is one ending, whichever way the server says it', () {
      expect(residentStatus('rejected', declinedAt: 'x'), 'declined');
      expect(residentStatus('declined'), 'declined');
      expect(residentStatus('rejected'), 'rejected');
      expect(residentStatus('arrived', declinedAt: 'x'), 'arrived');
      expect(residentOver('declined'), isTrue);
      expect(residentWord('declined'), 'No fire found');
      expect(residentWord('rejected'), 'Not confirmed');
    });

    for (final (server, status) in const [
      ('v1.12.59', 'rejected'),
      ('v1.12.58', 'declined'),
    ]) {
      testWidgets('the page after SOS says so, from server $server', (
        tester,
      ) async {
        area['status'] = status;
        await ActiveReportStore.start(report());
        await pump(tester, ReportStatusScreen.of(report(), api: api()));
        expectNoFire();

        await tester.tap(find.text('DONE'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(ActiveReportStore.mine, isNull, reason: 'SOS is free again');
      });
    }

    testWidgets('Live tracking hands over to it at once', (tester) async {
      await ActiveReportStore.start(report());
      await pump(
        tester,
        LiveUpdateScreen(areaId: 'a1', lat: lat, lng: lng, api: api()),
      );
      await tester.pump(const Duration(milliseconds: 600)); // the route
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(LiveUpdateScreen), findsNothing);
      expectNoFire();
    });

    testWidgets('opened again later, Live tracking shows how it ended', (
      tester,
    ) async {
      await pump(
        tester,
        LiveUpdateScreen(areaId: 'a1', lat: lat, lng: lng, api: api()),
      );
      expect(find.byType(LiveUpdateScreen), findsOneWidget);
      expect(find.text('YOUR REPORT IS CLOSED'), findsOneWidget);
      expect(find.text('NO EMERGENCY FOUND'), findsOneWidget);
      // The frame's own word for the last step (Figma CIT-09B).
      expect(find.text('Declined'), findsOneWidget);
    });

    testWidgets('Your reports: closed, in grey, and why', (tester) async {
      await pump(tester, MyReportsScreen(api: api()));
      final tag = tester.widget<Tag>(
        find.ancestor(
          of: find.text('No fire found'),
          matching: find.byType(Tag),
        ),
      );
      final pal = tester.element(find.byType(MyReportsScreen)).pal;
      expect(tag.color, pal.muted);
      expect(
        find.text('Closed — responders checked and found no fire'),
        findsOneWidget,
      );
      expect(find.text('0'), findsNWidgets(2), reason: 'active, resolved');
    });

    testWidgets("the Area's own page", (tester) async {
      await pump(tester, AreaDetailScreen(areaId: 'a1', api: api()));
      expect(
        find.text('No emergency found. Responders checked and closed it.'),
        findsOneWidget,
      );
      expect(find.textContaining('could not be confirmed'), findsNothing);
    });

    test('a new phone does not take it for a report in progress', () async {
      Session.instance.accessToken = 'token';
      addTearDown(() => Session.instance.accessToken = null);
      expect(await ActiveReportStore.recover(api: api()), isNull);
      mine.single
        ..['area_status'] = 'en_route'
        ..['area_declined_at'] = null;
      expect(await ActiveReportStore.recover(api: api()), isNotNull);
    });
  });

  // Fire out takes the incident off LIVE, and the page that asked with it.
  group('the report offered at fire out', () {
    late ValueNotifier<bool> live;

    ApiClient api() => ApiClient(
      client: MockClient(
        (req) async => http.Response(
          jsonEncode(
            req.url.path.endsWith('/dispatches') || req.url.path == '/equipment'
                ? <Object>[]
                : {
                    'id': 'a4',
                    'designation': 'Near F. Victor St.',
                    'status': 'post_incident_report',
                  },
          ),
          200,
        ),
      ),
    );

    Future<bool?> ask(WidgetTester tester, String answer) async {
      bool? filed;
      live = ValueNotifier(true);
      addTearDown(live.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: ValueListenableBuilder(
              valueListenable: live,
              builder: (_, on, _) => !on
                  ? const Text('Nothing live')
                  : Builder(
                      builder: (context) => TextButton(
                        onPressed: () async =>
                            filed = await offerPostIncidentReport(
                              context,
                              areaId: 'a4',
                              api: api(),
                            ),
                        child: const Text('FIRE OUT'),
                      ),
                    ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('FIRE OUT'));
      await tester.pumpAndSettle();
      expect(find.text('File the report now?'), findsOneWidget);

      // The next read says the fire is over: LIVE lets go of it.
      live.value = false;
      await tester.pumpAndSettle();
      expect(find.text('Nothing live'), findsOneWidget);
      await tester.tap(find.text(answer));
      await tester.pumpAndSettle();
      return filed;
    }

    testWidgets('opens although the page behind is gone', (tester) async {
      await ask(tester, 'FILE THE REPORT');
      expect(find.byType(PostIncidentReportScreen), findsOneWidget);
    });

    testWidgets('and Later still says where it waits', (tester) async {
      expect(await ask(tester, 'LATER'), isFalse);
      expect(find.textContaining('waits in the queue'), findsOneWidget);
    });
  });

  // The route choice read "via 1, Tramo Street" beside an offer "via EDSA".
  group('a route is named by its roads, not their numbers', () {
    NavRoute route(String summary, [Map<String, double> streets = const {}]) =>
        NavRoute(
          points: const [LatLng(14.5, 121), LatLng(14.51, 121)],
          duration: 120,
          summary: summary,
          steps: [
            for (final MapEntry(key: name, value: metres) in streets.entries)
              NavStep(
                type: 'turn',
                name: name,
                location: const LatLng(14.5, 121),
                distance: metres,
                duration: 60,
                at: 0,
              ),
          ],
        );

    test('from its summary, or its longest named street', () {
      expect(mainRoads(route('1, Tramo Street')), 'Tramo Street');
      expect(mainRoads(route('Taft Avenue, EDSA')), 'Taft Avenue, EDSA');
      expect(mainRoads(route('C-5, R-10')), 'C-5, R-10');
      expect(
        mainRoads(route('1, N170', {'1': 900, 'Tramo': 300, 'Zamora': 500})),
        'Zamora',
      );
      expect(mainRoads(route('E2')), isEmpty);
      expect(mainRoads(route('')), isEmpty);
    });

    test('and so is the other way offered', () {
      expect(
        viaName(route('', {'1': 900, 'EDSA': 700}), route('', {'Tramo': 500})),
        'EDSA',
      );
      expect(viaName(route('1, EDSA'), route('Tramo')), 'EDSA');
      expect(viaName(route('1'), route('Tramo')), isNull);
    });
  });

  group('the people RepLiT serves are citizens (25 December 2026)', () {
    test('in every line, English and Tagalog', () {
      final word = RegExp(
        r'\b(residents?|residente(ng)?)\b',
        caseSensitive: false,
      );
      expect(
        [
          for (final MapEntry(key: en, value: tl) in kTagalog.entries)
            if (en.contains(word) || tl.contains(word)) en,
        ],
        ['Residents asked nearby'],
      );
    });

    test('but an older record, locked, is read as it was written', () async {
      SharedPreferences.setMockInitialValues({});
      expect(ciarWord('Residents asked nearby'), 'Residents asked nearby');
      expect(ciarWord('Citizens asked nearby'), 'Citizens asked nearby');
      await LanguageChoice.set(AppLanguage.tl);
      addTearDown(() => LanguageChoice.set(AppLanguage.en));
      expect(
        ciarWord('Residents asked nearby'),
        'Mga tinanong na mamamayan sa malapit',
      );
      expect(
        ciarWord('Citizens asked nearby'),
        ciarWord('Residents asked nearby'),
      );
    });
  });
}
