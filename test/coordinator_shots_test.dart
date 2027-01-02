import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart' show FlutterMap;
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/widgets/design.dart';
import 'package:replit/alerts/phone_alerts.dart';
import 'package:replit/api/api_client.dart';
import 'package:replit/i18n/fire_names.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/location/live_position.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/location/responder_tracker.dart';
import 'package:replit/models/area_view.dart';
import 'package:replit/models/field_ops.dart' show ArrivalAnswers;
import 'package:replit/models/water_source.dart';
import 'package:replit/navigation/nav_route.dart';
import 'package:replit/navigation/routing_service.dart';
import 'package:replit/navigation/voice_guide.dart';
import 'package:replit/screens/coordinator/add_water_screen.dart';
import 'package:replit/screens/coordinator/area_decision_screen.dart';
import 'package:replit/screens/coordinator/codes_tab.dart';
import 'package:replit/screens/coordinator/coordinator_feed.dart';
import 'package:replit/screens/coordinator/coordinator_shell.dart';
import 'package:replit/screens/coordinator/live_incident.dart';
import 'package:replit/screens/coordinator/my_decisions_screen.dart';
import 'package:replit/screens/coordinator/profile_tab.dart'
    show PermissionsScreen;
import 'package:replit/screens/coordinator/overlap_screen.dart';
import 'package:replit/screens/coordinator/report_detail_screen.dart';
import 'package:replit/screens/directions_screen.dart';
import 'package:replit/screens/subadmin/team_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/updates/update_nudge.dart';
import 'package:replit/widgets/coordinator_kit.dart'
    show ListRow, showFrameSheet;
import 'package:replit/widgets/field_ops.dart';
import 'package:replit/widgets/lane_strip.dart';
import 'package:replit/widgets/maneuver_arrow.dart';
import 'package:replit/widgets/map_marker.dart';
import 'package:replit/widgets/place_sheet.dart';
import 'package:replit/widgets/sheet_grip.dart';
import 'package:replit/widgets/staff_shell.dart' show StaffAccount;
import 'package:replit/widgets/water_source_sheet.dart';

import 'navigation_test.dart' as nt;
import 'drawing_words.dart';
import 'photo_http.dart';
import 'real_font.dart';
import 'risk_rows.dart';
import 'sent_names.dart';

/// A phone that stands still, 8 m accurate.
/// Inside a building: location is on, and finds nothing.
class _LostGeo extends _StillGeo {
  _LostGeo(this.last);

  final LatLng? last;

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) =>
      Completer<Position>().future;

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => switch (last) {
    null => null,
    final at => Position(
      latitude: at.latitude,
      longitude: at.longitude,
      timestamp: DateTime.now().subtract(const Duration(minutes: 40)),
      accuracy: 20,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    ),
  };
}

