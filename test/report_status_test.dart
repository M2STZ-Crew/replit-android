import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/api/session.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/models/active_report.dart';
import 'package:replit/screens/report_status_screen.dart';
import 'package:replit/theme.dart';

/// "09 Submitting" — "Getting you help" — followed the whole way to fire out.
/// Every step it ticks is one the server has done.
void main() {
  const me = 'm.reyes@gmail.com';

  /// An area that reads [status]; once merged, `/reports/mine` says where the
  /// report went.
  ApiClient api({
    String status = 'reported',
    int reports = 3,
    Map<String, String> areas = const {},
  }) => ApiClient(
    client: MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('/reports/mine')) {
        return http.Response(
          jsonEncode([
            {
              'id': 'r1',
              'area_id': 'a2',
              'area_designation': 'Taft Avenue corner Gil Puyat Avenue',
              'device_lat': 14.54,
              'device_lng': 121.0,
            },
          ]),
          200,
        );
      }
      final id = path.split('/').last;
      return http.Response(
        jsonEncode({
          'id': id,
          'designation': id == 'a2'
              ? 'Taft Avenue corner Gil Puyat Avenue'
              : 'Near F. Victor Street',
          'status': areas[id] ?? status,
          'report_count': reports,
          'centroid_lat': 14.54,
          'centroid_lng': 121.0,
        }),
        200,
      );
    }),
  );

  ActiveReport report() => ActiveReport(
    owner: me,
    reportId: 'r1',
    areaId: 'a1',
    designation: 'Near F. Victor Street',
    lat: 14.54,
    lng: 121.0,
    submittedAt: DateTime.now(),
    agencies: const ['fire_volunteer'],
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ActiveReportStore.reset();
    Session.instance.email = me;
  });

  /// A phone with room for every step's two lines even in the test font,
  /// which draws every letter as a square; on a shorter one they fold to
  /// leave the ring its room (screen_fit_test.dart and v1_12_61_test.dart
  /// measure it in Inter).
  // 1450 (was 1400) since v1.12.53: the step names the fire's street, longer
  // than "Area 1.2 opened".
  const roomForTheRing = Size(402, 1450);

  Future<void> pump(
    WidgetTester tester,
    ApiClient client, {
    double scale = 1,
    Size size = const Size(402, 874),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: ReportStatusScreen.of(report(), api: client),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }

  Finder scroller() => find.descendant(
    of: find.byType(SingleChildScrollView),
    matching: find.byType(Scrollable),
  );

  Future<void> see(WidgetTester tester, Finder finder) =>
      tester.scrollUntilVisible(finder, 120, scrollable: scroller().first);

  for (final scale in <double>[1.0, 1.5]) {
    testWidgets('waiting to be accepted, at ${scale}x', (tester) async {
      await pump(tester, api(), scale: scale, size: roomForTheRing);
      expect(tester.takeException(), isNull);
      expect(find.text('GETTING YOU HELP'), findsOneWidget);
      expect(find.text('60%'), findsOneWidget);
      // The stage goes under the figure from a 100 ring up (v1.12.61: the
      // steps make way for the ring, at 1.5x too).
      expect(find.text('CONFIRMING'), findsOneWidget);
      await see(tester, find.text('Waiting to be accepted'));
      expect(find.text('Now'), findsOneWidget);
      await see(tester, find.text('Fire out'));
      expect(find.text('Once responders are on scene'), findsOneWidget);
      expect(find.text('TRACK IT LIVE'), findsOneWidget);
      // One report at a time: something else is a call, not a second report.
      expect(find.text('Something else? Call a hotline'), findsOneWidget);
      expect(find.textContaining('different emergency'), findsNothing);
      expect(find.text('DONE'), findsNothing, reason: 'nothing is over yet');
    });
  }

  testWidgets('the first report opens its own area', (tester) async {
    await pump(tester, api(reports: 1), size: roomForTheRing);
    expect(find.text('New incident: Near F. Victor Street'), findsOneWidget);
    expect(find.text('A new incident — the first report here'), findsOneWidget);
  });

  testWidgets('accepted, and nobody has left yet: it is being checked', (
    tester,
  ) async {
    await pump(tester, api(status: 'verified'), size: roomForTheRing);
    await tester.pump(const Duration(milliseconds: 1200));
    expect(find.text('70%'), findsOneWidget);
    expect(find.text('ACKNOWLEDGED'), findsOneWidget);
    await see(tester, find.text('Accepted'));
    expect(
      find.text('A responding organization is checking it'),
      findsOneWidget,
    );
    expect(
      find.text('Responders are on the way'),
      findsNothing,
      reason: 'no one may wait for a truck that was never sent',
    );
  });

  testWidgets('accepted, and a crew has left: responders are on the way', (
    tester,
  ) async {
    await pump(tester, api(status: 'en_route'), size: roomForTheRing);
    // It counts up to there (v2.0.9).
    await tester.pump(const Duration(milliseconds: 1200));
    expect(find.text('80%'), findsOneWidget);
    expect(find.text('ON THE WAY'), findsOneWidget);
    await see(tester, find.text('Accepted'));
    expect(find.text('Responders are on the way'), findsOneWidget);
    expect(find.textContaining('is checking it'), findsNothing);
  });

  // v2.0.16: "PINAPADALHAN KA NG TULONG", help is being sent to you, stood
  // over every report from the moment it was sent.
  testWidgets('in Tagalog too, no help is promised before a crew leaves', (
    tester,
  ) async {
    LanguageChoice.current.value = AppLanguage.tl;
    addTearDown(() => LanguageChoice.current.value = AppLanguage.en);
    final sending = find.textContaining(
      RegExp('pinapadal|papunta', caseSensitive: false),
    );
    final areas = {'a1': 'reported'};
    await pump(tester, api(areas: areas), size: roomForTheRing);
    expect(find.text('IKINUKUHA KA NG TULONG'), findsOneWidget);
    expect(sending, findsNothing);

    areas['a1'] = 'verified';
    await tester.pump(const Duration(seconds: 15));
    await tester.pump(const Duration(milliseconds: 1200));
    expect(find.text('Sinusuri na ito ng isang organisasyon'), findsOneWidget);
    expect(sending, findsNothing);

    areas['a1'] = 'en_route';
    await tester.pump(const Duration(seconds: 15));
    await tester.pump(const Duration(milliseconds: 1200));
    expect(find.text('Papunta na ang mga responder'), findsOneWidget);
  });

  testWidgets('while the page is open, it says so once a crew leaves', (
    tester,
  ) async {
    final areas = {'a1': 'verified'};
    await pump(tester, api(areas: areas), size: roomForTheRing);
    expect(
      find.text('A responding organization is checking it'),
      findsOneWidget,
    );

    areas['a1'] = 'en_route';
    await tester.pump(const Duration(seconds: 15));
    await tester.pump(const Duration(milliseconds: 1200));
    expect(find.text('Responders are on the way'), findsOneWidget);
    expect(find.textContaining('is checking it'), findsNothing);
  });

  testWidgets('on scene: fire out is the open step', (tester) async {
    await pump(tester, api(status: 'arrived'), size: roomForTheRing);
    expect(find.text('ON SCENE'), findsOneWidget);
    await see(tester, find.text('Responders are working on it'));
    expect(find.text('Responders reached the scene'), findsOneWidget);
  });

  for (final status in ['fire_out', 'post_incident_report', 'closed']) {
    testWidgets('$status reads as done and fire out', (tester) async {
      await pump(tester, api(status: status));
      expect(find.text('FIRE OUT'), findsWidgets);
      expect(find.text('REPORT DONE'), findsOneWidget);
      expect(
        find.textContaining('Responders put the fire out'),
        findsOneWidget,
      );
      await see(tester, find.text('Your report is done'));
      expect(find.text('DONE'), findsOneWidget);
      expect(find.text('TRACK IT LIVE'), findsNothing);
    });
  }

  testWidgets('Done lets go of the report', (tester) async {
    await ActiveReportStore.start(report());
    await pump(tester, api(status: 'fire_out'));
    expect(ActiveReportStore.mine, isNotNull);

    await tester.tap(find.text('DONE'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(ActiveReportStore.mine, isNull);
    final saved = (await SharedPreferences.getInstance()).getString(
      'active_report_v1',
    );
    expect(saved, isNull, reason: 'a relaunch should not bring it back');
  });

  testWidgets('a rejected report says so and offers no tracking', (
    tester,
  ) async {
    await pump(tester, api(status: 'rejected'));
    expect(find.text('NOT CONFIRMED'), findsOneWidget);
    expect(find.text('Not confirmed'), findsOneWidget);
    expect(find.text('TRACK IT LIVE'), findsNothing);
    expect(find.text('DONE'), findsOneWidget);
    expect(find.text('Fire out'), findsNothing);
  });

  testWidgets('Track it live does not offer help already added', (
    tester,
  ) async {
    await ActiveReportStore.start(report());
    // Medical was added on an earlier visit to Live tracking.
    await ActiveReportStore.addAgencies('a1', const ['medical']);
    await pump(tester, api());

    await see(tester, find.text('TRACK IT LIVE'));
    await tester.tap(find.text('TRACK IT LIVE'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.scrollUntilVisible(
      find.text('CHOOSE WHO TO ADD'),
      200,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('MEDICAL SUPPORT'), findsNothing);
    expect(find.text('FIRE DEPARTMENT'), findsNothing);
    expect(find.text('POLICE DEPARTMENT'), findsOneWidget);
  });

  testWidgets('a merged area is followed to where the report went', (
    tester,
  ) async {
    await ActiveReportStore.start(report());
    await pump(tester, api(areas: {'a1': 'merged', 'a2': 'en_route'}));
    await tester.pump(const Duration(milliseconds: 50));

    expect(
      find.text('Matched to the fire at Taft Avenue corner Gil Puyat Avenue'),
      findsOneWidget,
    );
    expect(find.text('Responders are on the way'), findsOneWidget);
    expect(
      ActiveReportStore.mine?.areaId,
      'a2',
      reason: 'a relaunch should follow it to the new area too',
    );
  });
}
