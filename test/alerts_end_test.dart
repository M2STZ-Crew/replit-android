import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/alerts_end.dart';
import 'package:replit/api/api_client.dart';
import 'package:replit/api/push_service.dart';
import 'package:replit/api/report_job.dart';
import 'package:replit/api/session.dart';
import 'package:replit/api/web_only.dart';
import 'package:replit/location/location_beacon.dart';
import 'package:replit/screens/email_gate_screen.dart';
import 'package:replit/screens/login_screen.dart';
import 'package:replit/screens/phone_verify_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/staff_shell.dart';

/// What Android was asked to do once there is internet.
class _Jobs extends ReportJobScheduler {
  final List<String> waiting = [];

  @override
  Future<void> schedule(String name) async {
    if (!waiting.contains(name)) waiting.add(name);
  }

  @override
  Future<void> cancel(String name) async => waiting.remove(name);
}

/// An Android that never answers about the closed app's place. Nobody waits for
/// it: the server is told all the same. (On a Linux machine the plugin really is
/// like this in a test, which is how GitHub found it.)
class _Silent extends BeaconScheduler {
  const _Silent();

  @override
  Future<void> initialize() => Completer<void>().future;
  @override
  Future<void> schedule(String name, Duration every) =>
      Completer<void>().future;
  @override
  Future<void> cancel(String name) => Completer<void>().future;
}

/// Nor about the job itself.
class _SilentJobs extends ReportJobScheduler {
  @override
  Future<void> schedule(String name) => Completer<void>().future;
  @override
  Future<void> cancel(String name) => Completer<void>().future;
}

