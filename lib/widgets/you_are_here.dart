import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_location_marker/flutter_map_location_marker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../location/live_position.dart';
import '../location/location_ask.dart';
import '../theme.dart';
import 'app_icons.dart';
import 'map_flight.dart';
import 'map_glass.dart';
import 'motion.dart';
import '../i18n/i18n.dart';

/// The three states of Google Maps' location button.
enum FollowMode {
  /// The map stays wherever the person put it.
  free,

  /// The map keeps them in the middle as they move.
  follow,

  /// The map keeps them in the middle and turns so the way they face is up.
  compass,
}

/// Where the blue dot's position and heading come from: the app's one
/// position stream ([dotPositions]) and the phone's rotation sensor.
/// Replaceable in tests, which have neither.
class MapLocationSource {
  MapLocationSource._();

  static Stream<LocationMarkerPosition?> Function() positions = dotPositions;

  static Stream<LocationMarkerHeading?> Function() headings = () =>
      const LocationMarkerDataStreamFactory().fromRotationSensorHeadingStream();
}

/// The blue dot's positions: [LivePosition]'s, held for as long as the dot is
/// on a map, and the phone's last known one until the first arrives.
///
/// Never the marker package's own source (v2.0.3). That one opened a stream
/// of its own, and geolocator hands every later caller the stream that is
/// already open, whatever they ask for. A responder who had looked at a map
/// before "I am going" shared their location without the foreground service,
/// so Android stopped it once the app was left; and the dot kept the
/// service's notice up after the run.
Stream<LocationMarkerPosition?> dotPositions() {
  final live = LivePosition.instance;
  StreamSubscription<ServiceStatus>? service;
  late final StreamController<LocationMarkerPosition?> out;
  var shown = false;

  void show(double lat, double lng, double? accuracy) {
    if (!out.hasListener) return;
    shown = true;
    out.add(
      LocationMarkerPosition(
        latitude: lat,
        longitude: lng,
        accuracy: accuracy == null || accuracy <= 0 ? double.nan : accuracy,
      ),
    );
  }

  void onFix() {
    final fix = live.fix.value;
    if (fix == null) return;
    show(fix.point.latitude, fix.point.longitude, fix.accuracy);
  }

  /// The permission, asked for when nobody has yet; the location switch,
  /// watched so that a dot never stays where the phone no longer looks; and
  /// something to show at once.
  Future<void> begin() async {
    try {
      var allowed = await Geolocator.checkPermission();
      if (allowed == LocationPermission.denied) {
        allowed = await LocationAsk.request(byItself: true);
        live.retry();
      }
      if (!out.hasListener ||
          allowed == LocationPermission.denied ||
          allowed == LocationPermission.deniedForever) {
        return;
      }
      service ??= Geolocator.getServiceStatusStream().listen((status) {
        if (!out.hasListener) return;
        if (status == ServiceStatus.enabled) {
          out.add(null);
          live.retry();
        } else {
          out.addError(const ServiceDisabledException());
        }
      }, onError: (Object _) {});
      if (shown) return;
      final last = await Geolocator.getLastKnownPosition();
      if (last != null && !shown) {
        show(last.latitude, last.longitude, last.accuracy);
      }
    } catch (_) {
      // No location on this device, or another screen is asking for the
      // permission this moment: the dot appears with the first fix.
    }
  }

  out = StreamController<LocationMarkerPosition?>.broadcast(
    onListen: () {
      shown = false;
      live.fix.addListener(onFix);
      live.acquire();
      if (live.isCurrent) onFix();
      unawaited(begin());
    },
    onCancel: () {
      live.fix.removeListener(onFix);
      live.release();
      unawaited(service?.cancel());
      service = null;
    },
  );
  return out.stream;
}

/// Hybrid map rotation (PRD v12 §4.9.4): while the phone moves, the
/// direction of travel ([travelDegrees], null when still) turns the map and
/// the cone; standing still for three seconds, the compass takes over again.
/// In a moving truck the compass swings with every steel panel and engine
/// vibration; the road's direction does not.
Stream<LocationMarkerHeading?> hybridHeadings(Stream<double?> travelDegrees) {
  StreamSubscription<LocationMarkerHeading?>? sensor;
  StreamSubscription<double?>? travel;
  DateTime? lastTravel;
  late final StreamController<LocationMarkerHeading?> out;
  out = StreamController<LocationMarkerHeading?>.broadcast(
    onListen: () {
      sensor = MapLocationSource.headings().listen((h) {
        final t = lastTravel;
        if (t != null &&
            DateTime.now().difference(t) < const Duration(seconds: 3)) {
          return;
        }
        out.add(h);
      }, onError: (Object _) {});
      travel = travelDegrees.listen((deg) {
        if (deg == null) return;
        lastTravel = DateTime.now();
        out.add(
          LocationMarkerHeading(
            heading: (deg % 360) * math.pi / 180,
            accuracy: math.pi * 0.05,
          ),
        );
      });
    },
    onCancel: () {
      unawaited(sensor?.cancel());
      unawaited(travel?.cancel());
    },
  );
  return out.stream;
}

