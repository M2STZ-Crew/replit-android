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

/// How every map in the app may be handled: drag, pinch, double-tap, fling,
/// and turn with two fingers — as in Google Maps. Turning needs a deliberate
/// twist (flutter_map's 20° threshold), so an ordinary pinch never tilts the
/// map by accident, and the compass button puts north back up.
const InteractionOptions kMapGestures = InteractionOptions(
  flags: InteractiveFlag.all,
);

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
/// Make one per map, hand [onMapEvent] to the map's options, and put a
/// [YouAreHereLayer] and [MapLocationButtons] among its children.
class MapFollow extends ChangeNotifier {
  /// [positions] and [headings] default to the GPS and the rotation sensor.
  /// Turn-by-turn directions pass their own: positions placed on the route,
  /// and the direction of travel while moving (v1.12.9).
  MapFollow({
    Stream<LocationMarkerPosition?>? positions,
    Stream<LocationMarkerHeading?>? headings,
  }) : headings = headings ?? MapLocationSource.headings() {
    this.positions = (positions ?? MapLocationSource.positions()).map(
      (at) => _here = at,
    );
  }

  /// How close the map comes when it starts following.
  static const double followZoom = 17;

  /// How close it comes when navigating: the next streets, not the district.
  static const double navigationZoom = 17.5;

  late final Stream<LocationMarkerPosition?> positions;
  final Stream<LocationMarkerHeading?> headings;

  /// The last of [positions].
  LocationMarkerPosition? _here;

  /// The layer on the map, which flies it (v2.0.9).
  _PilotState? _pilot;

  /// On the way to the person: the layer leaves the map to the flight.
  bool _approaching = false;
  late final StreamController<double?> _alignPosition =
      StreamController.broadcast(onListen: _giveWaiting);
  final StreamController<void> _alignDirection = StreamController.broadcast();

  FollowMode _mode = FollowMode.free;
  bool _disposed = false;

  FollowMode get mode => _mode;

  /// Before Center brings the map to the person (v1.12.62): a screen whose
  /// drawer can cover most of the map lowers it first, and says how much it
  /// will cover then. Null when it stays as it is.
  double? Function()? makeRoom;

  /// The moves to the person the map is told to make, for tests.
  @visibleForTesting
  Stream<double?> get alignments => _alignPosition.stream;

  /// Back to the person at the same zoom, when following: the part of the
  /// map in view changed (v1.12.62). Still on its way to the zoom
  /// [navigate] gave, the map goes on to that one.
  void realign() {
    if (_disposed || _mode == FollowMode.free) return;
    final until = _zoomingUntil;
    _alignPosition.add(
      until != null && DateTime.now().isBefore(until) ? _zoom : null,
    );
  }

  double? _zoom;
  DateTime? _zoomingUntil;

