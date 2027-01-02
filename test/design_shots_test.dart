import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/account_check.dart';
import 'package:replit/api/api_client.dart';
import 'package:replit/api/report_queue.dart';
import 'package:replit/api/session.dart';
import 'package:replit/location/closed_alerts.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/location/live_position.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/navigation/nav_route.dart';
import 'package:replit/navigation/routing_service.dart';
import 'package:replit/navigation/voice_guide.dart';
import 'package:replit/screens/directions_screen.dart';
import 'package:replit/location/sos_location.dart';
import 'package:replit/models/guide_article.dart';
import 'package:replit/models/active_report.dart';
import 'package:replit/screens/area_detail_screen.dart';
import 'package:replit/screens/call_screen.dart';
import 'package:replit/screens/guide_detail_screen.dart';
import 'package:replit/screens/guide_screen.dart';
import 'package:replit/screens/change_password_screen.dart';
import 'package:replit/screens/edit_profile_screen.dart';
import 'package:replit/screens/email_gate_screen.dart';
import 'package:replit/screens/help_center_screen.dart';
import 'package:replit/screens/my_reports_screen.dart';
import 'package:replit/screens/notifications_screen.dart';
import 'package:replit/screens/phone_verify_screen.dart';
import 'package:replit/screens/verification_screen.dart';
import 'package:replit/screens/national_id_screen.dart';
import 'package:replit/screens/signed_in_elsewhere_screen.dart';
import 'package:replit/screens/delete_account_screen.dart';
import 'package:replit/screens/coordinator/live_incident.dart';
import 'package:replit/widgets/app_icons.dart';
import 'package:replit/widgets/staff_shell.dart' show StaffAccount;
import 'package:replit/widgets/design.dart' show FilterChips;
import 'package:replit/widgets/map_marker.dart';
import 'package:replit/widgets/still_burning.dart';
import 'package:replit/screens/home_screen.dart';
import 'package:replit/screens/map_screen.dart';
import 'package:replit/screens/neighbour_alert_screen.dart';
import 'package:replit/screens/profile_screen.dart';
import 'package:replit/screens/reporting_paused_screen.dart';
import 'package:replit/screens/live_update_screen.dart';
import 'package:replit/screens/login_screen.dart';
import 'package:replit/screens/register_screen.dart';
import 'package:replit/screens/report_status_screen.dart';
import 'package:replit/screens/sos_report_screen.dart';
import 'package:replit/screens/camera_capture_screen.dart';
import 'package:replit/store_build.dart';
import 'package:replit/theme.dart';
import 'package:replit/updates/app_updates.dart';
import 'package:replit/updates/update_nudge.dart';

import 'citizen_flow_test.dart' show FakeGeo, fix;
import 'map_live_test.dart' show FakeMapFeed;
import 'navigation_test.dart' as nt;
import 'track_it_live_test.dart' show FakeFeed;
import 'drawing_words.dart';
import 'real_font.dart';
import 'risk_rows.dart';
import 'sent_names.dart';

/// nt.answer, each route with the length a provider gives it, which walking
/// times are worked out from.
Map<String, dynamic> withLengths(List<dynamic> routes) {
  final json = nt.answer(routes.cast());
  for (final route in json['routes'] as List) {
    (route as Map)['distance'] = 2050.0;
  }
  return json;
}

/// Says nothing aloud.
class _Quiet extends VoiceGuide {
  @override
  Future<void> speak(String text) async {}

  @override
  Future<void> stop() async {}
}

