import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kDoubleTapTimeout, kTouchSlop;
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../location/last_place.dart';
import '../theme.dart';
import 'you_are_here.dart';

/// Every map in the app: how close it comes, and what fingers do to it, as in
/// Google Maps. One finger drags it, or flicks it on; two zoom it, and turn it
/// with a deliberate twist (the compass button puts north back up); two taps
/// zoom in, and holding the second one zooms with that finger.
///
/// Its own widget since v2.0.11 (26 Dec 2026, with a video: "we need to check
/// the zooming in and zooming out because it bugs"), and every zoom is its own
/// to do ([_Fingers]): flutter_map only drags it with one finger, and flicks it
/// on. With flutter_map alone:
///
/// * letting go of a quick pinch threw the map a whole screen to the side, and
///   when flutter_map worked out the way there as 0 / 0, the map went gray
///   until its page was opened again ([_Somewhere]);
/// * fingers that rested on the map for half a second, or set out slowly, were
///   taken for a long press: from then on it did nothing they did;
/// * a pinch began with a leap, of up to a quarter;
/// * every pinch turned the map as much as the hand that made it;
/// * the finger that left last dragged the map, which ended following;
/// * a zoom with one finger had to begin within a quarter of a second, and no
///   images came for it. After one, the map took a single tap for two, and two
///   for none. Right after a tap it did not follow a finger elsewhere either;
/// * a map that follows the person ([MapFollow]) worked against the fingers.
class AppMap extends StatefulWidget {
  const AppMap({
    super.key,
    this.controller,
    this.center = metroManilaCenter,
    this.zoom = 13,
    this.fit,
    this.follow,
    this.onEvent,
    this.onReady,
    this.still = false,
    required this.children,
  });

  final MapController? controller;

  /// Where it opens; [fit], when given, instead of both.
  final LatLng center;
  final double zoom;
  final CameraFit? fit;

  /// Hears every move, before [onEvent].
  final MapFollow? follow;
  final void Function(MapEvent event)? onEvent;
  final VoidCallback? onReady;

  /// A picture of a place, which no finger moves.
  final bool still;
  final List<Widget> children;

  /// The whole country, and the last zoom that has images of its own.
  static const double farthest = 4;
  static const double closest = 19;

  @override
  State<AppMap> createState() => _AppMapState();
}

class _AppMapState extends State<AppMap> with TickerProviderStateMixin {
  final _Fingers _fingers = _Fingers();
  late final InteractionOptions _gestures = _Gestures(_fingers);

  MapController? _own;
  MapController get _map => widget.controller ?? (_own ??= MapController());

  /// The fingers move it now, and a flick slides it on.
  bool _moving = false;
  bool _sliding = false;
  double _hair = 1e-9;

  /// A tap, until it is clear that no second one follows.
  Timer? _tap;

  /// Two of them zoom it in, up to here.
  AnimationController? _closer;
  double _goal = 0;
  static const Duration _in = Duration(milliseconds: 240);

  @override
  void dispose() {
    _tap?.cancel();
    _closer?.dispose();
    _own?.dispose();
    super.dispose();
  }

  void _onEvent(MapEvent event) {
    switch (event) {
      case MapEventLongPress():
        _fingers.rested();
      case MapEventFlingAnimationStart():
        _sliding = true;
      case MapEventFlingAnimationEnd():
        _sliding = false;
      // Whoever else moves the map now has it.
      case MapEventMoveStart(source: MapEventSource.dragStart) ||
          MapEventMove(
            source: MapEventSource.mapController,
            id: != MapFollow.turning,
          ):
        _endZoom();
    }
    widget.follow?.onMapEvent(event);
    widget.onEvent?.call(event);
  }

