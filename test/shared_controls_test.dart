import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_test/flutter_test.dart';

import 'package:latlong2/latlong.dart' show LatLng;

import 'package:replit/theme.dart';
import 'package:replit/widgets/app_icons.dart';
import 'package:replit/widgets/coordinator_kit.dart';
import 'package:replit/widgets/design.dart';
import 'package:replit/widgets/map_layers.dart';
import 'package:replit/widgets/map_marker.dart';
import 'package:replit/widgets/toast.dart';

/// v2.0.2: what every screen draws with, held to Figma's 04 · COMPONENTS:
/// the button's states, the spinner, the six line icons, the status colours
/// in light, and text without letter spacing it was not given.
void main() {
  const dark = AppPalette.dark;
  const light = AppPalette.light;

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    AppPalette pal = dark,
    bool still = false,
  }) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(pal),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: still),
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(24),
                child: Center(child: child),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }

  /// The button's own box: its fill and edge.
  BoxDecoration box(WidgetTester tester) =>
      tester
              .widgetList<Container>(
                find.descendant(
                  of: find.byType(AppButton),
                  matching: find.byType(Container),
                ),
              )
              .map((c) => c.decoration)
              .firstWhere(
                (d) =>
                    d is BoxDecoration &&
                    (d.gradient != null || d.border != null),
              )!
          as BoxDecoration;

  double fade(WidgetTester tester) => tester
      .widget<Opacity>(
        find
            .descendant(
              of: find.byType(AppButton),
              matching: find.byType(Opacity),
            )
            .first,
      )
      .opacity;

  group('the button (Figma 380:215)', () {
    testWidgets('disabled is the same coral, at 38 %', (tester) async {
      await pump(tester, const AppButton('Send report', run: true));
      expect(fade(tester), 0.38);
      expect(box(tester).gradient, AppColors.accentGradient);
      expect(box(tester).border, isNull);
    });

    testWidgets('at work it keeps its size, its coral and its words, and '
        'takes no press', (tester) async {
      var presses = 0;
      Widget button({required bool busy}) => AppButton(
        'Send report',
        run: true,
        busy: busy,
        busyLabel: 'Sending…',
        onPressed: () => presses++,
      );
      await pump(tester, button(busy: false));
      final size = tester.getSize(find.byType(AppButton));
      expect(find.byType(Spinner), findsNothing);

      await pump(tester, button(busy: true));
      expect(tester.getSize(find.byType(AppButton)), size);
      expect(fade(tester), 1, reason: 'at work is not disabled');
      expect(box(tester).gradient, AppColors.accentGradient);
      expect(find.text('SENDING…'), findsOneWidget);
      expect(find.text('SEND REPORT'), findsNothing);
      final spinner = tester.widget<Spinner>(find.byType(Spinner));
      expect(spinner.color, AppColors.accentText);
      await tester.tap(find.byType(AppButton));
      expect(presses, 0);
    });

    testWidgets('with no better word it keeps its own', (tester) async {
      await pump(
        tester,
        AppButton.secondary('I am going', busy: true, onPressed: () {}),
      );
      expect(find.text('I AM GOING'), findsOneWidget);
      expect(
        tester.widget<Spinner>(find.byType(Spinner)).color,
        dark.onBackground,
      );
    });

    for (final (name, pal, deep) in [
      ('dark', dark, AppColors.wellFire),
      ('light', light, const Color(0xFFFFCCB9)),
    ]) {
      testWidgets('its icon stands on a backing on the coral only ($name)', (
        tester,
      ) async {
        await pump(
          tester,
          AppButton('Call BFP', icon: AppIcons.call, onPressed: () {}),
          pal: pal,
        );
        final glyph = tester.widget<AppIcon>(find.byType(AppIcon));
        expect(glyph.size, 20);
        expect(glyph.color, pal.onBackground);
        final backing = find.ancestor(
          of: find.byType(AppIcon),
          matching: find.byWidgetPredicate(
            (w) =>
                w is Container &&
                w.decoration is BoxDecoration &&
                (w.decoration! as BoxDecoration).shape == BoxShape.circle,
          ),
        );
        expect(tester.getSize(backing), const Size.square(28));
        expect(
          (tester.widget<Container>(backing).decoration! as BoxDecoration)
              .color,
          deep,
        );

        await pump(
          tester,
          AppButton.secondary(
            'Call BFP',
            icon: AppIcons.call,
            onPressed: () {},
          ),
          pal: pal,
        );
        expect(tester.widget<AppIcon>(find.byType(AppIcon)).size, 20);
        expect(backing, findsNothing);
      });
    }

    testWidgets('the red one is a tint with its brighter edge in light', (
      tester,
    ) async {
      await pump(
        tester,
        AppButton.danger('Delete', onPressed: () {}),
        pal: light,
      );
      expect(box(tester).color, light.live.withValues(alpha: 0.10));
      expect(box(tester).border!.top.color, const Color(0xFFE84C47));
      expect(
        tester.widget<Text>(find.text('DELETE')).style!.color,
        light.live,
        reason: 'the words keep color/text/danger',
      );
    });
  });

  group('the spinner (Figma 380:2)', () {
    double turn(WidgetTester tester) => tester
        .widget<RotationTransition>(
          find.descendant(
            of: find.byType(Spinner),
            matching: find.byType(RotationTransition),
          ),
        )
        .turns
        .value;

    testWidgets('one turn every 900 ms', (tester) async {
      await pump(tester, const Spinner());
      expect(tester.getSize(find.byType(Spinner)), const Size.square(20));
      final start = turn(tester);
      await tester.pump(const Duration(milliseconds: 450));
      expect((turn(tester) - start) % 1, closeTo(0.5, 0.01));
    });

    testWidgets('it stays still when the phone asks for no animations', (
      tester,
    ) async {
      await pump(tester, const Spinner(), still: true);
      await tester.pump(const Duration(milliseconds: 450));
      expect(turn(tester), 0);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('beside words it is silent; alone it has its own', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const Spinner(label: 'Loading the photo'));
      expect(find.bySemanticsLabel('Loading the photo'), findsOneWidget);
      await pump(tester, const Row(children: [Spinner(), Text('Sending…')]));
      expect(find.bySemanticsLabel('Sending…'), findsOneWidget);
      expect(find.bySemanticsLabel('Loading the photo'), findsNothing);
      handle.dispose();
    });
  });

  group('the six line icons (Figma 378:135)', () {
    test('are drawn; the rest are the font’s', () {
      for (final icon in [
        AppIcons.check,
        AppIcons.close,
        AppIcons.add,
        AppIcons.remove,
        AppIcons.chevronLeft,
        AppIcons.chevronRight,
      ]) {
        expect(AppIcon.strokesOf(icon), isNotNull);
      }
      expect(AppIcon.strokesOf(AppIcons.warning), isNull);
      expect(AppIcon.strokesOf(null), isNull);
    });

    testWidgets('take their size and colour as any icon does', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        const IconTheme(
          data: IconThemeData(size: 18, color: Color(0xFF123456)),
          child: AppIcon(AppIcons.check, semanticLabel: 'Done'),
        ),
      );
      expect(tester.getSize(find.byType(AppIcon)), const Size.square(18));
      expect(find.byIcon(AppIcons.check), findsOneWidget);
      expect(find.bySemanticsLabel('Done'), findsOneWidget);
      expect(
        find.byType(AppIcon),
        paints..path(color: const Color(0xFF123456), strokeWidth: 2),
      );
      handle.dispose();
    });

    testWidgets('a disc that fills one does not stretch it', (tester) async {
      await pump(
        tester,
        const SizedBox.square(
          dimension: 24,
          child: AppIcon(AppIcons.close, size: 12, color: Color(0xFFFFFFFF)),
        ),
      );
      // 6 to 18 of the 24 grid, at half its size, in the middle of the box.
      expect(
        find.byType(AppIcon),
        paints..something(
          (method, args) =>
              method == #drawPath &&
              (args.first as Path).getBounds() ==
                  const Rect.fromLTRB(9, 9, 15, 15),
        ),
      );
    });

    test('and no screen draws one from the font', () {
      final fontDrawn = RegExp(
        r'(?<![\w.])Icon\(\s*AppIcons\.'
        r'(check|close|add|remove|chevronLeft|chevronRight)\b',
      );
      final found = [
        for (final file in Directory('lib').listSync(recursive: true))
          if (file is File && file.path.endsWith('.dart'))
            for (final m in fontDrawn.allMatches(file.readAsStringSync()))
              '${file.path}: ${m.group(0)}',
      ];
      expect(found, isEmpty, reason: 'use AppIcon');
    });
  });

  group('the status colours', () {
    test('in light a mark is brighter than its words (color/status/*)', () {
      expect(light.statusMark(light.live), const Color(0xFFE84C47));
      expect(light.statusMark(light.ok), const Color(0xFF188C43));
      expect(light.statusMark(light.warn), const Color(0xFFB57D17));
      expect(light.statusMark(light.info), const Color(0xFF5386DF));
      expect(light.info, const Color(0xFF4168AE), reason: 'color/text/info');
      expect(light.statusMark(light.muted), light.muted);
    });

    test('in dark they are one colour', () {
      for (final tone in [dark.live, dark.ok, dark.warn, dark.info]) {
        expect(dark.statusMark(tone), tone);
      }
    });

    test('the tints behind them (color/status/*-tint)', () {
      expect(light.statusTint(light.live).toARGB32(), 0x1AB53C37);
      expect(light.statusTint(light.ok).toARGB32(), 0x1A188C43);
      expect(light.statusTint(light.warn).toARGB32(), 0x1FB57D17);
      expect(light.statusTint(light.info).toARGB32(), 0x1A4168AE);
      expect(light.statusTint(light.textSoft), light.hover);
      expect(dark.statusTint(dark.live).a, closeTo(0.12, 0.001));
      expect(dark.statusTint(dark.warn).a, closeTo(0.14, 0.001));
    });

    testWidgets('a badge: words in the tone, the dot in its mark', (
      tester,
    ) async {
      await pump(tester, StatusBadge('Verified', tone: light.ok), pal: light);
      final text = tester.widget<Text>(find.textContaining('erified'));
      expect(text.style!.color, light.ok);
      final dot = tester
          .widgetList<Container>(
            find.descendant(
              of: find.byType(StatusBadge),
              matching: find.byType(Container),
            ),
          )
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((d) => d.shape == BoxShape.circle);
      expect(dot.color, light.statusMark(light.ok));
    });

    testWidgets('an alert: Figma’s fill, inside the mark', (tester) async {
      BoxDecoration card() => tester
          .widgetList<Container>(
            find.descendant(
              of: find.byType(InlineAlert),
              matching: find.byType(Container),
            ),
          )
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((d) => d.border != null);

      await pump(
        tester,
        const InlineAlert(body: 'There is no draft.', tone: AlertTone.warning),
        pal: light,
      );
      expect(card().border!.top.color, const Color(0xFFB57D17));
      expect(
        card().color,
        Color.alphaBlend(light.statusTint(light.warn), light.background),
      );
      await pump(tester, const InlineAlert(body: 'Good to know.'), pal: light);
      expect(card().border!.top.color, const Color(0xFF5386DF));
      expect(card().color, light.surface);
    });
  });

  /// The decoration of the first box under [of] that has a fill.
  BoxDecoration filled(WidgetTester tester, Finder of) => tester
      .widgetList<Widget>(
        find.descendant(
          of: of,
          matching: find.byWidgetPredicate(
            (w) =>
                w is Container && w.decoration is BoxDecoration ||
                w is AnimatedContainer && w.decoration is BoxDecoration ||
                w is DecoratedBox && w.decoration is BoxDecoration,
          ),
        ),
      )
      .map(
        (w) => switch (w) {
          Container(:final decoration) => decoration,
          AnimatedContainer(:final decoration) => decoration,
          DecoratedBox(:final decoration) => decoration,
          _ => null,
        },
      )
      .whereType<BoxDecoration>()
      .firstWhere((d) => d.color != null);

  group('chosen things', () {
    for (final (name, pal, solid) in [
      ('dark', dark, const Color(0xFFB56648)),
      ('light', light, const Color(0xFFFF9066)),
    ]) {
      testWidgets('a ticked box and a coral plate stand on brand/primary-solid '
          'under a text/primary mark ($name)', (tester) async {
        expect(pal.primarySolid, solid);
        await pump(
          tester,
          AppCheckbox(value: true, onChanged: (_) {}, label: 'I agree'),
          pal: pal,
        );
        expect(filled(tester, find.byType(AppCheckbox)).color, solid);
        expect(
          tester.widget<AppIcon>(find.byType(AppIcon)).color,
          pal.onBackground,
        );

        await pump(tester, const CoralPlate(AppIcons.locationOn), pal: pal);
        expect(filled(tester, find.byType(CoralPlate)).color, solid);
        expect(
          tester.widget<AppIcon>(find.byType(AppIcon)).color,
          pal.onBackground,
        );
      });

      testWidgets('a picked chip is washed, edged and ticked ($name)', (
        tester,
      ) async {
        Widget chip(bool on) =>
            PickChip(label: 'High', selected: on, onTap: () {});
        await pump(tester, chip(true), pal: pal);
        var box = filled(tester, find.byType(PickChip));
        expect(box.color, pal.selectedFill);
        expect(box.border!.top.color, pal.selectedEdge);
        expect(box.border!.top.width, 1.5);
        expect(find.byType(AppIcon), findsOneWidget);

        await pump(tester, const SizedBox(), pal: pal);
        await pump(tester, chip(false), pal: pal);
        box = filled(tester, find.byType(PickChip));
        expect(box.color, pal.surface);
        expect(box.border!.top.color, pal.line);
        expect(find.byType(AppIcon), findsNothing);
      });
    }

    testWidgets('an agency: ticked, unticked, or locked in', (tester) async {
      var taps = 0;
      Widget card({bool selected = false, bool locked = false}) => SizedBox(
        width: 170,
        child: AgencyCard(
          agency: 'fire_volunteer',
          label: 'Fire Volunteer',
          selected: selected,
          locked: locked,
          onTap: () => taps++,
        ),
      );
      final handle = tester.ensureSemantics();

      await pump(tester, card(), pal: light);
      expect(filled(tester, find.byType(AgencyCard)).color, light.surface);
      expect(
        tester.getSemantics(find.byType(AgencyCard)),
        matchesSemantics(
          label: 'Fire Volunteer',
          isButton: true,
          hasCheckedState: true,
          hasTapAction: true,
        ),
      );

      await pump(tester, card(selected: true), pal: light);
      expect(filled(tester, find.byType(AgencyCard)).color, light.selectedFill);
      expect(find.byKey(const ValueKey('agency-locked')), findsNothing);

      await pump(tester, card(locked: true), pal: light);
      expect(filled(tester, find.byType(AgencyCard)).color, light.selectedFill);
      expect(find.byKey(const ValueKey('agency-locked')), findsOneWidget);
      expect(
        find.bySemanticsLabel('Fire Volunteer, always included'),
        findsOneWidget,
      );
      await tester.tap(find.byType(AgencyCard));
      expect(taps, 1, reason: 'the screen says why it will not untick');
      handle.dispose();
    });

    testWidgets('a switch is 46 × 28 in a 44 px target', (tester) async {
      var on = false;
      Widget toggle({bool enabled = true}) => StatefulBuilder(
        builder: (context, set) => AppSwitch(
          value: on,
          label: 'Voice guidance',
          onChanged: enabled ? (v) => set(() => on = v) : null,
        ),
      );
      await pump(tester, toggle(), pal: light, still: true);
      expect(
        tester.getSize(find.byType(AnimatedContainer)),
        const Size(46, 28),
      );
      expect(tester.getSize(find.byType(AppSwitch)).height, 44);
      await tester.tap(find.byType(AppSwitch));
      await tester.pump(const Duration(milliseconds: 300));
      expect(on, isTrue);
      expect(
        filled(tester, find.byType(AppSwitch)).color,
        AppColors.gradientStart,
      );

      await pump(tester, const SizedBox());
      await pump(tester, toggle(enabled: false), pal: light);
      await tester.tap(find.byType(AppSwitch));
      expect(on, isTrue, reason: 'saving: it takes no tap');
    });
  });

  group('with a screen reader', () {
    /// A control that draws its own label hides what is inside it, its press
    /// too: it has to say that itself.
    testWidgets('Back, a map chip and an agency take the press', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final pressed = <String>[];
      await pump(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            BackWell(onTap: () => pressed.add('back')),
            SizedBox(
              height: 44,
              child: MapLayerChip(
                label: 'Shelters',
                tone: dark.ok,
                on: false,
                onTap: () => pressed.add('chip'),
              ),
            ),
            SizedBox(
              width: 170,
              child: AgencyCard(
                agency: 'police',
                label: 'Police',
                selected: false,
                onTap: () => pressed.add('agency'),
              ),
            ),
          ],
        ),
      );
      for (final label in ['Back', 'Shelters', 'Police']) {
        tester.semantics.tap(find.semantics.byLabel(label));
      }
      expect(pressed, ['back', 'chip', 'agency']);
      handle.dispose();
    });

    test('and so does every other one', () {
      final silent = <String>[];
      for (final file
          in Directory('lib')
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart'))) {
        final s = file.readAsStringSync();
        for (final m in RegExp(r'\bSemantics\(').allMatches(s)) {
          // Its own arguments, without what is nested in them.
          final own = StringBuffer();
          final all = StringBuffer();
          var depth = 1;
          for (var i = m.end; i < s.length && depth > 0; i++) {
            final c = s[i];
            if (c == '(' || c == '[' || c == '{') depth++;
            if (depth == 1) own.write(c);
            all.write(c);
            if (c == ')' || c == ']' || c == '}') depth--;
          }
          if (!own.toString().contains('excludeSemantics: true')) continue;
          if (own.toString().contains('onTap')) continue;
          if (RegExp(
            r'\b(InkWell|InkResponse|GestureDetector|IconButton|AppButton|TextLink)\(',
          ).hasMatch(all.toString())) {
            final line = '\n'.allMatches(s.substring(0, m.start)).length + 1;
            silent.add('${file.path}:$line');
          }
        }
      }
      expect(silent, isEmpty);
    });
  });

  testWidgets('the shade behind a sheet is the ground’s own '
      '(color/surface/scrim)', (tester) async {
    for (final (pal, shade) in [
      (light, const Color(0x7A17140F)),
      (dark, const Color(0xA3000000)),
    ]) {
      await pump(
        tester,
        Builder(
          key: ValueKey(pal.isLight),
          builder: (context) => TextButton(
            onPressed: () => showAppSheet<void>(
              context: context,
              builder: (_) => const SizedBox(height: 200),
            ),
            child: const Text('Open'),
          ),
        ),
        pal: pal,
        still: true,
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Open'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        tester.widgetList<ModalBarrier>(find.byType(ModalBarrier)).last.color,
        shade,
      );
      await tester.tapAt(const Offset(200, 40));
      await tester.pump(const Duration(milliseconds: 400));
    }
  });

  testWidgets('a field left for a drawer does not take the keyboard back, and '
      'a drawer’s own field has it', (tester) async {
    await pump(
      tester,
      Builder(
        builder: (context) => Column(
          children: [
            const TextField(key: ValueKey('narrative')),
            TextButton(
              onPressed: () => showAppSheet<void>(
                context: context,
                builder: (_) => const SizedBox(height: 200),
              ),
              child: const Text('Pick'),
            ),
            TextButton(
              onPressed: () => showAppSheet<void>(
                context: context,
                builder: (_) => const SizedBox(
                  height: 200,
                  child: TextField(key: ValueKey('search'), autofocus: true),
                ),
              ),
              child: const Text('Search'),
            ),
          ],
        ),
      ),
      still: true,
    );
    bool writing(String field) => tester
        .state<EditableTextState>(
          find.descendant(
            of: find.byKey(ValueKey(field)),
            matching: find.byType(EditableText),
          ),
        )
        .widget
        .focusNode
        .hasFocus;

    await tester.tap(find.byKey(const ValueKey('narrative')));
    await tester.pump();
    expect(writing('narrative'), isTrue);
    await tester.tap(find.text('Pick'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tapAt(const Offset(200, 300));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(BottomSheet), findsNothing);
    expect(writing('narrative'), isFalse);
    expect(tester.testTextInput.isVisible, isFalse);

    await tester.tap(find.text('Search'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(writing('search'), isTrue);
  });

  testWidgets('a camera’s screen stays dark on the light ground, the status '
      'bar’s glyphs with it', (tester) async {
    late AppPalette inside;
    await pump(
      tester,
      DarkGround(
        child: Builder(
          builder: (context) {
            inside = context.pal;
            return const SizedBox();
          },
        ),
      ),
      pal: light,
    );
    expect(inside.isLight, isFalse);
    final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
      find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
    );
    expect(region.value.statusBarIconBrightness, Brightness.light);
    expect(overlayFor(light).statusBarIconBrightness, Brightness.dark);
  });

  group('on a map', () {
    test('a layer’s mark is bright; its words are the darker ink', () {
      for (final kind in [
        MapMarkerKind.shelter,
        MapMarkerKind.risk,
        MapMarkerKind.water,
      ]) {
        expect(kind.tone(dark), kind.ink(dark), reason: '$kind in dark');
        expect(
          kind.ink(light).computeLuminance(),
          lessThanOrEqualTo(kind.tone(light).computeLuminance()),
          reason: '$kind in light',
        );
      }
    });

    test('washes and lines (color/map/*)', () {
      expect(light.incidentTint, const Color(0x29D2560A));
      expect(dark.incidentTint, const Color(0x1AFF9066));
      expect(light.mapIncident, const Color(0xFFD2560A));
      expect(dark.mapIncident, const Color(0xFFFF9066));
      expect(light.routeAlt, const Color(0xFF8A847E));
      expect(dark.routeAlt, const Color(0xFF8A8A8A));
      expect(light.mapVeil, const Color(0xE0F6F5F3));
      expect(dark.mapVeil, const Color(0xEB131313));
    });

    test('a fire’s radius: its wash inside a 1 px edge', () {
      for (final pal in [dark, light]) {
        final ring = MapAreas.incidentRadius(
          pal,
          const LatLng(14.5, 121),
          metres: 100,
        );
        expect(ring.color, pal.incidentTint);
        expect(ring.borderColor, pal.accentInk);
        expect(ring.borderStrokeWidth, 1);
      }
    });

    testWidgets('a layer’s chip: washed in its tone, words in text/primary', (
      tester,
    ) async {
      for (final pal in [dark, light]) {
        final tone = MapMarkerKind.shelter.tone(pal);
        await pump(
          tester,
          MapLayerChip(label: 'Shelters', tone: tone, on: true, onTap: () {}),
          pal: pal,
        );
        // One ground fades into the other.
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          filled(tester, find.byType(MapLayerChip)).border!.top.color,
          tone,
        );
        expect(
          tester.widget<Text>(find.text('SHELTERS')).style!.color,
          pal.onBackground,
        );
        await pump(tester, const SizedBox(), pal: pal);
      }
    });

    testWidgets('the veil under the status bar takes no taps', (tester) async {
      var taps = 0;
      await pump(
        tester,
        SizedBox(
          height: 400,
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => taps++,
                ),
              ),
              const MapVeil(),
            ],
          ),
        ),
      );
      final box = find.descendant(
        of: find.byType(MapVeil),
        matching: find.byType(DecoratedBox),
      );
      expect(tester.getSize(box).height, 180);
      await tester.tapAt(tester.getCenter(box));
      expect(taps, 1);
    });
  });

  group('a short message (Figma Toast 385:450)', () {
    /// A screen whose messenger the test holds.
    Future<ScaffoldMessengerState> messenger(
      WidgetTester tester, {
      AppPalette pal = dark,
      bool reader = false,
    }) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      if (reader) {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(accessibleNavigation: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
      }
      late BuildContext at;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(pal),
          home: Scaffold(
            body: Builder(
              builder: (context) {
                at = context;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );
      return ScaffoldMessenger.of(at);
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    for (final (name, pal) in [('dark', dark), ('light', light)]) {
      testWidgets('its edge and glyph say how it went ($name)', (tester) async {
        final m = await messenger(tester, pal: pal);
        for (final (tone, glyph, edge) in [
          (ToastTone.success, AppIcons.check, pal.statusMark(pal.ok)),
          (ToastTone.error, AppIcons.warning, pal.statusMark(pal.live)),
          (ToastTone.info, AppIcons.info, pal.statusMark(pal.info)),
        ]) {
          m.toast('Something happened.', tone);
          await settle(tester);
          final box = filled(tester, find.byType(ToastBody));
          expect(box.color, pal.surfaceSubtle);
          expect(box.border!.top.color, edge);
          expect(find.byIcon(glyph), findsOneWidget);
          expect(
            tester.getSize(find.byType(ToastBody)).height,
            greaterThanOrEqualTo(52),
          );
          expect(tester.getTopLeft(find.byType(ToastBody)).dx, 24);
        }
      });
    }

    testWidgets('an answer goes after 4 s, a failure after 10 or its ✕', (
      tester,
    ) async {
      final m = await messenger(tester);
      m.toast('Saved.', ToastTone.success);
      await settle(tester);
      expect(find.byTooltip('Close'), findsNothing);
      await tester.pump(const Duration(seconds: 4));
      await settle(tester);
      expect(find.text('Saved.'), findsNothing);

      m.toast('Could not save.', ToastTone.error);
      await settle(tester);
      await tester.pump(const Duration(seconds: 8));
      await settle(tester);
      expect(find.text('Could not save.'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await settle(tester);
      expect(find.text('Could not save.'), findsNothing);
    });

    testWidgets('with a screen reader, a failure waits to be closed', (
      tester,
    ) async {
      final m = await messenger(tester, reader: true);
      m.toast('Could not save.', ToastTone.error);
      await settle(tester);
      await tester.pump(const Duration(seconds: 30));
      await settle(tester);
      expect(find.text('Could not save.'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await settle(tester);
      expect(find.text('Could not save.'), findsNothing);
    });

    testWidgets('a new one takes the place of the one that is up', (
      tester,
    ) async {
      final m = await messenger(tester);
      m.toast('First.', ToastTone.error);
      await settle(tester);
      m.toast('Second.', ToastTone.success);
      await settle(tester);
      expect(find.text('First.'), findsNothing);
      expect(find.text('Second.'), findsOneWidget);
    });

    testWidgets('an alert sends it away, and is not sent away by one', (
      tester,
    ) async {
      final m = await messenger(tester);
      SnackBar news() => toastBar(
        const ToastBody('Fire near you', tone: ToastTone.error, tinted: true),
        duration: const Duration(seconds: 10),
      );
      m.toast('Saved.', ToastTone.success);
      await settle(tester);
      m.alert(news());
      await settle(tester);
      expect(find.text('Saved.'), findsNothing);
      expect(find.text('Fire near you'), findsOneWidget);

      m.toast('Copied.');
      await settle(tester);
      expect(find.text('Fire near you'), findsOneWidget);
      expect(find.text('Copied.'), findsNothing);
      // It has its own turn after the alert's.
      await tester.pump(const Duration(seconds: 10));
      await settle(tester);
      expect(find.text('Fire near you'), findsNothing);
      expect(find.text('Copied.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
    });
  });

  testWidgets('text has no letter spacing unless its style names one', (
    tester,
  ) async {
    late TextStyle body, field;
    await pump(
      tester,
      Builder(
        builder: (context) {
          body = DefaultTextStyle.of(context).style;
          field = Theme.of(context).textTheme.bodyLarge!;
          return const Text('Words');
        },
      ),
    );
    expect(body.letterSpacing ?? 0, 0);
    expect(field.letterSpacing ?? 0, 0);
  });
}
