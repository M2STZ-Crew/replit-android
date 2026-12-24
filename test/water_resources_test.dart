import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/location/live_position.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/models/water_source.dart';
import 'package:replit/screens/coordinator/add_water_screen.dart';
import 'package:replit/screens/coordinator/coordinator_shell.dart';
import 'package:replit/screens/coordinator/water_resources.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/app_icons.dart';
import 'package:replit/widgets/coordinator_kit.dart';
import 'package:replit/widgets/design.dart' show AppSwitch;
import 'package:replit/widgets/map_layers_sheet.dart';
import 'package:replit/widgets/sheet_grip.dart';
import 'package:replit/widgets/water_source_sheet.dart';

/// v2.0.2, Figma COO-19: a coordinator's map lists the water within 1 km
/// with the levels units recorded at it, "Map layers" has a switch for every
/// layer, and a new source is added on a screen of its own, at a pin.
void main() {
  const here = LatLng(14.5378, 121.0014);

  /// [metres] north of [here].
  double north(double metres) => here.latitude + metres / 111195;

  String ago(Duration d) =>
      DateTime.now().toUtc().subtract(d).toIso8601String();

  Map<String, dynamic> level(int pct, int days, String by) => {
    'level_pct': pct,
    'recorded_at': ago(Duration(days: days)),
    'organization_name': by,
  };

  Map<String, dynamic> row(
    String id,
    double metres, [
    Map<String, dynamic> more = const {},
  ]) => {
    'id': id,
    'latitude': north(metres),
    'longitude': here.longitude,
    ...more,
  };

  WaterSource of(WaterKind kind, Map<String, dynamic> row) =>
      WaterSource.from(kind, row)!;

  final named = row('h1', 120, {
    'code': 'H-074',
    'address': 'Taft Avenue, Barangay 76',
    'effective_status': 'low_pressure',
    'verified': true,
    'ground_truth_at': ago(const Duration(days: 3)),
    'checked_by_org': 'Malibay Volunteer Fire Brigade',
  });

  /// As most came: from a public map, with only a city.
  final unnamed = row('h2', 50, {
    'address': 'Pasay City',
    'effective_status': 'unknown',
  });
  final cistern = row('c1', 300, {
    'code': 'C-03',
    'name': 'Barangay 76 cistern',
    'address': 'Taft Avenue, Barangay 76',
    'status': 'operational',
    'levels': [
      level(80, 3, 'Malibay Volunteer Fire Brigade'),
      level(85, 14, 'Pasay Fire Volunteers'),
    ],
  });
  final dry = row('w1', 400, {
    'name': 'Libertad canal',
    'levels': [level(0, 14, 'Pasay Fire Volunteers')],
  });
  final far = row('w2', 1200, {'name': 'Tripa de Gallina'});

  setUpAll(() {
    // The maps' tile cache asks for a cache folder; tests have no plugin.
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
    addTearDown(() => LivePosition.instance.here.value = null);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: home));
    await settle(tester);
  }

  /// A screen with a button that runs [open], pressed.
  Future<void> open(
    WidgetTester tester,
    Future<void> Function(BuildContext context) open,
  ) async {
    await pump(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => open(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
  }

  /// Answers every request with [status] and [reply], and keeps what was
  /// sent.
  ({ApiClient api, List<http.Request> sent}) server({
    int status = 201,
    Map<String, dynamic> reply = const {'id': 'r1', 'status': 'pending'},
  }) {
    final sent = <http.Request>[];
    final api = ApiClient(
      client: MockClient((request) async {
        sent.add(request);
        return http.Response(jsonEncode(reply), status);
      }),
    );
    return (api: api, sent: sent);
  }

  group('the record', () {
    test('the newer of a check and a recorded level is the last check', () {
      final hydrant = of(WaterKind.hydrant, {
        ...named,
        'levels': [level(45, 1, 'BFP Pasay')],
      });
      expect(hydrant.lastCheck!.by, 'BFP Pasay');
      expect(
        of(WaterKind.hydrant, {
          ...named,
          'levels': [level(45, 9, 'BFP Pasay')],
        }).lastCheck!.by,
        'Malibay Volunteer Fire Brigade',
      );
      expect(of(WaterKind.hydrant, named).levels, isEmpty);
      expect(of(WaterKind.hydrant, unnamed).lastCheck, isNull);
    });

    test('a level it cannot read is left out', () {
      final source = of(WaterKind.cistern, {
        ...cistern,
        'levels': [
          level(80, 3, 'BFP Pasay'),
          {'level_pct': null, 'recorded_at': ago(Duration.zero)},
          {'level_pct': 40, 'recorded_at': 'soon'},
          'nonsense',
        ],
      });
      expect([for (final l in source.levels) l.pct], [80]);
      expect(of(WaterKind.cistern, {...cistern, 'levels': 3}).levels, isEmpty);
    });

    test('a list calls it by its code, its name and its street', () {
      expect(of(WaterKind.hydrant, named).listTitle, 'H-074 · Taft Avenue');
      expect(of(WaterKind.hydrant, unnamed).listTitle, 'Fire hydrant');
      expect(
        of(WaterKind.cistern, cistern).listTitle,
        'C-03 · Barangay 76 cistern',
      );
      expect(of(WaterKind.water, dry).listTitle, 'Libertad canal');
    });
  });

  group('the list', () {
    Future<void> list(
      WidgetTester tester, {
      List<WaterSource>? sources,
      bool failed = false,
      VoidCallback? onAdd,
      ValueChanged<WaterSource>? onOpen,
      Future<void> Function()? onRetry,
    }) => pump(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: WaterResources(
            sources: sources,
            from: here,
            failed: failed,
            onAdd: onAdd,
            onOpen: onOpen ?? (_) {},
            onRetry: onRetry ?? () async {},
          ),
        ),
      ),
    );

    testWidgets('the nearest first, within 1 km, each with what is known', (
      tester,
    ) async {
      final opened = <String>[];
      var added = 0;
      await list(
        tester,
        sources: [
          of(WaterKind.water, far),
          of(WaterKind.water, dry),
          of(WaterKind.cistern, cistern),
          of(WaterKind.hydrant, named),
          of(WaterKind.hydrant, unnamed),
        ],
        onOpen: (s) => opened.add(s.id),
        onAdd: () => added++,
      );
      expect(find.text('WATER RESOURCES'), findsOneWidget);
      expect(find.text('4 WITHIN 1 KM'), findsOneWidget);
      final tops = [
        for (final title in [
          'Fire hydrant',
          'H-074 · Taft Avenue',
          'C-03 · Barangay 76 cistern',
          'Libertad canal',
        ])
          tester.getTopLeft(find.text(title)).dy,
      ];
      expect(tops, [...tops]..sort());
      expect(find.text('Tripa de Gallina'), findsNothing, reason: '1.2 km');

      expect(find.text('50 m away · Not checked yet'), findsOneWidget);
      expect(
        find.textContaining(
          RegExp(
            r'^1[12]\d m away · Checked 3 days ago · '
            r'Malibay Volunteer Fire Brigade$',
          ),
        ),
        findsOneWidget,
      );
      expect(find.text('Low pressure'), findsOneWidget);
      expect(find.text('80%'), findsOneWidget);
      expect(find.text('0% · not usable'), findsOneWidget);

      await tester.tap(find.text('H-074 · Taft Avenue'));
      await tester.tap(find.text('ADD'));
      expect(opened, ['h1']);
      expect(added, 1);
    });

    testWidgets('who may not add one has no Add', (tester) async {
      await list(tester, sources: const []);
      expect(find.text('NONE WITHIN 1 KM'), findsOneWidget);
      expect(find.textContaining('None is mapped this close'), findsOneWidget);
      expect(find.text('ADD'), findsNothing);
    });

    testWidgets('it lists the nearest 20 and says the rest are on the map', (
      tester,
    ) async {
      await list(
        tester,
        sources: [
          for (var i = 0; i < 25; i++)
            of(WaterKind.hydrant, row('h$i', 100.0 + i * 10)),
        ],
      );
      expect(find.text('25 WITHIN 1 KM'), findsOneWidget);
      expect(find.byType(ListRow), findsNWidgets(WaterResources.listed));
      expect(
        find.text('The nearest 20 are listed. The rest are on the map.'),
        findsOneWidget,
      );
    });

    testWidgets('it says so while loading, and offers to try again', (
      tester,
    ) async {
      await list(tester);
      expect(find.text('Loading…'), findsOneWidget);
      expect(find.textContaining('1 KM'), findsNothing, reason: 'not known');

      var asked = 0;
      await list(tester, failed: true, onRetry: () async => asked++);
      expect(find.text('Loading…'), findsNothing);
      await tester.tap(find.text('TRY AGAIN'));
      await tester.pump();
      expect(asked, 1);
    });
  });

  group('its sheet', () {
    testWidgets('the levels units recorded, for a coordinator who may only '
        'look', (tester) async {
      await open(
        tester,
        (context) => openWaterSource(
          context,
          source: of(WaterKind.cistern, cistern),
          powers: const WaterPowers(),
          api: server().api,
        ),
      );
      expect(find.text('UNDERGROUND CISTERN · C-03'), findsOneWidget);
      expect(find.text('BARANGAY 76 CISTERN'), findsOneWidget);
      expect(find.text('Water level'), findsOneWidget);
      expect(find.text('80%'), findsOneWidget);
      expect(find.text('Last checked'), findsOneWidget);
      expect(
        find.text('3 days ago · Malibay Volunteer Fire Brigade'),
        findsOneWidget,
      );
      expect(find.text('History'), findsOneWidget);
      expect(find.textContaining(RegExp(r'80% · .* 85%$')), findsOneWidget);
      expect(find.text('DIRECTIONS'), findsOneWidget);
      expect(find.text('EDIT DETAILS'), findsNothing);
      expect(find.textContaining('View only.'), findsOneWidget);
    });

    testWidgets('one nobody checked says it once, and where it stands', (
      tester,
    ) async {
      await open(
        tester,
        (context) => openWaterSource(
          context,
          source: of(WaterKind.hydrant, unnamed),
          powers: const WaterPowers(setStatus: true),
          api: server().api,
        ),
      );
      expect(find.text('WATER RESOURCE'), findsOneWidget);
      expect(find.text('FIRE HYDRANT'), findsOneWidget);
      // Its record has only the city.
      expect(
        find.text('F. Victor Street, Barangay 76, Pasay City'),
        findsOneWidget,
      );
      expect(find.text('Not verified'), findsOneWidget);
      expect(find.text('Not checked on the ground yet'), findsOneWidget);
      expect(find.text('Not checked'), findsNothing);
      expect(find.textContaining('View only.'), findsNothing);
    });
  });

  group('adding one', () {
    Future<void> add(WidgetTester tester, ApiClient api) => open(
      tester,
      (context) => addWaterSource(
        context,
        api: api,
        agency: 'Fire Volunteer',
        start: here,
      ),
    );

    Future<void> tap(WidgetTester tester, String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.pump();
      await tester.tap(find.text(text));
      await settle(tester);
    }

    testWidgets('a hydrant goes to an Admin with its pin and its street', (
      tester,
    ) async {
      final sent = server();
      await add(tester, sent.api);
      expect(find.text('WATER RESOURCES · FIRE VOLUNTEER'), findsOneWidget);
      expect(find.text('Pin where it stands'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'H-112');
      await tap(tester, 'PIN IT ON THE MAP');
      expect(find.text('Move the map until the pin is on it.'), findsOneWidget);
      await tap(tester, 'USE THIS SPOT');
      expect(
        find.text('Pinned at F. Victor Street, Barangay 76, Pasay City'),
        findsOneWidget,
      );
      expect(sent.sent, isEmpty, reason: 'nothing goes before the button');
      await tap(tester, 'ADD WATER RESOURCE');

      final request = sent.sent.single;
      expect(request.url.path, endsWith('/map-layer-requests'));
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final proposed = body.remove('proposed_data') as Map<String, dynamic>;
      expect(body, {'layer_type': 'hydrant', 'operation': 'create'});
      expect(proposed.remove('latitude'), closeTo(here.latitude, 1e-6));
      expect(proposed.remove('longitude'), closeTo(here.longitude, 1e-6));
      expect(proposed, {
        'code': 'H-112',
        'address': 'F. Victor Street, Barangay 76, Pasay City',
      });
      expect(find.byType(AddWaterScreen), findsNothing);
      expect(
        find.text('Sent to an Admin to approve. You will be told the answer.'),
        findsOneWidget,
      );
    });

    testWidgets('a body of water needs its name before its pin', (
      tester,
    ) async {
      final sent = server();
      await add(tester, sent.api);
      await tap(tester, 'Body of water');
      await tap(tester, 'PIN IT ON THE MAP');
      expect(find.text('A body of water needs its name.'), findsOneWidget);
      expect(find.text('USE THIS SPOT'), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'Estero de Pasay');
      await tester.pump();
      expect(find.text('A body of water needs its name.'), findsNothing);
      await tap(tester, 'PIN IT ON THE MAP');
      await tap(tester, 'USE THIS SPOT');
      await tap(tester, 'ADD WATER RESOURCE');

      final body =
          jsonDecode(sent.sent.single.body)['proposed_data']
              as Map<String, dynamic>;
      expect(body['name'], 'Estero de Pasay');
      expect(body['is_accessible'], isTrue);
      expect(body, isNot(contains('address')), reason: 'it has no street');
    });

    testWidgets('refused: it says why and keeps what was typed', (
      tester,
    ) async {
      final sent = server(
        status: 409,
        reply: {'error': 'conflict', 'message': 'H-112 is already mapped.'},
      );
      await add(tester, sent.api);
      await tester.enterText(find.byType(TextField).first, 'H-112');
      await tap(tester, 'PIN IT ON THE MAP');
      await tap(tester, 'USE THIS SPOT');
      await tap(tester, 'ADD WATER RESOURCE');
      expect(find.text('Not sent'), findsOneWidget);
      expect(find.text('H-112 is already mapped.'), findsOneWidget);
      expect(find.text('H-112'), findsOneWidget);
      expect(find.text('ADD WATER RESOURCE'), findsOneWidget);
    });
  });

  testWidgets('Map layers has a switch for every layer', (tester) async {
    final on = {'fires'};
    await pump(
      tester,
      Scaffold(
        body: MapLayersButton(
          layers: const [
            (key: 'fires', label: 'Fires', glyph: AppIcons.fireTruck),
            (key: 'water', label: 'Water', glyph: AppIcons.layers),
          ],
          isOn: on.contains,
          onToggle: (key) {
            if (!on.remove(key)) on.add(key);
          },
        ),
      ),
    );
    await tester.tap(find.byTooltip('Map layers'));
    await settle(tester);
    bool shown(String label) => tester
        .widget<AppSwitch>(
          find.descendant(
            of: find.widgetWithText(ListRow, label),
            matching: find.byType(AppSwitch),
          ),
        )
        .value;
    expect((shown('Fires'), shown('Water')), (true, false));
    await tester.tap(find.text('Water'));
    await settle(tester);
    await tester.tap(
      find.descendant(
        of: find.widgetWithText(ListRow, 'Fires'),
        matching: find.byType(AppSwitch),
      ),
    );
    await settle(tester);
    expect((shown('Fires'), shown('Water')), (false, true));
    expect(on, {'water'});
  });

  testWidgets("a coordinator's map: incidents, the water, or both", (
    tester,
  ) async {
    LivePosition.instance.here.value = here;
    final api = ApiClient(
      client: MockClient((request) async {
        final path = request.url.path;
        return http.Response(
          jsonEncode(switch (path) {
            '/map/hydrants' => [named],
            '/incidents' => [
              {
                'id': 'a1',
                'designation': 'Area 1.2',
                'status': 'reported',
                'centroid_lat': here.latitude,
                'centroid_lng': here.longitude,
                'report_count': 3,
                'confidence_band': 'medium',
                'requested_agencies': ['fire_volunteer', 'medical'],
              },
            ],
            _ => <Object>[],
          }),
          200,
        );
      }),
    );
    await pump(
      tester,
      CoordinatorShell(
        me: const {
          'id': 'me',
          'role': 'sub_admin',
          'agency_type': 'fire_volunteer',
          'organization_name': 'Pasay Fire Volunteers',
        },
        api: api,
        startOn: CoordinatorTab.map,
      ),
    );
    expect(find.text('LIVE INCIDENTS'), findsOneWidget);
    expect(find.text('Barangay 76 · Fire, Medical'), findsOneWidget);
    expect(find.text('3 REPORTS'), findsOneWidget);

    Future<void> toggle(String layer) async {
      await tester.tap(find.byTooltip('Map layers'));
      await settle(tester);
      await tester.tap(find.widgetWithText(ListRow, layer));
      await settle(tester);
      await tester.tap(find.byKey(FrozenHandleSheet.closeKey));
      await settle(tester);
    }

    await toggle('Fires');
    expect(find.text('LIVE INCIDENTS'), findsNothing);
    expect(find.text('1 WITHIN 1 KM'), findsOneWidget);
    expect(find.text('H-074 · Taft Avenue'), findsOneWidget);
    expect(find.text('ADD'), findsOneWidget);

    // With neither on, what is running still shows.
    await toggle('Hydrants');
    expect(find.text('LIVE INCIDENTS'), findsOneWidget);
    expect(find.text('WATER RESOURCES'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
