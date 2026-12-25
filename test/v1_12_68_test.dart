import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/location/closed_alerts.dart';
import 'package:replit/location/location_beacon.dart';
import 'package:replit/theme.dart';

/// v1.12.68 (14 Dec 2026): "Allow" on RepLiT's notice opens Android's
/// "Allow all the time" page, and the app sends its location as it opens.
///
/// Found filming Google Play's video: Android's log said "For SDK 30+ apps
/// requesting android.permission-group.LOCATION, background permissions must
/// be requested alone after foreground permissions are already granted".
/// geolocator asked for "All the time" together with the location RepLiT
/// already had, so Android 11 and later showed nothing.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    ClosedAlerts.availableOverride = null;
    ClosedAlerts.checkOverride = null;
    ClosedAlerts.requestOverride = null;
    ClosedAlerts.requestAlwaysOverride = null;
    ClosedAlerts.settingsOverride = null;
    ClosedAlerts.syncOverride = null;
    LocationBeacon.stopOpen();
  });

  /// An empty screen, and its context for opening things over it.
  Future<BuildContext> screen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Builder(
            builder: (c) {
              context = c;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );
    return context;
  }

  group('"All the time" is asked on its own', () {
    late List<String> asked;
    late LocationPermission permission;

    setUp(() {
      asked = [];
      ClosedAlerts.availableOverride = true;
      ClosedAlerts.checkOverride = () async => permission;
      // Android's first question never gives more than "while in use".
      ClosedAlerts.requestOverride = () async {
        asked.add('while in use');
        permission = LocationPermission.whileInUse;
        return permission;
      };
      ClosedAlerts.requestAlwaysOverride = () async {
        asked.add('all the time');
        permission = LocationPermission.always;
        return permission;
      };
      ClosedAlerts.settingsOverride = () async => asked.add('settings');
      ClosedAlerts.syncOverride = () async => asked.add('sync');
    });

    Future<bool> allow(WidgetTester tester) async {
      final context = await screen(tester);
      final result = ClosedAlerts.ask(context);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Allow'));
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('allowed while in use: only "All the time" is asked', (
      tester,
    ) async {
      permission = LocationPermission.whileInUse;
      expect(await allow(tester), isTrue);
      expect(asked, ['all the time', 'sync']);
    });

    testWidgets('no location yet: while in use first, then "All the time"', (
      tester,
    ) async {
      permission = LocationPermission.denied;
      expect(await allow(tester), isTrue);
      expect(asked, ['while in use', 'all the time', 'sync']);
    });

    testWidgets('location turned off for RepLiT: Settings, nothing asked', (
      tester,
    ) async {
      permission = LocationPermission.deniedForever;
      expect(await allow(tester), isFalse);
      expect(asked, ['settings', 'sync']);
    });

    testWidgets('kept at while in use on Android\'s page: not on', (
      tester,
    ) async {
      permission = LocationPermission.whileInUse;
      ClosedAlerts.requestAlwaysOverride = () async {
        asked.add('all the time');
        return LocationPermission.whileInUse;
      };
      expect(await allow(tester), isFalse);
      expect(asked, ['all the time', 'sync']);
    });

    test('through permission_handler, which asks for it alone', () {
      final source = File('lib/location/closed_alerts.dart').readAsStringSync();
      // Through PhoneQuestion since v2.0.8, so that it waits its turn.
      expect(
        source,
        matches(
          RegExp(
            r'PhoneQuestion\.ask\(\s*ph\.Permission\.locationAlways\.request,',
          ),
        ),
      );
      // geolocator's own question bundles it with the location RepLiT
      // already has; it is asked only for "while in use" now.
      final ask = source.substring(
        source.indexOf('static Future<bool> ask('),
        source.indexOf('static Future<void> offerOnce('),
      );
      expect('_request()'.allMatches(ask).length, 1);
      expect(ask, contains('_requestAlways()'));
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('permission_handler:'));
    });
  });

  group('the app sends its location as it opens', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);

    testWidgets('at once when none went in the last 2 minutes', (tester) async {
      var sent = 0;
      LocationBeacon.startOpen(() async => sent++);
      await tester.pump();
      expect(sent, 1);
      LocationBeacon.stopOpen();
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('not again when one just went; the 5-minute beat goes on', (
      tester,
    ) async {
      await LocationBeacon.markSent(
        DateTime.now().subtract(const Duration(seconds: 30)),
      );
      var sent = 0;
      LocationBeacon.startOpen(() async => sent++);
      await tester.pump();
      expect(sent, 0);
      await tester.pump(LocationBeacon.openInterval);
      expect(sent, 1);
      LocationBeacon.stopOpen();
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('a failed report is tried again by the beat', (tester) async {
      var tries = 0;
      LocationBeacon.startOpen(() async {
        tries++;
        throw StateError('offline');
      });
      await tester.pump();
      expect(tries, 1);
      await tester.pump(LocationBeacon.openInterval);
      expect(tries, 2);
      LocationBeacon.stopOpen();
      debugDefaultTargetPlatformOverride = null;
    });

    test('every return to the front starts it again', () {
      final main = File('lib/main.dart').readAsStringSync();
      final resumed = main.substring(
        main.indexOf('void didChangeAppLifecycleState('),
      );
      expect(resumed, contains('_keepLocationFresh();'));
      expect(main, contains('LocationBeacon.startOpen('));
    });
  });
}
