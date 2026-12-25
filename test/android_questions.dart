import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';

/// Android's way with permission questions, as measured on 25 Dec 2026: one is
/// on the screen at a time. A second one asked meanwhile is answered at once,
/// with nothing, and never shown.
class AndroidQuestions {
  /// What came up on the screen, in order.
  final List<String> shown = [];

  /// What was asked while another question was open, and so never came up.
  final List<String> swallowed = [];

  void Function(bool allowed)? _answered;

  bool get open => _answered != null;

  /// Whether the question came up. If so the app is no longer in front.
  bool show(String what, void Function(bool allowed) answered) {
    if (open) {
      swallowed.add(what);
      return false;
    }
    shown.add(what);
    _answered = answered;
    _app(AppLifecycleState.inactive);
    return true;
  }

  /// The person taps "While using the app", or "Don't allow". The app hears
  /// the answer first, and is in front again after that.
  void answer({required bool allow}) {
    final answered = _answered!;
    _answered = null;
    answered(allow);
    _app(AppLifecycleState.resumed);
  }

  static void _app(AppLifecycleState state) =>
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(state);
}

/// geolocator_android 5.3.0: it remembers whoever asked last, and forgets them
/// as soon as any answer arrives, the empty one of a swallowed question too.
class AndroidGeo extends GeolocatorPlatform {
  AndroidGeo(this.phone);

  final AndroidQuestions phone;

  LocationPermission permission = LocationPermission.denied;

  /// How often the app asked, shown or not.
  int asked = 0;

  /// Where the phone is; without one the fix never comes.
  Position? here;

  Completer<LocationPermission>? _whoAsked;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() {
    asked++;
    final mine = _whoAsked = Completer<LocationPermission>();
    final up = phone.show('location', (allowed) {
      permission = allowed
          ? LocationPermission.whileInUse
          : LocationPermission.denied;
      final whoAsked = _whoAsked;
      _whoAsked = null;
      whoAsked?.complete(permission);
    });
    if (!up) _whoAsked = null;
    return mine.future;
  }

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => null;

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) {
    final at = here;
    return at == null ? Completer<Position>().future : Future.value(at);
  }

  @override
  Stream<ServiceStatus> getServiceStatusStream() => const Stream.empty();

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      const Stream.empty();
}
