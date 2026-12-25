import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_location_marker/flutter_map_location_marker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../api/api_client.dart';
import '../location/live_position.dart';
import '../location/responder_tracker.dart';
import '../navigation/instructions.dart';
import '../navigation/nav_route.dart';
import '../navigation/navigation_controller.dart';
import '../navigation/routing_service.dart';
import '../navigation/voice_guide.dart';
import '../theme.dart';
import '../widgets/app_icons.dart';
import '../widgets/coordinator_kit.dart';
import '../widgets/design.dart';
import '../widgets/drag_down_sheet.dart';
import '../widgets/fire_ripple.dart';
import '../widgets/lane_strip.dart';
import '../widgets/maneuver_arrow.dart';
import '../widgets/map_glass.dart';
import '../widgets/map_marker.dart';
import '../widgets/map_layers.dart';
import '../widgets/map_tiles.dart';
import '../widgets/you_are_here.dart';
import '../i18n/fire_names.dart';
import '../i18n/i18n.dart';
import '../widgets/responsive_frame.dart';
import '../models/alarm_status.dart';
import '../models/area_view.dart' show clockText;
import '../widgets/alarm_status_banner.dart';
import '../models/field_ops.dart' show ArrivalAnswers;
import '../widgets/field_ops.dart' show ArrivalChoice, showArrivalSheet;
import '../widgets/toast.dart';
import '../widgets/whole_words.dart';

/// Where the directions lead: a citizen walking to a shelter, a responder
/// or coordinator driving to a fire, or staff driving to a place on their
/// map, a hydrant or other water source (v1.12.55, 19 Nov 2026: "shelters
/// and hydrants for staffs (4 wheeled car)").
enum DirectionsTo { shelter, fire, place }

/// What a run to a fire knows beyond the route (06 · C10): the Area, where
/// it is in words, and — for someone responding — how to say they are there.
class FireRun {
  const FireRun({
    required this.areaId,
    required this.areaName,
    this.place,
    this.street,
    this.markArrived,
    this.declineNoFire,
    this.readArea,
  });

  final String areaId;

  /// The fire's name as the server gives it, in English: "Near F. Victor
  /// Street". Shown through [fireName].
  final String areaName;

  /// "F. Victor Street, Barangay 76", when the place is known.
  final String? place;

  /// "F. Victor Street", when known: the arrival sheet's "Near F. Victor
  /// Street".
  final String? street;

  /// Marks this person on scene (POST /incidents/{id}/arrived). Null when
  /// they are not responding: only someone on the way may arrive.
  final Future<void> Function()? markArrived;

  /// Opens the decline report (Figma RES-15) for a fire team on the way;
  /// true once the incident is declined. Null for everyone else, who are
  /// only marked on scene.
  final Future<bool> Function()? declineNoFire;

  /// Reads the Area (GET /areas/{id}) for its centre and status; tests give
  /// their own.
  final Future<Map<String, dynamic>> Function()? readArea;
}

/// Road directions from the phone's live position to a fire. The incident's
/// coordinates must exist — callers offer the button only when they do.
/// With [areaId] (or [run]), the destination follows the incident: as more
/// reports join it, its centre moves, and the route moves with it. [choose]
/// offers every route first (COO-09) instead of driving at once.
Future<void> openRouteToFire(
  BuildContext context, {
  required double lat,
  required double lng,
  required String name,
  String? areaId,
  FireRun? run,
  bool choose = false,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => DirectionsScreen(
        destLat: lat,
        destLng: lng,
        destName: name,
        to: DirectionsTo.fire,
        run: run,
        choose: choose,
        refreshDestination: areaId == null || run != null
            ? null
            : () => _areaCentre(areaId),
      ),
    ),
  );
}

/// Road directions for staff from the phone's live position to a place on
/// their map: a hydrant, body of water or cistern ([kind] is its marker).
Future<void> openRouteToPlace(
  BuildContext context, {
  required double lat,
  required double lng,
  required String name,
  required MapMarkerKind kind,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => DirectionsScreen(
        destLat: lat,
        destLng: lng,
        destName: name,
        to: DirectionsTo.place,
        placeKind: kind,
      ),
    ),
  );
}

/// The incident's current centre, or null when it could not be read.
Future<LatLng?> _areaCentre(String areaId) async {
  final area = await ApiClient().getArea(areaId);
  final lat = (area['centroid_lat'] as num?)?.toDouble();
  final lng = (area['centroid_lng'] as num?)?.toDouble();
  return lat == null || lng == null ? null : LatLng(lat, lng);
}

/// Turn-by-turn directions, as Google Maps gives them (v1.12.9): a citizen
/// to an evacuation site on foot, or a responder or coordinator to the fire
/// by road ([to]).
///
/// The screen draws and listens; the work is elsewhere — routes from
/// [RoutingService] (Mapbox `driving-traffic`, OSRM when Mapbox cannot
/// answer), progress, rerouting and voice cues from [NavigationController],
/// speech from [VoiceGuide], and one GPS stream at a fix a second from
/// [LivePosition].
///
/// - **Before Start**, every route the provider offered is on the map (the
///   chosen one in coral, the others dotted grey) and on a sheet as a card
///   with its time, distance and main road; the quickest is marked and
///   chosen, and tapping another, card or line, chooses it (Figma COO-09).
///   A Responder's run to a fire skips this and starts at once (RES-06); a
///   Coordinator's does not ([choose]).
/// - **After Start**, the map follows heading-up with the dot low on the
///   screen, the next maneuver is in a banner ("250 m — Turn left onto Taft
///   Avenue"), the voice says it, and the time, distance and arrival clock
///   count down. Moving the map by hand stops the following; Re-centre
///   brings the navigation view back.
/// - **Off the route**, a new one is fetched from where they are, and the
///   banner, voice and numbers follow the new route. When routing fails the
///   last route stays and the card says so; it is never replaced by a route
///   that was not calculated.
///
/// The route starts from the phone's live GPS. For a fire there is no other
/// honest starting point: with location off or refused the screen says so and
/// offers to try again, and draws no route rather than inventing one. A shelter
/// route may start from where the citizen sent their report ([originLat]).
class DirectionsScreen extends StatefulWidget {
  const DirectionsScreen({
    super.key,
    required this.destLat,
    required this.destLng,
    required this.destName,
    this.originLat,
    this.originLng,
    this.fetchRoute,
    this.refreshDestination,
    this.voice,
    this.to = DirectionsTo.shelter,
    this.run,
    this.choose = false,
    this.placeKind,
  });

  final double destLat;
  final double destLng;
  final String destName;
  final double? originLat;
  final double? originLng;

  /// Where routes come from: [RoutingService] when none is given. Tests
  /// give their own.
  final RouteFetch? fetchRoute;

  /// Reads the destination again, every [destinationEvery]; null keeps it
  /// fixed.
  final Future<LatLng?> Function()? refreshDestination;

  /// Speaks the instructions; tests give a silent one.
  final VoiceGuide? voice;

  /// A shelter on foot, or a fire by road.
  final DirectionsTo to;

  /// The Area being driven to, when there is one.
  final FireRun? run;

  /// To a fire: choose the road, then Start (Figma COO-09, after a
  /// Coordinator's "Accept and go"). Anywhere else that is always so.
  final bool choose;

  /// What a [DirectionsTo.place] is: its marker, colour and glyph.
  final MapMarkerKind? placeKind;

  /// This close to a shelter counts as there.
  static const double arrivedWithinMetres = 30;

