import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/models/alarm.dart';
import 'package:replit/models/area_view.dart' show dayText;
import 'package:replit/models/coordinator_powers.dart';
import 'package:replit/models/runs.dart' show manilaTime, monthTitle;
import 'package:replit/screens/coordinator/area_decision_screen.dart';
import 'package:replit/screens/coordinator/codes_tab.dart';
import 'package:replit/screens/coordinator/coordinator_feed.dart';
import 'package:replit/screens/coordinator/coordinator_shell.dart';
import 'package:replit/screens/coordinator/live_incident.dart';
import 'package:replit/screens/coordinator/my_decisions_screen.dart';
import 'package:replit/screens/coordinator/profile_tab.dart';
import 'package:replit/screens/coordinator/report_detail_screen.dart';
import 'package:replit/screens/directions_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/updates/app_updates.dart';
import 'package:replit/updates/update_nudge.dart';
import 'package:replit/widgets/coordinator_kit.dart';
import 'package:replit/widgets/field_ops.dart';
import 'package:replit/widgets/map_marker.dart';

import 'hold.dart';

/// The Coordinator Experience (REPLIT (MAIN) 06): the queue counts what
/// needs the coordinator, Accept verifies and — "I am going too" — responds
/// on the unit picked, Reject asks why, LIVE lists the units and ends with
/// fire out, codes press on the live Area, and "My decisions" reads the
/// audit log back.
void main() {
  const me = {
    'id': 'me',
    'role': 'sub_admin',
    'agency_type': 'fire_volunteer',
    'organization_name': 'Pasay Fire Volunteers',
    'full_name': 'R. Alonzo',
  };

  final now = DateTime.now().toUtc();
  String ago(int minutes) =>
      now.subtract(Duration(minutes: minutes)).toIso8601String();

  Map<String, dynamic> area(
    String id,
    String designation,
    String status, {
    int reports = 3,
    String band = 'medium',
    double score = 0.46,
  }) => {
    'id': id,
    'designation': designation,
    'status': status,
    'centroid_lat': 14.5378,
    'centroid_lng': 121.0014,
    'report_count': reports,
    'confidence_score': score,
    'confidence_band': band,
    'n_score': reports / 10,
    's_score': 0.72,
    'v_score': 0.42,
    'active_dispatch_count': status == 'en_route' ? 2 : 0,
    'reported_at': ago(2),
    'verified_at': status == 'reported' ? null : ago(1),
    'resolved_at': status == 'post_incident_report' ? ago(60 * 16) : null,
    'requested_agencies': ['fire_volunteer', 'medical'],
    'accepted_agencies': status == 'reported' ? [] : ['fire_volunteer'],
    'updated_at': ago(1),
  };

  late List<(String, String, Map<String, dynamic>)> posted;
  late Map<String, Map<String, dynamic>> incidents;
  late List<Map<String, dynamic>> dispatches;
  late List<Map<String, dynamic>> audit;

  /// GET /incidents/{id}/roll-call (backend v1.12.55); null answers 404,
  /// as a server without it does.
  Map<String, dynamic>? rollCall;

  // The maps' tile cache asks for a cache folder; tests have no plugin.
  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => Directory.systemTemp.path,
        );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PlaceNames.clear();
    PlaceNames.lookUp = (_, _) async => const PlaceName(
      street: 'F. Victor Street',
      place: 'Barangay 76, Pasay City',
    );
    posted = [];
    dispatches = [];
    audit = [];
    rollCall = null;
    HelpAlertCard.actedOn.clear();
    incidents = {
      'a1': area('a1', 'Area 1.2', 'reported'),
      'a2': area('a2', 'Area 2.1', 'reported', reports: 2, band: 'low'),
      'a3': area('a3', 'Area 3.1', 'en_route'),
    };
  });

  ApiClient api() => ApiClient(
    client: MockClient((req) async {
      final path = req.url.path;
      http.Response json(Object body) => http.Response(jsonEncode(body), 200);
      if (req.method == 'POST') {
        final body = req.body.isEmpty
            ? <String, dynamic>{}
            : jsonDecode(req.body) as Map<String, dynamic>;
        posted.add(('POST', path, body));
        final id = path.split('/').length > 2 ? path.split('/')[2] : '';
        return json(incidents[id] ?? {'message': 'ok'});
      }
      if (path == '/incidents') {
        return json([
          for (final i in incidents.values)
            if (i['status'] != 'post_incident_report') i,
        ]);
      }
      if (path == '/post-incident-reports/owed') {
        return json([
          for (final i in incidents.values)
            if (i['status'] == 'post_incident_report') i,
        ]);
      }
      if (path == '/areas/overlaps/pending') {
        return json([
          {
            'id': 'o1',
            'area_a_id': 'a1',
            'area_b_id': 'a2',
            'area_a_designation': 'Area 1.2',
            'area_b_designation': 'Area 2.1',
            'distance_m': 120,
            'expires_at': now
                .add(const Duration(seconds: 90))
                .toIso8601String(),
          },
        ]);
      }
      if (path.endsWith('/reports')) {
        return json([
          {
            'id': 'r1',
            'reporter_name': 'Ana',
            'photo_url': null,
            'device_lat': 14.5378,
            'device_lng': 121.0014,
            'has_exif': false,
            'gps_discrepancy_flag': false,
            'user_verified_percent': 100,
            'selected_agencies': ['fire_volunteer', 'medical'],
            'created_at': ago(3),
          },
        ]);
      }
      if (path.endsWith('/dispatches')) return json(dispatches);
      if (path.endsWith('/responders/locations')) return json([]);
      if (path.endsWith('/summaries')) return json([]);
      if (path == '/equipment') {
        return json([
          {'id': 'e1', 'name': 'Tanker 1', 'category': 'fire_truck'},
          {'id': 'e2', 'name': 'Tanker 2', 'category': 'fire_truck'},
          {'id': 'e3', 'name': 'Hose', 'category': 'hose'},
        ]);
      }
      if (path == '/fire-codes') {
        return json([
          {
            'id': 'c1',
            'code_number': 'Code A',
            'name': 'Water supply established',
            'description': 'First line charged and flowing',
            'display_order': 1,
            'is_active': true,
          },
        ]);
      }
      if (path == '/audit-logs') return json(audit);
      if (path.endsWith('/roll-call')) {
        return rollCall == null
            ? http.Response('{"detail":"Not Found"}', 404)
            : json(rollCall!);
      }
      if (path.startsWith('/incidents/')) {
        return json(incidents[path.split('/')[2]] ?? {});
      }
      return json([]);
    }),
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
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

  /// Tears the screen down so its polls stop before the test ends.
  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  /// Taps something on a sheet that may be taller than the phone.
  Future<void> tapOnSheet(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await settle(tester);
    await tester.tap(find.text(text));
    await settle(tester);
  }

  /// "Hold to confirm for crews" (v2.0.9): a second, and it is done.
  Future<void> holdOnSheet(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await settle(tester);
    await holdOn(tester, find.text(text));
    await settle(tester);
  }

  group('the queue', () {
    testWidgets('counts what to decide, what is active and what to file', (
      tester,
    ) async {
      incidents['a4'] = area('a4', 'Area 5.1', 'post_incident_report');
      await pump(tester, CoordinatorShell(me: me, api: api()));

      expect(find.text('QUEUE'), findsOneWidget);
      expect(find.text('PASAY FIRE VOLUNTEERS'), findsOneWidget);
      expect(find.bySemanticsLabel('2 To decide'), findsOneWidget);
      expect(find.bySemanticsLabel('1 Active'), findsOneWidget);
      expect(find.bySemanticsLabel('1 To file'), findsOneWidget);
      expect(find.text('Area 1.2 and Area 2.1 overlap'), findsOneWidget);
      expect(find.text('WAITING ON YOU'), findsOneWidget);
      expect(find.text('DECIDE'), findsNWidgets(2));
      expect(find.text('Medium 0.46'), findsOneWidget);
      // Figma COO-01 cards: "Fire report", then the Area and where it is.
      expect(find.text('Fire report'), findsWidgets);
      expect(find.textContaining('Barangay 76, Pasay City'), findsWidgets);

      await tester.tap(find.bySemanticsLabel('1 Active'));
      await settle(tester);
      expect(find.text('ON THE GROUND'), findsOneWidget);
      expect(find.text('OPEN'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('1 To file'));
      await settle(tester);
      expect(find.text('REPORTS TO FILE'), findsOneWidget);
      expect(find.text('FILE REPORT'), findsOneWidget);
      expect(find.textContaining('waiting 16 h'), findsOneWidget);
      await done(tester);
    });

    // 8 November: the Queue is a coordinator's home screen.
    testWidgets('"There\'s a new update!" above the Queue, not on the other '
        'tabs', (tester) async {
      addTearDown(UpdateNudge.reset);
      UpdateNudge.waiting.value = const AvailableRelease(
        version: '1.12.31',
        build: 53,
      );
      await pump(tester, CoordinatorShell(me: me, api: api()));
      expect(tester.takeException(), isNull);
      final banner = find.text("There's a new update!");
      expect(banner, findsOneWidget);
      expect(
        tester.getTopLeft(banner).dy,
        lessThan(tester.getTopLeft(find.text('QUEUE')).dy),
      );
      // Four tabs since v1.12.56: the fire codes are in LIVE's drawer.
      expect(find.bySemanticsLabel(RegExp('^Codes, tab ')), findsNothing);
      await tester.tap(find.bySemanticsLabel(RegExp('^Profile, tab ')));
      await settle(tester);
      expect(banner, findsNothing);
      await done(tester);
    });

    testWidgets('OPEN on an active Area goes to LIVE on it', (tester) async {
      await pump(tester, CoordinatorShell(me: me, api: api()));
      await tester.tap(find.bySemanticsLabel('1 Active'));
      await settle(tester);
      await tester.tap(find.text('OPEN'));
      await settle(tester);
      expect(find.text('NOBODY GOING YET'), findsOneWidget);
      // Under Alarm level and, since v1.12.56, Fire codes.
      await tester.dragUntilVisible(
        find.text('I AM GOING'),
        find.byType(ListView).last,
        const Offset(0, -200),
      );
      expect(find.text('I AM GOING'), findsOneWidget);
      await done(tester);
    });
  });

  group('the decision', () {
    Future<void> openArea(WidgetTester tester, String id) async {
      await pump(tester, AreaDecisionScreen(areaId: id, me: me, api: api()));
      // Opening it is seeing it: the coordinator's reminder pings stop
      // (PRD v14 §4.13.2). The decisions below start from a clean record.
      expect([for (final p in posted) p.$2], ['/incidents/$id/seen']);
      posted.clear();
    }

    testWidgets('shows where it is, how sure, and every report', (
      tester,
    ) async {
      await openArea(tester, 'a1');
      expect(find.text('FIRE REPORT'), findsOneWidget);
      expect(find.text('AREA 1.2 · BARANGAY 76'), findsOneWidget);
      expect(find.text('Medium — 0.46'), findsOneWidget);
      expect(find.text('3 of 10 reports'), findsOneWidget);
      // (1 − 0.72) of the 50 m radius.
      expect(find.text('Spread 14 m'), findsOneWidget);
      expect(find.text('Reporters average 42%'), findsOneWidget);
      // No summary is written yet, so there is no card for one (v2.0.2).
      expect(find.byType(SummaryCard, skipOffstage: false), findsNothing);
      expect(find.text('ACCEPT'), findsOneWidget);
      expect(find.text('REJECT THIS INCIDENT'), findsOneWidget);
      await done(tester);
    });

    testWidgets('its map moves like every other map', (tester) async {
      await openArea(tester, 'a1');
      MapCamera camera() =>
          MapCamera.of(tester.element(find.byType(MarkerLayer).first));
      final before = camera().center;
      await tester.dragFrom(
        tester.getRect(find.byType(FlutterMap)).center,
        const Offset(120, 0),
      );
      await settle(tester);
      expect(camera().center, isNot(before), reason: 'it pans');
      expect(find.bySemanticsLabel('Show where I am'), findsOneWidget);
      await done(tester);
    });

    testWidgets('Accept alone verifies and sends nobody', (tester) async {
      await openArea(tester, 'a1');
      await tester.tap(find.text('ACCEPT'));
      await settle(tester);
      expect(find.text('Accept Area 1.2?'), findsOneWidget);
      expect(find.textContaining('This acknowledges it for'), findsOneWidget);
      // The sheet's own Accept, not the action bar's under the scrim.
      await tester.tap(find.text('ACCEPT').last);
      await settle(tester);
      expect([for (final p in posted) p.$2], ['/incidents/a1/verify']);
      await done(tester);
    });

    testWidgets('"I am going too" responds on the unit picked', (tester) async {
      await openArea(tester, 'a1');
      await tester.tap(find.text('ACCEPT'));
      await settle(tester);
      await tester.tap(find.text('I am going too'));
      await settle(tester);
      expect(find.text('Tanker 1'), findsOneWidget);
      expect(find.text('Hose'), findsNothing, reason: 'units only');
      await tester.tap(find.text('Tanker 2'));
      await settle(tester);
      await tester.tap(find.text('ACCEPT AND GO'));
      await settle(tester);
      expect(
        [for (final p in posted) p.$2],
        ['/incidents/a1/verify', '/incidents/a1/self-dispatch'],
      );
      expect(posted.last.$3['vehicle_name'], 'Tanker 2');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('coordinator.last_unit'), 'Tanker 2');
      await done(tester);
    });

    // Figma COO-05 leads to COO-09, and Back from there is LIVE.
    testWidgets('"Accept and go" opens the roads there over LIVE, once', (
      tester,
    ) async {
      await pump(tester, CoordinatorShell(me: me, api: api()));
      await tester.tap(find.text('DECIDE').first);
      await settle(tester);
      await tester.tap(find.text('ACCEPT'));
      await settle(tester);
      await tester.tap(find.text('I am going too'));
      await settle(tester);
      final opened = tester
          .widget<AreaDecisionScreen>(
            find.byType(AreaDecisionScreen, skipOffstage: false),
          )
          .areaId;
      // What the server answers once this coordinator is going.
      incidents[opened] = area(opened, 'Area 1.2', 'en_route');
      dispatches = [
        {'id': 'd1', 'responder_id': me['id'], 'status': 'active'},
      ];
      await tester.tap(find.text('ACCEPT AND GO'));
      await settle(tester);
      await settle(tester);
      final road = tester.widget<DirectionsScreen>(
        find.byType(DirectionsScreen),
      );
      expect(road.choose, isTrue);
      expect(road.run!.areaId, opened);
      expect(road.run!.markArrived, isNotNull);
      expect(
        find.textContaining('You are responding.'),
        findsNothing,
        reason: 'it would sit over Start',
      );

      await tester.tap(find.bySemanticsLabel('Back'));
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(find.byType(DirectionsScreen), findsNothing, reason: 'only once');
      expect(
        tester.widget<LiveIncidentView>(find.byType(LiveIncidentView)).areaId,
        opened,
      );
      await done(tester);
    });

    testWidgets('Reject waits for a reason, then sends it', (tester) async {
      await openArea(tester, 'a2');
      await tester.tap(find.text('REJECT THIS INCIDENT'));
      await settle(tester);
      expect(find.text('Reject Area 2.1?'), findsOneWidget);
      await holdOnSheet(tester, 'HOLD TO REJECT');
      expect(posted, isEmpty, reason: 'no reason picked yet');
      await tapOnSheet(tester, 'Duplicate of another incident');
      await tapOnSheet(tester, 'HOLD TO REJECT');
      expect(posted, isEmpty, reason: 'a tap is not enough');
      await tester.pump(const Duration(seconds: 2));
      await holdOnSheet(tester, 'HOLD TO REJECT');
      expect(posted.single.$2, '/incidents/a2/reject');
      expect(posted.single.$3['reason'], 'Duplicate of another incident');
      await done(tester);
    });
  });

  group('LIVE', () {
    Future<void> openLive(WidgetTester tester) => pump(
      tester,
      Scaffold(
        body: LiveIncidentView(areaId: 'a3', me: me, api: api()),
      ),
    );

    Future<void> scrollSheetTo(WidgetTester tester, Finder target) async {
      await tester.dragUntilVisible(
        target,
        find.byType(ListView).last,
        const Offset(0, -200),
      );
      await tester.ensureVisible(target);
      await settle(tester);
    }

    // Figma C11d (backend v1.12.55; 16 Dec 2026: "Coordinator and units on
    // scene"): a resident near the fire who answered "I need help" comes
    // first, their number masked until its eye is tapped.
    testWidgets('a citizen who needs help comes first (Figma C11d)', (
      tester,
    ) async {
      final dialed = <Uri>[];
      final dial = HelpAlertCard.dial;
      addTearDown(() => HelpAlertCard.dial = dial);
      HelpAlertCard.dial = (uri) async {
        dialed.add(uri);
        return true;
      };
      dispatches = [
        {'id': 'd0', 'responder_id': me['id'], 'status': 'active'},
      ];
      rollCall = {
        'safe': 12,
        'need_help': 1,
        'not_in_area': 4,
        'updated_at': ago(1),
        'help_visible': true,
        'help': [
          {
            'user_id': 'u9',
            'name': 'Maria',
            'phone': '+639171230142',
            'lat': 14.5382,
            'lng': 121.0018,
            'raised_at': ago(2),
          },
        ],
        'fire_out_votes': 0,
        'fire_out_window_minutes': 10,
      };
      await openLive(tester);

      expect(find.textContaining('NEED HELP ·'), findsOneWidget);
      expect(find.text('Citizen needs help'), findsOneWidget);
      expect(
        find.textContaining('north-east of the fire · F. Victor Street'),
        findsOneWidget,
      );
      // Above "N units responding", as Figma has it.
      expect(
        tester.getTopLeft(find.text('Citizen needs help')).dy,
        lessThan(tester.getTopLeft(find.text('1 UNIT RESPONDING')).dy),
      );
      // Masked until the eye is tapped; one tap hides it again.
      expect(find.text('•••• ••• 0142'), findsOneWidget);
      expect(find.text('0917 123 0142'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('help-contact-eye')));
      await settle(tester);
      expect(find.text('0917 123 0142'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('help-contact-eye')));
      await settle(tester);
      expect(find.text('•••• ••• 0142'), findsOneWidget);
      // They are on the map too.
      expect(
        find.byWidgetPredicate(
          (w) => w is MapMarker && w.kind == MapMarkerKind.help,
        ),
        findsOneWidget,
      );
      // Call dials the number as the server has it; the card is then calm.
      await tester.tap(find.text('CALL'));
      await settle(tester);
      expect(dialed.single, Uri(scheme: 'tel', path: '+639171230142'));
      expect(find.textContaining('NEED HELP ·'), findsNothing);
      expect(find.textContaining('SEEN '), findsOneWidget);

      await tester.tap(find.text('SHOW ON MAP'));
      await settle(tester);
      expect(tester.takeException(), isNull);

      // The roll call under the progress rail (Figma C11c), read as one item.
      await scrollSheetTo(tester, find.text('SAFETY ROLL CALL · 100 M'));
      await tester.ensureVisible(find.byType(SafetyRollCallStrip));
      await settle(tester);
      expect(find.bySemanticsLabel(RegExp(r'\b12 Safe\b')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'\b1 Need help\b')), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(r'\b4 Not in area\b')),
        findsOneWidget,
      );

      await done(tester);
    });

    testWidgets('citizens saying it looks out: a signal above Mark fire out '
        '(Figma C11c)', (tester) async {
      incidents['a3'] = area('a3', 'Area 3.1', 'arrived');
      dispatches = [
        {'id': 'd0', 'responder_id': me['id'], 'status': 'active'},
      ];
      rollCall = {
        'safe': 3,
        'need_help': 0,
        'not_in_area': 0,
        'updated_at': ago(1),
        'help_visible': true,
        'help': [],
        'fire_out_votes': 3,
        'fire_out_window_minutes': 10,
        'fire_out_last_at': ago(1),
      };
      await openLive(tester);
      await scrollSheetTo(tester, find.text('HOLD FOR FIRE OUT'));
      expect(find.text('Citizens report fire out'), findsOneWidget);
      expect(
        find.text(
          '3 citizens within 100 m in the last 10 min. Only you can mark '
          'fire out.',
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(find.text('Citizens report fire out')).dy,
        lessThan(tester.getTopLeft(find.text('HOLD FOR FIRE OUT')).dy),
      );
      await done(tester);
    });

    testWidgets('a server without the roll call: nothing new on LIVE', (
      tester,
    ) async {
      dispatches = [
        {'id': 'd0', 'responder_id': me['id'], 'status': 'active'},
      ];
      await openLive(tester);
      expect(find.text('1 UNIT RESPONDING'), findsOneWidget);
      expect(find.text('Citizen needs help'), findsNothing);
      expect(find.text('SAFETY ROLL CALL · 100 M'), findsNothing);
      await done(tester);
    });

    testWidgets('Reject this Area opens the reject sheet, and rejects', (
      tester,
    ) async {
      await openLive(tester);
      await scrollSheetTo(tester, find.text('Reject this incident'));
      await tester.tap(find.text('Reject this incident'));
      await settle(tester);
      expect(find.text('Reject Area 3.1?'), findsOneWidget);
      expect(find.byType(AreaDecisionScreen), findsNothing);
      await tapOnSheet(tester, 'Duplicate of another incident');
      await holdOnSheet(tester, 'HOLD TO REJECT');
      expect(posted.single.$2, '/incidents/a3/reject');
      expect(posted.single.$3['reason'], 'Duplicate of another incident');
      await done(tester);
    });

    testWidgets("Fire codes opens this incident's codes, pressed on it", (
      tester,
    ) async {
      // Codes are for an organization going to the fire (v1.12.63).
      dispatches = [
        {'id': 'd0', 'responder_id': me['id'], 'status': 'active'},
      ];
      await openLive(tester);
      await scrollSheetTo(tester, find.text('Fire codes'));
      await tester.tap(find.text('Fire codes'));
      await settle(tester);
      expect(find.text('AREA 3.1'), findsOneWidget);
      await tester.tap(find.text('Water supply established'));
      await settle(tester);
      // Asked first since v1.12.59: nothing is sent before Send.
      expect(posted, isEmpty);
      await settle(tester); // Send arms after half a second
      await tester.tap(find.text('SEND CODE A'));
      await settle(tester);
      expect(posted.single.$2, '/fire-codes/c1/press');
      expect(posted.single.$3['area_id'], 'a3');
      expect(find.textContaining('Code A recorded at'), findsOneWidget);
      await done(tester);
    });

    testWidgets('Area details opens the Area', (tester) async {
      await openLive(tester);
      await scrollSheetTo(tester, find.text('Incident details'));
      await tester.tap(find.text('Incident details'));
      await settle(tester);
      expect(find.byType(AreaDecisionScreen), findsOneWidget);
      expect(find.text('Medium — 0.46'), findsOneWidget);
      await done(tester);
    });

    testWidgets('counts units by truck and confirms fire out', (tester) async {
      // Their organization is going (v1.12.63): its own responders are.
      final ours = {...me, 'primary_org_id': 'o1'};
      dispatches = [
        {
          'id': 'd1',
          'responder_id': 'r1',
          'responder_name': 'Ben',
          'status': 'active',
          'vehicle_name': 'Tanker 1',
          'organization_id': 'o1',
        },
        {
          'id': 'd2',
          'responder_id': 'r2',
          'responder_name': 'Cy',
          'status': 'active',
          'vehicle_name': 'Tanker 1',
          'organization_id': 'o1',
        },
        {
          'id': 'd3',
          'responder_id': 'r3',
          'responder_name': 'Dee',
          'status': 'active',
          'organization_id': 'o1',
        },
      ];
      await pump(
        tester,
        Scaffold(
          body: LiveIncidentView(areaId: 'a3', me: ours, api: api()),
        ),
      );
      expect(find.text('2 UNITS RESPONDING'), findsOneWidget);
      // No card per unit (answered "Remove it"): the map shows them.
      expect(find.text('Tanker 1 · 2 crew'), findsNothing);
      expect(find.text('No location yet'), findsNothing);

      await tester.dragUntilVisible(
        find.text('HOLD FOR FIRE OUT'),
        find.byType(ListView).last,
        const Offset(0, -200),
      );
      // A tap says how it works, and asks nothing any more.
      await tester.tap(find.text('HOLD FOR FIRE OUT'));
      await settle(tester);
      expect(find.text('HOLD FOR 1 SECOND'), findsOneWidget);
      expect(find.text('Mark Area 3.1 fire out?'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      expect(posted, isEmpty);
      // A screen reader can't hold it: it is asked, as before.
      final reader = tester.ensureSemantics();
      await tester.pump();
      tester.semantics.tap(find.semantics.byLabel('Hold for fire out'));
      await settle(tester);
      reader.dispose();
      expect(find.text('Mark Area 3.1 fire out?'), findsOneWidget);
      expect(
        find.textContaining('Tanker 1 and Dee stand down'),
        findsOneWidget,
      );
      await tester.tap(find.text('NOT YET, KEEP IT LIVE'));
      await settle(tester);
      expect(posted, isEmpty);
      // A second of holding is all it takes.
      await holdOn(tester, find.text('HOLD FOR FIRE OUT'));
      await settle(tester);
      expect(posted.map((p) => p.$2), ['/incidents/a3/resolve']);
      expect(find.text('Mark Area 3.1 fire out?'), findsNothing);
      await done(tester);
    });

    testWidgets('"Used a hydrant?" is for the coordinator who went', (
      tester,
    ) async {
      final ours = {...me, 'primary_org_id': 'o1'};
      incidents['a3'] = {
        ...area('a3', 'Area 3.1', 'arrived'),
        'fire_type': 'structural',
        'fire_subtype': 'residential',
      };
      Widget live() => Scaffold(
        body: LiveIncidentView(
          key: UniqueKey(),
          areaId: 'a3',
          me: ours,
          api: api(),
        ),
      );
      final row = find.byKey(const ValueKey('used-a-hydrant'));
      final equipment = find.byKey(const ValueKey('field-action-equipment'));
      // Only their responder went: the team's requests, no water record.
      dispatches = [
        {
          'id': 'd1',
          'responder_id': 'r1',
          'responder_name': 'Ben',
          'status': 'active',
          'organization_id': 'o1',
        },
      ];
      await pump(tester, live());
      await scrollSheetTo(tester, equipment);
      expect(row, findsNothing);
      // They went too: the row is there, under the requests.
      dispatches = [
        {
          'id': 'd2',
          'responder_id': me['id'],
          'status': 'active',
          'organization_id': 'o1',
        },
      ];
      await pump(tester, live());
      await scrollSheetTo(tester, row);
      expect(row, findsOneWidget);
      await done(tester);
    });

    testWidgets('another organization not going: I AM GOING and CLOSE only', (
      tester,
    ) async {
      final ours = {...me, 'primary_org_id': 'o1'};
      dispatches = [
        {
          'id': 'd1',
          'responder_id': 'r1',
          'responder_name': 'Ben',
          'status': 'active',
          'organization_id': 'o2',
        },
      ];
      await pump(
        tester,
        Scaffold(
          body: LiveIncidentView(areaId: 'a3', me: ours, api: api()),
        ),
      );
      expect(find.text('Incident details'), findsOneWidget);
      expect(find.text('Alarm level'), findsNothing);
      expect(find.text('Fire codes'), findsNothing);
      await tester.dragUntilVisible(
        find.text('CLOSE'),
        find.byType(ListView).last,
        const Offset(0, -200),
      );
      expect(find.text('I AM GOING'), findsOneWidget);
      expect(find.text('CLOSE'), findsOneWidget);
      expect(find.text('HOLD FOR FIRE OUT'), findsNothing);
      await done(tester);
    });

    testWidgets('I AM GOING leads to the roads there too', (tester) async {
      await openLive(tester);
      await scrollSheetTo(tester, find.text('I AM GOING'));
      await tester.tap(find.text('I AM GOING'));
      await settle(tester);
      dispatches = [
        {'id': 'd1', 'responder_id': me['id'], 'status': 'active'},
      ];
      await tester.tap(find.text('I AM GOING').last);
      await settle(tester);
      await settle(tester);
      expect(posted.map((p) => p.$2), contains('/incidents/a3/self-dispatch'));
      final road = tester.widget<DirectionsScreen>(
        find.byType(DirectionsScreen),
      );
      expect(road.choose, isTrue);
      expect(road.run!.markArrived, isNotNull);
      await done(tester);
    });
  });

  group('codes', () {
    testWidgets('press on the live Area and say it was recorded', (
      tester,
    ) async {
      final feed = CoordinatorFeed(me: me, api: api());
      await feed.load();
      // In LIVE's incident drawer since v1.12.56, for that incident only.
      final area = feed.active.firstWhere((a) => a.id == 'a3');
      await pump(
        tester,
        Scaffold(
          body: FireCodesSheet(api: feed.api, area: area, presses: true),
        ),
      );
      expect(find.text('AREA 3.1'), findsOneWidget);
      await tester.tap(find.text('Water supply established'));
      await settle(tester);
      // Asked first since v1.12.59: nothing is sent before Send.
      expect(posted, isEmpty);
      await settle(tester); // Send arms after half a second
      await tester.tap(find.text('SEND CODE A'));
      await settle(tester);
      expect(posted.single.$2, '/fire-codes/c1/press');
      expect(posted.single.$3['area_id'], 'a3');
      expect(find.textContaining('Code A recorded at'), findsOneWidget);
      feed.dispose();
      await done(tester);
    });
  });

  group('a PNP Coordinator (06 · C01P)', () {
    const police = {
      'id': 'pnp',
      'role': 'sub_admin',
      'agency_type': 'police',
      'organization_name': 'PNP Pasay',
      'full_name': 'P. Cruz',
    };

    test('may do what the server lets them, and no more', () {
      for (final agency in ['police', 'medical', 'barangay']) {
        final p = CoordinatorPowers.of({
          'role': 'sub_admin',
          'agency_type': agency,
        });
        expect(p.coordinates, isFalse, reason: agency);
        expect(p.responds, isFalse);
        expect(p.rejects, isFalse);
        expect(p.marksFireOut, isFalse);
        expect(p.pressesCodes, isFalse);
        expect(p.files, isFalse);
        expect(p.requestsAlarm, isFalse);
        expect(p.decidesAlarm, isFalse);
        expect(p.updatesWater, isFalse);
      }
      final fv = CoordinatorPowers.of(me);
      expect(fv.coordinates && fv.requestsAlarm && fv.updatesWater, isTrue);
      expect(fv.decidesAlarm, isFalse);
      final bfp = CoordinatorPowers.of(const {'agency_type': 'bfp'});
      expect(bfp.coordinates && bfp.decidesAlarm, isTrue);
      expect(bfp.updatesWater, isFalse);
    });

    testWidgets('the same queue, with what Accepting does for them', (
      tester,
    ) async {
      await pump(tester, CoordinatorShell(me: police, api: api()));
      expect(find.text('QUEUE'), findsOneWidget);
      expect(find.text('PNP PASAY'), findsOneWidget);
      expect(find.text('DECIDE'), findsNWidgets(2));
      await tester.dragUntilVisible(
        find.textContaining('These incidents asked for Police'),
        find.byType(ListView).first,
        const Offset(0, -200),
      );
      expect(
        find.text(
          'These incidents asked for Police. Only Fire Volunteer and BFP '
          'coordinators can reject.',
        ),
        findsOneWidget,
      );
      await done(tester);
    });

    testWidgets('Accept acknowledges for PNP Pasay: no going, no Reject', (
      tester,
    ) async {
      await pump(
        tester,
        AreaDecisionScreen(areaId: 'a1', me: police, api: api()),
      );
      posted.clear();
      expect(find.text('ACCEPT'), findsOneWidget);
      expect(find.text('REJECT THIS INCIDENT'), findsNothing);
      await tester.tap(find.text('ACCEPT'));
      await settle(tester);
      expect(find.text('This acknowledges it for PNP Pasay.'), findsOneWidget);
      expect(find.text('I am going too'), findsNothing);
      await tester.tap(find.text('ACCEPT').last);
      await settle(tester);
      expect([for (final p in posted) p.$2], ['/incidents/a1/verify']);
      await done(tester);
    });

    testWidgets('LIVE: they follow it; going, fire out and Reject are not '
        'theirs', (tester) async {
      await pump(
        tester,
        Scaffold(
          body: LiveIncidentView(areaId: 'a3', me: police, api: api()),
        ),
      );
      expect(find.text('I AM GOING'), findsNothing);
      expect(find.text('HOLD FOR FIRE OUT'), findsNothing);
      expect(find.text('Reject this incident'), findsNothing);
      await tester.dragUntilVisible(
        find.text('ROUTE TO THE FIRE'),
        find.byType(ListView).last,
        const Offset(0, -200),
      );
      expect(find.text('ROUTE TO THE FIRE'), findsOneWidget);
      await tester.dragUntilVisible(
        find.textContaining('You can follow this incident'),
        find.byType(ListView).last,
        const Offset(0, -200),
      );
      expect(
        find.textContaining('You can follow this incident'),
        findsOneWidget,
      );
      await done(tester);
    });

    testWidgets('an acknowledged Area: directions, and nothing recorded', (
      tester,
    ) async {
      incidents['a4'] = area('a4', 'Area 4.1', 'verified');
      await pump(
        tester,
        AreaDecisionScreen(areaId: 'a4', me: police, api: api()),
      );
      posted.clear();
      expect(find.text('ROUTE TO THE FIRE'), findsOneWidget);
      expect(
        find.text('I AM GOING'),
        findsNothing,
        reason: 'going stays theirs',
      );
      expect(find.text('REJECT THIS INCIDENT'), findsNothing);
      await done(tester);
    });

    testWidgets('an Area nobody accepted yet: Accept first, no route', (
      tester,
    ) async {
      await pump(
        tester,
        AreaDecisionScreen(areaId: 'a1', me: police, api: api()),
      );
      expect(find.text('ACCEPT'), findsOneWidget);
      expect(find.text('ROUTE TO THE FIRE'), findsNothing);
      await done(tester);
    });

    testWidgets('Codes: they see them; a tap records nothing', (tester) async {
      final feed = CoordinatorFeed(me: police, api: api());
      await feed.load();
      await pump(
        tester,
        Scaffold(
          body: FireCodesSheet(
            api: feed.api,
            area: feed.active.first,
            presses: CoordinatorPowers.of(police).pressesCodes,
          ),
        ),
      );
      expect(
        find.textContaining('BFP Coordinators press the fire codes'),
        findsOneWidget,
      );
      await tester.tap(find.text('Water supply established'));
      await settle(tester);
      expect(posted, isEmpty);
      feed.dispose();
      await done(tester);
    });
  });

  group('my decisions', () {
    testWidgets('reads the audit log back, counted, month by month', (
      tester,
    ) async {
      audit = [
        {
          'id': 'l1',
          'action': 'incident.verify',
          'area_id': 'a1',
          'area_designation': 'Area 1.2',
          'area_fire_type': 'structural',
          'area_fire_subtype': 'residential',
          'actor_agency': 'fire_volunteer',
          'created_at': ago(0),
        },
        {
          'id': 'l2',
          'action': 'incident.resolve',
          'area_id': 'a9',
          'area_designation': 'Area 9.4',
          'created_at': ago(0),
        },
        {
          'id': 'l3',
          'action': 'incident.post_incident_report',
          'area_id': 'a9',
          'created_at': ago(0),
        },
        {
          'id': 'l4',
          'action': 'area.merge',
          'area_id': 'a7',
          'area_designation': 'Area 7.1',
          'metadata': {'merged_designation': 'Area 7.3'},
          'created_at': ago(0),
        },
        {
          'id': 'l5',
          'action': 'incident.self_dispatch',
          'area_id': 'a1',
          'created_at': ago(0),
        },
        // Two in another month, 40 days back.
        {
          'id': 'l6',
          'action': 'incident.reject',
          'area_id': 'a8',
          'area_designation': 'Area 8.2',
          'created_at': ago(60 * 24 * 40),
        },
        {
          'id': 'l7',
          'action': 'incident.decline',
          'area_id': 'a6',
          'area_designation': 'Area 6.1',
          'metadata': {
            'category': 'other',
            'narrative': 'Steam from a dryer vent.',
          },
          'created_at': ago(60 * 24 * 40),
        },
      ];
      final feed = CoordinatorFeed(me: me, api: api());
      final before = manilaTime(now.subtract(const Duration(days: 40)));
      final earlier = monthTitle(before).toUpperCase();
      await pump(tester, MyDecisionsScreen(feed: feed));
      expect(find.bySemanticsLabel('1 Accepted'), findsOneWidget);
      expect(find.bySemanticsLabel('1 Fire out'), findsOneWidget);
      expect(find.bySemanticsLabel('1 Rejected'), findsOneWidget);
      expect(find.text('THIS MONTH'), findsOneWidget);
      expect(find.text('Area 1.2 · Accepted'), findsOneWidget);
      // What was burning, once a crew said; else only that it was reported.
      expect(find.textContaining('Structural fire · today'), findsOneWidget);
      expect(find.textContaining('Fire report · today'), findsNWidgets(2));
      expect(find.text('Area 9.4 · Fire out, report filed'), findsOneWidget);
      expect(find.text('Area 7.3 · Merged into Area 7.1'), findsOneWidget);
      expect(find.text('4 SHOWN'), findsNothing);
      expect(find.text('3 SHOWN'), findsOneWidget);
      // The month before, under its name, with what the unit found instead.
      await tester.scrollUntilVisible(
        find.text('Area 6.1 · Declined on scene'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await settle(tester);
      expect(find.text(earlier), findsOneWidget);
      expect(find.text('2 SHOWN'), findsOneWidget);
      expect(
        find.text(
          'Steam from a dryer vent · '
          '${dayText(now.subtract(const Duration(days: 40)).toLocal())}',
        ),
        findsOneWidget,
      );
      // A count narrows the list, and its months with it.
      await tester.scrollUntilVisible(
        find.bySemanticsLabel('1 Rejected'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.bySemanticsLabel('1 Rejected'));
      await settle(tester);
      expect(find.text('THIS MONTH'), findsNothing);
      expect(find.text(earlier), findsOneWidget);
      expect(find.text('Area 8.2 · Rejected'), findsOneWidget);
      expect(find.text('Area 6.1 · Declined on scene'), findsNothing);
      feed.dispose();
      await done(tester);
    });

    test('a long finding is cut at a word', () {
      DecisionEntry found(String said) => DecisionEntry(Decision.declined, {
        'metadata': {'narrative': said},
      });
      expect(found('No fire.').about, 'No fire');
      expect(found('  ').about, 'Fire report');
      final cut = found(
        'No fire. Steam from a neighbour’s dryer vent was mistaken for smoke '
        'by someone across the street.',
      ).about;
      expect(cut, 'No fire. Steam from a neighbour’s dryer vent was mistaken…');
    });
  });

  group('the profile (Figma COO-15, COO-15b)', () {
    Future<CoordinatorFeed> openProfile(
      WidgetTester tester,
      Map<String, dynamic> who,
    ) async {
      final feed = CoordinatorFeed(me: who, api: api());
      await pump(tester, Scaffold(body: ProfileTab(feed: feed)));
      return feed;
    }

    /// Every title down the screen, top to bottom.
    Future<List<String>> titles(WidgetTester tester) async {
      final seen = <String>[];
      for (var i = 0; i < 14; i++) {
        for (final row in tester.widgetList<ListRow>(find.byType(ListRow))) {
          if (!seen.contains(row.title)) seen.add(row.title);
        }
        await tester.drag(
          find.byType(Scrollable).first,
          const Offset(0, -260),
          warnIfMissed: false,
        );
        await settle(tester);
      }
      return seen;
    }

    testWidgets('the team first, then your decisions; Account comes last', (
      tester,
    ) async {
      final feed = await openProfile(tester, me);
      final rows = await titles(tester);
      expect(rows.take(5), [
        'R. Alonzo',
        'You can accept and reject',
        'Fire alert sound',
        'Alert volume',
        'Map rotation',
      ]);
      int at(String title) => rows.indexOf(title);
      expect(at('Responders'), 5);
      expect(at('My decisions'), 6);
      expect(at('Affiliate registration'), greaterThan(at('My decisions')));
      expect(at('Language'), greaterThan(at('Affiliate registration')));
      feed.dispose();
      await done(tester);
    });

    testWidgets('what each agency may do is what the server lets it', (
      tester,
    ) async {
      Future<(List<String>, List<String>)> lists(String agency) async {
        await pump(
          tester,
          PermissionsScreen(
            key: ValueKey(agency),
            me: {...me, 'agency_type': agency},
          ),
        );
        final shown = tester.widget<CapabilitiesScreen>(
          find.byType(CapabilitiesScreen),
        );
        return (
          [for (final (title, _) in shown.can) title],
          [for (final (title, _) in shown.cannot) title],
        );
      }

      const accounts = 'Create Responder accounts';
      const level = 'Set the alarm level';
      const reject = 'Reject an incident';
      const hydrant = 'Check hydrants and cisterns';
      final (volunteerCan, volunteerCannot) = await lists('fire_volunteer');
      expect(
        volunteerCan,
        containsAll([
          reject,
          'Request water, equipment, backup or escalation',
          hydrant,
          accounts,
        ]),
      );
      expect(volunteerCannot, contains(level));
      final (bfpCan, bfpCannot) = await lists('bfp');
      expect(
        bfpCan,
        containsAll([reject, level, 'Request water, equipment or backup']),
      );
      expect(bfpCannot, isNot(contains(level)));
      final (policeCan, policeCannot) = await lists('police');
      expect(
        policeCan,
        containsAll([
          'Merge or keep separate',
          'Request equipment or backup',
          accounts,
        ]),
      );
      expect(policeCan, isNot(contains(hydrant)));
      expect(policeCannot, containsAll([reject, level]));
      await done(tester);
    });
  });

  group('a report', () {
    testWidgets('says the street where the phone was, and the degrees', (
      tester,
    ) async {
      await pump(
        tester,
        const ReportDetailScreen(
          number: 1,
          report: {
            'id': 'r1',
            'reporter_name': 'Ana',
            'device_lat': 14.5378,
            'device_lng': 121.0014,
            'user_verified_percent': 100,
            'selected_agencies': ['fire_volunteer'],
          },
        ),
      );
      expect(
        find.text(
          'F. Victor Street, Barangay 76, Pasay City · '
          '14.5378° N, 121.0014° E',
        ),
        findsOneWidget,
      );
      await done(tester);
    });
  });

  group('the parts', () {
    test('the rail puts the owed report inside Fire out', () {
      expect(LifecycleRail.indexOf('reported'), 0);
      expect(LifecycleRail.indexOf('arrived'), 3);
      expect(LifecycleRail.indexOf('post_incident_report'), 4);
      expect(LifecycleRail.indexOf('closed'), 5);
    });

    test('alarm levels read as BFP says them', () {
      expect(alarmWord('first_alarm'), '1st alarm');
      expect(alarmWord('fourth_alarm'), '4th alarm');
      expect(alarmWord(null), 'None yet');
    });

    test('only a level above the Area can be asked for', () {
      // The server's ladder, lowest first, from 1st alarm: Positive is what a
      // verified fire starts at, and nobody asks for it.
      expect(levelsAbove(null), kAlarmLadder.skip(1));
      expect(levelsAbove(kInitialAlarmLevel), kAlarmLadder.skip(1));
      expect(levelsAbove('second_alarm'), [
        'third_alarm',
        'fourth_alarm',
        'fifth_alarm',
        'general_alarm',
      ]);
      expect(levelsAbove('general_alarm'), isEmpty);
    });
  });
}