/// One map's "you are here": its mode, and the streams its blue dot reads.
///
/// Make one per map, hand it to the [AppMap], and put a [YouAreHereLayer] and
/// [MapLocationButtons] among its children.
///
/// The app moves the map itself since v2.0.11; the marker package only draws
/// the dot. The package brought the zoom back to what it was at the last fix,
/// all the way to the next one: on a run, two fingers zoomed nothing for a
/// second, and then the map jumped.
class MapFollow extends ChangeNotifier {
  /// [positions] and [headings] default to the GPS and the rotation sensor.
  /// Turn-by-turn directions pass their own: positions placed on the route,
  /// and the direction of travel while moving (v1.12.9).
  MapFollow({
    Stream<LocationMarkerPosition?>? positions,
    Stream<LocationMarkerHeading?>? headings,
  }) {
    this.positions = (positions ?? MapLocationSource.positions()).map((at) {
      _here = at;
      _pilot?.track();
      return _drawn(at);
    });
    this.headings = (headings ?? MapLocationSource.headings()).map((to) {
      _facing = to;
      _pilot?.face();
      return to;
    });
  }

  /// The marker package gives an error, and no dot, for a place that does not
  /// say how sure it is (v2.0.18): that one is drawn without a halo.
  static LocationMarkerPosition? _drawn(LocationMarkerPosition? at) =>
      at == null || !at.accuracy.isNaN
      ? at
      : LocationMarkerPosition(
          latitude: at.latitude,
          longitude: at.longitude,
          accuracy: 0,
        );

  /// How close the map comes when it starts following.
  static const double followZoom = 17;

  /// How close it comes when navigating: the next streets, not the district.
  static const double navigationZoom = 17.5;

  /// The id of a move that is part of a turn: a zoom goes on meanwhile.
  static const String turning = 'turn';

  late final Stream<LocationMarkerPosition?> positions;
  late final Stream<LocationMarkerHeading?> headings;

  /// The last of [positions] and of [headings].
  LocationMarkerPosition? _here;
  LocationMarkerHeading? _facing;

  /// The layer on the map, which moves it (v2.0.9).
  _PilotState? _pilot;

  /// The flight to the person, until it is there.
  Future<bool>? _approach;

  /// Fingers zoom or turn the map ([hold]).
  bool _held = false;

  /// The zoom the map is still on its way to. Without one it keeps the zoom
  /// it has, whoever gave it.
  double? _zoom;

  FollowMode _mode = FollowMode.free;
  bool _disposed = false;

  FollowMode get mode => _mode;

  /// How many metres off the person's dot may be; null before there is one.
  double? get accuracy => _here?.accuracy;

  /// Whether the map is moved for the person now.
  bool get _leads =>
      !_disposed && _mode != FollowMode.free && _approach == null && !_held;

  /// Before Center brings the map to the person (v1.12.62): a screen whose
  /// drawer can cover most of the map lowers it first, and says how much it
  /// will cover then. Null when it stays as it is.
  double? Function()? makeRoom;

  /// Back to the person, when following: the part of the map in view changed
  /// (v1.12.62).
  void realign() => _pilot?.glide();

  /// Centre on the person and keep them there as they move. From anywhere
  /// else on the map it flies to them first, to the middle of what a drawer
  /// that will cover [covered] leaves in view.
  void follow({double? covered}) {
    final starts = _mode == FollowMode.free;
    _takeOver();
    if (starts) _zoom = followZoom;
    _set(FollowMode.follow);
    final flight = _approach = starts
        ? _pilot?.flyTo(_here, followZoom, covered: covered)
        : null;
    if (flight == null) return realign();
    unawaited(
      flight.then((there) {
        if (_approach != flight) return;
        _approach = null;
        // To where they are by now.
        if (there) realign();
      }),
    );
  }

