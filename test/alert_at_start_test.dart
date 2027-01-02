import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/alerts/app_start.dart';
import 'package:replit/alerts/ringer.dart';
import 'package:replit/api/api_cache.dart';
import 'package:replit/api/push_service.dart';
import 'package:replit/api/session.dart';
import 'package:replit/location/sos_location.dart';
import 'package:replit/models/active_report.dart';
import 'package:replit/screens/coordinator/area_decision_screen.dart';
import 'package:replit/screens/coordinator/coordinator_shell.dart';
import 'package:replit/screens/coordinator/live_incident.dart';
import 'package:replit/screens/login_screen.dart';
import 'package:replit/screens/map_screen.dart';
import 'package:replit/screens/neighbour_alert_screen.dart';
import 'package:replit/screens/report_status_screen.dart';
import 'package:replit/screens/splash_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/staff_shell.dart' show StaffAccount;

import 'citizen_flow_test.dart' show FakeGeo, fix;

/// App v2.0.12 (27 December 2026), found on the emulator: a neighbour tapped
/// "Is there a fire near you?" with the app closed, and it opened on "Report
/// done", the end of their last report. That page came up with home, over the
/// one the alert had opened.
void main() {
  const mail = 'm.reyes@gmail.com';
  late List<String> asked;
  late Map<String, dynamic> account;
  late Map<String, Map<String, dynamic>> fires;
  late List<Map<String, dynamic>> reports;
  late Duration slow;
  late int rung;

  /// The server says nothing about a fire for a long time.
  late bool stuck;

  http.Client server() => MockClient((req) async {
    final path = req.url.path;
    asked.add('${req.method} $path');
    if (req.headers['Authorization'] != 'Bearer token') {
      return http.Response('{"message": "Sign in"}', 401);
    }
    if (path == '/auth/me') await Future<void>.delayed(slow);
    final id = path.split('/').last;
    if (stuck && path == '/areas/$id') {
      await Future<void>.delayed(const Duration(seconds: 10));
    }
    final Object? body = switch (path) {
      '/auth/me' => account,
      '/reports/mine' => reports,
      '/notifications/respond/new' => {
        'response': null,
        'responded_at': null,
        'can_say_safe': true,
        'choices': ['safe', 'need_help', 'not_in_area'],
      },
      _ when path == '/areas/$id' || path == '/incidents/$id' => fires[id],
      _ => <Object>[],
    };
    return http.Response(jsonEncode(body ?? {}), body == null ? 404 : 200);
  });

  Map<String, dynamic> fire(String id, String status) => {
    'id': id,
    'designation': 'Near F. Victor Street',
    'status': status,
    'centroid_lat': 14.5384,
    'centroid_lng': 121.0014,
    'report_count': 1,
    'reported_at': DateTime.now().toUtc().toIso8601String(),
  };

  ActiveReport about(String fire) => ActiveReport(
    owner: mail,
    reportId: 'r1',
    areaId: fire,
    designation: 'Area 1.2',
    lat: 14.5378,
    lng: 121.0014,
    submittedAt: DateTime.now().subtract(const Duration(hours: 1)),
    agencies: const ['fire_volunteer'],
  );

  /// Their report of an earlier fire, which they never closed with Done.
  final last = about('last');

  RemoteMessage alert(String type, String area, {String? id, Duration? ago}) =>
      RemoteMessage(
        messageId: id,
        sentTime: ago == null ? null : DateTime.now().subtract(ago),
        notification: const RemoteNotification(
          title: 'Is there a fire near you?',
          body: 'Tap to send your own report.',
        ),
        data: {'type': type, 'area_id': area, 'sound_category': 'citizen'},
      );

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'access_token': 'token',
      'email': mail,
      'push_enabled': false,
      'map_coach_seen_v1': true,
      'lit_tutorial_v2_$mail': 'completed',
    });
    GeolocatorPlatform.instance = FakeGeo()
      ..fresh = (Completer<Position>()..complete(fix(14.5378, 121.0014)));
    SosLocation.instance.reset();
    ApiCache.instance.reset();
    ActiveReportStore.reset();
    asked = [];
    slow = Duration.zero;
    rung = 0;
    stuck = false;
    account = {'id': 'u1', 'role': 'general_user', 'email': mail};
    fires = {'last': fire('last', 'fire_out'), 'new': fire('new', 'arrived')};
    reports = const [];
  });

  tearDown(() async {
    AppStart.over();
    StaffAccount.current = null;
    await Session.instance.clear();
  });

  Future<void> settle(WidgetTester tester, [int tenths = 12]) async {
    for (var i = 0; i < tenths; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Opens the app as main() does, by a tap on [tapped] if there is one.
  Future<void> launch(WidgetTester tester, {RemoteMessage? tapped}) async {
    final start = tester.binding.clock.now();
    Ringer.instance = Ringer(
      now: () => tester.binding.clock.now().difference(start),
      play: (_) async => true,
      vibrate: (_) => rung++,
    );
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AppStart.begin();
    if (tapped != null) PushService.instance.onOpened(tapped);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        scaffoldMessengerKey: PushService.messengerKey,
        navigatorKey: PushService.navigatorKey,
        home: const SplashScreen(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }

  void back() => PushService.navigatorKey.currentState!.pop();

  /// The app with this server behind every client it makes.
  void opens(String what, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(
        what,
        (tester) => http.runWithClient(() => body(tester), server),
      );

  for (final wait in const [Duration.zero, Duration(seconds: 4)]) {
    opens('a tapped alert opens over the last report, with the account '
        'there after ${wait.inSeconds} s', (tester) async {
      slow = wait;
      await ActiveReportStore.start(last);
      await launch(tester, tapped: alert('neighborhood_alert', 'new'));
      expect(find.byType(NeighbourAlertScreen), findsNothing);

      await settle(tester, 30 + wait.inSeconds * 10);
      expect(find.text('Do you see it too?'), findsOneWidget);
      expect(find.byType(ReportStatusScreen), findsNothing, reason: 'under it');

      // Answered, their last report is next, and then the map.
      back();
      await settle(tester);
      expect(find.byType(ReportStatusScreen), findsOneWidget);
      back();
      await settle(tester);
      expect(find.byType(MapScreen), findsOneWidget);
    });
  }

  opens('the next alert of the same fire does not ask a second time', (
    tester,
  ) async {
    await ActiveReportStore.start(last);
    await launch(tester, tapped: alert('neighborhood_alert', 'new'));
    // The reminder comes while the splash is still up.
    PushService.instance.onForeground(alert('neighborhood_alert', 'new'));
    await settle(tester, 30);
    expect(
      find.byType(NeighbourAlertScreen, skipOffstage: false),
      findsOneWidget,
    );
    expect(find.text('Do you see it too?'), findsOneWidget);
  });

  opens('an alert that comes as the app starts waits for home too', (
    tester,
  ) async {
    await ActiveReportStore.start(last);
    await launch(tester);
    PushService.instance.onForeground(alert('neighborhood_alert', 'new'));
    await settle(tester, 5);
    expect(find.byType(NeighbourAlertScreen), findsNothing);
    await settle(tester, 25);
    expect(find.text('Do you see it too?'), findsOneWidget);
  });

  // v2.0.18: the question opened over the camera, in front of a fire.
  for (final same in [true, false]) {
    opens('while a report is written the question waits, and is '
        '${same ? 'not asked about that fire' : 'asked after it'}', (
      tester,
    ) async {
      await launch(tester);
      await settle(tester, 30);
      expect(find.byType(MapScreen), findsOneWidget);
      ReportComposer.enter();
      for (var i = 0; i < 2; i++) {
        PushService.instance.onForeground(alert('neighborhood_alert', 'new'));
        await settle(tester, 80);
      }
      expect(rung, 2, reason: 'heard all the same');
      expect(find.byType(NeighbourAlertScreen), findsNothing);

      if (same) await ActiveReportStore.start(about('new'));
      ReportComposer.leave();
      await settle(tester, 20);
      expect(
        find.byType(NeighbourAlertScreen, skipOffstage: false),
        same ? findsNothing : findsOneWidget,
      );
    });
  }

  opens('a report the phone lost track of waits until they have answered', (
    tester,
  ) async {
    reports = [
      {
        'id': 'r2',
        'area_id': 'mine',
        'area_designation': 'Area 7',
        'area_status': 'en_route',
        'device_lat': 14.5378,
        'device_lng': 121.0014,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      },
    ];
    fires['mine'] = fire('mine', 'en_route');
    await launch(tester, tapped: alert('neighborhood_alert', 'new'));
    await settle(tester, 30);
    expect(find.text('Do you see it too?'), findsOneWidget);
    expect(find.byType(ReportStatusScreen, skipOffstage: false), findsNothing);

    back();
    await settle(tester);
    expect(find.byType(ReportStatusScreen), findsOneWidget);
    back();
    await settle(tester);
    expect(find.byType(MapScreen), findsOneWidget, reason: 'opened once');
  });

  opens('without an alert the report in progress comes up as before', (
    tester,
  ) async {
    await ActiveReportStore.start(last);
    await launch(tester);
    await settle(tester, 30);
    expect(find.byType(ReportStatusScreen), findsOneWidget);
    back();
    await settle(tester);
    expect(find.byType(MapScreen), findsOneWidget);
  });

  opens('with nobody signed in only the sign-in page opens', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await launch(tester, tapped: alert('neighborhood_alert', 'new'));
    await settle(tester, 30);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(NeighbourAlertScreen), findsNothing);
  });

  group("a coordinator's alert", () {
    setUp(
      () => account = {
        'id': 'c1',
        'role': 'sub_admin',
        'agency_type': 'fire_volunteer',
        'primary_org_id': 'o1',
        'email': mail,
      },
    );

    opens('opens the new fire over their home', (tester) async {
      slow = const Duration(seconds: 3);
      fires['new'] = fire('new', 'reported');
      await launch(tester, tapped: alert('incident_new', 'new'));
      await settle(tester, 60);
      expect(find.byType(AreaDecisionScreen), findsOneWidget);
      expect(
        find.byType(CoordinatorShell, skipOffstage: false),
        findsOneWidget,
      );
      expect(asked, contains('POST /incidents/new/seen'));
    });

    opens('opens it once, though Firebase tells twice of a tap that starts '
        'the app', (tester) async {
      fires['new'] = fire('new', 'reported');
      final tapped = alert('incident_new', 'new', id: 'told-twice');
      await launch(tester, tapped: tapped);
      PushService.instance.onOpened(tapped);
      await settle(tester, 30);
      expect(
        find.byType(AreaDecisionScreen, skipOffstage: false),
        findsOneWidget,
      );

      // Back is home; and the next alert of the same fire opens it again.
      back();
      await settle(tester);
      expect(find.byType(AreaDecisionScreen), findsNothing);
      PushService.instance.onOpened(alert('incident_new', 'new', id: 'next'));
      await settle(tester);
      expect(find.byType(AreaDecisionScreen), findsOneWidget);
    });

    // v2.0.18: a phone that had slept rang for a fire rejected a minute and a
    // half before.
    opens('one that comes late is asked about first', (tester) async {
      await launch(tester);
      await settle(tester, 30);
      int questions() => asked.where((a) => a == 'GET /areas/new').length;
      Future<int> rings(String status, {required int seconds}) async {
        fires['new'] = fire('new', status);
        final before = rung;
        PushService.instance.onForeground(
          alert('incident_new', 'new', ago: Duration(seconds: seconds)),
        );
        await settle(tester, 30);
        return rung - before;
      }

      expect(await rings('rejected', seconds: 95), 0);
      expect(find.text('Is there a fire near you?'), findsNothing);
      expect(questions(), 1);

      expect(await rings('reported', seconds: 95), 1);
      expect(find.text('Is there a fire near you?'), findsOneWidget);
      expect(questions(), 2);

      // One on time rings at once, whatever the server would say.
      expect(await rings('rejected', seconds: 5), 1);
      expect(questions(), 2);
      await settle(tester, 120);
    });

    opens('without an answer a late one rings after four seconds', (
      tester,
    ) async {
      await launch(tester);
      await settle(tester, 30);
      fires['new'] = fire('new', 'rejected');
      stuck = true;
      rung = 0;
      PushService.instance.onForeground(
        alert('incident_new', 'new', ago: const Duration(minutes: 2)),
      );
      await settle(tester, 35);
      expect(rung, 0);
      await settle(tester, 10);
      expect(rung, 1);
      await settle(tester, 120);
    });

    opens('opens one under way in LIVE, not on a page of its own', (
      tester,
    ) async {
      slow = const Duration(seconds: 3);
      fires['new'] = fire('new', 'en_route');
      await launch(tester, tapped: alert('incident_update', 'new'));
      await settle(tester, 60);
      final home = tester.state<CoordinatorShellState>(
        find.byType(CoordinatorShell),
      );
      expect(home.tab, CoordinatorTab.live);
      expect(
        find.byType(LiveIncidentScreen, skipOffstage: false),
        findsNothing,
      );
    });
  });

  test('once the app is open nothing waits', () async {
    expect(await AppStart.home, isNull);
    AppStart.begin();
    final home = AppStart.home;
    AppStart.over(const {'id': 'u1'});
    expect(await home, {'id': 'u1'});
    // Home is built again, on another sign-in say.
    AppStart.over(const {'id': 'u2'});
    expect(await AppStart.home, isNull);
  });
}