  /// A tap on the map itself, and not on what lies on it.
  void _onTap(TapUpDetails tap) {
    if (_fingers.many) return;
    final at = tap.localPosition;
    if (_fingers.slide) return _zoomIn(at);
    _fingers.tap = at;
    final map = _map as MapControllerImpl;
    final place = map.camera.screenOffsetToLatLng(at);
    _tap?.cancel();
    _tap = Timer(kDoubleTapTimeout, () {
      final where = TapPosition(tap.globalPosition, at);
      map.tapped(MapEventSource.tap, where, place);
    });
  }

  /// By a level, and the place that was tapped stays there.
  void _zoomIn(Offset at) {
    final map = _map as MapControllerImpl;
    final goal = map.camera.clampZoom(
      (_closer == null ? map.camera.zoom : _goal) + 1,
    );
    _endZoom();
    final camera = map.camera;
    final place = camera.screenOffsetToLatLng(at);
    final way = Tween(begin: camera.zoom, end: _goal = goal);
    widget.follow?.hold();
    map.moveStarted(MapEventSource.multiFingerGestureStart);
    final closer = _closer = AnimationController(vsync: this, duration: _in);
    closer.addListener(() {
      map.moveRaw(
        place,
        way.transform(Curves.fastOutSlowIn.transform(closer.value)),
        offset: at - camera.nonRotatedSize.center(Offset.zero),
        hasGesture: true,
        source: MapEventSource.onMultiFinger,
      );
      if (closer.isCompleted) _endZoom();
    });
    closer.forward();
  }

  void _endZoom() {
    final closer = _closer;
    if (closer == null) return;
    _closer = null;
    closer.dispose();
    (_map as MapControllerImpl).moveEnded(MapEventSource.multiFingerEnd);
    _letGo();
  }

  // A finger tells of itself until it leaves, also after the map has.
  void _onDown(PointerDownEvent event) {
    if (!mounted) return;
    _stop();
    _fingers.down(event);
    if (_sliding) _halt();
    if (_fingers.slide) _tap?.cancel();
    if (_fingers.many) {
      _endZoom();
      widget.follow?.hold();
    }
  }

  void _onMove(PointerMoveEvent event) {
    if (!mounted) return;
    final step = _fingers.move(event);
    if (step == null) return;
    final (was, now) = step;
    final one = _fingers.one;
    final map = _map as MapControllerImpl;
    if (!_moving) {
      _moving = true;
      _endZoom();
      map.moveStarted(
        one ? MapEventSource.dragStart : MapEventSource.multiFingerGestureStart,
      );
    }
    final camera = map.camera;
    if (_fingers.slide) {
      widget.follow?.hold();
      map.moveRaw(
        camera.center,
        camera.clampZoom(
          camera.zoom + (now.middle.dy - was.middle.dy) / _Fingers.level,
        ),
        hasGesture: true,
        source: MapEventSource.onMultiFinger,
      );
      return;
    }
    // The place between them stays there.
    final to = now.middle - camera.nonRotatedSize.center(Offset.zero);
    map.moveRaw(
      camera.screenOffsetToLatLng(was.middle),
      camera.clampZoom(camera.zoom + math.log(now.span / was.span) / math.ln2),
      offset: to,
      hasGesture: true,
      source: one ? MapEventSource.onDrag : MapEventSource.onMultiFinger,
    );
    if (now.turned != was.turned) {
      map.rotateAroundPointRaw(
        camera.rotation + (now.turned - was.turned) * 180 / math.pi,
        offset: to,
        hasGesture: true,
        source: MapEventSource.onMultiFinger,
      );
    }
  }

  void _onUp(PointerEvent event) {
    if (!mounted) return;
    _stop();
    _fingers.up(event);
    _letGo();
  }

  void _stop() {
    if (!_moving) return;
    _moving = false;
    (_map as MapControllerImpl).moveEnded(
      _fingers.one ? MapEventSource.dragEnd : MapEventSource.multiFingerEnd,
    );
  }

  void _letGo() {
    if (_fingers.none && _closer == null) {
      widget.follow?.letGo(around: _fingers.pan);
    }
  }

