import 'dart:convert';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/alerts/inbox_watcher.dart';
import 'package:replit/alerts/phone_alerts.dart';
import 'package:replit/api/api_client.dart';
import 'package:replit/api/push_service.dart';
import 'package:replit/api/session.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/screens/coordinator/coordinator_shell.dart';
import 'package:replit/screens/responder/responder_shell.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/alerts_off.dart';
import 'package:replit/widgets/coordinator_kit.dart';

import 'real_font.dart';

/// v2.0.17: a crew's list said that incidents arrive with a sound, on a phone
/// that shows none, or is on "Do not disturb". Now it says what is in the way,
/// and the server knows that this phone does not ring.
void main() {
  const device = MethodChannel('replit/device');

  Map<String, dynamic> crew(String role, [String agency = 'fire_volunteer']) =>
      {
        'id': 'me',
        'full_name': 'Ana Cruz',
        'role': role,
        'agency_type': agency,
        'organization_name': 'Hercules Fire Brigade',
        'primary_org_id': 'org',
      };

  /// What the phone says of its alerts, and what it was asked to open.
  late bool shown;
  late String? quiet;
  late List<String?> lookedAt;
  late List<Map<Object?, Object?>> opened;

  /// The phones the server was told of.
  late List<Map<String, dynamic>> told;
  late int refusals;

  setUpAll(loadAppFont);

  ApiClient api() => ApiClient(
    client: MockClient((req) async {
      if (req.url.path == '/devices' && req.method == 'POST') {
        if (refusals > 0) {
          refusals--;
          return http.Response('{}', 503);
        }
        told.add(jsonDecode(req.body) as Map<String, dynamic>);
        return http.Response('{"message": "ok"}', 200);
      }
      return http.Response(req.url.path.endsWith('/stats') ? '{}' : '[]', 200);
    }),
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PlaceNames.clear();
    PlaceNames.lookUp = (_, _) async => PlaceName.none;
    shown = true;
    quiet = null;
    lookedAt = [];
    opened = [];
    told = [];
    refusals = 0;
    PhoneAlerts.reset();
    PushService.instance.configureForTest(api: api(), token: () async => 'tok');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(device, (call) async {
          switch (call.method) {
            case 'alerts':
              lookedAt.add((call.arguments as Map)['channel'] as String?);
              return {'shown': shown, 'quiet': quiet};
            case 'alertSettings':
              opened.add(call.arguments as Map<Object?, Object?>);
              return true;
          }
          return null;
        });
    addTearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(device, null);
      LanguageChoice.current.value = AppLanguage.en;
      InboxWatcher.instance.stop();
      PushService.instance.configureForTest();
      PhoneAlerts.reset();
      await Session.instance.clear();
    });
  });

  void signIn() => Session.instance.setTokens(
    accessToken: 'a',
    refreshToken: 'r',
    email: 'crew@example.com',
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> open(
    WidgetTester tester, {
    bool coordinator = false,
    String agency = 'fire_volunteer',
    Size size = const Size(402, 874),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: coordinator
            ? CoordinatorShell(me: crew('sub_admin', agency), api: api())
            : ResponderShell(me: crew('response_team', agency), api: api()),
      ),
    );
    await settle(tester);
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }

  final row = find.byType(AlertsOff);

  for (final coordinator in [false, true]) {
    final list = coordinator ? 'the Queue' : 'Duty';

    group(list, () {
      testWidgets('says nothing when the phone rings', (tester) async {
        await open(tester, coordinator: coordinator);
        expect(row, findsNothing);
        if (!coordinator) {
          expect(
            find.text(
              'Incidents that ask for Fire Volunteer arrive here with a sound.',
            ),
            findsOneWidget,
          );
        }
        await done(tester);
      });

      testWidgets('notifications are not allowed: says so, and opens the '
          "phone's Settings when it asks nobody any more", (tester) async {
        shown = false;
        await open(tester, coordinator: coordinator);
        expect(find.text('Alerts are off on this phone'), findsOneWidget);
        expect(find.textContaining('with a sound'), findsNothing);
        await tester.tap(find.text('Turn on'));
        await settle(tester);
        expect(opened, [
          {'channel': 'alert_fire_v2'},
        ]);

        // Allowed there, the row is gone when the list is read again.
        shown = true;
        await tester.pump(const Duration(seconds: 10));
        await settle(tester);
        expect(row, findsNothing);
        await done(tester);
      });

      testWidgets('allowed when asked: no Settings', (tester) async {
        shown = false;
        PhoneAlerts.question = () async => shown = true;
        await open(tester, coordinator: coordinator);
        await tester.tap(find.text('Turn on'));
        await settle(tester);
        expect(opened, isEmpty);
        expect(row, findsNothing);
        await done(tester);
      });

      testWidgets("RepLiT's own switch is off: one tap turns it on", (
        tester,
      ) async {
        SharedPreferences.setMockInitialValues({'push_enabled': false});
        PhoneAlerts.question = () async {};
        signIn();
        await open(tester, coordinator: coordinator);
        expect(find.text('Alerts are off on this phone'), findsOneWidget);
        expect(told, isEmpty);
        await tester.tap(find.text('Turn on'));
        await settle(tester);
        expect(row, findsNothing);
        expect(told.single['fcm_token'], 'tok');
        await done(tester);
      });

      for (final (said, title, what) in [
        ('dnd', 'Do not disturb is on', 'dnd'),
        ('silent', 'The sound is off on this phone', 'silent'),
        ('channel', 'The sound is off on this phone', 'channel'),
      ]) {
        testWidgets('$said: it comes without a sound', (tester) async {
          quiet = said;
          await open(tester, coordinator: coordinator);
          expect(find.text(title), findsOneWidget);
          expect(
            find.text('New incidents arrive without a sound.'),
            findsOneWidget,
          );
          expect(
            tester
                .widget<InlineAlert>(
                  find.descendant(of: row, matching: find.byType(InlineAlert)),
                )
                .tone,
            AlertTone.warning,
          );
          await tester.tap(find.text('Open settings'));
          await settle(tester);
          expect(opened.single['what'], what);
          await done(tester);
        });
      }

      testWidgets('its own alerts are looked at, whatever the agency', (
        tester,
      ) async {
        for (final (agency, channel) in [
          ('bfp', 'alert_fire_v2'),
          ('police', 'alert_police_v2'),
          ('medical', 'alert_medical_v2'),
          ('barangay', 'alert_barangay_v2'),
        ]) {
          lookedAt.clear();
          await open(tester, coordinator: coordinator, agency: agency);
          expect(lookedAt.toSet(), {channel}, reason: agency);
          await done(tester);
        }
      });

      for (final language in AppLanguage.values) {
        testWidgets('fits a narrow phone, ${language.name}', (tester) async {
          LanguageChoice.current.value = language;
          for (final trouble in AlertTrouble.values) {
            shown = trouble != AlertTrouble.blocked;
            quiet = switch (trouble) {
              AlertTrouble.doNotDisturb => 'dnd',
              AlertTrouble.silent => 'silent',
              _ => null,
            };
            await open(
              tester,
              coordinator: coordinator,
              size: const Size(360, 690),
            );
            expect(tester.takeException(), isNull);
            await done(tester);
          }
        });
      }
    });
  }

  group('the server knows', () {
    testWidgets('whether this phone shows its alerts, and when that changed', (
      tester,
    ) async {
      signIn();
      shown = false;
      await PhoneAlerts.look(agency: 'bfp');
      await tester.pump();
      expect(told.single['alerts_on'], false);

      // The same again says nothing new.
      await PhoneAlerts.look();
      await tester.pump();
      expect(told, hasLength(1));
    });

    testWidgets('of a phone that could not be registered at first', (
      tester,
    ) async {
      signIn();
      refusals = 1;
      await PhoneAlerts.look();
      await tester.pump();
      expect(told, isEmpty);

      // Not with every look: once in half a minute is enough.
      await PhoneAlerts.look();
      await tester.pump();
      expect(told, isEmpty);
      PushService.instance.forgetTryForTest();
      await PhoneAlerts.look();
      await tester.pump();
      expect(told.single['alerts_on'], true);
    });

    testWidgets('nothing of a phone whose owner wants no alerts', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'push_enabled': false});
      signIn();
      await PhoneAlerts.look();
      await tester.pump();
      expect(told, isEmpty);
      expect(PhoneAlerts.trouble.value, AlertTrouble.off);
    });
  });

  testWidgets('a phone without Google Play services: it rings only while '
      'RepLiT is open', (tester) async {
    signIn();
    PushService.instance.configureForTest(
      api: api(),
      token: () async => throw FirebaseException(
        plugin: 'firebase_messaging',
        message: 'java.io.IOException: MISSING_INSTANCEID_SERVICE',
      ),
    );
    await PhoneAlerts.look();
    await tester.pump();
    await open(tester);
    expect(find.text('This phone cannot get alerts'), findsOneWidget);
    expect(find.text('It rings only while RepLiT is open.'), findsOneWidget);
    expect(find.text('Turn on'), findsNothing);
    expect(told, isEmpty);
    await done(tester);
    InboxWatcher.instance.stop();
    await tester.pump(const Duration(seconds: 30));
  });
}
