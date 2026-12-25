import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/api/session.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/location/responder_tracker.dart';
import 'package:replit/models/active_report.dart';
import 'package:replit/screens/coordinator/coordinator_shell.dart';
import 'package:replit/screens/profile_screen.dart';
import 'package:replit/screens/report_status_screen.dart';
import 'package:replit/screens/responder/responder_incident_screen.dart';
import 'package:replit/screens/responder/responder_shell.dart';
import 'package:replit/screens/subadmin/report_sent_screen.dart';
import 'package:replit/store_build.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/rate_replit.dart';

/// A phone with location off.
class _OffGeo extends GeolocatorPlatform {
  @override
  Future<bool> isLocationServiceEnabled() async => false;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.denied;
}

/// Reviews on Google Play (v2.0.4): a row in every Profile, and a sheet when
/// a citizen's report has ended and when a crew's fire is out.
void main() {
  const sheet = 'Your review helps others find it.';
  final now = DateTime.now().toUtc();
  String ago(int minutes) =>
      now.subtract(Duration(minutes: minutes)).toIso8601String();

  /// The one fire there is, and whether another waits for a unit.
  late String status;
  late bool another;
  late int opened;

  /// Whether the sheet came.
  var asked = false;

  Map<String, dynamic> area(String id, String status) => {
    'id': id,
    'designation': 'Near Example Street',
    'status': status,
    'centroid_lat': 14.5378,
    'centroid_lng': 121.0014,
    'report_count': 1,
    'reported_at': ago(40),
    'verified_at': ago(38),
    'arrived_at': ago(20),
    'resolved_at': ago(5),
    'requested_agencies': ['fire_volunteer'],
    'accepted_agencies': ['fire_volunteer'],
  };

  ApiClient api() => ApiClient(
    client: MockClient((req) async {
      final path = req.url.path;
      http.Response json(Object body) => http.Response(jsonEncode(body), 200);
      if (path == '/incidents') {
        return json([if (another) area('a2', 'reported')]);
      }
      if (path.endsWith('/dispatches')) {
        return json([
          {'id': 'd1', 'responder_id': 'me', 'status': 'completed'},
        ]);
      }
      if (path == '/incidents/a1' || path == '/areas/a1') {
        return json(area('a1', status));
      }
      if (path.endsWith('/ciar')) {
        return http.Response('{"detail":"Not Found"}', 404);
      }
      return json([]);
    }),
  );

  setUp(() {
    status = 'fire_out';
    another = false;
    opened = 0;
    StoreBuild.playOverride = true;
    RateRepLiT.openOverride = () async {
      opened++;
      return true;
    };
    SharedPreferences.setMockInitialValues({});
    GeolocatorPlatform.instance = _OffGeo();
    PlaceNames.clear();
    PlaceNames.lookUp = (_, _) async => PlaceName.none;
    ActiveReportStore.reset();
    Session.instance.email = 'm.reyes@example.com';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => Directory.systemTemp.path,
        );
  });

  tearDown(() async {
    StoreBuild.playOverride = null;
    RateRepLiT.openOverride = null;
    await ResponderTracker.instance.stop();
  });

  /// A second: longer than a page takes to leave.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: home));
    await settle(tester);
  }

  /// Takes the screen down so its polls stop before the test ends.
  Future<void> done(WidgetTester tester) async {
    await ResponderTracker.instance.stop();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  group('the sheet', () {
    Widget opener() => Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => RateRepLiT.ask(context),
          child: const Text('ask'),
        ),
      ),
    );

    Future<void> ask(WidgetTester tester) async {
      await tester.tap(find.text('ask'));
      await settle(tester);
    }

    testWidgets('Not now lets it rest 90 days', (tester) async {
      await pump(tester, opener());
      await ask(tester);
      expect(find.text('Rate RepLiT'), findsOneWidget);
      expect(find.text(sheet), findsOneWidget);
      await tester.tap(find.text('NOT NOW'));
      await settle(tester);
      expect(find.text(sheet), findsNothing);
      expect(opened, 0);
      await ask(tester);
      expect(find.text(sheet), findsNothing, reason: 'it was asked today');

      final prefs = await SharedPreferences.getInstance();
      Future<void> askedDaysAgo(int days) => prefs.setString(
        'rate.asked_at',
        DateTime.now().subtract(Duration(days: days)).toIso8601String(),
      );
      await askedDaysAgo(89);
      await ask(tester);
      expect(find.text(sheet), findsNothing);
      await askedDaysAgo(91);
      await ask(tester);
      expect(find.text(sheet), findsOneWidget);
    });

    testWidgets('once Google Play was opened, it never comes back', (
      tester,
    ) async {
      await pump(tester, opener());
      await ask(tester);
      await tester.tap(find.text('OPEN GOOGLE PLAY'));
      await settle(tester);
      expect(opened, 1);
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('rate.asked_at');
      await ask(tester);
      expect(find.text(sheet), findsNothing);
    });

    testWidgets('a phone that cannot open Google Play is told so', (
      tester,
    ) async {
      RateRepLiT.openOverride = () async => false;
      await pump(tester, opener());
      await ask(tester);
      await tester.tap(find.text('OPEN GOOGLE PLAY'));
      await settle(tester);
      expect(
        find.text('Couldn\'t reach Google Play. Try again in a little while.'),
        findsOneWidget,
      );
      await done(tester);
      await tester.pump(const Duration(seconds: 12));
    });

    testWidgets('the copy from the APK page never asks', (tester) async {
      StoreBuild.playOverride = false;
      await pump(tester, opener());
      await ask(tester);
      expect(find.text(sheet), findsNothing);
    });
  });

  group('in every Profile', () {
    const staff = {
      'id': 'me',
      'agency_type': 'fire_volunteer',
      'organization_name': 'Example Fire Volunteers',
      'full_name': 'R. Alonzo',
    };
    final profiles = <String, Widget Function()>{
      'a citizen': () => ProfileScreen(api: api()),
      'a coordinator': () => CoordinatorShell(
        me: const {...staff, 'role': 'sub_admin'},
        api: api(),
        startOn: CoordinatorTab.profile,
      ),
      'a responder': () => ResponderShell(
        me: const {...staff, 'role': 'response_team'},
        api: api(),
        startOn: ResponderTab.profile,
      ),
    };
    for (final MapEntry(key: who, value: screen) in profiles.entries) {
      testWidgets('$who opens Google Play from there', (tester) async {
        await pump(tester, screen());
        final row = find.widgetWithText(RateRow, 'Rate RepLiT');
        await tester.scrollUntilVisible(
          row,
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('Opens Google Play'), findsOneWidget);
        await tester.ensureVisible(row);
        await settle(tester);
        await tester.tap(row);
        await settle(tester);
        expect(opened, 1);
        await done(tester);
      });
    }

    testWidgets('not in the copy from the APK page', (tester) async {
      StoreBuild.playOverride = false;
      await pump(tester, ProfileScreen(api: api()));
      await tester.scrollUntilVisible(
        find.text('Terms'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.byType(RateRow, skipOffstage: false), findsNothing);
      await done(tester);
    });
  });

  // However it ended: Google allows no asking only the happy ones.
  for (final how in ['fire_out', 'rejected', 'declined']) {
    testWidgets('a citizen whose report ended ($how) is asked on Done', (
      tester,
    ) async {
      status = how;
      final report = ActiveReport(
        owner: 'm.reyes@example.com',
        reportId: 'r1',
        areaId: 'a1',
        designation: 'Near Example Street',
        lat: 14.5378,
        lng: 121.0014,
        submittedAt: DateTime.now(),
        agencies: const ['fire_volunteer'],
      );
      await ActiveReportStore.start(report);
      await pump(tester, ReportStatusScreen.of(report, api: api()));
      expect(find.text(sheet), findsNothing);
      await tester.tap(find.text('DONE'));
      await settle(tester);
      expect(find.text(sheet), findsOneWidget);
      expect(ActiveReportStore.mine, isNull);
      await tester.tap(find.text('NOT NOW'));
      await settle(tester);
      expect(find.byType(ReportStatusScreen), findsNothing);
      await done(tester);
    });
  }

  group('a responder stood down', () {
    Future<void> backToDuty(WidgetTester tester) async {
      var back = 0;
      await pump(
        tester,
        ResponderIncidentScreen(
          incidentId: 'a1',
          myId: 'me',
          agency: 'fire_volunteer',
          unit: 'Tanker 1',
          api: api(),
          tracker: ResponderTracker.instance,
          onBackToDuty: () => back++,
          moreWaiting: () => another,
        ),
      );
      await tester.scrollUntilVisible(find.text('BACK TO DUTY'), 200);
      await tester.tap(find.text('BACK TO DUTY'));
      await settle(tester);
      if (find.text(sheet).evaluate().isNotEmpty) {
        expect(back, 0);
        await tester.tap(find.text('NOT NOW'));
        await settle(tester);
        expect(back, 1);
        asked = true;
      } else {
        expect(back, 1);
        asked = false;
      }
      await done(tester);
    }

    testWidgets('is asked once the fire is out', (tester) async {
      await backToDuty(tester);
      expect(asked, isTrue);
    });

    testWidgets('is not asked while another fire waits', (tester) async {
      another = true;
      await backToDuty(tester);
      expect(asked, isFalse);
    });

    testWidgets('is not asked where there was no fire', (tester) async {
      status = 'declined';
      await backToDuty(tester);
      expect(asked, isFalse);
    });
  });

  group('a coordinator whose report is sent', () {
    Future<void> send(WidgetTester tester) async {
      await pump(
        tester,
        CoordinatorShell(
          me: const {
            'id': 'me',
            'role': 'sub_admin',
            'agency_type': 'fire_volunteer',
            'organization_name': 'Example Fire Volunteers',
            'full_name': 'R. Alonzo',
          },
          api: api(),
        ),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .push(
            MaterialPageRoute<void>(
              builder: (_) => ReportSentScreen(
                areaId: 'a1',
                designation: 'Near Example Street',
                report: const {'area_status': 'post_incident_report'},
                api: api(),
              ),
            ),
          );
      await settle(tester);
      await tester.tap(find.text('BACK TO QUEUE'));
      await settle(tester);
    }

    testWidgets('is asked, then is back at the Queue', (tester) async {
      await send(tester);
      expect(find.text(sheet), findsOneWidget);
      await tester.tap(find.text('NOT NOW'));
      await settle(tester);
      expect(find.byType(ReportSentScreen), findsNothing);
      expect(find.byType(CoordinatorShell), findsOneWidget);
      await done(tester);
    });

    testWidgets('is not asked while a fire waits in the Queue', (tester) async {
      another = true;
      await send(tester);
      expect(find.text(sheet), findsNothing);
      expect(find.byType(ReportSentScreen), findsNothing);
      await done(tester);
    });
  });
}