  /// This close to a fire counts as there: the server's On scene radius.
  static const double atTheFireWithinMetres = 100;

  /// How often the incident's centre is read again while the screen is open.
  static const Duration destinationEvery = Duration(seconds: 30);

  @override
  State<DirectionsScreen> createState() => _DirectionsScreenState();
}

class _DirectionsScreenState extends State<DirectionsScreen> {
  final MapController _map = MapController();
  final ValueNotifier<double> _cover = ValueNotifier(0);
  late final StreamController<LocationMarkerPosition?> _dot =
      StreamController.broadcast(onListen: _showLastDot);
  final StreamController<double?> _travel = StreamController.broadcast();
  late final MapFollow _follow = MapFollow(
    positions: _dot.stream,
    headings: hybridHeadings(_travel.stream),
  );
  late final VoiceGuide _voice = widget.voice ?? VoiceGuide();
  late final NavigationController _nav;
  StreamSubscription<NavDisplay>? _displaySub;
  StreamSubscription<String>? _speechSub;
  Timer? _tick;
  Timer? _destinationTimer;

  LatLng? _origin;

  /// No GPS and no other honest starting point: nothing to route from.
  bool _noLocation = false;
  bool _framed = false;

  /// The Area's status, as last read ([FireRun]).
  String? _areaStatus;

  /// The fire's alarm status, read with it (v1.12.60).
  AlarmStatus? _alarm;
  bool _arriving = false;

  /// The run reached the fire and that has been acted on, once.
  bool _arrivalHandled = false;

  /// Water layers drawn while driving (the Map layers button).
  final Set<String> _water = {};
  final Map<String, List<LatLng>> _waterPoints = {};

  bool get _toFire => widget.to == DirectionsTo.fire;

  /// Staff driving to a place on their map (v1.12.55): a drive like the
  /// fire's, chosen and started like a shelter's.
  bool get _toPlace => widget.to == DirectionsTo.place;

  bool get _driving => _toFire || _toPlace;

  /// The routes are being chosen: nobody is on the way yet.
  bool get _choosing =>
      !_noLocation &&
      !_nav.navigating &&
      !_nav.arrived &&
      (!_toFire || widget.choose);

  /// On the way, or there: the run panel is up.
  bool get _onRun => !_noLocation && !_choosing;

  /// What this leads to, in words: a fire by its street, anything else by
  /// its name.
  String get _where => switch (widget.run?.street) {
    final street? => t('Near {street}', {'street': street}),
    null => _fire,
  };

  /// The fire's own name in the app's language.
  String get _fire => fireNameOr(widget.run?.areaName, widget.destName);

  /// What the destination is drawn as: the fire, the staff's place, or the
  /// shelter a resident walks to.
  MapMarkerKind get _destKind => _toFire
      ? MapMarkerKind.incident
      : _toPlace
      ? widget.placeKind ?? MapMarkerKind.water
      : MapMarkerKind.shelter;

  TravelMode get _mode => _driving ? TravelMode.driving : TravelMode.walking;

