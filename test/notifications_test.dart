import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_cache.dart';
import 'package:replit/api/api_client.dart';
import 'package:replit/api/notification_router.dart';
import 'package:replit/screens/coordinator/area_decision_screen.dart';
import 'package:replit/screens/notifications_screen.dart';
import 'package:replit/theme.dart';

/// Notifications that open what they are about (v1.12.6): the same place
/// whether tapped in the phone's shade, on the in-app banner, or in Alerts.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const citizen = {'id': 'u1', 'role': 'general_user'};
  const responder = {
    'id': 'r1',
    'role': 'response_team',
    'agency_type': 'fire_volunteer',
  };
  const policeResponder = {
    'id': 'r2',
    'role': 'response_team',
    'agency_type': 'police',
  };
  const fireCoordinator = {
    'id': 'c1',
    'role': 'sub_admin',
    'agency_type': 'fire_volunteer',
  };
  const bfpCoordinator = {
    'id': 'c2',
    'role': 'sub_admin',
    'agency_type': 'bfp',
  };
  const barangayCoordinator = {
    'id': 'c3',
    'role': 'sub_admin',
    'agency_type': 'barangay',
  };

  group('where a notification leads', () {
    test('a new fire opens the incident for whoever works it in the app', () {
      // PRD v14 §4.6: no Observer tier — every organisation's coordinator
      // works incidents here, a barangay one included.
      for (final me in [
        responder,
        policeResponder,
        fireCoordinator,
        bfpCoordinator,
        barangayCoordinator,
      ]) {
        expect(
          targetFor('incident_new', me),
          NotificationTarget.staffIncident,
          reason: '$me',
        );
      }
      expect(targetFor('incident_new', citizen), NotificationTarget.none);
    });

    test(
      "a coordinator's reminder opens the incident, as the first push did",
      () {
        expect(
          targetFor('incident_reminder', fireCoordinator),
          NotificationTarget.staffIncident,
        );
        expect(
          targetFor('incident_reminder', citizen),
          NotificationTarget.none,
        );
      },
    );

    test('a fire nearby asks a citizen, and takes staff to the incident', () {
      expect(
        targetFor('neighborhood_alert', citizen),
        NotificationTarget.nearbyFire,
      );
      expect(targetFor('fire_alert', citizen), NotificationTarget.nearbyFire);
      expect(
        targetFor('neighborhood_alert', responder),
        NotificationTarget.staffIncident,
      );
    });

    test('news about a citizen\'s own report opens its live tracker', () {
      expect(
        targetFor('incident_update', citizen),
        NotificationTarget.myReport,
      );
    });

    test(
      'an alarm request opens BFP\'s queue, and the incident for others',
      () {
        expect(
          targetFor('alarm_request', bfpCoordinator),
          NotificationTarget.alarmRequests,
        );
        expect(
          targetFor('alarm_request', fireCoordinator),
          NotificationTarget.staffIncident,
        );
      },
    );

    test('older staff notifications still open the incident', () {
      for (final type in ['responder_dispatch', 'incident_routed']) {
        expect(
          targetFor(type, fireCoordinator),
          NotificationTarget.staffIncident,
        );
      }
    });

    test('a test push and unknown types open nothing', () {
      expect(targetFor('test', responder), NotificationTarget.none);
      expect(targetFor(null, citizen), NotificationTarget.none);
    });

    test('the types that say there is a fire', () {
      expect(fireAlertTypes, {
        'incident_new',
        'incident_reminder',
        'neighborhood_alert',
        'fire_alert',
        // A verified fire, told to every resident (v1.12.49).
        'fire_verified',
        'alarm_request',
        // BFP raised it (v1.12.60).
        'alarm_raised',
        // A resident near the fire answered "I need help" (v1.12.70).
        'help_requested',
        // No station could be reached, or none has answered (v2.0.17).
        'report_unanswered',
      });
      expect(fireAlertTypes.contains('incident_update'), isFalse);
    });

    test('something to open: an incident named, or an alarm request', () {
      expect(canOpen('incident_new', {'area_id': 'a1'}), isTrue);
      expect(canOpen('alarm_request', const {}), isTrue);
      expect(canOpen('test', const {}), isFalse);
      expect(canOpen('incident_update', null), isFalse);
    });
  });

  group('the router itself', () {
    Future<NavigatorState> home(WidgetTester tester) async {
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          navigatorKey: nav,
          home: const Scaffold(),
        ),
      );
      return nav.currentState!;
    }

    Future<void> settle(WidgetTester tester, [int tenths = 10]) async {
      for (var i = 0; i < tenths; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    // v2.0.18: a tap did nothing, and said nothing.
    testWidgets('without an answer about the account it says so, and tries '
        'again when asked', (tester) async {
      final nav = await home(tester);
      var down = true;
      final router = NotificationRouter(
        api: ApiClient(
          client: MockClient((req) async {
            if (down) return http.Response('{}', 503);
            return http.Response(
              jsonEncode(switch (req.url.path) {
                '/auth/me' => barangayCoordinator,
                '/incidents/a1' => {'id': 'a1', 'status': 'reported'},
                _ => <Object>[],
              }),
              200,
            );
          }),
        ),
      );
      final opened = await router.open(
        nav,
        type: 'incident_new',
        data: const {'area_id': 'a1'},
      );
      expect(opened, isTrue, reason: 'it has said why not');
      await settle(tester);
      expect(
        find.text('Could not open it. Check your signal.'),
        findsOneWidget,
      );
      expect(find.byType(AreaDecisionScreen), findsNothing);

      down = false;
      await tester.tap(find.text('Try again'));
      await settle(tester);
      expect(find.byType(AreaDecisionScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a refusal opens nothing, as before', (tester) async {
      final nav = await home(tester);
      for (final status in [403, 404]) {
        final router = NotificationRouter(
          api: ApiClient(
            client: MockClient((_) async => http.Response('{}', status)),
          ),
        );
        expect(
          await router.open(
            nav,
            type: 'incident_new',
            data: const {'area_id': 'a1'},
          ),
          isFalse,
        );
        await settle(tester);
        expect(find.byType(SnackBar), findsNothing);
      }
    });

    testWidgets('a new fire opens by what the phone knows, without waiting '
        'for a server that does not answer', (tester) async {
      final nav = await home(tester);
      ApiCache.instance.put(ApiCache.me, fireCoordinator);
      final asked = <String>[];
      final never = Completer<http.Response>();
      final router = NotificationRouter(
        api: ApiClient(
          client: MockClient((req) {
            asked.add(req.url.path);
            return never.future;
          }),
        ),
      );
      unawaited(
        router.open(nav, type: 'incident_new', data: const {'area_id': 'a1'}),
      );
      await settle(tester, 30);
      expect(asked, contains('/incidents/a1'));
      expect(asked, isNot(contains('/auth/me')), reason: 'it is known');
      await settle(tester, 20);
      expect(find.byType(AreaDecisionScreen), findsOneWidget);
      // The requests that hang end with their own limit.
      await tester.pumpWidget(const SizedBox());
      never.complete(http.Response('{}', 503));
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a barangay coordinator lands on the Area, not on the web', (
      tester,
    ) async {
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          navigatorKey: nav,
          home: const SizedBox(),
        ),
      );
      final asked = <String>[];
      final router = NotificationRouter(
        api: ApiClient(
          client: MockClient((req) async {
            asked.add('${req.method} ${req.url.path}');
            if (req.url.path == '/auth/me') {
              return http.Response(jsonEncode(barangayCoordinator), 200);
            }
            if (req.url.path == '/incidents/a1') {
              return http.Response(
                jsonEncode({
                  'id': 'a1',
                  'designation': '1.2',
                  'status': 'reported',
                }),
                200,
              );
            }
            return http.Response('[]', 200);
          }),
        ),
      );
      final opening = router.open(
        nav.currentState!,
        type: 'incident_new',
        data: const {'area_id': 'a1'},
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(asked, contains('GET /incidents/a1'));
      expect(asked, contains('POST /incidents/a1/seen'));
      nav.currentState!.pop();
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(await opening, isTrue);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  });

  group('the Alerts list', () {
    late List<String> calls;
    late List<Map<String, dynamic>> rows;

    /// What the server waits for before it marks anything read.
    Completer<void>? hang;

    ApiClient api() => ApiClient(
      client: MockClient((req) async {
        calls.add('${req.method} ${req.url.path}');
        if (req.url.path == '/notifications') {
          return http.Response(jsonEncode(rows), 200);
        }
        await hang?.future;
        return http.Response('{"message":"ok"}', 200);
      }),
    );

    setUp(() {
      calls = [];
      hang = null;
      rows = [
        {
          'id': 'n1',
          'type': 'incident_new',
          'title': 'Fire reported: Area 12',
          'body':
              'A citizen reported a fire. Tap to open it, verify it and '
              'respond.',
          'data': {'area_id': 'a12', 'event': 'incident_new'},
          'is_read': false,
          'created_at': DateTime.now().toUtc().toIso8601String(),
        },
        {
          'id': 'n2',
          'type': 'test',
          'title': 'RepLiT test',
          'body': 'Push notifications are working.',
          'data': <String, dynamic>{},
          'is_read': true,
          'created_at': DateTime.now().toUtc().toIso8601String(),
        },
      ];
    });

    Future<List<Map<String, dynamic>>> pump(
      WidgetTester tester, {
      bool opens = true,
      Future<bool>? until,
    }) async {
      final opened = <Map<String, dynamic>>[];
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: NotificationsScreen(
            api: api(),
            opener: (nav, n) async {
              opened.add(n);
              return until ?? opens;
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      return opened;
    }

    testWidgets('a new fire is labelled, and rows that lead somewhere say so', (
      tester,
    ) async {
      await pump(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('NEW FIRE'), findsOneWidget);
      expect(find.text('Fire reported: Area 12'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('opens')),
        findsOneWidget,
        reason: 'the test push has nowhere to go',
      );
    });

    testWidgets('tapping a row marks it read and opens it', (tester) async {
      final opened = await pump(tester);
      await tester.tap(find.text('Fire reported: Area 12'));
      await tester.pumpAndSettle();
      expect(calls, contains('POST /notifications/n1/read'));
      expect(opened.single['id'], 'n1');
    });

    // v2.0.18: with a weak signal the tap did nothing for half a minute.
    testWidgets('opening does not wait until the row is marked read, and a '
        'second tap opens nothing more', (tester) async {
      hang = Completer();
      final opening = Completer<bool>();
      final opened = await pump(tester, until: opening.future);
      final row = find.text('Fire reported: Area 12');
      await tester.tap(row);
      await tester.pump();
      expect(opened, hasLength(1));
      await tester.tap(row);
      await tester.pump();
      expect(opened, hasLength(1));
      opening.complete(true);
      hang!.complete();
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pump();
      expect(opened, hasLength(2));
      await tester.pumpAndSettle();
    });

    testWidgets('a row with nowhere to go only marks read', (tester) async {
      final opened = await pump(tester);
      await tester.tap(find.text('RepLiT test'));
      // Not pumpAndSettle: the other row is unread, and its dot pulses.
      await tester.pump(const Duration(milliseconds: 300));
      expect(opened, isEmpty);
    });

    testWidgets('when it cannot be opened, it says so', (tester) async {
      await pump(tester, opens: false);
      await tester.tap(find.text('Fire reported: Area 12'));
      await tester.pumpAndSettle();
      expect(
        find.text('There is nothing to open for this one.'),
        findsOneWidget,
      );
    });
  });
}
