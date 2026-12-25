import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/api_cache.dart';
import '../api/api_client.dart';
import '../api/live_hub.dart';
import '../api/map_cache.dart';
import '../api/report_queue.dart';
import '../location/live_position.dart';
import '../models/facility.dart';
import '../models/hotline.dart';
import '../theme.dart';
import '../widgets/app_nav_bar.dart';
import '../widgets/barangay_layer.dart';
import '../widgets/fire_ripple.dart';
import '../widgets/design.dart';
import '../widgets/drag_down_sheet.dart';
import '../widgets/map_cards.dart';
import '../widgets/map_glass.dart';
import '../widgets/map_layers.dart';
import '../widgets/map_marker.dart';
import '../widgets/map_notes.dart';
import '../widgets/map_tiles.dart';
import 'area_detail_screen.dart';
import 'directions_screen.dart';
import '../widgets/you_are_here.dart';
import '../widgets/skeleton.dart';
import '../widgets/responsive_frame.dart';
import '../location/closed_alerts.dart';
import '../location/last_place.dart';
import '../widgets/app_icons.dart';
import '../i18n/fire_names.dart';
import '../i18n/i18n.dart';
import '../updates/update_banner.dart';
import '../widgets/map_layer_gate.dart';
import '../widgets/place_sheet.dart' show placeName;
import '../widgets/sheet_grip.dart';
import '../models/alarm_status.dart';
import '../widgets/toast.dart';

/// The zoom the map brings the resident to: their street and its neighbours.
const double _streetZoom = 15.2;

/// How far "near you" reaches in the areas sheet: the frame's "Within 1.5 km".
const double _nearMetres = 1500;

/// How long the map waits on the GPS for its first fix before saying it has
/// none: as long as the SOS screen waits (`SosLocation.freshLimit`).
const Duration _fixWait = Duration(seconds: 20);

// The panels over the map are Glass (chips, the place card) or Glass strong
// (the areas sheet, the offline card): see MapGlass for the rules.

/// One chip in the "Map layers" row, and the layer it switches.
class _Layer {
  const _Layer(
    this.key,
    this.label,
    this.kind, {
    this.tag = '',
    this.latKey = 'latitude',
    this.lngKey = 'longitude',
    this.facility,
  });

  final String key;
  final String label;

  /// The marker its points are drawn as (04 · Map marker), and so the tone of
  /// its chip and its sheet: every kind of water shares the one blue surface.
  final MapMarkerKind kind;

  /// The eyebrow on this layer's detail sheet.
  final String tag;
  final String latKey;
  final String lngKey;

  /// Which of the stations and hospitals it shows. They come in one answer.
  final FacilityKind? facility;

  /// Its endpoint and cache slot.
  String get slot => facility == null ? key : 'facilities';
}

const _incidents = _Layer('incidents', 'Incidents', MapMarkerKind.incident);
const _shelters = _Layer(
  'evac',
  'Shelters',
  MapMarkerKind.shelter,
  tag: 'SHELTER',
);
const _hydrants = _Layer(
  'hydrants',
  'Hydrants',
  MapMarkerKind.hydrant,
  tag: 'FIRE HYDRANT',
);

// The zones Admins draw and, from the barangay layer, those at High risk.
const _risk = _Layer(
  kRiskLayer,
  'Risk zones',
  MapMarkerKind.risk,
  tag: 'RISK AREA',
  latKey: 'centroid_lat',
  lngKey: 'centroid_lng',
);
const _water = _Layer(
  'water',
  'Water',
  MapMarkerKind.water,
  tag: 'BODY OF WATER',
);
const _cisterns = _Layer(
  'cisterns',
  'Cisterns',
  MapMarkerKind.cistern,
  tag: 'UNDERGROUND CISTERN',
);
const _barangays = _Layer(kBarangaysLayer, 'Barangays', MapMarkerKind.barangay);
const _fireStations = _Layer(
  'fire',
  'Fire stations',
  MapMarkerKind.fireStation,
  tag: 'FIRE STATION',
  facility: FacilityKind.fire,
);
const _policeStations = _Layer(
  'police',
  'Police stations',
  MapMarkerKind.police,
  tag: 'POLICE STATION',
  facility: FacilityKind.police,
);
const _hospitals = _Layer(
  'hospitals',
  'Hospitals',
  MapMarkerKind.hospital,
  tag: 'HOSPITAL',
  facility: FacilityKind.hospital,
);

const List<_Layer> _layers = [
  _incidents,
  _shelters,
  _hydrants,
  _risk,
  _water,
  _cisterns,
  _barangays,
  _hospitals,
  _fireStations,
  _policeStations,
];

/// The ones read into `_gis`; the incidents, shelters and barangays have
/// lists of their own.
const List<_Layer> _gisLayers = [
  _risk,
  _hydrants,
  _water,
  _cisterns,
  _hospitals,
  _fireStations,
  _policeStations,
];