/// Design review only: draws the citizen screens to PNGs in $SHOTS_DIR, at
/// the Figma frame size (402 × 874), in dark and light, so they can be laid
/// beside REPLIT (MAIN) 05 · Citizen Experience. Skipped unless SHOTS_DIR is
/// set, so the normal suite never runs it.
void main() {
  final out = Platform.environment['SHOTS_DIR'];
  final skip = out == null;
  const me = 'maya.reyes@example.com';
  final now = DateTime.now().toUtc();
  String ago(int minutes) =>
      now.subtract(Duration(minutes: minutes)).toIso8601String();

  Map<String, dynamic> area(
    String id,
    String name,
    String street, {
    String status = 'verified',
    int reports = 1,
    String? alarm,
    double north = 0,
    double east = 0,
  }) => {
    'id': id,
    'designation': sentName(name),
    'place_line': sentPlace(name),
    'status': status,
    'centroid_lat': 14.5378 + north / 111195,
    'centroid_lng': 121.0014 + east / 107600,
    'report_count': reports,
    'confidence_score': reports >= 3 ? 0.8 : 0.4,
    'confidence_band': reports >= 3 ? 'high' : 'medium',
    'alarm_level': alarm,
    'reported_at': ago(12),
    'updated_at': ago(2),
    'verified_at': status == 'reported' ? null : ago(9),
  };

  final areas = [
    area(
      'a1',
      'Near F. Victor Street',
      'F. Victor Street',
      reports: 4,
      alarm: 'positive_fire_alarm',
      north: 80,
    ),
    area(
      'a2',
      'Near Tramo Street',
      'Tramo Street',
      status: 'en_route',
      reports: 2,
      north: 600,
      east: -500,
    ),
    area(
      'a3',
      'Taft Avenue corner Gil Puyat Avenue',
      'Taft Avenue',
      status: 'reported',
      north: -900,
      east: 700,
    ),
  ];

  // Seven fires across Metro Manila, the newest first as the server sends
  // them.
  final cityWide = [
    for (final (i, (name, status, reports, alarm, north, east, minutes))
        in const [
          (
            'Near Boni Ave., Plainview, Mandaluyong',
            'reported',
            1,
            null,
            3900.0,
            3300.0,
            3,
          ),
          (
            'Near F. Victor St., Brgy 76, Pasay',
            'verified',
            4,
            'positive_fire_alarm',
            80.0,
            0.0,
            12,
          ),
          (
            'Rizal Ave. corner Bambang St., Brgy 331, Santa Cruz',
            'en_route',
            6,
            'third_alarm',
            8900.0,
            -2100.0,
            26,
          ),
          (
            'Near Tramo St., Brgy 86, Pasay',
            'en_route',
            2,
            null,
            600.0,
            -500.0,
            34,
          ),
          (
            'Near Quirino Hwy., Novaliches Proper, Quezon City',
            'arrived',
            3,
            'second_alarm',
            20300.0,
            3900.0,
            48,
          ),
          (
            'Near Dr. A. Santos Ave., San Isidro, Parañaque',
            'reported',
            1,
            null,
            -7200.0,
            1500.0,
            65,
          ),
          (
            'Near M. H. del Pilar St., Maysilo, Malabon',
            'arrived',
            2,
            null,
            15500.0,
            -4200.0,
            130,
          ),
        ].indexed)
      {
        ...area(
          'w$i',
          name,
          name,
          status: status,
          reports: reports,
          alarm: alarm,
          north: north,
          east: east,
        ),
        'designation': name,
        'place_line': name,
        'reported_at': ago(minutes),
      },
  ];

  final followed = {
    'a4': area(
      'a4',
      'Near F. Victor Street',
      'F. Victor Street',
      status: 'en_route',
      alarm: 'third_alarm',
      north: 80,
    ),
    'a5': area(
      'a5',
      'Near F. Victor Street',
      'F. Victor Street',
      status: 'reported',
      north: 80,
    ),
    // Figma CIT-09: on the way, a positive fire alarm, two neighbours.
    'a6': area(
      'a6',
      'Near F. Victor Street',
      'F. Victor Street',
      status: 'en_route',
      reports: 3,
      alarm: 'positive_fire_alarm',
      north: 80,
    ),
    // Figma CIT-05: on the way, a positive fire alarm, four reports.
    'a8': {
      ...area(
        'a8',
        'Near F. Victor Street',
        'F. Victor Street',
        status: 'en_route',
        reports: 4,
        alarm: 'positive_fire_alarm',
        north: 400,
      ),
      'alarm_level_set_at': ago(9),
      'alarm_level_set_by_org': 'Pasay Fire Volunteers',
      'confidence_band': 'medium',
      'n_score': 0.4,
      's_score': 0.64,
      'v_score': 0.72,
    },
    // Figma CIT-10: 80 m from you, with the server's place line.
    'a9': {
      ...area(
        'a9',
        'Near F. Victor Street',
        'F. Victor Street',
        reports: 2,
        alarm: 'positive_fire_alarm',
        north: 80,
      ),
    },
    // Figma CIT-22: responders on scene, a structural fire 54 m from you.
    'a10': {
      ...area(
        'a10',
        'Near F. Victor Street',
        'F. Victor Street',
        status: 'arrived',
        reports: 4,
        alarm: 'positive_fire_alarm',
        north: 45,
        east: 30,
      ),
      'fire_type': 'structural',
    },
    // Figma CIT-09B: closed, no emergency found.
    'a7': area(
      'a7',
      'Near F. Victor Street',
      'F. Victor Street',
      status: 'rejected',
      reports: 3,
      north: 80,
    ),
    // The same ending with a unit's finding beside it: no fire found (v2.0.3).
    'a11': {
      ...area(
        'a11',
        'Near F. Victor Street',
        'F. Victor Street',
        status: 'rejected',
        north: 80,
      ),
      'declined_at': ago(1),
    },
    // Nobody has acknowledged it: still ringing, reached, and nobody to reach
    // (v2.0.17).
    for (final (id, reached) in [('a12', null), ('a13', 3), ('a14', 0)])
      id: {
        ...area(
          id,
          'Near F. Victor Street',
          'F. Victor Street',
          status: 'reported',
        ),
        'reported_at': ago(0),
        'stations_reached': reached,
      },
  };

  // Figma CIT-10: a server that takes all three answers; 10B-D set one.
  String? alertResponse;
  Map<String, dynamic> alertAnswer() => {
    'response': alertResponse,
    'responded_at': alertResponse == null ? null : ago(1),
    'can_say_safe': alertResponse != 'safe',
    'choices': alertResponse == null
        ? ['safe', 'need_help', 'not_in_area']
        : <String>[],
  };

  // Figma CIT-22B: the resident's "Fire looks out" went in.
  var fireOutVoted = false;
  // The coordinator's on-scene requests (Figma COO-20e).
  var coRequests = <Map<String, dynamic>>[];
  // The Coordinator's LIVE screen with the roll call (Figma C11c, C11d;
  // backend v1.12.55): c11 has a resident who needs help, c12 residents who
  // say the fire looks out.
  const coordinator = {
    'id': 'co1',
    'role': 'sub_admin',
    'agency_type': 'fire_volunteer',
    'organization_name': 'Pasay Fire Volunteers',
    'full_name': 'R. Alonzo',
    'primary_org_id': 'o1',
  };
  Object coordinatorLive(String p) {
    final id = p.split('/')[2];
    if (p.endsWith('/dispatches')) {
      return [
        for (final (i, truck) in ['Tanker 1', 'Engine 2'].indexed)
          {
            'id': 'd$i',
            'responder_id': 'r$i',
            'responder_name': 'Unit $i',
            'status': 'active',
            'vehicle_name': truck,
            'organization_id': 'o1',
          },
      ];
    }
    if (p.endsWith('/responders/locations')) return [];
    if (p.endsWith('/requests')) return coRequests;
    if (p.endsWith('/roll-call')) {
      return {
        'safe': 12,
        'need_help': id == 'c11' ? 1 : 0,
        'not_in_area': 4,
        'updated_at': ago(1),
        'help_visible': true,
        'help': [
          if (id == 'c11')
            {
              'user_id': 'u9',
              'name': 'Maria',
              'phone': '+639171230142',
              'lat': 14.5378 + 45 / 111320,
              'lng': 121.0014 + 44 / 107780,
              'raised_at': ago(10),
            },
        ],
        'fire_out_votes': id == 'c12' ? 3 : 0,
        'fire_out_window_minutes': 10,
      };
    }
    if (p.split('/').length > 3) return [];
    return {
      'id': id,
      'designation': null,
      'status': 'arrived',
      'centroid_lat': 14.5378,
      'centroid_lng': 121.0014,
      'report_count': 4,
      'confidence_score': 0.62,
      'confidence_band': 'high',
      'active_dispatch_count': 2,
      'reported_at': ago(20),
      'verified_at': ago(18),
      'arrived_at': ago(4),
      'fire_type': 'structural',
      'requested_agencies': ['fire_volunteer'],
      'accepted_agencies': ['fire_volunteer'],
      'updated_at': ago(1),
    };
  }

  Map<String, dynamic> fireOutVote() => {
    'open': true,
    'voted_at': fireOutVoted ? ago(1) : null,
    'votes': fireOutVoted ? 3 : 0,
    'window_minutes': 10,
    'radius_m': 100,
    'arrived_at': ago(13),
  };

  http.Response json(Object body) => http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  /// An evacuation site a few steps from the phone.
  Map<String, dynamic> site(String name, {required bool roof, int? holds}) => {
    'id': name,
    'name': name,
    'latitude': 14.5390,
    'longitude': 121.0020,
    'address': 'Protacio Street, Barangay 78',
    'city': 'Pasay City',
    'capacity': holds,
    'has_roof': roof,
    'is_active': true,
  };
  final shelter = site('Pasay Sports Complex', roof: true, holds: 480);
  final openCourt = site('Barangay 78 basketball court', roof: false);

  // [areasAnswer] stands in for GET /areas: the map's loading, empty and
  // error states (Figma CIT-04).
  ApiClient api({
    Future<http.Response> Function()? areasAnswer,
    List<Map<String, dynamic>> barangays = const [],
    List<Map<String, dynamic>> shelters = const [],
  }) => ApiClient(
    client: MockClient((req) async {
      final p = req.url.path;
      if (p.endsWith('/map/barangays')) return json(barangays);
      if (p.endsWith('/map/evacuation-sites')) return json(shelters);
      if (req.method == 'POST' &&
          p.startsWith('/incidents/c1') &&
          p.endsWith('/requests')) {
        final b = jsonDecode(req.body) as Map<String, dynamic>;
        final item = {
          'id': 'q${coRequests.length + 1}',
          'kind': b['kind'],
          'status': 'sent',
          'urgency': b['urgency'],
          'requested_by': 'co1',
          'requested_by_name': 'R. Alonzo',
          'created_at': DateTime.now().toUtc().toIso8601String(),
        };
        coRequests.insert(0, item);
        return json(item);
      }
      if (p.startsWith('/incidents/c1')) return json(coordinatorLive(p));
      if (p.endsWith('/areas')) {
        return areasAnswer == null ? json(areas) : areasAnswer();
      }
      if (p.endsWith('/fire-out-vote')) return json(fireOutVote());
      if (p.contains('/areas/')) {
        final id = p.split('/areas/').last.split('/').first;
        return json(followed[id] ?? areas.first);
      }
      if (p.endsWith('/auth/me')) {
        return json({
          'id': 'u1',
          'email': me,
          'full_name': 'Maya Reyes',
          'mobile': '+639171230142',
          'role': 'general_user',
          'verified_percent': 50,
          'badge': 'light_green', // the database's tier from 50%
          'phone_verified': true,
          'email_verified': true,
        });
      }
      if (p.endsWith('/verification/status')) {
        return json({
          'verified_percent': 50,
          'badge': 'light_green',
          // Figma CIT-15: the number and the email done, the ID to go.
          'channels': [
            {'type': 'phone', 'status': 'verified'},
            {'type': 'email', 'status': 'verified'},
          ],
        });
      }
      if (p.contains('/notifications/respond/')) return json(alertAnswer());
      if (p.endsWith('/reports/mine')) return json([]);
      // Figma CIT-23: a first strike, paused for 24 hours.
      if (p.endsWith('/report-strikes/me')) {
        String iso(Duration d) =>
            DateTime.now().add(d).toUtc().toIso8601String();
        return json({
          'can_report': false,
          'removed': false,
          'paused_until': iso(const Duration(hours: 20)),
          'verify_first_until': iso(const Duration(hours: 20)),
          'step': 1,
          'lesson_due': null,
          'strikes': [
            {
              'id': 's1',
              'step': 1,
              'status': 'active',
              'reason':
                  'The photo shows a bonfire in a vacant lot, not a house fire.',
              'given_at': iso(const Duration(hours: -4)),
              'starts_at': iso(const Duration(hours: -4)),
              'pause_ends_at': iso(const Duration(hours: 20)),
              'verify_first_ends_at': iso(const Duration(hours: 20)),
              'expires_at': iso(const Duration(days: 360)),
              'lesson_seen': true,
              'can_appeal': true,
              'appeal_state': 'none',
              'appeal_text': null,
              'appeal_note': null,
            },
          ],
        });
      }
      if (p.contains('unread-count')) return json({'count': 0});
      return json([]);
    }),
  );

  /// An account with nothing in any list.
  ApiClient nothing() =>
      ApiClient(client: MockClient((req) async => json(const <Object>[])));

  /// A server that does not answer.
  ApiClient down() => ApiClient(
    client: MockClient(
      (req) async => http.Response('{"detail":"Service unavailable"}', 503),
    ),
  );

  /// An account with alerts and reports in its lists.
  ApiClient listed() => ApiClient(
    client: MockClient((req) async {
      Map<String, dynamic> alert(
        String id,
        String type,
        String title,
        String body,
        int minutes, {
        Map<String, dynamic> data = const {},
        bool read = true,
      }) => {
        'id': id,
        'type': type,
        'title': title,
        'body': body,
        'data': data,
        'is_read': read,
        'created_at': ago(minutes),
      };
      Map<String, dynamic> sent(
        String id,
        String street,
        String? status,
        int minutes, {
        String agency = 'fire_volunteer',
        String? alarm,
      }) => {
        'id': id,
        'device_lat': 14.5378,
        'device_lng': 121.0014,
        'selected_agencies': [agency],
        'gps_discrepancy_flag': false,
        'created_at': ago(minutes),
        'area_id': status == null ? null : 'a-$id',
        'area_designation': status == null ? null : sentName(street),
        'area_status': status,
        'area_alarm_level': alarm,
        'area_confidence_band': 'high',
      };
      return json(switch (req.url.path) {
        '/notifications' => [
          alert(
            'n1',
            'fire_alert',
            'Fire reported near you',
            'F. Victor Street, 80 m away. Are you safe?',
            2,
            data: {'area_id': 'a1'},
            read: false,
          ),
          alert(
            'n2',
            'incident_update',
            'Responders are on the way',
            'A fire truck is heading to F. Victor Street.',
            9,
            data: {'area_id': 'a1'},
          ),
          alert(
            'n3',
            'national_id_reviewed',
            'Your National ID is verified',
            'Your account is now 100% verified.',
            60 * 26,
          ),
          alert(
            'n4',
            'test',
            'RepLiT test',
            'Push notifications are working.',
            60 * 24 * 3,
          ),
        ],
        '/reports/mine' => [
          sent('r1', 'Near F. Victor Street', 'en_route', 12),
          sent('r2', 'Near Tramo Street', 'closed', 60 * 24 * 40),
          sent('r3', 'Near Taft Avenue', 'declined', 60 * 24 * 41),
          sent('r4', 'Near Zamora Street', 'rejected', 60 * 24 * 42),
        ],
        _ => <Object>[],
      });
    }),
  );

  ActiveReport report([String areaId = 'a1', int minutes = 12]) => ActiveReport(
    owner: me,
    reportId: 'r1',
    areaId: areaId,
    designation: 'Near F. Victor Street',
    lat: 14.5385,
    lng: 121.0014,
    submittedAt: now.subtract(Duration(minutes: minutes)),
    agencies: const ['fire_volunteer'],
  );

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
    final root = Platform.environment['FLUTTER_ROOT'];
    if (root != null) {
      final f = File(
        '$root/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
      );
      if (f.existsSync()) {
        final icons = FontLoader('MaterialIcons')
          ..addFont(Future.value(ByteData.view(f.readAsBytesSync().buffer)));
        await icons.load();
      }
    }
  });

  setUp(() async {
    // The closed-app alerts notice was already answered.
    SharedPreferences.setMockInitialValues({ClosedAlerts.offeredKey: true});
    LanguageChoice.current.value = Platform.environment['SHOTS_LANG'] == 'tl'
        ? AppLanguage.tl
        : AppLanguage.en;
    addTearDown(() => LanguageChoice.current.value = AppLanguage.en);
    ActiveReportStore.reset();
    Session.instance.email = me;
    // A phone at Pasay City centre with an 8 m fix, ready at once.
    final here = Position(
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
    );
    GeolocatorPlatform.instance = FakeGeo()
      ..lastKnown = here
      ..fresh = (Completer<Position>()..complete(here));
    // The map's tile cache asks for a folder.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => Directory.systemTemp.path,
        );
    SosLocation.instance.reset();
    ReportQueue.instance.reset();
  });

  Future<void> shoot(
    WidgetTester tester,
    String name,
    Widget screen, {
    required bool light,
    int frames = 12,
    Future<void> Function(WidgetTester tester)? act,
  }) async {
    drawingPhone(tester);
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(light ? AppPalette.light : AppPalette.dark),
          home: screen,
        ),
      ),
    );
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      // Real file reads (the map's saved tiles and areas, the report queue)
      // finish only in real time.
      if (i % 3 == 0) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
      }
    }
    // Scroll, or open a sheet, before the picture.
    if (act != null) {
      await act(tester);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }
    // Asset images decode only in real time.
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
    // Leave nothing running into the next screen.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  /// A phone without internet.
  ApiClient gone() => ApiClient(
    client: MockClient((_) async => throw http.ClientException('no signal')),
  );

  /// Opened with the account the phone remembers, and [reports] on it.
  void openedOffline({
    bool offline = true,
    int reports = 0,
    Duration ago = const Duration(minutes: 2),
  }) {
    ReportQueue.instance.pending.value = [
      for (var i = 0; i < reports; i++)
        QueuedReport(
          id: '$i',
          lat: 14.5378,
          lng: 121.0014,
          agencies: const ['fire_volunteer'],
          notes: '',
          queuedAt: DateTime.now().subtract(ago),
          photoPath: '',
        ),
    ];
    AccountCheck.instance.begin(
      ApiClient(client: MockClient((_) => Completer<http.Response>().future)),
      const {'id': 'u1', 'role': 'general_user'},
      offline: offline,
    );
  }

  void answered() {
    AccountCheck.instance.stop();
    ReportQueue.instance.reset();
  }

  for (final light in [false, true]) {
    final mode = light ? 'light' : 'dark';
    testWidgets('01 map ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        '01_map',
        MapScreen(api: api(), feed: FakeMapFeed()),
        light: light,
      );
    });
    // The file of the old download page (v2.0.18).
    testWidgets('01u map, outdated ($mode)', skip: skip, (tester) async {
      UpdateNudge.outdated.value = true;
      addTearDown(UpdateNudge.reset);
      await shoot(
        tester,
        '01u_map_outdated',
        MapScreen(api: api(), feed: FakeMapFeed()),
        light: light,
      );
    });
    for (final saved in [false, true]) {
      final name = saved ? '01v_outdated_saved' : '01v_outdated_sheet';
      testWidgets('$name ($mode)', skip: skip, (tester) async {
        StoreBuild.playOverride = false;
        addTearDown(() => StoreBuild.playOverride = null);
        if (saved) openedOffline(offline: false, reports: 1);
        await shoot(
          tester,
          name,
          MapScreen(api: api(), feed: FakeMapFeed()),
          light: light,
          act: (tester) async {
            unawaited(showUpdateSheet(tester.element(find.byType(MapScreen))));
            await tester.pump();
          },
        );
        if (saved) {
          answered();
          await tester.pumpWidget(const SizedBox());
          await tester.pump(ApiClient.signInTimeout);
        }
      });
    }
    testWidgets('01r map with a risk estimate ($mode)', skip: skip, (
      tester,
    ) async {
      await shoot(
        tester,
        '01r_map_risk',
        MapScreen(
          api: api(barangays: riskRows),
          feed: FakeMapFeed(),
        ),
        light: light,
      );
    });
    for (final (name, site) in [
      ('01s_shelter_sheet', shelter),
      ('01s_open_court_sheet', openCourt),
    ]) {
      testWidgets('$name ($mode)', skip: skip, (tester) async {
        await shoot(
          tester,
          name,
          MapScreen(
            api: api(shelters: [site]),
            feed: FakeMapFeed(),
          ),
          light: light,
          act: (tester) async {
            tester
                .widgetList<MapMarker>(find.byType(MapMarker))
                .firstWhere((m) => m.label == site['name'])
                .onTap!();
          },
        );
      });
    }
    testWidgets('01m map, seven incidents ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        '01m_map_many',
        MapScreen(
          api: api(areasAnswer: () async => json(cityWide)),
          feed: FakeMapFeed(),
        ),
        light: light,
      );
    });
    testWidgets('01o map, location off ($mode)', skip: skip, (tester) async {
      GeolocatorPlatform.instance = FakeGeo()..serviceOn = false;
      await shoot(
        tester,
        '01o_map_location_off',
        MapScreen(
          api: api(areasAnswer: () async => json(cityWide)),
          feed: FakeMapFeed(),
        ),
        light: light,
      );
    });
    testWidgets('01l map loading ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        '01l_map_loading',
        MapScreen(
          api: api(areasAnswer: () => Completer<http.Response>().future),
          feed: FakeMapFeed(),
        ),
        light: light,
      );
    });
    testWidgets('01e map empty ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        '01e_map_empty',
        MapScreen(
          api: api(areasAnswer: () async => json(const [])),
          feed: FakeMapFeed(),
        ),
        light: light,
      );
    });
    testWidgets('01x map error ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        '01x_map_error',
        MapScreen(
          api: api(
            areasAnswer: () async => http.Response('{"detail":"down"}', 500),
          ),
          feed: FakeMapFeed(),
        ),
        light: light,
      );
    });
    // Opened without internet (v2.0.16), and with a report that waits.
    for (final (name, waiting) in [('n no internet', 0), ('w waiting', 1)]) {
      testWidgets('01$name ($mode)', skip: skip, (tester) async {
        openedOffline(reports: waiting);
        await shoot(
          tester,
          '01${name.replaceAll(' ', '_')}',
          MapScreen(api: gone(), feed: FakeMapFeed()),
          light: light,
        );
        answered();
      });
    }
    testWidgets('02 sos ($mode)', skip: skip, (tester) async {
      await shoot(tester, '02_sos', const HomeScreen(), light: light);
    });
    for (final (name, offline) in [('n no signal', true), ('c slow', false)]) {
      testWidgets('02$name ($mode)', skip: skip, (tester) async {
        openedOffline(offline: offline);
        await shoot(
          tester,
          '02${name.replaceAll(' ', '_')}',
          const HomeScreen(),
          light: light,
        );
        answered();
        // The question that got no answer has given up by then.
        await tester.pump(AccountCheck.patience);
      });
    }
    // A quarter of a beat apart (v2.0.9).
    for (final (i, ms) in [0, 200, 500, 800].indexed) {
      testWidgets('02b sos beating $i ($mode)', skip: skip, (tester) async {
        await shoot(
          tester,
          '02b_sos_beating_$i',
          const HomeScreen(),
          light: light,
          act: (tester) => tester.pump(Duration(milliseconds: ms)),
        );
      });
    }
    // A finger slides along the bar, and is still down.
    for (final (name, to, up) in [
      ('guides', AppIcons.description, 0.0),
      ('profile', AppIcons.person, 0.0),
      ('sos', null, 0.0),
      ('away', AppIcons.description, 150.0),
    ]) {
      testWidgets('01s sliding, $name ($mode)', skip: skip, (tester) async {
        late TestGesture finger;
        Offset at(IconData? icon) => icon == null
            ? tester.getCenter(find.text('SOS').last)
            : tester.getCenter(find.byIcon(icon).last);
        await shoot(
          tester,
          '01s_sliding_$name',
          MapScreen(api: api(), feed: FakeMapFeed()),
          light: light,
          act: (tester) async {
            final end = at(to);
            finger = await tester.startGesture(at(AppIcons.map));
            await finger.moveBy(const Offset(12, 0));
            await finger.moveTo(end - Offset(0, up));
          },
        );
        await finger.up();
      });
    }
    testWidgets('02h sos held ($mode)', skip: skip, (tester) async {
      late TestGesture thumb;
      await shoot(
        tester,
        '02h_sos_held',
        const HomeScreen(),
        light: light,
        act: (tester) async {
          thumb = await tester.startGesture(
            tester.getCenter(find.byType(Image).first),
          );
        },
      );
      await thumb.up();
    });
    testWidgets('03 tracking ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        '03_tracking',
        ReportStatusScreen.of(report('a4'), api: api()),
        light: light,
      );
    });
    testWidgets('07 live ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        '07_live',
        LiveUpdateScreen(
          areaId: 'a6',
          lat: 14.5385,
          lng: 121.0014,
          api: api(),
          feed: FakeFeed(),
        ),
        light: light,
      );
    });
    testWidgets('07b closed ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        '07b_live_closed',
        LiveUpdateScreen(
          areaId: 'a7',
          lat: 14.5385,
          lng: 121.0014,
          api: api(),
          feed: FakeFeed(),
        ),
        light: light,
      );
    });
    testWidgets('08 report ($mode)', skip: skip, (tester) async {
      // Figma CIT-07: the form before the photo, the location in hand.
      SosLocation.instance.position.value = fix(14.5385, 121.0014);
      await shoot(
        tester,
        '08_report',
        const SosReportScreen(
          photoBytes: [],
          address: 'F. Victor Street, Barangay 76',
        ),
        light: light,
      );
      SosLocation.instance.position.value = null;
    });
    // A long street stands in full (v2.0.14).
    for (final (name, screen) in [
      ('01l_map_long_street', MapScreen(api: api(), feed: FakeMapFeed())),
      ('07l_camera_long_street', const CameraCaptureScreen()),
      ('08l_report_long_street', const SosReportScreen(photoBytes: [])),
    ]) {
      testWidgets('$name ($mode)', skip: skip, (tester) async {
        final before = PlaceNames.lookUp;
        addTearDown(() {
          PlaceNames.lookUp = before;
          PlaceNames.clear();
        });
        PlaceNames.clear();
        PlaceNames.lookUp = (_, _) async => const PlaceName(
          street: 'President Diosdado Macapagal Boulevard',
          place: 'Barangay 76, Pasay',
        );
        SosLocation.instance.position.value = fix(14.5385, 121.0014);
        await shoot(tester, name, screen, light: light);
        SosLocation.instance.position.value = null;
      });
    }
    // v2.0.17: a phone that does not say exactly, or not at all, where it is,
    // and one whose camera RepLiT may not use.
    for (final (name, metres, screen) in [
      ('08r_report_rough', 2000.0, const SosReportScreen(photoBytes: [])),
      ('08n_report_no_place', null, const SosReportScreen(photoBytes: [])),
      ('08p_pin_rough', 2000.0, const SosReportScreen(photoBytes: [])),
      ('08q_pin_no_place', null, const SosReportScreen(photoBytes: [])),
      ('07r_camera_rough', 2000.0, const CameraCaptureScreen()),
      ('07x_camera_refused', null, const CameraCaptureScreen()),
    ]) {
      testWidgets('$name ($mode)', skip: skip, (tester) async {
        final camera = CameraPlatform.instance;
        CameraPlatform.instance = _RefusedCamera();
        addTearDown(() => CameraPlatform.instance = camera);
        final location = SosLocation.instance..reset();
        addTearDown(location.reset);
        if (metres == null) {
          GeolocatorPlatform.instance = FakeGeo()
            ..permission = LocationPermission.deniedForever;
          await location.warmUp();
        } else {
          GeolocatorPlatform.instance = FakeGeo()
            ..fresh = (Completer()
              ..complete(fix(14.5385, 121.0014, accuracy: metres)));
          location.position.value = fix(14.5385, 121.0014, accuracy: metres);
        }
        await shoot(
          tester,
          name,
          screen,
          light: light,
          act: name.contains('pin')
              ? (tester) async {
                  await tester.tap(find.text(t('Set on map')));
                }
              : null,
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(minutes: 1));
      });
    }
    testWidgets('02a sos approximate ($mode)', skip: skip, (tester) async {
      GeolocatorPlatform.instance = _ApproximateGeo();
      await shoot(
        tester,
        '02a_sos_approximate',
        const HomeScreen(),
        light: light,
      );
    });
    testWidgets('01q saved long ago ($mode)', skip: skip, (tester) async {
      openedOffline(offline: false, reports: 1, ago: const Duration(hours: 3));
      await shoot(
        tester,
        '01q_map_saved_long_ago',
        MapScreen(api: api(), feed: FakeMapFeed()),
        light: light,
      );
      answered();
      StillBurning.reset();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(ApiClient.signInTimeout);
    });
    testWidgets('01r still burning ($mode)', skip: skip, (tester) async {
      openedOffline(offline: false, reports: 1, ago: const Duration(hours: 3));
      await shoot(
        tester,
        '01r_still_burning',
        MapScreen(api: api(), feed: FakeMapFeed()),
        light: light,
        act: (tester) async {
          unawaited(
            StillBurning.ask(
              tester.element(find.byType(MapScreen)),
              ReportQueue.instance.pending.value.single,
            ),
          );
          await tester.pump();
        },
      );
      answered();
      StillBurning.reset();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(ApiClient.signInTimeout);
    });
    testWidgets('09 detail ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        '09_detail',
        AreaDetailScreen(
          areaId: 'a8',
          here: const LatLng(14.5378, 121.0014),
          api: api(),
        ),
        light: light,
      );
    });
    testWidgets('09c on scene ($mode)', skip: skip, (tester) async {
      // Figma CIT-22: within 100 m while responders are on scene.
      fireOutVoted = false;
      await shoot(
        tester,
        '09c_on_scene',
        AreaDetailScreen(
          areaId: 'a10',
          here: const LatLng(14.5378, 121.0014),
          api: api(),
        ),
        light: light,
      );
    });
    testWidgets('09d vote sent ($mode)', skip: skip, (tester) async {
      // Figma CIT-22B: the vote went in.
      fireOutVoted = true;
      await shoot(
        tester,
        '09d_vote_sent',
        AreaDetailScreen(
          areaId: 'a10',
          here: const LatLng(14.5378, 121.0014),
          api: api(),
        ),
        light: light,
      );
      fireOutVoted = false;
    });
    testWidgets('10 paused ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        '10_paused',
        ReportingPausedScreen(api: api()),
        light: light,
      );
    });
    testWidgets('03b just sent ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        '03b_sent',
        ReportStatusScreen.of(report('a5'), api: api()),
        light: light,
      );
    });
    // Accepted, and nobody has left for it yet (v2.0.15).
    testWidgets('03d accepted ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        '03d_accepted',
        ReportStatusScreen.of(report('a1'), api: api()),
        light: light,
      );
    });
    testWidgets('03c no fire found ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        '03c_no_fire',
        ReportStatusScreen.of(report('a11'), api: api()),
        light: light,
      );
    });
    for (final (name, id, minutes) in [
      ('03e_ringing', 'a12', 0),
      ('03f_no_station', 'a14', 0),
      ('03g_no_answer', 'a13', 7),
    ]) {
      testWidgets('$name ($mode)', skip: skip, (tester) async {
        await shoot(
          tester,
          name,
          ReportStatusScreen.of(report(id, minutes), api: api()),
          light: light,
        );
      });
    }
    testWidgets('07n live, no station ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        '07n_live_no_station',
        LiveUpdateScreen(
          areaId: 'a14',
          lat: 14.5385,
          lng: 121.0014,
          api: api(),
          feed: FakeFeed(),
        ),
        light: light,
      );
    });
    testWidgets('04 alert ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        '04_alert',
        NeighbourAlertScreen(areaId: 'a1', api: api()),
        light: light,
      );
    });
    for (final (name, wire) in const [
      ('04a_alert_cit10', null),
      ('04b_alert_safe', 'safe'),
      ('04c_alert_help', 'need_help'),
      ('04d_alert_away', 'not_in_area'),
    ]) {
      testWidgets('$name ($mode)', skip: skip, (tester) async {
        alertResponse = wire;
        addTearDown(() => alertResponse = null);
        await shoot(
          tester,
          name,
          NeighbourAlertScreen(areaId: 'a9', api: api()),
          light: light,
        );
      });
    }
    // v2.0.12: the same page once the fire is over.
    for (final (name, status, wire) in const [
      ('04e_alert_out', 'post_incident_report', null),
      ('04f_alert_out_help', 'fire_out', 'need_help'),
      ('04g_alert_not_confirmed', 'rejected', null),
    ]) {
      testWidgets('$name ($mode)', skip: skip, (tester) async {
        alertResponse = wire;
        final before = followed['a9']!['status'];
        followed['a9']!['status'] = status;
        addTearDown(() {
          alertResponse = null;
          followed['a9']!['status'] = before;
        });
        await shoot(
          tester,
          name,
          NeighbourAlertScreen(areaId: 'a9', api: api()),
          light: light,
        );
      });
    }
    // Figma C11d: a resident near the fire needs help.
    testWidgets('11 coordinator help ($mode)', skip: skip, (tester) async {
      PlaceNames.clear();
      PlaceNames.lookUp = (_, _) async => const PlaceName(
        street: 'Leveriza Street',
        place: 'Barangay 76, Pasay City',
      );
      await shoot(
        tester,
        '11_coordinator_help',
        Scaffold(
          body: LiveIncidentView(areaId: 'c11', me: coordinator, api: api()),
        ),
        light: light,
      );
    });
    // Figma C11c: the roll call, and residents saying it looks out.
    testWidgets('11c coordinator fire out ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        '11c_coordinator_fire_out',
        Scaffold(
          body: LiveIncidentView(areaId: 'c12', me: coordinator, api: api()),
        ),
        light: light,
        act: (tester) async {
          await tester.drag(find.byType(ListView).last, const Offset(0, -600));
        },
      );
    });
    // Figma COO-11c: on scene, the requests above the alarm level.
    Future<void> toRequests(WidgetTester tester) async {
      await tester.dragUntilVisible(
        find.byKey(const ValueKey('field-action-backup')),
        find.byType(ListView).last,
        const Offset(0, -100),
      );
      await tester.pump(const Duration(milliseconds: 300));
      // The header at the top of the list, as in COO-11c.
      await tester.ensureVisible(
        find.textContaining(t('Unlocked · {label}', {'label': ''})),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> needWater(WidgetTester tester, {bool send = false}) async {
      await toRequests(tester);
      await tester.ensureVisible(
        find.byKey(const ValueKey('field-action-water')),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('field-action-water')));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.enterText(find.byType(TextField).last, '2,000 litres');
      FocusManager.instance.primaryFocus?.unfocus();
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.tap(said('High'));
      await tester.pump(const Duration(milliseconds: 300));
      if (!send) return;
      await tester.tap(said('Send request', caps: true));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('11r coordinator requests ($mode)', skip: skip, (tester) async {
      coRequests = [];
      StaffAccount.current = Map<String, dynamic>.of(coordinator);
      addTearDown(() => StaffAccount.current = null);
      await shoot(
        tester,
        '11r_coordinator_requests',
        Scaffold(
          body: LiveIncidentView(areaId: 'c12', me: coordinator, api: api()),
        ),
        light: light,
        act: toRequests,
      );
    });
    testWidgets('11w coordinator need water ($mode)', skip: skip, (
      tester,
    ) async {
      coRequests = [];
      StaffAccount.current = Map<String, dynamic>.of(coordinator);
      addTearDown(() => StaffAccount.current = null);
      await shoot(
        tester,
        '11w_coordinator_need_water',
        Scaffold(
          body: LiveIncidentView(areaId: 'c12', me: coordinator, api: api()),
        ),
        light: light,
        act: needWater,
      );
    });
    testWidgets('11s coordinator request sent ($mode)', skip: skip, (
      tester,
    ) async {
      coRequests = [];
      StaffAccount.current = Map<String, dynamic>.of(coordinator);
      addTearDown(() => StaffAccount.current = null);
      await shoot(
        tester,
        '11s_coordinator_request_sent',
        Scaffold(
          body: LiveIncidentView(areaId: 'c12', me: coordinator, api: api()),
        ),
        light: light,
        act: (tester) => needWater(tester, send: true),
      );
    });
    testWidgets('05 hotlines ($mode)', skip: skip, (tester) async {
      await shoot(tester, '05_hotlines', const CallScreen(), light: light);
    });
    // "My city" (v1.12.71): a city's own lines under 911, and the picker.
    Future<void> myCity(WidgetTester tester) async {
      await tester.scrollUntilVisible(
        said('My city'),
        120,
        scrollable: find.descendant(
          of: find.byType(FilterChips),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(said('My city'));
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('05c hotlines my city ($mode)', skip: skip, (tester) async {
      SharedPreferences.setMockInitialValues({
        'hotline_city.chosen.v1': 'pasay',
      });
      await shoot(
        tester,
        '05c_hotlines_my_city',
        const CallScreen(),
        light: light,
        act: myCity,
      );
    });
    testWidgets('05d hotlines city picker ($mode)', skip: skip, (tester) async {
      SharedPreferences.setMockInitialValues({
        'hotline_city.chosen.v1': 'pasay',
      });
      await shoot(
        tester,
        '05d_hotlines_city_picker',
        const CallScreen(),
        light: light,
        act: (tester) async {
          await myCity(tester);
          await tester.tap(said('Change city'));
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pump(const Duration(milliseconds: 400));
        },
      );
    });
    testWidgets('a02 sign in ($mode)', skip: skip, (tester) async {
      await shoot(tester, 'a02_sign_in', LoginScreen(api: api()), light: light);
    });
    // A report on the phone, and nobody signed in to send it (v2.0.16).
    testWidgets('a02s sign in to send a report ($mode)', skip: skip, (
      tester,
    ) async {
      openedOffline(reports: 1);
      AccountCheck.instance.stop();
      await shoot(
        tester,
        'a02s_sign_in_to_send',
        LoginScreen(api: api()),
        light: light,
      );
      answered();
    });
    testWidgets('a03 create account ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'a03_create_account',
        RegisterScreen(api: api()),
        light: light,
      );
    });
    testWidgets('a24 check your email ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'a24_check_your_email',
        EmailGateScreen(email: 'm.santos@example.com', api: api()),
        light: light,
      );
    });
    testWidgets('a25 opened on another phone ($mode)', skip: skip, (
      tester,
    ) async {
      await shoot(
        tester,
        'a25_opened_elsewhere',
        const SignedInElsewhereScreen(),
        light: light,
      );
    });
    testWidgets(
      'a25s opened on another phone, report here ($mode)',
      skip: skip,
      (tester) async {
        openedOffline(reports: 1);
        AccountCheck.instance.stop();
        await shoot(
          tester,
          'a25s_opened_elsewhere_report',
          const SignedInElsewhereScreen(),
          light: light,
        );
        answered();
      },
    );
    testWidgets('a26 delete my account ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'a26_delete_account',
        DeleteAccountScreen(api: api()),
        light: light,
      );
    });
    testWidgets('a15 verify account ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'a15_verify_account',
        VerificationScreen(api: api()),
        light: light,
      );
    });
    testWidgets('a16 verify with id ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'a16_verify_with_id',
        NationalIdScreen(api: api()),
        light: light,
      );
    });
    // No Figma frame: COO-09's sheet and COO-10's panel, on foot.
    for (final (name, act)
        in <(String, Future<void> Function(WidgetTester tester)?)>[
          ('14_walk_to_shelter', null),
          (
            '14b_walking',
            (tester) async {
              await tester.tap(find.text(t('Start').toUpperCase()));
              await tester.pump(const Duration(milliseconds: 300));
              // The next second's fix; the map glides to it.
              LivePosition.instance.offer(
                nt.at(0),
                accuracy: 8,
                heading: 0,
                speed: 1,
              );
              await tester.pump(const Duration(seconds: 1));
            },
          ),
          (
            '14c_at_the_shelter',
            (tester) async => LivePosition.instance.offer(
              nt.at(995, east: 1000),
              accuracy: 8,
              heading: 0,
              speed: 1,
            ),
          ),
        ]) {
      testWidgets('$name ($mode)', skip: skip, (tester) async {
        await shoot(
          tester,
          name,
          DirectionsScreen(
            destLat: nt.at(1000, east: 1000).latitude,
            destLng: nt.at(1000, east: 1000).longitude,
            destName: 'Pasay Sports Complex',
            originLat: 14.5378,
            originLng: 121.0014,
            fetchRoute: (from, to, {headingDeg}) async => RouteSet(
              routes: parseRoutes(
                withLengths([
                  nt.lRoute,
                  (
                    points: [
                      nt.at(0),
                      nt.at(0, east: 1000),
                      nt.at(1000, east: 1000),
                    ],
                    steps: [
                      nt.step(
                        'depart',
                        nt.at(0),
                        name: 'P. Burgos Street',
                        distance: 2050,
                      ),
                      nt.step('arrive', nt.at(1000, east: 1000)),
                    ],
                    duration: 1500.0,
                    summary: 'P. Burgos Street',
                    congestion: null,
                    typical: null,
                  ),
                ]),
                walkingPace: kWalkingPace,
              ),
              provider: 'mapbox',
              trafficAware: false,
            ),
            voice: _Quiet(),
          ),
          light: light,
          act: act,
        );
      });
    }
    testWidgets('12 guides ($mode)', skip: skip, (tester) async {
      await shoot(tester, '12_guides', const GuideScreen(), light: light);
    });
    testWidgets('13 guide detail ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        '13_guide_detail',
        GuideDetailScreen(
          article: kGuideArticles.firstWhere((g) => g.startHere),
        ),
        light: light,
      );
    });
    testWidgets('06 profile ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        '06_profile',
        ProfileScreen(api: api()),
        light: light,
      );
    });
    testWidgets('06b profile bottom ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        '06b_profile_bottom',
        ProfileScreen(api: api()),
        light: light,
        act: (tester) async {
          await tester.drag(
            find.byType(Scrollable).first,
            const Offset(0, -4000),
          );
        },
      );
    });
    testWidgets('06r rate RepLiT ($mode)', skip: skip, (tester) async {
      StoreBuild.playOverride = true;
      addTearDown(() => StoreBuild.playOverride = null);
      await shoot(
        tester,
        '06r_rate_row',
        ProfileScreen(api: api()),
        light: light,
        act: (tester) async {
          await tester.scrollUntilVisible(
            said('Help center'),
            120,
            scrollable: find.byType(Scrollable).first,
          );
        },
      );
      final ended = report('a11');
      await ActiveReportStore.start(ended);
      await shoot(
        tester,
        '06r_rate_sheet',
        ReportStatusScreen.of(ended, api: api()),
        light: light,
        act: (tester) async {
          await tester.tap(find.text(t('Done').toUpperCase()));
        },
      );
    });
    // The pages Profile opens. Figma has no frame of these: they follow its
    // components, and Profile's own rows.
    for (final (name, page) in <(String, Widget Function())>[
      ('06n_alerts', () => NotificationsScreen(api: listed())),
      ('06y_your_reports', () => MyReportsScreen(api: listed())),
      ('06h_help_center', () => const HelpCenterScreen()),
      ('06p_change_password', () => ChangePasswordScreen(api: api())),
      (
        '06e_edit_profile',
        () => const EditProfileScreen(
          fullName: 'Maria Santos',
          mobile: '+639171234567',
          dateOfBirth: '1998-04-12',
          gender: 'Female',
        ),
      ),
      ('06e_edit_profile_empty', () => const EditProfileScreen()),
      ('06m_mobile_number', () => PhoneVerifyScreen(api: api())),
      ('06m_mobile_gate', () => PhoneVerifyScreen(api: api(), gate: true)),
      ('06n_alerts_empty', () => NotificationsScreen(api: nothing())),
      ('06n_alerts_error', () => NotificationsScreen(api: down())),
      ('06y_your_reports_empty', () => MyReportsScreen(api: nothing())),
      ('06y_your_reports_error', () => MyReportsScreen(api: down())),
      ('02g_hotlines_signed_out', () => const CallScreen(guest: true)),
    ]) {
      testWidgets('$name ($mode)', skip: skip, (tester) async {
        await shoot(tester, name, page(), light: light);
      });
    }
    testWidgets('06y your reports, further down ($mode)', skip: skip, (
      tester,
    ) async {
      await shoot(
        tester,
        '06y_your_reports_bottom',
        MyReportsScreen(api: listed()),
        light: light,
        act: (tester) async {
          await tester.drag(
            find.byType(Scrollable).first,
            const Offset(0, -4000),
          );
        },
      );
    });
    testWidgets('06l profile language ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        '06l_profile_language',
        ProfileScreen(api: api()),
        light: light,
        act: (tester) async {
          final row = find.byKey(const ValueKey('language-row'));
          await tester.scrollUntilVisible(
            row,
            120,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pump();
          await tester.tap(row);
        },
      );
    });
    testWidgets('06t profile theme ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        '06t_profile_theme',
        ProfileScreen(api: api()),
        light: light,
        act: (tester) async {
          final row = said('Theme');
          await tester.scrollUntilVisible(
            row,
            120,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pump();
          await tester.tap(row);
        },
      );
    });
  }
}

/// Allowed to use the approximate location only.
class _ApproximateGeo extends FakeGeo {
  @override
  Future<LocationAccuracyStatus> getLocationAccuracy() async =>
      LocationAccuracyStatus.reduced;
}

class _RefusedCamera extends CameraPlatform {
  @override
  Future<List<CameraDescription>> availableCameras() async =>
      throw CameraException('CameraAccessDenied', 'Denied.');
}