  /// North up again: turned there, not switched.
  void turnNorth(MapController map) {
    final pilot = _pilot;
    if (pilot == null) {
      map.rotate(0);
    } else {
      pilot.turnNorth();
    }
  }

  /// Follow, and turn the map with them.
  void compass() {
    _takeOver();
    _set(FollowMode.compass);
    _pilot
      ?..glide()
      ..face(again: true);
  }

  /// The navigation view: on the person's latest position at [zoom], the way
  /// they travel pointing up, following from here on. What Re-centre restores
  /// after they look around the map by hand. Asked for before there is a
  /// position, it starts with the first.
  void navigate({double zoom = navigationZoom}) {
    _zoom = zoom;
    compass();
  }

  /// Stop following; the map stays where it is.
  void release() {
    _zoom = null;
    if (_approach != null) _takeOver();
    _pilot?.endGlide();
    if (_mode == FollowMode.compass) _pilot?.endTurn();
    _set(FollowMode.free);
  }

  /// No flight, and no turn: the map follows from here on.
  void _takeOver() {
    _approach = null;
    _pilot?.takeOver();
  }

  /// Fingers zoom or turn the map. Following waits for them, and keeps the
  /// zoom they give it.
  void hold() {
    if (_held) return;
    _held = true;
    _zoom = null;
    if (_approach != null) _takeOver();
    _pilot?.endGlide();
    if (_mode == FollowMode.compass) _pilot?.endTurn();
  }

  /// They have left it, after a look [around] with both of them or not.
  void letGo({bool around = false}) {
    if (!_held) return;
    _held = false;
    if (around) return release();
    _pilot
      ?..glide()
      ..face(again: true);
  }

  /// Told by the [AppMap]. Dragging the map with a finger leaves follow mode,
  /// as in Google Maps; turning it by hand leaves compass mode. A pinch to
  /// zoom changes neither.
  void onMapEvent(MapEvent event) {
    final source = event.source;
    if (source == MapEventSource.mapController) return;
    if (event is MapEventRotate) {
      _pilot?.endTurn();
      if (_mode == FollowMode.compass) _set(FollowMode.follow);
    }
    if (_mode == FollowMode.free) return;
    if (source == MapEventSource.dragStart ||
        source == MapEventSource.onDrag ||
        source == MapEventSource.flingAnimationController) {
      release();
    }
  }

