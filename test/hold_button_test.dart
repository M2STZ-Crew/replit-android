// "Hold to confirm for crews" (v2.0.9; 25 Dec 2026): fire out and reject are
// held for a second, in place of a window that asks "Are you sure?".
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:replit/alerts/touch.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/hold_button.dart';

import 'hold.dart';

void main() {
  final felt = <String>[];
  var held = 0;
  var asked = 0;

  setUp(() {
    felt.clear();
    held = 0;
    asked = 0;
    Touch.onFelt = felt.add;
    LanguageChoice.current.value = AppLanguage.en;
  });
  tearDown(() {
    Touch.onFelt = null;
    LanguageChoice.current.value = AppLanguage.en;
  });

  Widget page(Widget body, {bool still = false, ThemeData? theme}) =>
      MaterialApp(
        theme: theme ?? buildAppTheme(AppPalette.dark),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: child!,
        ),
        home: Scaffold(body: Center(child: body)),
      );

  Widget button({
    bool enabled = true,
    bool busy = false,
    bool danger = false,
    bool asks = true,
    String label = 'Hold for fire out',
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24),
    child: HoldButton(
      label,
      danger: danger,
      busy: busy,
      busyLabel: 'Saving…',
      onHeld: enabled ? () => held++ : null,
      onAsk: asks ? () => asked++ : null,
    ),
  );

  final it = find.byType(HoldButton);
  final words = find.text('HOLD FOR FIRE OUT');

  /// How far the fill has come, of 1.
  double filled(WidgetTester tester) {
    final clip = find.descendant(of: it, matching: find.byType(ClipRect));
    if (clip.evaluate().isEmpty) return 0;
    final size = tester.getSize(clip.first);
    final rect = tester.widget<ClipRect>(clip.first).clipper!.getClip(size);
    return rect.width / size.width;
  }

  testWidgets('a whole second does it, once, and hums on the way', (
    tester,
  ) async {
    await tester.pumpWidget(page(button()));
    final thumb = await tester.startGesture(tester.getCenter(it));
    await tester.pump();
    expect(filled(tester), 0);
    await tester.pump(const Duration(milliseconds: 120));
    expect(felt, ['hum']);
    await tester.pump(const Duration(milliseconds: 380));
    expect(filled(tester), closeTo(0.5, 0.01));
    // Over the fill the same words, in its own ink, on the same spot.
    expect(words, findsNWidgets(2));
    expect(tester.getRect(words.first), tester.getRect(words.last));
    await tester.pump(const Duration(milliseconds: 490));
    expect(held, 0);
    await tester.pump(const Duration(milliseconds: 20));
    expect(held, 1);
    expect(felt, ['hum', 'held']);
    // The thumb stays, and lifts: no second time.
    await tester.pump(const Duration(milliseconds: 300));
    await thumb.up();
    await tester.pump();
    expect(held, 1);
    expect(asked, 0);
    expect(felt, ['hum', 'held']);
    // Left on the page, it is ready again.
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(filled(tester), 0);
    expect(find.text('HOLD FOR 1 SECOND'), findsNothing);
    await holdOn(tester, it);
    expect(held, 2);
    await tester.pumpAndSettle();
  });

  testWidgets('let go early: nothing was done, and it says how', (
    tester,
  ) async {
    await tester.pumpWidget(page(button()));
    await holdOn(tester, it, how: const Duration(milliseconds: 900));
    expect(held, 0);
    expect(felt, ['hum', 'hush']);
    expect(find.text('HOLD FOR 1 SECOND'), findsWidgets);
    await tester.pump(const Duration(milliseconds: 250));
    expect(filled(tester), 0);
    await tester.pump(const Duration(seconds: 2));
    expect(words, findsOneWidget);
    expect(find.text('HOLD FOR 1 SECOND'), findsNothing);
    expect(held, 0);
    // The next one starts from nothing.
    await holdOn(tester, it, how: const Duration(milliseconds: 500));
    await holdOn(tester, it, how: const Duration(milliseconds: 600));
    expect(held, 0);
    await tester.pumpAndSettle();
  });

  testWidgets('a tap does nothing but say how', (tester) async {
    await tester.pumpWidget(page(button()));
    await tester.tap(it);
    await tester.pump();
    expect(find.text('HOLD FOR 1 SECOND'), findsWidgets);
    expect([held, asked], [0, 0]);
    // No hum yet: it could have been the start of a scroll.
    expect(felt, ['hush']);
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
  });

  testWidgets('a thumb may wander over it; sliding off ends it', (
    tester,
  ) async {
    await tester.pumpWidget(page(button()));
    var thumb = await tester.startGesture(tester.getCenter(it));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await thumb.moveBy(const Offset(150, 10));
    await tester.pump(const Duration(milliseconds: 400));
    await thumb.moveBy(const Offset(-260, 30));
    await tester.pump(const Duration(milliseconds: 420));
    expect(held, 1, reason: 'still over it, or as good as');
    await thumb.up();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();

    thumb = await tester.startGesture(tester.getCenter(it));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await thumb.moveBy(const Offset(0, 90));
    await tester.pump();
    expect(felt.last, 'hush');
    // Back over it: it was let go of all the same.
    await thumb.moveBy(const Offset(0, -90));
    await tester.pump(const Duration(milliseconds: 900));
    await thumb.up();
    await tester.pumpAndSettle();
    expect(held, 1);
  });

  testWidgets('a scroll that starts on it scrolls', (tester) async {
    final list = ScrollController();
    addTearDown(list.dispose);
    await tester.pumpWidget(
      page(
        ListView(
          controller: list,
          children: [
            const SizedBox(height: 300),
            button(),
            const SizedBox(height: 900),
          ],
        ),
      ),
    );
    final thumb = await tester.startGesture(tester.getCenter(it));
    await tester.pump(const Duration(milliseconds: 30));
    await thumb.moveBy(const Offset(0, -40));
    await tester.pump(const Duration(milliseconds: 30));
    await thumb.moveBy(const Offset(0, -60));
    await tester.pump(const Duration(seconds: 2));
    await thumb.up();
    await tester.pumpAndSettle();
    expect(list.offset, greaterThan(50));
    expect(held, 0);
    expect(felt, ['hush'], reason: 'it never hummed');
    expect(find.text('HOLD FOR 1 SECOND'), findsNothing);
  });

  // Found on an emulator on 26 Dec 2026: v2.0.9 marked a practice fire out when
  // the page was scrolled from the button.
  for (final stays in [false, true]) {
    testWidgets('on a phone too, the finger ${stays ? 'staying' : 'lifted'}', (
      tester,
    ) async {
      final list = ScrollController();
      addTearDown(list.dispose);
      await tester.pumpWidget(
        page(
          ListView(
            controller: list,
            children: [
              const SizedBox(height: 300),
              button(),
              const SizedBox(height: 900),
            ],
          ),
        ),
      );
      final finger = await scrollFrom(tester, it, by: const Offset(0, -100));
      expect(list.offset, greaterThan(50));
      if (!stays) await finger.up();
      await tester.pump(const Duration(milliseconds: 500));
      expect(filled(tester), 0);
      await tester.pump(const Duration(seconds: 2));
      if (stays) await finger.up();
      await tester.pumpAndSettle();
      expect(held, 0);
      expect(felt, isNot(contains('held')));
      expect(find.text('HOLD FOR 1 SECOND'), findsNothing);

      // And it still works.
      await tester.ensureVisible(it);
      await tester.pumpAndSettle();
      await holdOn(tester, it);
      expect(held, 1);
      await tester.pumpAndSettle();
    });
  }

  testWidgets('a second finger neither ends the hold nor keeps it', (
    tester,
  ) async {
    await tester.pumpWidget(page(button()));
    final at = tester.getCenter(it);
    var thumb = await tester.startGesture(at);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    var other = await tester.startGesture(at + const Offset(40, 0));
    await tester.pump(const Duration(milliseconds: 200));
    await other.up();
    await tester.pump(const Duration(milliseconds: 620));
    expect(held, 1);
    await thumb.up();
    await tester.pumpAndSettle(const Duration(milliseconds: 700));

    thumb = await tester.startGesture(at);
    await tester.pump(const Duration(milliseconds: 200));
    other = await tester.startGesture(at + const Offset(40, 0));
    await tester.pump(const Duration(milliseconds: 200));
    await thumb.up();
    await tester.pump(const Duration(seconds: 2));
    await other.up();
    await tester.pumpAndSettle(const Duration(milliseconds: 700));
    expect(held, 1);
  });

  testWidgets('taken away by the phone, or by the page: nothing', (
    tester,
  ) async {
    await tester.pumpWidget(page(button()));
    var thumb = await tester.startGesture(tester.getCenter(it));
    await tester.pump(const Duration(milliseconds: 700));
    await thumb.cancel();
    await tester.pump(const Duration(seconds: 1));
    expect(held, 0);
    expect(find.text('HOLD FOR 1 SECOND'), findsNothing);

    // Somebody else marked it while the thumb was down.
    thumb = await tester.startGesture(tester.getCenter(it));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpWidget(page(button(enabled: false)));
    expect(felt.last, 'hush');
    await tester.pump(const Duration(seconds: 1));
    await thumb.up();
    await tester.pumpAndSettle();
    expect(held, 0);

    // The page itself went.
    await tester.pumpWidget(page(button()));
    thumb = await tester.startGesture(tester.getCenter(it));
    await tester.pump(const Duration(milliseconds: 700));
    felt.clear();
    await tester.pumpWidget(page(const SizedBox()));
    expect(felt, ['hush']);
    await tester.pump(const Duration(seconds: 1));
    await thumb.up();
    expect(held, 0);
  });

  testWidgets('with animations removed it is still a second', (tester) async {
    await tester.pumpWidget(page(button(), still: true));
    final thumb = await tester.startGesture(tester.getCenter(it));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(filled(tester), closeTo(0.5, 0.01));
    await tester.pump(const Duration(milliseconds: 480));
    expect(held, 0);
    await tester.pump(const Duration(milliseconds: 40));
    expect(held, 1);
    await thumb.up();
    await tester.pumpAndSettle();
    await holdOn(tester, it, how: const Duration(milliseconds: 400));
    expect(filled(tester), 0, reason: 'gone at once');
    await tester.pumpAndSettle();
  });

  testWidgets('a screen reader and a keyboard are asked instead', (
    tester,
  ) async {
    final reader = tester.ensureSemantics();
    await tester.pumpWidget(page(button()));
    final said = find.bySemanticsLabel('Hold for fire out');
    expect(
      tester.getSemantics(said),
      isSemantics(
        label: 'Hold for fire out',
        isButton: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
      ),
    );
    tester.semantics.tap(find.semantics.byLabel('Hold for fire out'));
    await tester.pump();
    expect([held, asked], [0, 1]);
    expect(felt, ['firm']);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect([held, asked], [0, 2]);

    // Where the page has asked already, it does it.
    await tester.pumpWidget(page(button(asks: false)));
    tester.semantics.tap(find.semantics.byLabel('Hold for fire out'));
    await tester.pump();
    expect([held, asked], [1, 2]);

    // Nothing to press.
    await tester.pumpWidget(page(button(enabled: false)));
    expect(
      tester.getSemantics(said),
      isSemantics(isButton: true, isEnabled: false, hasTapAction: false),
    );
    reader.dispose();
  });

  testWidgets('at work it says so, and takes no other hold', (tester) async {
    await tester.pumpWidget(page(button()));
    await holdOn(tester, it);
    expect(held, 1);
    await tester.pumpWidget(page(button(busy: true)));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('SAVING…'), findsWidgets);
    expect(filled(tester), 1, reason: 'the fill stays while it works');
    await holdOn(tester, it);
    expect(held, 1);
    // It did not work: ready again.
    await tester.pumpWidget(page(button()));
    await tester.pumpAndSettle();
    expect(filled(tester), 0);
    expect(words, findsOneWidget);

    await tester.pumpWidget(page(button(enabled: false)));
    felt.clear();
    await holdOn(tester, it);
    expect(held, 1);
    expect(felt, isEmpty);
  });

  testWidgets('its words fit a narrow phone, in both languages', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final language in AppLanguage.values) {
      LanguageChoice.current.value = language;
      for (final danger in [false, true]) {
        await tester.pumpWidget(
          page(
            button(
              danger: danger,
              label: danger ? t('Hold to reject') : t('Hold for fire out'),
            ),
          ),
        );
        await tester.tap(it);
        await tester.pump();
        for (final shown in tester.renderObjectList<RenderParagraph>(
          find.descendant(of: it, matching: find.byType(RichText)),
        )) {
          expect(shown.didExceedMaxLines, isFalse);
        }
        expect(tester.getSize(it).height, lessThan(80));
        expect(tester.takeException(), isNull);
        await tester.pumpAndSettle(const Duration(milliseconds: 500));
      }
    }
  });
}
