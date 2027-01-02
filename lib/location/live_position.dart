import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../i18n/i18n.dart';

/// "450 m" below a kilometre, "1.3 km" from there.
///
/// Rounded before choosing the unit, so 999.6 m reads "1.0 km", never
/// "1000 m".
String formatDistance(double metres) {
  if (metres.round() < 1000) return '${metres.round()} m';
  return '${(metres / 1000).toStringAsFixed(1)} km';
}

/// What is only known roughly: "350 m", "2 km", "1.4 km".
String aboutDistance(double metres) {
  if (metres < 975) return '${(metres / 50).round() * 50} m';
  final km = (metres / 1000).toStringAsFixed(1);
  return '${km.endsWith('.0') ? km.substring(0, km.length - 2) : km} km';
}

/// "450 m away", "1.3 km away".
String distanceAway(double metres) =>
    t('{distance} away', {'distance': formatDistance(metres)});

/// Great-circle metres between two points.
double metresBetween(LatLng a, LatLng b) =>
    const Distance().as(LengthUnit.Meter, a, b);

/// One position fix with what navigation needs besides the point: how sure
/// the GPS is, how fast and which way the phone is moving, and when.
class LiveFix {
  const LiveFix({
    required this.point,
    required this.time,
    this.accuracy,
    this.speed,
    this.heading,
  });

  final LatLng point;
  final DateTime time;

  /// Metres, when known.
  final double? accuracy;

  /// Metres per second, when known.
  final double? speed;

  /// Direction of travel in degrees (0 = north), when known.
  final double? heading;
}

/// Where the resident is now, kept current while a screen that shows distances
/// is open.
///
/// The map used to ask the GPS once, when it opened, and every "450 m away"
/// was measured from that one fix for as long as the app stayed open — walk
/// toward a fire and the number never moved. Now one position stream feeds
/// every screen that measures: the map, and an incident's details.
///
/// Kind to the battery on purpose. The stream runs only while at least one
/// such screen holds it ([acquire] / [release]), stops whenever the app goes to
/// the background, and reports a new position only after the phone has moved
/// [distanceFilterMetres] — standing still costs nothing.
///
/// It never asks for permission itself: the map asks when it opens, and a
/// permission prompt from here would pop up over whatever screen is showing.
///
/// Navigation needs more (v1.12.9): turn-by-turn directions holding it
/// `precise` switch the stream to the best accuracy and a fix every second,
/// whether or not the phone moved, and [fix] carries speed and heading with
/// each one. Android otherwise delivers a fix every five seconds, which is
/// what made the map jump 50 m at a time on the road. Back to the gentle
/// settings when the last precise holder lets go.
///
/// A responder sharing their location with command ([startSharing], v1.12.69)
/// runs the same stream, precise, as an Android foreground service with an
/// ongoing notification, and keeps it running in the background. This is the
/// only place in the app that opens a position stream, and it has to be:
/// geolocator hands a second caller the stream that is already open and drops
/// that caller's settings, so the responder tracker's own stream never became
/// a foreground service while the map or directions were open — which is
/// always, after "I am going". Every map's blue dot reads this one too
/// (v2.0.3); the marker package's own source opened a second.
class LivePosition with WidgetsBindingObserver {
  LivePosition._();

  static final LivePosition instance = LivePosition._();

  static const int distanceFilterMetres = 10;

  /// How often a precise holder gets a fix.
  static const Duration preciseInterval = Duration(seconds: 1);

  /// The ongoing notification while a responder shares their location.
  static ForegroundNotificationConfig get sharingNotification =>
      ForegroundNotificationConfig(
        notificationTitle: t('Sharing your location with command'),
        notificationText: t('RepLiT sends your position while you respond.'),
        notificationChannelName: t('Response location'),
        notificationIcon: const AndroidResource(name: 'ic_stat_replit'),
        enableWakeLock: true,
        setOngoing: true,
      );

  /// The latest position, or null before the first one.
  final ValueNotifier<LatLng?> here = ValueNotifier(null);

  /// The latest fix in full, set together with [here].
  final ValueNotifier<LiveFix?> fix = ValueNotifier(null);

  /// Accuracy of [here] in metres, when known.
  double? accuracy;

  final StreamController<Position> _positions =
      StreamController<Position>.broadcast();

  /// Every fix as the platform reports it, for the responder tracker.
  Stream<Position> get positions => _positions.stream;

  int _holders = 0;
  int _preciseHolders = 0;
  bool _sharing = false;
  bool _serviceFailed = false;
  bool _observing = false;
  bool _background = false;
  bool _starting = false;
  bool _heard = false;
  _Mode? _running;
  StreamSubscription<Position>? _sub;

  /// Whether a responder is sharing their location right now.
  bool get isSharing => _sharing;

  /// Whether [fix] is where the phone is now: the open stream has reported,
  /// and says so when that changes. Otherwise it is where it was last seen.
  bool get isCurrent => _sub != null && _heard;

  bool get _wanted => _sharing || _holders > 0;

  _Mode get _wantedMode => _Mode(
    precise: _sharing || _preciseHolders > 0,
    service: _sharing && _androidApp && !_serviceFailed,
  );

  static bool get _androidApp =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// A screen that shows distances opened. Pair every call with [release],
  /// passing the same [precise].
  void acquire({bool precise = false}) {
    _holders++;
    if (precise) _preciseHolders++;
    _observe();
    _restartIfChanged();
    unawaited(_start());
  }

