import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/alerts/app_start.dart';
import 'package:replit/api/api_client.dart';
import 'package:replit/api/push_service.dart';
import 'package:replit/api/session.dart';
import 'package:replit/api/session_end.dart';
import 'package:replit/models/active_report.dart';
import 'package:replit/screens/login_screen.dart';
import 'package:replit/screens/role_gate.dart';
import 'package:replit/screens/start_over.dart';
import 'package:replit/theme.dart';
import 'package:replit/tutorial/practice.dart';
import 'package:replit/widgets/staff_shell.dart' show StaffAccount;

import 'fake_narration.dart';

/// When a sign-in is over, and when it only looks like it (v2.0.16, 31 Dec
/// 2026: "the app opens without internet"). An access token lasts an hour, so
/// an app opened without a signal nearly always has to renew it first: what
/// goes wrong there must neither sign the person out nor cost them the report.
void main() {
  /// What was asked, and with which token.
  late List<(String path, String? token)> asked;

  /// The server: [renew] answers /auth/refresh; anything else is refused with
  /// the old token and answered by [answer] with the new one.
  ApiClient server(
    FutureOr<http.Response> Function() renew, {
    http.Response Function(http.Request)? answer,
  }) => ApiClient(
    client: MockClient((req) async {
      final token = req.headers['Authorization']?.replaceFirst('Bearer ', '');
      asked.add((req.url.path, token));
      if (req.url.path.endsWith('/auth/refresh')) return renew();
      if (token != 'new') {
        return http.Response('{"error":"unauthorized"}', 401);
      }
      return answer?.call(req) ??
          http.Response('{"id":"u1","role":"general_user"}', 200);
    }),
  );

  http.Response renewed() => http.Response(
    jsonEncode({'access_token': 'new', 'refresh_token': 'r2'}),
    200,
  );

  int count(String path) => asked.where((a) => a.$1.endsWith(path)).length;

  /// How often the app was told to go to the sign-in page, and what it said.
  late List<bool> trips;
  late bool canGo;

  setUp(() async {
    asked = [];
    trips = [];
    canGo = true;
    SharedPreferences.setMockInitialValues({});
    await Session.instance.clear();
    Session.instance.setTokens(accessToken: 'old', refreshToken: 'r1');
    SessionEnd.onTrip = ({required now}) {
      trips.add(now);
      return canGo;
    };
  });

  tearDown(() async {
    SessionEnd.onTrip = null;
    await Session.instance.clear();
  });

  group('renewing a sign-in', () {
    for (final (name, renew) in <(String, FutureOr<http.Response> Function())>[
      ('the signal goes', () => throw http.ClientException('gone')),
      ('the server is down', () => http.Response('{"error":"down"}', 503)),
      ('too many ask at once', () => http.Response('{"error":"slow"}', 429)),
      (
        'a Wi-Fi answers with its own page',
        () {
          return http.Response('<html>Sign in to CAFE</html>', 200);
        },
      ),
      (
        'so does a host, with a 401',
        () {
          return http.Response('<html>401</html>', 401);
        },
      ),
    ]) {
      testWidgets('$name: nobody is signed out', (tester) async {
        final api = server(renew);
        await expectLater(
          api.getMe(),
          throwsA(
            allOf(
              isNot(isA<SessionExpiredException>()),
              predicate(noAnswerFrom, 'no answer from the server'),
            ),
          ),
        );
        expect(Session.instance.accessToken, 'old');
        expect(Session.instance.refreshToken, 'r1');
        await tester.pump(SessionEnd.after);
        expect(trips, isEmpty);
      });
    }

    testWidgets('it does not wait for ever, and neither does what waits for '
        'it', (tester) async {
      final api = server(() => Completer<http.Response>().future);
      final failed = <Object>[];
      for (var i = 0; i < 2; i++) {
        unawaited(api.getMe().then((_) {}, onError: failed.add));
      }
      await tester.pump(ApiClient.signInTimeout);
      expect(failed, [isA<TimeoutException>(), isA<TimeoutException>()]);
      expect(count('/auth/refresh'), 1);
      expect(Session.instance.isAuthenticated, isTrue);
    });

    for (final status in [400, 401, 422]) {
      testWidgets('refused by RepLiT ($status): the sign-in is over, and the '
          'app says so once', (tester) async {
        final api = server(
          () => http.Response('{"error":"unauthorized"}', status),
        );
        await expectLater(api.getMe(), throwsA(isA<SessionExpiredException>()));
        expect(Session.instance.isAuthenticated, isFalse);
        expect(trips, isEmpty, reason: 'a page that knows the way goes first');
        await tester.pump(SessionEnd.after);
        expect(trips, [false]);
        await tester.pump(const Duration(minutes: 1));
        expect(trips, [false]);
      });
    }
  });

  group('an upload with a lapsed token', () {
    final photo = List<int>.generate(4000, (i) => i % 251);
    final uploads = <(String, Future<Object?> Function(ApiClient))>[
      (
        '/reports/submit',
        (api) => api.submitReport(
          lat: 14.5378,
          lng: 121.0014,
          agencies: const ['fire_volunteer', 'medical'],
          notes: 'smoke',
          photoBytes: photo,
        ),
      ),
      (
        '/national-id/manual',
        (api) => api.submitNationalIdManual(
          idBytes: photo,
          idFilename: 'id.jpg',
          selfieBytes: photo,
          selfieFilename: 'selfie.jpg',
          qrBytes: photo,
          qrFilename: 'qr.jpg',
        ),
      ),
      (
        '/decline',
        (api) => api.declineIncident(
          'a1',
          category: 'other',
          narrative: 'no water left',
          photoBytes: photo,
        ),
      ),
    ];

    for (final (path, send) in uploads) {
      test('$path goes out again by itself, whole', () async {
        final bodies = <int>[];
        final api = server(
          renewed,
          answer: (req) {
            bodies.add(req.bodyBytes.length);
            return http.Response('{"id":"r1"}', 201);
          },
        );
        await send(api);
        expect(count(path), 2);
        expect(asked.where((a) => a.$1.endsWith(path)).map((a) => a.$2), [
          'old',
          'new',
        ]);
        expect(bodies.single, greaterThan(photo.length));
        expect(Session.instance.refreshToken, 'r2');
      });
    }

    test('once, not over and over: refused again, it says why', () async {
      final api = server(
        renewed,
        answer: (_) =>
            http.Response('{"error":"unauthorized","message":"No."}', 401),
      );
      await expectLater(
        uploads.first.$2(api),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 401)),
      );
      expect(count('/reports/submit'), 2);
    });

    test('with the sign-in over it is not sent a second time', () async {
      final api = server(() => http.Response('{"error":"unauthorized"}', 401));
      await expectLater(
        uploads.first.$2(api),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'session_expired'),
        ),
      );
      expect(count('/reports/submit'), 1);
    });

    test('one the server takes is sent once', () async {
      Session.instance.setTokens(accessToken: 'new', refreshToken: 'r1');
      final api = server(
        renewed,
        answer: (_) => http.Response('{"id":"r1"}', 201),
      );
      await uploads.first.$2(api);
      expect(count('/reports/submit'), 1);
      expect(count('/auth/refresh'), 0);
    });
  });

  group('the sign-in is over', () {
    testWidgets('it waits while the app may not go there, then goes', (
      tester,
    ) async {
      canGo = false;
      await SessionEnd.of(Session.instance.current);
      await tester.pump(SessionEnd.after);
      expect(trips, hasLength(1));
      await tester.pump(SessionEnd.again);
      expect(trips, hasLength(2));
      canGo = true;
      await tester.pump(SessionEnd.again);
      expect(trips, hasLength(3));
      await tester.pump(SessionEnd.again * 5);
      expect(trips, hasLength(3));
    });

    testWidgets('not for somebody who has signed in since', (tester) async {
      canGo = false;
      await SessionEnd.of(Session.instance.current);
      await tester.pump(SessionEnd.after);
      expect(trips, hasLength(1));
      Session.instance.setTokens(accessToken: 'another', refreshToken: 'x');
      await tester.pump(SessionEnd.again * 5);
      expect(trips, hasLength(1));
      expect(Session.instance.accessToken, 'another');
    });

    testWidgets('an answer that comes late does not end the next sign-in', (
      tester,
    ) async {
      final slow = Completer<http.Response>();
      final late = server(() => slow.future).getMe();
      unawaited(late.then((_) {}, onError: (_) {}));
      await tester.pump();
      await Session.instance.clear();
      Session.instance.setTokens(accessToken: 'another', refreshToken: 'x');
      slow.complete(http.Response('{"error":"unauthorized"}', 401));
      await tester.pump(SessionEnd.after);
      expect(Session.instance.accessToken, 'another');
      expect(trips, isEmpty);
    });

    testWidgets('with nobody signed in there is nothing to end', (
      tester,
    ) async {
      await Session.instance.clear();
      await SessionEnd.of(Session.instance.current);
      await tester.pump(SessionEnd.again);
      expect(trips, isEmpty);
    });

    testWidgets('from the form: at once, and only that once', (tester) async {
      final asked = Session.instance.current;
      await SessionEnd.of(asked);
      expect(await SessionEnd.now(asked), isTrue);
      expect(trips, [true]);
      await tester.pump(SessionEnd.again * 2);
      expect(trips, [true]);
      expect(Session.instance.isAuthenticated, isFalse);
    });

    testWidgets('from the form, with somebody signed in meanwhile: it stays', (
      tester,
    ) async {
      final asked = Session.instance.current;
      await Session.instance.clear();
      Session.instance.setTokens(accessToken: 'another', refreshToken: 'x');
      expect(await SessionEnd.now(asked), isFalse);
      expect(trips, isEmpty);
      expect(Session.instance.accessToken, 'another');
    });
  });

  // main() can't run in a test: it starts Firebase and the phone's services.
  test('main.dart says where to go, and asks when the app comes back', () {
    final main = File('lib/main.dart').readAsStringSync();
    for (final line in const [
      'SessionEnd.onTrip = StartOver.signIn;',
      'AccountCheck.onChanged = StartOver.account;',
      'AccountCheck.instance.ask()',
    ]) {
      expect(main, contains(line));
    }
  });

  group('the way back', () {
    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(() => StaffAccount.current = null);
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: PushService.navigatorKey,
          theme: buildAppTheme(),
          home: const Scaffold(body: Text('the map')),
        ),
      );
      unawaited(
        PushService.navigatorKey.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('an incident')),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('an incident'), findsOneWidget);
    }

    testWidgets('to the sign-in page, which says why, with nothing under it', (
      tester,
    ) async {
      await open(tester);
      StaffAccount.current = {'role': 'sub_admin'};
      expect(StartOver.signIn(now: false), isTrue);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(
        find.text('Your session has ended. Sign in again.'),
        findsOneWidget,
      );
      expect(PushService.navigatorKey.currentState!.canPop(), isFalse);
      expect(StaffAccount.current, isNull);

      // Already there: what was typed stays.
      await tester.enterText(find.byType(TextField).first, 'm@example.com');
      expect(StartOver.signIn(now: false), isTrue);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('m@example.com'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('not from under a report being written, unless it is saved', (
      tester,
    ) async {
      await open(tester);
      ReportComposer.enter();
      addTearDown(ReportComposer.leave);
      expect(StartOver.signIn(now: false), isFalse);
      expect(StartOver.account(null), isFalse);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('an incident'), findsOneWidget);

      expect(StartOver.signIn(now: true), isTrue);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(LoginScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('not from under the tutorial', (tester) async {
      LitPractice.playerOverride = FakeNarrationPlayer.new;
      addTearDown(() => LitPractice.playerOverride = null);
      await open(tester);
      unawaited(
        LitPractice.open(
          tester.element(find.text('an incident')),
          account: 'u1',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(Practice.session, isNotNull);
      expect(StartOver.signIn(now: false), isFalse);
      expect(StartOver.account(null), isFalse);

      await Practice.session!.skip();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('an incident'), findsOneWidget);
      expect(StartOver.signIn(now: false), isTrue);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('not over the page about the account on another phone', (
      tester,
    ) async {
      await open(tester);
      ApiClient.signedInElsewhere();
      addTearDown(ApiClient.signedInHere);
      expect(StartOver.signIn(now: false), isTrue);
      expect(StartOver.signIn(now: true), isTrue);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('an incident'), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('not while the app is starting: its own pages do that', (
      tester,
    ) async {
      await open(tester);
      AppStart.begin();
      expect(StartOver.signIn(now: false), isFalse);
      AppStart.over();
      expect(StartOver.signIn(now: false), isTrue);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('to the home of the account the server gave', (tester) async {
      await open(tester);
      expect(
        StartOver.account({
          'id': 'u1',
          'role': 'general_user',
          'phone_verification_required': true,
        }),
        isTrue,
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(
        tester.widget<RoleGate>(find.byType(RoleGate)).initialMe?['id'],
        'u1',
      );
      expect(PushService.navigatorKey.currentState!.canPop(), isFalse);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });
  });
}
