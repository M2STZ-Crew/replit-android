import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/api/api_config.dart';
import 'package:replit/screens/subadmin/incident_record_screen.dart';
import 'package:replit/screens/subadmin/incident_records_screen.dart';
import 'package:replit/theme.dart';

/// The coordinator's incident records (v2.0.2): every fire their teams
/// reported on and where its CIAR stands, and the record itself (Figma
/// COO-14d) — six parts to read, the corrections above them, the PDF through
/// a short-lived link in the browser. It was the list of AI summaries
/// (v1.12.5). Nobody asks for a CIAR, edits it or writes it again.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  /// A CIAR as the server sends it, whole (every name in it is invented).
  final whole =
      jsonDecode(File('test/fixtures/ciar.json').readAsStringSync())
          as Map<String, dynamic>;

  late List<String> calls;
  late List<Map<String, dynamic>> items;
  late Map<String, dynamic> ciar;
  late List<Uri> opened;
  int? listStatus;
  int? ciarStatus;

  Map<String, dynamic> row(String state, {String id = 'a1', int waiting = 0}) =>
      {
        'area_id': id,
        'designation': 'Near Example Street',
        'status': state == 'ready' ? 'closed' : 'post_incident_report',
        // 5:30 PM UTC on the 4th is 1:30 AM on the 5th in the Philippines.
        'reported_at': '2026-10-04T17:30:00Z',
        'reports_filed': 2,
        'teams': ['Hercules Fire Brigade', 'BFP Pasay'],
        'last_filed_at': '2026-10-05T01:00:00Z',
        'state': state,
        'pir_waiting': waiting,
      };

  Future<bool> openLink(Uri uri) async {
    opened.add(uri);
    return true;
  }

  http.Response json(Object body, [int status = 200]) => http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  ApiClient api() => ApiClient(
    client: MockClient((req) async {
      final path = req.url.path;
      calls.add('${req.method} $path');
      if (path == '/ai-summaries') {
        return listStatus == null
            ? json(items)
            : json({
                'error': 'forbidden',
                'message': 'You do not have permission to read these records.',
              }, listStatus!);
      }
      if (path.endsWith('/ciar')) {
        return ciarStatus == null
            ? json(ciar)
            : json({'message': 'Not Found'}, ciarStatus!);
      }
      if (req.method == 'POST' && path.endsWith('/report-link')) {
        return json({
          'path': '/incidents/a1/report-download?token=abc.123.sig',
          'expires_at': '2026-10-05T08:05:00Z',
        });
      }
      return json({
        'id': 'a1',
        'designation': 'Near Example Street',
        'status': 'closed',
      });
    }),
  );

  setUp(() {
    calls = [];
    opened = [];
    listStatus = null;
    ciarStatus = null;
    items = [row('ready')];
    ciar = whole;
  });

  Future<void> pump(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: screen));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// The list on top is built as it scrolls: go down to [finder].
  Future<void> bring(WidgetTester tester, Finder finder) =>
      tester.scrollUntilVisible(
        finder,
        120,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .last,
      );

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await bring(tester, finder);
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  group('the list', () {
    Widget list() => IncidentRecordsScreen(api: api(), openLink: openLink);
    int reads() => calls.where((c) => c == 'GET /ai-summaries').length;

    testWidgets('one row per fire: its name, the Philippine day, the teams', (
      tester,
    ) async {
      await pump(tester, list());
      expect(tester.takeException(), isNull);
      expect(find.text('INCIDENT RECORDS'), findsOneWidget);
      expect(find.text('Near Example Street'), findsOneWidget);
      expect(
        find.text('5 Oct 2026 · Hercules Fire Brigade · BFP Pasay'),
        findsOneWidget,
      );
      expect(find.text('1 SHOWN'), findsOneWidget);
    });

    testWidgets('each says where its CIAR stands', (tester) async {
      items = [
        row('ready'),
        row('writing', id: 'a2'),
        row('waiting', id: 'a3', waiting: 1),
        row('waiting', id: 'a4', waiting: 3),
        row('unavailable', id: 'a5'),
      ];
      await pump(tester, list());
      expect(find.textContaining('Writing the CIAR · 5 Oct'), findsOneWidget);
      expect(
        find.textContaining('Waiting for 1 more report · 5 Oct'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Waiting for 3 more reports · 5 Oct'),
        findsOneWidget,
      );
      expect(find.textContaining('No CIAR · 5 Oct'), findsOneWidget);
    });

    testWidgets('looks again by itself while one is written, then stops', (
      tester,
    ) async {
      items = [row('writing')];
      await pump(tester, list());
      expect(find.textContaining('Writing the CIAR'), findsOneWidget);
      expect(reads(), 1);

      items = [row('ready')];
      await tester.pump(const Duration(seconds: 10));
      await tester.pump();
      expect(reads(), 2);
      expect(find.textContaining('Writing the CIAR'), findsNothing);

      await tester.pump(const Duration(seconds: 30));
      expect(reads(), 2, reason: 'nothing being written, nothing to check');
    });

    testWidgets('a row opens the record', (tester) async {
      await pump(tester, list());
      await tester.tap(find.text('Near Example Street'));
      await tester.pumpAndSettle();
      expect(find.byType(IncidentRecordScreen), findsOneWidget);
      expect(find.text('CIAR · IR-2026-00142'), findsOneWidget);
    });

    testWidgets('nothing on record yet', (tester) async {
      items = [];
      await pump(tester, list());
      expect(find.text('NO INCIDENT RECORDS YET'), findsOneWidget);
    });

    testWidgets('the server refusing says why, and it can be tried again', (
      tester,
    ) async {
      listStatus = 403;
      await pump(tester, list());
      expect(
        find.text('You do not have permission to read these records.'),
        findsOneWidget,
      );
      listStatus = null;
      await tester.tap(find.text('TRY AGAIN'));
      await tester.pumpAndSettle();
      expect(find.text('Near Example Street'), findsOneWidget);
    });
  });

  group('the record (COO-14d)', () {
    Widget record() =>
        IncidentRecordScreen(areaId: 'a1', api: api(), openLink: openLink);

    testWidgets('six parts in order, each with what it comes to', (
      tester,
    ) async {
      await pump(tester, record());
      expect(tester.takeException(), isNull);
      expect(find.text('INCIDENT RECORD'), findsOneWidget);
      // 14:26 UTC is 10:26 at night in the Philippines.
      expect(
        find.textContaining(RegExp(r'^Locked 28 Nov.*, 10:26 PM · read only$')),
        findsOneWidget,
      );
      const lines = {
        'timeline': 'I · Timeline and confidence',
        'scene': 'II · Scene profile',
        'evidence': 'III · Evidence trail',
        'command': 'IV · Command audit log',
        'resources': 'V · Resources and logistics',
        'narrative': 'VI · Formal narrative',
      };
      String? above;
      for (final MapEntry(:key, value: line) in lines.entries) {
        final part = find.byKey(ValueKey('ciar-$key'));
        await bring(tester, part);
        expect(
          find.descendant(of: part, matching: find.text(line)),
          findsOneWidget,
        );
        if (above != null) {
          expect(
            tester.getTopLeft(find.byKey(ValueKey('ciar-$above'))).dy,
            lessThan(tester.getTopLeft(part).dy),
          );
        }
        above = key;
      }
      expect(find.text('2 hydrants · 3 agencies on scene'), findsOneWidget);
    });

    testWidgets('nothing on it edits, and it is not asked for again', (
      tester,
    ) async {
      await pump(tester, record());
      expect(find.textContaining('Read only.'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      for (final word in const ['Edit', 'Regenerate', 'TRY AGAIN']) {
        expect(find.text(word), findsNothing);
      }
      await tester.pump(const Duration(minutes: 5));
      expect(calls.where((c) => c.endsWith('/ciar')), hasLength(1));
    });

    testWidgets('a part opens with its lines as they were locked', (
      tester,
    ) async {
      await pump(tester, record());
      await tap(tester, find.byKey(const ValueKey('ciar-scene')));
      expect(find.byType(CiarPartScreen), findsOneWidget);
      expect(find.text('SCENE PROFILE'), findsOneWidget);
      expect(find.text('Fire type'), findsOneWidget);
      expect(find.text('Structural — Residential'), findsOneWidget);
      expect(find.text('Grey-white (wood, paper)'), findsOneWidget);
    });

    testWidgets('a team is named over its own report', (tester) async {
      await pump(tester, record());
      await tap(tester, find.byKey(const ValueKey('ciar-resources')));
      await bring(tester, find.text('EXAMPLE FIRE VOLUNTEERS'));
      expect(
        find.text('Reported by Example Captain, 10:24:08 PM'),
        findsOneWidget,
      );
    });

    testWidgets('the narrative says it is by AI', (tester) async {
      await pump(tester, record());
      await tap(tester, find.byKey(const ValueKey('ciar-narrative')));
      expect(
        find.textContaining('Written by AI from parts I to V.'),
        findsOneWidget,
      );
      final text = tester.widget<Text>(
        find.descendant(
          of: find.byType(CiarPartScreen),
          matching: find.byKey(const ValueKey('ciar-narrative')),
        ),
      );
      expect(text.data, startsWith('At 9:38 PM on November 28, 2026'));
    });

    testWidgets('a correction stands above the parts, which stay the same', (
      tester,
    ) async {
      ciar = {
        ...whole,
        'corrections': [
          {
            'id': 'c1',
            'at': '2026-11-29T00:14:00Z',
            'by_name': 'E. Navarro',
            'by_role': 'admin',
            'organization': 'Example Fire Volunteers',
            'field': 'fire_type',
            'label': 'Fire type',
            'was': 'Structural — Residential',
            'now': 'Structural — Commercial',
            'reason': 'The ground floor is a shop.',
          },
        ],
      };
      await pump(tester, record());
      expect(
        find.textContaining('Correction on record · 29 Nov'),
        findsOneWidget,
      );
      expect(
        find.text(
          'E. Navarro (Admin) recorded: fire type is Structural — Commercial, '
          'not Structural — Residential. The CIAR below is unchanged.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Structural — Residential · grey-white smoke'),
        findsOneWidget,
      );
    });

    testWidgets('Download PDF hands the browser a link', (tester) async {
      await pump(tester, record());
      await tap(tester, find.text('DOWNLOAD PDF'));
      expect(calls, contains('POST /incidents/a1/report-link'));
      expect(opened, [
        Uri.parse(
          '${ApiConfig.baseUrl}/incidents/a1/report-download?token=abc.123.sig',
        ),
      ]);
    });

    testWidgets('before the CIAR is written it says who is still to send', (
      tester,
    ) async {
      ciar = {
        ...whole,
        'state': 'waiting',
        'status': 'post_incident_report',
        'waiting_on': ['BFP Pasay'],
        'locked_at': null,
        'parts': <Object>[],
      };
      await pump(tester, record());
      expect(find.text('Waiting for 1 more report'), findsOneWidget);
      expect(find.textContaining('Still to send: BFP Pasay.'), findsOneWidget);
      expect(find.byKey(const ValueKey('ciar-timeline')), findsNothing);
      expect(find.text('DOWNLOAD PDF'), findsOneWidget);
    });

    testWidgets('a server from before the CIAR still gives its PDF', (
      tester,
    ) async {
      ciarStatus = 404;
      await pump(tester, record());
      expect(find.text('No CIAR for this incident'), findsOneWidget);
      await tap(tester, find.text('DOWNLOAD PDF'));
      expect(opened, hasLength(1));
    });

    testWidgets('what could not be read can be tried again', (tester) async {
      ciarStatus = 500;
      await pump(tester, record());
      expect(find.text('RECORD UNAVAILABLE'), findsOneWidget);
      ciarStatus = null;
      await tester.tap(find.text('TRY AGAIN'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ciar-timeline')), findsOneWidget);
    });
  });
}
