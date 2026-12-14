import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/web_only.dart';
import 'package:replit/location/closed_alerts.dart';
import 'package:replit/location/location_beacon.dart';
import 'package:replit/store_build.dart';
import 'package:replit/theme.dart';
import 'package:replit/updates/app_updates.dart';
import 'package:replit/updates/play_updates.dart';
import 'package:replit/updates/update_banner.dart';
import 'package:replit/updates/update_nudge.dart';

/// v1.12.67 (14 Dec 2026): fire alerts with the app closed again, staff in
/// Google Play's copy, and updates through Google Play.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    StoreBuild.playOverride = null;
    ClosedAlerts.availableOverride = null;
    ClosedAlerts.checkOverride = null;
    ClosedAlerts.requestOverride = null;
    ClosedAlerts.requestAlwaysOverride = null;
    ClosedAlerts.settingsOverride = null;
    ClosedAlerts.syncOverride = null;
    LocationBeacon.schedulerOverride = null;
    AppUpdates.supportedOverride = null;
    AppUpdates.checkOverride = null;
    PlayUpdates.checkOverride = null;
    PlayUpdates.updateOverride = null;
    UpdateNudge.reset();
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

  group('both copies declare what Google Play approves', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();

    test('location "All the time", for fire alerts with the app closed', () {
      expect(
        manifest,
        contains('"android.permission.ACCESS_BACKGROUND_LOCATION"'),
      );
    });

    test('the responders\' location foreground service', () {
      expect(
        manifest,
        contains('"android.permission.FOREGROUND_SERVICE_LOCATION"'),
      );
      expect(manifest, isNot(contains('foregroundLocationPermission')));
      expect(gradle, isNot(contains('NO_FOREGROUND_LOCATION_ON_PLAY')));
    });

    test('Play\'s copy still has no permission to install apps', () {
      expect(gradle, contains('UPDATED_BY_GOOGLE_PLAY'));
    });
  });

  test('Google Play\'s copy opens everyone but an Admin, like the APK', () {
    for (final play in [true, false]) {
      StoreBuild.playOverride = play;
      for (final role in ['general_user', 'sub_admin', 'response_team']) {
        expect(
          WebOnly.account({'role': role}),
          isFalse,
          reason: '$role, play: $play',
        );
      }
      expect(WebOnly.account({'role': 'admin'}), isTrue);
    }
  });

  group('fire alerts with the app closed', () {
    late List<String> asked;
    late LocationPermission permission;

    setUp(() {
      asked = [];
      permission = LocationPermission.whileInUse;
      ClosedAlerts.availableOverride = true;
      ClosedAlerts.checkOverride = () async => permission;
      ClosedAlerts.requestOverride = () async {
        asked.add('request');
        permission = LocationPermission.whileInUse;
        return permission;
      };
      // v1.12.68: "All the time" is a question of its own.
      ClosedAlerts.requestAlwaysOverride = () async {
        asked.add('always');
        permission = LocationPermission.always;
        return permission;
      };
      LocationBeacon.schedulerOverride = const _Scheduler();
      ClosedAlerts.syncOverride = () async => asked.add('sync');
    });

    final notice = find.byKey(const ValueKey('closed-alerts-notice'));

    testWidgets('RepLiT\'s notice first, in Google Play\'s words', (
      tester,
    ) async {
      final context = await screen(tester);
      final result = ClosedAlerts.ask(context);
      await tester.pumpAndSettle();
      expect(notice, findsOneWidget);
      expect(
        find.textContaining(
          'RepLiT collects location data to enable fire alerts near you',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('even when the app is closed or not in use'),
        findsOneWidget,
      );
      expect(find.textContaining('never for ads'), findsOneWidget);
      // Android is asked nothing until the resident answers.
      expect(asked, isEmpty);

      await tester.tap(find.text('Allow'));
      await tester.pumpAndSettle();
      expect(await result, isTrue);
      // Android's question, then the closed-app reports scheduled. Since
      // v1.12.68 that question is "All the time" alone (v1_12_68_test).
      expect(asked, ['always', 'sync']);
    });

    testWidgets('Not now asks Android nothing', (tester) async {
      final context = await screen(tester);
      final result = ClosedAlerts.ask(context);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(await result, isFalse);
      expect(asked, isEmpty);
    });

    testWidgets('the map offers it once, in normal use', (tester) async {
      final context = await screen(tester);
      unawaited(ClosedAlerts.offerOnce(context));
      await tester.pumpAndSettle();
      expect(notice, findsOneWidget);
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();

      // Not again on its own: Profile is where to turn it on after "Not now".
      unawaited(ClosedAlerts.offerOnce(context));
      await tester.pumpAndSettle();
      expect(notice, findsNothing);
    });

    for (final other in [
      LocationPermission.denied,
      LocationPermission.always,
    ]) {
      testWidgets('no offer with location ${other.name}', (tester) async {
        permission = other;
        final context = await screen(tester);
        unawaited(ClosedAlerts.offerOnce(context));
        await tester.pumpAndSettle();
        expect(notice, findsNothing);
      });
    }

    test('Profile and the map both lead to it', () {
      final profile = File(
        'lib/screens/profile_screen.dart',
      ).readAsStringSync();
      expect(profile, contains('ClosedAlerts.ask(context)'));
      expect(profile, contains("t('Fire alerts with the app closed')"));
      final map = File('lib/screens/map_screen.dart').readAsStringSync();
      expect(map, contains('ClosedAlerts.offerOnce(context)'));
    });
  });

  group('Google Play\'s copy asks Google Play for updates', () {
    late int playUpdates;

    setUp(() {
      StoreBuild.playOverride = true;
      AppUpdates.supportedOverride = true;
      playUpdates = 0;
      PlayUpdates.updateOverride = () async {
        playUpdates++;
        return true;
      };
      // GitHub's releases are the APK page's: never asked here.
      AppUpdates.checkOverride = () async => throw StateError('GitHub asked');
    });

    Future<void> home(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(
            body: SafeArea(child: Column(children: [UpdateBanner()])),
          ),
        ),
      );
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('the banner once Play has it; UPDATE opens Play', (
      tester,
    ) async {
      PlayUpdates.checkOverride = () async =>
          const UpdateAvailable(AvailableRelease.fromPlay(95));
      await home(tester);
      await UpdateNudge.start();
      await settle(tester);
      expect(find.text("There's a new update!"), findsOneWidget);
      expect(
        find.text('A newer version is ready on Google Play.'),
        findsOneWidget,
      );
      await tester.tap(find.text('UPDATE'));
      await tester.pump();
      expect(playUpdates, 1);
    });

    testWidgets('nothing while Play has nothing newer', (tester) async {
      PlayUpdates.checkOverride = () async => const UpToDate();
      await home(tester);
      await UpdateNudge.start();
      await settle(tester);
      expect(find.text("There's a new update!"), findsNothing);
    });

    testWidgets('× keeps that build away', (tester) async {
      PlayUpdates.checkOverride = () async =>
          const UpdateAvailable(AvailableRelease.fromPlay(95));
      await home(tester);
      await UpdateNudge.start();
      await settle(tester);
      await tester.tap(find.byTooltip('Close'));
      await settle(tester);
      await UpdateNudge.start();
      await settle(tester);
      expect(find.text("There's a new update!"), findsNothing);
      // A newer one comes back.
      PlayUpdates.checkOverride = () async =>
          const UpdateAvailable(AvailableRelease.fromPlay(96));
      await UpdateNudge.start();
      await settle(tester);
      expect(find.text("There's a new update!"), findsOneWidget);
    });

    testWidgets('Check for updates asks Play, and Update opens Play', (
      tester,
    ) async {
      PlayUpdates.checkOverride = () async =>
          const UpdateAvailable(AvailableRelease.fromPlay(95));
      final context = await screen(tester);
      unawaited(showUpdateSheet(context));
      await tester.pumpAndSettle();
      expect(
        find.text('A newer version of RepLiT is ready on Google Play.'),
        findsOneWidget,
      );
      await tester.tap(find.text('UPDATE'));
      await tester.pump();
      expect(playUpdates, 1);
    });

    testWidgets('a copy Play did not install is told, with Play\'s page', (
      tester,
    ) async {
      PlayUpdates.checkOverride = () async => const UpdateCheckFailed('PLAY');
      final context = await screen(tester);
      unawaited(showUpdateSheet(context));
      await tester.pumpAndSettle();
      expect(
        find.text("Couldn't reach Google Play. Try again in a little while."),
        findsOneWidget,
      );
      expect(find.text('OPEN GOOGLE PLAY'), findsOneWidget);
    });
  });

  group('the APK page\'s copy moves to Google Play', () {
    AvailableRelease release({Object? switchToPlay}) =>
        AvailableRelease.fromManifest({
          'version': '1.12.68',
          'build': 100,
          'tag': 'android-v1.12.68',
          'apk': 'RepLiT-1.12.68.apk',
          'size': 75 * 1024 * 1024,
          'sha256': 'ab' * 32,
          'notes': "What's new\n- Bug fixes and improvements.\n",
          'switch_to_play': ?switchToPlay,
        })!;

    setUp(() {
      StoreBuild.playOverride = false;
      AppUpdates.supportedOverride = true;
    });

    test('only when the release says Google Play is ready', () {
      expect(release().switchToPlay, isFalse);
      expect(release(switchToPlay: false).switchToPlay, isFalse);
      expect(release(switchToPlay: 'yes').switchToPlay, isFalse);
      expect(release(switchToPlay: true).switchToPlay, isTrue);
    });

    testWidgets('the sheet explains the switch and keeps the APK', (
      tester,
    ) async {
      AppUpdates.checkOverride = () async =>
          UpdateAvailable(release(switchToPlay: true));
      final context = await screen(tester);
      unawaited(showUpdateSheet(context));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('switch-to-play')), findsOneWidget);
      expect(find.text('RepLiT is now on Google Play'), findsOneWidget);
      expect(
        find.textContaining('tap Uninstall, then Install'),
        findsOneWidget,
      );
      expect(find.textContaining('same email and password'), findsOneWidget);
      expect(find.text('OPEN GOOGLE PLAY'), findsOneWidget);
      // A phone without Google Play still updates.
      expect(find.text('UPDATE WITHOUT GOOGLE PLAY'), findsOneWidget);
      // The notes, in general words.
      expect(
        find.textContaining('Bug fixes and improvements.'),
        findsOneWidget,
      );
    });

    testWidgets('until then, the APK update as before', (tester) async {
      AppUpdates.checkOverride = () async => UpdateAvailable(release());
      final context = await screen(tester);
      unawaited(showUpdateSheet(context));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('switch-to-play')), findsNothing);
      expect(find.text('DOWNLOAD AND INSTALL'), findsOneWidget);
    });

    test('CI writes the switch from the PLAY_SWITCH variable', () {
      final workflow = File(
        '.github/workflows/android-release.yml',
      ).readAsStringSync();
      expect(workflow, contains("vars.PLAY_SWITCH == 'true'"));
      expect(workflow, contains(r'switch_to_play: $switch_to_play'));
    });
  });

  test('update notes in general words by default', () {
    final script = File('.github/scripts/release_notes.py').readAsStringSync();
    expect(script, contains('["Bug fixes and improvements."]'));
  });
}

/// Stands in for WorkManager.
class _Scheduler extends BeaconScheduler {
  const _Scheduler();

  @override
  Future<void> initialize() async {}

  @override
  Future<void> schedule(String name, Duration every) async {}

  @override
  Future<void> cancel(String name) async {}
}
