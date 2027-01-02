import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../phone_question.dart';

/// The question "Allow RepLiT to access this device's location?", asked once
/// for everyone who wants to know (v2.0.8).
///
/// The map, its blue dot, the alerts, SOS, directions and the location sharing
/// each asked on their own, often in the same second, and only one of them
/// heard the answer, or none ([PhoneQuestion]). Now whoever asks while the
/// question is open waits for that same answer.
abstract final class LocationAsk {
  static Future<LocationPermission>? _open;

  /// The last answer was no.
  static bool _refused = false;

  /// What the person answers, or what the phone allows when it never says.
  ///
  /// [byItself] is for what asks without anyone having done something that
  /// needs the location: a map that opens, the alerts, the app coming back to
  /// the front. After a no they leave it at that until the app is started
  /// again. Android shows the question twice at most, and the second time is
  /// better spent on SOS or directions than on a map that opens again.
  static Future<LocationPermission> request({bool byItself = false}) {
    final open = _open;
    if (open != null) return open;
    if (byItself && _refused) return Geolocator.checkPermission();
    return _open = _ask().whenComplete(() => _open = null);
  }

  static Future<LocationPermission> _ask() async {
    var said = await PhoneQuestion.ask(Geolocator.requestPermission);
    if (said == null) {
      // Never answered. Allowed all the same, or it was not shown: once more.
      final allowed = await Geolocator.checkPermission();
      if (allowed != LocationPermission.denied) return _note(allowed);
      said = await PhoneQuestion.ask(Geolocator.requestPermission);
    }
    return said == null ? Geolocator.checkPermission() : _note(said);
  }

  static LocationPermission _note(LocationPermission answer) {
    _refused =
        answer == LocationPermission.denied ||
        answer == LocationPermission.deniedForever;
    return answer;
  }

  static const MethodChannel _device = MethodChannel('replit/device');

  /// Whether the phone gives the exact location. Android 12 and newer, and
  /// iPhones, let a person share the approximate one only, which is up to 2 km
  /// off (v2.0.17). A phone that does not say has no such choice.
  static Future<bool> isExact() async {
    try {
      return await Geolocator.getLocationAccuracy() !=
          LocationAccuracyStatus.reduced;
    } catch (_) {
      return true;
    }
  }

  /// Asks for the exact location where only the approximate one is allowed;
  /// whether the phone gives it now.
  ///
  /// With [orSettings] the phone's Settings open when there was no question to
  /// answer: after two times "no" Android asks nobody any more.
  static Future<bool> exact({bool orSettings = false}) async {
    if (await isExact()) return true;
    final took = Stopwatch()..start();
    bool? said;
    try {
      said = await PhoneQuestion.ask(_askExact);
    } catch (_) {
      said = false;
    }
    final allowed = said ?? await isExact();
    if (!allowed &&
        orSettings &&
        took.elapsed < const Duration(milliseconds: 400)) {
      await Geolocator.openAppSettings();
    }
    return allowed;
  }

  /// On Android not through the location plugin: that one asks for the
  /// location "all the time" along with it, and Android then shows nothing.
  static Future<bool> _askExact() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return await _device.invokeMethod<bool>('exactLocation') ?? false;
    }
    final now = await Geolocator.requestTemporaryFullAccuracy(
      purposeKey: 'Report',
    );
    return now == LocationAccuracyStatus.precise;
  }

  /// Never asked, for tests.
  @visibleForTesting
  static void reset() {
    _open = null;
    _refused = false;
  }
}
