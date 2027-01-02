import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/push_service.dart';
import 'package:replit/api/report_queue.dart';
import 'package:replit/store_build.dart';
import 'package:replit/theme.dart';
import 'package:replit/updates/app_updates.dart';
import 'package:replit/updates/play_updates.dart';
import 'package:replit/updates/update_banner.dart';
import 'package:replit/updates/update_nudge.dart';

/// "There's a new update!" (WHAT'S NEXT, 1.1) on the home screens. The app
/// looks every time it opens, and on coming back to the front at most every
/// 15 minutes; the banner stays until UPDATE or ×.
///
/// 8 November, "why there's no banner in the home screen?": it looked at
/// most every six hours, counting a look that found nothing, and showed a
/// pop-up for ten seconds, so a release out an hour after a look went unseen
/// for hours. And an iPhone never looked.
///
/// Since v2.0.18 only Google Play's copy and an iPhone look. Any other Android
/// copy is the file of the old download page, which nothing updates any more:
/// it says that it is outdated.
void main() {
  late int looks;
  late UpdateCheck answer;
  var clock = DateTime(2026, 11, 8, 9);

  /// What Google Play has, by its build number.
  AvailableRelease release(int build) => AvailableRelease.fromPlay(build);

  /// What an iPhone finds, by its version.
  AvailableRelease version(String version) =>
      AvailableRelease(version: version);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UpdateNudge.reset();
    clock = DateTime(2026, 11, 8, 9);
    UpdateNudge.now = () => clock;
    looks = 0;
    answer = UpdateAvailable(release(53));
    StoreBuild.playOverride = true;
    Future<UpdateCheck> look() async {
      looks++;
      return answer;
    }

    PlayUpdates.checkOverride = look;
    AppUpdates.checkOverride = look;
  });

  tearDown(() {
    UpdateNudge.reset();
    ReportQueue.instance.pending.value = const [];
    StoreBuild.playOverride = null;
    StoreBuild.outdatedOverride = null;
    PlayUpdates.checkOverride = null;
    PlayUpdates.updateOverride = null;
    AppUpdates.checkOverride = null;
  });

  /// A home screen with the banner at its top.
  Future<void> home(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        navigatorKey: PushService.navigatorKey,
        home: const Scaffold(
          body: SafeArea(
            child: Column(children: [UpdateBanner(), Text('Home')]),
          ),
        ),
      ),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> look(WidgetTester tester, Future<void> Function() how) async {
    await how();
    await settle(tester);
  }

  final banner = find.text("There's a new update!");

  test('versions compare number by number', () {
    expect(isNewerVersion('1.12.31', than: '1.12.30'), isTrue);
    expect(isNewerVersion('1.12.30', than: '1.12.31'), isFalse);
    expect(isNewerVersion('1.12.31', than: '1.12.31'), isFalse);
    expect(isNewerVersion('1.13.0', than: '1.12.99'), isTrue);
    expect(isNewerVersion('1.12.100', than: '1.12.99'), isTrue);
    expect(isNewerVersion('2.0', than: '1.99.99'), isTrue);
    // Version 2, the new design, follows 1.12.71 (24 Dec 2026).
    expect(isNewerVersion('2.0.2', than: '1.12.71'), isTrue);
    expect(isNewerVersion('1.12.71', than: '2.0.2'), isFalse);
    expect(isNewerVersion('1.12.31+60', than: '1.12.31'), isFalse);
    expect(isNewerVersion('1.12.31', than: ''), isFalse);
    expect(isNewerVersion('soon', than: '1.12.30'), isFalse);
  });

  testWidgets('a newer release: the banner, with UPDATE, and it stays', (
    tester,
  ) async {
    await home(tester);
    await look(tester, UpdateNudge.start);
    expect(banner, findsOneWidget);
    expect(
      find.text('A newer version is ready on Google Play.'),
      findsOneWidget,
    );
    expect(find.text('UPDATE'), findsOneWidget);
    expect(
      tester.getTopLeft(banner).dy,
      lessThan(tester.getTopLeft(find.text('Home')).dy),
    );
    await tester.pump(const Duration(minutes: 5));
    expect(banner, findsOneWidget, reason: 'no pop-up that times out');
  });

  testWidgets('UPDATE, or a tap on the banner, opens Play\'s update screen', (
    tester,
  ) async {
    var updates = 0;
    PlayUpdates.updateOverride = () async {
      updates++;
      return true;
    };
    await home(tester);
    await look(tester, UpdateNudge.start);
    await tester.tap(find.text('UPDATE'));
    await settle(tester);
    expect(updates, 1);
    await tester.tap(banner);
    await settle(tester);
    expect(updates, 2);
    expect(find.byType(UpdateSheet), findsNothing);
  });

  testWidgets('up to date: nothing above the home screen', (tester) async {
    answer = const UpToDate();
    await home(tester);
    await look(tester, UpdateNudge.start);
    expect(banner, findsNothing);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('it looks every time the app opens, and on coming back at '
      'most every 15 minutes', (tester) async {
    answer = const UpToDate();
    await home(tester);
    await look(tester, UpdateNudge.start);
    await look(tester, UpdateNudge.start);
    expect(looks, 2);
    clock = clock.add(const Duration(minutes: 14));
    await look(tester, UpdateNudge.maybeCheck);
    expect(looks, 2);
    clock = clock.add(const Duration(minutes: 1));
    await look(tester, UpdateNudge.maybeCheck);
    expect(looks, 3);
  });

  testWidgets('a release out after a look that found nothing shows 15 '
      'minutes on, not six hours', (tester) async {
    answer = const UpToDate();
    await home(tester);
    await look(tester, UpdateNudge.start);
    expect(banner, findsNothing);
    answer = UpdateAvailable(release(53));
    clock = clock.add(UpdateNudge.every);
    await look(tester, UpdateNudge.maybeCheck);
    expect(banner, findsOneWidget);
  });

  testWidgets('no answer: the banner stays, and the next look tries again', (
    tester,
  ) async {
    await home(tester);
    await look(tester, UpdateNudge.start);
    answer = const UpdateCheckFailed();
    clock = clock.add(UpdateNudge.every);
    await look(tester, UpdateNudge.maybeCheck);
    await look(tester, UpdateNudge.maybeCheck);
    expect(looks, 3);
    expect(banner, findsOneWidget);
  });

  testWidgets('installed: the next look finds nothing, and it goes', (
    tester,
  ) async {
    await home(tester);
    await look(tester, UpdateNudge.start);
    answer = const UpToDate();
    await look(tester, UpdateNudge.start);
    expect(banner, findsNothing);
  });

  testWidgets('× keeps it away until a newer release', (tester) async {
    await home(tester);
    await look(tester, UpdateNudge.start);
    await tester.tap(find.byTooltip('Close'));
    await settle(tester);
    expect(banner, findsNothing);

    await look(tester, UpdateNudge.start);
    expect(looks, 2);
    expect(banner, findsNothing);

    answer = UpdateAvailable(release(54));
    await look(tester, UpdateNudge.start);
    expect(banner, findsOneWidget);
  });

  testWidgets(
    'an iPhone is told to install it with Sideloadly, and has only ×',
    (tester) async {
      StoreBuild.playOverride = false;
      answer = UpdateAvailable(version('1.12.31'));
      await home(tester);
      await look(tester, UpdateNudge.start);
      expect(find.text('This RepLiT is outdated'), findsNothing);
      expect(
        find.text(
          'RepLiT 1.12.31 is out. Install it with Sideloadly, as before.',
        ),
        findsOneWidget,
      );
      expect(find.text('UPDATE'), findsNothing);

      await tester.tap(find.byTooltip('Close'));
      await settle(tester);
      await look(tester, UpdateNudge.start);
      expect(banner, findsNothing, reason: 'closed for 1.12.31');

      answer = UpdateAvailable(version('1.12.32'));
      await look(tester, UpdateNudge.start);
      expect(find.textContaining('RepLiT 1.12.32 is out.'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('what is not a phone never looks', (tester) async {
    StoreBuild.playOverride = false;
    await home(tester);
    await look(tester, UpdateNudge.start);
    expect(looks, 0);
    expect(banner, findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  // 2 January 2027: "can you detect if the app is still in apk? ... have a
  // short message that RepLiT app is outdated and there's a button that will
  // lead them to google play, android only".
  group('the file of the old download page', () {
    final outdated = find.text('This RepLiT is outdated');
    late List<String> opened;

    setUp(() {
      StoreBuild.playOverride = false;
      StoreBuild.outdatedOverride = true;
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

    testWidgets('says so above home, and its button opens Google Play', (
      tester,
    ) async {
      await home(tester);
      expect(outdated, findsNothing);
      await look(tester, UpdateNudge.start);
      expect(outdated, findsOneWidget);
      expect(
        find.text(
          'On Google Play, tap Uninstall, then Install. Your account and '
          'reports stay.',
        ),
        findsOneWidget,
      );
      expect(banner, findsNothing);
      expect(
        tester.getTopLeft(outdated).dy,
        lessThan(tester.getTopLeft(find.text('Home')).dy),
      );
      // It knows by itself: nobody is asked, so it says so offline too.
      expect(looks, 0);
      await tester.pump(const Duration(minutes: 5));
      expect(outdated, findsOneWidget);

      await tester.tap(find.text('OPEN GOOGLE PLAY'));
      await settle(tester);
      expect(opened, ['market://details?id=com.m2stz.replit']);
      expect(outdated, findsOneWidget, reason: 'until it is gone');
    });

    testWidgets('× puts it away until RepLiT starts again', (tester) async {
      await home(tester);
      await look(tester, UpdateNudge.start);
      await tester.tap(find.byTooltip('Close'));
      await settle(tester);
      expect(outdated, findsNothing);
      expect(find.text('Home'), findsOneWidget);
      // Back to the front, an hour later: still away.
      clock = clock.add(const Duration(hours: 1));
      await look(tester, UpdateNudge.maybeCheck);
      expect(outdated, findsNothing);
      await look(tester, UpdateNudge.start);
      expect(outdated, findsOneWidget);
    });

    testWidgets('a report it saved goes first', (tester) async {
      await home(tester);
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
      await look(tester, UpdateNudge.start);
      expect(outdated, findsNothing, reason: 'uninstalling would delete it');
      ReportQueue.instance.pending.value = const [];
      await settle(tester);
      expect(outdated, findsOneWidget);
    });

    testWidgets('the crews\' home screens move down for it', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(
            body: UpdateBannerSlot(child: SafeArea(child: Text('QUEUE'))),
          ),
        ),
      );
      await look(tester, UpdateNudge.start);
      expect(
        tester.getBottomLeft(find.byKey(const ValueKey('outdated-copy'))).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.text('QUEUE')).dy),
      );
    });
  });

  test('which copies are outdated', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    // A test run is a debug build, as a developer's own run is: not told.
    expect(kDebugMode, isTrue);
    StoreBuild.playOverride = false;
    expect(StoreBuild.outdated, isFalse);
    // The whole rule stands in one place.
    StoreBuild.outdatedOverride = true;
    expect(StoreBuild.outdated, isTrue);
  });
}