  void _set(FollowMode mode) {
    if (_disposed || mode == _mode) return;
    _mode = mode;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// The blue dot, in the app's accent: where the phone is, how sure the GPS
/// is (the halo), and which way the phone faces (the cone). A map child.
///
/// [navigating] (v1.12.9) is for turn-by-turn directions, where a fix
/// arrives every second: the dot and the camera glide across the whole second
/// instead of jumping in 200 ms and waiting, turns ease in over half a
/// second, and the dot sits low on the screen so the road ahead shows.
class YouAreHereLayer extends StatelessWidget {
  const YouAreHereLayer({
    super.key,
    required this.follow,
    this.navigating = false,
    this.stale = false,
    this.cover,
  });

  final MapFollow follow;
  final bool navigating;

  /// The position is an old one, the GPS signal being lost: the dot at half
  /// strength (Figma RES-07), with no halo or cone that says otherwise.
  final bool stale;

  /// How much of the map a drawer over its bottom covers, from a [MapCover]
  /// around it (v1.12.62; 23 Nov 2026: "it centers the whole screen but the
  /// drawer blocks it"; answered "Visible center"). The person is put in the
  /// middle of what is left in view, and stays there as the drawer moves.
  final ValueListenable<double>? cover;

  /// Where the person sits: the middle of the map in view, or low in it
  /// while navigating, so the road ahead shows.
  @visibleForTesting
  static FocalPoint focalFor({
    required bool navigating,
    required double covered,
  }) {
    final ratio = navigating ? 0.4 : 0.0;
    final share = 0.5 + ratio / 2;
    return FocalPoint(
      ratio: Offset(0, ratio),
      offset: Offset(0, -share * covered),
    );
  }

  /// One fix's worth of motion, the dot's and the map's: on the way the next
  /// fix lands as this one finishes.
  Duration get _step => Duration(milliseconds: navigating ? 950 : 200);
  Curve get _pace => navigating ? Curves.linear : Curves.fastOutSlowIn;
  Duration get _turn => Duration(milliseconds: navigating ? 500 : 120);

  @override
  Widget build(BuildContext context) {
    final accent = context.pal.accent;
    return _Pilot(
      layer: this,
      child: CurrentLocationLayer(
        positionStream: follow.positions,
        headingStream: follow.headings,
        moveAnimationDuration: _step,
        moveAnimationCurve: _pace,
        rotateAnimationDuration: _turn,
        style: LocationMarkerStyle(
          marker: Opacity(
            opacity: stale ? 0.5 : 1,
            child: YouDot(onTheWay: navigating),
          ),
          markerSize: Size.square(navigating ? 30 : 24),
          showAccuracyCircle: !stale,
          showHeadingSector: !stale,
          markerDirection: MarkerDirection.heading,
          accuracyCircleColor: accent.withValues(alpha: 0.12),
          headingSectorColor: accent.withValues(alpha: 0.55),
          headingSectorRadius: 56,
        ),
      ),
    );
  }
}

/// Moves the map its layer is on, for [MapFollow] (v2.0.9).
class _Pilot extends StatefulWidget {
  const _Pilot({required this.layer, required this.child});

  final YouAreHereLayer layer;
  final Widget child;

  @override
  State<_Pilot> createState() => _PilotState();
}

class _PilotState extends State<_Pilot> with TickerProviderStateMixin {
  late final MapFlight _flight = MapFlight(this);
  AnimationController? _glide;
  AnimationController? _turn;
  Timer? _settle;

  /// Where the map last went for the person, and the way it was last turned.
  /// It moves again once they are this many pixels and degrees from there.
  LatLng? _aim;
  double? _course;
  static const double _stillPixels = 2;
  static const double _stillDegrees = 1.8;

  MapFollow get _follow => widget.layer.follow;
  MapController get _map => MapController.of(context);

  @override
  void initState() {
    super.initState();
    _follow._pilot = this;
    widget.layer.cover?.addListener(_coverMoved);
  }

  @override
  void didUpdateWidget(_Pilot old) {
    super.didUpdateWidget(old);
    if (old.layer.cover != widget.layer.cover) {
      old.layer.cover?.removeListener(_coverMoved);
      widget.layer.cover?.addListener(_coverMoved);
    }
    if (old.layer.follow == _follow) return;
    if (old.layer.follow._pilot == this) old.layer.follow._pilot = null;
    _follow._pilot = this;
  }

  @override
  void dispose() {
    if (_follow._pilot == this) _follow._pilot = null;
    widget.layer.cover?.removeListener(_coverMoved);
    _settle?.cancel();
    _flight.dispose();
    endGlide();
    endTurn();
    super.dispose();
  }

  /// Once the drawer has settled a following map goes back to the person.
  /// Someone standing still is brought out from under it too, not only at
  /// their next step.
  void _coverMoved() {
    _settle?.cancel();
    _settle = Timer(const Duration(milliseconds: 150), _follow.realign);
  }

  /// Where the person sits on the map, away from its middle.
  Offset _focus([double? covered]) => YouAreHereLayer.focalFor(
    navigating: widget.layer.navigating,
    covered: covered ?? widget.layer.cover?.value ?? 0,
  ).project(_map.camera.nonRotatedSize);

  /// Null when there is nowhere to fly yet, or nothing may move.
  Future<bool>? flyTo(
    LocationMarkerPosition? here,
    double zoom, {
    double? covered,
  }) {
    if (here == null || Motion.of(context).reduced) return null;
    return _flight.to(_map, here.latLng, zoom, offset: _focus(covered));
  }

  void takeOver() {
    MapFlight.endOn(_map);
    endGlide();
    endTurn();
  }

  /// Where it is now, and to wherever the person is next.
  void endGlide() {
    _glide?.dispose();
    _glide = _aim = null;
  }

  void endTurn() {
    _turn?.dispose();
    _turn = null;
  }

  /// The person's place is in: the map goes along, if they moved.
  void track() {
    final here = _follow._here?.latLng;
    if (here == null || !_follow._leads) return;
    if (_aim case final aim? when _follow._zoom == null) {
      final camera = _map.camera;
      final way =
          camera.latLngToScreenOffset(here) - camera.latLngToScreenOffset(aim);
      if (way.distance <= _stillPixels) return;
    }
    glide();
  }

  /// Brings the person to where they sit on the map, and the map to the zoom
  /// it was asked for, if to any.
  void glide() {
    final follow = _follow;
    final here = follow._here?.latLng;
    if (here == null || !follow._leads) return;
    final map = _map;
    final camera = map.camera;
    final focus = _focus();
    final from = camera.screenOffsetToLatLng(
      camera.nonRotatedSize.center(focus),
    );
    final zoom = follow._zoom;
    final pace = widget.layer._pace;
    endGlide();
    _aim = here;
    final glide = _glide = AnimationController(
      vsync: this,
      duration: widget.layer._step,
    );
    glide
      ..addListener(() {
        final t = pace.transform(glide.value);
        double on(double from, double to) => from + (to - from) * t;
        map.move(
          LatLng(
            on(from.latitude, here.latitude),
            on(from.longitude, here.longitude),
          ),
          zoom == null ? map.camera.zoom : on(camera.zoom, zoom),
          offset: focus,
        );
        if (glide.isCompleted && follow._zoom == zoom) follow._zoom = null;
      })
      ..forward();
  }

  /// The way the person faces is in: the map turns along in compass mode, if
  /// they turned, or [again].
  void face({bool again = false}) {
    final facing = _follow._facing;
    if (facing == null ||
        !_follow._leads ||
        _follow._mode != FollowMode.compass) {
      return;
    }
    final course = -facing.heading * 180 / math.pi;
    if (_course case final last? when !again) {
      if (_shortest(last, course).abs() <= _stillDegrees) return;
    }
    _course = course;
    _turnTo(course, widget.layer._turn, Curves.easeOut);
  }

  void turnNorth() {
    if (Motion.of(context).reduced) {
      endTurn();
      _map.rotate(0);
      return;
    }
    _turnTo(
      0,
      Duration(milliseconds: widget.layer.navigating ? 500 : 300),
      Motion.standard,
    );
  }

  /// Around where the person sits, so they stay there.
  void _turnTo(double course, Duration time, Curve curve) {
    endTurn();
    final map = _map;
    final from = map.camera.rotation;
    final way = _shortest(from, course);
    final turn = _turn = AnimationController(vsync: this, duration: time);
    turn
      ..addListener(
        () => map.rotateAroundPoint(
          turn.isCompleted ? course : from + way * curve.transform(turn.value),
          offset: _focus(),
          id: MapFollow.turning,
        ),
      )
      ..forward();
  }

  static double _shortest(double from, double to) =>
      (to - from + 180) % 360 - 180;

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Wrap a drawer over a map in this, and hand [cover] to the map's
/// [YouAreHereLayer]: it says how much of the screen the drawer covers,
/// measured from its top edge after each frame it moves in (v1.12.62).
class MapCover extends SingleChildRenderObjectWidget {
  const MapCover({super.key, required this.cover, super.child});

  final ValueNotifier<double> cover;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderMapCover(cover, MediaQuery.sizeOf(context).height);

  @override
  void updateRenderObject(BuildContext context, RenderMapCover renderObject) {
    renderObject
      ..cover = cover
      ..screen = MediaQuery.sizeOf(context).height;
  }
}

class RenderMapCover extends RenderProxyBox {
  RenderMapCover(this.cover, this.screen);

  ValueNotifier<double> cover;
  double screen;
  bool _queued = false;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    if (_queued) return;
    _queued = true;
    // Where it is on screen once the frame is done, never during it.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (!attached || !hasSize) return;
      final top = localToGlobal(Offset.zero).dy;
      final covered = (screen - top).clamp(0.0, screen).toDouble();
      if ((cover.value - covered).abs() >= 1) cover.value = covered;
    });
  }
}

