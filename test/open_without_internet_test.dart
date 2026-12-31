import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/account_check.dart';
import 'package:replit/api/api_cache.dart';
import 'package:replit/api/api_client.dart';
import 'package:replit/api/report_queue.dart';
import 'package:replit/api/session.dart';
import 'package:replit/api/session_end.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/location/closed_alerts.dart';
import 'package:replit/location/responder_tracker.dart';
import 'package:replit/location/sos_location.dart';
import 'package:replit/models/active_report.dart';
import 'package:replit/screens/coordinator/coordinator_shell.dart';
import 'package:replit/screens/home_screen.dart';
import 'package:replit/screens/login_screen.dart';
import 'package:replit/screens/map_screen.dart';
import 'package:replit/screens/responder/responder_shell.dart';
import 'package:replit/screens/role_gate.dart';
import 'package:replit/screens/signed_in_elsewhere_screen.dart';
import 'package:replit/screens/sos_report_screen.dart';
import 'package:replit/screens/splash_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/tutorial/practice.dart';
import 'package:replit/security/developer_mode.dart';
import 'package:replit/widgets/loading.dart';
import 'package:replit/widgets/staff_shell.dart' show StaffAccount;

import 'citizen_flow_test.dart' show kPixel;
import 'map_live_test.dart' show FakeMapFeed;

/// The app opens without internet (v2.0.16; 31 Dec 2026: "Yes, in 2.0.16").
///
/// It stopped at "Could not load your account" and offered the hotlines,
/// though the phone had all a report needs. Now it opens with the account it
/// remembers, a fire can be reported, and the server is asked behind it.