  /// That screen closed.
  void release({bool precise = false}) {
    if (_holders == 0) return;
    _holders--;
    if (precise && _preciseHolders > 0) _preciseHolders--;
    _settle();
  }

  /// A responder started sharing their location with command: keep the
  /// stream running, precise, as a foreground service, until [stopSharing].
  /// Done once the stream is open (or could not open).
  Future<void> startSharing() async {
    if (_sharing) return;
    _sharing = true;
    _serviceFailed = false;
    _observe();
    _restartIfChanged();
    await _start();
  }

  /// The responder stopped sharing: back to what the open screens need, or
  /// nothing at all.
  void stopSharing() {
    if (!_sharing) return;
    _sharing = false;
    _serviceFailed = false;
    _settle();
  }

  /// A position the screen got some other way — the map's first fix, which
  /// may also be the moment permission was granted, so the stream starts too.
  void offer(
    LatLng point, {
    double? accuracy,
    double? speed,
    double? heading,
    DateTime? time,
  }) {
    this.accuracy = accuracy ?? this.accuracy;
    here.value = point;
    fix.value = LiveFix(
      point: point,
      time: time ?? DateTime.now(),
      accuracy: accuracy,
      speed: speed,
      heading: heading,
    );
    if (_wanted) unawaited(_start());
  }

  /// Location was allowed, or switched back on, while a screen that needs it
  /// is open: open the stream now instead of at the next resume.
  void retry() => unawaited(_start());

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _background = false;
      // A foreground service the OS refused once is tried again from the
      // foreground, where Android allows starting one.
      if (_sharing && _serviceFailed) {
        _serviceFailed = false;
        _restartIfChanged();
      }
      unawaited(_start());
    } else if (state == AppLifecycleState.paused) {
      _background = true;
      // Sharing keeps going with the screen off; nothing else does.
      if (!_sharing) _stop();
    }
  }

  /// After a holder or the sharing let go: stop, or restart with what is
  /// still wanted.
  void _settle() {
    if (!_wanted) {
      _unobserve();
      _stop();
      return;
    }
    if (_background && !_sharing) {
      _stop();
      return;
    }
    _restartIfChanged();
    unawaited(_start());
  }

  void _observe() {
    if (_observing) return;
    _observing = true;
    // While nobody was watching, the app may have gone to the background
    // and come back.
    _background =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused;
    WidgetsBinding.instance.addObserver(this);
  }

  void _unobserve() {
    if (!_observing) return;
    _observing = false;
    WidgetsBinding.instance.removeObserver(this);
  }

  /// The stream's settings are fixed when it opens: a different need means
  /// closing it, so [_start] can open one that fits.
  void _restartIfChanged() {
    final running = _running;
    if (_sub == null || running == null) return;
    if (running == _wantedMode) return;
    _stop();
  }

  Future<void> _start() async {
    if (_sub != null || _starting || _background || !_wanted) return;
    _starting = true;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return;
      }
      if (_sub != null || _background || !_wanted) return;
      final mode = _wantedMode;
      _running = mode;
      _heard = false;
      _sub = Geolocator.getPositionStream(locationSettings: _settings(mode))
          .listen(
            _onPosition,
            onError: (Object _) => _onError(mode),
            cancelOnError: true,
          );
    } catch (_) {
      // No location service on this device (or in a test): distances simply
      // stay measured from the last position the screen had.
    } finally {
      _starting = false;
    }
  }

  void _onPosition(Position p) {
    _heard = true;
    accuracy = p.accuracy;
    final point = LatLng(p.latitude, p.longitude);
    here.value = point;
    fix.value = LiveFix(
      point: point,
      time: p.timestamp,
      accuracy: p.accuracy >= 0 ? p.accuracy : null,
      speed: p.speed >= 0 ? p.speed : null,
      heading: p.heading >= 0 && p.heading < 360 ? p.heading : null,
    );
    _positions.add(p);
  }

  void _onError(_Mode mode) {
    _stop();
    if (mode.service && _sharing) {
      // The foreground service could not start (a permission the OS
      // withheld). Keep sharing while the app is open rather than not at
      // all; the next resume tries the service again.
      _serviceFailed = true;
      unawaited(_start());
    }
    // Otherwise location was switched off mid-stream, or the platform gave
    // up. The last position stays; the next resume or offer tries again.
  }

  void _stop() {
    final sub = _sub;
    _sub = null;
    _running = null;
    unawaited(sub?.cancel());
  }

  /// Gentle by default: a new point only after 10 m. Precise: the best fix
  /// every second, moving or not — on Android the interval has to be asked
  /// for, or the platform's default of five seconds applies. Sharing on
  /// Android adds the foreground service and its notification.
  static LocationSettings _settings(_Mode mode) {
    if (!mode.precise) {
      return const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: distanceFilterMetres,
      );
    }
    if (_androidApp) {
      return AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 0,
        intervalDuration: preciseInterval,
        foregroundNotificationConfig: mode.service ? sharingNotification : null,
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 0,
    );
  }

  /// Back to nothing held and nothing shared, for tests that share the one
  /// instance.
  @visibleForTesting
  void debugReset() {
    _holders = 0;
    _preciseHolders = 0;
    _sharing = false;
    _serviceFailed = false;
    _background = false;
    _unobserve();
    _stop();
  }
}

/// What the open stream was opened for.
@immutable
class _Mode {
  const _Mode({required this.precise, required this.service});

  final bool precise;
  final bool service;

  @override
  bool operator ==(Object other) =>
      other is _Mode && other.precise == precise && other.service == service;

  @override
  int get hashCode => Object.hash(precise, service);
}
