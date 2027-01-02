import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:latlong2/latlong.dart';
import 'package:replit/widgets/design.dart';
import 'package:replit/alerts/phone_alerts.dart';
import 'package:replit/location/live_position.dart';
import 'package:replit/api/api_client.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/location/closed_alerts.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/location/responder_tracker.dart';
import 'package:replit/models/area_view.dart';
import 'package:replit/models/field_ops.dart' show ArrivalAnswers;
import 'package:replit/screens/responder/decline_report_screen.dart';
import 'package:replit/screens/responder/responder_incident_screen.dart';
import 'package:replit/screens/responder/responder_shell.dart';
import 'package:replit/screens/sos_report_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/updates/update_nudge.dart';
import 'package:replit/widgets/field_ops.dart';
import 'package:replit/widgets/staff_shell.dart' show StaffAccount;

import 'drawing_words.dart';
import 'photo_http.dart';
import 'real_font.dart';
import 'risk_rows.dart';
import 'sent_names.dart';

/// A location service at Pasay City centre that never moves.
class _StillGeo extends GeolocatorPlatform {
  _StillGeo(this.here);

  final Position here;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => here;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => here;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      StreamController<Position>().stream;
}

/// Design review only: draws the Responder and Coordinator screens to PNGs
/// in $SHOTS_DIR at the Figma frame size (402 × 874), dark and light, to lay
/// beside REPLIT (MAIN) 06 · Coordinator and 07 · Responder. Skipped unless
/// SHOTS_DIR is set, so the normal suite never runs it.
void main() {
  final out = Platform.environment['SHOTS_DIR'];
  final skip = out == null;
  final now = DateTime.now().toUtc();
  String ago(int minutes) =>
      now.subtract(Duration(minutes: minutes)).toIso8601String();

  const responder = {
    'id': 'me',
    'role': 'response_team',
    'agency_type': 'fire_volunteer',
    'organization_name': 'Tanker 1',
    'full_name': 'J. Pineda',
    'primary_org_id': 'o1',
  };

  Map<String, dynamic> area(
    String id,
    String name,
    String status, {
    int reports = 3,
    double score = 0.46,
    String band = 'medium',
    int reportedMinutesAgo = 3,
    double north = 0,
    double east = 0,
    String? alarm,
    String? fireType,
  }) => {
    'id': id,
    'designation': sentName(name),
    'place_line': sentPlace(name),
    'status': status,
    'centroid_lat': 14.5378 + north / 111195,
    'centroid_lng': 121.0014 + east / 107600,
    'report_count': reports,
    'confidence_score': score,
    'confidence_band': band,
    'active_dispatch_count': const {'en_route', 'arrived'}.contains(status)
        ? 1
        : 0,
    'alarm_level': alarm,
    'fire_type': fireType,
    'reported_at': ago(reportedMinutesAgo),
    'verified_at': status == 'reported' ? null : ago(reportedMinutesAgo - 1),
    'verified_by_name': status == 'reported' ? null : 'Capt. R. Alonzo',
    'verified_by_organization': 'Pasay Fire Volunteers',
    'verified_by_agency': 'fire_volunteer',
    'arrived_at': const {'arrived', 'fire_out'}.contains(status)
        ? ago(1)
        : null,
    'resolved_at': status == 'fire_out' ? ago(0) : null,
    'requested_agencies': ['fire_volunteer', 'medical'],
    'accepted_agencies': status == 'reported' ? [] : ['fire_volunteer'],
    'updated_at': ago(1),
  };

  // Figma RES-01: an acknowledged fire 1.4 km away, and a reported one.
  Map<String, Map<String, dynamic>> incidents() => {
    'a1': area('a1', 'Near F. Victor Street', 'verified', north: 1400),
    'a2': area(
      'a2',
      'Near Tramo Street',
      'reported',
      reports: 2,
      score: 0.30,
      band: 'low',
      reportedMinutesAgo: 11,
      north: -600,
      east: 900,
    ),
  };

  // Figma RES-09 / RES-10: the same fire, on scene and after fire out.
  Map<String, Map<String, dynamic>> runs() => {
    'a3': {
      ...area(
        'a3',
        'Near F. Victor Street',
        'arrived',
        north: 30,
        reportedMinutesAgo: 22,
        alarm: 'third_alarm',
        fireType: 'structural',
      ),
      'fire_subtype': 'Residential',
      'fire_type_org_id': 'o1',
      'fire_type_org_name': 'Tanker 1',
      'fire_type_set_by_name': 'J. Pineda',
      'fire_type_set_at': ago(11),
      'alarm_level_set_at': ago(9),
      'alarm_level_set_by_org': 'BFP Pasay',
      'alarm_level_set_by_name': 'SFO2 M. Reyes',
      'arrived_at': ago(12),
    },
    'a4': {
      ...area(
        'a4',
        'Near F. Victor Street',
        'fire_out',
        north: 30,
        reportedMinutesAgo: 44,
        fireType: 'structural',
      ),
      'fire_subtype': 'Residential',
      'arrived_at': ago(34),
      'resolved_at': ago(12),
      'resolved_by_name': 'Capt. R. Alonzo',
    },
  };

  // Figma J2 / J4: on the way with nothing said about the fire yet (a5),
  // and on scene with nothing said (a6). Server v1.12.56 sends declined_at,
  // which is how the app knows it may decline.
  Map<String, Map<String, dynamic>> arrivals() => {
    'a5': {
      ...area(
        'a5',
        'Near F. Victor Street',
        'en_route',
        north: 30,
        reportedMinutesAgo: 9,
      ),
      'declined_at': null,
    },
    'a6': {
      ...area(
        'a6',
        'Near F. Victor Street',
        'arrived',
        north: 30,
        reportedMinutesAgo: 9,
      ),
      'declined_at': null,
    },
  };

  Map<String, dynamic> mine(String status, {bool arrived = true}) => {
    'id': 'd1',
    'responder_id': 'me',
    'responder_name': 'J. Pineda',
    'organization_id': 'o1',
    'organization_name': 'Tanker 1',
    'agency_type': 'fire_volunteer',
    'status': status,
    'dispatched_at': ago(20),
    'arrived_at': arrived ? ago(12) : null,
  };
  final onTheWay = mine('active', arrived: false);

  /// GET /incidents/runs as server v1.12.56 sends it (Figma RES-12):
  /// twelve runs, the third stood down before the unit arrived.
  Map<String, dynamic> myRuns() {
    const streets = [
      'F. Victor Street',
      'Libertad Street',
      'Tramo Street',
      'Taft Avenue',
      'Harrison Street',
      'P. Burgos Street',
      'Leveriza Street',
      'Dominga Street',
      'Cuneta Avenue',
      'Protacio Street',
      'Arnaiz Avenue',
      'Gil Puyat Avenue',
    ];
    const types = ['structural', 'electrical', 'grass', 'rubbish', 'vehicular'];
    final now = DateTime.now().toUtc();
    return {
      'this_month': 12,
      'arrived': 11,
      'stood_down': 1,
      'runs': [
        for (var i = 0; i < streets.length; i++)
          {
            'dispatch_id': 'd$i',
            'area_id': 'run$i',
            'designation': sentName('Near ${streets[i]}'),
            'place_line': sentPlace('Near ${streets[i]}'),
            'status': i == 0 ? 'fire_out' : 'closed',
            'is_practice': false,
            'fire_type': types[i % types.length],
            'dispatch_status': i == 2 ? 'withdrawn' : 'completed',
            'dispatched_at': now
                .subtract(Duration(hours: i * 30, minutes: 31))
                .toIso8601String(),
            'arrived_at': i == 2
                ? null
                : now
                      .subtract(Duration(hours: i * 30, minutes: 23))
                      .toIso8601String(),
          },
      ],
    };
  }

  http.Response json(Object body) => http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  /// The responder's server. [list] stands in for GET /incidents: Duty's
  /// loading, empty and error states (Figma RES-01 states).
  ApiClient api({
    Map<String, Map<String, dynamic>>? areas,
    Future<http.Response> Function()? list,
    List<Map<String, dynamic>> dispatches = const [],
    Future<http.Response> Function()? runsList,
    List<Map<String, dynamic>> requests = const [],
    List<Map<String, dynamic>>? hydrants,
    List<Map<String, dynamic>> barangays = const [],
  }) {
    final known = areas ?? incidents();
    // On-scene requests (server v1.12.56): a new one joins the list.
    final asked = [...requests];
    return ApiClient(
      client: MockClient((req) async {
        final p = req.url.path;
        if (p.endsWith('/requests')) {
          if (req.method == 'POST') {
            final body = jsonDecode(utf8.decode(req.bodyBytes)) as Map;
            final item = <String, dynamic>{
              'id': 'q${asked.length + 1}',
              'area_id': p.split('/')[2],
              ...body,
              'status': 'sent',
              'requested_by': 'me',
              'requested_by_name': 'J. Pineda',
              'organization_id': 'o1',
              'created_at': DateTime.now().toUtc().toIso8601String(),
            };
            asked.insert(0, item);
            return http.Response(
              jsonEncode(item),
              201,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          return json(asked);
        }
        if (p.endsWith('/water-readings')) {
          return http.Response(
            jsonEncode({'id': 'w1', 'worked': true}),
            201,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (p == '/incidents') {
          return list == null ? json(known.values.toList()) : list();
        }
        if (p == '/incidents/stats') {
          return json({
            'active_incidents': 4,
            'pending_verify': 2,
            'units_deployed': 3,
            'units_standby': 9,
            'pending_reports': 0,
          });
        }
        if (p == '/incidents/runs') {
          return runsList == null ? json(myRuns()) : runsList();
        }
        if (p.endsWith('/dispatches')) return json(dispatches);
        if (p.endsWith('/roll-call')) {
          return http.Response('{"detail":"Not Found"}', 404);
        }
        if (p.endsWith('/reports')) return json([]);
        if (p.endsWith('/decline')) {
          final id = p.split('/')[2];
          return json({
            ...?known[id],
            'status': 'declined',
            'declined_at': ago(0),
            'decline': {
              'category': 'other',
              'narrative':
                  'Smoke from a neighbour burning dry leaves in a steel drum. '
                  'No fire in any house.',
              'has_photo': false,
              'declined_at': ago(0),
              'declined_by_name': 'J. Pineda',
              'declined_by_org': 'Tanker 1',
            },
          });
        }
        if (p.startsWith('/incidents/')) {
          return json(known[p.split('/')[2]] ?? {});
        }
        if (p.contains('unread-count')) return json({'count': 1});
        if (p == '/map/barangays') return json(barangays);
        // Figma RES-11's "Around you": a hydrant 120 m north of the phone,
        // the covered court 340 m east.
        if (p == '/map/hydrants') {
          return json(
            hydrants ??
                [
                  {'id': 'h1', 'latitude': 14.53888, 'longitude': 121.0014},
                ],
          );
        }
        if (p == '/map/evacuation-sites') {
          return json([
            {
              'id': 'e1',
              'name': 'Barangay 76 covered court',
              'latitude': 14.5378,
              'longitude': 121.004555,
            },
          ]);
        }
        return json([]);
      }),
    );
  }

  setUpAll(() async {
    if (skip) return;
    await loadAppFont();
    final symbols = FontLoader('AppSymbols')
      ..addFont(
        Future.value(
          ByteData.view(
            File('assets/fonts/app_symbols.ttf').readAsBytesSync().buffer,
          ),
        ),
      );
    await symbols.load();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({ClosedAlerts.offeredKey: true});
    LanguageChoice.current.value = Platform.environment['SHOTS_LANG'] == 'tl'
        ? AppLanguage.tl
        : AppLanguage.en;
    addTearDown(() => LanguageChoice.current.value = AppLanguage.en);
    GeolocatorPlatform.instance = _StillGeo(
      Position(
        latitude: 14.5378,
        longitude: 121.0014,
        timestamp: DateTime.now(),
        accuracy: 8,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      ),
    );
    PlaceNames.clear();
    PlaceNames.lookUp = (lat, _) async => PlaceName(
      street: lat > 14.5378 ? 'F. Victor Street' : 'Tramo Street',
      place: lat > 14.5378
          ? 'Barangay 76, Pasay City'
          : 'Barangay 60, Pasay City',
    );
    HelpAlertCard.actedOn.clear();
    ArrivalAnswers.clear();
    StaffAccount.current = Map<String, dynamic>.of(responder);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => Directory.systemTemp.path,
        );
  });

  tearDown(() => ResponderTracker.instance.stop());

  Future<void> shoot(
    WidgetTester tester,
    String name,
    Widget Function(ApiClient api) screen, {
    required bool light,
    ApiClient? client,
    int frames = 12,
    Future<void> Function(WidgetTester tester)? act,
  }) async {
    drawingPhone(tester);
    addTearDown(tester.view.reset);
    final c = client ?? api();
    ResponderTracker.instance.api = c;
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(light ? AppPalette.light : AppPalette.dark),
          home: screen(c),
        ),
      ),
    );
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (i % 3 == 0) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
      }
    }
    if (act != null) {
      await act(tester);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }
    await tester.runAsync(() async {
      for (final element in find.byType(Image).evaluate()) {
        await precacheImage((element.widget as Image).image, element);
      }
    });
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final ui.Image image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('$out/${name}_${light ? 'light' : 'dark'}.png');
      file.writeAsBytesSync(bytes!.buffer.asUint8List());
    });
    writeWords('$out/${name}_${light ? 'light' : 'dark'}.txt');
    await ResponderTracker.instance.stop();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  Widget brief(ApiClient c, String id) => ResponderIncidentScreen(
    incidentId: id,
    myId: 'me',
    agency: 'fire_volunteer',
    orgId: 'o1',
    unit: 'Tanker 1',
    api: c,
  );

  Widget decline(ApiClient c) => DeclineReportScreen(
    area: AreaView(arrivals()['a5']!),
    api: c,
    street: 'F. Victor Street',
    place: 'F. Victor Street, Barangay 76 Zone 10, Pasay',
  );

  Future<void> fillDecline(WidgetTester tester) async {
    await tester.tap(said('Other'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(
      find.byType(TextField),
      'Smoke from a neighbour burning dry leaves in a steel drum. '
      'No fire in any house.',
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(said('Send decline report', caps: true));
  }

  for (final light in [false, true]) {
    final mode = light ? 'light' : 'dark';

    // Responder · Journey 2 / 4 — "Is there a fire?", and declined on scene.
    testWidgets('r08 arrival on the way ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r08_arrival',
        (c) => brief(c, 'a5'),
        client: api(areas: arrivals(), dispatches: [onTheWay]),
        light: light,
        act: (tester) async {
          final here = said('I’m at the scene', caps: true);
          await tester.ensureVisible(here.first);
          await tester.tap(here.first);
        },
      );
    });
    testWidgets('r08s arrival on scene ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r08s_arrival_on_scene',
        (c) => brief(c, 'a6'),
        client: api(areas: arrivals(), dispatches: [mine('active')]),
        light: light,
      );
    });
    testWidgets('r15 decline report ($mode)', skip: skip, (tester) async {
      await shoot(tester, 'r15_decline', decline, light: light);
    });
    testWidgets('r15v decline missing ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r15v_decline_missing',
        decline,
        light: light,
        act: (tester) => tester.tap(said('Send decline report', caps: true)),
      );
    });
    testWidgets('r16 close as declined ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r16_decline_confirm',
        decline,
        light: light,
        act: fillDecline,
      );
    });
    testWidgets('r17 declined ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r17_declined',
        decline,
        light: light,
        act: (tester) async {
          await fillDecline(tester);
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          await tester.tap(said('Yes, close as declined', caps: true));
          for (var i = 0; i < 4; i++) {
            await tester.pump(const Duration(milliseconds: 100));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 60)),
            );
          }
        },
      );
    });

    // v2.0.17: "I can't go", another crew there first, one fire at a time.
    final cannotGo = find.byWidgetPredicate(
      (w) => w is TextLink && w.label == t("I can't go"),
    );
    testWidgets('r21 on the way ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r21_on_the_way',
        (c) => brief(c, 'a5'),
        client: api(areas: arrivals(), dispatches: [onTheWay]),
        light: light,
        act: (tester) =>
            Scrollable.ensureVisible(tester.element(cannotGo), alignment: 0.9),
      );
    });
    testWidgets('r21b can not go ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r21b_can_not_go',
        (c) => brief(c, 'a5'),
        client: api(areas: arrivals(), dispatches: [onTheWay]),
        light: light,
        act: (tester) async {
          await tester.ensureVisible(cannotGo);
          await tester.pump(const Duration(milliseconds: 100));
          await tester.tap(cannotGo);
        },
      );
    });
    testWidgets('r21c others are there ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r21c_others_there',
        (c) => brief(c, 'a3'),
        client: api(
          areas: runs(),
          dispatches: [
            {
              ...mine('active'),
              'id': 'd2',
              'responder_id': 'other',
              'organization_id': 'o2',
              'organization_name': 'BFP Pasay',
            },
            onTheWay,
          ],
        ),
        light: light,
      );
    });
    testWidgets('r21d on another fire ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r21d_on_another_fire',
        (c) => brief(c, 'a1'),
        light: light,
        act: (tester) async {
          await ResponderTracker.instance.start(
            incidentId: 'elsewhere',
            dispatchId: 'd9',
          );
          final go = said('I am going', caps: true);
          await tester.ensureVisible(go.first);
          await tester.tap(go.first);
        },
      );
    });
    // v2.0.17: a phone that would not ring, one without a connection, and a
    // place that is not exact.
    for (final (name, trouble) in [
      ('r22_alerts_blocked', AlertTrouble.blocked),
      ('r22b_do_not_disturb', AlertTrouble.doNotDisturb),
    ]) {
      testWidgets('$name ($mode)', skip: skip, (tester) async {
        addTearDown(() => PhoneAlerts.trouble.value = null);
        await shoot(
          tester,
          name,
          (c) => ResponderShell(me: responder, api: c),
          light: light,
          act: (_) async => PhoneAlerts.trouble.value = trouble,
        );
      });
    }
    testWidgets('r23 lost connection ($mode)', skip: skip, (tester) async {
      var asked = 0;
      await shoot(
        tester,
        'r23_lost_connection',
        (c) => ResponderShell(me: responder, api: c),
        client: api(
          list: () async => asked++ == 0
              ? json(incidents().values.toList())
              : throw http.ClientException('no signal'),
        ),
        light: light,
        act: (tester) async {
          for (var i = 0; i < 3; i++) {
            await tester.pump(const Duration(seconds: 10));
          }
        },
      );
    });
    testWidgets('r24 rough place ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r24_rough_place',
        (c) => ResponderShell(me: responder, api: c),
        client: api(
          areas: {
            'a1': {...incidents()['a1']!, 'place_exact_to_m': 1800},
            'a2': {
              ...incidents()['a2']!,
              'place_by_hand': true,
              'written_at': ago(95),
            },
          },
        ),
        light: light,
      );
    });

    // Opened without internet (v2.0.16): every tab, with nothing to show yet.
    for (final tab in ResponderTab.values) {
      testWidgets('r00 no internet ${tab.name} ($mode)', skip: skip, (
        tester,
      ) async {
        await shoot(
          tester,
          'r00_no_internet_${tab.name}',
          (c) => ResponderShell(me: responder, api: c, startOn: tab),
          client: ApiClient(
            client: MockClient(
              (_) async => throw http.ClientException('no signal'),
            ),
          ),
          light: light,
        );
      });
    }
    // Responder · Journey 1 — Duty: pick up an incident.
    testWidgets('r01 duty ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r01_duty',
        (c) => ResponderShell(me: responder, api: c),
        light: light,
      );
    });
    // On the file of the old download page (v2.0.18).
    testWidgets('r01u duty outdated ($mode)', skip: skip, (tester) async {
      UpdateNudge.outdated.value = true;
      addTearDown(UpdateNudge.reset);
      await shoot(
        tester,
        'r01u_duty_outdated',
        (c) => ResponderShell(me: responder, api: c),
        light: light,
      );
    });
    testWidgets('r02 duty nothing waiting ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r02_duty_nothing',
        (c) => ResponderShell(me: responder, api: c),
        client: api(areas: const {}),
        light: light,
      );
    });
    // Fires of another city, after this station's own (v2.0.13).
    for (final (name, own) in [
      ('r01o_duty_other_cities', true),
      ('r02o_duty_only_other_cities', false),
    ]) {
      testWidgets('$name ($mode)', skip: skip, (tester) async {
        await shoot(
          tester,
          name,
          (c) => ResponderShell(me: responder, api: c),
          client: api(
            areas: {
              if (own) 'a1': incidents()['a1']!,
              'm1': inMakati(area('m1', '', 'reported', north: 2600)),
            },
          ),
          light: light,
        );
      });
    }
    testWidgets('r03o brief of another city ($mode)', skip: skip, (
      tester,
    ) async {
      await shoot(
        tester,
        'r03o_brief_other_city',
        (c) => brief(c, 'm1'),
        client: api(
          areas: {'m1': inMakati(area('m1', '', 'reported', north: 2600))},
        ),
        light: light,
      );
    });
    testWidgets('r01l duty loading ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r01l_duty_loading',
        (c) => ResponderShell(me: responder, api: c),
        client: api(list: () => Completer<http.Response>().future),
        light: light,
      );
    });
    testWidgets('r01x duty error ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r01x_duty_error',
        (c) => ResponderShell(me: responder, api: c),
        client: api(list: () async => http.Response('{"detail":"down"}', 500)),
        light: light,
      );
    });
    testWidgets('r03 brief ($mode)', skip: skip, (tester) async {
      await shoot(tester, 'r03_brief', (c) => brief(c, 'a1'), light: light);
    });
    testWidgets('r04 going sheet ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r04_going',
        (c) => brief(c, 'a1'),
        light: light,
        act: (tester) async {
          final go = said('I am going', caps: true);
          await tester.ensureVisible(go.first);
          await tester.tap(go.first);
        },
      );
    });

    // Responder · Runs (Figma RES-12, proposed) and its states.
    testWidgets('r12 runs ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r12_runs',
        (c) =>
            ResponderShell(me: responder, api: c, startOn: ResponderTab.runs),
        light: light,
      );
    });
    testWidgets('r12l runs loading ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r12l_runs_loading',
        (c) =>
            ResponderShell(me: responder, api: c, startOn: ResponderTab.runs),
        client: api(runsList: () => Completer<http.Response>().future),
        light: light,
      );
    });
    testWidgets('r12e runs empty ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r12e_runs_empty',
        (c) =>
            ResponderShell(me: responder, api: c, startOn: ResponderTab.runs),
        client: api(
          runsList: () async =>
              json({'this_month': 0, 'arrived': 0, 'stood_down': 0}),
        ),
        light: light,
      );
    });
    testWidgets('r12x runs error ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r12x_runs_error',
        (c) =>
            ResponderShell(me: responder, api: c, startOn: ResponderTab.runs),
        client: api(
          runsList: () async => http.Response('{"detail":"down"}', 500),
        ),
        light: light,
      );
    });

    // Responder · Journeys 5 and 6 — the field map, Profile, What you can do.
    testWidgets('r11 field map ($mode)', skip: skip, (tester) async {
      // Where the phone is: "Around you" lists from here.
      LivePosition.instance.here.value = const LatLng(14.5378, 121.0014);
      addTearDown(() => LivePosition.instance.here.value = null);
      await shoot(
        tester,
        'r11_field_map',
        (c) => ResponderShell(me: responder, api: c, startOn: ResponderTab.map),
        light: light,
      );
    });
    // A long name stands in full, and the buttons under it (v2.0.14).
    testWidgets('r11l field map with a long name ($mode)', skip: skip, (
      tester,
    ) async {
      await shoot(
        tester,
        'r11l_field_map_long_name',
        (c) => ResponderShell(
          me: {...responder, 'organization_name': 'Testing Fire Volunteers'},
          api: c,
          startOn: ResponderTab.map,
        ),
        light: light,
      );
    });
    // A fire that comes in while the map is open (v2.0.9).
    testWidgets('r11n new fire ($mode)', skip: skip, (tester) async {
      LivePosition.instance.here.value = const LatLng(14.5378, 121.0014);
      addTearDown(() => LivePosition.instance.here.value = null);
      final known = incidents();
      await withPhotos(
        File('assets/tutorial/practice_photo.png').readAsBytesSync(),
        () => shoot(
          tester,
          'r11n_new_fire',
          (c) =>
              ResponderShell(me: responder, api: c, startOn: ResponderTab.map),
          client: api(areas: known),
          light: light,
          act: (tester) async {
            known['n1'] = area(
              'n1',
              'Near General Santos Avenue',
              'reported',
              reports: 1,
              reportedMinutesAgo: 0,
              north: 1450,
              east: 900,
            );
            await tester.runAsync(
              tester
                  .state<ResponderShellState>(find.byType(ResponderShell))
                  .feed
                  .load,
            );
            for (var i = 0; i < 18; i++) {
              await tester.pump(const Duration(milliseconds: 100));
              if (i % 4 == 0) {
                await tester.runAsync(
                  () => Future<void>.delayed(const Duration(milliseconds: 40)),
                );
              }
            }
          },
        ),
      );
    });
    testWidgets('r11r field map with a risk estimate ($mode)', skip: skip, (
      tester,
    ) async {
      LivePosition.instance.here.value = const LatLng(14.5378, 121.0014);
      addTearDown(() => LivePosition.instance.here.value = null);
      await shoot(
        tester,
        'r11r_field_map_risk',
        (c) => ResponderShell(me: responder, api: c, startOn: ResponderTab.map),
        client: api(barangays: riskRows),
        light: light,
      );
    });
    // Figma RES-20: the staff report, from the field map's Report a fire.
    testWidgets('r20 staff report ($mode)', skip: skip, (tester) async {
      LivePosition.instance.here.value = const LatLng(14.5378, 121.0014);
      addTearDown(() => LivePosition.instance.here.value = null);
      await shoot(
        tester,
        'r20_staff_report',
        (c) => ResponderShell(me: responder, api: c, startOn: ResponderTab.map),
        light: light,
        act: (tester) async {
          await tester.tap(said('Report a fire', caps: true));
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 100));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 40)),
            );
          }
        },
      );
    });
    testWidgets('r20f staff report form ($mode)', skip: skip, (tester) async {
      // A 4 x 4 orange photo stands in for the one the camera took.
      final photo = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAIAAAAmkwkpAAAAEElEQVR4nGN4kKUDRwzEcQBrUhdhV4Sr0wAAAABJRU5ErkJggg==',
      );
      await shoot(
        tester,
        'r20f_staff_form',
        (c) => SosReportScreen(photoBytes: photo, api: c),
        light: light,
      );
    });
    testWidgets('r11b field map on a run ($mode)', skip: skip, (tester) async {
      // Where the phone is: "Around you" lists from here.
      LivePosition.instance.here.value = const LatLng(14.5378, 121.0014);
      addTearDown(() => LivePosition.instance.here.value = null);
      await shoot(
        tester,
        'r11b_field_map_run',
        (c) => ResponderShell(me: responder, api: c, startOn: ResponderTab.map),
        client: api(areas: runs(), dispatches: [mine('active')]),
        light: light,
      );
    });
    testWidgets('r13 profile ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r13_profile',
        (c) => ResponderShell(
          me: responder,
          api: c,
          startOn: ResponderTab.profile,
        ),
        light: light,
      );
    });
    testWidgets('r14 what you can do ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r14_can_do',
        (c) => ResponderShell(
          me: responder,
          api: c,
          startOn: ResponderTab.profile,
        ),
        light: light,
        act: (tester) async {
          // Clear of the nav bar, which the tab draws under.
          final row = said('What you can do');
          await Scrollable.ensureVisible(
            tester.element(row.first),
            alignment: 0.4,
          );
          await tester.pump(const Duration(milliseconds: 100));
          await tester.tap(row.first);
        },
      );
    });

    // Responder · Journey 3 — on scene, and stood down after fire out.
    testWidgets('r09 on scene ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r09_on_scene',
        (c) => brief(c, 'a3'),
        client: api(areas: runs(), dispatches: [mine('active')]),
        light: light,
      );
    });
    // Figma RES-18 (proposed): the on-scene requests, the Need water sheet,
    // the sent banner, and "Used a hydrant?".
    final sentWater = {
      'id': 'q1',
      'area_id': 'a3',
      'kind': 'water',
      'amount': '2,000 litres',
      'urgency': 'high',
      'status': 'sent',
      'requested_by': 'me',
      'requested_by_name': 'J. Pineda',
      'organization_id': 'o1',
      'created_at': ago(4),
    };
    final nearby = [
      {
        'id': 'h1',
        'code': 'H-074',
        'name': 'Taft Avenue hydrant',
        'latitude': 14.53830,
        'longitude': 121.0016,
        'effective_status': 'operational',
        'verified': true,
      },
      {
        'id': 'h2',
        'code': 'H-075',
        'name': 'Libertad hydrant',
        'latitude': 14.5395,
        'longitude': 121.0031,
        'effective_status': 'unknown',
        'verified': false,
      },
    ];
    Future<void> toTile(WidgetTester tester) async {
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('field-action-water')),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> toGrid(WidgetTester tester) async {
      final row = find.byKey(const ValueKey('used-a-hydrant'));
      await tester.scrollUntilVisible(
        row,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('r18 on-scene requests ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r18_requests',
        (c) => brief(c, 'a3'),
        client: api(
          areas: runs(),
          dispatches: [mine('active')],
          requests: [sentWater],
        ),
        light: light,
      );
    });
    testWidgets('r18s on-scene requests scrolled ($mode)', skip: skip, (
      tester,
    ) async {
      await shoot(
        tester,
        'r18s_requests',
        (c) => brief(c, 'a3'),
        client: api(
          areas: runs(),
          dispatches: [mine('active')],
          requests: [sentWater],
        ),
        light: light,
        act: toTile,
      );
    });
    testWidgets('r18w need water ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r18w_need_water',
        (c) => brief(c, 'a3'),
        client: api(areas: runs(), dispatches: [mine('active')]),
        light: light,
        act: (tester) async {
          await toTile(tester);
          await tester.tap(find.byKey(const ValueKey('field-action-water')));
          for (var i = 0; i < 8; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          await tester.enterText(find.byType(TextField), '2,000 litres');
          await tester.pump(const Duration(milliseconds: 300));
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pump(const Duration(milliseconds: 300));
          await tester.tap(said('High'));
          await tester.pump(const Duration(milliseconds: 300));
          FocusManager.instance.primaryFocus?.unfocus();
        },
      );
    });
    testWidgets('r18b request sent ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r18b_sent',
        (c) => brief(c, 'a3'),
        client: api(areas: runs(), dispatches: [mine('active')]),
        light: light,
        act: (tester) async {
          await toTile(tester);
          await tester.tap(find.byKey(const ValueKey('field-action-water')));
          for (var i = 0; i < 8; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          await tester.enterText(find.byType(TextField), '2,000 litres');
          await tester.pump(const Duration(milliseconds: 300));
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pump(const Duration(milliseconds: 300));
          await tester.tap(said('High'));
          await tester.pump(const Duration(milliseconds: 300));
          await tester.tap(said('Send request', caps: true));
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 100));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 40)),
            );
          }
        },
      );
    });
    testWidgets('r18h used a hydrant ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r18h_hydrants',
        (c) => brief(c, 'a3'),
        client: api(
          areas: runs(),
          dispatches: [mine('active')],
          hydrants: nearby,
        ),
        light: light,
        act: (tester) async {
          await toGrid(tester);
          await tester.tap(find.byKey(const ValueKey('used-a-hydrant')));
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 100));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 40)),
            );
          }
        },
      );
    });
    testWidgets('r18l did it work ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r18l_did_it_work',
        (c) => brief(c, 'a3'),
        client: api(
          areas: runs(),
          dispatches: [mine('active')],
          hydrants: nearby,
        ),
        light: light,
        act: (tester) async {
          await toGrid(tester);
          await tester.tap(find.byKey(const ValueKey('used-a-hydrant')));
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 100));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 40)),
            );
          }
          await tester.tap(find.textContaining('Taft Avenue hydrant'));
          await tester.pump(const Duration(milliseconds: 500));
        },
      );
    });
    testWidgets('r10 stood down ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'r10_stood_down',
        (c) => brief(c, 'a4'),
        client: api(areas: runs(), dispatches: [mine('completed')]),
        light: light,
      );
    });
  }
}
