import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/api/session.dart';
import 'package:replit/models/active_report.dart';
import 'package:replit/screens/live_update_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/map_marker.dart';

/// "10 Live tracking": the resident's own incident, followed live.
void main() {
  /// What the server has on the resident's own report in this area.
  var asked = <String>['fire_volunteer'];
  final added = <List<String>>[];

  ApiClient api({String status = 'en_route', int reports = 3}) => ApiClient(
    client: MockClient((req) async {
      if (req.url.path.endsWith('/reports/mine')) {
        return http.Response(
          jsonEncode([
            {'id': 'r1', 'area_id': 'a1', 'selected_agencies': asked},
            {
              'id': 'r0',
              'area_id': 'a0',
              'selected_agencies': ['police'],
            },
          ]),
          200,
        );
      }
      if (req.url.path.endsWith('/request-agencies')) {
        final more = [
          for (final a in (jsonDecode(req.body)['agencies'] as List)) '$a',
        ];
        added.add(more);
        asked = {...asked, ...more}.toList();
        return http.Response(
          jsonEncode({'area_id': 'a1', 'agencies': asked, 'message': 'ok'}),
          200,
        );
      }
      if (req.url.path.endsWith('/map/evacuation-sites')) {
        return http.Response(
          jsonEncode([
            {
              'id': 's1',
              'name': 'Pasay Sports Complex',
              'latitude': 14.5390,
              'longitude': 121.0030,
              'is_active': true,
            },
          ]),
          200,
        );
      }
      return http.Response(
        jsonEncode({
          'id': 'a1',
          'designation': 'Area 1.2',
          'status': status,
          'report_count': reports,
          'centroid_lat': 14.5380,
          'centroid_lng': 121.0016,
          'reported_at': DateTime.now()
              .subtract(const Duration(minutes: 4))
              .toUtc()
              .toIso8601String(),
        }),
        200,
      );
    }),
  );

  setUp(() {
    asked = ['fire_volunteer'];
    added.clear();
    SharedPreferences.setMockInitialValues({});
    ActiveReportStore.reset();
    Session.instance.email = 'm.reyes@gmail.com';
  });

  Future<void> pump(
    WidgetTester tester,
    ApiClient client, {
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(402, 874);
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
            child: LiveUpdateScreen(
              areaId: 'a1',
              lat: 14.5378,
              lng: 121.0014,
              alreadySelected: const ['fire_volunteer'],
              api: client,
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  for (final scale in <double>[1.0, 1.5]) {
    testWidgets('a live report, at ${scale}x', (tester) async {
      await pump(tester, api(), scale: scale);
      expect(tester.takeException(), isNull);

      expect(find.text('YOUR REPORT IS LIVE'), findsOneWidget);
      expect(find.text('Area 1.2'), findsOneWidget);
      expect(
        find.text('ON THE WAY'),
        findsNWidgets(2),
      ); // the status, and the rail's step (Figma CIT-09)
      expect(find.text('Reported 4 min ago'), findsOneWidget);
      // Under the alarm status since v1.12.60: scrolled to at a large type.
      await tester.scrollUntilVisible(
        find.text('What happens next'),
        80,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('What happens next'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Seen by 2 nearby citizens'),
        80,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Seen by 2 nearby citizens'), findsOneWidget);
      // Below the fold at a large font scale; the sheet scrolls to it.
      await tester.scrollUntilVisible(
        find.text('Pasay Sports Complex'),
        150,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Pasay Sports Complex'), findsOneWidget);
      // No endpoint lets a resident call off a response, so no button does.
      expect(find.textContaining('STAND DOWN'), findsNothing);
    });
  }

  // Figma CIT-09: before any truck moves there is nothing else to frame, and
  // the fire was left under the sheet (v2.0.2).
  testWidgets('the fire opens between the banner and the sheet', (
    tester,
  ) async {
    await pump(tester, api());
    final fire = find.byWidgetPredicate(
      (w) => w is MapMarker && w.kind == MapMarkerKind.incident,
    );
    final banner = tester.getRect(find.text('YOUR REPORT IS LIVE'));
    final sheet = tester.getRect(find.text('STATUS'));
    // Over the dot of where it was reported, which with one report is the
    // same place.
    expect(
      tester.widget<MarkerLayer>(find.byType(MarkerLayer).first).markers.last,
      isA<Marker>().having((m) => m.child, 'child', isA<MapMarker>()),
    );
    expect(tester.getRect(fire).top, greaterThan(banner.bottom));
    expect(tester.getRect(fire).bottom, lessThan(sheet.top - 24));
  });

  testWidgets('more help lists only what was not asked for', (tester) async {
    await pump(tester, api());
    await tester.scrollUntilVisible(
      find.text('CHOOSE WHO TO ADD'),
      200,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('NEED MORE HELP?'), findsOneWidget);
    expect(find.text('FIRE DEPARTMENT'), findsNothing, reason: 'already asked');
    expect(find.text('MEDICAL SUPPORT'), findsOneWidget);
  });

  Finder sheet() => find.descendant(
    of: find.byType(ListView),
    matching: find.byType(Scrollable),
  );

  testWidgets('help added on an earlier visit is not offered again', (
    tester,
  ) async {
    // Added last time; this visit was only told about the SOS choice.
    asked = ['fire_volunteer', 'medical'];
    await pump(tester, api());
    await tester.scrollUntilVisible(
      find.text('CHOOSE WHO TO ADD'),
      200,
      scrollable: sheet(),
    );
    expect(find.text('MEDICAL SUPPORT'), findsNothing);
    expect(find.text('FIRE DEPARTMENT'), findsNothing);
    expect(
      find.text('POLICE DEPARTMENT'),
      findsOneWidget,
      reason: 'police was asked for on a different incident',
    );
  });

  testWidgets('adding help takes it off the list and remembers it', (
    tester,
  ) async {
    await ActiveReportStore.start(
      ActiveReport(
        owner: 'm.reyes@gmail.com',
        reportId: 'r1',
        areaId: 'a1',
        lat: 14.5378,
        lng: 121.0014,
        submittedAt: DateTime.now(),
        agencies: const ['fire_volunteer'],
      ),
    );
    await pump(tester, api());
    await tester.scrollUntilVisible(
      find.text('CHOOSE WHO TO ADD'),
      200,
      scrollable: sheet(),
    );
    await tester.tap(find.text('MEDICAL SUPPORT'));
    await tester.pump();
    await tester.tap(find.text('ADD MORE HELP'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(added, [
      ['medical'],
    ]);
    expect(find.text('MEDICAL SUPPORT'), findsNothing);
    expect(
      ActiveReportStore.mine?.agencies,
      containsAll(['fire_volunteer', 'medical']),
      reason: 'the next Track it live starts from this',
    );
  });

  // v2.0.17 (backend v1.12.74): the only crew can't come, so the stations are
  // alerted again. The page went on saying "On the way".
  testWidgets('a crew that can\'t come after all: no longer "On the way"', (
    tester,
  ) async {
    var status = 'en_route';
    final late = <Completer<http.Response>>[];
    var holding = false;
    http.Response area(String status) => http.Response(
      jsonEncode({
        'id': 'a1',
        'designation': 'Area 1.2',
        'status': status,
        'report_count': 1,
        'centroid_lat': 14.5380,
        'centroid_lng': 121.0016,
      }),
      200,
    );
    await pump(
      tester,
      ApiClient(
        client: MockClient((req) async {
          if (req.url.path != '/areas/a1') return http.Response('[]', 200);
          if (!holding) return area(status);
          late.add(Completer());
          return late.last.future;
        }),
      ),
    );
    Future<void> wait(int seconds) async {
      for (var i = 0; i < seconds; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
    }

    expect(find.text('ON THE WAY'), findsWidgets);
    status = 'verified';
    await wait(13);
    expect(find.text('ON THE WAY'), findsNothing);

    // Two reads on their way at once: the older one lands last.
    holding = true;
    await wait(24);
    expect(late, hasLength(2));
    late[1].complete(area('en_route'));
    await wait(1);
    expect(find.text('ON THE WAY'), findsNWidgets(2));
    late[0].complete(area('verified'));
    await wait(1);
    expect(find.text('ON THE WAY'), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(ApiClient.answerLimit);
  });

  testWidgets('once the fire is out it says so and stops offering help', (
    tester,
  ) async {
    await pump(tester, api(status: 'post_incident_report'));
    expect(find.text('YOUR REPORT IS CLOSED'), findsOneWidget);
    expect(find.text('NEED MORE HELP?'), findsNothing);
  });
}