/// Where a map opens, moved to the middle of the part its drawer leaves in
/// view, as the location button puts a person there. [covered] is how much
/// of the map the drawer takes.
void openInView(MapController map, double covered) => map.move(
  map.camera.center,
  map.camera.zoom,
  offset: Offset(0, -covered / 2),
);

/// The place in the middle of the part of the map that a drawer of
/// [covered] leaves in view.
LatLng middleInView(MapCamera camera, double covered) {
  final size = camera.nonRotatedSize;
  return camera.screenOffsetToLatLng(
    Offset(size.width / 2, (size.height - covered) / 2),
  );
}

/// Google Maps' two map buttons, as a map child: a compass that appears once
/// the map is turned (tap: north up again), and the location button, which
/// steps free → follow → compass → follow. A screen's own map controls
/// ([above], [MapControlButton]s) stand over them, so none overlaps.
class MapLocationButtons extends StatelessWidget {
  const MapLocationButtons({
    super.key,
    required this.follow,
    this.alignment = Alignment.centerRight,
    this.padding = const EdgeInsets.all(16),
    this.above = const [],
    this.cover,
  });

  final MapFollow follow;
  final AlignmentGeometry alignment;
  final EdgeInsetsGeometry padding;

  /// Over them, as Figma COO-08 stacks them: Map layers, then the rotation.
  final List<Widget> above;

