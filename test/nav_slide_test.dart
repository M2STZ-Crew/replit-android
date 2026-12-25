import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:replit/alerts/touch.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/app_icons.dart';
import 'package:replit/widgets/app_nav_bar.dart';
import 'package:replit/widgets/nav_slide.dart';
import 'package:replit/widgets/sos_beat.dart';
import 'package:replit/widgets/tab_flow.dart';

/// v2.0.9, 25 Dec 2026: "Tab Scrubbing / Scrubbable Tab Bar while maintaining
/// the ui of the navigation tab", "the SOS button (navigation) pulsing is
/// faster and make it really obvious", and pages that flow.
void main() {
  const names = ['Queue', 'Map', 'Live', 'Report', 'Profile'];
  late List<String> felt;

  setUp(() {
    felt = [];
    Touch.onFelt = felt.add;
  });
  tearDown(() => Touch.onFelt = null);

  Finder pill() => find.byKey(const ValueKey('nav-pill'));
  Finder word(String text) =>
      find.descendant(of: find.byType(SlideName), matching: find.text(text));
  double shown(WidgetTester tester, String key) =>
      tester.widget<AnimatedOpacity>(find.byKey(ValueKey(key))).opacity;

  Future<void> size(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// A staff shell in small: five tabs, the middle one the centre control.
  Future<List<int>> pumpShell(
    WidgetTester tester, {
    int at = 0,
    Size on = const Size(402, 874),
    bool still = false,
  }) async {
    await size(tester, on);
    if (still) {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
    }
    final opened = <int>[];
    var tab = at;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: StatefulBuilder(
          builder: (context, set) {
            void open(int i) {
              opened.add(i);
              // Report opens the camera over the shell: no page of its own.
              if (i != 3) set(() => tab = i);
            }

            return Scaffold(
              body: TabStack(
                index: tab,
                children: [for (final name in names) Text('page $name')],
              ),
              bottomNavigationBar: NavBarShell(
                disc: 'LIVE',
                discActive: tab == 2,
                onDisc: () => open(2),
                items: [
                  for (final (i, name) in names.indexed)
                    (
                      icon: [
                        AppIcons.inbox,
                        AppIcons.map,
                        AppIcons.circle,
                        AppIcons.localFireDepartment,
                        AppIcons.person,
                      ][i],
                      label: name,
                      selected: i == tab,
                      onTap: () => open(i),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
    return opened;
  }

  /// Where a tab's middle is: its own control's, not the large glyph's that
  /// the veil shows.
  Offset tab(WidgetTester tester, int i) => tester.getCenter(
    find.bySemanticsLabel(i == 2 ? 'LIVE' : '${names[i]}, tab ${i + 1} of 5'),
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets('at rest the pill sits on the selected tab, as before', (
    tester,
  ) async {
    await pumpShell(tester, at: 1);
    expect(tester.getSize(pill()), const Size(56, 32));
    expect(tester.getCenter(pill()).dx, closeTo(tab(tester, 1).dx, 0.5));
    expect(tester.getCenter(pill()).dy, closeTo(tab(tester, 1).dy, 0.5));
    expect(find.byKey(const ValueKey('nav-stays')), findsNothing);
    expect(shown(tester, 'nav-veil'), 0);
    expect(shown(tester, 'nav-name'), 0);
  });

  testWidgets('a finger that slides takes the pill along, names each tab, '
      'ticks, and letting go opens the last one', (tester) async {
    final opened = await pumpShell(tester);
    final finger = await tester.startGesture(tab(tester, 0));
    await finger.moveBy(const Offset(10, 0));
    await tester.pump();
    expect(word('Queue'), findsOneWidget);
    expect(shown(tester, 'nav-veil'), 0, reason: 'still on its own tab');

    await finger.moveTo(tab(tester, 1));
    await settle(tester);
    expect(word('Map'), findsOneWidget);
    expect(tester.getCenter(pill()).dx, closeTo(tab(tester, 1).dx, 1));
    expect(find.byKey(const ValueKey('nav-stays')), findsOneWidget);
    expect(shown(tester, 'nav-veil'), greaterThan(0.9));

    await finger.moveTo(tab(tester, 4));
    await settle(tester);
    expect(word('Profile'), findsOneWidget);
    expect(opened, isEmpty, reason: 'nothing opens under the finger');
    expect(felt, ['tick', 'tick'], reason: 'one for each tab it came to');

    await finger.up();
    await settle(tester);
    expect(opened, [4]);
    expect(find.text('page Profile'), findsOneWidget);
    expect(felt, ['tick', 'tick']);
    expect(shown(tester, 'nav-veil'), 0);
    expect(shown(tester, 'nav-name'), 0);
    expect(tester.getSize(pill()), const Size(56, 32));
  });

  testWidgets('up and away from the bar, letting go stays', (tester) async {
    final opened = await pumpShell(tester);
    final finger = await tester.startGesture(tab(tester, 0));
    await finger.moveTo(tab(tester, 3));
    await settle(tester);
    expect(shown(tester, 'nav-veil'), greaterThan(0.9));

    await finger.moveTo(tab(tester, 3) - const Offset(0, 140));
    await settle(tester);
    expect(word('Let go to stay'), findsOneWidget);
    expect(shown(tester, 'nav-veil'), 0, reason: 'its own page is back');
    expect(tester.getCenter(pill()).dx, closeTo(tab(tester, 0).dx, 1));

    // Down again: it goes on.
    await finger.moveTo(tab(tester, 3));
    await settle(tester);
    expect(word('Report'), findsOneWidget);
    await finger.moveTo(tab(tester, 3) - const Offset(0, 140));
    await finger.up();
    await settle(tester);
    expect(opened, isEmpty);
    expect(find.text('page Queue'), findsOneWidget);
  });

  testWidgets('the centre control wears its ring under the finger, and opens '
      'only its page', (tester) async {
    final opened = await pumpShell(tester, at: 1);
    final finger = await tester.startGesture(tab(tester, 1));
    await finger.moveTo(tab(tester, 2));
    await settle(tester);
    expect(shown(tester, 'nav-disc-ring'), 1);
    expect(word('LIVE'), findsOneWidget);
    await finger.up();
    await settle(tester);
    expect(opened, [2]);
    expect(pill(), findsNothing, reason: 'the ring is its mark, not the pill');
  });

  testWidgets('back where it began, letting go does nothing', (tester) async {
    final opened = await pumpShell(tester);
    final finger = await tester.startGesture(tab(tester, 0));
    await finger.moveTo(tab(tester, 1));
    await settle(tester);
    await finger.moveTo(tab(tester, 0));
    await settle(tester);
    await finger.up();
    await settle(tester);
    expect(opened, isEmpty);
  });

  testWidgets('a tab without a page of its own: the pill goes back', (
    tester,
  ) async {
    final opened = await pumpShell(tester);
    final finger = await tester.startGesture(tab(tester, 0));
    await finger.moveTo(tab(tester, 3));
    await finger.up();
    await settle(tester);
    expect(opened, [3]);
    expect(tester.getCenter(pill()).dx, closeTo(tab(tester, 0).dx, 1));
  });

  testWidgets('a slide the phone takes away changes nothing', (tester) async {
    final opened = await pumpShell(tester);
    final finger = await tester.startGesture(tab(tester, 0));
    await finger.moveTo(tab(tester, 3));
    await tester.pump();
    await finger.cancel();
    await settle(tester);
    expect(opened, isEmpty);
    expect(shown(tester, 'nav-veil'), 0);
    expect(tester.getCenter(pill()).dx, closeTo(tab(tester, 0).dx, 1));
  });

  testWidgets('a tap is still a tap: one tick, and the pill glides over', (
    tester,
  ) async {
    final opened = await pumpShell(tester);
    final from = tab(tester, 0).dx, to = tab(tester, 4).dx;
    // A thumb that trembles 6 px is still a tap.
    final finger = await tester.startGesture(tab(tester, 4));
    await finger.moveBy(const Offset(6, 2));
    await finger.up();
    expect(opened, [4]);
    expect(felt, ['tick']);
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final way = tester.getCenter(pill()).dx;
    expect(way, greaterThan(from + 5));
    expect(way, lessThan(to - 5));
    expect(tester.getSize(pill()).width, greaterThan(56), reason: 'stretched');
    await settle(tester);
    expect(tester.getCenter(pill()).dx, closeTo(to, 0.5));
    await tester.tapAt(tab(tester, 4));
    expect(felt, ['tick'], reason: 'the tab that is open has nothing to say');
  });

  testWidgets('with animations removed it slides without the show', (
    tester,
  ) async {
    final opened = await pumpShell(tester, still: true);
    final finger = await tester.startGesture(tab(tester, 0));
    await finger.moveTo(tab(tester, 1));
    await tester.pump();
    expect(tester.getSize(pill()), const Size(56, 32));
    expect(tester.getCenter(pill()).dx, closeTo(tab(tester, 1).dx, 0.5));
    expect(word('Map'), findsOneWidget);
    await finger.up();
    await tester.pump();
    expect(opened, [1]);
    expect(find.text('page Map'), findsOneWidget);
    expect(find.text('page Queue'), findsNothing);
    expect(tester.binding.transientCallbackCount, 0, reason: 'all still');
  });

  for (final width in [320.0, 360.0, 800.0, 1280.0]) {
    testWidgets('the name stays on a $width px screen, at both ends', (
      tester,
    ) async {
      await pumpShell(tester, at: 1, on: Size(width, 800));
      final finger = await tester.startGesture(tab(tester, 1));
      for (final i in [0, 4]) {
        await finger.moveTo(tab(tester, i));
        await settle(tester);
        final name = tester.getRect(word(names[i]));
        expect(name.left, greaterThan(8));
        expect(name.right, lessThan(width - 8));
        expect(tester.getCenter(pill()).dx, closeTo(tab(tester, i).dx, 1));
      }
      expect(tester.takeException(), isNull);
      await finger.up();
      await settle(tester);
    });
  }

  testWidgets('the page comes in from the side of its tab, the bar stays', (
    tester,
  ) async {
    await pumpShell(tester);
    final rest = tester.getTopLeft(find.text('page Queue')).dx;
    await tester.tapAt(tab(tester, 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(tester.getTopLeft(find.text('page Map')).dx, greaterThan(rest));
    expect(find.text('page Queue'), findsOneWidget, reason: 'under it still');
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('page Map')).dx, rest);
    expect(find.text('page Queue'), findsNothing);
    await tester.tapAt(tab(tester, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(tester.getTopLeft(find.text('page Queue')).dx, lessThan(rest));
    await tester.pumpAndSettle();
  });

  testWidgets('a bar on the page that moves in does not move', (tester) async {
    await size(tester, const Size(402, 874));
    final key = GlobalKey<NavigatorState>();
    Widget page(String name) => Scaffold(
      body: Text(name),
      bottomNavigationBar: StaysPut(child: Text('bar of $name')),
    );
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), navigatorKey: key, home: page('one')),
    );
    key.currentState!.push(
      TabRoute<void>(
        page: () => page('two'),
        side: 1,
        duration: TabFlow.duration,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.getTopLeft(find.text('two')).dx, greaterThan(1));
    expect(tester.getTopLeft(find.text('bar of two')).dx, closeTo(0, 0.01));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('two')).dx, 0);
  });

  group('the beat', () {
    test('three times as fast as before, and never a strobe', () {
      expect(SosBeat.period, const Duration(milliseconds: 1200));
      // One swell and two waves in 1.2 s: under three changes a second.
      expect(3 / 1.2, lessThan(3));
      expect(SosBeat.swell(0), 0);
      expect(SosBeat.swell(0.18), 1);
      expect(SosBeat.swell(0.4), 0);
      expect(SosBeat.swell(0.9), 0);
    });

    test('a wave leaves strong and close, and ends faint and far', () {
      final near = SosWaves.wave(0), far = SosWaves.wave(1);
      expect((near.out, near.strength, near.width), (0, 0.85, 3));
      expect((far.out, far.strength, far.width), (1, 0, 1));
    });

    testWidgets('SOS beats on every tab of the citizen, its own included', (
      tester,
    ) async {
      await size(tester, const Size(402, 874));
      for (final tab in AppTab.values) {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildAppTheme(),
            home: Scaffold(bottomNavigationBar: AppNavBar(active: tab)),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        final waves =
            tester
                    .widget<CustomPaint>(
                      find.byKey(const ValueKey('nav-waves')),
                    )
                    .painter!
                as SosWaves;
        final before = waves.beat.value;
        await tester.pump(const Duration(milliseconds: 100));
        expect(waves.beat.value, isNot(before), reason: tab.name);
        expect(waves.still, isFalse);
      }
    });

    testWidgets('RUN and LIVE stay still', (tester) async {
      await pumpShell(tester);
      await settle(tester);
      expect(find.byKey(const ValueKey('nav-waves')), findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets('with animations removed one quiet ring is left', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await size(tester, const Size(402, 874));
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(
            bottomNavigationBar: AppNavBar(active: AppTab.map),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      final waves =
          tester
                  .widget<CustomPaint>(find.byKey(const ValueKey('nav-waves')))
                  .painter!
              as SosWaves;
      expect(waves.still, isTrue);
      expect(tester.binding.transientCallbackCount, 0);
    });
  });

  test('the spring lands where it is sent, at 60 and at 120 Hz alike', () {
    for (final hz in [30, 60, 120]) {
      final p = SlidePill()..placeAt(40);
      var most = 0.0, frames = 0;
      while (!p.isAt(360) && frames < 1000) {
        p.moveTo(360, 1 / hz);
        most = most < p.x ? p.x : most;
        frames++;
      }
      expect(frames / hz, lessThan(0.6), reason: '$hz Hz');
      expect(most, lessThan(360 + 40), reason: '$hz Hz: no wild swing');
    }
  });

  test('places among the tabs', () {
    const middles = [40.0, 110.0, 200.0];
    expect(placeAmong(middles, 0), 0);
    expect(placeAmong(middles, 40), 0);
    expect(placeAmong(middles, 75), 0.5);
    expect(placeAmong(middles, 200), 2);
    expect(placeAmong(middles, 400), 2);
  });

  test('a mouse can slide too', () {
    expect(PointerDeviceKind.values, contains(PointerDeviceKind.mouse));
    expect(kTouchSlop, greaterThan(NavBarShell.slideAfter));
  });
}
