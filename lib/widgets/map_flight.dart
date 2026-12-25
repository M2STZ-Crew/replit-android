import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

/// Flies a map to a place (v2.0.9; 25 Dec 2026, answered: "The map flies"),
/// where it used to jump.
///
/// A far one is flown to in an arc, out and back in, so that the way there
/// can be followed (van Wijk and Nuij, "Smooth and efficient zooming and
/// panning", as other maps do it). The map loads the tiles where it lands
/// and, for an arc, those of its widest view, which fill in for all of the
/// way; never those of every step.
///
/// A finger that moves the map ends it, and so does the next flight there.
class MapFlight {
  MapFlight(this._vsync);

  final TickerProvider _vsync;
  MapController? _map;
  AnimationController? _air;
  StreamSubscription<MapEvent>? _others;
  Completer<bool>? _landed;

  static const Curve _curve = Cubic(0.45, 0, 0.15, 1);
  static const Duration _shortest = Duration(milliseconds: 320);
  static const int _longest = 1100;

  /// How much a flight zooms out to get further.
  static const double _rho = 1.42;

  /// The one in the air over each map.
  static final Expando<MapFlight> _over = Expando();

  /// Ends whichever flight is in the air over [map].
  static void endOn(MapController map) => _over[map]?.stop();

  bool get flying => _air != null;

  /// To [place] at [zoom], [offset] away from the middle of the map, and with
  /// north up if [north]. True once it is there, false when it was ended on
  /// the way. [still] goes there at once.
  Future<bool> to(
    MapController map,
    LatLng place,
    double zoom, {
    Offset offset = Offset.zero,
    bool north = false,
    bool still = false,
  }) {
    final camera = _landing(map, north);
    final end = camera.clampZoom(zoom);
    var centre = place;
    if (offset != Offset.zero) {
      final point = camera.projectAtZoom(place, end);
      centre = camera.unprojectAtZoom(
        camera.rotatePoint(point, point - offset),
        end,
      );
    }
    return _fly(map, centre, end, north: north, still: still);
  }

  /// To where all of [fit] is in view, taking at least [least].
  Future<bool> fit(
    MapController map,
    CameraFit fit, {
    bool north = false,
    bool still = false,
    Duration least = _shortest,
  }) {
    final camera = _landing(map, north);
    final there = fit.fit(camera);
    return _fly(
      map,
      there.center,
      camera.clampZoom(there.zoom),
      north: north,
      still: still,
      least: least,
    );
  }

  static MapCamera _landing(MapController map, bool north) =>
      north ? map.camera.withRotation(0) : map.camera;

