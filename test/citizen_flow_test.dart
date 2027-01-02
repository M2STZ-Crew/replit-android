import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/diagnostics/report_timing.dart';
import 'package:replit/location/sos_location.dart';
import 'package:replit/screens/neighbour_alert_screen.dart';
import 'package:replit/screens/sos_report_screen.dart';
import 'package:replit/theme.dart';

/// The citizen reporting flow after Meeting 12 (Master Context v10 §6): the GPS
/// fix starts with the SOS hold and runs alongside the photo and the agency
/// choice, the send waits for it only if it must, and every report logs where
/// its seconds went.

/// Stands in for the phone's location services.
class FakeGeo extends GeolocatorPlatform {
  bool serviceOn = true;
  LocationPermission permission = LocationPermission.whileInUse;
  Position? lastKnown;
  Completer<Position>? fresh;
  int freshCalls = 0;
  int permissionRequests = 0;

  @override
  Future<bool> isLocationServiceEnabled() async => serviceOn;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async {
    permissionRequests++;
    return permission;
  }

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => lastKnown;

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) {
    freshCalls++;
    return (fresh ??= Completer<Position>()).future;
  }
}

Position fix(
  double lat,
  double lng, {
  Duration age = Duration.zero,
  double accuracy = 8,
}) => Position(
  latitude: lat,
  longitude: lng,
  timestamp: DateTime.now().subtract(age),
  accuracy: accuracy,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

/// A 1x1 PNG — the viewfinder draws the photo.
// dart format off
const List<int> kPixel = [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
];
// dart format on

void main() {
  late FakeGeo geo;
  final location = SosLocation.instance;

  setUp(() {
    geo = FakeGeo();
    GeolocatorPlatform.instance = geo;
    location.reset();
  });

  group('report timing', () {
    test('nothing is recorded until a report starts', () {
      final t = ReportTiming.instance;
      t.finish(outcome: 'reset'); // stop anything a previous test left running
      t.mark('photo_taken');
      expect(t.running, isFalse);
      expect(t.finish(outcome: 'sent'), isNull);
    });

    test('logs each step once, in order, as seconds since the first touch', () {
      final t = ReportTiming.instance..start('sos');
      t
        ..mark('hold_complete')
        ..mark('photo_taken')
        ..mark('photo_taken'); // a second press does not move the first
      expect(t.marks.map((m) => m.$1), ['hold_complete', 'photo_taken']);
      final line = t.finish(outcome: 'sent')!;
      expect(
        line,
        startsWith('[report-timing] origin=sos outcome=sent total='),
      );
      expect(
        line,
        matches(RegExp(r'hold_complete=\d+\.\ds photo_taken=\d+\.\ds$')),
      );
      expect(t.running, isFalse);
    });
  });

  group('the GPS fix', () {
    test(
      'shows a recent cached position at once, then the fresh fix',
      () async {
        geo.lastKnown = fix(14.50, 121.00, age: const Duration(seconds: 30));
        final pending = location.warmUp();
        await Future<void>.delayed(Duration.zero);
        expect(location.position.value?.latitude, 14.50);

        geo.fresh!.complete(fix(14.54, 121.01));
        expect((await pending)?.latitude, 14.54);
        expect(location.position.value?.latitude, 14.54);
      },
    );

    test('the hold, the camera and the send all share one fix', () async {
      final a = location.warmUp(requestPermission: false);
      final b = location.warmUp();
      final c = location.forReport();
      await Future<void>.delayed(Duration.zero);
      geo.fresh!.complete(fix(14.54, 121.01));
      final results = await Future.wait([a, b, c]);
      expect(geo.freshCalls, 1);
      expect(results.map((p) => p?.latitude), everyElement(14.54));
    });

    test(
      'a timed-out fix falls back to a cached one rather than no report',
      () async {
        geo.lastKnown = fix(14.50, 121.00, age: const Duration(minutes: 6));
        final pending = location.warmUp();
        await Future<void>.delayed(Duration.zero);
        geo.fresh!.completeError(TimeoutException('no satellites indoors'));
        expect((await pending)?.latitude, 14.50);
      },
    );

    test('with no fix and nothing cached, it says why', () async {
      final pending = location.warmUp();
      await Future<void>.delayed(Duration.zero);
      geo.fresh!.completeError(TimeoutException('no fix'));
      expect(await pending, isNull);
      expect(location.problem.value, contains('pinpoint'));
    });

    test('the hold never pops a permission dialog under the thumb', () async {
      geo.permission = LocationPermission.denied;
      expect(await location.warmUp(requestPermission: false), isNull);
      expect(geo.permissionRequests, 0);
      expect(location.problem.value, isNull); // the camera screen asks instead

      expect(await location.warmUp(), isNull);
      expect(geo.permissionRequests, 1);
      expect(location.problem.value, contains('permission'));
    });

    test('an old fix from an earlier report is not shown as current', () async {
      location.position.value = fix(
        14.40,
        121.10,
        age: const Duration(minutes: 30),
      );
      location.warmUp();
      expect(location.position.value, isNull);
    });
  });

  group('sending', () {
    Future<void> pump(
      WidgetTester tester,
      Widget child, {
      double scale = 1,
    }) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1.0;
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
      await tester.pump(const Duration(milliseconds: 100));
    }

    for (final scale in <double>[1.0, 1.5]) {
      testWidgets('"What are we sending?" fits at ${scale}x', (tester) async {
        await pump(
          tester,
          const SosReportScreen(photoBytes: kPixel),
          scale: scale,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('REPORT A FIRE'), findsOneWidget);
        for (final agency in ['FIRE', 'MEDICAL', 'POLICE', 'BARANGAY']) {
          expect(find.text(agency), findsOneWidget);
        }
        expect(find.text('RETAKE'), findsOneWidget);
        expect(find.text('SEND REPORT'), findsOneWidget);
      });
    }

    testWidgets('the photo does not blink when the page changes', (
      tester,
    ) async {
      await pump(tester, SosReportScreen(photoBytes: kPixel));
      Image photo() => tester.widget<Image>(
        find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage),
      );
      final before = photo();
      expect(before.gaplessPlayback, isTrue);
      await tester.tap(find.text('MEDICAL'));
      await tester.pump();
      expect(identical(photo(), before), isFalse, reason: 'built again');
      // Not the same picture to Flutter: it would be read anew, on black.
      expect(photo().image, before.image);
    });

    testWidgets('Fire is locked in: a tap cannot untick it, and it is sent', (
      tester,
    ) async {
      location.warmUp();
      http.Request? sent;
      final api = ApiClient(
        client: MockClient((req) {
          sent = req;
          return Completer<http.Response>().future;
        }),
      );
      await pump(tester, SosReportScreen(photoBytes: kPixel, api: api));

      expect(find.byKey(const ValueKey('agency-locked')), findsOneWidget);
      final fire = find.bySemanticsLabel('Fire, always included');
      expect(fire, findsOneWidget);
      expect(tester.getSemantics(fire), isSemantics(isChecked: true));

      // Tapping it twice leaves it on, and says why.
      await tester.tap(find.text('FIRE'));
      await tester.pump();
      await tester.tap(find.text('FIRE'));
      await tester.pump();
      expect(tester.getSemantics(fire), isSemantics(isChecked: true));
      // The page's own line (Figma CIT-07) and the note the tap shows.
      expect(
        find.text('Fire is always included. Add any other help you need.'),
        findsNWidgets(2),
      );

      // Medical is still a choice on top of it.
      await tester.tap(find.text('MEDICAL'));
      await tester.pump();
      geo.fresh!.complete(fix(14.5378, 121.0014));
      await tester.pump();
      await tester.tap(find.text('SEND REPORT'));
      await tester.pump();
      await tester.pump();
      expect(sent, isNotNull);
      final body = utf8.decode(sent!.bodyBytes, allowMalformed: true);
      expect(body, contains('fire_volunteer,medical'));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(ApiClient.uploadLimit);
    });

    testWidgets('waits for a fix still arriving, then sends with it', (
      tester,
    ) async {
      location.warmUp(); // as the SOS hold would have
      http.Request? sent;
      final api = ApiClient(
        client: MockClient((req) {
          sent = req;
          return Completer<http.Response>()
              .future; // the server never answers here
        }),
      );

      await pump(tester, SosReportScreen(photoBytes: kPixel, api: api));
      // The frame's "Location already sent" is not claimed while it is not.
      expect(find.text('Finding your location…'), findsOneWidget);
      expect(find.textContaining('ALREADY SENT'), findsNothing);

      await tester.tap(find.text('SEND REPORT'));
      await tester.pump();
      expect(
        find.textContaining('Your report sends right after'),
        findsOneWidget,
      );
      expect(sent, isNull, reason: 'nothing may be sent without a location');

      geo.fresh!.complete(fix(14.5378, 121.0014));
      await tester.pump();
      await tester.pump();
      expect(sent, isNotNull);
      final body = utf8.decode(sent!.bodyBytes, allowMalformed: true);
      expect(body, contains('14.5378'));
      expect(body, contains('121.0014'));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(ApiClient.uploadLimit);
    });
  });

  group('the 100 m alert', () {
    late List<http.Request> seen;
    late bool answerFails;
    late Map<String, dynamic> answer;

    ApiClient api() => ApiClient(
      client: MockClient((req) async {
        seen.add(req);
        if (req.url.path.endsWith('/notifications/respond')) {
          return answerFails
              ? http.Response('{"detail":"down"}', 503)
              : http.Response('{"message":"ok"}', 200);
        }
        if (req.url.path.endsWith('/notifications/respond/a1')) {
          return http.Response(jsonEncode(answer), 200);
        }
        return http.Response(
          jsonEncode({
            'id': 'a1',
            'designation': 'Area 1.2',
            'status': 'reported',
            'centroid_lat': 14.5394,
            'centroid_lng': 121.0014,
            'report_count': 1,
            'reported_at': DateTime.now()
                .subtract(const Duration(minutes: 2))
                .toUtc()
                .toIso8601String(),
          }),
          200,
        );
      }),
    );

    Future<void> open(
      WidgetTester tester, {
      double scale = 1,
      AppPalette pal = AppPalette.dark,
    }) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      geo.fresh = Completer<Position>()..complete(fix(14.5378, 121.0014));
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(pal),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            NeighbourAlertScreen(areaId: 'a1', api: api()),
                      ),
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    setUp(() {
      seen = [];
      answerFails = false;
      answer = {'response': null, 'responded_at': null, 'can_say_safe': true};
    });

    for (final scale in <double>[1.0, 1.5]) {
      testWidgets('asks, with the distance, at ${scale}x', (tester) async {
        await open(tester, scale: scale);
        expect(tester.takeException(), isNull);
        // Figma CIT-10: the badge, the card's question and its two acts.
        expect(find.text('Nearby alert'), findsOneWidget);
        expect(find.text('Fire reported near you'), findsOneWidget);
        expect(find.text('Do you see it too?'), findsOneWidget);
        // ~177 m between the fix and the area's centre.
        expect(
          find.textContaining(RegExp(r'^AREA 1\.2 · 1\d\d M FROM YOU$')),
          findsOneWidget,
        );
        expect(find.text('REPORT'), findsOneWidget);
        expect(find.text('IGNORE'), findsOneWidget);
        expect(find.textContaining('Report opens the camera'), findsOneWidget);
      });
    }

    // The 6 November list: "200 M FROM YOU" was a dark chip on the map, and
    // on the light ground it read dark on dark. The Figma's nearby alert (10,
    // 10B) has it over the title in the accent ink, on both grounds.
    for (final pal in [AppPalette.dark, AppPalette.light]) {
      testWidgets('the distance reads over the title on the '
          '${pal.isLight ? 'light' : 'dark'} ground', (tester) async {
        await open(tester, pal: pal);
        final line = find.textContaining(RegExp(r'M FROM YOU$'));
        expect(line, findsOneWidget);
        expect(
          tester.getTopLeft(line).dy,
          lessThan(tester.getTopLeft(find.text('Fire reported near you')).dy),
        );
        final ink = tester.widget<Text>(line).style!.color!;
        expect(ink, pal.accentInk);
        // Text contrast against the card it sits on.
        double lum(Color c) => c.computeLuminance();
        final a = lum(ink), b = lum(pal.surface);
        final ratio =
            (a > b ? a + 0.05 : b + 0.05) / (a > b ? b + 0.05 : a + 0.05);
        expect(ratio, greaterThan(4.5));
        // Nothing left on the map itself.
        expect(
          find.descendant(
            of: find.byType(FlutterMap),
            matching: find.textContaining('FROM YOU'),
          ),
          findsNothing,
        );
      });
    }

    group('"I am safe"', () {
      List<String> posted() => [
        for (final r in seen)
          if (r.method == 'POST') r.body,
      ];

      Future<void> tapSafe(WidgetTester tester) async {
        await tester.ensureVisible(find.text('I am safe'));
        await tester.tap(find.text('I am safe'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
      }

      testWidgets('is there for a citizen the alert reached', (tester) async {
        await open(tester);
        expect(find.text('Are you safe?'), findsOneWidget);
        expect(find.text('I am safe'), findsOneWidget);
        expect(find.text('Need help now? Call 911'), findsOneWidget);
        expect(posted(), isEmpty, reason: 'being alerted says nothing');
        // Not offered until the server takes it, and a promise it must keep.
        expect(find.text('I need help'), findsNothing);
      });

      testWidgets('sends "safe" once and says it was recorded', (tester) async {
        await open(tester);
        await tapSafe(tester);
        expect(posted().single, contains('"response":"safe"'));
        expect(posted().single, contains('"area_id":"a1"'));
        expect(find.textContaining('marked safe'), findsOneWidget);
        expect(
          find.text('I am safe'),
          findsNothing,
          reason: 'nothing to resend',
        );
        // Figma CIT-10B: the card keeps Report and Ignore, over Back to map.
        expect(find.text('BACK TO MAP'), findsOneWidget);
        expect(find.text('REPORT'), findsOneWidget);
        expect(find.text('Need help now? Call 911'), findsNothing);
      });

      testWidgets('a failed answer says so, and can be tried again', (
        tester,
      ) async {
        answerFails = true;
        await open(tester);
        await tapSafe(tester);
        expect(find.textContaining('marked safe'), findsNothing);
        expect(find.text('Your answer was not recorded.'), findsOneWidget);
        expect(find.text('I am safe'), findsOneWidget);

        answerFails = false;
        await tapSafe(tester);
        expect(find.textContaining('marked safe'), findsOneWidget);
      });

      testWidgets('coming back shows the answer, not the question', (
        tester,
      ) async {
        answer = {
          'response': 'safe',
          'responded_at': DateTime.now().toUtc().toIso8601String(),
          'can_say_safe': false,
        };
        await open(tester);
        expect(find.textContaining('marked safe'), findsOneWidget);
        expect(find.text('I am safe'), findsNothing);
        expect(posted(), isEmpty);
      });

      testWidgets('someone the alert did not reach is not asked', (
        tester,
      ) async {
        answer = {
          'response': null,
          'responded_at': null,
          'can_say_safe': false,
        };
        await open(tester);
        expect(find.text('Are you safe?'), findsNothing);
        expect(find.text('REPORT'), findsOneWidget);
        expect(find.text('BACK TO MAP'), findsNothing);
      });
    });

    group('a server that takes all three answers (Figma CIT-10)', () {
      setUp(() {
        answer = {
          'response': null,
          'responded_at': null,
          'can_say_safe': true,
          'choices': ['safe', 'need_help', 'not_in_area'],
        };
      });

      List<Map<String, dynamic>> posted() => [
        for (final r in seen)
          if (r.method == 'POST')
            (jsonDecode(r.body) as Map).cast<String, dynamic>(),
      ];

      Future<void> tapAnswer(WidgetTester tester, String label) async {
        await tester.ensureVisible(find.text(label));
        await tester.tap(find.text(label));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
      }

      testWidgets('offers all three, and 911 is in the answer', (tester) async {
        await open(tester);
        expect(find.text('I am safe'), findsOneWidget);
        expect(find.text('I need help'), findsOneWidget);
        expect(find.text('Not in the area'), findsOneWidget);
        expect(find.text('Need help now? Call 911'), findsNothing);
        expect(posted(), isEmpty, reason: 'being alerted says nothing');
      });

      testWidgets('"I need help" sends where the phone is', (tester) async {
        await open(tester);
        await tapAnswer(tester, 'I need help');
        final body = posted().single;
        expect(body['response'], 'need_help');
        expect(body['area_id'], 'a1');
        expect(body['lat'], closeTo(14.5378, 1e-6));
        expect(body['lng'], closeTo(121.0014, 1e-6));
        expect(find.textContaining('Help requested'), findsOneWidget);
        expect(
          find.textContaining('The responding team now sees'),
          findsOneWidget,
        );
        expect(find.text('In danger right now? Call 911'), findsOneWidget);
        expect(find.text('BACK TO MAP'), findsOneWidget);
      });

      testWidgets('"Not in the area" sends no location, and Back to map '
          'closes', (tester) async {
        await open(tester);
        await tapAnswer(tester, 'Not in the area');
        final body = posted().single;
        expect(body['response'], 'not_in_area');
        expect(body.containsKey('lat'), isFalse);
        expect(find.text('You’re not in the area'), findsOneWidget);

        await tester.ensureVisible(find.text('BACK TO MAP'));
        await tester.tap(find.text('BACK TO MAP'));
        await tester.pumpAndSettle();
        expect(find.byType(NeighbourAlertScreen), findsNothing);
      });

      testWidgets('coming back shows "Help requested"', (tester) async {
        answer = {
          'response': 'need_help',
          'responded_at': DateTime.now().toUtc().toIso8601String(),
          'can_say_safe': true,
          'choices': <String>[],
        };
        await open(tester);
        expect(find.textContaining('Help requested'), findsOneWidget);
        expect(find.text('I need help'), findsNothing);
        expect(posted(), isEmpty);
      });
    });

    testWidgets('"No" tells the server to stop asking, and closes', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.text('IGNORE'));
      await tester.pumpAndSettle();

      final respond = seen.where(
        (r) => r.url.path.endsWith('/notifications/respond'),
      );
      expect(respond, hasLength(1));
      expect(jsonDecode(respond.single.body), {
        'area_id': 'a1',
        'response': 'ignore',
      });
      expect(find.byType(NeighbourAlertScreen), findsNothing);
      expect(
        find.text("You won't be asked about this one again."),
        findsOneWidget,
      );
    });

    testWidgets('a "No" that does not reach the server says so, and stays', (
      tester,
    ) async {
      answerFails = true;
      await open(tester);
      await tester.tap(find.text('IGNORE'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(NeighbourAlertScreen), findsOneWidget);
      expect(
        find.textContaining('Your answer did not reach RepLiT'),
        findsOneWidget,
      );
      expect(
        find.text("You won't be asked about this one again."),
        findsNothing,
      );

      // Once the connection is back, the same tap goes through.
      answerFails = false;
      ScaffoldMessenger.of(
        tester.element(find.byType(NeighbourAlertScreen)),
      ).hideCurrentSnackBar();
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.tap(find.text('IGNORE'));
      await tester.pumpAndSettle();
      expect(find.byType(NeighbourAlertScreen), findsNothing);
    });

    testWidgets('it asks from 100 m, as the server does', (tester) async {
      await open(tester);
      expect(kNeighbourAlertMetres, 100);
      // The map draws those 100 m round the fire (Figma CIT-10); the
      // ripple's rings are circles too, in pixels.
      final circles = [
        for (final layer in tester.widgetList<CircleLayer>(
          find.byType(CircleLayer),
        ))
          ...layer.circles,
      ];
      expect(
        circles.where((c) => c.useRadiusInMeter && c.radius == 100),
        hasLength(1),
      );
    });
  });
}
