import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/alerts/fire_on_screen.dart';
import 'package:replit/api/api_client.dart';
import 'package:replit/api/push_service.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/location/responder_tracker.dart';
import 'package:replit/screens/coordinator/area_decision_screen.dart';
import 'package:replit/screens/coordinator/coordinator_shell.dart';
import 'package:replit/screens/responder/responder_incident_screen.dart';
import 'package:replit/screens/responder/responder_shell.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/map_cards.dart';
import 'package:replit/widgets/map_marker.dart';
import 'package:replit/widgets/new_fire_card.dart';
import 'package:replit/widgets/photo_viewer.dart';
import 'package:replit/widgets/you_are_here.dart';

import 'photo_http.dart';
import 'sent_names.dart';

/// v2.0.9 (25 Dec 2026): a crew with its map open sees it glide to a new
/// fire, whose card comes up with the photo.
void main() {
  final photo = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAIAAAAmkwkpAAAAEElEQVR4nGN4kKUDRwzEcQBrUhdhV4Sr0wAAAABJRU5ErkJggg==',
  );
  final reported = DateTime.now().subtract(const Duration(minutes: 1));

  Map<String, dynamic> fire(
    String id,
    double lat,
    double lng, {
    String status = 'reported',
    int reports = 1,
  }) => {
    'id': id,
    'designation': 'Near $id Street, Santo Tomas, Pasig',
    'place_line': 'Near $id Street, Santo Tomas, Pasig',
    'status': status,
    'centroid_lat': lat,
    'centroid_lng': lng,
    'report_count': reports,
    'confidence_score': 0.4,
    'confidence_band': 'low',
    'reported_at': reported.toUtc().toIso8601String(),
    'requested_agencies': ['fire_volunteer'],
    'accepted_agencies': status == 'reported' ? [] : ['fire_volunteer'],
  };

  /// The live fires, newest first, as the server lists them.
  late List<Map<String, dynamic>> fires;
  late Map<String, List<Map<String, dynamic>>> reports;
  late List<String> askedFor;
  late bool reportsFail;
  late DateTime now;

  /// A test with the reports' photos there to be shown.
  void testCard(String what, Future<void> Function(WidgetTester) body) =>
      testWidgets(what, (tester) => withPhotos(photo, () => body(tester)));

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
    PlaceNames.lookUp = (_, _) async => PlaceName.none;
    fires = [fire('Old', 14.5378, 121.0014)];
    reports = {};
    askedFor = [];
    reportsFail = false;
    ShowsFire.forget();
    now = DateTime(2026, 12, 26, 9);
    NewFireLayer.now = () => now;
    addTearDown(() {
      NewFireLayer.now = DateTime.now;
      LanguageChoice.current.value = AppLanguage.en;
    });
  });

  tearDown(() => ResponderTracker.instance.stop());

  ApiClient api() => ApiClient(
    client: MockClient((request) async {
      final path = request.url.path;
      http.Response json(Object body) => http.Response(jsonEncode(body), 200);
      if (path == '/incidents') return json(fires);
      if (path == '/incidents/stats') return json(<String, dynamic>{});
      if (path.startsWith('/incidents/') && path.endsWith('/reports')) {
        final id = path.split('/')[2];
        askedFor.add(id);
        if (reportsFail) return http.Response('{}', 500);
        return json(
          reports[id] ??
              [
                {
                  'id': 'r-$id',
                  'photo_url': 'https://photos.test/$id.jpg',
                  'notes': 'Smoke from the second floor of $id',
                  'created_at': reported.toUtc().toIso8601String(),
                },
              ],
        );
      }
      if (path.startsWith('/incidents/')) {
        final id = path.split('/')[2];
        if (path.split('/').length == 3) {
          return json(
            fires.where((f) => f['id'] == id).firstOrNull ??
                <String, dynamic>{},
          );
        }
      }
      return json([]);
    }),
  );

  Future<void> settle(WidgetTester tester, [int ms = 1600]) async {
    for (var i = 0; i < ms ~/ 50; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  final coordinator = {
    'id': 'me',
    'full_name': 'Ana Cruz',
    'role': 'sub_admin',
    'agency_type': 'fire_volunteer',
    'organization_name': 'Hercules Fire Brigade',
    'primary_org_id': 'org',
  };
  final responder = {...coordinator, 'role': 'response_team'};

  Future<void> pump(
    WidgetTester tester, {
    bool crew = false,
    Size size = const Size(402, 874),
    bool still = false,
    double scale = 1,
    bool map = true,
    String team = 'Hercules Fire Brigade',
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = api();
    ResponderTracker.instance.api = client;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        scaffoldMessengerKey: PushService.messengerKey,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: still,
            textScaler: TextScaler.linear(scale),
          ),
          child: child!,
        ),
        home: crew
            ? ResponderShell(
                me: {...responder, 'organization_name': team},
                api: client,
                startOn: map ? ResponderTab.map : ResponderTab.duty,
              )
            : CoordinatorShell(
                me: {...coordinator, 'organization_name': team},
                api: client,
                startOn: map ? CoordinatorTab.map : CoordinatorTab.queue,
              ),
      ),
    );
    await settle(tester, 400);
  }

  /// The list is read again, as when the server says that it changed.
  Future<void> read(WidgetTester tester, {int ms = 1600}) async {
    final shell = find.byType(CoordinatorShell);
    await tester.runAsync(
      () => shell.evaluate().isEmpty
          ? tester
                .state<ResponderShellState>(find.byType(ResponderShell))
                .feed
                .load()
          : tester.state<CoordinatorShellState>(shell).feed.load(),
    );
    await settle(tester, ms);
  }

  final card = find.byType(NewFireCard);
  Finder on(Finder what) => find.descendant(of: card, matching: what);

  MapCamera camera(WidgetTester tester) =>
      tester.widget<FlutterMap>(find.byType(FlutterMap)).mapController!.camera;

  /// Where a fire is on the screen.
  Offset spot(WidgetTester tester, String id) {
    final f = fires.firstWhere((f) => f['id'] == id);
    return camera(tester).latLngToScreenOffset(
      LatLng(f['centroid_lat'] as double, f['centroid_lng'] as double),
    );
  }

  String? marked(WidgetTester tester) => tester
      .widgetList<MapMarker>(find.byType(MapMarker))
      .where((m) => m.selected)
      .map((m) => m.label)
      .firstOrNull;

  for (final crew in [false, true]) {
    final who = crew ? 'a responder' : 'a coordinator';

    testCard('$who whose team has a long name: the buttons of the map stay '
        'under it (v2.0.14)', (tester) async {
      await pump(
        tester,
        crew: crew,
        size: const Size(360, 690),
        team: 'Testing Fire Volunteers Pasay',
      );
      final name = tester.getRect(find.byType(MapPlaceCard));
      final buttons = find.byType(MapControlButton);
      expect(buttons, findsWidgets);
      for (var i = 0; i < buttons.evaluate().length; i++) {
        final button = tester.getRect(buttons.at(i));
        expect(button.left, lessThan(name.right), reason: 'they would touch');
        expect(button.top, greaterThan(name.bottom + 8));
      }
    });

    testCard('$who with the map open: it goes to the new fire, and the '
        'card tells of it', (tester) async {
      await pump(tester, crew: crew);
      expect(card, findsNothing, reason: 'what was there is no news');

      fires.insert(0, fire('Boni', 14.5751, 121.0433));
      await read(tester);
      expect(tester.takeException(), isNull);
      expect(card, findsOneWidget);
      expect(on(find.text('NEW FIRE')), findsOneWidget);
      expect(
        on(find.text('Near Boni Street — Santo Tomas, Pasig')),
        findsOneWidget,
      );
      expect(on(find.textContaining('· 1 report')), findsOneWidget);
      expect(
        on(find.text('“Smoke from the second floor of Boni”')),
        findsOneWidget,
      );
      expect(on(find.byType(Image)), findsOneWidget);
      expect(find.text('SHOW ON MAP'), findsNothing, reason: 'it is there');
      expect(find.textContaining('more new fire'), findsNothing);

      // In the middle of the map left between the cards, close by.
      final at = spot(tester, 'Boni');
      expect(at.dx, closeTo(201, 1));
      // Its marker, 44 px and a ring, whole above the card.
      expect(at.dy, inExclusiveRange(180, tester.getTopLeft(card).dy - 40));
      expect(camera(tester).zoom, inInclusiveRange(16, 17.5));
      expect(marked(tester), startsWith('Near Boni Street'));

      // Read again, nothing is new.
      await read(tester);
      expect(card, findsOneWidget);
      expect(askedFor, ['Boni']);

      await tester.tap(on(find.byTooltip('Close')));
      await settle(tester, 400);
      expect(card, findsNothing);
      expect(marked(tester), isNull);
      await read(tester);
      expect(card, findsNothing);
    });

    testCard('$who opens it from the card, which is gone then', (tester) async {
      await pump(tester, crew: crew);
      fires.insert(0, fire('Boni', 14.5751, 121.0433));
      await read(tester);
      await tester.tap(on(find.text(crew ? 'REVIEW' : 'DECIDE')));
      await settle(tester);
      final page = crew
          ? find.byType(ResponderIncidentScreen)
          : find.byType(AreaDecisionScreen);
      expect(page, findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(page, findsNothing);
      expect(card, findsNothing);
      expect(marked(tester), isNull);
    });

    testCard('$who on a fire already: the map stays theirs', (tester) async {
      await pump(tester, crew: crew);
      ResponderTracker.instance.sharingFor.value = 'Old';
      final before = camera(tester).center;
      fires.insert(0, fire('Boni', 14.5751, 121.0433));
      await read(tester);
      expect(card, findsNothing);
      expect(camera(tester).center, before);

      // Nor once they are done: it is no news by then.
      ResponderTracker.instance.sharingFor.value = null;
      await read(tester);
      expect(card, findsNothing);
    });

    // v2.0.13: a new fire alerts its own city's stations first.
    testCard("$who has no card of another city's fire until it needs them", (
      tester,
    ) async {
      await pump(tester, crew: crew);
      final before = camera(tester).center;
      fires.insert(0, inMakati(fire('Boni', 14.5751, 121.0433)));
      await read(tester);
      expect(card, findsNothing);
      expect(camera(tester).center, before);

      fires.first['alerted'] = true;
      await read(tester);
      expect(card, findsOneWidget);
      expect(spot(tester, 'Boni').dx, closeTo(201, 1));
    });
  }

  testCard('someone who just moved the map keeps it; "Show on map" goes '
      'there', (tester) async {
    await pump(tester);
    await tester.dragFrom(const Offset(200, 330), const Offset(60, 40));
    await settle(tester, 600);
    final before = camera(tester).center;
    now = now.add(const Duration(seconds: 29));
    fires.insert(0, fire('Boni', 14.5751, 121.0433));
    await read(tester);
    expect(card, findsOneWidget);
    expect(camera(tester).center, before);

    await tester.tap(find.text('SHOW ON MAP'));
    await settle(tester);
    expect(spot(tester, 'Boni').dx, closeTo(201, 1));
    expect(find.text('SHOW ON MAP'), findsNothing);
    expect(card, findsOneWidget);
  });

  testCard('half a minute later the map goes by itself again', (tester) async {
    await pump(tester);
    await tester.dragFrom(const Offset(200, 330), const Offset(60, 40));
    await settle(tester, 600);
    now = now.add(const Duration(seconds: 31));
    fires.insert(0, fire('Boni', 14.5751, 121.0433));
    await read(tester);
    expect(spot(tester, 'Boni').dx, closeTo(201, 1));
    expect(find.text('SHOW ON MAP'), findsNothing);
  });

  testCard('several: the newest first, then one after the other', (
    tester,
  ) async {
    await pump(tester);
    fires.insertAll(0, [
      fire('Third', 14.60, 121.05),
      fire('Second', 14.58, 121.03),
    ]);
    await read(tester);
    expect(on(find.textContaining('Near Third Street')), findsOneWidget);
    expect(find.text('1 more new fire'), findsOneWidget);
    expect(spot(tester, 'Third').dx, closeTo(201, 1));

    // One more takes its place, even with the map just gone to the other.
    fires.insert(0, fire('Fourth', 14.55, 121.02));
    await read(tester);
    expect(on(find.textContaining('Near Fourth Street')), findsOneWidget);
    expect(find.text('2 more new fires'), findsOneWidget);
    expect(spot(tester, 'Fourth').dx, closeTo(201, 1));

    await tester.tap(find.text('Next'));
    await settle(tester);
    expect(on(find.textContaining('Near Third Street')), findsOneWidget);
    expect(find.text('1 more new fire'), findsOneWidget);
    expect(spot(tester, 'Third').dx, closeTo(201, 1));
    await tester.tap(find.text('Next'));
    await settle(tester);
    expect(on(find.textContaining('Near Second Street')), findsOneWidget);
    expect(find.textContaining('more new fire'), findsNothing);
    expect(spot(tester, 'Second').dx, closeTo(201, 1));

    // Someone looking at the card is at work: the next one leaves the map.
    fires.insert(0, fire('Fifth', 14.62, 121.06));
    await read(tester);
    expect(on(find.textContaining('Near Fifth Street')), findsOneWidget);
    expect(find.text('SHOW ON MAP'), findsOneWidget);
    expect(spot(tester, 'Second').dx, closeTo(201, 1));

    // Closing the card is done with all of them.
    await tester.tap(on(find.byTooltip('Close')));
    await settle(tester, 400);
    expect(card, findsNothing);
  });

  testCard('one that is over leaves the card, and the next one stays', (
    tester,
  ) async {
    await pump(tester);
    fires.insertAll(0, [
      fire('Third', 14.60, 121.05),
      fire('Second', 14.58, 121.03),
    ]);
    await read(tester);
    fires.removeAt(0);
    final before = camera(tester).center;
    await read(tester);
    expect(on(find.textContaining('Near Second Street')), findsOneWidget);
    expect(camera(tester).center, before, reason: 'nobody asked for it');
    expect(find.text('SHOW ON MAP'), findsOneWidget);
    fires.removeAt(0);
    await read(tester);
    expect(card, findsNothing);
  });

  testCard('one that came while another tab was open is on the map, and '
      'no news', (tester) async {
    await pump(tester);
    final shell = tester.state<CoordinatorShellState>(
      find.byType(CoordinatorShell),
    );
    shell.show(CoordinatorTab.queue);
    await settle(tester);
    fires.insert(0, fire('Boni', 14.5751, 121.0433));
    await read(tester);
    shell.show(CoordinatorTab.map);
    await settle(tester);
    expect(card, findsNothing);
  });

  testCard('its alert has nothing to add; other news of it does', (
    tester,
  ) async {
    await pump(tester);
    fires.insert(0, fire('Boni', 14.5751, 121.0433));
    // The push may be here before the list is.
    void push(String type, String title) => PushService.tell(
      type: type,
      data: {'area_id': 'Boni'},
      title: title,
      body: 'Near Boni Street',
      onOpen: () {},
    );
    push('incident_new', 'New fire report');
    await settle(tester, 400);
    expect(find.text('New fire report'), findsOneWidget);
    await read(tester);
    expect(card, findsOneWidget);
    expect(find.text('New fire report'), findsNothing);

    push('incident_reminder', 'Still waiting');
    await settle(tester, 400);
    expect(find.text('Still waiting'), findsNothing);
    push('alarm_raised', 'Third alarm');
    await settle(tester, 400);
    expect(find.text('Third alarm'), findsOneWidget);
  });

  testCard('one opened from its alert is no news on coming back', (
    tester,
  ) async {
    await pump(tester);
    fires.insert(0, fire('Alert', 14.5751, 121.0433));
    await read(tester);
    expect(card, findsOneWidget);
    final feed = tester
        .state<CoordinatorShellState>(find.byType(CoordinatorShell))
        .feed;
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push<void>(
          MaterialPageRoute(
            builder: (_) => AreaDecisionScreen(
              areaId: 'Alert',
              me: coordinator,
              api: feed.api,
            ),
          ),
        );
    await settle(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(card, findsNothing);
  });

  testCard('the photo opens large', (tester) async {
    await pump(tester);
    fires.insert(0, fire('Boni', 14.5751, 121.0433));
    await read(tester);
    await tester.tap(on(find.byType(Image)));
    await settle(tester, 400);
    expect(find.byType(PhotoViewer), findsOneWidget);
  });

  testCard('no photo, or none to be had: a flame, and it is asked for '
      'again', (tester) async {
    await pump(tester);
    reportsFail = true;
    fires.insert(0, fire('Boni', 14.5751, 121.0433));
    await read(tester);
    expect(card, findsOneWidget);
    expect(on(find.byType(Image)), findsNothing);
    reportsFail = false;
    await read(tester);
    expect(on(find.byType(Image)), findsOneWidget);
    expect(askedFor, ['Boni', 'Boni']);

    // Someone else's report has more to say.
    reports['Boni'] = [
      {'id': 'r1', 'photo_url': null, 'notes': ' '},
      {'id': 'r2', 'photo_url': null, 'notes': 'Two houses'},
    ];
    fires[0]['report_count'] = 2;
    await read(tester);
    expect(on(find.textContaining('· 2 reports')), findsOneWidget);
    expect(on(find.text('“Two houses”')), findsOneWidget);
    expect(on(find.byType(Image)), findsNothing);
  });

  // v2.0.17 (backend v1.12.74): the alarm no longer waits for the picture.
  testCard('a photo that comes after the alarm is looked for a few times', (
    tester,
  ) async {
    await pump(tester);
    const bare = {'id': 'r1', 'photo_url': null, 'notes': 'Two houses'};
    reports['Boni'] = [bare];
    fires.insert(0, fire('Boni', 14.5751, 121.0433));
    await read(tester);
    expect(on(find.text('“Two houses”')), findsOneWidget);
    expect(on(find.byType(Image)), findsNothing);
    await read(tester);
    expect(askedFor, ['Boni'], reason: 'not before 8 seconds');

    now = now.add(const Duration(seconds: 8));
    await read(tester);
    expect(askedFor, hasLength(2));
    await read(tester);
    expect(askedFor, hasLength(2));

    reports['Boni'] = [
      {...bare, 'photo_url': 'https://photos.test/r1.png'},
    ];
    now = now.add(const Duration(seconds: 16));
    await read(tester);
    expect(on(find.byType(Image)), findsOneWidget);
    // It is there: nothing more to ask.
    now = now.add(const Duration(minutes: 10));
    await read(tester);
    expect(askedFor, hasLength(3));
  });

  testCard('a report without a photo is not asked about for ever', (
    tester,
  ) async {
    await pump(tester);
    reports['Boni'] = [
      {'id': 'r1', 'photo_url': null, 'notes': 'Two houses'},
    ];
    fires.insert(0, fire('Boni', 14.5751, 121.0433));
    for (var i = 0; i < 9; i++) {
      await read(tester, ms: 400);
      now = now.add(const Duration(minutes: 10));
    }
    expect(askedFor, hasLength(5));
  });

  testCard('a tap as it comes up is for what was there before', (tester) async {
    await pump(tester);
    fires.insert(0, fire('Boni', 14.5751, 121.0433));
    await read(tester, ms: 100);
    expect(card, findsOneWidget);
    await tester.tap(on(find.text('DECIDE')), warnIfMissed: false);
    await settle(tester);
    expect(card, findsOneWidget, reason: 'the card was not opened');
  });

  testCard('from somewhere else on the map the card leads back', (
    tester,
  ) async {
    await pump(tester);
    fires.insert(0, fire('Boni', 14.5751, 121.0433));
    await read(tester);
    expect(find.text('SHOW ON MAP'), findsNothing);
    await tester.dragFrom(const Offset(200, 260), const Offset(-160, 40));
    await settle(tester, 600);
    expect(spot(tester, 'Boni').dx, lessThan(120));
    await tester.tap(find.text('SHOW ON MAP'));
    await settle(tester);
    expect(spot(tester, 'Boni').dx, closeTo(201, 1));
  });

  testCard('its marker is there with the fires switched off', (tester) async {
    await pump(tester);
    await tester.tap(find.text('FIRES'));
    await settle(tester, 400);
    expect(find.byType(MapMarker), findsNothing);
    fires.insert(0, fire('Boni', 14.5751, 121.0433));
    await read(tester);
    expect(marked(tester), startsWith('Near Boni Street'));
    await tester.tap(on(find.byTooltip('Close')));
    await settle(tester, 400);
    expect(find.byType(MapMarker), findsNothing);
  });

  testCard('with animations removed it is there at once', (tester) async {
    await pump(tester, still: true);
    fires.insert(0, fire('Boni', 14.5751, 121.0433));
    await read(tester, ms: 100);
    expect(spot(tester, 'Boni').dx, closeTo(201, 1));
  });

  for (final (size, scale) in [
    (const Size(360, 640), 1.0),
    (const Size(360, 640), 1.5),
    (const Size(800, 360), 1.0),
    (const Size(1280, 800), 1.0),
  ]) {
    testCard('whole at ${size.width.round()}x${size.height.round()}, '
        'text x$scale, in Tagalog', (tester) async {
      LanguageChoice.current.value = AppLanguage.tl;
      await pump(tester, size: size, scale: scale);
      // On the map: under the cards over it, above the drawer.
      final under = tester.getRect(find.byType(MapPlaceCard)).bottom + 16;
      await tester.dragFrom(
        Offset(size.width * 0.75, under),
        const Offset(-30, 10),
      );
      await settle(tester, 400);
      fires.insertAll(0, [
        fire('General Santos', 14.60, 121.05),
        fire('Second', 14.58, 121.03),
      ]);
      await read(tester);
      expect(tester.takeException(), isNull);
      expect(on(find.text('BAGONG SUNOG')), findsOneWidget);
      expect(on(find.text('SA MAPA')), findsOneWidget);
      expect(on(find.text('May 1 pang bagong sunog')), findsOneWidget);
      final at = tester.getRect(card);
      expect(at.left, greaterThanOrEqualTo(0));
      expect(at.right, lessThanOrEqualTo(size.width));
      expect(at.top, greaterThanOrEqualTo(0));
      expect(at.width, lessThanOrEqualTo(480));
      // Its buttons are never cut, however low the screen.
      for (final word in ['MAGPASYA', 'SA MAPA', 'Susunod']) {
        final button = tester.getRect(on(find.text(word)));
        expect(at.contains(button.topLeft), isTrue, reason: word);
        expect(at.contains(button.bottomRight), isTrue, reason: word);
      }
      await tester.tap(find.text('SA MAPA'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      final there = spot(tester, 'General Santos');
      expect(there.dx, inInclusiveRange(22, size.width - 22));
      expect(there.dy, greaterThan(52));
      expect(tester.getRect(card).contains(there), isFalse);
    });
  }
}
