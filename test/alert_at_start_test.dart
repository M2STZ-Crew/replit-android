import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'package:replit/updates/app_updates.dart';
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

  http.Client server() => MockClient((req) async {
    final path = req.url.path;
    asked.add('${req.method} $path');
    if (req.headers['Authorization'] != 'Bearer token') {
      return http.Response('{"message": "Sign in"}', 401);
    }
    if (path == '/auth/me') await Future<void>.delayed(slow);
    final id = path.split('/').last;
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

  /// Their report of an earlier fire, which they never closed with Done.
  final last = ActiveReport(
    owner: mail,
    reportId: 'r1',
    areaId: 'last',
    designation: 'Area 1.2',
    lat: 14.5378,
    lng: 121.0014,
    submittedAt: DateTime.now().subtract(const Duration(hours: 1)),
    agencies: const ['fire_volunteer'],
  );

  RemoteMessage alert(String type, String area, {String? id}) => RemoteMessage(
    messageId: id,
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
      'lit_tutorial_seen_v1.$mail': true,
    });
    GeolocatorPlatform.instance = FakeGeo()
      ..fresh = (Completer<Position>()..complete(fix(14.5378, 121.0014)));
    SosLocation.instance.reset();
    ApiCache.instance.reset();
    ActiveReportStore.reset();
    asked = [];
    slow = Duration.zero;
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
      vibrate: (_) {},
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

  testWidgets('"downloaded" opens Check for updates over home, not the '
      'splash', (tester) async {
    const channel = MethodChannel('replit/updates');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'takeOpen' ? 'updates' : null,
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    var opened = 0;
    final before = AppUpdates.onOpenRequested;
    AppUpdates.onOpenRequested = () => opened++;
    addTearDown(() => AppUpdates.onOpenRequested = before);

    AppStart.begin();
    unawaited(AppUpdates.listenForOpen());
    await tester.pump(const Duration(seconds: 10));
    expect(opened, 0);
    AppStart.over(const {'role': 'general_user'});
    await tester.pump();
    expect(opened, 1);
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