/// "04 Map" and "05 Map — offline queue" from the REPLIT-OVERHAUL Figma — the
/// citizen home.
///
/// Data sources are the citizen-readable endpoints only:
///  - GET /areas → active incident clusters, refreshed every 15 s.
///  - GET /map/evacuation-sites → shelters.
///  - GET /map/barangays → the borders, and those at High risk of fire.
///  - GET /map/risk-zones, /hydrants, /bodies-of-water, /underground-cisterns,
///    /facilities → the other §2.4 layers. Each is fetched when its chip is
///    first turned on, and all of them once a day in the background so they
///    are on the phone ([MapCache]) when the signal goes.
///
/// With no signal the areas sheet becomes "Saved on this phone": what is
/// queued ([ReportQueue]), whether the layers are cached, and that the
/// hotlines still dial. A queued report puts the "report waiting" card where
/// the layer chips were.
///
/// What the frame shows that is not drawn, and why: the incident kind
/// ("Structure fire") — an area carries no type, so it is named by its
/// designation. Streets come from the phone's own geocoder, and are left out
/// when it has none.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key, this.api, this.feed});

  /// Stands in for the server in tests.
  final ApiClient? api;

  /// Where live area changes come from: `map:areas` on the app's one socket
  /// when none is given. Tests give their own.
  final LiveFeed? feed;

  /// The server's channel for the live citizen map.
  static const String channel = 'map:areas';

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapFollow _follow = MapFollow();
  final ValueNotifier<double> _cover = ValueNotifier(0);
  final MapNotes _notes = MapNotes();

  /// Where the map opens: the phone's latest fix this session, else the last
  /// spot kept on the phone (LastPlace, v1.12.43), else all of Metro Manila.
  late final LatLng? _start = LastPlace.start;

  late final ApiClient _api = widget.api ?? ApiClient();
  final MapController _map = MapController();
  final ReportQueue _queue = ReportQueue.instance;

  /// Live area changes. With it up, a new incident or a status change is on
  /// the map within a second; the 15 s read below becomes a once-a-minute
  /// safety net for anything a dropped socket missed.
  late final LiveFeed _live = widget.feed ?? ChannelFeed(MapScreen.channel);
  StreamSubscription<Map<String, dynamic>>? _liveChanges;
  int _pollTicks = 0;

  Timer? _poll;
  bool _loading = true;

  /// The last /areas call could not reach the server.
  bool _offline = false;
  bool _retrying = false;

  /// A full read of GET /areas has come back. Until one has, an empty list
  /// means "not known yet", not "nothing active".
  bool _areasLoaded = false;

  final Set<String> _on = {'incidents', 'evac', kRiskLayer};

  /// The barangay layer's rows, and its polygons made from them once.
  List<Map<String, dynamic>> _barangayRows = const [];
  BarangayShapes _barangayShapes = BarangayShapes.empty;
  Brightness? _barangayShade;
  bool _barangaysAsked = false;
  List<Map<String, dynamic>> _areas = [];
  List<Map<String, dynamic>> _evac = [];

  /// What the other layers show, by [_Layer.slot].
  final Map<String, List<Map<String, dynamic>>> _gis = {};
  DateTime? _cacheSavedAt;

  LatLng? _myLoc;
  double? _accuracy;
  String? _street;

  /// The first fix is still being asked for. Until it answers, the areas
  /// sheet cannot say what is near, so it says it is checking.
  bool _locating = true;

  /// Why there is no fix, once the GPS has said it cannot give one.
  String? _locationProblem;

  /// Street names for nearby areas, by area id. A null entry means "asked,
  /// no answer" — the geocoder is not asked twice for the same area.
  final Map<String, String?> _areaStreets = {};

  bool get _isOffline =>
      _offline || (_queue.pending.value.isNotEmpty && _queue.offline.value);

  @override
  void initState() {
    super.initState();
    _queue.pending.addListener(_rebuild);
    _queue.offline.addListener(_rebuild);
    _queue.lastRejection.addListener(_onRejection);
    // Distances follow the resident as they move, not the fix the map opened
    // with.
    LivePosition.instance.acquire();
    LivePosition.instance.here.addListener(_onMoved);
    _liveChanges = _live.messages.listen(_onAreaChange);
    _live.live.addListener(_onLiveChanged);
    _live.start();
    _cover.addListener(_openInView);
    _fromCache();
    _bootstrap();
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _pollTick());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _queue.pending.removeListener(_rebuild);
    _queue.offline.removeListener(_rebuild);
    _queue.lastRejection.removeListener(_onRejection);
    LivePosition.instance.here.removeListener(_onMoved);
    LivePosition.instance.release();
    _live.live.removeListener(_onLiveChanged);
    unawaited(_liveChanges?.cancel());
    // The screen closes only the feed it opened; one handed in belongs to
    // whoever handed it in.
    if (widget.feed == null) unawaited(_live.dispose());
    _follow.dispose();
    _cover.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  void _toast(String message, [ToastTone tone = ToastTone.error]) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).toast(message, tone);
  }

  void _onRejection() {
    final message = _queue.lastRejection.value;
    if (message == null) return;
    _queue.lastRejection.value = null;
    _toast(t('A saved report was turned down: {why}', {'why': message}));
  }

  // --------------------------------------------------------------- live ---
  void _pollTick() {
    _pollTicks++;
    if (!_live.live.value || _pollTicks % 4 == 0) unawaited(_loadAreas());
  }

  /// Just connected, or reconnected: whatever changed while the socket was
  /// down came with no message, so one full read catches up.
  void _onLiveChanged() {
    if (_live.live.value) unawaited(_loadAreas());
    _rebuild();
  }

  /// One area changed on the server: put it on the map, move it, or — when it
  /// is no longer live (fire out, closed, rejected, merged) — take it off.
  void _onAreaChange(Map<String, dynamic> message) {
    final area = message['area'];
    if (message['type'] != 'area' || area is! Map<String, dynamic>) return;
    if (!mounted) return;
    final id = area['id'];
    final keep =
        message['active'] != false &&
        area['centroid_lat'] != null &&
        area['centroid_lng'] != null;
    final at = _areas.indexWhere((a) => a['id'] == id);
    setState(() {
      if (!keep) {
        if (at >= 0) _areas = [..._areas]..removeAt(at);
      } else if (at >= 0) {
        _areas = [..._areas]..[at] = area;
      } else {
        // Newest first, as GET /areas lists them.
        _areas = [area, ..._areas];
      }
    });
    if (keep && at < 0) _lookUpAreaStreets();
  }

  // --------------------------------------------------------------- data ---
  /// The incidents and evacuation sites as this session last saw them
  /// (ApiCache, v1.12.42): drawn at once on a return to the map, while it
  /// asks again, rather than an empty map and a spinner.
  void _fromCache() {
    final areas = ApiCache.instance.peek<List<dynamic>>(ApiCache.areas);
    if (areas != null) {
      _areas = _usable(areas);
      _areasLoaded = true;
      _loading = false;
    }
    final evac = ApiCache.instance.peek<List<dynamic>>(
      ApiCache.evacuationSites,
    );
    if (evac != null) _evac = _located(_shelters, evac);
  }

  /// The areas the map can place.
  static List<Map<String, dynamic>> _usable(List<dynamic> raw) => raw
      .cast<Map<String, dynamic>>()
      .where((a) => a['centroid_lat'] != null && a['centroid_lng'] != null)
      .toList();

  Future<void> _bootstrap() async {
    unawaited(_queue.load());
    final savedAt = await MapCache.instance.savedAt();
    if (mounted) setState(() => _cacheSavedAt = savedAt);
    await Future.wait([_loadAreas(), _loadEvac()]);
    if (mounted) setState(() => _loading = false);
    for (final layer in _layers) {
      if (_on.contains(layer.key)) _load(layer, quiet: true);
    }
    unawaited(_refreshStaleLayers());
    await _locateQuietly(recenter: true);
  }

  Future<void> _loadAreas() async {
    try {
      final raw = await _api.getAreas();
      final areas = _usable(raw);
      if (!mounted) return;
      setState(() {
        _areas = areas;
        _areasLoaded = true;
        _offline = false;
      });
      _lookUpAreaStreets();
      // The signal is back; do not make a queued report wait out its timer.
      if (_queue.pending.value.isNotEmpty) unawaited(_queue.flush());
    } on ApiException {
      // The server answered, so this is not "offline". Keep the last areas.
      if (mounted) setState(() => _offline = false);
    } catch (_) {
      if (mounted) setState(() => _offline = true);
    }
  }

  Future<void> _loadEvac() async {
    List<dynamic>? rows;
    try {
      rows = await _api.getEvacuationSites();
      unawaited(_save('evac', rows));
    } catch (_) {
      rows = await MapCache.instance.get('evac');
    }
    if (rows == null || !mounted) return;
    final located = _located(_shelters, rows);
    setState(() => _evac = located);
  }

  Future<void> _save(String layer, List<dynamic> rows) async {
    await MapCache.instance.put(layer, rows);
    final savedAt = await MapCache.instance.savedAt();
    if (mounted) setState(() => _cacheSavedAt = savedAt);
  }

  Future<List<dynamic>> _fetchGis(String slot) => switch (slot) {
    kRiskLayer => _api.getRiskZones(),
    'hydrants' => _api.getHydrants(),
    'water' => _api.getBodiesOfWater(),
    'facilities' => _api.getFacilities(),
    _ => _api.getUndergroundCisterns(),
  };

  /// Rows the layer can place: a point, or (risk zones) a drawn area.
  List<Map<String, dynamic>> _located(_Layer layer, List<dynamic> rows) => rows
      .cast<Map<String, dynamic>>()
      .where(
        (r) =>
            (r[layer.latKey] != null && r[layer.lngKey] != null) ||
            (layer == _risk && r['area_geojson'] != null),
      )
      .toList();

  /// What a layer draws.
  Iterable<Map<String, dynamic>> _rows(_Layer layer) {
    final rows = _gis[layer.slot] ?? const <Map<String, dynamic>>[];
    final facility = layer.facility;
    return facility == null ? rows : rows.where(facility.holds);
  }

  void _toggle(_Layer layer) {
    setState(() {
      if (!_on.remove(layer.key)) _on.add(layer.key);
    });
    if (_on.contains(layer.key)) _load(layer);
  }

  /// Reads what a layer that is on shows, unless this screen has it.
  void _load(_Layer layer, {bool quiet = false}) {
    if (layer == _risk || layer == _barangays) unawaited(_loadBarangays());
    if (_gisLayers.contains(layer) && !_gis.containsKey(layer.slot)) {
      unawaited(_loadGis(layer, quiet: quiet));
    }
  }

  /// Show the saved copy at once, then replace it with a fresh one. [quiet]
  /// for a layer nobody asked for by hand: one that fails says nothing.
  Future<void> _loadGis(_Layer layer, {bool quiet = false}) async {
    final slot = layer.slot;
    final cached = await MapCache.instance.get(slot);
    if (cached != null && mounted && !_gis.containsKey(slot)) {
      setState(() => _gis[slot] = _located(layer, cached));
    }
    try {
      final rows = await _fetchGis(slot);
      unawaited(_save(slot, rows));
      if (mounted) setState(() => _gis[slot] = _located(layer, rows));
    } catch (_) {
      if (!mounted || quiet || _gis.containsKey(slot)) return;
      setState(() => _on.remove(layer.key));
      _toast(
        t('Could not load {layer}.', {'layer': t(layer.label).toLowerCase()}),
      );
    }
  }

  /// The barangay layer: the saved copy at once, then a fresh one, once.
  Future<void> _loadBarangays() async {
    if (_barangaysAsked) return;
    _barangaysAsked = true;
    final cached = await MapCache.instance.get('barangays');
    if (cached != null && mounted && _barangayRows.isEmpty) {
      setState(() => _barangayRows = cached);
    }
    await _fetchBarangays();
  }

  Future<void> _fetchBarangays() async {
    try {
      final rows = (await _api.getBarangays()).cast<Map<String, dynamic>>();
      if (rows.isEmpty) return;
      unawaited(_save('barangays', rows));
      if (mounted) setState(() => _barangayRows = rows);
    } catch (_) {
      // Offline or failing: the saved copy stands.
    }
  }

  /// The polygons for this palette, made again only when the rows or the
  /// theme change.
  BarangayShapes _shapes(AppPalette pal) {
    final shade = pal.isLight ? Brightness.light : Brightness.dark;
    if (_barangayShade != shade ||
        (_barangayShapes.outlines.isEmpty && _barangayRows.isNotEmpty)) {
      _barangayShade = shade;
      _barangayShapes = BarangayShapes.from(_barangayRows, pal);
    }
    return _barangayShapes;
  }

  /// Once a day, fetch every reference layer — chip on or not — so it is on
  /// the phone before the signal is gone rather than after.
  Future<void> _refreshStaleLayers() async {
    if (_offline) return;
    final stale = await MapCache.instance.stale();
    // Those that are on were asked for just now ([_load]).
    for (final layer in _gisLayers.where((l) => _on.contains(l.key))) {
      stale.remove(layer.slot);
    }
    for (final layer in _gisLayers) {
      // Taken out as it is read: three layers share one slot.
      if (!stale.remove(layer.slot)) continue;
      try {
        final rows = await _fetchGis(layer.slot);
        await _save(layer.slot, rows);
        if (mounted) setState(() => _gis[layer.slot] = _located(layer, rows));
      } catch (_) {
        return; // offline or failing — try again next time the map opens
      }
    }
  }

  // ----------------------------------------------------------- location ---
  /// Best-effort GPS. Never blocks the map; on success optionally recentres.
  /// While it asks, [_locating] keeps the areas sheet on "checking"; when it
  /// cannot have a fix, [_locationProblem] says why.
  Future<void> _locateQuietly({required bool recenter}) async {
    if (mounted && _myLoc == null) {
      setState(() {
        _locating = true;
        _locationProblem = null;
      });
    }
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _noFix(t('Location is off. Turn it on to see fires near you.'));
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        _noFix(
          t('Location permission is off. Allow it to see fires near you.'),
        );
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(timeLimit: _fixWait),
      );
      final here = LatLng(pos.latitude, pos.longitude);
      if (!mounted) return;
      setState(() {
        _myLoc = here;
        _accuracy = pos.accuracy;
        _locating = false;
        _locationProblem = null;
      });
      // Also where the live stream starts, now that permission is settled.
      LivePosition.instance.offer(here, accuracy: pos.accuracy);
      // Location is allowed while in use: once, RepLiT's notice for fire
      // alerts with the app closed (v1.12.67).
      unawaited(ClosedAlerts.offerOnce(context));
      LastPlace.remember(here);
      if (recenter) _bringTo(here);
      _streetFrom = here;
      // The last spot's street at once, when the resident is still on it;
      // the geocoder's answer after.
      final known = LastPlace.streetNear(here);
      if (known != null && _street == null) setState(() => _street = known);
      final street = await _streetAt(here);
      if (street != null) {
        _street = street;
        LastPlace.remember(here, street: street);
      }
      if (mounted) setState(() {});
      _lookUpAreaStreets();
    } on PermissionRequestInProgressException {
      // Another screen is asking this moment (the push set-up does at sign-
      // in). Ask again once it has its answer, rather than call it refused.
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted && _myLoc == null) {
          unawaited(_locateQuietly(recenter: recenter));
        }
      });
    } catch (_) {
      // ignore — map stays on its current view
      _noFix(
        t('Could not find your location yet. Move near a window or outdoors.'),
      );
    }
  }

  /// Once, when the sheet first says how much it covers: the place the map
  /// opens on goes to the middle of what is left (Figma CIT-04).
  void _openInView() {
    _cover.removeListener(_openInView);
    if (_myLoc == null) openInView(_map, _cover.value);
  }

  /// The map to [here] at street level, unless it is already there: opened
  /// on the last spot, it stays still for a resident who has not moved.
  void _bringTo(LatLng here) {
    try {
      final camera = _map.camera;
      if (metresBetween(middleInView(camera, _cover.value), here) < 30 &&
          (camera.zoom - _streetZoom).abs() < 0.5) {
        return;
      }
    } catch (_) {
      // No camera yet: move.
    }
    // In the middle of what the drawer leaves in view (v1.12.62).
    _map.move(here, _streetZoom, offset: Offset(0, -_cover.value / 2));
  }

  /// No fix to measure from: the sheet says why, unless one arrived some
  /// other way in the meantime (the position stream, [_onMoved]).
  void _noFix(String why) {
    if (!mounted || _myLoc != null) return;
    setState(() {
      _locating = false;
      _locationProblem = why;
    });
  }

  /// Where [_street] was looked up, so it is looked up again only after a
  /// real walk — the geocoder is a network call, not something to run on
  /// every ten metres.
  LatLng? _streetFrom;

  /// The resident moved: every distance on the map is measured again.
  void _onMoved() {
    final here = LivePosition.instance.here.value;
    if (here == null || !mounted) return;
    setState(() {
      _myLoc = here;
      _accuracy = LivePosition.instance.accuracy ?? _accuracy;
      _locating = false;
      _locationProblem = null;
      _street ??= LastPlace.streetNear(here);
    });
    LastPlace.remember(here);
    final from = _streetFrom;
    if (from != null && metresBetween(from, here) > 150) {
      _streetFrom = here;
      _streetAt(here).then((street) {
        if (street == null) return;
        LastPlace.remember(here, street: street);
        if (mounted) setState(() => _street = street);
      });
      _lookUpAreaStreets();
    }
  }

  /// The location card: bring the map to you and keep it with you as you
  /// move, as Google Maps' location button does. Dragging the map lets go.
  void _recenter() {
    if (_myLoc != null) {
      _follow.follow();
    } else {
      _locateQuietly(recenter: true);
    }
  }

  /// The phone's geocoder, reduced to a street name. Android answers with a
  /// Plus Code ("8Q7X+2F") where it knows no street; that is not a street.
  static Future<String?> _streetAt(LatLng p) async {
    try {
      final marks = await geo.placemarkFromCoordinates(p.latitude, p.longitude);
      for (final m in marks) {
        for (final s in [m.thoroughfare, m.street]) {
          final v = s?.trim() ?? '';
          if (v.isNotEmpty && !v.contains('+')) return v;
        }
      }
    } catch (_) {
      // No geocoder, or no signal for it.
    }
    return null;
  }

  void _lookUpAreaStreets() {
    for (final entry in _nearbyAreas()) {
      final id = entry.area['id'] as String?;
      if (id == null || _areaStreets.containsKey(id)) continue;
      _areaStreets[id] = null;
      final point = LatLng(
        (entry.area['centroid_lat'] as num).toDouble(),
        (entry.area['centroid_lng'] as num).toDouble(),
      );
      _streetAt(point).then((street) {
        if (street != null && mounted) {
          setState(() => _areaStreets[id] = street);
        }
      });
    }
  }

  /// Great-circle metres. Distances are measured on the phone because no
  /// endpoint takes a radius — the server returns the city, the phone measures.
  double? _metresTo(double lat, double lng) {
    final me = _myLoc;
    if (me == null) return null;
    return const Distance().as(LengthUnit.Meter, me, LatLng(lat, lng));
  }

  static String _formatDistance(double metres) => formatDistance(metres);

  /// Areas within 1.5 km, nearest first. With no fix nothing can be measured,
  /// so nothing is called near. (Before v1.12.23 the newest two stood in, and
  /// a resident signing in saw two Areas anywhere in the city listed as
  /// "near you" until the GPS answered.) The map still draws every Area.
  List<({Map<String, dynamic> area, double metres})> _nearbyAreas() {
    final me = _myLoc;
    if (me == null) return const [];
    final measured = [
      for (final a in _areas)
        (
          area: a,
          metres: metresBetween(
            me,
            LatLng(
              (a['centroid_lat'] as num).toDouble(),
              (a['centroid_lng'] as num).toDouble(),
            ),
          ),
        ),
    ];
    // Map sheet: Expanded shows three rows (Figma 436:4318).
    return (measured.where((e) => e.metres <= _nearMetres).toList()
          ..sort((x, y) => x.metres.compareTo(y.metres)))
        .take(3)
        .toList();
  }

  Map<String, dynamic>? _nearestOpenShelter() {
    final open = _evac.where((s) => s['is_active'] != false).toList();
    if (open.isEmpty) return null;
    if (_myLoc == null) return open.first;
    double d(Map<String, dynamic> s) =>
        _metresTo(
          (s['latitude'] as num).toDouble(),
          (s['longitude'] as num).toDouble(),
        ) ??
        double.infinity;
    open.sort((x, y) => d(x).compareTo(d(y)));
    return open.first;
  }

  // ------------------------------------------------------ offline queue ---
  Future<void> _retryNow() async {
    setState(() => _retrying = true);
    final sent = await _queue.flush();
    if (!mounted) return;
    setState(() => _retrying = false);
    if (sent > 0) {
      unawaited(_loadAreas());
    } else if (_queue.pending.value.isNotEmpty) {
      _toast(
        _queue.offline.value
            ? t('Still no signal. It keeps trying every 15 seconds.')
            : t(
                'The server is not taking it yet. It keeps trying every 15 seconds.',
              ),
        ToastTone.info,
      );
    }
  }

  Future<void> _call911() async {
    try {
      await launchUrl(Uri(scheme: 'tel', path: '911'));
    } catch (_) {
      _toast(t('Could not open the dialler. Dial 911 directly.'));
    }
  }

  // -------------------------------------------------------------- build ---
  @override
  Widget build(BuildContext context) {
    // The whole tablet (v1.12.43: maps full, the rest centred).
    return FullBleed(
      child: Scaffold(
        backgroundColor: context.pal.background,
        // The map runs under the tab bar, and the SOS disc sits over it.
        extendBody: true,
        bottomNavigationBar: const AppNavBar(active: AppTab.map),
        body: BackdropGroup(
          child: LayoutBuilder(
            // Under extendBody the body's bottom padding is the bar's height —
            // read here, below the Scaffold, not from the State's context.
            builder: (context, box) {
              final clearance = MediaQuery.paddingOf(context).bottom;
              // On a tablet the sheet keeps the column's width, centred.
              final side = box.maxWidth > ResponsiveFrame.threshold
                  ? (box.maxWidth - ResponsiveFrame.maxWidth) / 2
                  : 0.0;
              return Stack(
                children: [
                  Positioned.fill(child: _mapLayer()),
                  const Positioned.fill(
                    child: IgnorePointer(child: _Vignette()),
                  ),
                  Positioned(
                    left: side,
                    right: side,
                    bottom: 0,
                    child: MapCover(cover: _cover, child: _sheet(clearance)),
                  ),
                  Positioned(top: 0, left: 0, right: 0, child: _topControls()),
                  if (_loading)
                    const Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: LinearProgressIndicator(
                        minHeight: 2,
                        backgroundColor: Colors.transparent,
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  // ----------------------------------------------------------------- map ---
  Widget _mapLayer() {
    // The credit line lives in the areas sheet: the sheet covers the corner
    // where flutter_map would put it, and the credit is a licence condition.
    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCenter: _start ?? metroManilaCenter,
        initialZoom: _start == null ? metroManilaZoom : _streetZoom,
        minZoom: 4,
        maxZoom: 18,
        backgroundColor: context.pal.background,
        interactionOptions: kMapGestures,
        onMapEvent: _follow.onMapEvent,
      ),
      children: [
        MapTiles.layer(light: context.pal.isLight),
        if (_on.contains(kRiskLayer))
          PolygonLayer(
            polygons: [
              for (final r in _rows(_risk))
                ...MapAreas.riskZone(context.pal, r['area_geojson']),
            ],
          ),
        if (_on.contains(kBarangaysLayer) || _on.contains(kRiskLayer))
          BarangayLayer(
            shapes: _shapes(context.pal),
            outlines: _on.contains(kBarangaysLayer),
            risk: _on.contains(kRiskLayer),
            notes: _notes,
          ),
        if (_on.contains('incidents'))
          FireRipple(
            centres: [
              for (final a in _areas)
                LatLng(
                  (a['centroid_lat'] as num).toDouble(),
                  (a['centroid_lng'] as num).toDouble(),
                ),
            ],
          ),
        ZoomGatedMarkers(places: _places(), notes: _notes),
        MarkerLayer(rotate: true, markers: _markers()),
        YouAreHereLayer(follow: _follow, cover: _cover),
        MapLocationButtons(
          follow: _follow,
          alignment: const Alignment(1, -0.1),
        ),
      ],
    );
  }

  /// The shelters and the other layers' places, drawn from street level in
  /// (v1.12.50).
  List<PlaceMarker> _places() => [
    if (_on.contains('evac'))
      for (final s in _evac)
        PlaceMarker(
          point: LatLng(
            (s['latitude'] as num).toDouble(),
            (s['longitude'] as num).toDouble(),
          ),
          marker: MapMarker(
            kind: MapMarkerKind.ofShelter(s),
            label: (s['name'] as String?) ?? t('Evacuation site'),
            // A shelter that is not open still marks the place, dimmed.
            dimmed: s['is_active'] == false,
            onTap: () => _showEvacSheet(s),
          ),
        ),
    for (final layer in _gisLayers)
      if (_on.contains(layer.key))
        for (final row in _rows(layer))
          if (row[layer.latKey] != null && row[layer.lngKey] != null)
            PlaceMarker(
              point: LatLng(
                (row[layer.latKey] as num).toDouble(),
                (row[layer.lngKey] as num).toDouble(),
              ),
              // For a risk zone the drawn area is the zone; this is its
              // handle.
              marker: MapMarker(
                kind: layer.kind,
                label: (row['name'] as String?) ?? t(layer.label),
                // Blue only for one a check found working (v2.0.4).
                muted:
                    (layer == _hydrants || layer == _cisterns) &&
                    row['verified'] != true,
                onTap: () => _showGisSheet(layer, row),
              ),
            ),
  ];

  List<Marker> _markers() {
    final markers = <Marker>[];

    if (_on.contains('incidents')) {
      for (final a in _areas) {
        markers.add(
          Marker(
            point: LatLng(
              (a['centroid_lat'] as num).toDouble(),
              (a['centroid_lng'] as num).toDouble(),
            ),
            width: MapMarker.target,
            height: MapMarker.target,
            // GET /areas carries no agencies, so every Area is the Incident
            // kind; its status is a word in the sheet and on the Area, and a
            // live one pulses (04 · Map marker, pass 3).
            child: MapMarker(
              kind: MapMarkerKind.incident,
              label: fireNameOr(a['designation'] as String?, t('Incident')),
              live: _isLive(a['status'] as String?),
              onTap: () => _openArea(a),
            ),
          ),
        );
      }
    }

    // "You are here" is YouAreHereLayer's: it also shows which way you face.
    return markers;
  }

  // --------------------------------------------------------- top overlay ---
  Widget _topControls() {
    final queued = _queue.pending.value;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Just the locality: "04 Map" has no avatar here - Profile is a
            // tab on the bar since the overhaul.
            // Only when there is no signal (v1.12.58: "remove the 'reponders
            // watching pasay' in citizen because it is redundant").
            if (_isOffline) ...[
              Align(alignment: Alignment.centerLeft, child: _offlinePill()),
              const SizedBox(height: 16),
            ],
            // "There's a new update!", while one is waiting: the map is the
            // resident's home screen.
            const UpdateBanner(padding: EdgeInsets.only(bottom: 16)),
            if (queued.isNotEmpty)
              _queueCard(queued)
            else ...[
              _chips(),
              const SizedBox(height: 16),
              _locationCard(),
              MapNotesView(_notes),
            ],
          ],
        ),
      ),
    );
  }

  Widget _offlinePill() {
    final line = _queue.pending.value.isNotEmpty
        ? t('NO SIGNAL — QUEUED')
        : t('NO SIGNAL');
    return MapGlassPanel(
      radius: AppRadius.card,
      height: 48,
      padding: const EdgeInsets.fromLTRB(14, 6, 16, 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: context.pal.live,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  t('RESPONDERS'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.cardTitleSm,
                ),
                const SizedBox(height: 3),
                Text(
                  line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  // Tertiary, never muted, on glass (04 · Map place card).
                  style: context.type.caption.copyWith(
                    color: context.pal.label,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The Map layer chips (04 · pass 2) — the shared [MapLayerChip], so the
  /// staff maps' legends read the same.
  Widget _chips() {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _layers.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final layer = _layers[i];
          return MapLayerChip(
            label: t(layer.label),
            tone: layer.kind.tone(context.pal),
            on: _on.contains(layer.key),
            onTap: () => _toggle(layer),
          );
        },
      ),
    );
  }

  /// "Your location": the street you are on and how good the fix is. Tapping
  /// it brings the map back to you — the frame has no separate recentre button.
  Widget _locationCard() {
    final title = _myLoc == null
        ? t('LOCATING YOU')
        : _street ?? t("You're here");
    // While the fix is coming, its shape (v1.12.43), not a place: the map
    // shows where the resident last was, not where they are yet.
    final finding = _myLoc == null && _locating;
    final caption = _myLoc == null
        ? (_start == null
              ? t('Showing Metro Manila until a fix arrives')
              : t('Showing where you last were'))
        : _accuracy == null
        ? t('Location on')
        : t('GPS accurate to {m} m', {'m': _accuracy!.round()});
    return Semantics(
      button: true,
      label: t('{title}. {caption}. Tap to center the map on you.', {
        'title': title,
        'caption': caption,
      }),
      excludeSemantics: true,
      onTap: _recenter,
      child: GestureDetector(
        onTap: _recenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 315),
          child: MapPlaceCard(
            icon: AppIcons.locationOn,
            title: title,
            line: caption,
            finding: finding,
          ),
        ),
      ),
    );
  }

  /// "1 report waiting" — takes the chips' place while anything is queued.
  Widget _queueCard(List<QueuedReport> queued) {
    final n = queued.length;
    return MapGlassPanel(
      radius: AppRadius.panel,
      color: MapGlass.strong(context),
      edge: context.pal.accent.withValues(alpha: 0.45),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: context.pal.wellFor(context.pal.accent),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                ),
                child: Icon(
                  AppIcons.refresh,
                  size: 17,
                  color: context.pal.glyphOn(context.pal.accent),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      n == 1
                          ? t('1 REPORT WAITING')
                          : t('{n} REPORTS WAITING', {'n': n}),
                      style: context.type.cardTitle,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _queue.offline.value
                          ? t('Retrying every 15 seconds')
                          : t(
                              'Waiting on the server — retrying every 15 seconds',
                            ),
                      style: context.type.caption,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(),
          const SizedBox(height: 14),
          Text(
            t('Saved on this phone. It sends itself when the signal is back.'),
            style: context.type.detail.copyWith(color: context.pal.label),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _QueueAction(
                  label: t('Try now'),
                  busy: _retrying,
                  onTap: _retrying ? null : _retryNow,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QueueAction(
                  label: t('Call 911'),
                  icon: AppIcons.call,
                  onTap: _call911,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------- sheet ---
  /// "AREAS SHEET": drags down out of the way to just its title, so the map
  /// is clear, and back up — or tap the title to do either.
  /// Three 66 px list rows and their gaps, under the 12 above them.
  static const double _rowsFloor = 12 + 3 * 66 + 2 * 8;

  Widget _sheet(double clearance) {
    final offline = _isOffline;
    final rows = offline ? _offlineRows() : _nearbyRows();
    return DragDownSheet(
      frame: (context, content) => ClipRRect(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
        child: MapBlur(
          child: Container(
            // Glass strong: the sheet carries status words and prose.
            color: MapGlass.strong(context),
            // The bar's height plus a little: the last row clears the SOS
            // disc, and a folded sheet's title sits just above the bar.
            padding: EdgeInsets.fromLTRB(24, 14, 24, clearance + 10),
            child: content,
          ),
        ),
      ),
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              const SheetHandle(margin: EdgeInsets.zero),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  MapTiles.credit,
                  style: context.type.captionSm.copyWith(
                    fontSize: 9,
                    color: context.pal.faint,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Eyebrow(
                  offline
                      ? t('Saved on this phone')
                      : t('Active areas near you'),
                  color: context.pal.accent,
                ),
              ),
              const SizedBox(width: 12),
              // A pulsing dot while the socket is up: what is on the map is
              // what the server has, this second.
              if (!offline && _live.live.value) ...[
                Semantics(
                  label: t('Live'),
                  child: LiveDot(size: 6, color: context.pal.ok),
                ),
                const SizedBox(width: 6),
              ],
              // The sheet only ever lists what is within 1.5 km: with no
              // fix it lists nothing, rather than the city under this name.
              Eyebrow(
                offline ? t('Offline') : t('Within 1.5 km'),
                color: context.pal.muted,
              ),
            ],
          ),
          // QA G-12 (v1.12.44): offline is said in words, not only by the
          // pill's NO SIGNAL and this eyebrow.
          if (offline) ...[
            const SizedBox(height: 12),
            _OfflineNote(savedAt: _cacheSavedAt),
          ],
        ],
      ),
      // Figma CIT-04: the sheet keeps three rows' height while loading, empty
      // or failed, so nothing jumps when the list arrives. Short phones keep
      // the map instead.
      body: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: MediaQuery.sizeOf(context).height >= 700 ? _rowsFloor : 0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              rows[i],
            ],
          ],
        ),
      ),
    );
  }

  /// Nothing is named until both answers are in: the server's areas and the
  /// phone's fix. Until then the sheet says it is checking; without a fix, or
  /// without the areas, it says which is missing.
  List<Widget> _nearbyRows() {
    if (_loading || (_myLoc == null && _locating)) {
      return [
        // Figma CIT-04 Loading: three List-row skeletons, shimmering, and no
        // words on screen (v1.12.43: "create a skeleton loading on that map
        // screen"). A screen reader still hears that the map is checking.
        SkeletonList(
          label: t('Checking what is happening around you…'),
          shapes: const [
            SkeletonShape.row(),
            SkeletonShape.row(),
            SkeletonShape.row(),
          ],
          gap: 8,
        ),
      ];
    }
    if (!_areasLoaded) {
      // Figma CIT-04 Error: what failed, what to do, and Try again now. The
      // map also asks again on its own every 15 seconds.
      return [
        ListLoadError(
          retryKey: const ValueKey('map-areas-retry'),
          onRetry: _loadAreas,
          gap: 8,
        ),
      ];
    }
    if (_myLoc == null) {
      return [
        _sheetNote(
          _locationProblem ??
              t(
                'Could not find your location yet. Move near a window or outdoors.',
              ),
        ),
      ];
    }
    final near = _nearbyAreas();
    final shelter = _nearestOpenShelter();
    return [
      // Figma CIT-04 Empty.
      if (near.isEmpty)
        EmptyState(
          card: true,
          title: t('No incidents right now'),
          body: t('Reports within 1.5 km of you appear here.'),
        ),
      for (final e in near) _areaRow(e.area, e.metres),
      // The nearest open shelter takes a free row of the three.
      if (shelter != null && near.length < 3) _shelterRow(shelter),
    ];
  }

  Widget _sheetNote(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(text, style: context.type.bodySm),
  );

  Widget _areaRow(Map<String, dynamic> a, double metres) {
    final reported = a['status'] == 'reported';
    final id = a['id'] as String?;
    final street = id == null ? null : _areaStreets[id];
    final reports = (a['report_count'] as num?)?.toInt() ?? 0;
    return MapRow(
      tint: context.pal.accent,
      icon: MapMarkerKind.incident.glyph,
      title: fireNameOr(a['designation'] as String?, t('Incident')),
      line:
          street ?? t('{distance} away', {'distance': _formatDistance(metres)}),
      signal: AreaSignal(
        status: reported ? t('Reported') : t('Live'),
        reports: reports,
        band: a['confidence_band'] as String?,
      ),
      alarm: AlarmStatus.of(a),
      onTap: () => _openArea(a),
    );
  }

  Widget _shelterRow(Map<String, dynamic> s) {
    final capacity = (s['capacity'] as num?)?.toInt();
    final name = (s['name'] as String?) ?? t('Evacuation site');
    final city = (s['city'] as String?)?.trim() ?? '';
    final kind = MapMarkerKind.ofShelter(s);
    return MapRow(
      tint: context.pal.ok,
      icon: kind.glyph,
      title: t('Evacuation site open'),
      line: [
        name,
        if (city.isNotEmpty) city,
        if (kind == MapMarkerKind.openCourt) t('No roof'),
      ].join(' · '),
      signal: capacity == null
          ? null
          : MapRowWord(t('SPACE FOR {n}', {'n': capacity})),
      onTap: () => _showEvacSheet(s),
    );
  }

  List<Widget> _offlineRows() {
    final queued = _queue.pending.value;
    final saved = _cacheSavedAt;
    return [
      for (final r in queued.take(2))
        MapRow(
          tint: context.pal.live,
          icon: MapMarkerKind.incident.glyph,
          title: t('{kind} report', {'kind': _agencyWord(r.agencies)}),
          line: t('Queued at {time}', {
            'time': TimeOfDay.fromDateTime(r.queuedAt).format(context),
          }),
          edge: context.pal.accent.withValues(alpha: 0.45),
          signal: MapRowWord(t('QUEUED'), colour: context.pal.accentInk),
        ),
      MapRow(
        tint: context.pal.accent,
        icon: AppIcons.layers,
        title: saved == null
            ? t('Map layers not saved yet')
            : t('Map layers cached'),
        line: saved == null
            ? t('They save the next time the map has signal')
            : t('Downloaded {ago}', {'ago': _ago(saved)}),
        signal: saved == null
            ? null
            : MapRowWord(t('READY'), colour: context.pal.ok),
      ),
      MapRow(
        tint: context.pal.ok,
        icon: AppIcons.call,
        title: t('All {n} hotlines', {'n': kHotlines.length}),
        line: t('Dial without data'),
        onTap: () => AppNavBar.switchTo(context, AppTab.hotlines),
      ),
    ];
  }

  static String _agencyWord(List<String> agencies) =>
      switch (agencies.isEmpty ? '' : agencies.first) {
        'fire_volunteer' || 'bfp' => t('Fire'),
        'medical' => t('Medical'),
        'police' => t('Police'),
        'barangay' => t('Barangay'),
        _ => t('Emergency'),
      };

  static String _ago(DateTime at) => tAgo(at);

  // ----------------------------------------------------------- sheets ---
  /// An incident opens its own screen ("06 Area detail"); the reference
  /// layers keep their small sheets.
  void _openArea(Map<String, dynamic> a) {
    final id = a['id'] as String?;
    if (id == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AreaDetailScreen(
          areaId: id,
          designation: a['designation'] as String?,
          here: _myLoc,
        ),
      ),
    );
  }

  void _showEvacSheet(Map<String, dynamic> s) {
    final capacity = (s['capacity'] as num?)?.toInt();
    final metres = _metresTo(
      (s['latitude'] as num).toDouble(),
      (s['longitude'] as num).toDouble(),
    );
    final kind = MapMarkerKind.ofShelter(s);
    _detailSheet(
      kind: kind,
      tag: t('SHELTER'),
      title: (s['name'] as String?) ?? t('Evacuation site'),
      rows: [
        _DetailRow(
          t('Open now'),
          s['is_active'] == false ? t('Not at the moment') : t('Yes'),
        ),
        if (kind == MapMarkerKind.openCourt)
          _DetailRow(t('Roof'), t('No roof')),
        if (s['city'] != null) _DetailRow(t('City'), s['city'] as String),
        if (s['address'] != null)
          _DetailRow(t('Address'), s['address'] as String),
        if (capacity != null)
          _DetailRow(t('Capacity'), t('{n} people', {'n': capacity})),
        if (metres != null) _DetailRow(t('Distance'), _formatDistance(metres)),
        if (s['contact_info'] != null)
          _DetailRow(t('Contact'), s['contact_info'] as String),
      ],
      // On foot, the way a citizen leaves (19 Nov 2026: "shelters for
      // citizens only walking by default"); water sources get none.
      action: (sheet) => AppButton(
        t('Directions'),
        icon: AppIcons.directionsWalk,
        onPressed: () {
          Navigator.of(sheet).pop();
          _walkTo(s);
        },
      ),
    );
  }

  /// Walking directions to a shelter: the route screen residents get from
  /// a report, with no report needed.
  void _walkTo(Map<String, dynamic> s) {
    final lat = (s['latitude'] as num?)?.toDouble();
    final lng = (s['longitude'] as num?)?.toDouble();
    if (lat == null || lng == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DirectionsScreen(
          destLat: lat,
          destLng: lng,
          destName: (s['name'] as String?) ?? t('Evacuation site'),
        ),
      ),
    );
  }

  static String _pretty(Object? v) => v == null
      ? ''
      : v
            .toString()
            .split('_')
            .map(
              (w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}',
            )
            .join(' ');

  void _showGisSheet(_Layer layer, Map<String, dynamic> r) {
    final lat = r[layer.latKey] as num?;
    final lng = r[layer.lngKey] as num?;
    final metres = lat == null || lng == null
        ? null
        : _metresTo(lat.toDouble(), lng.toDouble());
    final String title;
    final rows = <_DetailRow>[];
    switch (layer.key) {
      case _ when layer.facility != null:
        title = placeName(layer.kind, r);
        for (final (word, key) in [
          (t('City'), 'city'),
          (t('Address'), 'address'),
        ]) {
          if (r[key] case final String value) rows.add(_DetailRow(word, value));
        }
      case kRiskLayer:
        title = (r['name'] as String?) ?? 'Brgy. ${r['barangay']}';
        rows
          ..add(_DetailRow(t('Risk level'), _pretty(r['risk_level'])))
          ..add(_DetailRow(t('Barangay'), '${r['barangay']}'));
        if (r['description'] != null) {
          rows.add(_DetailRow(t('Notes'), r['description'] as String));
        }
      // Where water is, never its status: a citizen cannot use a hydrant,
      // and a status read wrong could send them to one (19 Nov 2026,
      // backend v1.12.43 sends them none).
      case 'hydrants':
        title = (r['code'] as String?) ?? t('Fire hydrant');
        if (r['address'] != null) {
          rows.add(_DetailRow(t('Address'), r['address'] as String));
        }
      case 'water':
        title = (r['name'] as String?) ?? t('Body of water');
        if (r['water_type'] != null) {
          rows.add(_DetailRow(t('Type'), r['water_type'] as String));
        }
        rows.add(
          _DetailRow(
            t('Access'),
            r['is_accessible'] == true ? t('Accessible') : t('Restricted'),
          ),
        );
      default:
        title =
            (r['name'] as String?) ??
            (r['code'] as String?) ??
            t('Underground cistern');
        final litres = (r['capacity_liters'] as num?)?.toInt();
        if (litres != null) rows.add(_DetailRow(t('Capacity'), '$litres L'));
        if (r['address'] != null) {
          rows.add(_DetailRow(t('Address'), r['address'] as String));
        }
    }
    if (metres != null) {
      rows.add(_DetailRow(t('Distance'), _formatDistance(metres)));
    }
    _detailSheet(
      kind: layer.kind,
      tag: t(layer.tag),
      title: title,
      rows: rows,
      // To a station or hospital by car; water sources get none.
      action: layer.facility == null || lat == null || lng == null
          ? null
          : (sheet) => AppButton(
              t('Directions'),
              icon: AppIcons.directionsCar,
              onPressed: () {
                Navigator.of(sheet).pop();
                openRouteToPlace(
                  context,
                  lat: lat.toDouble(),
                  lng: lng.toDouble(),
                  name: title,
                  kind: layer.kind,
                );
              },
            ),
    );
  }

  void _detailSheet({
    required MapMarkerKind kind,
    required String tag,
    required String title,
    required List<_DetailRow> rows,
    Widget Function(BuildContext sheet)? action,
  }) {
    final accent = kind.ink(context.pal);
    showAppSheet<void>(
      context: context,
      backgroundColor: context.pal.surfaceSolid,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
      ),
      builder: (sheet) => SafeArea(
        child: FrozenHandleSheet(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconWell(tint: accent, icon: kind.glyph, size: 48, glyph: 24),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Eyebrow(tag, color: accent),
                      const SizedBox(height: 6),
                      Text(title.toUpperCase(), style: context.type.title),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            ...rows.map(_detailRowTile),
            if (action != null) ...[
              const SizedBox(height: 6),
              SizedBox(width: double.infinity, child: action(sheet)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _detailRowTile(_DetailRow row) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Eyebrow(row.label, color: context.pal.muted),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              row.value,
              style: context.type.rowValue.copyWith(
                color: context.pal.onBackground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The map's top and bottom darkening: 80% at the top edge, clear through
/// the middle, 92% at the foot — so the overlays read over busy streets.
class _Vignette extends StatelessWidget {
  const _Vignette();

  @override
  Widget build(BuildContext context) {
    final ground = context.pal.background;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            ground.withValues(alpha: 0.8),
            ground.withValues(alpha: 0),
            ground.withValues(alpha: 0),
            ground.withValues(alpha: 0.92),
          ],
          stops: const [0, 0.26, 0.55, 1],
        ),
      ),
    );
  }
}

/// An Area still being responded to: its marker pulses.
bool _isLive(String? status) =>
    const {'reported', 'verified', 'en_route', 'arrived'}.contains(status);

/// "TRY NOW" / "CALL 911" under the queue card.
class _QueueAction extends StatelessWidget {
  const _QueueAction({
    required this.label,
    this.icon,
    this.onTap,
    this.busy = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(AppRadius.control);
    return Material(
      color: context.pal.glass,
      borderRadius: shape,
      child: InkWell(
        borderRadius: shape,
        onTap: onTap,
        child: Container(
          height: 44,
          decoration: BoxDecoration(
            borderRadius: shape,
            border: Border.all(color: context.pal.line),
          ),
          alignment: Alignment.center,
          child: busy
              ? Spinner(size: 16, label: label)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      AppIcon(icon, size: 14, color: context.pal.textSoft),
                      const SizedBox(width: 8),
                    ],
                    // Scales down rather than running past the button
                    // when the label is long (Tagalog, large text).
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label.toUpperCase(),
                          style: context.type.eyebrow.copyWith(
                            color: context.pal.textSoft,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _DetailRow {
  const _DetailRow(this.label, this.value);
  final String label;
  final String value;
}

/// "You're offline" (QA G-12, v1.12.44): the map shows what this phone saved,
/// and a report waits and sends itself once there is signal.
class _OfflineNote extends StatelessWidget {
  const _OfflineNote({required this.savedAt});

  final DateTime? savedAt;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final saved = savedAt;
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey('map-offline-note'),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: pal.statusTint(pal.live),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: pal.statusMark(pal.live).withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(AppIcons.cloudOff, size: 18, color: pal.live),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                saved == null
                    ? t(
                        "You're offline. Reports send themselves once there "
                        "is signal.",
                      )
                    : t(
                        "You're offline. This map was saved {ago}. Reports "
                        "send themselves once there is signal.",
                        {'ago': tAgo(saved)},
                      ),
                style: context.type.caption.copyWith(color: pal.label),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