class _StillGeo extends GeolocatorPlatform {
  static final Position here = Position(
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

class _Quiet extends VoiceGuide {
  @override
  Future<void> speak(String text) async {}

  @override
  Future<void> stop() async {}
}

/// Design review only: draws the Coordinator's own screens (Figma 06 ·
/// Coordinator Experience, COO-01 to COO-22) to PNGs in $SHOTS_DIR, at the
/// frame size (402 × 874), dark and light. The report and the CIAR are
/// ciar_shots_test's; the roll call and the requests design_shots_test's.
/// Skipped unless SHOTS_DIR is set, so the normal suite never runs it.
/// SHOTS_LANG=tl draws them in Tagalog.
void main() {
  final out = Platform.environment['SHOTS_DIR'];
  final skip = out == null;
  final tagalog = Platform.environment['SHOTS_LANG'] == 'tl';
  final now = DateTime.now().toUtc();
  String ago(int minutes) =>
      now.subtract(Duration(minutes: minutes)).toIso8601String();

  const me = {
    'id': 'me',
    'role': 'sub_admin',
    'agency_type': 'fire_volunteer',
    'organization_name': 'Pasay Fire Volunteers',
    'full_name': 'Capt. R. Alonzo',
    'primary_org_id': 'o1',
  };

  Map<String, dynamic> area(
    String id,
    String name,
    String status, {
    int reports = 3,
    double score = 0.46,
    String band = 'medium',
    int minutes = 2,
    double north = 0,
    double east = 0,
    String? alarm,
    String? fireType,
    List<String> asked = const ['fire_volunteer', 'medical'],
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
    'n_score': reports / 10,
    's_score': 0.64,
    'v_score': 0.42,
    'active_dispatch_count': const {'en_route', 'arrived'}.contains(status)
        ? 2
        : 0,
    'alarm_level': alarm,
    if (alarm != null) ...{
      'alarm_level_set_at': ago(1),
      'alarm_level_set_by_org': 'BFP Pasay',
      'alarm_level_set_by_name': 'SFO2 M. Reyes',
    },
    'fire_type': fireType,
    if (fireType != null) ...{
      'fire_subtype': 'Residential',
      'fire_type_org_id': 'o1',
      'fire_type_org_name': 'Pasay Fire Volunteers',
      'fire_type_set_by_name': 'Capt. R. Alonzo',
      'fire_type_set_at': ago(3),
    },
    'reported_at': ago(minutes),
    'verified_at': status == 'reported' ? null : ago(minutes - 1),
    'verified_by_name': status == 'reported' ? null : 'Capt. R. Alonzo',
    'verified_by_organization': 'Pasay Fire Volunteers',
    'verified_by_agency': 'fire_volunteer',
    'arrived_at': const {'arrived', 'fire_out'}.contains(status)
        ? ago(4)
        : null,
    'resolved_at': status == 'post_incident_report' ? ago(60 * 16) : null,
    'requested_agencies': asked,
    'accepted_agencies': status == 'reported' ? [] : ['fire_volunteer'],
    'declined_at': null,
    'updated_at': ago(1),
  };

  // Figma COO-01 to COO-03 and COO-08: two to decide, two running, two owed.
  Map<String, Map<String, dynamic>> fires() => {
    'a1': area('a1', 'Near F. Victor Street', 'reported', north: 300),
    'a2': area(
      'a2',
      'Near Tramo Street',
      'reported',
      reports: 2,
      score: 0.30,
      band: 'low',
      minutes: 11,
      north: 220,
      asked: ['fire_volunteer'],
    ),
    'a3': area(
      'a3',
      'Near F. Victor Street',
      'en_route',
      minutes: 9,
      north: 420,
      east: 160,
      alarm: 'positive_fire_alarm',
    ),
    'a4': area(
      'a4',
      'Taft Avenue corner Gil Puyat Avenue',
      'arrived',
      reports: 4,
      band: 'high',
      score: 0.81,
      minutes: 22,
      north: -260,
      east: -180,
      alarm: 'third_alarm',
      fireType: 'structural',
    ),
    'a5': area(
      'a5',
      'Near Libertad Street',
      'post_incident_report',
      minutes: 60 * 18,
      fireType: 'structural',
    ),
    'a6': area(
      'a6',
      'Near Harrison Street',
      'post_incident_report',
      minutes: 60 * 21,
      fireType: 'electrical',
    ),
  };

  // Figma's own sources, and what most of the real ones are like: from a
  // public map, with no code, street or check.
  final water = {
    '/map/hydrants': [
      {
        'id': 'h1',
        'code': 'H-074',
        'latitude': 14.5391,
        'longitude': 121.0021,
        'address': 'Taft Avenue corner F. Victor Street, Barangay 76',
        'effective_status': 'operational',
        'verified': true,
        'ground_truth_at': ago(125),
        'ground_truth_notes': 'Weak flow at 8 PM.',
        'checked_by_org': 'BFP Pasay',
      },
      {
        'id': 'h2',
        'code': null,
        'latitude': 14.5352,
        'longitude': 121.0040,
        'address': 'Pasay City',
        'effective_status': 'unknown',
        'verified': false,
      },
    ],
    '/map/bodies-of-water': [
      {
        'id': 'w1',
        'name': 'Libertad canal',
        'latitude': 14.5400,
        'longitude': 121.0062,
        'water_type': 'canal',
        'is_accessible': true,
      },
    ],
    '/map/underground-cisterns': [
      {
        'id': 'c1',
        'code': 'C-03',
        'name': 'Barangay 76 cistern',
        'latitude': 14.5344,
        'longitude': 120.9986,
        'address': 'Taft Avenue corner F. Victor Street, Barangay 76',
        'status': 'non_operational',
        'verified': true,
        'ground_truth_at': ago(3 * 24 * 60),
        'checked_by_org': 'Malibay Volunteer Fire Brigade',
        'capacity_liters': 40000,
      },
      {
        'id': 'c2',
        'code': 'C-07',
        'name': 'Cuneta Avenue cistern',
        'latitude': 14.5421,
        'longitude': 120.9971,
        'address': 'Cuneta Avenue, Barangay 40',
        'status': 'unknown',
        'verified': false,
      },
    ],
    '/map/evacuation-sites': [
      {
        'id': 'e1',
        'name': 'Barangay 76 covered court',
        'latitude': 14.5388,
        'longitude': 120.9998,
        'city': 'Pasay City',
        'has_roof': true,
      },
      {
        'id': 'e2',
        'name': 'Basketball court',
        'latitude': 14.5361,
        'longitude': 121.0021,
        'address': 'Protacio Street, Barangay 78',
        'city': 'Pasay City',
        'has_roof': false,
      },
    ],
    '/map/facilities': [
      {
        'id': 'f1',
        'kind': 'fire_station',
        'name': 'Pasay City Central Fire Station',
        'latitude': 14.5372,
        'longitude': 120.9991,
        'city': 'Pasay City',
      },
      {
        'id': 'f2',
        'kind': 'police_station',
        'name': 'Pasay City Police Station',
        'latitude': 14.5383,
        'longitude': 121.0040,
        'city': 'Pasay City',
      },
      {
        'id': 'f3',
        'kind': 'hospital',
        'name': 'Pasay City General Hospital',
        'latitude': 14.5406,
        'longitude': 121.0032,
        'address': 'P. Burgos Street, Barangay 71',
        'city': 'Pasay City',
      },
    ],
  };

  List<Map<String, dynamic>> units() => [
    for (final (i, (truck, name, arrived)) in [
      ('Tanker 1', 'J. Pineda', true),
      ('Rescue 2', 'A. Villanueva', false),
    ].indexed)
      {
        'id': 'd$i',
        'responder_id': 'r$i',
        'responder_name': name,
        'status': 'active',
        'arrived_at': arrived ? ago(4) : null,
        'dispatched_at': ago(12),
        'vehicle_name': truck,
        'organization_id': 'o1',
        'organization_name': 'Pasay Fire Volunteers',
        'agency_type': 'fire_volunteer',
      },
  ];

  final audit = [
    // Figma COO-16's own rows, and one more in another month.
    for (final (i, (action, name, fire, minutes)) in [
      ('incident.verify', 'Near F. Victor Street', 'structural', 5),
      ('incident.resolve', 'Near Harrison Street', 'electrical', 60 * 27),
      ('incident.reject', 'Near Leveriza Street', null, 60 * 50),
      ('incident.decline', 'Near Dolores Street', null, 60 * 74),
      ('area.keep_separate', 'Near Tramo Street', null, 60 * 24 * 40),
    ].indexed)
      {
        'id': 'l$i',
        'action': action,
        'area_id': 'x$i',
        'area_designation': sentName(name),
        'area_fire_type': fire,
        'actor_agency': 'fire_volunteer',
        if (action == 'incident.decline')
          'metadata': {'narrative': 'Steam from a dryer vent.'},
        'created_at': ago(minutes),
      },
    {
      'id': 'l9',
      'action': 'incident.post_incident_report',
      'area_id': 'x1',
      'created_at': ago(60 * 26),
    },
  ];

  http.Response json(Object body) => http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  ApiClient api({
    Map<String, Map<String, dynamic>>? areas,
    Future<http.Response> Function()? list,
    List<Map<String, dynamic>>? team,
    Future<http.Response> Function()? teamList,
    List<Map<String, dynamic>>? overlaps,
    bool emailFails = false,
    int fireOutVotes = 0,
    List<Map<String, dynamic>> barangays = const [],
    List<Map<String, dynamic>>? dispatches,
  }) {
    final known = areas ?? fires();
    // On-scene requests: a new one joins the list.
    final asked = <Map<String, dynamic>>[];
    // Accounts made while the screen is up.
    final created = <Map<String, dynamic>>[];
    return ApiClient(
      client: MockClient((req) async {
        final p = req.url.path;
        if (p == '/incidents') {
          return list == null
              ? json([
                  for (final a in known.values)
                    if (a['status'] != 'post_incident_report') a,
                ])
              : list();
        }
        if (p == '/post-incident-reports/owed') {
          return json([
            for (final a in known.values)
              if (a['status'] == 'post_incident_report') a,
          ]);
        }
        if (p == '/areas/overlaps/pending') {
          return json(
            overlaps ??
                [
                  {
                    'id': 'o1',
                    'area_a_id': 'a1',
                    'area_b_id': 'a2',
                    'area_a_designation': sentName('Near F. Victor Street'),
                    'area_b_designation': sentName('Near Tramo Street'),
                    'distance_m': 80,
                    'expires_at': now
                        .add(const Duration(minutes: 4))
                        .toIso8601String(),
                  },
                ],
          );
        }
        if (water[p] case final rows?) return json(rows);
        if (p == '/map/barangays') return json(barangays);
        if (p == '/incidents/n1/reports') {
          return json([
            {
              'id': 'r0',
              'photo_url': 'https://example.com/new.jpg',
              'notes':
                  'Smoke from the second floor, two houses from the corner. '
                  'There are people inside.',
              'created_at': ago(0),
            },
          ]);
        }
        if (p.endsWith('/reports')) {
          return json([
            for (final (i, percent) in [90, 50, 100].indexed)
              {
                'id': 'r$i',
                'reporter_name': 'Citizen ${i + 1}',
                'photo_url': i == 1 ? null : 'https://example.com/$i.jpg',
                'device_lat': 14.5378,
                'device_lng': 121.0014,
                'has_exif': i != 1,
                'gps_discrepancy_flag': false,
                'user_verified_percent': percent,
                'selected_agencies': ['fire_volunteer', if (i == 0) 'medical'],
                'created_at': ago(3 - i),
              },
          ]);
        }
        if (p.endsWith('/dispatches')) return json(dispatches ?? units());
        if (p.endsWith('/responders/locations')) return json([]);
        if (p.endsWith('/requests')) {
          if (req.method != 'POST') return json(asked);
          final made = {
            'id': 'q${asked.length}',
            'area_id': p.split('/')[2],
            'status': 'sent',
            'requested_by': me['id'],
            'requested_by_name': me['full_name'],
            'organization_id': me['primary_org_id'],
            'created_at': ago(0),
            ...jsonDecode(req.body) as Map<String, dynamic>,
          };
          asked.add(made);
          return json(made);
        }
        if (p.endsWith('/roll-call')) {
          return json({
            'safe': 12,
            'need_help': 0,
            'not_in_area': 4,
            'updated_at': ago(1),
            'help_visible': true,
            'help': <Object>[],
            'fire_out_votes': fireOutVotes,
            'fire_out_window_minutes': 10,
          });
        }
        if (p == '/equipment') {
          return json([
            {'id': 'e1', 'name': 'Tanker 1', 'category': 'fire_truck'},
            {'id': 'e2', 'name': 'Engine 2', 'category': 'fire_truck'},
            {'id': 'e3', 'name': 'Rescue 2', 'category': 'vehicle'},
          ]);
        }
        if (p.startsWith('/fire-codes/')) {
          return json({
            'id': 'p1',
            'pressed_at': ago(0),
            'pressed_by_name': 'Ana Cruz',
          });
        }
        if (p == '/fire-codes') {
          return json([
            for (final (i, (code, name, what)) in [
              (
                'FC-1',
                'On Scene / Arrived',
                'Responding unit has arrived at the incident.',
              ),
              (
                'FC-2',
                'Fire Under Control',
                'Fire is contained and no longer spreading.',
              ),
              ('FC-3', 'Fire Out', 'Fire has been extinguished.'),
              (
                'FC-4',
                'Overhauling',
                'Checking for and extinguishing hidden/residual fire.',
              ),
              ('FC-5', 'Returning to Station', 'Unit is returning to base.'),
              (
                'FC-6',
                'Water Supply Needed',
                'Additional water source/tanker required.',
              ),
              (
                'FC-7',
                'Additional Units Needed',
                'Request for more responding units.',
              ),
              (
                'FC-8',
                'Possible Casualty',
                'Possible injured person(s) at the scene.',
              ),
            ].indexed)
              {
                'id': 'c$i',
                'code_number': code,
                'name': name,
                'description': what,
                'display_order': i,
                'is_active': true,
              },
          ]);
        }
        if (p == '/audit-logs') return json(audit);
        if (p.endsWith('/email-preview')) {
          return json({'email': 'dsoriano.firres@replit.com'});
        }
        if (p.endsWith('/reset-password')) {
          return json({
            'responder': {'full_name': 'M. Bautista'},
            'email': 'mbautista.firres@replit.com',
            'temporary_password': 'Tanker-4821-Sampaguita',
          });
        }
        if (p == '/team/responders' && req.method == 'POST') {
          final made = {
            'id': 'r9',
            'full_name': 'D. Soriano',
            'email': 'dsoriano.firres@replit.com',
            'personal_email': 'd.soriano@gmail.com',
            'is_active': true,
            'responding': false,
            'signed_in': false,
            'created_at': ago(0),
          };
          created.add(made);
          return json({
            'responder': made,
            'email': made['email'],
            'temporary_password': null,
            'personal_email': made['personal_email'],
            'invite_email_sent': !emailFails,
            if (emailFails)
              'detail':
                  'The account is ready, but the email to '
                  'd.soriano@gmail.com could not be sent. They can use '
                  '“Forgot password?” on the app with '
                  'dsoriano.firres@replit.com or d.soriano@gmail.com.',
          });
        }
        if (p == '/team/responders') {
          return teamList != null
              ? teamList()
              : json(
                  team ??
                      [
                        for (final (i, (name, title, truck)) in [
                          ('M. Bautista', 'Driver', 'Tanker 1'),
                          ('J. Pineda', 'Nozzle', 'Tanker 1'),
                          ('R. Cruz', 'Hose', 'Rescue 2'),
                          ('A. Villanueva', 'Medic', 'Rescue 2'),
                          ('K. Ramos', null, null),
                        ].indexed)
                          {
                            'id': 'r$i',
                            'full_name': name,
                            'email': 'unit$i.firres@replit.com',
                            'personal_email': 'unit$i@gmail.com',
                            'agency_type': 'fire_volunteer',
                            'title': title,
                            'last_vehicle': truck,
                            'signed_in': title != null,
                            'is_active': true,
                            'responding': i == 1,
                            'created_at': ago(42),
                          },
                        ...created,
                      ],
                );
        }
        if (p.contains('unread-count')) return json({'count': 1});
        if (p.startsWith('/incidents/') || p.startsWith('/areas/')) {
          return json(known[p.split('/')[2]] ?? {});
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
    SharedPreferences.setMockInitialValues({});
    if (!skip) {
      LanguageChoice.current.value = tagalog ? AppLanguage.tl : AppLanguage.en;
    }
    addTearDown(() => LanguageChoice.current.value = AppLanguage.en);
    GeolocatorPlatform.instance = _StillGeo();
    PlaceNames.clear();
    PlaceNames.lookUp = (lat, _) async => PlaceName(
      street: lat > 14.5400 ? 'F. Victor Street' : 'Tramo Street',
      place: lat > 14.5400
          ? 'Barangay 76, Pasay City'
          : 'Barangay 60, Pasay City',
    );
    HelpAlertCard.actedOn.clear();
    ArrivalAnswers.clear();
    StaffAccount.current = Map<String, dynamic>.of(me);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => Directory.systemTemp.path,
        );
  });

  tearDown(() => StaffAccount.current = null);

  Future<void> shoot(
    WidgetTester tester,
    String name,
    Widget Function(ApiClient api) screen, {
    required bool light,
    ApiClient? client,
    Future<void> Function(WidgetTester tester)? act,
    bool midway = false,
  }) async {
    drawingPhone(tester);
    addTearDown(tester.view.reset);
    // Shadows as the phone draws them, not a test's hard shapes.
    debugDisableShadows = false;
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(light ? AppPalette.light : AppPalette.dark),
          home: screen(client ?? api()),
        ),
      ),
    );
    Future<void> wait([int frames = 12]) async {
      for (var i = 0; i < frames; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (i % 3 == 0) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
        }
      }
    }

    await wait();
    if (act != null) {
      await act(tester);
      if (!midway) await wait(8);
    }
    await tester.runAsync(() async {
      for (final element in find.byType(Image).evaluate()) {
        final image = (element.widget as Image).image;
        if (image is NetworkImage) continue;
        await precacheImage(image, element);
      }
    });
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final ui.Image image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File(
        '$out/${name}_${light ? 'light' : 'dark'}.png',
      ).writeAsBytesSync(bytes!.buffer.asUint8List());
    });
    writeWords('$out/${name}_${light ? 'light' : 'dark'}.txt');
    await ResponderTracker.instance.stop();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    debugDisableShadows = true;
  }

  Widget shell(ApiClient c, [CoordinatorTab tab = CoordinatorTab.queue]) =>
      CoordinatorShell(me: me, api: c, startOn: tab);

  /// A screen that opens a sheet over itself.
  Widget over(Future<void> Function(BuildContext context) open) =>
      _Opens(open: open);

  WaterSource source(String layer, int i) => WaterSource.from(
    layer == '/map/hydrants'
        ? WaterKind.hydrant
        : layer == '/map/underground-cisterns'
        ? WaterKind.cistern
        : WaterKind.water,
    water[layer]![i],
  )!;

  final court = water['/map/evacuation-sites']!.last;
  final hospital = water['/map/facilities']!.last;

  for (final light in [false, true]) {
    final mode = light ? 'light' : 'dark';

    void draw(
      String name,
      Widget Function(ApiClient c) screen, {
      ApiClient Function()? client,
      Future<void> Function(WidgetTester tester)? act,
      bool midway = false,
    }) => testWidgets('$name ($mode)', skip: skip, (tester) async {
      LivePosition.instance.here.value = const LatLng(14.5378, 121.0014);
      addTearDown(() => LivePosition.instance.here.value = null);
      await shoot(
        tester,
        name,
        screen,
        light: light,
        client: client?.call(),
        act: act,
        midway: midway,
      );
    });

    /// A thumb on [button] for a bit over half of the hold, and still there
    /// as the picture is taken (v2.0.9).
    Future<void> hold(WidgetTester tester, Finder button) async {
      await tester.ensureVisible(button);
      await tester.pump(const Duration(milliseconds: 400));
      final thumb = await tester.startGesture(tester.getCenter(button));
      addTearDown(thumb.up);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 520));
    }

    // Opened without internet (v2.0.16): every tab, with nothing to show yet.
    for (final tab in CoordinatorTab.values) {
      if (tab == CoordinatorTab.report) continue;
      draw(
        'c00_no_internet_${tab.name}',
        (c) => shell(c, tab),
        client: () => ApiClient(
          client: MockClient(
            (_) async => throw http.ClientException('no signal'),
          ),
        ),
      );
    }
    // Queue: COO-01 to COO-03 and its states.
    draw('c01_queue', shell);
    // On the file of the old download page (v2.0.18).
    draw(
      'c01u_queue_outdated',
      shell,
      act: (tester) async {
        UpdateNudge.outdated.value = true;
        addTearDown(UpdateNudge.reset);
        await tester.pump();
      },
    );
    draw(
      'c01l_queue_loading',
      shell,
      client: () => api(list: () => Completer<http.Response>().future),
    );
    draw(
      'c01e_queue_empty',
      shell,
      client: () => api(areas: const {}, overlaps: const []),
    );
    draw(
      'c01x_queue_error',
      shell,
      client: () => api(
        list: () async => http.Response('{"detail":"down"}', 500),
        overlaps: const [],
      ),
    );
    draw(
      'c02_queue_active',
      shell,
      act: (tester) => tester.tap(find.text(t('Active'))),
    );
    draw(
      'c03_queue_to_file',
      shell,
      act: (tester) => tester.tap(find.text(t('To file')).first),
    );

    // Fires of another city, after this station's own (v2.0.13).
    Map<String, Map<String, dynamic>> elsewhere() => {
      'm1': inMakati(
        area('m1', '', 'reported', reports: 2, north: 2600, east: 2900),
      ),
      'm2': inMakati(
        area(
          'm2',
          '',
          'arrived',
          minutes: 31,
          north: 2100,
          east: 3300,
          alarm: 'first_alarm',
        ),
      ),
    };
    ApiClient both() =>
        api(areas: {...fires(), ...elsewhere()}, overlaps: const []);
    Future<void> toTheEnd(WidgetTester tester) => tester.dragFrom(
      tester.getCenter(find.byType(ListView).first),
      const Offset(0, -900),
    );
    draw('c01o_queue_other_cities', shell, client: both, act: toTheEnd);
    draw(
      'c01p_queue_only_other_cities',
      shell,
      client: () => api(areas: elsewhere(), overlaps: const []),
    );
    draw(
      'c02o_queue_active_other_cities',
      shell,
      client: both,
      act: (tester) async {
        await tester.tap(find.text(t('Active')));
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await toTheEnd(tester);
      },
    );
    draw(
      'c04o_decision_other_city',
      (c) => AreaDecisionScreen(areaId: 'm1', me: me, api: c),
      client: both,
    );
    draw(
      'c08p_map_other_city',
      (c) => shell(c, CoordinatorTab.map),
      client: both,
      act: (tester) =>
          tester.drag(find.byKey(SheetGrip.handleKey), const Offset(0, -420)),
    );

    // The decision: COO-04 to COO-06.
    Widget decision(ApiClient c) =>
        AreaDecisionScreen(areaId: 'a1', me: me, api: c);
    draw('c04_decision', decision);
    draw(
      'c04b_decision_scrolled',
      decision,
      // From under the map: a drag on it moves the map.
      act: (tester) => tester.dragFrom(
        tester.getCenter(find.text(t('Confidence')).first),
        const Offset(0, -700),
      ),
    );
    draw(
      'c05_accept',
      decision,
      act: (tester) =>
          tester.tap(find.text(t('Accept').toUpperCase()).hitTestable().first),
    );
    draw(
      'c05b_accept_going',
      decision,
      act: (tester) async {
        await tester.tap(
          find.text(t('Accept').toUpperCase()).hitTestable().first,
        );
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text(t('I am going too')));
      },
    );
    draw(
      'c05c_accept_on_another_fire',
      decision,
      act: (tester) async {
        ResponderTracker.instance.sharingFor.value = 'elsewhere';
        addTearDown(() => ResponderTracker.instance.sharingFor.value = null);
        await tester.tap(
          find.text(t('Accept').toUpperCase()).hitTestable().first,
        );
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text(t('I am going too')));
      },
    );
    // v2.0.17: what the report says of its place.
    Map<String, Map<String, dynamic>> rough() => {
      'a1': {...fires()['a1']!, 'place_exact_to_m': 1800},
      'a2': {...fires()['a2']!, 'place_by_hand': true, 'written_at': ago(95)},
    };
    draw(
      'c24_queue_rough_place',
      shell,
      client: () => api(areas: rough(), overlaps: const []),
    );
    for (final id in ['a1', 'a2']) {
      draw(
        'c24_decision_rough_place_$id',
        (c) => AreaDecisionScreen(areaId: id, me: me, api: c),
        client: () => api(areas: rough(), overlaps: const []),
      );
    }
    // v2.0.18: an app on the reporter's phone made it up.
    draw(
      'c24m_decision_made_up_place',
      (c) => AreaDecisionScreen(areaId: 'a1', me: me, api: c),
      client: () => api(
        areas: {
          'a1': {...fires()['a1']!, 'place_mocked': true},
        },
        overlaps: const [],
      ),
    );
    draw(
      'c24n_report_made_up_place',
      (_) => ReportDetailScreen(
        number: 1,
        report: {
          'id': 'r1',
          'reporter_name': 'Ana Cruz',
          'device_lat': 14.5378,
          'device_lng': 121.0014,
          'device_gps_accuracy_m': 1.0,
          'place_mocked': true,
          'user_verified_percent': 65,
          'selected_agencies': ['fire_volunteer'],
          'notes': 'Smoke from the second floor',
          'created_at': ago(2),
        },
      ),
    );
    draw(
      'c22_queue_alerts_off',
      shell,
      act: (_) async {
        PhoneAlerts.trouble.value = AlertTrouble.off;
        addTearDown(() => PhoneAlerts.trouble.value = null);
      },
    );
    Future<void> reject(WidgetTester tester) => tester.tap(
      find.text(t('Reject this incident').toUpperCase()).hitTestable().first,
    );
    draw('c06_reject', decision, act: reject);
    draw(
      'c06h_reject_held',
      decision,
      midway: true,
      act: (tester) async {
        await reject(tester);
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 150));
        }
        await tester.tap(find.text(t('Not an emergency')));
        await tester.pump(const Duration(milliseconds: 300));
        await hold(tester, find.text(t('Hold to reject').toUpperCase()));
      },
    );
    draw(
      'c06b_reject_prank',
      decision,
      act: (tester) async {
        Future<void> settle() async {
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 150));
          }
        }

        await reject(tester);
        await settle();
        await tester.tap(find.text(t('Prank or misuse')));
        await settle();
        await tester.drag(
          find.text(t('Prank or misuse')),
          const Offset(0, -900),
        );
        await settle();
        await tester.enterText(
          find.byType(TextField).last,
          'No fire at the address, and the photo was from the internet',
        );
        FocusManager.instance.primaryFocus?.unfocus();
      },
    );

    // Two fires that may be one: COO-07.
    draw(
      'c07_overlap',
      (c) => _Fed(
        feed: CoordinatorFeed(me: me, api: c),
        builder: (feed) =>
            OverlapScreen(overlap: feed.overlaps.first, feed: feed),
      ),
    );

    // Map: COO-08; with Fires off and all the water on, COO-19.
    draw('c08_map', (c) => shell(c, CoordinatorTab.map));
    // A long name stands in full, and the buttons under it (v2.0.14).
    draw(
      'c08l_map_long_name',
      (c) => CoordinatorShell(
        me: {...me, 'organization_name': 'Testing Fire Volunteers Pasay'},
        api: c,
        startOn: CoordinatorTab.map,
      ),
    );
    draw(
      'c08r_map_risk',
      (c) => shell(c, CoordinatorTab.map),
      client: () => api(barangays: riskRows),
    );
    // Fires that come in while the map is open (v2.0.9): it goes to the
    // newest, unless its reader has just moved it.
    for (final (name, moved) in [
      ('c08n_new_fire', false),
      ('c08o_new_fires_busy', true),
    ]) {
      var told = false;
      testWidgets('$name ($mode)', skip: skip, (tester) async {
        LivePosition.instance.here.value = const LatLng(14.5378, 121.0014);
        addTearDown(() => LivePosition.instance.here.value = null);
        await withPhotos(
          File('assets/tutorial/practice_photo.png').readAsBytesSync(),
          () => shoot(
            tester,
            name,
            (c) => shell(c, CoordinatorTab.map),
            light: light,
            client: api(
              list: () async => json([
                if (told)
                  area(
                    'n1',
                    'Near General Santos Avenue',
                    'reported',
                    reports: 1,
                    minutes: 0,
                    north: 1450,
                    east: 900,
                  ),
                if (told && moved)
                  area('n2', 'Near Tramo Street', 'reported', north: -900),
                ...fires().values,
              ]),
            ),
            act: (tester) async {
              if (moved) {
                await tester.drag(find.byType(FlutterMap), const Offset(30, 9));
              }
              told = true;
              await tester.runAsync(
                tester
                    .state<CoordinatorShellState>(find.byType(CoordinatorShell))
                    .feed
                    .load,
              );
              for (var i = 0; i < 12; i++) {
                await tester.pump(const Duration(milliseconds: 100));
              }
            },
          ),
        );
      });
    }
    draw(
      'c08m_map_layers',
      (c) => shell(c, CoordinatorTab.map),
      act: (tester) async => tester.tap(find.byTooltip(t('Map layers'))),
    );
    draw(
      'c19_water',
      (c) => shell(c, CoordinatorTab.map),
      act: (tester) async {
        await tester.tap(find.byTooltip(t('Map layers')));
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        for (final layer in ['Fires', 'Water', 'Cisterns']) {
          final row = find.widgetWithText(ListRow, t(layer));
          await tester.ensureVisible(row);
          await tester.pump();
          await tester.tap(row);
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.tap(find.byKey(FrozenHandleSheet.closeKey));
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.drag(
          find.byKey(SheetGrip.handleKey),
          const Offset(0, -150),
        );
      },
    );

    // The roads to choose from: COO-09, one that waits, and none (R06e).
    Widget roads(Future<RouteSet> Function() answer) => DirectionsScreen(
      destLat: nt.at(1395, east: 1141).latitude,
      destLng: nt.at(1395, east: 1141).longitude,
      destName: sentName('Near F. Victor Street'),
      to: DirectionsTo.fire,
      choose: true,
      originLat: 14.5378,
      originLng: 121.0014,
      fetchRoute: (from, to, {headingDeg}) => answer(),
      voice: _Quiet(),
      run: FireRun(
        areaId: 'a3',
        areaName: sentName('Near F. Victor Street'),
        place: 'F. Victor Street, Barangay 76 Zone 10, Pasay',
        street: 'F. Victor Street',
        markArrived: (_) async {},
        readArea: (_) async => {
          ...fires()['a3']!,
          'centroid_lat': nt.at(1395, east: 1141).latitude,
          'centroid_lng': nt.at(1395, east: 1141).longitude,
        },
      ),
    );
    draw(
      'c09_route_choice',
      (c) => roads(
        () async => RouteSet(
          routes: parseRoutes(
            nt.answer([
              for (final (road, minutes, points) in [
                (
                  'Taft Avenue',
                  6,
                  [
                    nt.at(0),
                    nt.at(380),
                    nt.at(634, east: 444),
                    nt.at(1078, east: 444),
                    nt.at(1395, east: 1141),
                  ],
                ),
                (
                  'F. B. Harrison Street',
                  7,
                  [
                    nt.at(0),
                    nt.at(444, east: -200),
                    nt.at(1100, east: -200),
                    nt.at(1395, east: 1141),
                  ],
                ),
                (
                  'Libertad Street',
                  8,
                  [
                    nt.at(0),
                    nt.at(190, east: 888),
                    nt.at(824, east: 1331),
                    nt.at(1395, east: 1141),
                  ],
                ),
              ])
                (
                  points: points,
                  steps: [
                    nt.step(
                      'depart',
                      points.first,
                      name: road,
                      distance: 2100,
                      duration: minutes * 60.0,
                    ),
                    nt.step('arrive', points.last),
                  ],
                  duration: minutes * 60.0,
                  summary: road,
                  congestion: null,
                  typical: null,
                ),
            ]),
          ),
          provider: 'mapbox',
          trafficAware: false,
        ),
      ),
    );
    draw(
      'c09l_route_finding',
      (c) => roads(() => Completer<RouteSet>().future),
    );
    draw('c09x_route_failed', (c) => roads(() async => throw 'no road'));

    // Navigation: COO-10, and the responder's RES-06 to RES-07, a street and
    // a half from the fire so both show.
    const north = 110.0, east = 81.0;
    final taft = (
      points: [
        nt.at(0),
        nt.at(40),
        nt.at(60, east: east),
        nt.at(north, east: east),
      ],
      steps: [
        nt.step(
          'depart',
          nt.at(0),
          name: 'F. B. Harrison Street',
          distance: 200,
          duration: 100,
        ),
        nt.step(
          'turn',
          nt.at(40),
          modifier: 'right',
          name: 'Taft Avenue',
          distance: 220,
          duration: 100,
        ),
        nt.step(
          'turn',
          nt.at(60, east: east),
          modifier: 'left',
          name: 'Libertad Street',
          distance: 230,
          duration: 100,
        ),
        nt.step('arrive', nt.at(north, east: east)),
      ],
      duration: 300.0,
      summary: 'Taft Avenue',
      congestion: null,
      typical: null,
    );
    final harrison = (
      points: [
        nt.at(0),
        nt.at(15, east: -58),
        nt.at(70, east: -58),
        nt.at(north, east: east),
      ],
      steps: [
        nt.step(
          'depart',
          nt.at(0),
          name: 'Harrison St',
          distance: 700,
          duration: 260,
        ),
        nt.step('arrive', nt.at(north, east: east)),
      ],
      duration: 360.0,
      summary: 'Harrison St',
      congestion: null,
      typical: null,
    );
    void drive(
      String name,
      Future<RouteSet> Function(int asked, RouteSet Function(List<dynamic>) set)
      roads, {
      Future<void> Function(WidgetTester tester)? then,
      String Function()? status,
    }) {
      var asked = 0;
      RouteSet set(List<dynamic> routes) => RouteSet(
        routes: parseRoutes(nt.answer(routes.cast())),
        provider: 'mapbox',
        trafficAware: true,
      );
      draw(
        name,
        (c) => DirectionsScreen(
          destLat: nt.at(north, east: east).latitude,
          destLng: nt.at(north, east: east).longitude,
          destName: sentName('Near F. Victor Street'),
          to: DirectionsTo.fire,
          originLat: 14.5378,
          originLng: 121.0014,
          fetchRoute: (from, to, {headingDeg}) => roads(asked++, set),
          voice: _Quiet(),
          run: FireRun(
            areaId: 'a3',
            areaName: sentName('Near F. Victor Street'),
            place: 'F. Victor Street, Barangay 76 Zone 10, Pasay',
            street: 'F. Victor Street',
            markArrived: (_) async {},
            readArea: (_) async => {
              ...fires()['a3']!,
              'status': ?status?.call(),
              'centroid_lat': nt.at(north, east: east).latitude,
              'centroid_lng': nt.at(north, east: east).longitude,
            },
          ),
        ),
        act: (tester) async {
          // Over, the page has ended the sharing itself.
          if (status == null) {
            ResponderTracker.instance.sharingFor.value = 'a3';
          }
          addTearDown(() => ResponderTracker.instance.sharingFor.value = null);
          // Touched, or a driver's panel folds itself after three seconds.
          final touch = await tester.startGesture(
            tester.getCenter(
              find.byKey(ValueKey(status == null ? 'run-panel' : 'run-over')),
            ),
          );
          await touch.cancel();
          // The next second's fix; the map glides to it.
          LivePosition.instance.offer(
            nt.at(0),
            accuracy: 8,
            heading: 0,
            speed: 1,
          );
          await tester.pump(const Duration(seconds: 1));
          await then?.call(tester);
        },
      );
    }

    drive('c10_navigation', (_, set) async => set([taft, harrison]));
    drive(
      'c10b_switched',
      (_, set) async => set([taft, harrison]),
      then: (tester) async {
        await tester.tap(find.byKey(const ValueKey('route-alternative')));
        await tester.pump(const Duration(milliseconds: 300));
      },
    );
    // Asked again for another way, and no answer yet.
    drive(
      'c10c_looking',
      (asked, set) =>
          asked == 0 ? Future.value(set([taft])) : Completer<RouteSet>().future,
    );
    drive('c10d_no_other', (_, set) async => set([taft]));
    drive('c10e_no_road', (_, set) async => throw 'no road');
    // The last fix is twenty seconds old.
    drive(
      'c10g_signal_lost',
      (_, set) async => set([taft, harrison]),
      then: (tester) async {
        LivePosition.instance.offer(
          nt.at(0),
          accuracy: 8,
          heading: 0,
          speed: 1,
          time: DateTime.now().subtract(const Duration(seconds: 20)),
        );
        await tester.pump(const Duration(seconds: 1));
      },
    );

    // Inside a building: no place found yet (v2.0.18). First the way from
    // the last one, then with none known, then while a road is chosen.
    Future<void> noFix(WidgetTester tester) async {
      await tester.pump(const Duration(seconds: 2));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    DirectionsScreen searching({bool choose = false, LatLng? last}) {
      GeolocatorPlatform.instance = _LostGeo(last);
      addTearDown(() => GeolocatorPlatform.instance = _StillGeo());
      LivePosition.instance.fix.value = null;
      return DirectionsScreen(
        destLat: nt.at(north, east: east).latitude,
        destLng: nt.at(north, east: east).longitude,
        destName: sentName('Near F. Victor Street'),
        to: DirectionsTo.fire,
        choose: choose,
        fetchRoute: (from, to, {headingDeg}) async => RouteSet(
          routes: parseRoutes(nt.answer([taft, harrison])),
          provider: 'mapbox',
          trafficAware: true,
        ),
        voice: _Quiet(),
        run: FireRun(
          areaId: 'a3',
          areaName: sentName('Near F. Victor Street'),
          place: 'F. Victor Street, Barangay 76 Zone 10, Pasay',
          street: 'F. Victor Street',
          markArrived: (_) async {},
          readArea: (_) async => {
            ...fires()['a3']!,
            'centroid_lat': nt.at(north, east: east).latitude,
            'centroid_lng': nt.at(north, east: east).longitude,
          },
        ),
      );
    }

    draw('c10h_searching', (c) => searching(last: nt.at(0)), act: noFix);
    draw(
      'c10i_searching_long',
      (c) => searching(),
      act: (tester) async {
        await noFix(tester);
        await tester.pump(const Duration(seconds: 19));
      },
    );
    draw(
      'c09f_searching',
      (c) => searching(choose: true, last: nt.at(0)),
      act: noFix,
    );

    // The fire is over on the way (v2.0.18).
    for (final (name, status) in [
      ('c10j_fire_out', 'fire_out'),
      ('c10k_rejected', 'rejected'),
      ('c10l_no_fire', 'declined'),
      ('c10m_merged', 'merged'),
    ]) {
      drive(
        name,
        (_, set) async => set([taft, harrison]),
        status: () => status,
      );
    }

    // Every arrow the banner and the lane strip can show.
    draw(
      'c10t_turns',
      (c) => Builder(
        builder: (context) => Scaffold(
          backgroundColor: context.pal.background,
          body: Padding(
            padding: const EdgeInsets.fromLTRB(24, 72, 24, 24),
            child: Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final type in ['turn', 'roundabout'])
                  for (final way in [
                    'straight',
                    'slight right',
                    'right',
                    'sharp right',
                    'slight left',
                    'left',
                    'sharp left',
                    'uturn',
                  ])
                    Container(
                      width: 72,
                      height: 72,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: context.pal.brandDeep,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: ManeuverArrow(
                        type: type,
                        modifier: way,
                        size: 32,
                        color: context.pal.onBackground,
                      ),
                    ),
                const LaneStrip(
                  lanes: [
                    LaneInfo(indications: ['left'], valid: false),
                    LaneInfo(indications: ['straight'], valid: true),
                    LaneInfo(indications: ['straight'], valid: true),
                    LaneInfo(indications: ['slight right'], valid: false),
                    LaneInfo(indications: ['right'], valid: false),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // LIVE: COO-11 and the sheets over it.
    Widget live(ApiClient c) => Scaffold(
      body: LiveIncidentView(areaId: 'a4', me: me, api: c),
    );
    draw('c11_live', live);
    // v2.0.17: their own way there, and "I can't go".
    draw(
      'c11g_live_going',
      live,
      client: () => api(
        dispatches: [
          ...units(),
          {
            'id': 'mine',
            'responder_id': me['id'],
            'responder_name': me['full_name'],
            'organization_id': me['primary_org_id'],
            'organization_name': me['organization_name'],
            'agency_type': 'fire_volunteer',
            'status': 'active',
          },
        ],
      ),
      act: (tester) async {
        final link = find.byWidgetPredicate(
          (w) => w is TextLink && w.label == t("I can't go"),
        );
        await tester.dragUntilVisible(
          link,
          find.byType(ListView).last,
          const Offset(0, -150),
        );
        await Scrollable.ensureVisible(tester.element(link), alignment: 0.5);
      },
    );
    draw(
      'c12_fire_out',
      live,
      act: (tester) async {
        final button = find.text(t('Hold for fire out').toUpperCase());
        await tester.dragUntilVisible(
          button,
          find.byType(ListView).last,
          const Offset(0, -200),
        );
        await tester.ensureVisible(button);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(button);
      },
    );
    draw(
      'c12h_fire_out_held',
      live,
      midway: true,
      act: (tester) async {
        final button = find.text(t('Hold for fire out').toUpperCase());
        await tester.dragUntilVisible(
          button,
          find.byType(ListView).last,
          const Offset(0, -200),
        );
        await hold(tester, button);
      },
    );

    // On-scene requests from LIVE: COO-20 to COO-20e.
    Future<void> ask(WidgetTester tester, String kind) async {
      final tile = find.byKey(ValueKey('field-action-$kind'));
      await tester.dragUntilVisible(
        tile,
        find.byType(ListView).last,
        const Offset(0, -200),
      );
      await tester.ensureVisible(tile);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(tile);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> type(WidgetTester tester, String text) async {
      await tester.enterText(find.byType(TextField).last, text);
      await tester.pump(const Duration(milliseconds: 300));
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> water(WidgetTester tester) async {
      await ask(tester, 'water');
      await type(tester, '2,000 litres');
      await tester.tap(find.text(t('High')));
      await tester.pump(const Duration(milliseconds: 300));
      FocusManager.instance.primaryFocus?.unfocus();
    }

    draw('c20_need_water', live, act: water);
    draw(
      'c20b_need_equipment',
      live,
      act: (tester) async {
        await ask(tester, 'equipment');
        await type(tester, 'Extension ladder, 10 m');
        await tester.tap(find.text(t('Medium')));
      },
    );
    draw(
      'c20c_need_backup',
      live,
      act: (tester) async {
        await ask(tester, 'backup');
        await tester.tap(find.text(t('Medical')));
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(find.text(t('High')));
      },
    );
    draw('c20d_escalation', live, act: (tester) => ask(tester, 'escalation'));
    draw(
      'c20e_sent',
      live,
      client: () => api(fireOutVotes: 3),
      act: (tester) async {
        await water(tester);
        await tester.tap(find.text(t('Send request').toUpperCase()));
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      },
    );

    // Is there a fire?, from LIVE: COO-17.
    draw(
      'c17_arrival',
      (c) => over(
        (context) => showArrivalSheet(
          context,
          eyebrow: '${fireName('Near F. Victor Street')} · 9:49 PM',
        ),
      ),
    );

    // Fire codes from LIVE: COO-11b, and the check before one goes, COO-11e.
    Widget codes(ApiClient c) => over(
      (context) => showFrameSheet<void>(
        context,
        builder: (_) => FireCodesSheet(
          api: c,
          area: AreaView({
            ...fires()['a4']!,
            'fire_codes': [
              for (final (code, name, minutes) in [
                ('FC-6', 'Water Supply Needed', 3),
                ('FC-1', 'On Scene / Arrived', 12),
              ])
                {
                  'code_number': code,
                  'name': name,
                  'pressed_at': ago(minutes),
                  'pressed_by_name': 'Ana Cruz',
                },
            ],
          }),
          presses: true,
          declares: true,
        ),
      ),
    );
    draw('c11b_fire_codes', codes);
    draw(
      'c11e_fire_code_check',
      codes,
      act: (tester) async {
        final code = find.text('Water Supply Needed');
        await tester.ensureVisible(code);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(code);
      },
    );
    draw(
      'c11f_fire_code_sent',
      codes,
      act: (tester) async {
        final code = find.text('Water Supply Needed');
        await tester.ensureVisible(code);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(code);
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.tap(
          find.text(t('Send {code}', {'code': 'FC-6'}).toUpperCase()),
        );
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      },
    );

    // Profile: COO-15, COO-15b, COO-16.
    draw('c15_profile', (c) => shell(c, CoordinatorTab.profile));
    draw(
      'c15z_profile_bottom',
      (c) => shell(c, CoordinatorTab.profile),
      act: (tester) =>
          tester.drag(find.byType(Scrollable).last, const Offset(0, -900)),
    );
    draw('c15b_can_do', (c) => PermissionsScreen(me: me));
    draw(
      'c15c_can_do_bottom',
      (c) => PermissionsScreen(me: me),
      act: (tester) =>
          tester.drag(find.byType(Scrollable).last, const Offset(0, -900)),
    );
    draw(
      'c16_my_decisions',
      (c) => MyDecisionsScreen(
        feed: CoordinatorFeed(me: me, api: c),
      ),
    );

    // The fire type, on arrival: COO-18 and COO-18b.
    draw(
      'c18_fire_type',
      (c) => over(
        (context) => showFrameSheet<void>(
          context,
          builder: (_) => FireTypeSheet(
            areaLabel: fireName('Near F. Victor Street'),
            arrivedAt: '9:49 PM',
          ),
        ),
      ),
    );

    draw(
      'c18b_fire_subtype',
      (c) => over(
        (context) => showFrameSheet<void>(
          context,
          builder: (_) => FireTypeSheet(
            areaLabel: fireName('Near F. Victor Street'),
            arrivedAt: '9:49 PM',
          ),
        ),
      ),
      act: (tester) async {
        await tester.tap(find.text(t('Structural')));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text(t('Continue').toUpperCase()));
      },
    );

    // Water: COO-19b to COO-19g.
    draw(
      'c19b_hydrant',
      (c) => over(
        (context) => openWaterSource(
          context,
          source: source('/map/hydrants', 0),
          powers: const WaterPowers(check: true, propose: true),
          api: c,
        ),
      ),
    );
    draw(
      'c19b_unnamed',
      (c) => over(
        (context) => openWaterSource(
          context,
          source: source('/map/hydrants', 1),
          powers: const WaterPowers(check: true),
          api: c,
        ),
      ),
    );
    draw(
      'c19b_cistern',
      (c) => over(
        (context) => openWaterSource(
          context,
          source: source('/map/underground-cisterns', 0),
          powers: const WaterPowers(),
          api: c,
        ),
      ),
    );
    draw(
      'c19c_check',
      (c) => over(
        (context) => showFrameSheet<void>(
          context,
          builder: (_) =>
              WaterCheckSheet(source: source('/map/hydrants', 0), api: c),
        ),
      ),
      act: (tester) async => tester.tap(find.text(t('Functional'))),
    );
    // What a tap on a shelter, station or hospital opens (v2.0.4).
    for (final (name, kind, place) in [
      ('c19h_court', MapMarkerKind.openCourt, court),
      ('c19h_hospital', MapMarkerKind.hospital, hospital),
    ]) {
      draw(name, (c) => over((context) => openPlace(context, kind, place)));
    }
    draw(
      'c19g_edit_water',
      (c) => over(
        (context) => showFrameSheet<void>(
          context,
          builder: (_) => WaterDetailsSheet(
            source: source('/map/bodies-of-water', 0),
            api: c,
          ),
        ),
      ),
    );
    Widget adding(ApiClient c) => AddWaterScreen(
      api: c,
      agency: 'Fire Volunteer',
      start: const LatLng(14.5378, 121.0014),
      existing: [source('/map/hydrants', 0)],
    );
    Future<void> pin(WidgetTester tester) async {
      await tester.tap(find.text(t('Location')));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    draw(
      'c19e_add_water',
      adding,
      act: (tester) async {
        await tester.enterText(find.byType(TextField).first, 'H-112');
        FocusManager.instance.primaryFocus?.unfocus();
        await pin(tester);
        await tester.tap(find.text(t('Use this spot').toUpperCase()));
      },
    );
    draw('c19p_pin', adding, act: pin);
    draw(
      'c19w_add_body_of_water',
      adding,
      act: (tester) async {
        await tester.tap(find.text(t('Body of water')));
        await tester.pump();
        await tester.tap(find.text(t('Pin it on the map').toUpperCase()));
      },
    );
    draw(
      'c19f_cistern_view_only',
      (c) => over(
        (context) => openWaterSource(
          context,
          source: source('/map/underground-cisterns', 0),
          powers: const WaterPowers(),
          api: c,
        ),
      ),
    );

    // Responders: COO-22 and its states, COO-22b.
    Widget team(ApiClient c) => TeamScreen(me: me, api: c);
    draw('c22_team', team);
    draw(
      'c22l_team_loading',
      team,
      client: () => api(teamList: () => Completer<http.Response>().future),
    );
    draw('c22e_team_empty', team, client: () => api(team: const []));
    draw(
      'c22x_team_error',
      team,
      client: () =>
          api(teamList: () async => http.Response('{"detail":"down"}', 500)),
    );
    draw(
      'c22b_add_responder',
      team,
      act: (tester) => tester.tap(
        find.text(t('Add a Responder').toUpperCase()).hitTestable().first,
      ),
    );
    Future<void> fillIn(WidgetTester tester) async {
      await tester.tap(
        find.text(t('Add a Responder').toUpperCase()).hitTestable().first,
      );
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Dan');
      await tester.enterText(fields.at(1), 'Soriano');
      await tester.enterText(fields.at(2), 'd.soriano@gmail.com');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 100));
    }

    Future<void> create(WidgetTester tester) => tester.tap(
      find.text(t('Create account').toUpperCase()).hitTestable().first,
    );
    draw('c22f_add_filled', team, act: fillIn);
    draw(
      'c22v_add_missing',
      team,
      act: (tester) async {
        await fillIn(tester);
        await tester.enterText(find.byType(TextField).at(1), '');
        await tester.enterText(find.byType(TextField).at(2), 'd.soriano');
        await create(tester);
      },
    );
    draw(
      'c22c_created',
      team,
      act: (tester) async {
        await fillIn(tester);
        await create(tester);
      },
    );
    draw(
      'c22m_email_failed',
      team,
      client: () => api(emailFails: true),
      act: (tester) async {
        await fillIn(tester);
        await create(tester);
      },
    );
    draw(
      'c22d_member',
      team,
      act: (tester) => tester.tap(find.text('M. Bautista')),
    );
    draw(
      'c22w_member_waiting',
      team,
      act: (tester) => tester.tap(find.text('K. Ramos')),
    );
    Future<void> choose(WidgetTester tester, String label) async {
      await tester.tap(find.text('M. Bautista'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t(label).toUpperCase()));
    }

    draw(
      'c22o_deactivate',
      team,
      act: (tester) => choose(tester, 'Deactivate account'),
    );
    draw(
      'c22p_new_password',
      team,
      act: (tester) async {
        await choose(tester, 'Reset password');
        await tester.pumpAndSettle();
        await tester.tap(find.text(t('New password').toUpperCase()));
      },
    );
  }
}

/// [builder] once the feed has loaded.
class _Fed extends StatefulWidget {
  const _Fed({required this.feed, required this.builder});

  final CoordinatorFeed feed;
  final Widget Function(CoordinatorFeed feed) builder;

  @override
  State<_Fed> createState() => _FedState();
}

class _FedState extends State<_Fed> {
  @override
  void initState() {
    super.initState();
    widget.feed.load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.feed,
    builder: (_, _) =>
        widget.feed.loaded ? widget.builder(widget.feed) : const Scaffold(),
  );
}

/// Opens [open] once it is on screen.
class _Opens extends StatefulWidget {
  const _Opens({required this.open});

  final Future<void> Function(BuildContext context) open;

  @override
  State<_Opens> createState() => _OpensState();
}

class _OpensState extends State<_Opens> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.open(context));
  }

  @override
  Widget build(BuildContext context) => const Scaffold();
}