  /// How much of the map a drawer covers ([MapCover]). With it they never lie
  /// under the drawer: on a short phone it hid half of one (v2.0.14).
  final ValueListenable<double>? cover;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final controller = MapController.of(context);
    final turn = camera.rotation % 360;
    final turned = turn > 0.5 && turn < 359.5;
    return CustomSingleChildLayout(
      delegate: _ClearOfDrawer(
        alignment.resolve(Directionality.of(context)),
        cover,
      ),
      child: Padding(
        padding: padding,
        child: ListenableBuilder(
          listenable: follow,
          builder: (context, _) {
            final mode = follow.mode;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final control in above) ...[
                  control,
                  const SizedBox(height: 8),
                ],
                if (turned) ...[
                  MapControlButton(
                    label: t('Point the map north'),
                    onTap: () {
                      if (follow.mode == FollowMode.compass) follow.follow();
                      follow.turnNorth(controller);
                    },
                    // The arrow turns with the map, so it always points north.
                    child: Transform.rotate(
                      angle: camera.rotationRad,
                      child: Icon(
                        AppIcons.navigation,
                        size: 24,
                        color: context.pal.statusMark(context.pal.live),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                MapControlButton(
                  label: switch (mode) {
                    FollowMode.free => t('Show where I am'),
                    FollowMode.follow => t('Turn the map with me'),
                    FollowMode.compass => t('Stop turning the map'),
                  },
                  onTap: () {
                    switch (mode) {
                      case FollowMode.free:
                        follow.follow(covered: follow.makeRoom?.call());
                      case FollowMode.follow:
                        follow.compass();
                      case FollowMode.compass:
                        follow.follow();
                        follow.turnNorth(controller);
                    }
                  },
                  child: Icon(
                    switch (mode) {
                      FollowMode.free => AppIcons.locationSearching,
                      FollowMode.follow => AppIcons.myLocation,
                      FollowMode.compass => AppIcons.explore,
                    },
                    size: 24,
                    color: mode == FollowMode.free
                        ? context.pal.onBackground
                        : context.pal.accent,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Its child where [alignment] puts it, or as much higher as the drawer over
/// the map needs.
class _ClearOfDrawer extends SingleChildLayoutDelegate {
  _ClearOfDrawer(this.alignment, this.cover) : super(relayout: cover);

  final Alignment alignment;
  final ValueListenable<double>? cover;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size child) {
    final at = alignment.inscribe(child, Offset.zero & size).topLeft;
    final lowest = size.height - (cover?.value ?? 0) - child.height;
    return Offset(at.dx, math.max(0, math.min(at.dy, lowest)));
  }

  @override
  bool shouldRelayout(_ClearOfDrawer old) =>
      old.alignment != alignment || old.cover != cover;
}

/// A map control (04 · Icon button, Overlay): a 48 px glass square with a
/// hairline, its [label] said and shown as a tooltip.
class MapControlButton extends StatelessWidget {
  const MapControlButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: label,
        // A map control (04 · Icon button, Overlay): a 48 px square at the
        // control radius with a hairline, no shadow. Glass strong without
        // its own blur — the map already blurs behind its chips, card and
        // sheet, and the design keeps blurred surfaces to three.
        child: Material(
          color: MapGlass.strong(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.control),
            side: BorderSide(color: context.pal.line),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.control),
            onTap: onTap,
            child: SizedBox.square(dimension: 48, child: Center(child: child)),
          ),
        ),
      ),
    );
  }
}

/// You on the map (04 · Map marker, Kind=You): an 18 px dot in
/// color/map/you with a 1.5 px white edge, on a 24 px ground plate that keeps
/// it visible over light tiles. No glyph. Give it 24 px.
class YouDot extends StatelessWidget {
  const YouDot({super.key, this.onTheWay = false});

  /// Figma's selected size, for the directions being followed: a 26 px disc
  /// on a 30 px backing, in place of 21 on 24.
  final bool onTheWay;

  @override
  Widget build(BuildContext context) {
    return Container(
      // color/background/ground: dark on the dark map, the pale ground on
      // the light one, as the incident marker's plate.
      decoration: BoxDecoration(
        color: context.pal.background,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Container(
        width: onTheWay ? 26 : 21,
        height: onTheWay ? 26 : 21,
        decoration: BoxDecoration(
          color: context.pal.you,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: onTheWay ? 2 : 1.5),
        ),
      ),
    );
  }
}