/// A phone that knows where it is at once.
class _Here extends GeolocatorPlatform {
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
  }) async => null;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      StreamController<Position>().stream;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => Position(
    latitude: 14.5378,
    longitude: 121.0014,
    timestamp: DateTime.now(),
    accuracy: 6,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

void main() {
  const citizen = {
    'id': 'u1',
    'role': 'general_user',
    'full_name': 'M. Reyes',
    'language': 'en',
    'is_practice': false,
    'email_verification_required': false,
    'phone_verification_required': false,
  };
  const coordinator = {
    'id': 'c1',
    'role': 'sub_admin',
    'agency_type': 'fire_volunteer',
    'primary_org_id': 'o1',
    'organization_name': 'Pasay Fire Volunteers',
    'full_name': 'J. Cruz',
  };
  const responder = {
    'id': 'r1',
    'role': 'response_team',
    'agency_type': 'fire_volunteer',
    'primary_org_id': 'o1',
    'organization_name': 'Tanker 1',
    'full_name': 'J. Pineda',
  };

  final check = AccountCheck.instance;
  final queue = ReportQueue.instance;
  late Directory dir;
  late List<String> asked;

  /// What the server answers; throwing stands for no connection.
  late FutureOr<http.Response> Function(http.Request req) answer;

  http.Response json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status);

  Never gone(http.Request _) => throw http.ClientException('no route to host');

  ApiClient api() => ApiClient(
    client: MockClient((req) async {
      asked.add(req.url.path);
      return await answer(req);
    }),
  );

  int questions() => asked.where((p) => p.endsWith('/auth/me')).length;

  /// What the app was told to start again with, and whether it may.
  late List<Map<String, dynamic>?> startedAgain;
  late bool mayStart;
  late List<bool> trips;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'push_enabled': false,
      'map_coach_seen_v1': true,
      ClosedAlerts.offeredKey: true,
    });
    await Session.instance.clear();
    ApiClient.signedInHere();
    Session.instance.setTokens(
      accessToken: 't',
      refreshToken: 'r',
      email: 'm.reyes@example.com',
    );
    GeolocatorPlatform.instance = _Here();
    SosLocation.instance.reset();
    ActiveReportStore.reset();
    dir = Directory.systemTemp.createTempSync('open_without_internet');
    asked = [];
    answer = gone;
    queue.reset();
    queue.configureForTest(api: api(), dir: dir);
    startedAgain = [];
    mayStart = true;
    AccountCheck.onChanged = (me) {
      if (mayStart) startedAgain.add(me);
      return mayStart;
    };
    trips = [];
    SessionEnd.onTrip = ({required now}) {
      trips.add(now);
      return true;
    };
  });

  tearDown(() async {
    check.stop();
    queue.reset();
    AccountCheck.onChanged = null;
    SessionEnd.onTrip = null;
    StaffAccount.current = null;
    LanguageChoice.reset();
    ApiClient.signedInHere();
    await Session.instance.clear();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  Future<QueuedReport> save({bool? testing}) => queue.enqueue(
    lat: 14.5378,
    lng: 121.0014,
    agencies: const ['fire_volunteer'],
    notes: '',
    photoBytes: kPixel,
    testing: testing,
  );

  Future<void> pump(
    WidgetTester tester,
    Widget home, {
    Size size = const Size(402, 874),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: home));
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 14; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Lets the phone's storage do its part, which takes real time, until
  /// [done].
  Future<void> written(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 100 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    await settle(tester);
  }

  /// The page closed, with nothing of it left running.
  Future<void> close(WidgetTester tester) async {
    check.stop();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  group('what the phone may open with', () {
    void remember(Map<String, dynamic>? me) =>
        ApiCache.instance.put(ApiCache.me, me);

    test('an account with a home in the app', () {
      expect(AccountCheck.remembered, isNull, reason: 'never signed in here');
      for (final me in [citizen, coordinator, responder]) {
        remember(me);
        expect(AccountCheck.remembered, me);
      }
    });

    test('not an Admin, nor one with something to confirm first', () {
      for (final me in [
        {...citizen, 'role': 'admin'},
        {...citizen, 'role': null},
        {...citizen, 'email_verification_required': true},
        {...citizen, 'phone_verification_required': true},
      ]) {
        remember(me);
        expect(AccountCheck.remembered, isNull, reason: '$me');
      }
    });
  });

  group('the check behind the open app', () {
    testWidgets('without a connection it asks after 3 s, then less and less '
        'often, and says so', (tester) async {
      check.begin(api(), citizen, offline: true);
      expect(check.waiting.value, isTrue);
      expect(queue.offline.value, isTrue);
      expect(questions(), 0);
      for (final (seconds, times) in [
        (3, 1), (5, 2), (5, 3), (10, 4), (15, 5), (15, 6), (15, 7), //
      ]) {
        await tester.pump(Duration(seconds: seconds) - _tick);
        expect(questions(), times - 1, reason: 'not before its time');
        await tester.pump(_tick);
        expect(questions(), times);
        expect(check.waiting.value, isTrue);
        expect(queue.offline.value, isTrue);
      }
      expect(startedAgain, isEmpty);
      check.stop();
      expect(queue.offline.value, isFalse);
      await tester.pump(const Duration(minutes: 1));
      expect(questions(), 7);
    });

    testWidgets('a server that took too long is asked again at once', (
      tester,
    ) async {
      answer = (_) => Completer<http.Response>().future;
      check.begin(api(), citizen, offline: false);
      await tester.pump();
      expect(questions(), 1);
      expect(queue.offline.value, isFalse);
      await tester.pump(AccountCheck.patience);
      expect(queue.offline.value, isTrue, reason: 'nothing for half a minute');
      await tester.pump(const Duration(seconds: 3));
      expect(questions(), 2);
      check.stop();
      await tester.pump(AccountCheck.patience);
    });

    testWidgets('a server that is down has been reached: there is a signal', (
      tester,
    ) async {
      check.begin(api(), citizen, offline: true);
      answer = (_) => json({'error': 'down'}, 503);
      await tester.pump(const Duration(seconds: 3));
      expect(questions(), 1);
      expect(queue.offline.value, isFalse);
      expect(check.waiting.value, isTrue);
      check.stop();
    });

    testWidgets('the same account: the app goes on, and what waited goes out', (
      tester,
    ) async {
      await tester.runAsync(save);
      check.begin(api(), citizen, offline: true);
      answer = (req) => switch (req.url.path) {
        '/auth/me' => json({...citizen, 'full_name': 'Maria Reyes'}),
        '/reports/mine' => json([]),
        _ => json({'error': 'down'}, 503),
      };
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(check.waiting.value, isFalse);
      expect(queue.offline.value, isFalse);
      expect(startedAgain, isEmpty);
      await written(tester, () => asked.contains('/reports/submit'));
      expect(asked, containsAllInOrder(['/reports/mine', '/reports/submit']));
      await tester.pump(const Duration(minutes: 1));
      expect(questions(), 1);
      queue.reset();
    });

    testWidgets('back at the front it asks at once, and not once it knows', (
      tester,
    ) async {
      check.begin(api(), citizen, offline: true);
      answer = (_) => json(citizen);
      unawaited(check.ask());
      await tester.pump();
      expect(questions(), 1);
      expect(check.waiting.value, isFalse);
      await check.ask();
      expect(questions(), 1);
    });

    for (final (name, change) in [
      ('another role', {'role': 'sub_admin'}),
      ('an Admin now', {'role': 'admin'}),
      ('another agency', {'agency_type': 'medical'}),
      ('another organization', {'primary_org_id': 'o2'}),
      ('a testing account now', {'is_practice': true}),
      ('an email to confirm', {'email_verification_required': true}),
      ('a number to confirm', {'phone_verification_required': true}),
    ]) {
      testWidgets('$name: the app starts again, once it may', (tester) async {
        mayStart = false;
        check.begin(api(), citizen, offline: false);
        final now = {...citizen, ...change};
        answer = (_) => json(now);
        await tester.pump();
        await tester.pump();
        expect(check.waiting.value, isFalse);
        expect(startedAgain, isEmpty);
        await tester.pump(const Duration(seconds: 6));
        mayStart = true;
        await tester.pump(const Duration(seconds: 3));
        expect(startedAgain, [now]);
        await tester.pump(const Duration(minutes: 1));
        expect(startedAgain, hasLength(1));
        expect(questions(), 1);
      });
    }

    testWidgets('refused, as when the organization is suspended: the app '
        'starts again, and asks to say why', (tester) async {
      check.begin(api(), coordinator, offline: true);
      answer = (_) => json({
        'error': 'organization_suspended',
        'message': 'Your organization is suspended.',
      }, 403);
      await tester.pump(const Duration(seconds: 3));
      expect(startedAgain, [null]);
      expect(check.waiting.value, isFalse);
      expect(queue.offline.value, isFalse);
    });

    for (final code in ['signed_in_elsewhere', 'account_pending_deletion']) {
      testWidgets('$code has a page of its own: nothing over it', (
        tester,
      ) async {
        check.begin(api(), citizen, offline: true);
        answer = (_) => json({'error': code, 'message': 'No.'}, 403);
        await tester.pump(const Duration(seconds: 3));
        expect(check.waiting.value, isFalse);
        await tester.pump(const Duration(minutes: 1));
        expect(startedAgain, isEmpty);
        expect(trips, isEmpty);
        expect(questions(), 1);
      });
    }

    testWidgets('the sign-in is over: to the sign-in page', (tester) async {
      check.begin(api(), citizen, offline: true);
      answer = (_) => json({'error': 'unauthorized'}, 401);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(SessionEnd.after);
      expect(trips, [false]);
      expect(check.waiting.value, isFalse);
      expect(startedAgain, isEmpty);
      expect(Session.instance.isAuthenticated, isFalse);
    });

    testWidgets('signed out meanwhile: it lets go', (tester) async {
      check.begin(api(), citizen, offline: true);
      await Session.instance.clear();
      Session.instance.setTokens(accessToken: 'another', email: 'x@y.z');
      answer = (_) => json({...citizen, 'role': 'sub_admin'});
      await tester.pump(const Duration(seconds: 3));
      expect(questions(), 0);
      expect(check.waiting.value, isFalse);
      expect(startedAgain, isEmpty);
    });

    testWidgets('an answer on its way as somebody else signs in is let go', (
      tester,
    ) async {
      final slow = Completer<http.Response>();
      answer = (_) => slow.future;
      check.begin(api(), citizen, offline: false);
      await tester.pump();
      await Session.instance.clear();
      Session.instance.setTokens(accessToken: 'another', email: 'x@y.z');
      slow.complete(json({...citizen, 'role': 'sub_admin'}));
      await tester.pump();
      await tester.pump(const Duration(minutes: 1));
      expect(startedAgain, isEmpty);
      expect(check.waiting.value, isFalse);
    });

    testWidgets('nor does one count that comes after the app stopped asking', (
      tester,
    ) async {
      // RoleGate has loaded the account itself meanwhile.
      final slow = Completer<http.Response>();
      answer = (_) => slow.future;
      check.begin(api(), citizen, offline: false);
      await tester.pump();
      check.stop();
      slow.complete(json({...citizen, 'role': 'sub_admin'}));
      await tester.pump();
      await tester.pump(AccountCheck.patience);
      expect(startedAgain, isEmpty);
    });

    testWidgets('RoleGate asks by itself: nobody else does then', (
      tester,
    ) async {
      check.begin(api(), citizen, offline: true);
      await pump(tester, const RoleGate());
      expect(check.waiting.value, isFalse);
      await tester.pump(const Duration(seconds: 30));
      expect(questions(), 0);
      await close(tester);
    });

    testWidgets('the map has a signal: it asks at once', (tester) async {
      check.begin(api(), citizen, offline: true);
      answer = (req) =>
          json(req.url.path.endsWith('/auth/me') ? citizen : const <Object>[]);
      await pump(tester, MapScreen(api: api(), feed: FakeMapFeed()));
      await written(tester, () => questions() > 0);
      expect(questions(), 1);
      expect(check.waiting.value, isFalse);
      await close(tester);
    });

    testWidgets('done asking, a report that waits still says why', (
      tester,
    ) async {
      check.begin(api(), citizen, offline: true);
      check.stop();
      expect(queue.offline.value, isFalse, reason: 'nothing waits');

      await tester.runAsync(save);
      expect(queue.offline.value, isTrue);
      check.stop();
      expect(queue.offline.value, isTrue);
    });

    testWidgets('a slow answer counts, also after the next question', (
      tester,
    ) async {
      final slow = Completer<http.Response>();
      answer = (_) => slow.future;
      check.begin(api(), citizen, offline: false);
      await tester.pump();
      answer = (_) => Completer<http.Response>().future;
      unawaited(check.ask());
      await tester.pump();
      expect(questions(), 2);
      slow.complete(json(citizen));
      await tester.pump();
      await tester.pump();
      expect(check.waiting.value, isFalse);
      await tester.pump(AccountCheck.patience);
      expect(check.waiting.value, isFalse);
      expect(queue.offline.value, isFalse);
    });

    testWidgets('the account’s language is taken over when it changed '
        'elsewhere, not when it was changed here', (tester) async {
      LanguageChoice.current.value = AppLanguage.en;
      check.begin(api(), citizen, offline: false);
      answer = (_) => json({...citizen, 'language': 'tl'});
      await tester.pump();
      await tester.pump();
      expect(LanguageChoice.current.value, AppLanguage.tl);

      // Chosen here while the answer was on its way.
      LanguageChoice.current.value = AppLanguage.tl;
      check.begin(api(), citizen, offline: false);
      answer = (_) => json(citizen);
      await tester.pump();
      await tester.pump();
      expect(LanguageChoice.current.value, AppLanguage.tl);
    });
  });

  group('the splash', () {
    /// As the phone kept it: the sign-in, and [me] from the last start.
    Future<void> open(
      WidgetTester tester, {
      Map<String, dynamic>? me = citizen,
    }) async {
      SharedPreferences.setMockInitialValues({
        'access_token': 't',
        'refresh_token': 'r',
        'email': 'm.reyes@example.com',
        'push_enabled': false,
        'map_coach_seen_v1': true,
        ClosedAlerts.offeredKey: true,
        if (me != null) 'api_cache.v1.m.reyes@example.com.me': jsonEncode(me),
      });
      ApiCache.instance.reset();
      await pump(tester, SplashScreen(api: api()));
    }

    Future<void> handOff(WidgetTester tester) async {
      await tester.pump(SplashScreen.shownAtLeast);
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('without a connection: the map opens at once, and says so', (
      tester,
    ) async {
      await open(tester);
      await handOff(tester);
      expect(find.byType(SplashScreen), findsNothing);
      expect(find.byType(MapScreen), findsOneWidget);
      expect(find.text('Could not load your account.'), findsNothing);
      expect(tester.widget<RoleGate>(find.byType(RoleGate)).initialMe, citizen);
      expect(check.waiting.value, isTrue);
      expect(find.byKey(const ValueKey('map-offline-note')), findsOneWidget);
      expect(find.text('NO SIGNAL'), findsOneWidget);
      expect(Practice.session, isNull, reason: 'no tutorial in the way');
      expect(Session.instance.isAuthenticated, isTrue);

      // There is one again: the note goes, with nothing pressed.
      answer = (_) => json(citizen);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 50));
      expect(check.waiting.value, isFalse);
      expect(find.byKey(const ValueKey('map-offline-note')), findsNothing);
      await close(tester);
    });

    for (final (name, reply) in <(String, http.Response Function())>[
      ('down', () => json({'error': 'down'}, 503)),
      (
        'behind a Wi-Fi’s sign-in page',
        () {
          return http.Response('<html>Sign in to CAFE</html>', 200);
        },
      ),
    ]) {
      testWidgets('with the server $name it opens too', (tester) async {
        answer = (_) => reply();
        await open(tester);
        await handOff(tester);
        expect(find.byType(MapScreen), findsOneWidget);
        expect(check.waiting.value, isTrue);
        expect(find.byKey(const ValueKey('map-offline-note')), findsNothing);
        await close(tester);
      });
    }

    testWidgets('it waits 6 s for a slow server, not a minute', (tester) async {
      answer = (_) => Completer<http.Response>().future;
      await open(tester);
      await tester.pump(ApiClient.slowAfter - const Duration(seconds: 1));
      expect(check.waiting.value, isFalse);
      expect(find.byType(SplashScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(check.waiting.value, isTrue);
      await handOff(tester);
      expect(find.byType(MapScreen), findsOneWidget);
      expect(questions(), 2, reason: 'asked again behind the map');
      await close(tester);
      await tester.pump(AccountCheck.patience);
    });

    testWidgets('crews get into their pages too', (tester) async {
      for (final (me, shell) in [
        (coordinator, CoordinatorShell),
        (responder, ResponderShell),
      ]) {
        await open(tester, me: me);
        await handOff(tester);
        expect(find.byType(shell), findsOneWidget);
        expect(StaffAccount.current, me);
        await close(tester);
        await tester.runAsync(ResponderTracker.instance.stop);
      }
    });

    testWidgets('a phone nobody signed in on before still says it cannot', (
      tester,
    ) async {
      await open(tester, me: null);
      await handOff(tester);
      expect(find.text('Could not load your account.'), findsOneWidget);
      expect(find.text('Emergency hotlines'), findsOneWidget);
      expect(check.waiting.value, isFalse);
    });

    testWidgets('what the server refuses stays refused', (tester) async {
      answer = (_) => json({
        'error': 'organization_suspended',
        'message': 'Your organization is suspended.',
      }, 403);
      await open(tester, me: coordinator);
      await handOff(tester);
      expect(find.textContaining('access is suspended'), findsOneWidget);
      expect(find.byType(CoordinatorShell), findsNothing);
      expect(check.waiting.value, isFalse);
    });

    testWidgets('a sign-in that is over leads to the sign-in page', (
      tester,
    ) async {
      answer = (_) => json({'error': 'unauthorized'}, 401);
      await open(tester);
      await handOff(tester);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(MapScreen), findsNothing);
      await close(tester);
    });
  });

  test('a report has the mark of the account it is written with', () {
    void signIn(Object? me) => ApiCache.instance.put(ApiCache.me, me);

    signIn({...citizen, 'is_practice': true});
    ReportComposer.enter();
    expect(ReportComposer.testing, isTrue);
    // Its sign-in ends while the camera is open.
    signIn(null);
    ReportComposer.enter();
    expect(ReportComposer.testing, isTrue);
    ReportComposer.leave();
    ReportComposer.leave();

    // The next one is somebody else's.
    ReportComposer.enter();
    expect(ReportComposer.testing, isNull);
    ReportComposer.leave();
    signIn(citizen);
    ReportComposer.enter();
    expect(ReportComposer.testing, isFalse);
    ReportComposer.leave();
  });

  group('the SOS page', () {
    testWidgets('says what the connection does', (tester) async {
      check.begin(api(), citizen, offline: true);
      await pump(tester, const HomeScreen());
      expect(find.text('No signal — reports will wait'), findsOneWidget);
      queue.offline.value = false;
      await tester.pump();
      expect(find.text('Connecting to RepLiT'), findsOneWidget);
      check.stop();
      await tester.pump();
      expect(find.text('Connecting to RepLiT'), findsNothing);
      expect(find.textContaining('Connected'), findsOneWidget);
      await close(tester);
    });
  });

  group('the report form', () {
    /// Written and sent; [answer] is the server's.
    Future<void> send(WidgetTester tester) async {
      SosLocation.instance.warmUp();
      await pump(tester, SosReportScreen(photoBytes: kPixel, api: api()));
      await tester.tap(find.text('SEND REPORT'));
      await settle(tester);
    }

    bool saved() => queue.pending.value.isNotEmpty;

    bool tried() => asked.contains('/reports/submit');

    for (final (name, reply) in <(String, http.Response Function())>[
      ('down', () => json({'error': 'down', 'message': 'Down.'}, 503)),
      ('too busy', () => json({'error': 'slow', 'message': 'Wait.'}, 429)),
      (
        'behind another page',
        () {
          return http.Response('<html>Sign in to CAFE</html>', 200);
        },
      ),
    ]) {
      testWidgets('with the server $name the report is saved, not lost', (
        tester,
      ) async {
        answer = (_) => reply();
        await send(tester);
        await written(tester, saved);
        expect(tried(), isTrue);
        expect(queue.pending.value, hasLength(1));
        expect(queue.offline.value, isFalse);
        expect(find.byType(MapScreen), findsOneWidget);
        await close(tester);
        queue.reset();
      });
    }

    testWidgets('with the sign-in over it is saved first, then the sign-in '
        'page', (tester) async {
      var before = -1;
      SessionEnd.onTrip = ({required now}) {
        trips.add(now);
        before = queue.pending.value.length;
        return true;
      };
      answer = (_) => json({'error': 'unauthorized'}, 401);
      await send(tester);
      await written(tester, () => trips.isNotEmpty);
      expect(trips, [true]);
      expect(before, 1);
      expect(Session.instance.isAuthenticated, isFalse);
      expect(find.byType(MapScreen), findsNothing);
      await close(tester);
      queue.reset();
    });

    for (final code in [
      'signed_in_elsewhere',
      'account_pending_deletion',
      'email_not_verified',
      'phone_not_verified',
    ]) {
      testWidgets('$code: it is saved, and that page stays', (tester) async {
        answer = (_) => json({'error': code, 'message': 'No.'}, 403);
        await send(tester);
        await written(tester, saved);
        expect(queue.pending.value, hasLength(1));
        expect(find.byType(MapScreen), findsNothing);
        expect(trips, isEmpty);
        await close(tester);
        queue.reset();
      });
    }

    testWidgets('what the server has against the report itself is said here', (
      tester,
    ) async {
      answer = (_) => json({
        'error': 'bad_request',
        'message': 'Photo must be JPEG or PNG.',
      }, 400);
      await send(tester);
      expect(find.text('Photo must be JPEG or PNG.'), findsOneWidget);
      expect(queue.pending.value, isEmpty);
      expect(find.byType(SosReportScreen), findsOneWidget);
      await close(tester);
    });

    testWidgets('an app still waiting for the server sends for 15 s, then '
        'saves', (tester) async {
      answer = (_) => Completer<http.Response>().future;
      check.begin(api(), citizen, offline: false);
      await send(tester);
      await tester.pump(const Duration(seconds: 13));
      expect(find.byType(SosReportScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await written(tester, saved);
      expect(queue.pending.value, hasLength(1));
      expect(find.byType(MapScreen), findsOneWidget);
      await close(tester);
      queue.reset();
      await tester.pump(AccountCheck.patience);
    });

    testWidgets('otherwise a slow connection has all the time it needs', (
      tester,
    ) async {
      answer = (_) => Completer<http.Response>().future;
      await send(tester);
      await tester.pump(const Duration(seconds: 60));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      expect(queue.pending.value, isEmpty);
      expect(find.byType(SosReportScreen), findsOneWidget);
      await close(tester);
    });

    testWidgets('a testing account’s stays one, also when the sign-in ends '
        'before it is sent', (tester) async {
      ApiCache.instance.put(ApiCache.me, {...citizen, 'is_practice': true});
      SosLocation.instance.warmUp();
      await pump(tester, SosReportScreen(photoBytes: kPixel, api: api()));
      await Session.instance.clear();
      expect(ReportQueue.testingAccount, isNull);
      await tester.tap(find.text('SEND REPORT'));
      await settle(tester);
      await written(tester, saved);
      expect(queue.pending.value.single.testing, isTrue);
      await close(tester);
      queue.reset();
    });
  });

  group('the crews without a connection', () {
    Widget live() => CoordinatorShell(
      me: coordinator,
      api: api(),
      startOn: CoordinatorTab.live,
    );
    Widget run() =>
        ResponderShell(me: responder, api: api(), startOn: ResponderTab.run);

    /// The server with nothing going on.
    http.Response quiet(http.Request req) => json(
      req.url.path.endsWith('/stats') ? const <String, dynamic>{} : const [],
    );

    for (final (name, page, failed, none) in [
      ('LIVE', live, "Couldn't load live incidents", 'NOTHING UNDER WAY'),
      ('RUN', run, "Couldn't load your run", 'NO RUN'),
    ]) {
      testWidgets('$name does not say there is nothing', (tester) async {
        await pump(tester, page());
        await settle(tester);
        expect(find.text(none), findsNothing);
        expect(find.text(failed), findsOneWidget);

        answer = quiet;
        await tester.tap(find.text('TRY AGAIN'));
        await settle(tester);
        expect(find.text(failed), findsNothing);
        expect(find.text(none), findsOneWidget);

        // Known once, it stays when the signal goes again.
        answer = gone;
        await tester.pump(const Duration(seconds: 10));
        await settle(tester);
        expect(find.text(none), findsOneWidget);
        await close(tester);
      });

      testWidgets('$name is only loading while it asks', (tester) async {
        final slow = Completer<http.Response>();
        answer = (_) => slow.future;
        await pump(tester, page());
        await settle(tester);
        expect(find.text(none), findsNothing);
        expect(find.text(failed), findsNothing);
        expect(find.byType(LoadingView), findsOneWidget);
        slow.complete(json(const []));
        await settle(tester);
        expect(find.text(none), findsOneWidget);
        await close(tester);
      });
    }

    for (final language in AppLanguage.values) {
      testWidgets('every tab opens, in ${language.name}', (tester) async {
        LanguageChoice.current.value = language;
        for (final size in const [Size(360, 640), Size(402, 874)]) {
          for (final page in [
            for (final tab in CoordinatorTab.values)
              if (tab != CoordinatorTab.report)
                CoordinatorShell(me: coordinator, api: api(), startOn: tab),
            for (final tab in ResponderTab.values)
              ResponderShell(me: responder, api: api(), startOn: tab),
          ]) {
            await pump(tester, page, size: size);
            await settle(tester);
            expect(tester.takeException(), isNull, reason: '$size $page');
            await tester.pumpWidget(const SizedBox());
            await tester.pump(const Duration(seconds: 1));
          }
        }
        await close(tester);
      });
    }
  });

  group('a report on the phone with nobody signed in', () {
    const one =
        'Your report is saved on this phone, not sent yet. Sign in to send it.';
    const two =
        'Your 2 reports are saved on this phone, not sent yet. Sign in to '
        'send them.';

    testWidgets('the sign-in page says so, until it is sent', (tester) async {
      await pump(tester, const LoginScreen());
      expect(find.text(one), findsNothing);
      await tester.runAsync(save);
      await tester.pump();
      expect(find.text(one), findsOneWidget);
      await tester.runAsync(save);
      await tester.pump();
      expect(find.text(two), findsOneWidget);
      queue.reset();
      await tester.pump();
      expect(find.textContaining('saved on this phone'), findsNothing);
      await close(tester);
    });

    testWidgets('so does "Opened on another phone", and leads to signing in', (
      tester,
    ) async {
      var exited = 0;
      DeveloperMode.exitOverride = () async => exited++;
      addTearDown(() => DeveloperMode.exitOverride = null);
      await tester.runAsync(save);
      await pump(tester, const SignedInElsewhereScreen());
      expect(find.text(one), findsOneWidget);
      expect(find.text('EXIT'), findsNothing);
      await tester.tap(find.text('SIGN IN'));
      await settle(tester);
      expect(exited, 0);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text(one), findsOneWidget);
      expect(Session.instance.isAuthenticated, isFalse);
      await close(tester);
      queue.reset();
    });

    for (final language in AppLanguage.values) {
      testWidgets('nothing is cut on a small phone, in ${language.name}', (
        tester,
      ) async {
        LanguageChoice.current.value = language;
        await tester.runAsync(save);
        await tester.runAsync(save);
        for (final size in const [Size(320, 568), Size(360, 640)]) {
          for (final page in const [LoginScreen(), SignedInElsewhereScreen()]) {
            await pump(tester, page, size: size);
            expect(tester.takeException(), isNull, reason: '$size $page');
            await tester.pumpWidget(const SizedBox());
          }
        }
        await close(tester);
        queue.reset();
      });
    }
  });
}

const Duration _tick = Duration(milliseconds: 10);
