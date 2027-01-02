import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:replit/alerts/ringer.dart';
import 'package:replit/api/api_cache.dart';
import 'package:replit/api/live_hub.dart';
import 'package:replit/location/last_place.dart';
import 'package:replit/screens/splash_screen.dart';
import 'package:replit/sound/hold_tone.dart';
import 'package:replit/widgets/you_are_here.dart';

/// Runs before every test file.
///
/// flutter_test answers every HTTP request itself, and a WebSocket handshake
/// cannot survive that stand-in — it fails outside anything the app can catch.
/// So the app's one socket is replaced with one that connects, greets and then
/// says nothing: no channel ever goes live, and every screen polls, exactly as
/// it does on a phone whose socket is down. Tests of the socket itself
/// (live_hub_test.dart) build their own [LiveHub], and screen tests that need
/// live messages hand the screen a fake feed.
///
/// Likewise there is no compass under test: every map's blue dot gets one that
/// says nothing, and you_are_here_test.dart feeds its own. Its position is the
/// app's own (v2.0.3): with none here, two streams open at once went unseen.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // A new one each time: a test may end before its connection is through.
  setUp(
    () => LiveHub.instance = LiveHub(connect: (_, _) async => _SilentWire()),
  );
  MapLocationSource.headings = () => const Stream.empty();
  // Nor a speaker for the tone under the SOS button (v2.0.9).
  HoldTone.onHeard = (_) {};
  // The splash hands over by the test's clock, however slow the machine is.
  SplashScreen.stopwatch = _StoppedWatch.new;
  // Every test starts with no answers kept from the one before (ApiCache).
  setUp(ApiCache.instance.reset);
  // ...and as a phone that has never had a fix: the map starts on Pasay
  // unless a test gives it a last spot (LastPlace).
  setUp(LastPlace.reset);
  // ...and with no alert ringing from the test before (v2.0.12).
  setUp(() => Ringer.instance = Ringer());
  await testMain();
}

class _StoppedWatch extends Stopwatch {
  @override
  void start() {}
}

class _SilentWire implements LiveWire {
  final StreamController<dynamic> _frames = StreamController()
    ..add('{"type": "connected"}');

  @override
  Stream<dynamic> get frames => _frames.stream;

  @override
  void send(String text) {}

  @override
  Future<void> close() => _frames.close();
}
