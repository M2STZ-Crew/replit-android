import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart' show CircleLayer;
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/api/report_queue.dart';
import 'package:replit/api/session.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/location/closed_alerts.dart';
import 'package:replit/location/live_position.dart';
import 'package:replit/location/location_ask.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/location/sos_location.dart';
import 'package:replit/models/active_report.dart';
import 'package:replit/phone_question.dart';
import 'package:replit/screens/call_screen.dart';
import 'package:replit/screens/camera_capture_screen.dart';
import 'package:replit/screens/home_screen.dart';
import 'package:replit/screens/place_pin_screen.dart';
import 'package:replit/screens/sos_report_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/app_map.dart';
import 'package:replit/widgets/design.dart';

import 'citizen_flow_test.dart' show fix, kPixel;
import 'real_font.dart';

/// v2.0.17: a phone that only shares the approximate location sent a fire in
/// Pasay to Makati's stations, 1.4 km off, and said "Location found". Now it
/// asks for the exact one, and where there is none the person who reports
/// puts the fire on the map.
void main() {
  late _Geo geo;
  late _Camera camera;
  late CameraPlatform realCamera;

  /// What Android shows when it is asked for the exact location.
  Future<bool> Function()? onExactAsked;
  late int exactAsked;
  late List<Uri> dialled;

  setUpAll(loadAppFont);

  setUp(() {
    SharedPreferences.setMockInitialValues({ClosedAlerts.offeredKey: true});
    GeolocatorPlatform.instance = geo = _Geo();
    realCamera = CameraPlatform.instance;
    CameraPlatform.instance = camera = _Camera();
    onExactAsked = null;
    exactAsked = 0;
    dialled = [];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('replit/device'), (
      call,
    ) async {
      if (call.method != 'exactLocation') return true;
      exactAsked++;
      return await onExactAsked?.call() ?? false;
    });
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      (call) async {
        if (call.method == 'launch') {
          dialled.add(Uri.parse((call.arguments as Map)['url'] as String));
        }
        return true;
      },
    );
    LocationAsk.reset();
    PhoneQuestion.reset();
    SosLocation.instance.reset();
    LivePosition.instance.here.value = null;
    LivePosition.instance.fix.value = null;
    ActiveReportStore.reset();
    PlaceNames.clear();
    PlaceNames.lookUp = (lat, lng) async =>
        const PlaceName(street: 'Taft Avenue', place: 'Barangay 76, Pasay');
    Session.instance.email = 'm.reyes@gmail.com';
    LanguageChoice.current.value = AppLanguage.en;
  });

  tearDown(() {
    CameraPlatform.instance = realCamera;
    LanguageChoice.current.value = AppLanguage.en;
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> open(
    WidgetTester tester,
    Widget page, {
    Size size = const Size(402, 874),
    (double, double) bars = (0, 0),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    // The phone's own, above and below.
    final (top, bottom) = bars;
    tester.view.padding = FakeViewPadding(top: top, bottom: bottom);
    tester.view.viewPadding = FakeViewPadding(top: top, bottom: bottom);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: page));
    await settle(tester);
  }

  /// The page closed, with what it had running.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(ApiClient.uploadLimit);
  }

  /// What the form sent, by its fields.
  late List<Map<String, String>> sent;
  ApiClient server({bool reachable = true}) {
    sent = [];
    return ApiClient(
      client: MockClient((req) async {
        if (!req.url.path.endsWith('/reports/submit')) {
          return http.Response('[]', 200);
        }
        if (!reachable) throw http.ClientException('no way there');
        final body = utf8.decode(req.bodyBytes, allowMalformed: true);
        sent.add({
          for (final m in RegExp(
            r'name="([^"]+)"\r\n\r\n([^\r]*)\r\n',
          ).allMatches(body))
            m[1]!: m[2]!,
        });
        return Completer<http.Response>().future;
      }),
    );
  }

  Widget form({bool reachable = true}) => SosReportScreen(
    photoBytes: kPixel,
    api: server(reachable: reachable),
  );

  Future<void> press(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await settle(tester);
  }

  final rough = fix(14.5537, 121.0155, accuracy: 2000);
  final exact = fix(14.5401, 121.0012, accuracy: 9);

  group('the search for it', () {
    test('a mast first, then the GPS: it asks again until it is exact', () {
      return _inTime((pass) async {
        geo.says = [rough, fix(14.545, 121.006, accuracy: 640), exact];
        final found = SosLocation.instance.warmUp();
        await pass(const Duration(milliseconds: 10));
        expect(SosLocation.instance.position.value, rough);
        expect(SosLocation.instance.looking.value, isTrue);
        await pass(const Duration(seconds: 1));
        expect(SosLocation.instance.position.value?.accuracy, 640);
        await pass(const Duration(seconds: 2));
        expect(await found, exact);
        expect(SosLocation.instance.looking.value, isFalse);
        expect(geo.fixes, 3);
      });
    });

    test('it ends: a phone that never gets better is asked five times', () {
      return _inTime((pass) async {
        geo.says = [rough];
        Position? found;
        unawaited(SosLocation.instance.warmUp().then((p) => found = p));
        await pass(const Duration(seconds: 12));
        expect(found, isNull);
        await pass(const Duration(seconds: 2));
        expect(found, rough);
        expect(geo.fixes, 5);
        await pass(const Duration(minutes: 1));
        expect(geo.fixes, 5);
        expect(SosLocation.instance.looking.value, isFalse);
      });
    });

    test('only the approximate one is allowed: asking again is no use', () {
      return _inTime((pass) async {
        geo
          ..accuracy = LocationAccuracyStatus.reduced
          ..says = [rough];
        final found = SosLocation.instance.warmUp();
        await pass(const Duration(milliseconds: 10));
        expect(await found, rough);
        expect(geo.fixes, 1);
      });
    });

    test('a rough one never takes the place of an exact one', () {
      return _inTime((pass) async {
        geo.says = [rough];
        SosLocation.instance.position.value = exact;
        final found = SosLocation.instance.warmUp();
        await pass(const Duration(milliseconds: 10));
        expect(await found, exact);
        expect(geo.fixes, 1);
      });
    });

    test('what is wrong, and where the phone lets it be put right', () async {
      final location = SosLocation.instance;
      expect(await location.openSettings(), isFalse);

      geo.serviceOn = false;
      await location.warmUp();
      expect(location.trouble, LocationTrouble.off);
      await location.openSettings();
      expect(geo.opened, ['location']);

      geo
        ..serviceOn = true
        ..permission = LocationPermission.denied;
      await location.warmUp();
      expect(location.trouble, LocationTrouble.refused);
      expect(await location.openSettings(), isFalse, reason: 'it asks again');

      geo.permission = LocationPermission.deniedForever;
      await location.warmUp();
      expect(location.trouble, LocationTrouble.refusedForGood);
      await location.openSettings();
      expect(geo.opened, ['location', 'app']);

      geo
        ..permission = LocationPermission.whileInUse
        ..says = [exact];
      await location.warmUp();
      expect(location.trouble, isNull);
    });
  });

  group('the question for the exact one', () {
    test('a phone that gives it is not asked', () async {
      expect(await LocationAsk.exact(orSettings: true), isTrue);
      expect(exactAsked, 0);
      expect(geo.opened, isEmpty);
    });

    testWidgets('yes', (tester) async {
      geo.accuracy = LocationAccuracyStatus.reduced;
      onExactAsked = () async {
        geo.accuracy = LocationAccuracyStatus.precise;
        return true;
      };
      expect(await LocationAsk.exact(), isTrue);
      expect(exactAsked, 1);
    });

    testWidgets('no more question to answer: Settings, where asked for', (
      tester,
    ) async {
      geo.accuracy = LocationAccuracyStatus.reduced;
      expect(await LocationAsk.exact(), isFalse);
      expect(geo.opened, isEmpty);
      expect(await LocationAsk.exact(orSettings: true), isFalse);
      expect(geo.opened, ['app']);
    });

    testWidgets('a no they gave is a no, and opens nothing', (tester) async {
      geo.accuracy = LocationAccuracyStatus.reduced;
      onExactAsked = () async {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 450)),
        );
        return false;
      };
      expect(await LocationAsk.exact(orSettings: true), isFalse);
      expect(geo.opened, isEmpty);
    });
  });

  group('the form', () {
    testWidgets('a rough place: Send opens the map first, and the pin is what '
        'goes out', (tester) async {
      geo
        ..accuracy = LocationAccuracyStatus.reduced
        ..says = [rough];
      unawaited(SosLocation.instance.warmUp());
      await open(tester, form());
      expect(find.text('Location may be 2 km off'), findsOneWidget);
      expect(find.textContaining('Taft Avenue'), findsNothing);
      expect(find.textContaining('Location locked'), findsNothing);

      await press(tester, 'SEND REPORT');
      expect(sent, isEmpty);
      expect(
        find.text(
          'Your phone only knows it to about 2 km. Move the map until the '
          'pin is on the fire.',
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<CircleLayer>(find.byType(CircleLayer)).circles,
        hasLength(1),
      );

      // Two kilometres in view: the first press only goes closer.
      await tester.drag(find.byType(AppMap), const Offset(0, -60));
      await settle(tester);
      await press(tester, 'USE THIS SPOT');
      await tester.pump(const Duration(seconds: 1));
      expect(sent, isEmpty);
      expect(find.byType(PlacePinScreen), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 600));
      await settle(tester);
      expect(find.textContaining('Taft Avenue'), findsOneWidget);

      await press(tester, 'USE THIS SPOT');
      expect(find.byType(PlacePinScreen), findsNothing);
      final report = sent.single;
      expect(report['place'], 'by_hand');
      expect(report, isNot(contains('device_gps_accuracy_m')));
      final lat = double.parse(report['device_lat']!);
      expect(lat, lessThan(14.5537 - 0.001), reason: 'where the pin was');
      expect(
        find.text('Set on the map · Taft Avenue, Barangay 76'),
        findsOneWidget,
      );
      await close(tester);
    });

    testWidgets('Skip sends what the phone knows, and how rough it is', (
      tester,
    ) async {
      geo
        ..accuracy = LocationAccuracyStatus.reduced
        ..says = [rough];
      unawaited(SosLocation.instance.warmUp());
      await open(tester, form());
      await press(tester, 'SEND REPORT');
      await press(tester, 'SKIP');
      expect(sent.single['device_gps_accuracy_m'], '2000.0');
      expect(sent.single['device_lat'], '14.5537');
      expect(sent.single, isNot(contains('place')));
      await close(tester);
    });

    testWidgets('a map nobody moved says no more than the phone did', (
      tester,
    ) async {
      geo
        ..accuracy = LocationAccuracyStatus.reduced
        ..says = [rough];
      unawaited(SosLocation.instance.warmUp());
      await open(tester, form());
      await press(tester, 'SEND REPORT');
      await press(tester, 'USE THIS SPOT');
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      await press(tester, 'USE THIS SPOT');
      expect(sent.single['device_gps_accuracy_m'], '2000.0');
      expect(sent.single, isNot(contains('place')));
      await close(tester);
    });

    testWidgets('back from the map: nothing went out, and it says so', (
      tester,
    ) async {
      geo
        ..accuracy = LocationAccuracyStatus.reduced
        ..says = [rough];
      unawaited(SosLocation.instance.warmUp());
      await open(tester, form());
      await press(tester, 'SEND REPORT');
      await tester.tap(find.byType(BackWell));
      await settle(tester);
      expect(sent, isEmpty);
      expect(
        find.text('Not sent yet. Set the place on the map first.'),
        findsOneWidget,
      );
      await press(tester, 'SEND REPORT');
      expect(find.byType(PlacePinScreen), findsOneWidget);
      await tester.tap(find.byType(BackWell));
      await settle(tester);
      await close(tester);
    });

    testWidgets('location refused: 911 and the hotlines at once, and the map '
        'in its place', (tester) async {
      geo.permission = LocationPermission.deniedForever;
      unawaited(SosLocation.instance.warmUp());
      await open(tester, form());
      expect(find.text('No location yet'), findsOneWidget);
      await press(tester, 'CALL 911');
      expect(dialled.single.toString(), 'tel:911');
      await press(tester, 'HOTLINES');
      expect(find.byType(CallScreen), findsOneWidget);
      await tester.tap(find.byType(BackWell));
      await settle(tester);

      await press(tester, 'SEND REPORT');
      expect(
        find.textContaining('Your phone does not say where you are.'),
        findsOneWidget,
      );
      expect(find.text('SKIP'), findsNothing);
      // The middle of the map is nobody's fire: it waits for the pin.
      await press(tester, 'USE THIS SPOT');
      await press(tester, 'USE THIS SPOT');
      expect(find.byType(PlacePinScreen), findsOneWidget);

      await tester.drag(find.byType(AppMap), const Offset(-40, 30));
      await settle(tester);
      await press(tester, 'USE THIS SPOT');
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      await press(tester, 'USE THIS SPOT');
      expect(sent.single['place'], 'by_hand');
      await close(tester);
    });

    testWidgets('still looking: the map sends it at once', (tester) async {
      geo.says = null;
      unawaited(SosLocation.instance.warmUp());
      await open(tester, form());
      expect(find.text('Finding your location…'), findsOneWidget);
      await press(tester, 'SEND REPORT');
      expect(find.textContaining('Your report sends right after'), findsOne);
      await press(tester, 'Set on map');
      await tester.drag(find.byType(AppMap), const Offset(0, 80));
      await settle(tester);
      await press(tester, 'USE THIS SPOT');
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      await press(tester, 'USE THIS SPOT');
      expect(sent.single['place'], 'by_hand');
      await tester.pump(SosLocation.freshLimit);
      await close(tester);
    });

    testWidgets('a place that an app made up is sent as one (v2.0.18)', (
      tester,
    ) async {
      geo.says = [
        Position.fromMap({...exact.toJson(), 'is_mocked': true}),
      ];
      unawaited(SosLocation.instance.warmUp());
      await open(tester, form());
      await press(tester, 'SEND REPORT');
      expect(sent.single['place'], 'mocked');
      expect(sent.single['device_gps_accuracy_m'], isNotNull);
      await close(tester);
    });

    testWidgets('an exact place: no map, no more words than before', (
      tester,
    ) async {
      geo.says = [exact];
      unawaited(SosLocation.instance.warmUp());
      await open(tester, form());
      expect(find.text('Set on map'), findsNothing);
      expect(
        find.textContaining('Geotagged, Taft Avenue, Barangay 76'),
        findsOneWidget,
      );
      expect(find.text('CALL 911'), findsNothing);
      await press(tester, 'SEND REPORT');
      expect(sent.single['device_gps_accuracy_m'], '9.0');
      expect(sent.single, isNot(contains('place')));
      await close(tester);
    });

    testWidgets('saved for later with its pin', (tester) async {
      final dir = Directory.systemTemp.createTempSync('exact_place_test');
      addTearDown(() {
        try {
          dir.deleteSync(recursive: true);
        } catch (_) {
          // Windows may still be reading the photo.
        }
      });
      geo.permission = LocationPermission.deniedForever;
      unawaited(SosLocation.instance.warmUp());
      final page = form(reachable: false);
      ReportQueue.instance
        ..reset()
        ..configureForTest(api: server(reachable: false), dir: dir);
      await open(tester, page);
      await press(tester, 'Set on map');
      await tester.drag(find.byType(AppMap), const Offset(0, 80));
      await settle(tester);
      await press(tester, 'USE THIS SPOT');
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      await press(tester, 'USE THIS SPOT');
      await press(tester, 'SEND REPORT');
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await settle(tester);
      }
      final kept = ReportQueue.instance.pending.value.single;
      expect(kept.byHand, isTrue);
      expect(kept.accuracyM, isNull);
      await tester.pumpWidget(const SizedBox());
      ReportQueue.instance.reset();
      await tester.pump(ApiClient.savedReportLimit);
    });
  });

  group('the camera page', () {
    testWidgets('only the approximate location: asked for the exact one before '
        'the camera opens', (tester) async {
      geo
        ..accuracy = LocationAccuracyStatus.reduced
        ..says = [rough];
      final answer = Completer<bool>();
      onExactAsked = () => answer.future;
      await open(tester, const CameraCaptureScreen());
      expect(exactAsked, 1);
      expect(find.byKey(const ValueKey('preview')), findsNothing);
      expect(find.text('Location found'), findsNothing);

      geo
        ..accuracy = LocationAccuracyStatus.precise
        ..says = [exact];
      answer.complete(true);
      await settle(tester);
      expect(find.byKey(const ValueKey('preview')), findsOneWidget);
      expect(find.text('Taft Avenue, Barangay 76'), findsOneWidget);
      await close(tester);
    });

    testWidgets('kept approximate: it says so, and never "Location found"', (
      tester,
    ) async {
      geo
        ..accuracy = LocationAccuracyStatus.reduced
        ..says = [rough];
      await open(tester, const CameraCaptureScreen());
      expect(find.byKey(const ValueKey('preview')), findsOneWidget);
      expect(find.text('Location may be 2 km off'), findsOneWidget);
      expect(
        find.text('You can set the place on the map next.'),
        findsOneWidget,
      );
      expect(find.text('Location found'), findsNothing);
      expect(find.textContaining('14.5537'), findsNothing);
      await close(tester);
    });

    testWidgets('the camera refused for good: Settings, 911 and the hotlines, '
        'and it opens when they are back', (tester) async {
      geo.says = [exact];
      camera.allowed = false;
      await open(tester, const CameraCaptureScreen());
      expect(find.textContaining('Camera permission denied.'), findsOneWidget);
      expect(find.text('RETRY CAMERA'), findsNothing);
      await press(tester, 'CALL 911');
      expect(dialled.single.toString(), 'tel:911');
      expect(find.text('HOTLINES'), findsOneWidget);

      await press(tester, 'OPEN SETTINGS');
      expect(geo.opened, ['app']);
      final binding = tester.binding;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await settle(tester);
      camera.allowed = true;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
      expect(find.byKey(const ValueKey('preview')), findsOneWidget);
      await close(tester);
    });

    testWidgets('refused again while its question is up: it is not asked in '
        'circles', (tester) async {
      geo.says = [exact];
      camera.allowed = false;
      await open(tester, const CameraCaptureScreen());
      final asked = camera.asked;
      // The phone's own question takes the app from the front too.
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
        await settle(tester);
      }
      expect(camera.asked, asked);
      await close(tester);
    });

    testWidgets('location refused for good: a tap opens the settings', (
      tester,
    ) async {
      geo.permission = LocationPermission.deniedForever;
      await open(tester, const CameraCaptureScreen());
      expect(find.text('Location needed'), findsOneWidget);
      await tester.tap(find.textContaining('Tap for settings.'));
      await settle(tester);
      expect(geo.opened, ['app']);
      await close(tester);
    });
  });

  group('the SOS page', () {
    testWidgets('says that the location is only approximate, and a tap puts it '
        'right', (tester) async {
      geo.accuracy = LocationAccuracyStatus.reduced;
      onExactAsked = () async {
        geo.accuracy = LocationAccuracyStatus.precise;
        return true;
      };
      await open(tester, const HomeScreen());
      const says = 'Approximate location — tap to fix';
      expect(find.text(says), findsOneWidget);
      await press(tester, says);
      expect(exactAsked, 1);
      expect(geo.opened, isEmpty);
      expect(find.text(says), findsNothing);
      await close(tester);
    });
  });

  group('fits without scrolling', () {
    const phones = [
      (Size(360, 600), (24.0, 0.0)),
      // With the three buttons at its foot.
      (Size(360, 640), (24.0, 48.0)),
      (Size(360, 690), (24.0, 48.0)),
      (Size(402, 778), (44.0, 24.0)),
      (Size(402, 874), (44.0, 34.0)),
    ];
    for (final language in AppLanguage.values) {
      for (final (size, bars) in phones) {
        final on =
            '${size.width.round()} × ${size.height.round()}, ${language.name}';

        double scrolls(WidgetTester tester) => tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position
            .maxScrollExtent;

        testWidgets('the form without a place, $on', (tester) async {
          LanguageChoice.current.value = language;
          geo.permission = LocationPermission.deniedForever;
          unawaited(SosLocation.instance.warmUp());
          await open(tester, form(), size: size, bars: bars);
          expect(tester.takeException(), isNull);
          expect(find.text(t('Call 911').toUpperCase()), findsOneWidget);
          expect(scrolls(tester), 0);
          await close(tester);
        });

        testWidgets('the form with a rough place, $on', (tester) async {
          LanguageChoice.current.value = language;
          geo
            ..accuracy = LocationAccuracyStatus.reduced
            ..says = [rough];
          unawaited(SosLocation.instance.warmUp());
          await open(tester, form(), size: size, bars: bars);
          expect(tester.takeException(), isNull);
          expect(find.text(t('Set on map')), findsOneWidget);
          expect(scrolls(tester), 0);

          // And the map leaves room for itself.
          await press(tester, t('Send report').toUpperCase());
          expect(tester.takeException(), isNull);
          expect(
            tester.getSize(find.byType(AppMap)).height,
            greaterThan(size.height * 0.5),
          );
          await close(tester);
        });

        testWidgets('the camera page without camera and place, $on', (
          tester,
        ) async {
          LanguageChoice.current.value = language;
          geo.permission = LocationPermission.deniedForever;
          camera.allowed = false;
          await open(
            tester,
            const CameraCaptureScreen(),
            size: size,
            bars: bars,
          );
          expect(tester.takeException(), isNull);
          expect(
            find.text(t('Open settings').toUpperCase()).hitTestable(),
            findsOneWidget,
          );
          expect(
            find.text(t('Call 911').toUpperCase()).hitTestable(),
            findsOneWidget,
          );
          await close(tester);
        });
      }
    }
  });
}

