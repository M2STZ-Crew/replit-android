import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/api/ciar_watch.dart';
import 'package:replit/api/live_hub.dart';
import 'package:replit/api/live_refresh.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/models/ciar.dart';
import 'package:replit/models/field_ops.dart' show CiarState;
import 'package:replit/models/post_incident_report.dart';
import 'package:replit/screens/subadmin/incident_record_screen.dart';
import 'package:replit/screens/subadmin/post_incident_report_screen.dart';
import 'package:replit/screens/subadmin/report_sent_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/staff_shell.dart' show StaffAccount;

/// v2.0.2 (Stage 4; Figma "Close the incident", COO-13 to COO-14d; server
/// v1.12.57): the Post-Incident Report says what the team saw, the water and
/// the backup; the CIAR is written from every team's report; and the incident
/// closes when it is attached. The record itself is in
/// incident_records_test.dart, the rest of the form in v10_test.dart.
void main() {
  const me = {
    'id': 'u9',
    'role': 'sub_admin',
    'agency_type': 'fire_volunteer',
    'full_name': 'Ramon Dizon',
    'primary_org_id': 'o1',
  };

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    StaffAccount.current = me;
    // No place lookups, and nothing pushed unless a test pushes it.
    LiveRefresh.feedFor = (_) => _FakeFeed();
  });
  tearDown(() {
    StaffAccount.current = null;
    LiveRefresh.feedFor = ChannelFeed.new;
    LanguageChoice.current.value = AppLanguage.en;
  });

  http.Response json(Object? body, [int status = 200]) => http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  /// That time of the evening of 28 November on this machine's own clock, as
  /// the server sends it. The form shows its times by the phone's clock, so
  /// they read the same in any time zone (GitHub's builds run on UTC).
  String tonight(int hour, int minute, [int second = 0]) =>
      DateTime(2026, 11, 28, hour, minute, second).toUtc().toIso8601String();

  final incident = <String, dynamic>{
    'id': 'a4',
    'designation': 'Near Example Street',
    'status': 'post_incident_report',
    'reported_at': tonight(21, 38, 51),
    'arrived_at': tonight(21, 49, 40),
    'resolved_at': tonight(22, 11, 2),
    'fire_type': 'structural',
    'fire_subtype': 'residential',
    'fire_type_set_at': tonight(21, 50, 10),
    'fire_type_set_by_name': 'Ramon Dizon',
    'fire_type_set_by': 'u9',
    'fire_type_org_id': 'o1',
    'fire_type_org_name': 'Example Fire Volunteers',
  };

  final prefill = {
    'water_used': [
      {
        'source_type': 'hydrant',
        'source_id': 'h74',
        'name': 'H-074 · Sample Avenue',
        'before_pct': 80,
        'after_pct': 20,
        'recorded_by': 'J. Pineda',
        'recorded_at': tonight(22, 2),
      },
    ],
    'backup': [
      {
        'organization_id': 'o2',
        'name': 'Example BFP Station',
        'agency': 'bfp',
        'units': 2,
        'arrived': true,
      },
      {
        'organization_id': 'o3',
        'name': 'Example Medical Team',
        'agency': 'medical',
        'units': 1,
        'arrived': false,
      },
    ],
  };

  final team = [
    {'id': 'u1', 'full_name': 'Juan Dela Cruz'},
    {'id': 'u2', 'full_name': 'Maria Santos'},
    for (var i = 1; i <= 8; i++) {'id': 'x$i', 'full_name': 'Member $i'},
  ];

  final dispatches = [
    {
      'id': 'd1',
      'responder_id': 'u1',
      'responder_name': 'Juan Dela Cruz',
      'status': 'completed',
      'vehicle_name': 'Apollo',
      'crew_role': 'Driver',
      'dispatched_at': tonight(21, 43),
    },
    {
      'id': 'd2',
      'responder_id': 'u2',
      'responder_name': 'Maria Santos',
      'status': 'completed',
      'vehicle_name': 'Apollo',
      'crew_role': 'nozzle',
      'dispatched_at': tonight(21, 44),
    },
  ];

  const hydrants = [
    {
      'id': 'h74',
      'code': 'H-074',
      'latitude': 14.5381,
      'longitude': 121.0014,
      'address': 'Sample Avenue',
      'effective_status': 'operational',
    },
    {
      'id': 'h91',
      'code': 'H-091',
      'latitude': 14.5383,
      'longitude': 121.0016,
      'address': 'Example Street',
      'effective_status': 'operational',
    },
  ];

  late Map<String, dynamic> ciar;
  late Object? sent;
  late http.Response Function() onSend;
  late http.Response Function() onPrefill;
  late List<String> calls;
  int? ciarStatus;

  /// What the form posted.
  Map<String, dynamic>? posted;

  setUp(() {
    ciar = {
      'area_id': 'a4',
      'reference': 'IR-2026-00142',
      'state': 'writing',
      'status': 'post_incident_report',
    };
    sent = null;
    onPrefill = () => json(prefill);
    onSend = () => json({
      'id': 'p1',
      'reference': 'IR-2026-00142',
      'area_status': 'post_incident_report',
      'submitted_at': '2026-11-28T14:24:08Z',
      'organization_id': 'o1',
    });
    calls = [];
    ciarStatus = null;
    posted = null;
  });

  ApiClient api() => ApiClient(
    client: MockClient((req) async {
      final path = req.url.path;
      calls.add('${req.method} $path');
      if (path.endsWith('/post-incident-report/prefill')) return onPrefill();
      if (path.endsWith('/post-incident-report')) {
        if (req.method == 'POST') {
          posted = jsonDecode(req.body) as Map<String, dynamic>;
          return onSend();
        }
        return sent == null
            ? json({'message': 'No report yet.'}, 404)
            : json(sent);
      }
      if (path.endsWith('/ciar')) {
        return ciarStatus == null
            ? json(ciar)
            : json({'message': 'Down'}, ciarStatus!);
      }
      if (path.endsWith('/organizations/mine/members')) return json(team);
      if (path.endsWith('/dispatches')) return json(dispatches);
      if (path == '/equipment') {
        return json([
          {'id': 'e1', 'name': 'Apollo', 'category': 'fire_truck'},
        ]);
      }
      if (path == '/map/hydrants') return json(hydrants);
      if (path.startsWith('/map/') || path.contains('water')) return json([]);
      return json(incident);
    }),
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pump(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ValueListenableBuilder(
        valueListenable: LanguageChoice.current,
        builder: (_, _, _) => MaterialApp(theme: buildAppTheme(), home: screen),
      ),
    );
    await settle(tester);
  }

  /// The screen on top's own list.
  Finder scroller() => find
      .descendant(of: find.byType(ListView), matching: find.byType(Scrollable))
      .last;

  Future<void> bring(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.drag(scroller(), const Offset(0, 6000));
      await tester.pumpAndSettle();
    }
    await tester.scrollUntilVisible(finder, 200, scrollable: scroller());
    await tester.ensureVisible(finder);
    await tester.pump();
  }

  Future<void> tapIn(WidgetTester tester, Finder finder) async {
    await bring(tester, finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// A control in the sheet over the form.
  Future<void> tapSheet(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.last);
    await tester.pump();
    await tester.tap(finder.last);
    await tester.pumpAndSettle();
  }

  Finder byKey(String key) => find.byKey(ValueKey(key));

  Future<void> take(WidgetTester tester, String item, [int count = 1]) async {
    await tapIn(tester, find.bySemanticsLabel(RegExp('^Equipment taken: ')));
    for (var i = 0; i < count; i++) {
      await tapSheet(tester, find.bySemanticsLabel('One more $item'));
    }
    await tapSheet(tester, find.text('DONE'));
  }

  Future<void> send(WidgetTester tester) async {
    await tester.tap(byKey('send-report'));
    await tester.pumpAndSettle();
    await tester.tap(byKey('send-report-confirm'));
    await settle(tester);
  }

  group('the report (COO-13)', () {
    Widget form() => PostIncidentReportScreen(areaId: 'a4', api: api());

    testWidgets('starts from what the system has, and sends what was seen', (
      tester,
    ) async {
      await pump(tester, form());
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Structural — Residential'), findsWidgets);
      expect(find.text('Set at 9:50 PM by you'), findsOneWidget);

      await tapIn(tester, byKey('smoke-grey_white'));
      await tapIn(tester, byKey('smoke-thick_black'));
      await tapIn(tester, byKey('sign-electrical_arcing'));
      // The level a unit recorded at the fire, and who did.
      await bring(tester, find.text('H-074 · Sample Avenue'));
      expect(find.text('80% → 20%'), findsOneWidget);
      expect(find.text('Updated by J. Pineda 10:02 PM'), findsOneWidget);
      // Who came is ticked; who never arrived is there to tick.
      await bring(tester, find.text('Example BFP Station — 2 units'));
      expect(find.text('Example Medical Team — 1 unit'), findsOneWidget);
      await take(tester, 'Hose line', 2);
      await send(tester);

      expect(posted!['smoke_colours'], ['thick_black', 'grey_white']);
      expect(posted!['scene_signs'], ['electrical_arcing']);
      expect(posted!['water_used'], [
        {
          'source_type': 'hydrant',
          'source_id': 'h74',
          'name': 'H-074 · Sample Avenue',
          'before_pct': 80,
          'after_pct': 20,
          'recorded_by': 'J. Pineda',
          'recorded_at': tonight(22, 2),
        },
      ]);
      expect(posted!['backup_arrived'], [
        {
          'organization_id': 'o2',
          'name': 'Example BFP Station',
          'agency': 'bfp',
          'units': 2,
        },
      ]);
      expect(posted!['equipment_taken'], ['2 × Hose line']);
      expect(posted!['roster'], [
        {'name': 'Juan Dela Cruz', 'role': 'Driver', 'user_id': 'u1'},
        {'name': 'Maria Santos', 'role': 'Nozzle', 'user_id': 'u2'},
      ]);
      expect(find.byType(ReportSentScreen), findsOneWidget);
    });

    testWidgets('a level can be put right, left unknown, or taken off', (
      tester,
    ) async {
      await pump(tester, form());
      await tapIn(tester, find.text('H-074 · Sample Avenue'));
      // Before is not known after all.
      await tapSheet(tester, find.text('Not known').first);
      await tapSheet(tester, byKey('water-used-save'));
      await bring(tester, find.text('H-074 · Sample Avenue'));
      expect(find.text('20% left'), findsOneWidget);
      expect(find.textContaining('Updated by you'), findsOneWidget);

      await tapIn(tester, find.text('H-074 · Sample Avenue'));
      await tapSheet(tester, find.text('TAKE IT OFF THE REPORT'));
      expect(find.text('H-074 · Sample Avenue'), findsNothing);
      await take(tester, 'Nozzle');
      await send(tester);
      expect(posted!['water_used'] ?? const [], isEmpty);
    });

    testWidgets('a source nobody recorded is added from those nearby', (
      tester,
    ) async {
      await pump(tester, form());
      await tapIn(tester, find.text('Add another water source'));
      await settle(tester);
      // The one on the report already is not offered twice.
      expect(find.textContaining('H-091'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.textContaining('H-074'),
        ),
        findsNothing,
      );
      await tapSheet(tester, find.textContaining('H-091'));
      await tapSheet(tester, byKey('water-used-save'));
      await bring(tester, find.text('H-091 · Example Street'));
      expect(find.text('Not known'), findsOneWidget);
    });

    testWidgets('backup that never came can be unticked', (tester) async {
      await pump(tester, form());
      await tapIn(tester, find.text('Example BFP Station — 2 units'));
      await take(tester, 'Ladder');
      await send(tester);
      expect(posted!['backup_arrived'] ?? const [], isEmpty);
    });

    testWidgets('a big team shows those who went, then the rest', (
      tester,
    ) async {
      await pump(tester, form());
      await bring(tester, find.text('Show the rest of the team (4)'));
      expect(find.text('Member 8'), findsNothing);
      await tapIn(tester, find.text('Show the rest of the team (4)'));
      await bring(tester, find.text('Member 8'));
      expect(find.textContaining('Show the rest'), findsNothing);
    });

    testWidgets('leaving a form that was filled in asks first', (tester) async {
      await pump(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => form())),
            child: const Text('OPEN'),
          ),
        ),
      );
      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();
      // Nothing changed: it closes.
      await tester.pressBack();
      expect(find.byType(PostIncidentReportScreen), findsNothing);

      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();
      await tapIn(tester, byKey('smoke-other'));
      await tester.pressBack();
      expect(find.text('Leave without sending?'), findsOneWidget);
      await tester.tap(find.text('KEEP FILLING IT IN'));
      await tester.pumpAndSettle();
      expect(find.byType(PostIncidentReportScreen), findsOneWidget);

      await tester.pressBack();
      await tester.tap(find.text('LEAVE'));
      await tester.pumpAndSettle();
      expect(find.byType(PostIncidentReportScreen), findsNothing);
      expect(posted, isNull);
    });

    testWidgets('a team that did not join has no report to send', (
      tester,
    ) async {
      onPrefill = () => json({
        'error': 'not_joined',
        'message': 'Your team did not join this incident.',
      }, 403);
      await pump(tester, form());
      expect(find.text('No report from your team'), findsOneWidget);
      expect(
        find.text('Your team did not join this incident.'),
        findsOneWidget,
      );
      expect(byKey('send-report'), findsNothing);
    });

    testWidgets('a team that has sent its report sees where it stands', (
      tester,
    ) async {
      sent = {
        'id': 'p1',
        'organization_id': 'o1',
        'reference': 'IR-2026-00142',
        'submitted_at': '2026-11-28T14:24:08Z',
      };
      await pump(tester, form());
      expect(find.byType(ReportSentScreen), findsOneWidget);
      expect(byKey('send-report'), findsNothing);
    });

    testWidgets('another team having sent theirs does not stop this one', (
      tester,
    ) async {
      sent = {'id': 'p2', 'organization_id': 'o2'};
      await pump(tester, form());
      expect(byKey('send-report'), findsOneWidget);
    });

    testWidgets('two captains of one team: the second sees the first’s', (
      tester,
    ) async {
      await pump(tester, form());
      await take(tester, 'SCBA');
      onSend = () {
        sent = {'id': 'p1', 'organization_id': 'o1'};
        return json({
          'error': 'conflict',
          'message': 'Your team has already filed its report.',
        }, 409);
      };
      await send(tester);
      expect(
        find.text('Your team has already filed its report.'),
        findsOneWidget,
      );
      expect(find.byType(ReportSentScreen), findsOneWidget);
    });

    testWidgets('a server from before v1.12.57 still takes a report', (
      tester,
    ) async {
      onPrefill = () => json({'message': 'Not Found'}, 404);
      await pump(tester, form());
      await bring(tester, find.text('Add the water source you used'));
      await bring(
        tester,
        find.text('No other organization answered this fire.'),
      );
      await take(tester, 'SCBA');
      await send(tester);
      expect(posted!['truck_label'], 'Apollo');
    });
  });

  group('report sent (COO-14)', () {
    Widget screen() => ReportSentScreen(
      areaId: 'a4',
      designation: 'Near Example Street',
      report: const {
        'reference': 'IR-2026-00142',
        'submitted_at': '2026-11-28T14:24:08Z',
      },
      api: api(),
    );

    Finder step(String title, String state) =>
        find.bySemanticsLabel(RegExp('^$title, $state'));

    testWidgets('the CIAR is being written', (tester) async {
      await pump(tester, screen());
      expect(find.text('REPORT SENT'), findsOneWidget);
      expect(step('Report saved', 'done'), findsOneWidget);
      expect(step('Writing the CIAR', 'under way'), findsOneWidget);
      expect(step('Incident closes', 'not under way'), findsOneWidget);
      expect(byKey('lit-writing'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('it closes the incident by itself once attached', (
      tester,
    ) async {
      final feed = _FakeFeed();
      LiveRefresh.feedFor = (_) => feed;
      await pump(tester, screen());
      ciar = {
        ...ciar,
        'state': 'ready',
        'status': 'closed',
        'locked_at': '2026-11-28T14:26:00Z',
      };
      feed.pushes.add({'type': 'incident_closed'});
      await settle(tester);
      expect(find.text('INCIDENT CLOSED'), findsOneWidget);
      expect(find.textContaining('CIAR attached 28 Nov'), findsOneWidget);
      expect(step('CIAR attached', 'done'), findsOneWidget);
      expect(step('Incident closed', 'done'), findsOneWidget);

      await tester.tap(find.text('View'));
      await tester.pumpAndSettle();
      expect(find.byType(IncidentRecordScreen), findsOneWidget);
    });

    testWidgets('it waits for the other teams, by name', (tester) async {
      ciar = {
        ...ciar,
        'state': 'waiting',
        'waiting_on': ['Example BFP Station', 'Example Medical Team'],
      };
      await pump(tester, screen());
      expect(step('Writing the CIAR', 'not under way'), findsOneWidget);
      expect(find.text('Waiting for 2 more reports'), findsOneWidget);
      expect(
        find.textContaining(
          'Still to send: Example BFP Station, Example Medical Team.',
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('it could not be written: the report is safe, nothing to '
        'press', (tester) async {
      ciar = {...ciar, 'state': 'failed', 'reason': 'ai_error'};
      await pump(tester, screen());
      expect(step('Writing the CIAR', 'stopped'), findsOneWidget);
      expect(find.text('The CIAR couldn’t be generated'), findsOneWidget);
      expect(find.textContaining('every ten minutes'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a server that writes none says so', (tester) async {
      ciar = {
        ...ciar,
        'state': 'failed',
        'reason': 'no_ai_key',
        'status': 'closed',
      };
      await pump(tester, screen());
      expect(step('No CIAR for this incident', 'not under way'), findsWidgets);
      expect(step('Incident closed', 'done'), findsOneWidget);
      expect(find.textContaining('never edited'), findsNothing);
    });

    testWidgets('a read that did not get through can be tried again', (
      tester,
    ) async {
      ciarStatus = 500;
      await pump(tester, screen());
      expect(find.text('Could not check on the CIAR'), findsOneWidget);
      expect(find.textContaining('Your report is saved.'), findsOneWidget);
      ciarStatus = null;
      await tester.tap(find.text('Try again'));
      await settle(tester);
      expect(find.text('Could not check on the CIAR'), findsNothing);
      expect(byKey('lit-writing'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('in Tagalog', (tester) async {
      LanguageChoice.current.value = AppLanguage.tl;
      await pump(tester, screen());
      expect(find.text('NAIPADALA ANG REPORT'), findsOneWidget);
      expect(find.text('Isinusulat ang CIAR'), findsWidgets);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('following a CIAR', () {
    int reads() => calls.where((c) => c.endsWith('/ciar')).length;

    testWidgets('every few seconds while written, then no more', (
      tester,
    ) async {
      final watch = CiarWatch('a4', api: api())..start();
      await tester.pump();
      expect(watch.ciar!.state, CiarState.generating);
      expect(reads(), 1);
      await tester.pump(CiarWatch.whileWriting);
      expect(reads(), 2);
      ciar = {...ciar, 'state': 'ready', 'status': 'closed'};
      await tester.pump(CiarWatch.whileWriting);
      expect(reads(), 3);
      await tester.pump(const Duration(minutes: 10));
      expect(reads(), 3);
      watch.dispose();
      await tester.pump();
    });

    testWidgets('every minute while it waits', (tester) async {
      ciar = {...ciar, 'state': 'waiting'};
      final watch = CiarWatch('a4', api: api())..start();
      await tester.pump();
      await tester.pump(CiarWatch.whileWriting);
      expect(reads(), 1);
      await tester.pump(CiarWatch.whileWaiting);
      expect(reads(), 2);
      watch.dispose();
      await tester.pump();
    });

    testWidgets('a read that fails keeps what was read', (tester) async {
      final watch = CiarWatch('a4', api: api())..start();
      await tester.pump();
      ciarStatus = 500;
      await tester.pump(CiarWatch.whileWriting);
      expect(watch.ciar!.reference, 'IR-2026-00142');
      expect(watch.error, isNull);
      watch.dispose();
      await tester.pump();
    });

    testWidgets('an older server has none to wait for', (tester) async {
      ciarStatus = 404;
      final watch = CiarWatch('a4', api: api())..start();
      await tester.pump();
      await tester.pump();
      expect(watch.ciar!.noAiKey, isTrue);
      expect(watch.ciar!.settled, isTrue);
      watch.dispose();
      await tester.pump();
    });
  });

  group('the CIAR in words', () {
    final whole = Ciar.fromJson(
      jsonDecode(File('test/fixtures/ciar.json').readAsStringSync())
          as Map<String, dynamic>,
    );

    test('six parts, as the server wrote them', () {
      expect(whole.state, CiarState.ready);
      expect(whole.closed, isTrue);
      expect(whole.parts.map((p) => p.numeral), [
        'I',
        'II',
        'III',
        'IV',
        'V',
        'VI',
      ]);
      expect(whole.parts.last.text, isNotNull);
    });

    test('its names are in the reader’s language, its record is not', () {
      LanguageChoice.current.value = AppLanguage.tl;
      expect(ciarWord('Fire type'), 'Uri ng sunog');
      expect(ciarWord('Report 3'), 'Report 3');
      expect(
        ciarWord('Narrative · Example Fire Volunteers'),
        'Salaysay · Example Fire Volunteers',
      );
      // A straight apostrophe from the server is the same word.
      expect(ciarWord("Reporters' badges"), 'Mga badge ng nag-report');
      expect(
        ciarSub('Reported by M. Reyes, 10:24:08 PM'),
        'Report ni M. Reyes, 10:24:08 PM',
      );
      expect(ciarSub('and 12 more reports'), 'at 12 pang report');
    });

    test('every name in a CIAR is one the app knows', () {
      for (final part in whole.parts) {
        for (final label in [
          part.title,
          part.heading,
          for (final r in part.rows) r.label,
        ]) {
          final name = label.replaceAll("'", '’').split(' · ').first;
          expect(kCiarWords, contains(name));
        }
      }
    });

    test('a long correction is not said inside a sentence', () {
      final long = 'word ' * 30;
      expect(
        CiarCorrection(
          id: 'c1',
          label: 'Narrative',
          was: long,
          now: 'Two rooms were damaged.',
        ).sentence,
        'An Admin recorded a correction of Narrative: Two rooms were damaged.',
      );
    });

    test('when, in as few words as it takes', () {
      final now = DateTime(2026, 11, 28, 23);
      expect(momentText(DateTime(2026, 11, 28, 22, 26), now: now), '10:26 PM');
      expect(
        momentText(DateTime(2026, 11, 27, 22, 26), now: now),
        '27 Nov, 10:26 PM',
      );
      expect(
        momentText(DateTime(2025, 11, 27, 22, 26), now: now),
        '27 Nov 2025, 10:26 PM',
      );
    });

    test('what is on record keeps Philippine time on any phone', () {
      // 5:30 PM UTC on the 27th is 1:30 AM on the 28th in the Philippines.
      final at = DateTime.utc(2026, 11, 27, 17, 30);
      final thatDay = DateTime.utc(2026, 11, 28, 4);
      final theNext = DateTime.utc(2026, 11, 28, 17);
      for (final read in [at, at.toLocal()]) {
        expect(recordMoment(read, now: thatDay), '1:30 AM');
        expect(recordMoment(read, now: thatDay.toLocal()), '1:30 AM');
        expect(recordMoment(read, now: theNext), '28 Nov, 1:30 AM');
      }
    });

    test('equipment is counted', () {
      expect(equipmentText('Nozzle', 1), '1 Nozzle');
      expect(equipmentText('Hose line', 2), '2 × Hose line');
      expect(equipmentText('15 m hose', 1), '1 × 15 m hose');
    });
  });
}

extension on WidgetTester {
  /// The phone's own Back.
  Future<void> pressBack() async {
    await binding.handlePopRoute();
    await pumpAndSettle();
  }
}

/// A channel a test pushes messages into.
class _FakeFeed implements LiveFeed {
  final StreamController<Map<String, dynamic>> pushes =
      StreamController.broadcast(sync: true);

  @override
  ValueListenable<bool> get live => ValueNotifier(true);

  @override
  ValueListenable<bool> get denied => ValueNotifier(false);

  @override
  Stream<Map<String, dynamic>> get messages => pushes.stream;

  @override
  void start() {}

  @override
  void pause() {}

  @override
  void resume() {}

  @override
  Future<void> dispose() async {}
}