  /// A touch stops a slide where it is. flutter_map gives way to whoever else
  /// moves the map, by a tenth of a millimetre too.
  void _halt() {
    final at = _map.camera.center;
    _hair = -_hair;
    _map.move(LatLng(at.latitude + _hair, at.longitude), _map.camera.zoom);
  }

  @override
  Widget build(BuildContext context) {
    final map = FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCenter: widget.center,
        initialZoom: widget.zoom,
        initialCameraFit: widget.fit,
        minZoom: AppMap.farthest,
        maxZoom: AppMap.closest,
        cameraConstraint: const _Somewhere(),
        backgroundColor: context.pal.background,
        interactionOptions: widget.still
            ? const InteractionOptions(flags: InteractiveFlag.none)
            : _gestures,
        onMapReady: widget.onReady,
        onMapEvent: _onEvent,
      ),
      children: widget.still
          ? widget.children
          : [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onTapUp: _onTap,
                  child: Stack(children: widget.children),
                ),
              ),
            ],
    );
    if (widget.still) return map;
    // Hears of a finger before flutter_map's own gestures do.
    return Listener(
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      onPointerUp: _onUp,
      onPointerCancel: _onUp,
      child: map,
    );
  }
}

/// A camera is somewhere. After a single NaN every layer fails, and nothing a
/// finger does brings the map back.
class _Somewhere extends CameraConstraint {
  const _Somewhere();

  @override
  MapCamera? constrain(MapCamera camera) =>
      camera.center.latitude.isFinite &&
          camera.center.longitude.isFinite &&
          camera.zoom.isFinite &&
          camera.rotation.isFinite
      ? camera
      : null;
}

/// flutter_map asks for [flags] at each step of a gesture, so what it does
/// itself can change while the fingers are on the map.
class _Gestures extends InteractionOptions {
  const _Gestures(this._fingers);

  final _Fingers _fingers;

  @override
  int get flags => _fingers.theirs;
}

/// How the fingers hold the map: the middle of them, how far they are from it,
/// and how far they have turned it.
typedef _Grip = ({Offset middle, double span, double turned});

/// The fingers on a map, from the first to touch it until all have left.
/// flutter_map takes the one that comes alone to drag the map. The app follows
/// the others itself, from the first few pixels on.
class _Fingers {
  /// Where each is, the first to come first, and where it was when their
  /// number last changed.
  final Map<int, Offset> _at = {};
  Map<int, Offset> _from = const {};
  Duration _since = Duration.zero;

  bool get none => _at.isEmpty;
  bool get one => _at.length == 1 && !slide;

  /// There have been two since the first came.
  bool many = false;

  /// Where the map was tapped, until the next finger comes.
  Offset? tap;
  static const double _sameTap = 48;

  /// It came right after a tap there. A second tap zooms in by a level, and up
  /// and down it zooms the map as far as it goes.
  bool slide = false;

  /// flutter_map took it for a long press, and is deaf to it from then on.
  bool _rested = false;

  /// They have moved far enough to mean it: a tap wobbles.
  bool _moving = false;
  static const double _wobble = 4;

  /// How long after the first finger the last one may leave a pinch.
  static const Duration _leaving = Duration(milliseconds: 150);

  /// How far a finger slides for one zoom level.
  static const double level = 100;

  /// They dragged the map together, rather than zoomed it. (With a thumb that
  /// rests while a finger zooms, their middle goes a long way too.)
  bool pan = false;
  static const double _panned = 80;

  /// The two mean to turn the map.
  bool _turning = false;

  /// How far two fingers turn before the map does. A hand that opens to zoom
  /// turns by up to 20° itself, so more is asked of it then. Fingers close
  /// together turn far with next to no movement, so each has to travel as well.
  static const double _twist = 12 * math.pi / 180;
  static const double _twistInZoom = 25 * math.pi / 180;
  static const double _travel = 25;

  /// As they set out: their middle, and from the first of the two to the
  /// second. The least they were apart since, and how far they have turned.
  Offset _middle = Offset.zero;
  Offset _line = Offset.zero;
  double _apart = 0;
  double _least = 0;
  double _way = 0;
  double _turned = 0;
  bool _zoomed = false;

