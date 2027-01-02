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
import 'package:replit/i18n/i18n.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/location/responder_tracker.dart';
import 'package:replit/models/area_view.dart';
import 'package:replit/screens/coordinator/area_decision_screen.dart';
import 'package:replit/screens/coordinator/coordinator_shell.dart';
import 'package:replit/screens/coordinator/report_detail_screen.dart';
import 'package:replit/screens/responder/responder_incident_screen.dart';
import 'package:replit/screens/responder/responder_shell.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/new_fire_card.dart';

import 'citizen_flow_test.dart' show FakeGeo;
import 'photo_http.dart';
import 'real_font.dart';

/// v2.0.17: a phone may know its place only to a kilometre or two, its owner
/// may have set the place by hand, and a report may have waited for a signal.
/// Whoever decides on the fire, or drives to it, reads that on every page that
/// says where it is.
void main() {
  const coordinator = {
    'id': 'me',
    'full_name': 'Ana Cruz',
    'role': 'sub_admin',
    'agency_type': 'fire_volunteer',
    'organization_name': 'Hercules Fire Brigade',
    'primary_org_id': 'org',
  };
  final responder = {...coordinator, 'role': 'response_team'};

  final now = DateTime.now();
  final photo = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAIAAAAmkwkpAAAAEElEQVR4nGN4kKUDRwzEcQBrUhdhV4Sr0wAAAABJRU5ErkJggg==',
  );
  String ago(Duration d) => now.subtract(d).toUtc().toIso8601String();
  final written = now.subtract(const Duration(hours: 3));

  /// What the server says of a fire whose reports are all rough ([exactTo]),
  /// or set by hand, and waited in the phone ([late]).
  Map<String, dynamic> fire(
    String status, {
    double? exactTo = 2000,
    bool byHand = false,
    bool mocked = false,
    bool late = true,
  }) => {
    'id': 'a1',
    'designation': 'Near Tramo Street, Barangay 76, Pasay',
    'place_line': 'Near Tramo Street, Barangay 76, Pasay',
    'status': status,
    'centroid_lat': 14.5378,
    'centroid_lng': 121.0014,
    'report_count': 1,
    'confidence_score': 0.4,
    'confidence_band': 'low',
    'reported_at': ago(const Duration(minutes: 2)),
    'verified_at': status == 'reported'
        ? null
        : ago(const Duration(minutes: 1)),
    'requested_agencies': ['fire_volunteer'],
    'accepted_agencies': status == 'reported' ? [] : ['fire_volunteer'],
    'place_exact_to_m': exactTo,
    'place_by_hand': byHand,
    'place_mocked': mocked,
    'written_at': late ? written.toUtc().toIso8601String() : null,
  };

  late Map<String, dynamic> shown;
  late List<Map<String, dynamic>> dispatches;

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
    shown = fire('reported');
    dispatches = [];
    addTearDown(() => LanguageChoice.current.value = AppLanguage.en);
  });
  tearDown(() => ResponderTracker.instance.stop());

  ApiClient api() => ApiClient(
    client: MockClient((req) async {
      final path = req.url.path;
      http.Response json(Object body) => http.Response(jsonEncode(body), 200);
      if (path == '/incidents') return json([shown]);
      if (path == '/incidents/stats') return json(<String, dynamic>{});
      if (path.endsWith('/reports')) {
        return json([
          {
            'id': 'r1',
            'reporter_name': 'Ana',
            'photo_url': 'https://photos.test/a1.jpg',
            'device_lat': 14.5378,
            'device_lng': 121.0014,
            'device_gps_accuracy_m': shown['place_exact_to_m'],
            'place_by_hand': shown['place_by_hand'],
            'place_mocked': shown['place_mocked'],
            'written_at': shown['written_at'],
            'user_verified_percent': 100,
            'selected_agencies': ['fire_volunteer'],
            'created_at': ago(const Duration(minutes: 2)),
          },
        ]);
      }
      if (path.endsWith('/dispatches')) return json(dispatches);
      if (path == '/incidents/a1') return json(shown);
      if (path.endsWith('/roll-call')) return http.Response('{}', 404);
      return json([]);
    }),
  );

  Future<void> settle(WidgetTester tester, [int ms = 500]) async {
    for (var i = 0; i < ms ~/ 50; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> open(
    WidgetTester tester,
    Widget Function(ApiClient) page, {
    Size size = const Size(402, 874),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = api();
    ResponderTracker.instance.api = client;
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: page(client)),
    );
    await settle(tester);
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await ResponderTracker.instance.stop();
    await tester.pump(const Duration(seconds: 2));
  }

  /// "Place may be 2 km off", of any distance.
  final anyDistance = find.textContaining('Place may be');

  Widget run(ApiClient client) => ResponderIncidentScreen(
    incidentId: 'a1',
    myId: 'me',
    agency: 'fire_volunteer',
    unit: 'Tanker 1',
    api: client,
  );

  /// Every page that says where the fire is, by who reads it.
  final pages = <String, (String, Widget Function(ApiClient))>{
    "the coordinator's card": (
      'reported',
      (client) => CoordinatorShell(me: coordinator, api: client),
    ),
    'the decision': (
      'reported',
      (client) =>
          AreaDecisionScreen(areaId: 'a1', me: coordinator, api: client),
    ),
    'the live fire': (
      'en_route',
      (client) => CoordinatorShell(
        me: coordinator,
        api: client,
        startOn: CoordinatorTab.live,
      ),
    ),
    "the crew's card": (
      'verified',
      (client) => ResponderShell(me: responder, api: client),
    ),
    'the brief': ('verified', run),
    'the run': ('en_route', run),
  };

  const rough = 'Place may be 2 km off';
  const byHand = 'Place set on the map by hand';
  const mocked = 'Place comes from a fake-GPS app';
  final late = 'Written ${whenText(written)}, sent later';

  for (final MapEntry(key: name, value: (status, page)) in pages.entries) {
    group(name, () {
      void onTheWay() {
        if (status != 'en_route') return;
        dispatches = [
          {
            'id': 'd1',
            'area_id': 'a1',
            'responder_id': 'me',
            'responder_name': 'Ana Cruz',
            'organization_id': 'org',
            'status': 'active',
            'dispatched_at': ago(const Duration(minutes: 1)),
          },
        ];
      }

      testWidgets('how far off the place may be, and when it was written', (
        tester,
      ) async {
        onTheWay();
        shown = fire(status);
        await open(tester, page);
        expect(find.text(rough), findsOneWidget);
        expect(find.text(late), findsOneWidget);
        expect(find.text(byHand), findsNothing);
        await done(tester);
      });

      testWidgets('that it was set by hand', (tester) async {
        onTheWay();
        shown = fire(status, exactTo: null, byHand: true, late: false);
        await open(tester, page);
        expect(find.text(byHand), findsOneWidget);
        expect(anyDistance, findsNothing);
        expect(find.textContaining('sent later'), findsNothing);
        await done(tester);
      });

      testWidgets('that an app made it up (v2.0.18)', (tester) async {
        onTheWay();
        shown = fire(status, exactTo: null, mocked: true, late: false);
        await open(tester, page);
        expect(find.text(mocked), findsOneWidget);
        expect(find.text(byHand), findsNothing);
        await done(tester);
      });

      testWidgets('and nothing of an exact one, sent at once', (tester) async {
        onTheWay();
        shown = fire(status, exactTo: null, late: false);
        await open(tester, page);
        expect(find.text(byHand), findsNothing);
        expect(anyDistance, findsNothing);
        expect(find.textContaining('sent later'), findsNothing);
        await done(tester);
      });

      for (final language in AppLanguage.values) {
        testWidgets('on a narrow phone, ${language.name}', (tester) async {
          LanguageChoice.current.value = language;
          onTheWay();
          shown = fire(status);
          await open(tester, page, size: const Size(360, 690));
          expect(tester.takeException(), isNull);
          expect(
            find.text(t('Place may be {distance} off', {'distance': '2 km'})),
            findsOneWidget,
          );
          await done(tester);
        });
      }
    });
  }

  for (final crew in [false, true]) {
    testWidgets(
      "the new fire's card on the ${crew ? "crew's" : "coordinator's"} "
      'map',
      (tester) async {
        await withPhotos(photo, () async {
          final first = shown;
          shown = {...fire('reported'), 'id': 'old'};
          await open(
            tester,
            (client) => crew
                ? ResponderShell(
                    me: responder,
                    api: client,
                    startOn: ResponderTab.map,
                  )
                : CoordinatorShell(
                    me: coordinator,
                    api: client,
                    startOn: CoordinatorTab.map,
                  ),
          );
          shown = first;
          await tester.runAsync(
            () => crew
                ? tester
                      .state<ResponderShellState>(find.byType(ResponderShell))
                      .feed
                      .load()
                : tester
                      .state<CoordinatorShellState>(
                        find.byType(CoordinatorShell),
                      )
                      .feed
                      .load(),
          );
          await settle(tester, 1600);
          final card = find.byType(NewFireCard);
          expect(card, findsOneWidget);
          for (final said in [rough, late]) {
            expect(
              find.descendant(of: card, matching: find.text(said)),
              findsOneWidget,
            );
          }
          await done(tester);
        });
      },
    );
  }

  group('one report', () {
    Future<void> report(WidgetTester tester, Map<String, dynamic> more) => open(
      tester,
      (_) => ReportDetailScreen(
        number: 1,
        report: {
          'id': 'r1',
          'reporter_name': 'Ana',
          'device_lat': 14.5378,
          'device_lng': 121.0014,
          'user_verified_percent': 100,
          'selected_agencies': ['fire_volunteer'],
          ...more,
        },
      ),
    );

    testWidgets('a rough place, written long before it was sent', (
      tester,
    ) async {
      await report(tester, {
        'device_gps_accuracy_m': 2000.0,
        'written_at': written.toUtc().toIso8601String(),
      });
      expect(find.textContaining(rough), findsOneWidget);
      expect(find.textContaining(late), findsOneWidget);
      await done(tester);
    });

    testWidgets('a place they set on the map', (tester) async {
      await report(tester, {'place_by_hand': true});
      expect(find.text('Where they set it on the map'), findsOneWidget);
      expect(find.textContaining(rough), findsNothing);
      await done(tester);
    });

    testWidgets('a place that an app made up (v2.0.18)', (tester) async {
      PlaceNames.lookUp = (_, _) async => const PlaceName(street: 'Tramo');
      await report(tester, {
        'device_gps_accuracy_m': 1.0,
        'place_mocked': true,
      });
      expect(find.text(mocked), findsOneWidget);
      expect(find.text('Where the phone said it was'), findsOneWidget);
      expect(find.textContaining('made it up'), findsOneWidget);
      expect(find.textContaining('Tramo'), findsNothing);
      await done(tester);
    });

    testWidgets('an exact one', (tester) async {
      await report(tester, {'device_gps_accuracy_m': 12.0});
      expect(anyDistance, findsNothing);
      expect(find.text('Where they set it on the map'), findsNothing);
      await done(tester);
    });
  });

  test('over and done, it no longer matters', () {
    final closed = AreaView(fire('closed'));
    expect(closed.toDecide || closed.active, isFalse);
  });
}