/// v2.0.18: who logged out without internet went on getting the alerts of the
/// account they had left.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Jobs jobs;
  late List<String> asked;
  late bool internet;
  late String address;
  late int givenUp;

  ApiClient api() => ApiClient(
    client: MockClient((req) async {
      if (!internet) throw http.ClientException('no internet', req.url);
      asked.add('${req.method} ${req.url.path}');
      if (req.url.path == '/devices') {
        asked.last += ' ${(jsonDecode(req.body) as Map)['fcm_token']}';
      }
      return http.Response('{"message": "ok"}', 200);
    }),
  );

  Future<void> signIn(String who) async {
    Session.instance.setTokens(accessToken: who, refreshToken: 'r', email: who);
    await Session.instance.persist();
    PushService.instance.forgetTryForTest();
    await PushService.instance.keepRegistered(shown: true);
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    jobs = _Jobs();
    ReportJob.schedulerOverride = jobs;
    LocationBeacon.schedulerOverride = const _Silent();
    asked = [];
    internet = true;
    address = 'first';
    givenUp = 0;
    AlertsEnd.giveUp = () async {
      if (!internet) throw Exception('SERVICE_NOT_AVAILABLE');
      givenUp++;
      address = 'next';
    };
    PushService.instance.configureForTest(
      api: api(),
      token: () async => address,
    );
    await signIn('ana');
    expect(asked, ['POST /devices first']);
    asked.clear();
  });

  tearDown(() async {
    ReportJob.schedulerOverride = null;
    LocationBeacon.schedulerOverride = null;
    AlertsEnd.giveUp = AlertsEnd.googles;
    PushService.instance.configureForTest();
    await Session.instance.clear();
  });

  test('with internet the server is told, and nothing is left to do', () async {
    await WebOnly.signOut(api());
    expect(asked, ['DELETE /devices/first', 'POST /auth/logout']);
    expect(jobs.waiting, isEmpty);
    expect(Session.instance.isAuthenticated, isFalse);
    expect(await AlertsEnd.run(), isTrue);
    expect(givenUp, 0);
  });

  test('without, the phone gives up its address once there is some', () async {
    internet = false;
    await WebOnly.signOut(api());
    expect(Session.instance.isAuthenticated, isFalse);
    expect(jobs.waiting, [AlertsEnd.task]);

    expect(await AlertsEnd.run(), isFalse, reason: 'Android tries again');
    internet = true;
    expect(await AlertsEnd.run(), isTrue);
    expect(givenUp, 1);
    expect(await AlertsEnd.run(), isTrue);
    expect(givenUp, 1, reason: 'once is enough');
  });

  test('a server that refuses or says nothing counts as not told', () async {
    for (final answer in [
      () async => http.Response('{}', 503),
      () async => http.Response('{}', 401),
    ]) {
      jobs.waiting.clear();
      expect(
        await ApiClient(
          client: MockClient((_) => answer()),
        ).unregisterDevice('x'),
        isFalse,
      );
    }
    expect(
      await ApiClient(
        client: MockClient((_) async => http.Response('{}', 404)),
      ).unregisterDevice('x'),
      isTrue,
      reason: 'it does not know this phone',
    );
  });

  testWidgets('a server that is silent does not keep anybody', (tester) async {
    PushService.instance.configureForTest(
      api: ApiClient(
        client: MockClient((_) => Completer<http.Response>().future),
      ),
      token: () async => address,
    );
    var out = false;
    unawaited(
      WebOnly.signOut(
        ApiClient(client: MockClient((_) => Completer<http.Response>().future)),
      ).then((_) => out = true),
    );
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(jobs.waiting, [AlertsEnd.task]);
    await tester.pump(const Duration(seconds: 6));
    expect(out, isTrue);
    // The requests that nobody waits for any more give up by themselves.
    await tester.pump(const Duration(seconds: 90));
  });

  testWidgets('an Android that is silent keeps nobody from their alerts', (
    tester,
  ) async {
    internet = false;
    unawaited(WebOnly.signOut(api()));
    await tester.pump(const Duration(seconds: 6));
    internet = true;
    ReportJob.schedulerOverride = _SilentJobs();
    Session.instance.setTokens(accessToken: 'ben', email: 'ben');
    PushService.instance.forgetTryForTest();
    unawaited(PushService.instance.keepRegistered(shown: true));
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(asked, ['POST /devices first']);
  });

  test('somebody signs in first: the phone keeps its address', () async {
    internet = false;
    await WebOnly.signOut(api());
    internet = true;
    await signIn('ben');
    expect(asked, ['POST /devices first']);
    expect(jobs.waiting, isEmpty);
    expect(await AlertsEnd.run(), isTrue);
    expect(givenUp, 0);
  });

  test('given up in that very moment: the new one is registered', () async {
    await PushService.instance.keepRegistered(shown: true);
    expect(asked, isEmpty, reason: 'nothing has changed');
    address = 'next';
    PushService.instance.forgetTryForTest();
    await PushService.instance.keepRegistered(shown: true);
    expect(asked, ['POST /devices next']);
  });

  test('alerts switched off without internet end as well', () async {
    internet = false;
    await PushService.instance.setEnabled(false);
    expect(jobs.waiting, [AlertsEnd.task]);
  });

  test('a sign-in that ends by itself keeps the alerts', () async {
    await Session.instance.clear();
    expect(asked, isEmpty);
    expect(jobs.waiting, isEmpty);
  });

  group('every way out tells the server', () {
    Future<void> open(WidgetTester tester, Widget page) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: page));
      await tester.pump(const Duration(seconds: 1));
    }

    Future<void> out(WidgetTester tester, Finder button) async {
      await tester.ensureVisible(button);
      await tester.pump();
      await tester.tap(button);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Log out').last);
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(
        asked.where((a) => a.startsWith('DELETE') || a.endsWith('logout')),
        ['DELETE /devices/first', 'POST /auth/logout'],
      );
      expect(find.byType(LoginScreen), findsOneWidget);
    }

    testWidgets('a crew', (tester) async {
      await open(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => staffSignOut(Navigator.of(context), api: api()),
            child: const Text('Log out'),
          ),
        ),
      );
      await tester.tap(find.text('Log out'));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(asked, ['DELETE /devices/first', 'POST /auth/logout']);
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('a citizen who has not confirmed their email', (tester) async {
      await open(tester, EmailGateScreen(email: 'ana@example.com', api: api()));
      await out(tester, find.textContaining('Log out').first);
    });

    testWidgets('one who has not confirmed their number', (tester) async {
      await open(tester, PhoneVerifyScreen(api: api(), gate: true));
      await out(tester, find.textContaining('Log out').first);
    });
  });
}
