import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/models/area_view.dart';
import 'package:replit/models/ciar.dart';
import 'package:replit/screens/subadmin/incident_record_screen.dart';
import 'package:replit/screens/subadmin/incident_records_screen.dart';
import 'package:replit/screens/subadmin/post_incident_report_screen.dart';
import 'package:replit/screens/subadmin/report_sent_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/staff_shell.dart' show StaffAccount;

import 'drawing_words.dart';
import 'real_font.dart';
import 'sent_names.dart';

/// Design review only: draws "Close the incident" (REPLIT (MAIN) 06 ·
/// Coordinator, COO-13 to COO-14d) to PNGs in $SHOTS_DIR at the Figma frame
/// size (402 × 874), dark and light, to lay beside the frames. Skipped unless
/// SHOTS_DIR is set, so the normal suite never runs it. SHOTS_LANG=tl draws
/// them in Tagalog.
void main() {
  final out = Platform.environment['SHOTS_DIR'];
  final tagalog = Platform.environment['SHOTS_LANG'] == 'tl';
  final skip = out == null;

  /// A Philippine time of tonight, as the server sends it.
  String at(int hour, int minute, [int second = 0]) {
    final now = DateTime.now();
    return DateTime(
      now.year,
      now.month,
      now.day,
      hour,
      minute,
      second,
    ).toUtc().toIso8601String();
  }

  final incident = <String, dynamic>{
    'id': 'a1',
    'designation': sentName('Near F. Victor Street'),
    'status': 'post_incident_report',
    'centroid_lat': 14.5381,
    'centroid_lng': 121.0014,
    'reported_at': at(21, 38, 51),
    'arrived_at': at(21, 49, 40),
    'resolved_at': at(22, 11, 2),
    'fire_type': 'structural',
    'fire_subtype': 'residential',
    'fire_type_set_at': at(21, 50),
    'fire_type_set_by_name': 'M. Reyes',
    'fire_type_org_id': 'o1',
    'fire_type_org_name': 'Pasay Fire Volunteers',
  };

  final prefill = {
    'water_used': [
      {
        'source_type': 'hydrant',
        'source_id': 'h74',
        'name': 'H-074 · Taft Avenue hydrant',
        'worked': true,
        'recorded_by': 'J. Pineda',
        'recorded_at': at(22, 2),
      },
      {
        'source_type': 'hydrant',
        'source_id': 'h91',
        'name': 'H-091 · Protacio hydrant',
        'worked': false,
        'recorded_by': 'A. Santos',
        'recorded_at': at(22, 4),
      },
    ],
    'backup': [
      {
        'organization_id': 'o2',
        'name': 'BFP Pasay',
        'agency': 'bfp',
        'units': 2,
        'arrived': true,
      },
      {
        'organization_id': 'o3',
        'name': 'Pasay City Rescue',
        'agency': 'medical',
        'units': 1,
        'arrived': true,
      },
    ],
  };

  const members = [
    {'id': 'u1', 'full_name': 'M. Bautista'},
    {'id': 'u2', 'full_name': 'J. Pineda'},
    {'id': 'u3', 'full_name': 'C. Lim'},
  ];

  final dispatches = [
    {
      'id': 'd1',
      'responder_id': 'u1',
      'responder_name': 'M. Bautista',
      'status': 'completed',
      'vehicle_name': 'Tanker 1',
      'crew_role': 'Driver',
      'dispatched_at': at(21, 43),
    },
    {
      'id': 'd2',
      'responder_id': 'u2',
      'responder_name': 'J. Pineda',
      'status': 'completed',
      'vehicle_name': 'Tanker 1',
      'crew_role': 'Nozzle',
      'dispatched_at': at(21, 44),
    },
  ];

  final whole = {
    ...jsonDecode(File('test/fixtures/ciar.json').readAsStringSync())
        as Map<String, dynamic>,
    'fire_out_at': at(22, 11, 2),
    'report_sent_at': at(22, 24, 8),
    'locked_at': at(22, 26),
  };

  final writing = {
    'area_id': 'a1',
    'reference': 'IR-2026-00142',
    'designation': sentName('Near F. Victor Street'),
    'status': 'post_incident_report',
    'state': 'writing',
    'fire_type': 'structural',
    'fire_subtype': 'residential',
    'report_sent_at': at(22, 24, 8),
  };

  final correction = {
    'id': 'c1',
    'at': at(23, 14),
    'by_name': 'E. Navarro',
    'by_role': 'admin',
    'field': 'fire_type',
    'label': 'Fire type',
    'was': 'Structural — Residential',
    'now': 'Structural — Commercial',
  };

  http.Response json(Object body, [int status = 200]) => http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  ApiClient api(Map<String, dynamic> ciar) => ApiClient(
    client: MockClient((req) async {
      final p = req.url.path;
      if (p.endsWith('/prefill')) return json(prefill);
      if (p.endsWith('/post-incident-report')) {
        return json({'message': 'None'}, 404);
      }
      if (p.endsWith('/ciar')) return json(ciar);
      if (p.endsWith('/members')) return json(members);
      if (p.endsWith('/dispatches')) return json(dispatches);
      if (p == '/equipment') {
        return json([
          {
            'id': 'e1',
            'name': 'Tanker 1',
            'category': 'fire_truck',
            'unit_type': 'tanker',
            'capacity_liters': 1500,
          },
        ]);
      }
      if (p == '/ai-summaries') {
        Map<String, dynamic> row(String name, String state, int day) => {
          'area_id': 'a$day',
          'designation': sentName(name),
          'status': state == 'ready' ? 'closed' : 'post_incident_report',
          'reported_at': '2026-12-${'$day'.padLeft(2, '0')}T13:38:51Z',
          'teams': ['Pasay Fire Volunteers', if (day.isEven) 'BFP Pasay'],
          'state': state,
          'pir_waiting': 2,
        };
        return json([
          row('Near F. Victor Street', 'writing', 23),
          row('Near Tramo Street', 'waiting', 22),
          row('Near Libertad Street', 'ready', 19),
          row('Near Taft Avenue', 'ready', 14),
          row('Near Harrison Street', 'unavailable', 9),
        ]);
      }
      return json(incident);
    }),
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
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PlaceNames.clear();
    PlaceNames.lookUp = (_, _) async => const PlaceName(
      street: 'F. Victor Street',
      place: 'Barangay 76, Pasay',
    );
    StaffAccount.current = const {
      'id': 'u9',
      'role': 'sub_admin',
      'agency_type': 'fire_volunteer',
      'organization_name': 'Pasay Fire Volunteers',
      'full_name': 'M. Reyes',
      'primary_org_id': 'o1',
    };
    LanguageChoice.current.value = tagalog ? AppLanguage.tl : AppLanguage.en;
  });
  tearDown(() {
    StaffAccount.current = null;
    LanguageChoice.current.value = AppLanguage.en;
  });

  Future<void> frames(WidgetTester tester, [int n = 9]) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (i % 3 == 0) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
      }
    }
  }

  Future<void> shoot(
    WidgetTester tester,
    String name,
    Widget screen, {
    required bool light,
    Future<void> Function()? act,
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
    await frames(tester);
    if (act != null) {
      await act();
      await frames(tester);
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
      File(
        '$out/${name}_${light ? 'light' : 'dark'}.png',
      ).writeAsBytesSync(bytes!.buffer.asUint8List());
    });
    writeWords('$out/${name}_${light ? 'light' : 'dark'}.txt');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  Finder key(String name) => find.byKey(ValueKey(name));
  Finder list() => find
      .descendant(of: find.byType(ListView), matching: find.byType(Scrollable))
      .last;

  for (final light in [false, true]) {
    final mode = light ? 'light' : 'dark';

    Widget form() => PostIncidentReportScreen(areaId: 'a1', api: api(writing));

    /// Ticked as the frames have it.
    Future<void> fill(WidgetTester tester) async {
      await tester.tap(key('smoke-grey_white'));
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('coo13 the form ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'coo13',
        form(),
        light: light,
        act: () => fill(tester),
      );
    });

    for (final (name, down) in const [
      ('coo13b', 640.0),
      ('coo13c', 1300.0),
      ('coo13d', 5000.0),
    ]) {
      testWidgets('$name further down ($mode)', skip: skip, (tester) async {
        await shoot(
          tester,
          name,
          form(),
          light: light,
          act: () async {
            await fill(tester);
            tester.state<ScrollableState>(list()).position.jumpTo(down);
            await tester.pump(const Duration(milliseconds: 100));
            if (down > 2000) {
              // The list learns its length as it is built.
              final p = tester.state<ScrollableState>(list()).position;
              p.jumpTo(p.maxScrollExtent);
              await tester.pump(const Duration(milliseconds: 100));
              await tester.tap(key('false-alarm'));
              await tester.pump(const Duration(milliseconds: 100));
              p.jumpTo(p.maxScrollExtent);
            }
          },
        );
      });
    }

    testWidgets('water sheet ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'pir_water',
        form(),
        light: light,
        act: () async {
          tester.state<ScrollableState>(list()).position.jumpTo(640);
          await tester.pump(const Duration(milliseconds: 100));
          await tester.tap(find.textContaining('H-074'));
        },
      );
    });

    testWidgets('equipment sheet ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'pir_equipment',
        form(),
        light: light,
        act: () async {
          tester.state<ScrollableState>(list()).position.jumpTo(1300);
          await tester.pump(const Duration(milliseconds: 100));
          await tester.tap(
            find.text(tagalog ? 'Dinalang kagamitan' : 'Equipment taken'),
            warnIfMissed: false,
          );
          await tester.tap(
            find.textContaining(tagalog ? 'Bilangin' : 'Count what'),
          );
          await frames(tester);
          for (final (item, n) in const [('Hose line', 2), ('Nozzle', 1)]) {
            for (var i = 0; i < n; i++) {
              await tester.tap(
                find.bySemanticsLabel(
                  tagalog ? 'Dagdagan ng isa: $item' : 'One more $item',
                ),
              );
              await tester.pump(const Duration(milliseconds: 100));
            }
          }
        },
      );
    });

    testWidgets('leave sheet ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'pir_leave',
        form(),
        light: light,
        act: () async {
          await fill(tester);
          await tester.binding.handlePopRoute();
        },
      );
    });

    Widget sent(Map<String, dynamic> ciar) => ReportSentScreen(
      areaId: 'a1',
      area: AreaView(incident),
      report: {'reference': 'IR-2026-00142', 'submitted_at': at(22, 24, 8)},
      api: api(ciar),
    );
    for (final (name, ciar) in [
      ('coo14', writing),
      ('coo14b', {...writing, 'state': 'failed', 'reason': 'ai_error'}),
      ('coo14c', whole),
      (
        'coo14w',
        {
          ...writing,
          'state': 'waiting',
          'waiting_on': ['BFP Pasay', 'Pasay City Rescue'],
        },
      ),
      (
        'coo14n',
        {
          ...writing,
          'state': 'failed',
          'reason': 'no_ai_key',
          'status': 'closed',
        },
      ),
    ]) {
      testWidgets('$name report sent ($mode)', skip: skip, (tester) async {
        await shoot(tester, name, sent(ciar), light: light);
      });
    }

    Widget record(Map<String, dynamic> ciar) =>
        IncidentRecordScreen(areaId: 'a1', api: api(ciar));
    testWidgets('coo14d the record ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'coo14d',
        record({
          ...whole,
          'corrections': [correction],
        }),
        light: light,
      );
    });
    testWidgets('coo14d with no correction ($mode)', skip: skip, (
      tester,
    ) async {
      await shoot(tester, 'coo14e', record(whole), light: light);
    });
    for (final (i, name) in const [
      'timeline',
      'scene',
      'evidence',
      'command',
      'resources',
      'narrative',
    ].indexed) {
      testWidgets('part $name ($mode)', skip: skip, (tester) async {
        final ciar = Ciar.fromJson(whole);
        await shoot(
          tester,
          'part${i + 1}_$name',
          CiarPartScreen(ciar: ciar, part: ciar.parts[i]),
          light: light,
        );
      });
    }
    testWidgets('the records ($mode)', skip: skip, (tester) async {
      await shoot(
        tester,
        'records',
        IncidentRecordsScreen(api: api(whole)),
        light: light,
      );
    });
  }
}
