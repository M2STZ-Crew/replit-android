import 'dart:async';
import 'dart:convert';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/api/push_service.dart';
import 'package:replit/api/session.dart';
import 'package:replit/location/closed_alerts.dart';
import 'package:replit/location/live_position.dart';
import 'package:replit/location/location_ask.dart';
import 'package:replit/location/responder_tracker.dart';
import 'package:replit/location/sos_location.dart';
import 'package:replit/phone_question.dart';
import 'package:replit/screens/camera_capture_screen.dart';
import 'package:replit/screens/map_screen.dart';
import 'package:replit/screens/place_pin_screen.dart';
import 'package:replit/screens/sos_report_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/design.dart' show BackWell;
import 'package:replit/widgets/skeleton.dart';
import 'package:replit/widgets/toast.dart';

import 'android_questions.dart';
import 'caching_geo.dart' show at;
import 'citizen_flow_test.dart' show kPixel;

/// v2.0.8 (25 Dec 2026): the answer to a permission question reaches everyone
/// who asked. Found checking 2.0.7: on a first start the map, its dot and the
/// alerts asked at the same time, nobody heard the answer, and SEND REPORT
/// waited for ever.
void main() {
  late AndroidQuestions phone;
  late AndroidGeo geo;

  setUp(() {
    SharedPreferences.setMockInitialValues({ClosedAlerts.offeredKey: true});
    phone = AndroidQuestions();
    GeolocatorPlatform.instance = geo = AndroidGeo(phone);
    LocationAsk.reset();
    PhoneQuestion.reset();
    SosLocation.instance.reset();
    LivePosition.instance.here.value = null;
    LivePosition.instance.fix.value = null;
  });

  /// Lets everything that waits for nothing but its turn go on.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  ApiClient api([Future<http.Response> Function(http.Request)? answer]) =>
      ApiClient(
        client: MockClient(answer ?? (_) async => http.Response('[]', 200)),
      );

  Future<void> open(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: page));
    await settle(tester);
  }

  /// The page closed, with what it had running.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  group('one question for the location', () {
    testWidgets('everyone who asks at once hears the one answer', (
      tester,
    ) async {
      final heard = <LocationPermission>[];
      for (final byItself in [true, true, false, true]) {
        unawaited(LocationAsk.request(byItself: byItself).then(heard.add));
      }
      await settle(tester);
      expect(phone.shown, ['location']);
      expect(geo.asked, 1);
      expect(heard, isEmpty, reason: 'the question is still on the screen');

      phone.answer(allow: true);
      await settle(tester);
      expect(heard, List.filled(4, LocationPermission.whileInUse));
      expect(phone.swallowed, isEmpty);
    });

    testWidgets('it is not timed: the person may take a minute', (
      tester,
    ) async {
      LocationPermission? heard;
      unawaited(LocationAsk.request().then((p) => heard = p));
      await tester.pump(const Duration(minutes: 1));
      expect(heard, isNull);
      expect(geo.asked, 1);
      phone.answer(allow: false);
      await settle(tester);
      expect(heard, LocationPermission.denied);
    });

    testWidgets('it waits for the question before it, then comes up', (
      tester,
    ) async {
      // As on a first start: the notifications' question is open.
      final notifications = Completer<bool>();
      unawaited(
        PhoneQuestion.ask(() {
          phone.show('notifications', notifications.complete);
          return notifications.future;
        }),
      );
      LocationPermission? heard;
      unawaited(LocationAsk.request(byItself: true).then((p) => heard = p));
      await settle(tester);
      expect(phone.shown, ['notifications']);
      expect(phone.swallowed, isEmpty);

      phone.answer(allow: true);
      await settle(tester);
      expect(phone.shown, ['notifications', 'location']);

      phone.answer(allow: true);
      await settle(tester);
      expect(heard, LocationPermission.whileInUse);
    });

    testWidgets('swallowed by a question that is not the app’s to order, it '
        'comes up once more after it', (tester) async {
      phone.show('another', (_) {});
      LocationPermission? heard;
      unawaited(LocationAsk.request().then((p) => heard = p));
      await tester.pump(const Duration(seconds: 30));
      expect(phone.swallowed, ['location']);
      expect(heard, isNull);

      phone.answer(allow: true);
      await tester.pump(PhoneQuestion.goneAfter);
      await settle(tester);
      expect(phone.shown, ['another', 'location']);

      phone.answer(allow: true);
      await settle(tester);
      expect(heard, LocationPermission.whileInUse);
    });

    testWidgets('an answer that never comes is read from the phone', (
      tester,
    ) async {
      // The plugin says nothing, twice, and shows nothing.
      GeolocatorPlatform.instance = _Silent();
      LocationPermission? heard;
      unawaited(LocationAsk.request().then((p) => heard = p));
      await tester.pump(PhoneQuestion.neverShownAfter);
      await tester.pump(PhoneQuestion.neverShownAfter);
      await settle(tester);
      expect(heard, LocationPermission.denied);

      // And the next question is not held up by it.
      GeolocatorPlatform.instance = geo;
      unawaited(LocationAsk.request().then((p) => heard = p));
      await settle(tester);
      expect(phone.shown, ['location']);
      phone.answer(allow: true);
      await settle(tester);
      expect(heard, LocationPermission.whileInUse);
    });

    testWidgets('a question that fails says so to everyone, and the next one '
        'can be asked', (tester) async {
      GeolocatorPlatform.instance = _Failing();
      final failed = <Object>[];
      for (var i = 0; i < 2; i++) {
        unawaited(
          LocationAsk.request().then<void>((_) {}, onError: failed.add),
        );
      }
      await settle(tester);
      expect(failed, hasLength(2));

      GeolocatorPlatform.instance = geo;
      unawaited(LocationAsk.request());
      await settle(tester);
      expect(phone.shown, ['location']);
      phone.answer(allow: true);
      await settle(tester);
    });

    testWidgets('after a no, only something that needs it asks again', (
      tester,
    ) async {
      unawaited(LocationAsk.request(byItself: true));
      await settle(tester);
      phone.answer(allow: false);
      await settle(tester);

      // A map opens again, the app comes back to the front.
      LocationPermission? heard;
      unawaited(LocationAsk.request(byItself: true).then((p) => heard = p));
      await settle(tester);
      expect(heard, LocationPermission.denied);
      expect(phone.shown, ['location']);

      // SOS.
      unawaited(LocationAsk.request().then((p) => heard = p));
      await settle(tester);
      expect(phone.shown, ['location', 'location']);
      phone.answer(allow: true);
      await settle(tester);
      expect(heard, LocationPermission.whileInUse);
    });
  });

  testWidgets('coming back to the app after a no does not ask again', (
    tester,
  ) async {
    Session.instance.setTokens(accessToken: 'a1', refreshToken: 'r1');
    addTearDown(Session.instance.clear);
    // Signed in: the alerts want to know where the phone is.
    unawaited(PushService.instance.refreshLocation());
    await settle(tester);
    expect(phone.shown, ['location']);
    phone.answer(allow: false);
    await settle(tester);

    // Each return to SOS wants to know again.
    unawaited(PushService.instance.refreshLocation());
    await settle(tester);
    expect(phone.shown, ['location']);
    // Past the wait for an answer after the app is back.
    await tester.pump(PhoneQuestion.goneAfter);
  });

  group('the map on a first start', () {
    /// The list under the map, before anything is known.
    Finder checking() => find.byWidgetPredicate(
      (w) => w is SkeletonShimmer && w.label == 'Checking what is happening…',
    );

    testWidgets('one question, and "Don’t allow" is said on the map', (
      tester,
    ) async {
      // The alerts ask in the same moment as the map and its dot.
      unawaited(LocationAsk.request(byItself: true));
      await open(tester, MapScreen(api: api()));
      expect(phone.shown, ['location']);
      expect(phone.swallowed, isEmpty);
      expect(checking(), findsOneWidget);

      phone.answer(allow: false);
      await settle(tester);
      expect(
        find.text(
          'Location permission is off. Allow it to see the nearest first.',
        ),
        findsOneWidget,
      );
      expect(checking(), findsNothing);
      expect(phone.shown, ['location'], reason: 'asked once, not again');
      await close(tester);
    });

    testWidgets('allowed, it goes to where the person is', (tester) async {
      geo.here = at(14.5378);
      await open(tester, MapScreen(api: api()));
      phone.answer(allow: true);
      await settle(tester);
      expect(find.text('GPS accurate to 6 m'), findsOneWidget);
      await close(tester);
    });

    testWidgets('after a no, a tap on "Location off" asks again', (
      tester,
    ) async {
      geo.here = at(14.5378);
      await open(tester, MapScreen(api: api()));
      phone.answer(allow: false);
      await settle(tester);

      await tester.tap(find.text('LOCATION OFF'));
      await settle(tester);
      expect(phone.shown, ['location', 'location']);
      phone.answer(allow: true);
      await settle(tester);
      expect(find.text('GPS accurate to 6 m'), findsOneWidget);
      await close(tester);
    });
  });

  group('SOS', () {
    late CameraPlatform realCamera;
    late _AskingCamera camera;

    setUp(() {
      realCamera = CameraPlatform.instance;
      CameraPlatform.instance = camera = _AskingCamera(phone);
    });
    tearDown(() => CameraPlatform.instance = realCamera);

    testWidgets('neither allowed yet: the location first, then the camera', (
      tester,
    ) async {
      geo.here = at(14.5378);
      await open(tester, const CameraCaptureScreen());
      expect(phone.shown, ['location']);

      phone.answer(allow: true);
      await settle(tester);
      expect(phone.shown, ['location', 'camera']);
      expect(phone.swallowed, isEmpty);

      phone.answer(allow: true);
      await settle(tester);
      expect(find.text('CAMERA UNAVAILABLE'), findsNothing);
      expect(find.byKey(const ValueKey('preview')), findsOneWidget);
      expect(find.textContaining('14.5378'), findsOneWidget);
      await close(tester);
    });

    testWidgets('location refused: the camera still asks and opens', (
      tester,
    ) async {
      await open(tester, const CameraCaptureScreen());
      phone.answer(allow: false);
      await settle(tester);
      expect(phone.shown, ['location', 'camera']);
      phone.answer(allow: true);
      await settle(tester);
      expect(find.byKey(const ValueKey('preview')), findsOneWidget);
      expect(
        find.textContaining('Location permission is off.'),
        findsOneWidget,
      );
      await close(tester);
    });

    testWidgets('both allowed: the camera opens at once, with no question', (
      tester,
    ) async {
      geo
        ..permission = LocationPermission.whileInUse
        ..here = at(14.5378);
      camera.allowed = true;
      await open(tester, const CameraCaptureScreen());
      expect(phone.shown, isEmpty);
      expect(find.byKey(const ValueKey('preview')), findsOneWidget);
      await close(tester);
    });

    testWidgets('a location service that does not answer never holds the '
        'camera up', (tester) async {
      GeolocatorPlatform.instance = _Stuck();
      camera.allowed = true;
      await open(tester, const CameraCaptureScreen());
      expect(find.byKey(const ValueKey('preview')), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(find.byKey(const ValueKey('preview')), findsOneWidget);
      await close(tester);
    });

    testWidgets('SEND REPORT goes out though the map and its dot asked at the '
        'same time', (tester) async {
      geo.here = at(14.5378);
      // What the opened page of a fire does: its map's dot, and the fresh fix.
      unawaited(LocationAsk.request(byItself: true));
      unawaited(SosLocation.instance.warmUp());
      await settle(tester);
      phone.answer(allow: true);
      await settle(tester);

      http.Request? sent;
      await open(
        tester,
        SosReportScreen(
          photoBytes: kPixel,
          api: api((req) {
            sent = req;
            return Completer<http.Response>().future;
          }),
        ),
      );
      await tester.tap(find.text('SEND REPORT'));
      await settle(tester);
      expect(sent, isNotNull);
      expect(
        utf8.decode(sent!.bodyBytes, allowMalformed: true),
        contains('14.5378'),
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(ApiClient.uploadLimit);
    });

    testWidgets('SEND REPORT never waits for ever: it leads to the map, and '
        'can be pressed again', (tester) async {
      final stuck = _Stuck()..allowed = true;
      GeolocatorPlatform.instance = stuck;
      http.Request? sent;
      await open(
        tester,
        SosReportScreen(
          photoBytes: kPixel,
          api: api((req) {
            sent = req;
            return Completer<http.Response>().future;
          }),
        ),
      );
      await tester.tap(find.text('SEND REPORT'));
      await settle(tester);
      expect(find.textContaining('Your report sends right after'), findsOne);

      await tester.pump(SosLocation.reportLimit);
      await settle(tester);
      expect(sent, isNull);
      // Since v2.0.17 the place can be set by hand; they go back without one.
      expect(find.byType(PlacePinScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byType(BackWell));
      await settle(tester);
      expect(sent, isNull);
      expect(find.text('SEND REPORT'), findsOneWidget);
      expect(
        find.text('Not sent yet. Set the place on the map first.'),
        findsOneWidget,
      );

      // The message is above the button, not on it. The phone has come to
      // its senses, and the next press looks afresh.
      expect(
        tester.getRect(find.byType(ToastBody)).bottom,
        lessThan(tester.getRect(find.text('SEND REPORT')).top),
      );
      GeolocatorPlatform.instance = geo
        ..permission = LocationPermission.whileInUse
        ..here = at(14.5378);
      await tester.tap(find.text('SEND REPORT'));
      await settle(tester);
      expect(sent, isNotNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(ApiClient.uploadLimit);
    });

    testWidgets('it sends the place it knew a while ago rather than nothing', (
      tester,
    ) async {
      GeolocatorPlatform.instance = _Stuck()..allowed = true;
      Position? sent;
      final pending = SosLocation.instance.warmUp();
      unawaited(pending);
      SosLocation.instance.position.value = at(14.5);
      unawaited(SosLocation.instance.forReport().then((p) => sent = p));
      await tester.pump(SosLocation.reportLimit);
      await settle(tester);
      expect(sent?.latitude, 14.5);
    });
  });

  group('"I am going"', () {
    testWidgets('asks once for a run, though its page reads the fire again '
        'every few seconds', (tester) async {
      final tracker = ResponderTracker.instance;
      addTearDown(tracker.stop);
      for (var i = 0; i < 2; i++) {
        unawaited(tracker.start(incidentId: 'a1', dispatchId: 'd1'));
        await settle(tester);
      }
      expect(phone.shown, ['location']);
      phone.answer(allow: false);
      await settle(tester);
      expect(tracker.isSharing, isFalse);

      unawaited(tracker.start(incidentId: 'a1', dispatchId: 'd1'));
      await settle(tester);
      expect(phone.shown, ['location'], reason: 'refused for this run');

      unawaited(tracker.start(incidentId: 'a2', dispatchId: 'd2'));
      await settle(tester);
      expect(phone.shown, ['location', 'location'], reason: 'a new run');
      phone.answer(allow: false);
      await settle(tester);
    });
  });

  group('alerts with the app closed', () {
    setUp(() => ClosedAlerts.availableOverride = true);
    tearDown(() {
      ClosedAlerts.availableOverride = null;
      ClosedAlerts.syncOverride = null;
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('an answer Android never gives does not hold the row up', (
      tester,
    ) async {
      geo.permission = LocationPermission.whileInUse;
      ClosedAlerts.syncOverride = () async {};
      // permission_handler: asked, and silent.
      const channel = MethodChannel('flutter.baseflow.com/permissions/methods');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (_) => Completer<Object?>().future,
      );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      bool? on;
      await open(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => on = await ClosedAlerts.ask(context),
            child: const Text('Turn on'),
          ),
        ),
      );
      await tester.tap(find.text('Turn on'));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Allow'));
      await tester.pump(const Duration(seconds: 1));
      expect(on, isNull);
      await tester.pump(PhoneQuestion.neverShownAfter);
      await settle(tester);
      expect(on, isFalse);
    });
  });
}

/// A plugin that never answers and shows nothing.
class _Silent extends GeolocatorPlatform {
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.denied;

  @override
  Future<LocationPermission> requestPermission() =>
      Completer<LocationPermission>().future;
}

/// A phone without a window to ask in.
class _Failing extends GeolocatorPlatform {
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.denied;

  @override
  Future<LocationPermission> requestPermission() async =>
      throw const ActivityMissingException('no activity');
}

/// A phone whose location service answers nothing at all.
class _Stuck extends GeolocatorPlatform {
  bool allowed = false;

  @override
  Future<bool> isLocationServiceEnabled() => Completer<bool>().future;

  @override
  Future<LocationPermission> checkPermission() async =>
      allowed ? LocationPermission.whileInUse : LocationPermission.denied;

  @override
  Future<Position?> getLastKnownPosition({bool forceLocationManager = false}) =>
      Completer<Position?>().future;
}

/// The phone's camera. It asks for itself as it opens, as Android's plugin
/// does, and takes a swallowed question for a no.
class _AskingCamera extends CameraPlatform {
  _AskingCamera(this.phone);

  final AndroidQuestions phone;
  bool allowed = false;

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
    if (!allowed) {
      final answer = Completer<bool>();
      final up = phone.show('camera', answer.complete);
      allowed = up && await answer.future;
      if (!allowed) {
        throw CameraException(
          'CameraAccessDenied',
          'Camera access permission was denied.',
        );
      }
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