/// A phone's location: what it says, one after the other (the last one from
/// then on), or nothing at all when [says] is null.
class _Geo extends GeolocatorPlatform {
  bool serviceOn = true;
  LocationPermission permission = LocationPermission.whileInUse;
  LocationAccuracyStatus accuracy = LocationAccuracyStatus.precise;
  List<Position>? says;
  int fixes = 0;

  /// The pages of the phone's Settings that were opened.
  final List<String> opened = [];

  @override
  Future<bool> isLocationServiceEnabled() async => serviceOn;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async => permission;

  @override
  Future<LocationAccuracyStatus> getLocationAccuracy() async => accuracy;

  @override
  Future<bool> openAppSettings() async {
    opened.add('app');
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    opened.add('location');
    return true;
  }

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => null;

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) {
    final all = says;
    if (all == null) {
      final late = Completer<Position>();
      final limit = locationSettings?.timeLimit;
      if (limit != null) {
        Timer(limit, () => late.completeError(TimeoutException('no fix')));
      }
      return late.future;
    }
    return Future.value(all[fixes++ < all.length ? fixes - 1 : all.length - 1]);
  }

  @override
  Stream<ServiceStatus> getServiceStatusStream() => const Stream.empty();

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      const Stream.empty();
}

class _Camera extends CameraPlatform {
  bool allowed = true;
  int asked = 0;