  @override
  void initState() {
    super.initState();
    final service = RoutingService();
    _nav = NavigationController(
      destination: LatLng(widget.destLat, widget.destLng),
      mode: _mode,
      destinationName: _toFire ? 'the fire' : widget.destName,
      arrivedWithinMetres: _toFire
          ? DirectionsScreen.atTheFireWithinMetres
          : DirectionsScreen.arrivedWithinMetres,
      fetch:
          widget.fetchRoute ??
          (from, to, {headingDeg}) =>
              service.routes(from, to, mode: _mode, headingDeg: headingDeg),
      liveAlternatives: _toFire,
    )..addListener(_changed);
    // A Responder's run starts at once on the quickest road, with the other
    // way in grey (RES-04 leads to RES-06). A Coordinator chooses first.
    if (_toFire && !widget.choose) {
      _nav.setNavigating(true);
      _follow.compass();
    }
    _displaySub = _nav.displays.listen((d) {
      _dot.add(
        _lastDot = LocationMarkerPosition(
          latitude: d.point.latitude,
          longitude: d.point.longitude,
          accuracy: d.accuracy ?? double.nan,
        ),
      );
      _travel.add(d.travelHeadingDeg);
    });
    _speechSub = _nav.announcements.listen((text) => _voice.speak(text));
    unawaited(_voice.load());
    if (widget.originLat != null && widget.originLng != null) {
      _origin = LatLng(widget.originLat!, widget.originLng!);
    }
    LivePosition.instance.acquire(precise: true);
    LivePosition.instance.fix.addListener(_onFix);
    // The arrival clock moves on while standing still; so does "no GPS".
    _tick = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
    });
    if (widget.run != null) unawaited(_refreshDestination());
    if (widget.refreshDestination != null || widget.run != null) {
      _destinationTimer = Timer.periodic(
        DirectionsScreen.destinationEvery,
        (_) => _refreshDestination(),
      );
    }
    _refineLocationThenRoute();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _destinationTimer?.cancel();
    LivePosition.instance.fix.removeListener(_onFix);
    LivePosition.instance.release(precise: true);
    unawaited(_displaySub?.cancel());
    unawaited(_speechSub?.cancel());
    unawaited(_voice.stop());
    _nav
      ..removeListener(_changed)
      ..dispose();
    _follow.dispose();
    _cover.dispose();
    _routeHits.dispose();
    unawaited(_dot.close());
    unawaited(_travel.close());
    super.dispose();
  }

  LocationMarkerPosition? _lastDot;

  /// The map is drawn after the first fix: it starts with that one, not with
  /// the next.
  void _showLastDot() {
    if (_lastDot case final dot?) _dot.add(dot);
  }

  /// How close the run is seen: the next streets by road; with no road route,
  /// far enough out that the fire shows whichever way the map turns.
  double get _runZoom {
    final route = _nav.route;
    if (route == null || !route.approximate) return MapFollow.navigationZoom;
    final metres = _nav.progress?.remainingMetres ?? route.length;
    // From the person to the banner, less half the fire's marker.
    const clear = 90.0;
    final widest = 156543.03 * math.cos(_nav.destination.latitudeInRad);
    return (math.log(widest * clear / math.max(metres, 1)) / math.ln2).clamp(
      10.0,
      MapFollow.navigationZoom,
    );
  }

  double? _givenZoom;

  /// Follows the run at [_runZoom] from its first route on. A zoom pinched by
  /// hand stays until that changes by half a level.
  void _followRun() {
    if (_nav.route == null || !_onRun || _follow.mode != FollowMode.compass) {
      return;
    }
    final zoom = _runZoom;
    if (_givenZoom case final given? when (given - zoom).abs() < 0.5) return;
    _givenZoom = zoom;
    _follow.navigate(zoom: zoom);
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    _followRun();
    if (!_framed && _nav.routes.isNotEmpty) {
      _framed = true;
      if (!_nav.navigating) _fitRoute();
    }
    if (_toFire && _nav.arrived && !_arrivalHandled) {
      _arrivalHandled = true;
      unawaited(_reachedTheFire());
    }
  }

  /// Within reach of the fire: navigation ends there, and someone responding
  /// is marked on scene without having to press anything — the server's own
  /// GPS check may beat this to it, which counts the same.
  Future<void> _reachedTheFire() async {
    if (_nav.navigating) _nav.setNavigating(false);
    _follow.release();
    if (widget.run?.markArrived != null && _areaStatus != 'arrived') {
      await _markArrived();
    }
  }

  void _onFix() {
    final fix = LivePosition.instance.fix.value;
    if (fix != null) _nav.onFix(fix);
  }

  Future<void> _refineLocationThenRoute() async {
    if (_noLocation) setState(() => _noLocation = false);
    // Best-effort: use the freshest GPS as the start point.
    try {
      if (await Geolocator.isLocationServiceEnabled()) {
        var perm = await Geolocator.checkPermission();
        if (perm == LocationPermission.denied) {
          perm = await Geolocator.requestPermission();
        }
        if (perm != LocationPermission.denied &&
            perm != LocationPermission.deniedForever) {
          final pos = await Geolocator.getCurrentPosition();
          _origin = LatLng(pos.latitude, pos.longitude);
          // Permission is settled: from here on the position is live.
          LivePosition.instance.offer(_origin!, accuracy: pos.accuracy);
        }
      }
    } catch (_) {
      // keep the passed origin, if there is one
    }
    if (!mounted) return;
    if (_origin == null) {
      // Never route from a made-up point: say what is missing instead.
      setState(() => _noLocation = true);
      return;
    }
    if (LivePosition.instance.fix.value == null) {
      LivePosition.instance.offer(_origin!);
    }
    await _nav.start(_origin!);
  }

  Future<void> _refreshDestination() async {
    try {
      final run = widget.run;
      LatLng? to;
      if (run != null) {
        // One read for both: where the Area is now, and how far it has got.
        final area =
            await (run.readArea ?? () => ApiClient().getArea(run.areaId))();
        final status = area['status'] as String?;
        final alarm = AlarmStatus.of(area);
        if (mounted &&
            status != null &&
            (status != _areaStatus ||
                alarm.level != _alarm?.level ||
                alarm.underControlAt != _alarm?.underControlAt)) {
          setState(() {
            _areaStatus = status;
            _alarm = alarm;
          });
        }
        final lat = (area['centroid_lat'] as num?)?.toDouble();
        final lng = (area['centroid_lng'] as num?)?.toDouble();
        to = lat == null || lng == null ? null : LatLng(lat, lng);
      } else {
        to = await widget.refreshDestination!();
      }
      if (to == null || !mounted) return;
      final moved = metresBetween(to, _nav.destination);
      if (moved > 30) await _nav.setDestination(to);
    } catch (_) {
      // Offline: keep going to where the incident was.
    }
  }

  /// Every route offered, in the part of the map no card or sheet is over.
  /// Framed again a frame later: the sheet that lists the routes has its size
  /// only once it has been drawn.
  void _fitRoute() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _frameRoutes();
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => _frameRoutes())
        ..scheduleFrame();
    });
  }

  void _frameRoutes() {
    if (!mounted || _nav.navigating || _nav.routes.isEmpty) return;
    try {
      _map.fitCamera(
        CameraFit.coordinates(
          coordinates: [
            for (final route in _nav.routes) ...route.points,
            _nav.destination,
          ],
          padding: _framePadding,
        ),
      );
    } catch (_) {
      // The map is not laid out yet; its initial fit already frames it.
    }
  }

  /// Room the routes are framed in: clear of the header and of whatever sheet
  /// is over the bottom of the map, and never less than a strip of map.
  EdgeInsets get _framePadding {
    final most = MediaQuery.sizeOf(context).height - 240;
    final under = math.min(math.max(320.0, _cover.value + 40), most);
    return EdgeInsets.fromLTRB(60, 120, 60, math.max(0, under));
  }

  /// Taps on a grey route: the other way on a run, any other while choosing.
  final LayerHitNotifier<int> _routeHits = ValueNotifier(null);

  /// The routes drawn in grey: every other one while choosing; on the run,
  /// the one whose fork is still ahead.
  List<int> get _others {
    if (!_choosing) return [?_nav.alternative?.index];
    return [
      for (var i = 0; i < _nav.routes.length; i++)
        if (i != _nav.active && !_nav.routes[i].approximate) i,
    ];
  }

  void _tapRoute() {
    final hit = _routeHits.value?.hitValues;
    if (hit == null || hit.isEmpty) return;
    _choosing ? _nav.select(hit.first) : _takeAlternative();
  }

  /// When the alternative was taken, and the road it goes by, for the
  /// "Switched" chip (R06b).
  DateTime? _switchedAt;
  String? _switchedVia;

  /// R06b: take the grey route at once, no confirmation (PRD v14 §4.9.2).
  void _takeAlternative() {
    final old = _nav.route;
    final other = _nav.alternative;
    if (old == null || other == null) return;
    _switchedVia = viaName(other.route, old);
    _nav.takeAlternative();
    setState(() => _switchedAt = DateTime.now());
  }

  void _startOrStop() {
    final on = !_nav.navigating;
    _nav.setNavigating(on);
    _givenZoom = null;
    if (on) {
      _follow.compass();
      _followRun();
    } else {
      unawaited(_voice.stop());
      _follow.release();
      try {
        _map.rotate(0);
      } catch (_) {}
      _fitRoute();
    }
  }

  // ------------------------------------------------------------- build ---
  @override
  Widget build(BuildContext context) => FullBleed(child: _fullScreen(context));

  /// The screen, filling a tablet (v1.12.43: maps full, the rest
  /// centred).
  Widget _fullScreen(BuildContext context) {
    final origin = _origin;
    final navigating = _nav.navigating && !_nav.arrived;
    final lost = _signalLost;
    final banner = lost
        ? _signalLostBanner()
        : navigating
        ? _banner()
        : null;
    return Scaffold(
      backgroundColor: context.pal.background,
      body: Stack(
        children: [
          if (origin != null || _noLocation)
            FlutterMap(
              mapController: _map,
              // A run opens on the person and the next streets; anything else
              // on the whole way there.
              options: MapOptions(
                initialCenter: _onRun
                    ? origin ?? _nav.destination
                    : _nav.destination,
                initialZoom: _onRun ? MapFollow.navigationZoom : 16,
                initialCameraFit: origin == null || _onRun
                    ? null
                    : CameraFit.coordinates(
                        coordinates: [origin, _nav.destination],
                        padding: _framePadding,
                      ),
                backgroundColor: context.pal.background,
                interactionOptions: kMapGestures,
                onMapEvent: _follow.onMapEvent,
              ),
              children: [
                MapTiles.layer(light: context.pal.isLight),
                // The fire's Area radius, under the routes and markers.
                if (_toFire)
                  CircleLayer(
                    circles: [
                      MapAreas.incidentRadius(
                        context.pal,
                        _nav.destination,
                        metres: kAreaRadiusMetres,
                      ),
                    ],
                  ),
                if (_toFire) FireRipple(centres: [_nav.destination]),
                // The other ways, under the chosen one: dotted while they are
                // being chosen (COO-09), solid on the run (COO-10).
                if (_others case final others when others.isNotEmpty && !lost)
                  GestureDetector(
                    onTap: _tapRoute,
                    child: PolylineLayer<int>(
                      hitNotifier: _routeHits,
                      minimumHitbox: 24,
                      polylines: [
                        for (final i in others)
                          Polyline(
                            points: _nav.routes[i].points,
                            strokeWidth: _choosing ? 4 : 6,
                            color: context.pal.routeAlt,
                            pattern: _choosing
                                ? StrokePattern.dashed(segments: const [2, 8])
                                : const StrokePattern.solid(),
                            hitValue: i,
                          ),
                      ],
                    ),
                  ),
                // No road route to a fire: no line that could be taken for
                // one (R06e) — the Area pin and the person stay live.
                if (_nav.routes.isNotEmpty &&
                    !(_toFire && _nav.route!.approximate))
                  PolylineLayer(polylines: _lines(lost: lost)),
                MarkerLayer(
                  rotate: true,
                  markers: [
                    for (final key in _water)
                      for (final p in _waterPoints[key] ?? const <LatLng>[])
                        Marker(
                          point: p,
                          width: MapMarker.target,
                          height: MapMarker.target,
                          child: MapMarker(
                            kind: _waterKind(key),
                            label: _waterKind(key).noun,
                          ),
                        ),
                    Marker(
                      point: _nav.destination,
                      width: MapMarker.target,
                      height: MapMarker.target,
                      child: MapMarker(
                        kind: _destKind,
                        label: _where,
                        // COO-09's larger one while choosing; on the way it
                        // is the person who stands out (COO-10).
                        selected: !_onRun,
                      ),
                    ),
                  ],
                ),
                YouAreHereLayer(
                  follow: _follow,
                  navigating: navigating,
                  stale: lost,
                  cover: _cover,
                ),
                // Beside Back while a shelter or a place is being chosen;
                // COO-09 has none, and the run has its own under the banner.
                if (_noLocation || (_choosing && !_toFire))
                  MapLocationButtons(
                    follow: _follow,
                    alignment: Alignment.topRight,
                    padding: EdgeInsets.fromLTRB(
                      16,
                      MediaQuery.viewPaddingOf(context).top + 8,
                      16,
                      16,
                    ),
                  ),
                MapTiles.attribution(),
              ],
            ),
          const MapVeil(height: 120),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  banner ?? const _GlassBack(),
                  if (_onRun) ...[
                    const SizedBox(height: 16),
                    Align(
                      alignment: Alignment.centerRight,
                      child: _rotationButton(),
                    ),
                    if (_toFire) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: _MapControl(
                          icon: AppIcons.layers,
                          label: t('Map layers'),
                          onTap: _pickLayers,
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
          // While choosing, the sheet says it is looking.
          if (_nav.loading && _onRun)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(
                minHeight: 2,
                color: context.pal.accent,
                backgroundColor: Colors.transparent,
              ),
            ),
          // Never over Back, however large the phone's text: a sheet with no
          // room left scrolls.
          Positioned(
            top: MediaQuery.viewPaddingOf(context).top + 72,
            left: 0,
            right: 0,
            bottom: 0,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: MapCover(
                cover: _cover,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_fireRouteState(lost: lost) case final state?)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: state is InlineAlert ? 24 : 16,
                          ).copyWith(bottom: 8),
                          child: state,
                        ),
                      ),
                    if (navigating)
                      Padding(
                        padding: const EdgeInsets.only(right: 16),
                        child: _recentre(),
                      ),
                    Flexible(
                      child: _noLocation
                          ? _noLocationSheet()
                          : _choosing
                          ? _routeSheet()
                          : _runPanel(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The route being followed, over the grey ones: the part behind faded,
  /// live traffic coloured over the part ahead. Coral wherever it leads
  /// (color/map/route); grey means "another route", never traffic. With the
  /// signal [lost], only the way from the last known place, in grey dots.
  List<Polyline> _lines({required bool lost}) {
    final active = _nav.route!;
    final p = _nav.progress;
    final lines = <Polyline>[];
    final seg = p == null ? 0 : _segmentAt(active, p.along);
    final behind = p == null
        ? const <LatLng>[]
        : [...active.points.sublist(0, seg + 1), _pointAt(active, p.along)];
    final ahead = p == null
        ? active.points
        : [_pointAt(active, p.along), ...active.points.sublist(seg + 1)];
    if (lost) {
      return [
        if (ahead.length >= 2)
          Polyline(
            points: ahead,
            strokeWidth: 6,
            color: context.pal.routeAlt,
            pattern: StrokePattern.dashed(segments: const [2, 8]),
          ),
      ];
    }
    if (behind.length >= 2) {
      lines.add(
        Polyline(
          points: behind,
          strokeWidth: 6,
          color: context.pal.muted.withValues(alpha: 0.45),
        ),
      );
    }
    if (ahead.length >= 2) {
      lines.add(
        Polyline(
          points: ahead,
          strokeWidth: 6,
          color: context.pal.mapIncident,
          pattern: active.approximate
              ? StrokePattern.dashed(segments: const [12, 8])
              : const StrokePattern.solid(),
        ),
      );
    }
    lines.addAll(_traffic(active, seg));
    return lines;
  }

  /// Runs of slow, heavy and severe traffic on the part still ahead.
  List<Polyline> _traffic(NavRoute route, int from) {
    final levels = route.congestion;
    if (levels == null) return const [];
    final out = <Polyline>[];
    var i = from;
    while (i < levels.length) {
      final level = levels[i];
      final colour = _trafficColour(level);
      if (colour == null) {
        i++;
        continue;
      }
      var j = i;
      while (j + 1 < levels.length && levels[j + 1] == level) {
        j++;
      }
      out.add(
        Polyline(
          points: route.points.sublist(i, j + 2),
          strokeWidth: 6,
          color: colour,
        ),
      );
      i = j + 1;
    }
    return out;
  }

  Color? _trafficColour(Congestion level) => switch (level) {
    // A line, not a word: the amber itself, which light mode darkens in text.
    Congestion.moderate => context.pal.statusMark(context.pal.warn),
    Congestion.heavy => context.pal.live,
    Congestion.severe => const Color(0xFF8E1B1B),
    _ => null,
  };

  int _segmentAt(NavRoute route, double along) {
    var seg = 0;
    while (seg + 2 < route.along.length && route.along[seg + 1] <= along) {
      seg++;
    }
    return seg;
  }

  LatLng _pointAt(NavRoute route, double along) {
    final seg = _segmentAt(route, along);
    final a = route.points[seg];
    final b = route.points[seg + 1];
    final len = route.along[seg + 1] - route.along[seg];
    final t = len <= 0
        ? 0.0
        : ((along - route.along[seg]) / len).clamp(0.0, 1.0);
    return LatLng(
      a.latitude + (b.latitude - a.latitude) * t,
      a.longitude + (b.longitude - a.longitude) * t,
    );
  }

  // ----------------------------------------------------------- banner ---
  /// The next maneuver, where to head while there is no road route, or null
  /// when there is nothing to show yet.
  Widget? _banner() {
    final route = _nav.route;
    if (route == null) return null;
    if (route.approximate) return _noRouteBanner();
    final p = _nav.progress;
    if (p == null || p.nextStep == null) return null;
    return _turnBanner(route, p.nextStep!, p.metresToNext);
  }

  /// Back to the navigation view after looking around the map by hand.
  Widget _recentre() {
    return ListenableBuilder(
      listenable: _follow,
      builder: (context, _) {
        if (_follow.mode == FollowMode.compass) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Semantics(
            button: true,
            label: t('Re-center'),
            excludeSemantics: true,
            onTap: () => _follow.navigate(zoom: _runZoom),
            child: Material(
              color: context.pal.surfaceSolid,
              shape: StadiumBorder(side: BorderSide(color: context.pal.line)),
              child: InkWell(
                key: const ValueKey('recentre'),
                customBorder: const StadiumBorder(),
                onTap: () => _follow.navigate(zoom: _runZoom),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        AppIcons.navigation,
                        size: 18,
                        color: context.pal.info,
                      ),
                      const SizedBox(width: 8),
                      Text(t('Re-center'), style: context.type.label),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// On the way with no fix for this long, the signal is lost (RES-07).
  static const Duration _signalLostAfter = Duration(seconds: 15);

  /// What is on the map is where they last were: the banner says so in place
  /// of a turn, the way ahead is dotted, and the dot is dimmed.
  bool get _signalLost {
    final fix = _nav.lastFix;
    return _nav.navigating &&
        !_nav.arrived &&
        fix != null &&
        DateTime.now().difference(fix.time) > _signalLostAfter;
  }

  // ------------------------------------------------------------ sheets ---
  /// What to tell them under the numbers, if anything: most urgent first.
  String? get _note {
    if (_nav.rerouting) return t('Finding a new route from where you are…');
    final problem = _nav.problem;
    if (problem != null) return t(problem);
    final route = _nav.route;
    if (route != null && route.approximate) {
      // Said plainly: this is a straight line, not a route. Someone going to
      // a fire or a shelter needs to know the difference.
      return t(
        'Direct line shown — live routing was unavailable. Follow main '
        'roads toward the marker.',
      );
    }
    if (_nav.weakSignal) {
      return t('Weak GPS signal — your position may be off by {m} m.', {
        'm': _nav.lastFix?.accuracy?.round() ?? 0,
      });
    }
    if (_nav.offRoute) {
      return t('You are off the route. We will find you a new one.');
    }
    return null;
  }

  /// Whether the times include traffic, said only when it is true — and its
  /// absence said too, for a drive.
  String? get _trafficNote {
    final route = _nav.route;
    if (!_driving || route == null || route.approximate) return null;
    if (_nav.trafficAware) return null;
    return t('No live traffic data — times are estimates.');
  }

  /// A safety note: the backup router does not keep a truck off streets
  /// too narrow for it.
  String? get _widthNote {
    final route = _nav.route;
    if (!_driving || route == null || route.approximate) return null;
    return _nav.provider == 'osrm'
        ? t(
            'This route is from the backup router, which cannot check street '
            'width.',
          )
        : null;
  }

  /// Over the map's foot, edge to edge: the routes, and the run.
  Widget _sheet(BuildContext context, Widget content) {
    final framed = DecoratedBox(
      decoration: BoxDecoration(
        color: MapGlass.strong(context),
        border: Border(top: BorderSide(color: context.pal.line)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          12,
          24,
          12 + MediaQuery.viewPaddingOf(context).bottom,
        ),
        child: content,
      ),
    );
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(AppRadius.sheet),
      ),
      child: MapGlass.blurs(context)
          ? BackdropFilter(filter: MapGlass.blur, child: framed)
          : framed,
    );
  }

  Widget _noLocationSheet() {
    return _sheet(
      context,
      SingleChildScrollView(
        primary: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 4),
            SheetTitles(
              eyebrow: t('Your location is off'),
              eyebrowColour: context.pal.warn,
              title: _where.toUpperCase(),
              body: t(
                'We cannot see where you are, so there is no route to draw. '
                'Turn on location and allow RepLiT to use it, then try again. '
                'The map shows where {place} is.',
                {'place': _toFire ? fireAt(null) : widget.destName},
              ),
              compact: true,
              gap: 12,
            ),
            const SizedBox(height: 16),
            AppButton(
              t('Try again'),
              run: true,
              onPressed: _refineLocationThenRoute,
            ),
          ],
        ),
      ),
    );
  }

  /// COO-09 — before Start: where it leads, every route as a card, the
  /// quickest marked and already chosen, and Start. It drags down out of the
  /// way, to its title, to see the routes on the map.
  Widget _routeSheet() {
    final routes = _nav.routes;
    // A fire's straight line is no route: the card says so (R06e).
    final failed = _toFire && routes.isNotEmpty && routes.first.approximate;
    final estimates = [?_trafficNote, ?_widthNote];
    final note = failed ? null : _note;
    return DragDownSheet(
      key: const ValueKey('route-sheet'),
      subject: 'the routes',
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const _Grabber(),
          const SizedBox(height: 12),
          SheetTitles(
            eyebrow: _toFire
                ? t('Route to the fire')
                : _toPlace
                ? t('Driving directions')
                : t('Route to safety'),
            title: _where.toUpperCase(),
            body: estimates.isEmpty ? null : estimates.join(' '),
            compact: true,
            gap: 12,
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          // Over the cards, so they and Start stay where the thumb is.
          if (note != null) ...[
            InlineAlert(body: note, tone: AlertTone.warning),
            const SizedBox(height: 12),
          ],
          // Start stays in view; the routes scroll when there is no room.
          Flexible(
            child: SingleChildScrollView(
              primary: false,
              child: failed
                  ? _routeFailedCard()
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (routes.isEmpty) const _FindingRoute(),
                        for (var i = 0; i < routes.length; i++) ...[
                          if (i > 0) const SizedBox(height: 12),
                          _routeOption(i),
                        ],
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 12),
          AppButton(
            t('Start'),
            run: true,
            onPressed: routes.isEmpty ? null : _startOrStop,
          ),
        ],
      ),
      frame: _sheet,
    );
  }

  /// One of the offered routes. The chosen one counts down as the person
  /// moves; the others say what the provider said.
  Widget _routeOption(int i) {
    final route = _nav.routes[i];
    final chosen = i == _nav.active;
    final p = chosen ? _nav.progress : null;
    final alone = _nav.routes.length == 1;
    final roads = mainRoads(route);
    final hint = [
      if (!_driving) t('On foot'),
      if (roads.isNotEmpty) t('via {road}', {'road': roads}),
    ].join(' · ');
    return _RouteOption(
      key: ValueKey('route-$i'),
      time: t('~{n} min', {
        'n': _minutes(p?.remainingSeconds ?? route.duration),
      }),
      distance: formatDistance(p?.remainingMetres ?? route.length),
      hint: hint.isEmpty ? null : hint,
      fastest: !alone && i == _nav.fastest,
      chosen: chosen,
      onTap: alone ? null : () => _nav.select(i),
    );
  }

  /// C10 — the next turn: its arrow on the brand plate, how far, the
  /// instruction in plain words (the same sentence the voice says), the one
  /// after it, and the voice toggle.
  Widget _turnBanner(NavRoute route, int next, double metres) {
    final dest = _toFire ? 'the fire' : widget.destName;
    final step = route.steps[next];
    final after = next + 1 < route.steps.length ? route.steps[next + 1] : null;
    final then = after == null || after.type == 'arrive'
        ? null
        : instructionFor(after, destination: dest);
    // PRD v14 §4.9.2: the lanes for the next maneuver, under the instruction,
    // once it is close enough to change lanes for.
    final lanes = _driving && laneStripVisible(step, metres)
        ? step.lanes
        : null;
    final useLanes = lanes == null ? null : laneInstruction(step);
    return _bannerFrame(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _TurnPlate(type: step.type, modifier: step.modifier),
              const SizedBox(width: 16),
              Expanded(
                // Read out as it changes; the voice toggle stays its own node.
                child: Semantics(
                  liveRegion: true,
                  container: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        bannerDistance(metres),
                        key: const ValueKey('maneuver-distance'),
                        style: context.type.numeralXl,
                      ),
                      const SizedBox(height: 2),
                      _Instruction(
                        // Still ahead, however far: the voice's words too.
                        step.type == 'arrive'
                            ? 'You will arrive at $dest'
                            : instructionFor(step, destination: dest),
                      ),
                      if (then != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Then ${then[0].toLowerCase()}${then.substring(1)}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.type.detail.copyWith(
                            color: context.pal.label,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _voiceToggle(),
            ],
          ),
          if (lanes != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                LaneStrip(lanes: lanes),
                if (useLanes != null) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: ExcludeSemantics(
                      child: Text(
                        useLanes,
                        key: const ValueKey('lane-text'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.type.detail.copyWith(
                          color: context.pal.textSoft,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// The banner's glass over the top of the map.
  Widget _bannerFrame(Widget child) {
    final body = DecoratedBox(
      decoration: BoxDecoration(
        color: MapGlass.strong(context),
        borderRadius: BorderRadius.circular(AppRadius.panel),
        border: Border.all(color: context.pal.line),
      ),
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.panel),
      child: MapGlass.blurs(context)
          ? BackdropFilter(filter: MapGlass.blur, child: body)
          : body,
    );
  }

  /// Whether the turns are spoken, kept on this phone.
  Widget _voiceToggle() => ValueListenableBuilder<bool>(
    valueListenable: _voice.enabled,
    builder: (context, on, _) => Semantics(
      container: true,
      button: true,
      toggled: on,
      label: on ? t('Voice guidance on') : t('Voice guidance off'),
      onTap: () => _voice.setEnabled(!on),
      excludeSemantics: true,
      child: InkResponse(
        onTap: () => _voice.setEnabled(!on),
        radius: 24,
        child: SizedBox.square(
          dimension: 48,
          child: Icon(
            on ? AppIcons.volumeUp : AppIcons.volumeOff,
            size: 24,
            color: on ? context.pal.onBackground : context.pal.label,
          ),
        ),
      ),
    ),
  );

  /// Heading-up while driving (the map turns with you); tap for north-up,
  /// and again to turn with you once more.
  Widget _rotationButton() {
    return ListenableBuilder(
      listenable: _follow,
      builder: (context, _) {
        final headingUp = _follow.mode == FollowMode.compass;
        return _MapControl(
          icon: headingUp ? AppIcons.explore : AppIcons.navigation,
          label: headingUp
              ? t('Heading up — tap for north up')
              : t('North up — tap for heading up'),
          onTap: () {
            if (headingUp) {
              _follow.follow();
              try {
                _map.rotate(0);
              } catch (_) {}
            } else {
              _follow.navigate(zoom: _runZoom);
            }
          },
        );
      },
    );
  }

  static MapMarkerKind _waterKind(String key) => switch (key) {
    'hydrants' => MapMarkerKind.hydrant,
    'cisterns' => MapMarkerKind.cistern,
    _ => MapMarkerKind.water,
  };

  /// Map layers: the water a crew may need on arrival.
  Future<void> _pickLayers() async {
    final layers = [
      ('hydrants', t('Hydrants')),
      ('water', t('Bodies of water')),
      ('cisterns', t('Underground cisterns')),
    ];
    await showFrameSheet<void>(
      context,
      builder: (context) => StatefulBuilder(
        builder: (context, set) => SheetFrame(
          children: [
            SheetTitles(
              eyebrow: t('Map layers'),
              title: t('Water on the way'),
              body: t('Show where a crew can draw water near the route.'),
            ),
            const SizedBox(height: 16),
            for (final (key, label) in layers) ...[
              ListRow(
                title: label,
                leading: IconPlate(_waterKind(key).glyph),
                trailing: AppSwitch(
                  value: _water.contains(key),
                  onChanged: (_) => set(() => _toggleWater(key)),
                ),
                onTap: () => set(() => _toggleWater(key)),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }

  void _toggleWater(String key) {
    setState(() {
      if (!_water.remove(key)) _water.add(key);
    });
    if (_water.contains(key) && !_waterPoints.containsKey(key)) {
      unawaited(_loadWater(key));
    }
  }

  Future<void> _loadWater(String key) async {
    final api = ApiClient();
    try {
      final rows = await switch (key) {
        'hydrants' => api.getHydrants(),
        'cisterns' => api.getUndergroundCisterns(),
        _ => api.getBodiesOfWater(),
      };
      final points = [
        for (final r in rows.cast<Map<String, dynamic>>())
          if (r['latitude'] != null && r['longitude'] != null)
            LatLng(
              (r['latitude'] as num).toDouble(),
              (r['longitude'] as num).toDouble(),
            ),
      ];
      if (mounted) setState(() => _waterPoints[key] = points);
    } catch (_) {
      if (mounted) {
        setState(() => _water.remove(key));
        ScaffoldMessenger.of(
          context,
        ).toast(t('Could not load that layer.'), ToastTone.error);
      }
    }
  }

  Future<void> _markArrived() async {
    final mark = widget.run?.markArrived;
    if (mark == null || _arriving) return;
    setState(() => _arriving = true);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await mark();
      messenger.toast(
        t('You are on scene. Marked arrived.'),
        ToastTone.success,
      );
      navigator.pop(true);
    } on ApiException catch (e) {
      // Already on scene — the GPS check or another unit got there first —
      // is the outcome wanted, not a failure.
      if (e.statusCode == 409) {
        await _refreshDestination();
        if (_areaStatus == 'arrived') {
          messenger.toast(t('You are on scene.'), ToastTone.success);
          navigator.pop(true);
          return;
        }
      }
      if (mounted) setState(() => _arriving = false);
      messenger.toast(e.message, ToastTone.error);
    } catch (_) {
      if (mounted) setState(() => _arriving = false);
      messenger.toast(
        t('Could not mark arrived. Check signal.'),
        ToastTone.error,
      );
    }
  }

  /// I'm at the scene (Figma RES-06, RES-08): a fire team says first whether
  /// there is a fire. Arrived marks this unit on scene, and its incident then
  /// asks what is burning; declined opens the decline report, and once it is
  /// sent the run is over. Anyone else is marked on scene, as before.
  Future<void> _atTheScene() async {
    final run = widget.run;
    final decline = run?.declineNoFire;
    if (run == null || decline == null) return _markArrived();
    final metres = _nav.progress?.remainingMetres;
    final where = _where;
    final choice = await showArrivalSheet(
      context,
      eyebrow: metres == null || metres <= 0
          ? where
          : t('{where} — about {distance} away', {
              'where': where,
              'distance': formatDistance(metres),
            }),
    );
    if (!mounted || choice == null) return;
    if (choice == ArrivalChoice.fire) {
      ArrivalAnswers.thereIsAFire(run.areaId);
      return _markArrived();
    }
    final navigator = Navigator.of(context);
    if (await decline() && mounted) navigator.pop(true);
  }

  /// Faster than this (9 km/h) the vehicle is driving, not inching along.
  static const double _drivingSpeed = 2.5;

  /// C10 — the run panel: where the Area stands, whether this phone is
  /// sharing its location, where it is going, how far and how long, and
  /// Mark arrived for someone who is responding.
  ///
  /// Like the map's own sheet, it drags down out of the way (or folds with a
  /// tap on its top) to just the handle and the status row, and back up. On
  /// the way to a shelter or a place, where and how far stay showing too.
  Widget _runPanel() {
    final run = widget.run;
    final p = _nav.progress;
    final route = _nav.route;
    final metres = p?.remainingMetres ?? route?.length;
    final seconds = p?.remainingSeconds ?? route?.duration;
    final arrived = _nav.arrived;
    final onScene = _areaStatus == 'arrived';
    final straight = route?.approximate ?? false;
    final lost = _signalLost;
    // With no road route to a fire the failure card says it (R06e); with no
    // signal the banner does, and there are no times to qualify (R07).
    final note = straight && _toFire ? null : _note;
    final notes = lost ? const [] : [?_trafficNote, ?_widthNote, ?note];
    final eta = _toFire ? null : _nav.eta;
    final then = run != null
        ? ' — $_fire'
        : eta != null
        ? ' — ${t('arrive {time}', {'time': clockText(eta)})}'
        : '';
    final line = arrived
        ? (_toFire ? '${t('You are at the fire')}$then' : null)
        : lost && metres != null
        ? t('Last known: {distance} from {place}', {
            'distance': formatDistance(metres),
            'place': _toFire ? fireAt(run?.areaName) : widget.destName,
          })
        : straight && metres != null
        ? '${t('{distance} straight line', {'distance': formatDistance(metres)})}$then'
        : '${t('{distance}, about {n} min', {'distance': metres == null ? '—' : formatDistance(metres), 'n': seconds == null ? '—' : _minutes(seconds)})}$then';
    final trip = [
      Text(
        (run?.place ?? widget.destName).toUpperCase(),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: context.type.headline,
      ),
      if (line != null) ...[
        const SizedBox(height: 12),
        Text(
          line,
          style: context.type.body.copyWith(color: context.pal.textSoft),
        ),
      ],
    ];
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const _Grabber(),
        const SizedBox(height: 12),
        if (!_toFire) ...[
          Eyebrow(
            arrived ? t('You have arrived') : t('On your way'),
            color: context.pal.accentInk,
          ),
          const SizedBox(height: 12),
          ...trip,
        ],
        // One row while it fits; the alarm level goes under it when the
        // phone is sharing too, never cut short.
        if (run != null)
          ValueListenableBuilder<String?>(
            valueListenable: ResponderTracker.instance.sharingFor,
            builder: (context, sharing, _) => Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                LifecycleChip(_areaStatus ?? 'en_route'),
                if (sharing == run.areaId) const _SharingChip(),
                if (_alarm case final alarm? when alarm.known)
                  AlarmBadge(alarm, staff: true),
              ],
            ),
          ),
      ],
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_toFire) ...[const SizedBox(height: 12), ...trip],
        for (final n in notes) ...[
          const SizedBox(height: 8),
          Text(n, style: context.type.caption),
        ],
        const SizedBox(height: 12),
        if (run?.markArrived != null && !onScene) ...[
          AppButton(
            t('I’m at the scene'),
            run: true,
            busy: _arriving,
            onPressed: _arriving ? null : _atTheScene,
          ),
          if (_nav.navigating && !arrived)
            Center(child: TextLink(t('End navigation'), onTap: _startOrStop)),
        ] else if (_nav.navigating && !arrived)
          AppButton.secondary(t('End navigation'), onPressed: _startOrStop)
        else
          AppButton.secondary(
            t('Done'),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
      ],
    );
    return DragDownSheet(
      key: const ValueKey('run-panel'),
      subject: 'the trip details',
      // While driving to it, the panel gets out of the map's way: 3 s after
      // it opens, or as soon as the vehicle moves; a swipe brings it back.
      autoFoldAfter: _driving && _nav.navigating && !arrived && !onScene
          ? const Duration(seconds: 3)
          : null,
      moving: (_nav.lastFix?.speed ?? 0) >= _drivingSpeed,
      header: header,
      body: SingleChildScrollView(primary: false, child: body),
      frame: _sheet,
    );
  }

  /// R06–R06e: under the map, what there is besides the coral route — one
  /// other way to tap (or this chip, for a screen reader), the switch just
  /// made, the search for one, none, or no road route at all.
  Widget? _fireRouteState({required bool lost}) {
    final route = _nav.route;
    if (!_toFire || route == null || _nav.arrived || !_nav.navigating) {
      return null;
    }
    if (route.approximate) {
      return _nav.loading ? null : _routeFailedCard(glass: true);
    }
    if (lost) return null;
    final pal = context.pal;
    final remaining = _nav.progress?.remainingSeconds ?? route.duration;
    final other = _nav.alternative;
    final at = _switchedAt;
    if (at != null &&
        DateTime.now().difference(at) < const Duration(seconds: 8)) {
      final via = _switchedVia == null
          ? ''
          : t(' via {road}', {'road': _switchedVia});
      return _RouteChip(
        key: const ValueKey('route-switched'),
        leading: _RouteChip.swatch(pal.mapIncident),
        title: '${t('Switched · {n} min', {'n': _minutes(remaining)})}$via',
        detail: other == null
            ? t('Keep to the coral line')
            : t('The old route is now the grey line'),
      );
    }
    if (other != null) {
      final via = viaName(other.route, route);
      final minutes = ((other.seconds - remaining) / 60).round();
      final time = minutes > 0
          ? '+$minutes min'
          : minutes < 0
          ? t('{n} min faster', {'n': -minutes})
          : t('Same time');
      final title = via == null
          ? time
          : '$time${t(' · via {road}', {'road': via})}';
      return _RouteChip(
        key: const ValueKey('route-alternative'),
        leading: _RouteChip.swatch(pal.routeAlt),
        title: title,
        detail: t('Tap the grey line to switch'),
        onTap: _takeAlternative,
        semanticsLabel: t('Another route: {title}. Switch to it', {
          'title': title,
        }),
      );
    }
    if (_nav.lookingForAlternative) {
      return _RouteChip(
        key: const ValueKey('route-looking'),
        leading: Spinner(color: pal.onBackground),
        title: t('Looking for an alternative…'),
        detail: t('The coral line is still your route'),
      );
    }
    return _RouteChip(
      key: const ValueKey('route-none'),
      leading: Icon(AppIcons.info, size: 18, color: pal.onBackground),
      title: t('No other route right now'),
      detail: t('Keep to the coral line'),
    );
  }

  /// R06e — no road route: say so, keep the pin and the person live, and
  /// let them try again or go by sight.
  Widget _routeFailedCard({bool glass = false}) => InlineAlert(
    key: const ValueKey('route-failed'),
    tone: AlertTone.danger,
    glass: glass,
    title: t("Couldn't load a route"),
    body: t(
      'The fire\'s pin and your position are still live. Try again or drive there by sight.',
    ),
    action: t('Try again'),
    onAction: () => unawaited(_nav.retry()),
  );

  /// R07's banner, in the next turn's place: a turn counted from an old
  /// position would be a wrong one.
  Widget _signalLostBanner() => Semantics(
    liveRegion: true,
    container: true,
    child: InlineAlert(
      key: const ValueKey('signal-lost'),
      tone: AlertTone.warning,
      glass: true,
      title: t('GPS signal lost'),
      body: t(
        'Showing your last known position. Directions resume when the signal '
        'returns.',
      ),
    ),
  );

  /// R06e's banner: where to head, with no turns until a route loads.
  Widget _noRouteBanner() {
    final run = widget.run;
    final place = run?.street ?? run?.place ?? widget.destName;
    return _bannerFrame(
      Row(
        children: [
          const _TurnPlate(type: 'depart'),
          const SizedBox(width: 16),
          Expanded(
            child: Semantics(
              liveRegion: true,
              container: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '—',
                    key: const ValueKey('maneuver-distance'),
                    style: context.type.numeralXl,
                  ),
                  const SizedBox(height: 2),
                  _Instruction(t('Head to {place}', {'place': place})),
                  const SizedBox(height: 2),
                  Text(
                    t('Turn-by-turn returns when a route loads'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.detail.copyWith(
                      color: context.pal.label,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          _voiceToggle(),
        ],
      ),
    );
  }

  static int _minutes(double seconds) => (seconds / 60).ceil();
}

/// The turn banner's instruction, 24 px over two lines in Figma. The street
/// is what a driver looks for, so a name too long for that is not cut: the
/// words get smaller first, then a third line.
class _Instruction extends StatelessWidget {
  const _Instruction(this.text);

  final String text;

  static const _key = ValueKey('maneuver-text');

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        for (final size in const [24.0, 22.0, 20.0]) {
          final style = context.type.instruction.copyWith(fontSize: size);
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: TextDirection.ltr,
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 2,
          )..layout(maxWidth: box.maxWidth);
          final fits =
              !painter.didExceedMaxLines &&
              painter.minIntrinsicWidth <= box.maxWidth;
          painter.dispose();
          if (fits) return Text(text, key: _key, maxLines: 2, style: style);
        }
        return WholeWords(
          child: Text(
            text,
            key: _key,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: context.type.instruction.copyWith(fontSize: 20),
          ),
        );
      },
    );
  }
}

/// The bar a sheet over the map is dragged by (36 by 5).
class _Grabber extends StatelessWidget {
  const _Grabber();

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 36,
      height: 5,
      decoration: BoxDecoration(
        color: context.pal.borderStrong,
        borderRadius: BorderRadius.circular(3),
      ),
    ),
  );
}

/// One of the routes offered (Figma Route option, COO-09): its time and
/// distance, "Fastest" when the provider's own times say so, and its main
/// road under them. Radio behaviour; the whole card is the target. The only
/// route there is has no ring and is not pressed ([onTap] null).
class _RouteOption extends StatelessWidget {
  const _RouteOption({
    super.key,
    required this.time,
    required this.distance,
    required this.hint,
    required this.fastest,
    required this.chosen,
    required this.onTap,
  });

  final String time;
  final String distance;
  final String? hint;
  final bool fastest;
  final bool chosen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final shape = BorderRadius.circular(AppRadius.card);
    final choice = onTap != null;
    return Semantics(
      button: choice,
      checked: choice ? chosen : null,
      inMutuallyExclusiveGroup: choice,
      label: [time, distance, if (fastest) t('Fastest'), ?hint].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: Colors.transparent,
        borderRadius: shape,
        child: InkWell(
          onTap: onTap,
          borderRadius: shape,
          highlightColor: pal.pressed,
          splashColor: pal.pressed,
          child: AnimatedContainer(
            duration: Motion.of(context).state,
            curve: Motion.standard,
            constraints: BoxConstraints(minHeight: hint == null ? 56 : 72),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: chosen ? pal.selectedFill : pal.surface,
              borderRadius: shape,
              border: Border.all(
                color: chosen ? pal.selectedEdge : pal.line,
                width: chosen ? 1.5 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: hint == null
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              children: [
                if (choice) ...[
                  RadioRing(selected: chosen),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(time, style: context.type.numeralSm),
                          Text(distance, style: context.type.rowValue),
                          if (fastest)
                            Tag(t('Fastest'), color: pal.accentInk, dot: true),
                        ],
                      ),
                      if (hint case final hint?) ...[
                        const SizedBox(height: 4),
                        Text(
                          hint,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.type.bodySm,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// In the first card's place until there is a route to show.
class _FindingRoute extends StatelessWidget {
  const _FindingRoute();

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 72),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      color: context.pal.surface,
      borderRadius: BorderRadius.circular(AppRadius.card),
      border: Border.all(color: context.pal.line),
    ),
    child: Row(
      children: [
        const Spinner(),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            t('Finding the best route…'),
            style: context.type.rowValue,
          ),
        ),
      ],
    ),
  );
}

/// The next turn's arrow on its plate (Figma Maneuver banner, Direction
/// plate): color/brand/primary-deep, the arrow in the text colour.
class _TurnPlate extends StatelessWidget {
  const _TurnPlate({required this.type, this.modifier});

  final String type;
  final String? modifier;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: pal.brandDeep,
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      alignment: Alignment.center,
      child: ManeuverArrow(
        type: type,
        modifier: modifier,
        size: 32,
        color: pal.onBackground,
      ),
    );
  }
}

/// The chip under the map on the road to a fire (R06–R06d): a mark, what
/// there is, and what to do about it. Tappable when [onTap] is given.
class _RouteChip extends StatelessWidget {
  const _RouteChip({
    super.key,
    required this.leading,
    required this.title,
    required this.detail,
    this.onTap,
    this.semanticsLabel,
  });

  /// A short bar in a route's colour (Figma Route alternative, Line).
  static Widget swatch(Color colour) => Container(
    width: 18,
    height: 4,
    decoration: BoxDecoration(
      color: colour,
      borderRadius: BorderRadius.circular(2),
    ),
  );

  final Widget leading;
  final String title;
  final String detail;
  final VoidCallback? onTap;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Semantics(
      container: true,
      button: onTap != null,
      label: semanticsLabel ?? '$title. $detail',
      excludeSemantics: true,
      child: Material(
        color: MapGlass.strong(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.chip),
          side: BorderSide(color: pal.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 50),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(11, 8, 13, 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  leading,
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.type.label,
                        ),
                        Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.type.detail.copyWith(color: pal.label),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassBack extends StatelessWidget {
  const _GlassBack();

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(AppRadius.control);
    final button = Material(
      color: MapGlass.glass(context),
      borderRadius: shape,
      child: InkWell(
        borderRadius: shape,
        onTap: () => Navigator.of(context).maybePop(),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            borderRadius: shape,
            border: Border.all(color: context.pal.line),
          ),
          alignment: Alignment.center,
          child: AppIcon(
            AppIcons.chevronLeft,
            size: 24,
            color: context.pal.onBackground,
          ),
        ),
      ),
    );
    return Align(
      alignment: Alignment.topLeft,
      child: Semantics(
        button: true,
        label: t('Back'),
        excludeSemantics: true,
        child: ClipRRect(
          borderRadius: shape,
          child: MapGlass.blurs(context)
              ? BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 9, sigmaY: 9),
                  child: button,
                )
              : button,
        ),
      ),
    );
  }
}

/// A 48px icon button over the map (Icon button, Overlay): glass and a blur.
class _MapControl extends StatelessWidget {
  const _MapControl({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(AppRadius.control);
    final button = Material(
      color: MapGlass.glass(context),
      borderRadius: shape,
      child: InkWell(
        borderRadius: shape,
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            borderRadius: shape,
            border: Border.all(color: context.pal.line),
          ),
          alignment: Alignment.center,
          child: AppIcon(icon, size: 24, color: context.pal.onBackground),
        ),
      ),
    );
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: ClipRRect(
        borderRadius: shape,
        child: MapGlass.blurs(context)
            ? BackdropFilter(filter: MapGlass.blur, child: button)
            : button,
      ),
    );
  }
}

/// "Sharing your location" on the run panel (Figma COO-10, RES-06): this
/// phone's place goes to command while its unit is on the way.
class _SharingChip extends StatelessWidget {
  const _SharingChip();

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 2, 8, 2),
      decoration: BoxDecoration(
        color: pal.statusTint(pal.live),
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: pal.statusMark(pal.live)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(AppIcons.sensors, size: 16, color: pal.onBackground),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              t('Sharing your location'),
              style: context.type.detail.copyWith(color: pal.label),
            ),
          ),
        ],
      ),
    );
  }
}