  Future<bool> _fly(
    MapController map,
    LatLng centre,
    double zoom, {
    required bool north,
    required bool still,
    Duration least = _shortest,
  }) {
    endOn(map);
    stop();
    final camera = map.camera;
    final start = camera.zoom;
    final from = camera.projectAtZoom(camera.center);
    final to = camera.projectAtZoom(centre);
    final way = (to - from).distance;
    // The short way round.
    final turn = north ? (camera.rotation + 180) % 360 - 180 : 0.0;
    final size = camera.nonRotatedSize.longestSide;

    void land() =>
        north ? map.moveAndRotate(centre, zoom, 0) : map.move(centre, zoom);

    if (still ||
        size <= 0 ||
        !size.isFinite ||
        (way < 1 && (zoom - start).abs() < 0.01 && turn.abs() < 0.5)) {
      land();
      return Future.value(true);
    }

    final u1 = math.max(way, 1.0);
    final w0 = size;
    final w1 = w0 * camera.getZoomScale(start, zoom);
    const rho2 = _rho * _rho;
    double r(bool end) {
      final t = w1 * w1 - w0 * w0 + (end ? -1 : 1) * rho2 * rho2 * u1 * u1;
      final b = t / (2 * (end ? w1 : w0) * rho2 * u1);
      final sq = math.sqrt(b * b + 1) - b;
      return sq < 1e-9 ? -18 : math.log(sq);
    }

    final r0 = r(false);
    final length = (r(true) - r0) / _rho;
    LatLng placeAt(double s) {
      final along = w0 * (_cosh(r0) * _tanh(r0 + _rho * s) - _sinh(r0)) / rho2;
      return camera.unprojectAtZoom(from + (to - from) * (along / u1), start);
    }

    double zoomAt(double s) =>
        start + math.log(_cosh(r0 + _rho * s) / _cosh(r0)) / math.ln2;

    // The widest view of an arc, for its tiles.
    final top = -r0 / _rho;
    final arcs =
        top > 0 && top < length && zoomAt(top) < math.min(start, zoom) - 1;
    final loads = [
      if (arcs) _spot(placeAt(top), zoomAt(top)),
      _spot(centre, zoom),
    ].join(';');

    _over[map] = this;
    _map = map;
    final air = _air = AnimationController(
      vsync: _vsync,
      duration: Duration(
        milliseconds: (length.abs() * 480)
            .clamp(least.inMilliseconds, _longest)
            .round(),
      ),
    );
    final landed = _landed = Completer<bool>();
    var told = false;
    air.addListener(() {
      if (_air != air) return;
      if (air.isCompleted) {
        _end();
        land();
        if (!landed.isCompleted) landed.complete(true);
        return;
      }
      final t = _curve.transform(air.value);
      final s = t * length;
      final id = told ? _onTheWay : '$_started$loads';
      final moved = north
          ? map
                .moveAndRotate(placeAt(s), zoomAt(s), turn * (1 - t), id: id)
                .moveSuccess
          : map.move(placeAt(s), zoomAt(s), id: id);
      // The very first step may move nothing, and then says nothing.
      told = told || moved;
    });
    _others = map.mapEventStream.listen((event) {
      if (byHand(event)) stop();
    });
    air.forward();
    return landed.future;
  }

  /// Whether [event] is someone moving the map. The rest of a fling is not:
  /// it gives way to a flight by itself.
  static bool byHand(MapEvent event) => switch (event.source) {
    MapEventSource.dragStart ||
    MapEventSource.onDrag ||
    MapEventSource.multiFingerGestureStart ||
    MapEventSource.onMultiFinger ||
    MapEventSource.doubleTapHold ||
    MapEventSource.scrollWheel ||
    MapEventSource.keyboard ||
    MapEventSource.cursorKeyboardRotation => true,
    _ => event is MapEventDoubleTapZoomStart,
  };

  /// Ends it where the map is now.
  void stop() {
    final landed = _landed;
    _end();
    if (landed != null && !landed.isCompleted) landed.complete(false);
  }

  void _end() {
    unawaited(_others?.cancel());
    _others = null;
    _air?.dispose();
    _air = null;
    _landed = null;
    if (_map case final map? when _over[map] == this) _over[map] = null;
    _map = null;
  }

  void dispose() => stop();

  static double _cosh(double x) => (math.exp(x) + math.exp(-x)) / 2;
  static double _sinh(double x) => (math.exp(x) - math.exp(-x)) / 2;
  static double _tanh(double x) => _sinh(x) / _cosh(x);

  // What the map's tiles are told of a flight, in the id of its moves.
  static const String _started = 'flight to ';
  static const String _onTheWay = 'flight';

  static String _spot(LatLng at, double zoom) =>
      '${at.latitude},${at.longitude},$zoom';

  static String? _idOf(MapEvent event) => switch (event) {
    MapEventMove(:final id) => id,
    MapEventRotate(:final id) => id,
    _ => null,
  };

  /// For a [TileLayer]: at the start of a flight the tiles it needs, none on
  /// the way, and the old ones go once it is there.
  static final TileUpdateTransformer tiles = TileUpdateTransformer.fromHandlers(
    handleData: (event, sink) {
      if (event.wasTriggeredByTap()) return;
      final id = _idOf(event.mapEvent);
      if (id == _onTheWay) return;
      if (id == null || !id.startsWith(_started)) {
        sink.add(event);
        return;
      }
      for (final spot in id.substring(_started.length).split(';')) {
        final [lat, lng, zoom] = [
          for (final n in spot.split(',')) double.parse(n),
        ];
        sink.add(
          event.loadOnly(
            loadCenterOverride: LatLng(lat, lng),
            loadZoomOverride: zoom,
          ),
        );
      }
    },
  );
}