  final _ready = StreamController<CameraInitializedEvent>.broadcast();
  final _errors = StreamController<CameraErrorEvent>.broadcast();

  @override
  Future<List<CameraDescription>> availableCameras() async => const [
    CameraDescription(
      name: 'back',
      lensDirection: CameraLensDirection.back,
      sensorOrientation: 90,
    ),
  ];

  @override
  Future<int> createCameraWithSettings(
    CameraDescription cameraDescription,
    MediaSettings? mediaSettings,
  ) async {
    asked++;
    if (!allowed) {
      throw CameraException(
        'CameraAccessDenied',
        'Camera access permission was denied.',
      );
    }
    return 1;
  }

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) =>
      _ready.stream;

  @override
  Stream<CameraErrorEvent> onCameraError(int cameraId) => _errors.stream;

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() =>
      const Stream.empty();

  @override
  Future<void> initializeCamera(
    int cameraId, {
    ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown,
  }) async => _ready.add(
    CameraInitializedEvent(
      cameraId,
      1280,
      720,
      ExposureMode.auto,
      true,
      FocusMode.auto,
      true,
    ),
  );

  @override
  Widget buildPreview(int cameraId) =>
      const SizedBox.expand(key: ValueKey('preview'));

  @override
  Future<void> dispose(int cameraId) async {}
}

/// [body] in a test's own time: [pass] lets some of it go by.
Future<void> _inTime(
  Future<void> Function(Future<void> Function(Duration) pass) body,
) async {
  final binding = TestWidgetsFlutterBinding.instance;
  await binding.runTest(() async {
    await body((time) => binding.pump(time));
  }, () {});
  binding.postTest();
}
