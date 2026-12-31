import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/alerts/touch.dart';
import 'package:replit/screens/camera_capture_screen.dart';
import 'package:replit/screens/home_screen.dart';
import 'package:replit/sound/hold_tone.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/sos_beat.dart';

import 'hold.dart';

/// v2.0.9, 25 Dec 2026: "if they are on the SOS button page the whole circle
/// SOS button pulse too", and "when the sos button is holding, it has a
/// minimal vibration which is called continuous haptic feedback … with a sound
/// pitch-rising synth tone".
void main() {
  late List<String> told;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    told = [];
    Touch.onFelt = told.add;
    HoldTone.onHeard = (what) => told.add('tone $what');
  });
  tearDown(() {
    Touch.onFelt = null;
    HoldTone.onHeard = (_) {};
  });

  Future<void> open(WidgetTester tester, {bool still = false}) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    if (still) {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
    }
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const HomeScreen()),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }

  Finder dial() => find.byWidgetPredicate(
    (w) =>
        w is Semantics && (w.properties.label ?? '').startsWith('SOS. Press'),
  );
  SosWaves waves(WidgetTester tester) =>
      tester
              .widget<CustomPaint>(find.byKey(const ValueKey('sos-waves')))
              .painter!
          as SosWaves;

  Future<void> run(WidgetTester tester, int ms) async {
    for (var i = 0; i < ms; i += 50) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('the whole circle beats, in step with the pill in the bar', (
    tester,
  ) async {
    await open(tester);
    final pill =
        tester
                .widget<CustomPaint>(find.byKey(const ValueKey('nav-waves')))
                .painter!
            as SosWaves;
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 90));
      expect(waves(tester).beat.value, pill.beat.value);
    }
    // The face itself swells, by a twentieth.
    final face = find.ancestor(
      of: find.text('SOS').first,
      matching: find.byType(SosSwell),
    );
    var most = 1.0;
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 40));
      final scale = tester
          .widget<Transform>(
            find.descendant(of: face, matching: find.byType(Transform)).first,
          )
          .transform
          .getMaxScaleOnAxis();
      if (scale > most) most = scale;
    }
    expect(most, closeTo(1.05, 0.004));
  });

  testWidgets('the waves fade out before they reach the words under it', (
    tester,
  ) async {
    await open(tester);
    final painter = waves(tester);
    final circle = tester.getRect(find.byKey(const ValueKey('sos-waves')));
    final words = tester.getRect(find.text('Hold 2 seconds to send'));
    expect(words.top - circle.bottom, painter.under);

    // Drawn as it is on the page, with 70 px of room around the button.
    const room = 70;
    final wide = circle.width.round() + 2 * room;
    final beat = ValueNotifier(0.0);
    addTearDown(beat.dispose);
    var highest = wide, lowest = 0;
    await tester.runAsync(() async {
      for (beat.value = 0; beat.value < 1; beat.value += 0.05) {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder)
          ..translate(room.toDouble(), room.toDouble());
        SosWaves(
          beat: beat,
          color: painter.color,
          near: painter.near,
          far: painter.far,
          under: painter.under,
        ).paint(canvas, circle.size);
        final picture = recorder.endRecording();
        final image = await picture.toImage(wide, wide);
        final pixels = (await image.toByteData())!.buffer.asUint8List();
        for (var y = 0; y < wide; y++) {
          for (var x = 0; x < wide; x++) {
            if (pixels[(y * wide + x) * 4 + 3] < 8) continue;
            if (y < highest) highest = y;
            if (y > lowest) lowest = y;
          }
        }
        image.dispose();
        picture.dispose();
      }
    });
    expect(room - highest, greaterThan(50), reason: 'above, they go far out');
    final below = lowest - room - circle.height;
    expect(below, greaterThan(30));
    expect(below, lessThan(words.top - circle.bottom));
  });

  testWidgets('holding hums and sounds; two seconds open the camera', (
    tester,
  ) async {
    await open(tester);
    final thumb = await tester.startGesture(tester.getCenter(dial()));
    await tester.pump();
    expect(told, ['hum', 'tone start']);
    await run(tester, 1900);
    expect(find.byType(CameraCaptureScreen), findsNothing);
    expect(told, ['hum', 'tone start']);
    await run(tester, 200);
    expect(told, ['hum', 'tone start', 'held', 'tone bells']);
    // The thumb lifts: the bells ring on.
    await thumb.up();
    await run(tester, 600);
    expect(told, ['hum', 'tone start', 'held', 'tone bells']);
    expect(find.byType(CameraCaptureScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a scroll that starts on the dial, on a small phone, is one', (
    tester,
  ) async {
    await open(tester);
    // Shorter than any phone: the dial makes room first (v2.0.16).
    tester.view.physicalSize = const Size(360, 480);
    await tester.pump(const Duration(milliseconds: 300));
    final finger = await scrollFrom(tester, dial(), by: const Offset(0, -80));
    expect(
      tester.state<ScrollableState>(find.byType(Scrollable).first).position,
      isA<ScrollPosition>().having(
        (p) => p.pixels,
        'scrolled',
        greaterThan(40),
      ),
    );
    await finger.up();
    await run(tester, 2500);
    expect(find.byType(CameraCaptureScreen), findsNothing);
    expect(told, ['hum', 'tone start', 'hush', 'tone stop']);
  });

  testWidgets('the smaller dial of a short phone is held alike (v2.0.16)', (
    tester,
  ) async {
    await open(tester);
    tester.view.physicalSize = const Size(360, 600);
    await tester.pump(const Duration(milliseconds: 300));
    final circle = tester.getRect(dial());
    expect(circle.width, lessThan(250));
    // A thumb near its edge, which drifts across.
    final thumb = await tester.startGesture(
      circle.center + Offset(circle.width * 0.4, 0),
    );
    await run(tester, 600);
    await thumb.moveBy(Offset(-circle.width * 0.8, 10));
    await run(tester, 1500);
    expect(told, ['hum', 'tone start', 'held', 'tone bells']);
    await thumb.up();
    await run(tester, 600);
    expect(find.byType(CameraCaptureScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('letting go early ends the hum and the tone', (tester) async {
    await open(tester);
    final thumb = await tester.startGesture(tester.getCenter(dial()));
    await run(tester, 900);
    await thumb.up();
    await tester.pump();
    expect(told, ['hum', 'tone start', 'hush', 'tone stop']);
    await run(tester, 2500);
    expect(find.byType(CameraCaptureScreen), findsNothing);
    expect(told, hasLength(4));
  });

  testWidgets('a thumb may drift over the dial; off it, the hold ends', (
    tester,
  ) async {
    await open(tester);
    // 3 mm lost it up to v2.0.8.
    var thumb = await tester.startGesture(tester.getCenter(dial()));
    await run(tester, 600);
    await thumb.moveBy(const Offset(45, 60));
    await run(tester, 600);
    await thumb.moveBy(const Offset(-120, -30));
    await run(tester, 900);
    expect(told, ['hum', 'tone start', 'held', 'tone bells']);
    await thumb.up();
    await run(tester, 600);
    expect(find.byType(CameraCaptureScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    told.clear();
    await open(tester);
    thumb = await tester.startGesture(tester.getCenter(dial()));
    await run(tester, 600);
    await thumb.moveBy(const Offset(0, 260));
    await tester.pump();
    expect(told, ['hum', 'tone start', 'hush', 'tone stop']);
    await run(tester, 2000);
    await thumb.up();
    expect(find.byType(CameraCaptureScreen), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('under a thumb the circle rests, and beats again after', (
    tester,
  ) async {
    await open(tester);
    double shown() => tester
        .widget<AnimatedOpacity>(
          find
              .ancestor(
                of: find.byKey(const ValueKey('sos-waves')),
                matching: find.byType(AnimatedOpacity),
              )
              .first,
        )
        .opacity;
    expect(shown(), 1);
    final thumb = await tester.startGesture(tester.getCenter(dial()));
    await run(tester, 200);
    expect(shown(), 0);
    await thumb.up();
    await run(tester, 200);
    expect(shown(), 1);
  });

  testWidgets('the page goes while a thumb is down: silence', (tester) async {
    await open(tester);
    await tester.startGesture(tester.getCenter(dial()));
    await run(tester, 300);
    await tester.pumpWidget(const SizedBox());
    expect(told, ['hum', 'tone start', 'hush', 'tone stop']);
  });

  // Until v2.0.8 Flutter cut the hold to a tenth of a second on these phones:
  // a touch opened the camera.
  testWidgets('with animations removed it is still two seconds, and still', (
    tester,
  ) async {
    await open(tester, still: true);
    expect(waves(tester).still, isTrue);
    expect(waves(tester).beat.value, 0);
    final thumb = await tester.startGesture(tester.getCenter(dial()));
    await run(tester, 1900);
    expect(find.byType(CameraCaptureScreen), findsNothing);
    await thumb.up();
    await run(tester, 300);
    expect(told, ['hum', 'tone start', 'hush', 'tone stop']);
  });

  group('the recording', () {
    test('climbs for the two seconds of the hold, and rings after', () {
      final wav = File('assets/sounds/hold_tone.wav').readAsBytesSync();
      final head = ByteData.sublistView(wav);
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      final rate = head.getUint32(24, Endian.little);
      expect(head.getUint16(22, Endian.little), 1, reason: 'mono');
      final seconds = (wav.length - 44) / 2 / rate;
      expect(seconds, greaterThan(kSosHold.inMilliseconds / 1000 + 0.3));
      expect(seconds, lessThan(3));
      expect(wav.length, lessThan(130 * 1024));

      // The pitch: after how many samples the wave looks like itself again.
      double pitch(double from) {
        final first = (from * rate).round();
        double at(int i) =>
            head.getInt16(44 + 2 * (first + i), Endian.little).toDouble();
        final alike = <int, double>{};
        for (var lag = rate ~/ 1000; lag <= rate ~/ 150; lag++) {
          var both = 0.0, one = 0.0, other = 0.0;
          for (var i = 0; i < 600; i++) {
            final a = at(i), b = at(i + lag);
            both += a * b;
            one += a * a;
            other += b * b;
          }
          alike[lag] = both / math.sqrt(one * other);
        }
        final best = alike.values.reduce(math.max);
        final lag = alike.keys.firstWhere(
          (lag) =>
              alike[lag]! > best * 0.96 &&
              alike[lag]! >= (alike[lag - 1] ?? 0) &&
              alike[lag]! >= (alike[lag + 1] ?? 0),
        );
        return rate / lag;
      }

      // Two octaves up, from the G under middle C, and never down.
      expect(pitch(0.02), closeTo(200, 20));
      var last = 0.0;
      for (final at in [0.2, 0.6, 1.0, 1.4, 1.8]) {
        final now = pitch(at);
        expect(now, greaterThan(last * 1.1), reason: 'at $at s');
        last = now;
      }
      expect(last, inInclusiveRange(600, 800));
    });

    test('is in the app', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final data = await rootBundle.load('assets/${HoldTone.asset}');
      expect(data.lengthInBytes, greaterThan(50 * 1024));
    });
  });

  group('on Android', () {
    const device = MethodChannel('replit/device');

    testWidgets('the phone is asked for one vibration of two seconds', (
      tester,
    ) async {
      final asked = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(device, (
        call,
      ) async {
        asked.add('${call.method} ${call.arguments ?? ''}'.trim());
        return true;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          device,
          null,
        ),
      );
      Touch.hum(kSosHold);
      Touch.hush();
      Touch.sent();
      Touch.problem();
      Touch.held();
      Touch.tick();
      Touch.firm();
      await tester.pump();
      expect(asked, [
        'hum {ms: 2000}',
        'hush',
        'touch {name: sent}',
        'touch {name: problem}',
        'touch {name: held}',
        'touch {name: tick}',
        'touch {name: firm}',
      ]);
    });
  });
}