  /// Centre on the person and keep them there as they move. From anywhere
  /// else on the map it flies to them first, to the middle of what a drawer
  /// that will cover [covered] leaves in view.
  void follow({double? covered}) {
    _pilot?.takeOver();
    final flight = _mode == FollowMode.free
        ? _pilot?.flyTo(_here, followZoom, covered: covered)
        : null;
    _set(FollowMode.follow);
    if (flight == null) {
      _alignPosition.add(followZoom);
      return;
    }
    _approaching = true;
    unawaited(
      flight.then((there) {
        if (_disposed) return;
        _approaching = false;
        notifyListeners();
        // To where they are by now.
        if (there && _mode != FollowMode.free) _alignPosition.add(followZoom);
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
    _pilot?.takeOver();
    _set(FollowMode.compass);
    _alignPosition.add(_approaching ? followZoom : null);
    _alignDirection.add(null);
  }

  /// The navigation view: on the person's latest position at [zoom], the way
  /// they travel pointing up, following from here on. What Re-centre restores
  /// after they look around the map by hand.
  void navigate({double zoom = navigationZoom}) {
    _pilot?.takeOver();
    _set(FollowMode.compass);
    _zoom = zoom;
    _zoomingUntil = DateTime.now().add(const Duration(seconds: 1));
    if (_alignPosition.hasListener) {
      _alignPosition.add(zoom);
    } else {
      _waiting = zoom;
    }
    _alignDirection.add(null);
  }

  /// A zoom asked for before the dot was on the map, by a run that starts as
  /// its screen opens. The layer hears nothing until its first position, and
  /// has none to move to until the frame after.
  double? _waiting;

  void _giveWaiting() {
    if (_waiting == null) return;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        final zoom = _waiting;
        _waiting = null;
        if (!_disposed && zoom != null) _alignPosition.add(zoom);
      })
      ..scheduleFrame();
  }

  /// Stop following; the map stays where it is.
  void release() {
    _waiting = null;
    _zoomingUntil = null;
    if (_approaching) _pilot?.takeOver();
    _set(FollowMode.free);
  }

  /// For [MapOptions.onMapEvent]. Dragging the map with a finger leaves follow
  /// mode, as in Google Maps; turning it by hand leaves compass mode. A pinch
  /// to zoom changes neither.
  void onMapEvent(MapEvent event) {
    if (_mode == FollowMode.free) return;
    final source = event.source;
    if (source == MapEventSource.dragStart ||
        source == MapEventSource.onDrag ||
        source == MapEventSource.flingAnimationController) {
      release();
    } else if (_mode == FollowMode.compass &&
        event is MapEventRotate &&
        source != MapEventSource.mapController) {
      _set(FollowMode.follow);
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
    unawaited(_alignPosition.close());
    unawaited(_alignDirection.close());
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

  /// One fix's worth of motion: the next fix lands as this one finishes.
  static const Duration _glide = Duration(milliseconds: 950);
  static const Duration _turn = Duration(milliseconds: 500);

  @override
  Widget build(BuildContext context) {
    final cover = this.cover;
    if (cover == null) return _layer(context, 0);
    return _CoverWatch(cover: cover, follow: follow, builder: _layer);
  }

  /// [makingRoom] is the one move that takes the person out from under a
  /// drawer: the package skips any move to a place the map is already on.
  Widget _layer(
    BuildContext context,
    double covered, {
    bool makingRoom = false,
  }) {
    final accent = context.pal.accent;
    return _Pilot(
      follow: follow,
      navigating: navigating,
      covered: covered,
      builder: (context) => CurrentLocationLayer(
        positionStream: follow.positions,
        headingStream: follow.headings,
        alignPositionStream: follow._alignPosition.stream,
        alignDirectionStream: follow._alignDirection.stream,
        alignPositionOnUpdate:
            follow.mode == FollowMode.free || follow._approaching
            ? AlignOnUpdate.never
            : AlignOnUpdate.always,
        alignDirectionOnUpdate: follow.mode == FollowMode.compass
            ? AlignOnUpdate.always
            : AlignOnUpdate.never,
        focalPoint: focalFor(navigating: navigating, covered: covered),
        positionThreshold: makingRoom ? -1 : 2,
        moveAnimationDuration: navigating
            ? _glide
            : const Duration(milliseconds: 200),
        moveAnimationCurve: navigating ? Curves.linear : Curves.fastOutSlowIn,
        alignPositionAnimationDuration: navigating
            ? _glide
            : const Duration(milliseconds: 200),
        alignPositionAnimationCurve: navigating
            ? Curves.linear
            : Curves.fastOutSlowIn,
        rotateAnimationDuration: navigating
            ? _turn
            : const Duration(milliseconds: 120),
        alignDirectionAnimationDuration: navigating
            ? _turn
            : const Duration(milliseconds: 120),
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

/// Flies the map its layer is on, for [MapFollow] (v2.0.9).
class _Pilot extends StatefulWidget {
  const _Pilot({
    required this.follow,
    required this.navigating,
    required this.covered,
    required this.builder,
  });

  final MapFollow follow;
  final bool navigating;
  final double covered;
  final WidgetBuilder builder;

  @override
  State<_Pilot> createState() => _PilotState();
}

class _PilotState extends State<_Pilot> with TickerProviderStateMixin {
  late final MapFlight _flight = MapFlight(this);
  AnimationController? _turn;

  @override
  void initState() {
    super.initState();
    widget.follow._pilot = this;
  }

  @override
  void didUpdateWidget(_Pilot old) {
    super.didUpdateWidget(old);
    if (old.follow == widget.follow) return;
    if (old.follow._pilot == this) old.follow._pilot = null;
    widget.follow._pilot = this;
  }

  @override
  void dispose() {
    if (widget.follow._pilot == this) widget.follow._pilot = null;
    _flight.dispose();
    _turn?.dispose();
    super.dispose();
  }

  /// Where the person sits on the map, away from its middle.
  Offset _focus(MapController map, [double? covered]) =>
      YouAreHereLayer.focalFor(
        navigating: widget.navigating,
        covered: covered ?? widget.covered,
      ).project(map.camera.nonRotatedSize);

  /// Null when there is nowhere to fly yet, or nothing may move.
  Future<bool>? flyTo(
    LocationMarkerPosition? here,
    double zoom, {
    double? covered,
  }) {
    if (here == null || Motion.of(context).reduced) return null;
    final map = MapController.of(context);
    return _flight.to(map, here.latLng, zoom, offset: _focus(map, covered));
  }

  /// The map follows the person from here on: no flight, and no turn.
  void takeOver() {
    MapFlight.endOn(MapController.of(context));
    _turn?.dispose();
    _turn = null;
  }

  /// Around where the person sits, so they stay there. Not shorter than the
  /// layer's own turn, which may still be running and must not end last.
  void turnNorth() {
    final map = MapController.of(context);
    _turn?.dispose();
    _turn = null;
    if (Motion.of(context).reduced) {
      map.rotate(0);
      return;
    }
    // The short way round.
    final from = (map.camera.rotation + 180) % 360 - 180;
    final turn = _turn = AnimationController(
      vsync: this,
      duration: widget.navigating
          ? YouAreHereLayer._turn
          : const Duration(milliseconds: 300),
    );
    turn
      ..addListener(
        () => map.rotateAroundPoint(
          from * (1 - Motion.standard.transform(turn.value)),
          offset: _focus(map),
        ),
      )
      ..forward();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.follow,
    builder: (context, _) => widget.builder(context),
  );
}

/// Rebuilds the layer as the drawer moves, and once it settles brings a
/// following map back to the person.
class _CoverWatch extends StatefulWidget {
  const _CoverWatch({
    required this.cover,
    required this.follow,
    required this.builder,
  });

  final ValueListenable<double> cover;
  final MapFollow follow;
  final Widget Function(BuildContext context, double covered, {bool makingRoom})
  builder;

  @override
  State<_CoverWatch> createState() => _CoverWatchState();
}

class _CoverWatchState extends State<_CoverWatch> {
  Timer? _settle;
  bool _makingRoom = false;

  @override
  void initState() {
    super.initState();
    widget.cover.addListener(_moved);
  }

  @override
  void didUpdateWidget(_CoverWatch old) {
    super.didUpdateWidget(old);
    if (old.cover != widget.cover) {
      old.cover.removeListener(_moved);
      widget.cover.addListener(_moved);
    }
  }

  @override
  void dispose() {
    _settle?.cancel();
    widget.cover.removeListener(_moved);
    super.dispose();
  }

  void _moved() {
    if (!mounted) return;
    setState(() {});
    _settle?.cancel();
    _settle = Timer(const Duration(milliseconds: 150), _makeRoom);
  }

  /// Someone standing still is brought out too, not only at their next step.
  void _makeRoom() {
    if (!mounted) return;
    // Not into a flight to them: once it is there.
    if (widget.follow._approaching) {
      _settle = Timer(const Duration(milliseconds: 150), _makeRoom);
      return;
    }
    setState(() => _makingRoom = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.follow.realign();
      setState(() => _makingRoom = false);
    });
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, widget.cover.value, makingRoom: _makingRoom);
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
  });

  final MapFollow follow;
  final AlignmentGeometry alignment;
  final EdgeInsetsGeometry padding;

  /// Over them, as Figma COO-08 stacks them: Map layers, then the rotation.
  final List<Widget> above;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final controller = MapController.of(context);
    final turn = camera.rotation % 360;
    final turned = turn > 0.5 && turn < 359.5;
    return Align(
      alignment: alignment,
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
