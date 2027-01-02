import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:replit/api/report_queue.dart';
import 'package:replit/store_build.dart';
import 'package:replit/theme.dart';
import 'package:replit/updates/app_updates.dart';
import 'package:replit/updates/play_updates.dart';

/// "Check for updates", Android only (the 5 November issue list, 2.4).
///
/// The file of the old download page found, downloaded and installed the next
/// one by itself until v2.0.17. Since v2.0.18 RepLiT comes from Google Play only
/// (2 January 2027: "end it ... because we are in google play now!"): Google
/// Play's copy asks Google Play, and any other Android copy says that it is
/// outdated, with the way there.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> opened;

  setUp(() {
    opened = [];
    const links = MethodChannel('plugins.flutter.io/url_launcher');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(links, (call) async {
      if (call.method == 'launch') {
        opened.add((call.arguments as Map)['url'] as String);
      }
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(links, null));
  });

  tearDown(() {
    StoreBuild.playOverride = null;
    PlayUpdates.checkOverride = null;
    PlayUpdates.updateOverride = null;
    AppUpdates.supportedOverride = null;
    AppUpdates.checkOverride = null;
    AppUpdates.clientOverride = null;
    AppUpdates.installedVersionOverride = null;
    ReportQueue.instance.pending.value = const [];
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showUpdateSheet(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  group("Google Play's copy", () {
    setUp(() => StoreBuild.playOverride = true);

    testWidgets('up to date says so', (tester) async {
      PlayUpdates.checkOverride = () async => const UpToDate();
      await open(tester);
      expect(find.text('CHECK FOR UPDATES'), findsOneWidget);
      expect(find.text('You have the latest version.'), findsOneWidget);
      expect(find.byKey(const ValueKey('switch-to-play')), findsNothing);
    });

    testWidgets('a newer one: Update opens Play\'s own update screen', (
      tester,
    ) async {
      var updates = 0;
      PlayUpdates.checkOverride = () async =>
          const UpdateAvailable(AvailableRelease.fromPlay(118));
      PlayUpdates.updateOverride = () async {
        updates++;
        return true;
      };
      await open(tester);
      expect(
        find.text('A newer version of RepLiT is ready on Google Play.'),
        findsOneWidget,
      );
      await tester.tap(find.text('UPDATE'));
      await tester.pump();
      expect(updates, 1);
    });

    testWidgets('no answer explains itself and can be tried again', (
      tester,
    ) async {
      var calls = 0;
      PlayUpdates.checkOverride = () async {
        calls++;
        return calls == 1 ? const UpdateCheckFailed() : const UpToDate();
      };
      await open(tester);
      expect(
        find.text("Couldn't reach Google Play. Try again in a little while."),
        findsOneWidget,
      );
      expect(find.text('OPEN GOOGLE PLAY'), findsOneWidget);

      await tester.tap(find.text('TRY AGAIN'));
      await tester.pump();
      await tester.pump();
      expect(find.text('You have the latest version.'), findsOneWidget);
    });
  });

  group('any other Android copy', () {
    const waits =
        'A report saved on this phone is not sent yet. Uninstalling RepLiT '
        'now would delete it.';

    setUp(() {
      StoreBuild.playOverride = false;
      // It has nobody to ask: no file is published any more.
      PlayUpdates.checkOverride = () async => fail('it asked Google Play');
      AppUpdates.checkOverride = () async => fail('it asked GitHub');
    });

    testWidgets('is outdated: three steps, and the way to Google Play', (
      tester,
    ) async {
      await open(tester);
      expect(find.byKey(const ValueKey('switch-to-play')), findsOneWidget);
      expect(find.text('This RepLiT is outdated'), findsOneWidget);
      expect(
        find.text(
          'The new one is on Google Play. Your account and reports stay.',
        ),
        findsOneWidget,
      );
      expect(find.text('Tap Open Google Play.'), findsOneWidget);
      expect(
        find.text("On RepLiT's page, tap Uninstall, then Install."),
        findsOneWidget,
      );
      expect(
        find.text('Open RepLiT and sign in with the same email and password.'),
        findsOneWidget,
      );
      // Nothing to download, and nothing that Google Play does not know.
      expect(find.textContaining('WITHOUT GOOGLE PLAY'), findsNothing);
      expect(find.textContaining('DOWNLOAD'), findsNothing);
      expect(find.text(waits), findsNothing);

      await tester.tap(find.text('OPEN GOOGLE PLAY'));
      await tester.pump();
      expect(opened, ['market://details?id=com.m2stz.replit']);
    });

    testWidgets('warns while a saved report would be deleted with it', (
      tester,
    ) async {
      ReportQueue.instance.pending.value = [
        QueuedReport(
          id: '1',
          lat: 14.5378,
          lng: 121.0014,
          agencies: const ['fire_volunteer'],
          notes: '',
          queuedAt: DateTime(2027, 1, 2, 16),
          photoPath: '',
        ),
      ];
      await open(tester);
      expect(find.text(waits), findsOneWidget);
      // It is sent while the sheet is open.
      ReportQueue.instance.pending.value = const [];
      await tester.pump();
      expect(find.text(waits), findsNothing);
      expect(find.text('This RepLiT is outdated'), findsOneWidget);
    });
  });

  // Its store cannot be asked: it is installed by hand (docs/ios-sideload.md),
  // and only told that a newer version is out (8 November).
  group('an iPhone reads which version is out', () {
    late List<Uri> fetched;

    void serve(Object? latest, {int status = 200}) {
      AppUpdates.clientOverride = () => MockClient((request) async {
        fetched.add(request.url);
        return http.Response(jsonEncode(latest), status);
      });
    }

    setUp(() {
      fetched = [];
      AppUpdates.installedVersionOverride = '2.0.17';
    });

    test('a newer one', () async {
      serve({'version': '2.0.18', 'build': 118});
      final found = await AppUpdates.check();
      expect((found as UpdateAvailable).release.version, '2.0.18');
      expect(found.release.fromPlay, isFalse);
      expect(
        fetched.single.toString(),
        'https://github.com/M2STZ-Crew/replit-android/releases/latest/'
        'download/latest.json',
      );
    });

    // The version decides, as it is all that shows: an iPhone's build numbers
    // count apart from Android's.
    test('the same one, or an older one, is up to date', () async {
      serve({'version': '2.0.17', 'build': 400});
      expect(await AppUpdates.check(), isA<UpToDate>());
      serve({'version': '2.0.9'});
      expect(await AppUpdates.check(), isA<UpToDate>());
    });

    test('none published yet is up to date', () async {
      serve(null, status: 404);
      expect(await AppUpdates.check(), isA<UpToDate>());
    });

    test('what is not a release, or no connection, is no answer', () async {
      for (final odd in [
        const <String, Object?>{},
        {'version': 2},
        {'version': ''},
        {'version': 'soon'},
        'not a manifest',
        null,
      ]) {
        serve(odd);
        expect(
          await AppUpdates.check(),
          isA<UpdateCheckFailed>(),
          reason: '$odd',
        );
      }
      serve({'version': '2.0.18'}, status: 503);
      expect(await AppUpdates.check(), isA<UpdateCheckFailed>());
      AppUpdates.clientOverride = () =>
          MockClient((_) async => http.Response('<html>', 200));
      expect(await AppUpdates.check(), isA<UpdateCheckFailed>());
      AppUpdates.clientOverride = () =>
          MockClient((_) async => throw http.ClientException('offline'));
      expect(await AppUpdates.check(), isA<UpdateCheckFailed>());
    });
  });

  test('which phone is which', () {
    // flutter test runs as Android unless told otherwise.
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(AppUpdates.supported, isFalse);
    expect(AppUpdates.canTell, isTrue);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(AppUpdates.supported, isTrue);
    expect(AppUpdates.canTell, isFalse);
    debugDefaultTargetPlatformOverride = null;
  });
}
