import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:replit/alerts/ringer.dart';
import 'package:replit/api/api_client.dart';
import 'package:replit/api/notification_router.dart';
import 'package:replit/api/push_service.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/location/sos_location.dart';
import 'package:replit/screens/area_detail_screen.dart';
import 'package:replit/screens/neighbour_alert_screen.dart';
import 'package:replit/screens/notifications_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/fire_ripple.dart';

import 'citizen_flow_test.dart' show FakeGeo, fix;

/// App v2.0.12, backend v1.12.65 (27 December 2026). Whoever was within 100 m
/// of a fire heard "Nearby incident" and was never told that it was over.
/// Asked whether their phones should also say "Fire out": "Yes, tell them".
void main() {
  late Map<String, dynamic> area;
  late Map<String, dynamic> answer;
  late List<String> asked;
  late List<String> rung;
  late FakeGeo geo;
  var offline = false;

  http.Client server() => MockClient((req) async {
    asked.add('${req.method} ${req.url.path}');
    if (offline) throw http.ClientException('no signal');
    final body = switch (req.url.path) {
      '/auth/me' => {'id': 'u1', 'role': 'general_user'},
      '/areas/a1' => area,
      '/notifications/respond/a1' => answer,
      _ => <Object>[],
    };
    return http.Response(jsonEncode(body), 200);
  });

  ApiClient api() => ApiClient(client: server());

  // The app's own, made where its connection is this server.
  PushService push() => http.runWithClient(() => PushService.instance, server);

  setUp(() {
    geo = FakeGeo()
      ..fresh = (Completer<Position>()..complete(fix(14.5378, 121.0014)));
    GeolocatorPlatform.instance = geo;
    SosLocation.instance.reset();
    offline = false;
    asked = [];
    rung = [];
    area = {
      'id': 'a1',
      'designation': 'Near F. Victor Street',
      'status': 'arrived',
      'centroid_lat': 14.5384,
      'centroid_lng': 121.0014,
      'report_count': 1,
      'reported_at': DateTime.now().toUtc().toIso8601String(),
    };
    answer = {
      'response': null,
      'responded_at': null,
      'can_say_safe': true,
      'choices': ['safe', 'need_help', 'not_in_area'],
    };
  });

  tearDown(() => LanguageChoice.current.value = AppLanguage.en);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> app(
    WidgetTester tester, {
    Size size = const Size(402, 874),
    double scale = 1,
    AppPalette pal = AppPalette.dark,
  }) async {
    final start = tester.binding.clock.now();
    Ringer.instance = Ringer(
      now: () => tester.binding.clock.now().difference(start),
      play: (sound) async {
        rung.add(sound);
        return true;
      },
      vibrate: (_) {},
    );
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(pal),
        scaffoldMessengerKey: PushService.messengerKey,
        navigatorKey: PushService.navigatorKey,
        builder: (context, page) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: page!,
        ),
        home: const Scaffold(body: Text('the map')),
      ),
    );
  }

  Future<void> show(WidgetTester tester, Widget page) async {
    unawaited(
      PushService.navigatorKey.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => page),
      ),
    );
    await settle(tester);
  }

  Future<void> ask(WidgetTester tester) =>
      show(tester, NeighbourAlertScreen(areaId: 'a1', api: api()));

  /// "Fire out", as the server sends it to a phone with the app open.
  void hear(String fire) => push().onForeground(
    RemoteMessage(
      notification: const RemoteNotification(
        title: 'Fire out',
        body: 'The fire near F. Victor Street is out.',
      ),
      data: {
        'type': 'nearby_fire_out',
        'area_id': fire,
        'sound_category': 'fire_out',
      },
    ),
  );

  const questions = [
    'Fire reported near you',
    'Do you see it too?',
    'REPORT',
    'IGNORE',
    'Are you safe?',
    'I am safe',
  ];

  void expectAsking() {
    for (final text in questions) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('BACK TO MAP'), findsNothing);
    expect(find.byType(FireRipple), findsOneWidget);
  }

  void expectOver(String word, String meaning) {
    expect(find.text(word), findsOneWidget);
    expect(find.text(meaning), findsOneWidget);
    for (final text in questions) {
      expect(find.text(text), findsNothing, reason: text);
    }
    expect(find.textContaining('Report opens the camera'), findsNothing);
    expect(find.text('BACK TO MAP'), findsOneWidget);
    expect(find.byType(FireRipple), findsNothing, reason: 'nothing burns');
  }

  group('the page that asks a neighbour', () {
    testWidgets('says that the fire is out as the phone does, and asks '
        'nothing more', (tester) async {
      await app(tester);
      await ask(tester);
      expectAsking();
      // The server is asked again, but the news is older than its answer.
      hear('a1');
      await settle(tester);
      expect(rung, ['fire_out']);
      expectOver('Fire out', 'Responders have finished here.');
      expect(
        find.text('The fire near F. Victor Street is out.'),
        findsNothing,
        reason: 'no message over the page that says it',
      );

      await tester.tap(find.text('BACK TO MAP'));
      await tester.pumpAndSettle();
      expect(find.text('the map'), findsOneWidget);
    });

    // v2.0.17: the fire may be out, or much nearer, by now.
    testWidgets('says since when it has no connection, and still asks', (
      tester,
    ) async {
      await app(tester);
      await ask(tester);
      expect(find.textContaining('No connection since'), findsNothing);
      offline = true;
      await tester.pump(const Duration(seconds: 15));
      await settle(tester);
      expect(find.textContaining('No connection since'), findsNothing);
      await tester.pump(const Duration(seconds: 15));
      await settle(tester);
      expect(find.textContaining('No connection since'), findsOneWidget);
      expectAsking();
      offline = false;
      await tester.pump(const Duration(seconds: 15));
      await settle(tester);
      expect(find.textContaining('No connection since'), findsNothing);
    });

    testWidgets('goes on asking when another fire is out', (tester) async {
      await app(tester);
      await ask(tester);
      hear('a2');
      await settle(tester);
      expectAsking();
      expect(find.text('The fire near F. Victor Street is out.'), findsOne);
      // Its message goes by itself; the rings around this fire never stand
      // still, so there is no settling.
      await tester.pump(const Duration(seconds: 12));
      await settle(tester);
      expect(find.text('The fire near F. Victor Street is out.'), findsNothing);
      expectAsking();
    });

    for (final (status, declinedAt, word, meaning) in const [
      (
        'post_incident_report',
        null,
        'Fire out',
        'Responders have finished here.',
      ),
      ('closed', null, 'Fire out', 'Responders have finished here.'),
      (
        'rejected',
        null,
        'Not confirmed',
        'Closed — it could not be confirmed as an incident.',
      ),
      (
        'rejected',
        '2026-12-27T01:00:00Z',
        'No fire found',
        'Responders checked it and found no emergency.',
      ),
      ('merged', null, 'Merged', 'Joined to a neighbouring incident.'),
    ]) {
      testWidgets('left open, finds out by itself: $word ($status)', (
        tester,
      ) async {
        await app(tester);
        await ask(tester);
        area = {...area, 'status': status, 'declined_at': declinedAt};
        await tester.pump(const Duration(seconds: 15));
        await settle(tester);
        expectOver(word, meaning);

        // Nothing changes any more, so nothing is read.
        asked.clear();
        await tester.pump(const Duration(minutes: 2));
        expect(asked, isEmpty);
      });
    }

    testWidgets('an old alert opened from the list says it is over', (
      tester,
    ) async {
      area = {...area, 'status': 'closed'};
      await app(tester);
      await ask(tester);
      expectOver('Fire out', 'Responders have finished here.');
    });

    testWidgets('whoever asked for help still finds 911', (tester) async {
      answer = {
        'response': 'need_help',
        'responded_at': DateTime.now().toUtc().toIso8601String(),
        'can_say_safe': true,
        'choices': <String>[],
      };
      await app(tester);
      await ask(tester);
      expect(find.textContaining('Help requested'), findsOneWidget);
      hear('a1');
      await settle(tester);
      expectOver('Fire out', 'Responders have finished here.');
      expect(find.textContaining('Help requested'), findsNothing);
      expect(find.text('Need help now? Call 911'), findsOneWidget);
    });

    for (final size in const [Size(320, 568), Size(360, 640)]) {
      for (final (scale, pal) in [
        (1.0, AppPalette.dark),
        (1.5, AppPalette.light),
      ]) {
        testWidgets('fits ${size.width.round()} px at ${scale}x', (
          tester,
        ) async {
          LanguageChoice.current.value = AppLanguage.tl;
          area = {
            ...area,
            'status': 'rejected',
            'place_line':
                'Near Epifanio de los Santos Avenue, Barangay 76 Zone 10, '
                'Pasay',
          };
          await app(tester, size: size, scale: scale, pal: pal);
          await ask(tester);
          expect(tester.takeException(), isNull);
          expect(find.text('Hindi nakumpirma'), findsOneWidget);
          await tester.ensureVisible(find.text('BUMALIK SA MAPA'));
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('a neighbour is alerted again every minute until they answer', () {
    Finder pages() => find.byType(NeighbourAlertScreen, skipOffstage: false);

    void alert(String fire) => push().onForeground(
      RemoteMessage(
        data: {
          'type': 'neighborhood_alert',
          'area_id': fire,
          'sound_category': 'citizen',
        },
      ),
    );

    testWidgets('each is heard, and the question opens once', (tester) async {
      await app(tester);
      for (var minute = 0; minute < 3; minute++) {
        alert('a1');
        await settle(tester);
        expect(pages(), findsOneWidget, reason: 'after $minute min');
        await tester.pump(const Duration(minutes: 1));
      }
      expect(rung, ['citizen', 'citizen', 'citizen']);

      // Another fire near them has a question of its own; the first one's
      // reminder doesn't cover it.
      alert('a2');
      await settle(tester);
      expect(pages(), findsNWidgets(2));
      await tester.pump(const Duration(minutes: 1));
      alert('a1');
      await settle(tester);
      expect(pages(), findsNWidgets(2));
      final front = tester.widget<NeighbourAlertScreen>(
        find.byType(NeighbourAlertScreen),
      );
      expect(front.areaId, 'a2');
    });

    testWidgets('one tapped in the shade leads back to the open page', (
      tester,
    ) async {
      await app(tester);
      await ask(tester);
      final opened = await NotificationRouter(api: api()).open(
        PushService.navigatorKey.currentState!,
        type: 'neighborhood_alert',
        data: const {'area_id': 'a1'},
      );
      await settle(tester);
      expect(opened, isTrue);
      expect(pages(), findsOneWidget);
    });
  });

  group('"Fire out" for a neighbour', () {
    test('leads a citizen to the fire, and staff to the incident', () {
      expect(
        targetFor('nearby_fire_out', const {'role': 'general_user'}),
        NotificationTarget.verifiedFire,
      );
      expect(
        targetFor('nearby_fire_out', const {'role': 'response_team'}),
        NotificationTarget.staffIncident,
      );
      expect(fireNewsTypes, contains('nearby_fire_out'));
      expect(fireAlertTypes, isNot(contains('nearby_fire_out')));
    });

    testWidgets('opens the fire’s own page', (tester) async {
      geo.serviceOn = false;
      await app(tester);
      final opened = await NotificationRouter(api: api()).open(
        PushService.navigatorKey.currentState!,
        type: 'nearby_fire_out',
        data: const {'area_id': 'a1'},
      );
      await settle(tester);
      expect(opened, isTrue);
      expect(
        tester.widget<AreaDetailScreen>(find.byType(AreaDetailScreen)).areaId,
        'a1',
      );
    });

    testWidgets('and that page has no fire burning on its map', (tester) async {
      geo.serviceOn = false;
      List<Object> burning() =>
          tester.widget<FireRipple>(find.byType(FireRipple)).centres;
      await app(tester);
      await show(tester, AreaDetailScreen(areaId: 'a1', api: api()));
      expect(burning(), hasLength(1));
      area = {...area, 'status': 'post_incident_report'};
      hear('a1');
      await settle(tester);
      expect(burning(), isEmpty);
      expect(find.text('Responders have finished here.'), findsOneWidget);
    });

    testWidgets('looks like the news of one’s own report in the list', (
      tester,
    ) async {
      final list = ApiClient(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode([
              for (final (id, type) in const [
                ('n1', 'nearby_fire_out'),
                ('n2', 'incident_update'),
              ])
                {
                  'id': id,
                  'type': type,
                  'title': 'Fire out',
                  'body': 'The fire near F. Victor Street is out.',
                  'data': {'area_id': 'a1'},
                  'is_read': true,
                  'created_at': DateTime.now().toUtc().toIso8601String(),
                },
            ]),
            200,
          ),
        ),
      );
      await app(tester);
      await show(tester, NotificationsScreen(api: list));
      expect(find.text('INCIDENT UPDATE'), findsNWidgets(2));
      expect(find.byKey(const ValueKey('opens')), findsNWidgets(2));
    });
  });
}