  /// What flutter_map does itself.
  int get theirs {
    var flags =
        InteractiveFlag.all &
        ~InteractiveFlag.rotate &
        ~InteractiveFlag.doubleTapZoom &
        ~InteractiveFlag.doubleTapDragZoom;
    if (many || slide || _rested) {
      // A pinch ends where the fingers leave it.
      flags &= ~(InteractiveFlag.drag | InteractiveFlag.flingAnimation);
    }
    // Without a finger on it, a trackpad's pinch.
    if (many || !none) {
      flags &= ~(InteractiveFlag.pinchMove | InteractiveFlag.pinchZoom);
    }
    return flags;
  }

  void down(PointerDownEvent event) {
    final at = event.localPosition;
    if (none) {
      many = pan = _rested = false;
      final last = tap;
      slide =
          last != null &&
          event.timeStamp - _since < kDoubleTapTimeout &&
          (at - last).distance <= _sameTap;
    }
    tap = null;
    _at[event.pointer] = at;
    if (_at.length > 1) {
      many = true;
      slide = false;
    }
    _changed(event);
  }

  void rested() {
    if (none || many || slide) return;
    _rested = true;
    _from = {..._at};
  }

  /// How the map goes along, when that is not for flutter_map to do.
  (_Grip, _Grip)? move(PointerMoveEvent event) {
    final id = event.pointer;
    final from = _from[id];
    if (from == null || !_at.containsKey(id)) return null;
    final to = event.localPosition;
    if (!_moving) {
      if (many && _at.length == 1 && event.timeStamp - _since < _leaving) {
        _from = {id: to};
      }
      final way = to - (_from[id] ?? to);
      final least = many && _at.length > 1 || _rested ? _wobble : kTouchSlop;
      if (!(many || slide || _rested) || way.distance <= least) {
        _at[id] = to;
        return null;
      }
      // From there on: without a leap.
      _moving = true;
      _at[id] = to - way * (1 - least / way.distance);
      _measure();
    }
    final was = _grip;
    _at[id] = to;
    if (_at.length > 1) _follow();
    return (was, _grip);
  }

  void up(PointerEvent event) {
    if (_at.remove(event.pointer) != null) _changed(event);
  }

  void _changed(PointerEvent event) {
    _since = event.timeStamp;
    _from = {..._at};
    _moving = false;
    if (_at.length < 3) _turning = false;
  }

  _Grip get _grip {
    final middle = _at.values.reduce((a, b) => a + b) / _at.length.toDouble();
    var span = 0.0;
    for (final at in _at.values) {
      span += (at - middle).distance / _at.length;
    }
    return (middle: middle, span: math.max(span, 1), turned: _turned);
  }

  Offset _between() => _at.values.elementAt(1) - _at.values.first;

  void _measure() {
    _turned = 0;
    if (_at.length < 2) return;
    _middle = _grip.middle;
    _line = _between();
    _apart = _least = _line.distance;
    _way = 0;
    _zoomed = false;
  }

  /// Whether they turn the map by now, and whether they drag it.
  void _follow() {
    final line = _between();
    final apart = line.distance;
    if (apart < 1) return;
    // The short way round: the direction jumps by a full turn when one finger
    // passes the other's height.
    final step =
        (line.direction - _line.direction + math.pi) % (2 * math.pi) - math.pi;
    _line = line;
    _way += step;
    _least = math.min(_least, apart);
    pan =
        (_grip.middle - _middle).distance > _panned &&
        apart < _apart * 1.25 &&
        apart * 1.25 > _apart;
    _zoomed = _zoomed || apart > _apart * 1.1 || apart * 1.1 < _apart;
    final way = _way.abs();
    if (way >= (_zoomed ? _twistInZoom : _twist) &&
        way * _least / 2 >= _travel) {
      _turning = true;
    }
    if (_turning) _turned += step;
  }
}
