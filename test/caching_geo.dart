import 'dart:async';

import 'package:geolocator/geolocator.dart';

/// Like geolocator on Android: while a stream is open, asking for another
/// hands back the open one and ignores the new settings — the reason the
/// responder's foreground service never started before v1.12.69, and did not
/// after a map had been opened first before v2.0.3.
class CachingGeo extends GeolocatorPlatform {
  /// The settings of every stream actually opened.
  final List<LocationSettings?> opened = [];

  /// How often a caller was handed the open stream instead of a new one.
  int reused = 0;

  LocationPermission permission = LocationPermission.whileInUse;
  bool serviceOn = true;

  /// How often the permission was asked for.
  int asked = 0;

  Position? lastKnown;

  /// The phone's location switch, as the platform reports it.
  final StreamController<ServiceStatus> switched = StreamController.broadcast();

  StreamController<Position>? _open;
  Stream<Position>? _stream;

  bool get isOpen => _open != null;

  @override
  Future<bool> isLocationServiceEnabled() async => serviceOn;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async {
    asked++;
    return permission;
  }

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => lastKnown;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => lastKnown ?? at(14.5);

  @override
  Stream<ServiceStatus> getServiceStatusStream() => switched.stream;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    final open = _stream;
    if (open != null) {
      reused++;
      return open;
    }
    opened.add(locationSettings);
    late final StreamController<Position> c;
    c = StreamController<Position>.broadcast(
      onCancel: () {
        if (identical(_open, c)) {
          _open = null;
          _stream = null;
        }
      },
    );
    _open = c;
    return _stream = c.stream;
  }

  void add(Position p) => _open!.add(p);

  /// Location switched off: Android ends the stream with an error.
  void switchOff() {
    serviceOn = false;
    _open?.addError(const LocationServiceDisabledException());
    switched.add(ServiceStatus.disabled);
  }

  void switchOn() {
    serviceOn = true;
    switched.add(ServiceStatus.enabled);
  }
}

ForegroundNotificationConfig? service(LocationSettings? s) =>
    s is AndroidSettings ? s.foregroundNotificationConfig : null;

Position at(double lat) => Position(
  latitude: lat,
  longitude: 121.0,
  timestamp: DateTime.now(),
  accuracy: 6,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 90,
  headingAccuracy: 0,
  speed: 8,
  speedAccuracy: 0,
);
