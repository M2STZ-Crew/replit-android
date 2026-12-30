import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/models/area_view.dart';
import 'package:replit/screens/area_detail_screen.dart';
import 'package:replit/theme.dart';

/// "06 Area detail": the confidence bars say what the server computed, and
/// "I see it too" is offered only where the report would actually join.
void main() {
  // The server's own terms (clustering.py): N = 3/10, S = 1 − 84/300, V = .42.
  Map<String, dynamic> area({String status = 'en_route'}) => {
    'id': 'a1',
    'designation': 'Area 1.2',
    'status': status,
    'centroid_lat': 14.5414,
    'centroid_lng': 121.0014,
    'report_count': 3,
    'confidence_score': 0.462,
    'confidence_band': 'medium',
    'n_score': 0.3,
    's_score': 0.72,
    'v_score': 0.42,
    'reports': [],
  };

  // ~30 m from the centre: inside the 50 m a report can join from. (The
  // frame shows the button at "400 m away"; from there a report would open a
  // separate incident, so the screen does not offer it.)
  const here30m = LatLng(14.54113, 121.0014);
  const here2km = LatLng(14.5234, 121.0014);

  ApiClient api({String status = 'en_route', bool mine = false}) => ApiClient(
    client: MockClient((req) async {
      if (req.url.path.endsWith('/reports/mine')) {
        return http.Response(
          jsonEncode([
            if (mine) {'id': 'r9', 'area_id': 'a1'},
          ]),
          200,
        );
      }
      return http.Response(jsonEncode(area(status: status)), 200);
    }),
  );

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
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
            child: child,
          ),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  for (final scale in <double>[1.0, 1.5]) {
    testWidgets(
      'reads the confidence as the server computed it, at ${scale}x',
      (tester) async {
        await pump(
          tester,
          AreaDetailScreen(areaId: 'a1', here: here30m, api: api()),
          scale: scale,
        );
        expect(tester.takeException(), isNull);

        expect(find.text('AREA 1.2'), findsOneWidget);
        expect(find.text('INCIDENT'), findsOneWidget, reason: 'no geocoder');
        expect(find.text('3 REPORTS'), findsOneWidget);
        // ~30 m on the WGS84 ellipsoid.
        expect(find.textContaining(RegExp(r'^[23]\d M AWAY$')), findsOneWidget);
        expect(find.text('MEDIUM'), findsOneWidget);
        expect(find.text('3 of 10 reports'), findsOneWidget);
        expect(find.text('Spread 14 m'), findsOneWidget);
        expect(find.text('Reporters average 42%'), findsOneWidget);
        // The status chip and the progress line both name it.
        expect(find.text('ON THE WAY'), findsNWidgets(2));
        expect(find.text('I SEE IT TOO — ADD MY REPORT'), findsOneWidget);
      },
    );
  }

  testWidgets('a fire without a place in its name: the phone says the street', (
    tester,
  ) async {
    final real = PlaceNames.lookUp;
    addTearDown(() {
      PlaceNames.lookUp = real;
      PlaceNames.clear();
    });
    PlaceNames.clear();
    PlaceNames.lookUp = (_, _) async =>
        const PlaceName(street: 'Taft Avenue', place: 'Barangay 76, Pasay');
    await pump(
      tester,
      AreaDetailScreen(areaId: 'a1', here: here30m, api: api()),
    );
    expect(find.text('TAFT AVENUE'), findsOneWidget);
    expect(find.text('Barangay 76, Pasay'), findsOneWidget);
  });

  testWidgets('from 2 km away it explains instead of offering', (tester) async {
    await pump(
      tester,
      AreaDetailScreen(areaId: 'a1', here: here2km, api: api()),
    );
    expect(find.text('I SEE IT TOO — ADD MY REPORT'), findsNothing);
    expect(find.textContaining('within 50 m'), findsOneWidget);
  });

  testWidgets('your own area offers to follow it, not to report again', (
    tester,
  ) async {
    await pump(
      tester,
      AreaDetailScreen(areaId: 'a1', here: here30m, api: api(mine: true)),
    );
    expect(find.text('I SEE IT TOO — ADD MY REPORT'), findsNothing);
    expect(find.text('YOU REPORTED THIS — FOLLOW IT'), findsOneWidget);
  });

  testWidgets('once it is over there is nothing to add', (tester) async {
    await pump(
      tester,
      AreaDetailScreen(
        areaId: 'a1',
        here: here30m,
        api: api(status: 'post_incident_report'),
      ),
    );
    // A crew's Post-Incident Report is internal: residents see "resolved".
    // The fact, the progress and the alarm status banner (v1.12.60).
    expect(find.text('FIRE OUT'), findsNWidgets(3));
    expect(find.text('I SEE IT TOO — ADD MY REPORT'), findsNothing);
  });

  group('Figma CIT-22: "Fire looks out?" on scene (backend v1.12.55)', () {
    final arrivedAt = DateTime.utc(2026, 12, 16, 13, 49);
    final votedAt = DateTime.utc(2026, 12, 16, 14, 2);

    /// Responders on scene at a structural fire, with a server that has the
    /// vote. [votes] is how many nearby said so in the window; voting adds
    /// one.
    ApiClient onScene({
      bool voted = false,
      int votes = 0,
      List<Map<String, dynamic>>? posted,
      String? refuse,
      bool oldServer = false,
    }) {
      var hasVoted = voted;
      var count = votes;
      return ApiClient(
        client: MockClient((req) async {
          final p = req.url.path;
          if (p.endsWith('/reports/mine')) return http.Response('[]', 200);
          if (p.endsWith('/fire-out-vote')) {
            if (oldServer) {
              return http.Response(jsonEncode({'detail': 'Not Found'}), 404);
            }
            if (req.method == 'POST') {
              posted?.add(jsonDecode(req.body) as Map<String, dynamic>);
              if (refuse != null) {
                return http.Response(
                  jsonEncode({'error': refuse, 'message': refuse}),
                  refuse == 'not_on_scene' ? 409 : 403,
                );
              }
              hasVoted = true;
              count += 1;
            }
            return http.Response(
              jsonEncode({
                'open': true,
                'voted_at': hasVoted ? votedAt.toIso8601String() : null,
                'votes': count,
                'window_minutes': 10,
                'radius_m': 100,
                'arrived_at': arrivedAt.toIso8601String(),
              }),
              200,
            );
          }
          return http.Response(
            jsonEncode({...area(status: 'arrived'), 'fire_type': 'structural'}),
            200,
          );
        }),
      );
    }

    String clock(DateTime utc) => clockText(utc.toLocal());

    testWidgets('within 100 m it asks, instead of the usual page', (
      tester,
    ) async {
      await pump(
        tester,
        AreaDetailScreen(areaId: 'a1', here: here30m, api: onScene()),
      );
      expect(tester.takeException(), isNull);
      expect(find.textContaining('· ON SCENE'), findsOneWidget);
      expect(find.text('RESPONDERS ARE ON SCENE'), findsOneWidget);
      expect(
        find.text('Arrived ${clock(arrivedAt)} · fire type: Structural'),
        findsOneWidget,
      );
      expect(find.text('Read fire safety guides'), findsOneWidget);
      expect(
        find.text(
          'Only tap if you can see the fire is out. The Captain still decides.',
        ),
        findsOneWidget,
      );
      expect(find.text('FIRE LOOKS OUT'), findsOneWidget);
      // Not the usual page's parts.
      expect(find.text('I SEE IT TOO — ADD MY REPORT'), findsNothing);
      expect(find.text('Spatial agreement'), findsNothing);
    });

    testWidgets('it sends where the phone is, then thanks them (CIT-22B)', (
      tester,
    ) async {
      final posted = <Map<String, dynamic>>[];
      await pump(
        tester,
        AreaDetailScreen(
          areaId: 'a1',
          here: here30m,
          api: onScene(votes: 2, posted: posted),
        ),
      );
      await tester.tap(find.text('FIRE LOOKS OUT'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(posted, hasLength(1));
      expect(posted.single['lat'], here30m.latitude);
      expect(posted.single['lng'], here30m.longitude);

      expect(find.text('Sent ${clock(votedAt)} — thank you'), findsOneWidget);
      expect(
        find.text(
          '3 citizens nearby say the fire looks out. The Captain marks fire '
          'out once it is confirmed on scene.',
        ),
        findsOneWidget,
      );
      expect(find.text('BACK TO MAP'), findsOneWidget);
      expect(find.text('FIRE LOOKS OUT'), findsNothing);
      expect(find.text('Read fire safety guides'), findsNothing);
    });

    testWidgets('a vote already sent shows the thanks from the start', (
      tester,
    ) async {
      await pump(
        tester,
        AreaDetailScreen(
          areaId: 'a1',
          here: here2km,
          api: onScene(voted: true, votes: 1),
        ),
      );
      expect(find.byKey(const ValueKey('fire-out-vote-sent')), findsOneWidget);
      expect(
        find.textContaining('1 citizen nearby says the fire looks out.'),
        findsOneWidget,
      );
    });

    testWidgets('from 2 km away it is not offered', (tester) async {
      await pump(
        tester,
        AreaDetailScreen(areaId: 'a1', here: here2km, api: onScene()),
      );
      expect(find.text('FIRE LOOKS OUT'), findsNothing);
      expect(find.text('RESPONDERS ARE ON SCENE'), findsNothing);
      // The usual page, with its status.
      expect(find.text('ON SCENE'), findsWidgets);
    });

    testWidgets('a server before v1.12.55 shows the usual page', (
      tester,
    ) async {
      await pump(
        tester,
        AreaDetailScreen(
          areaId: 'a1',
          here: here30m,
          api: onScene(oldServer: true),
        ),
      );
      expect(find.text('FIRE LOOKS OUT'), findsNothing);
      expect(find.text('I SEE IT TOO — ADD MY REPORT'), findsOneWidget);
    });

    testWidgets('a refusal says why and keeps the button', (tester) async {
      await pump(
        tester,
        AreaDetailScreen(
          areaId: 'a1',
          here: here30m,
          api: onScene(refuse: 'too_far'),
        ),
      );
      await tester.tap(find.text('FIRE LOOKS OUT'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(
        find.text(
          'You are more than 100 m from the fire, so your vote was not sent.',
        ),
        findsOneWidget,
      );
      expect(find.text('FIRE LOOKS OUT'), findsOneWidget);
    });
  });
}
