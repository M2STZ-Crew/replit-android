import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show mergeSort;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/account_check.dart';
import '../api/api_cache.dart';
import '../api/api_client.dart';
import '../api/live_hub.dart';
import '../api/map_cache.dart';
import '../api/report_queue.dart';
import '../location/live_position.dart';
import '../location/location_ask.dart';
import '../models/area_view.dart' show whenText;
import '../models/facility.dart';
import '../models/hotline.dart';
import '../theme.dart';
import '../widgets/app_nav_bar.dart';
import '../widgets/barangay_layer.dart';
import '../widgets/fire_ripple.dart';
import '../widgets/coordinator_kit.dart' show IconPlate;
import '../widgets/design.dart';
import '../widgets/drag_down_sheet.dart';
import '../widgets/glide_rows.dart';
import '../widgets/map_cards.dart';
import '../widgets/map_flight.dart';
import '../widgets/map_glass.dart';
import '../widgets/map_layers.dart';
import '../widgets/map_marker.dart';
import '../widgets/map_notes.dart';
import '../widgets/map_tiles.dart';
import 'area_detail_screen.dart';
import 'directions_screen.dart';
import '../widgets/you_are_here.dart';
import '../widgets/saved_report_note.dart';
import '../widgets/skeleton.dart';
import '../widgets/still_burning.dart';
import '../widgets/responsive_frame.dart';
import '../location/closed_alerts.dart';
import '../location/last_place.dart';
import '../location/place_names.dart';
import '../widgets/app_icons.dart';
import '../widgets/app_map.dart';
import '../i18n/fire_names.dart';
import '../i18n/i18n.dart';
import '../updates/update_banner.dart';
import '../updates/update_nudge.dart';
import '../widgets/map_layer_gate.dart';
import '../widgets/place_sheet.dart' show placeName;
import '../widgets/sheet_grip.dart';
import '../models/alarm_status.dart';
import '../widgets/toast.dart';

/// The zoom the map brings the resident to: their street and its neighbours.
const double _streetZoom = 15.2;

/// How long the list of incidents waits for the first fix, to come up in its
/// order at once. After that the newest is first, until there is a fix.
const Duration _orderWait = Duration(seconds: 3);

/// How long the map waits on the GPS for its first fix before saying it has
/// none: as long as the SOS screen waits (`SosLocation.freshLimit`).
const Duration _fixWait = Duration(seconds: 20);

/// Why the map has no fix, once the phone has said it cannot give one.
enum _NoFix {
  off,
  refused,
  notFound;

  /// On the location card, as the SOS page says it.
  String get title =>
      this == notFound ? t('NO LOCATION YET') : t('LOCATION OFF');
  String get line =>
      this == notFound ? t('Tap to try again') : t('Tap to turn on');

  /// Over the incidents, which are then in the order they came in.
  String get why => switch (this) {
    off => t('Location is off. Turn it on to see the nearest first.'),
    refused => t(
      'Location permission is off. Allow it to see the nearest first.',
    ),
    notFound => t(
      'Could not find your location yet. Move near a window or outdoors.',
    ),
  };
}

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

// The zones Admins draw and, from the barangay layer, each one's fire risk.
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
///  - GET /map/barangays → the borders, and each one's fire risk.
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
/// designation. The street on the location card comes from the phone's own
/// geocoder, and is left out when it has none.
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

class _MapScreenState extends State<MapScreen> with TickerProviderStateMixin {
  final MapFollow _follow = MapFollow();
  late final MapFlight _flight = MapFlight(this);

  /// Which incidents came while the map was open: they drop in on it.
  final Arrivals _arrivals = Arrivals();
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

  /// The layers in view. Risk zones colours every barangay, so it waits for
  /// its chip (v2.0.11: "make the risk zone aren't open in default").
  final Set<String> _on = {'incidents', 'evac'};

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

  /// The first fix is still being asked for.
  bool _locating = true;
  _NoFix? _locationProblem;

  /// The list has waited long enough for the first fix ([_orderWait]).
  bool _orderWaited = false;
  Timer? _orderTimer;

  /// Opened without internet, the map says so from its first frame (v2.0.16).
  bool get _isOffline =>
      _offline ||
      (_queue.offline.value &&
          (_queue.pending.value.isNotEmpty ||
              AccountCheck.instance.waiting.value));

  @override
  void initState() {
    super.initState();
    _queue.pending.addListener(_rebuild);
    _queue.offline.addListener(_rebuild);
    AccountCheck.instance.waiting.addListener(_rebuild);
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
    _orderTimer = Timer(_orderWait, () {
      setState(() => _orderWaited = true);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _orderTimer?.cancel();
    _queue.pending.removeListener(_rebuild);
    _queue.offline.removeListener(_rebuild);
    AccountCheck.instance.waiting.removeListener(_rebuild);
    _queue.lastRejection.removeListener(_onRejection);
    LivePosition.instance.here.removeListener(_onMoved);
    LivePosition.instance.release();
    _live.live.removeListener(_onLiveChanged);
    unawaited(_liveChanges?.cancel());
    // The screen closes only the feed it opened; one handed in belongs to
    // whoever handed it in.
    if (widget.feed == null) unawaited(_live.dispose());
    _flight.dispose();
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
      // The signal is back; do not make a queued report wait out its timer,
      // nor the account of an app opened without internet.
      if (_queue.pending.value.isNotEmpty) unawaited(_queue.flush());
      unawaited(AccountCheck.instance.ask());
    } on ApiException {
      // The server answered, so this is not "offline". Keep the last areas.
      if (mounted) setState(() => _offline = false);
    } catch (_) {
      if (mounted) setState(() => _offline = true);
    }
  }

  /// The saved copy at once, then what the server has.
  Future<void> _loadEvac() async {
    if (_evac.isEmpty) {
      final saved = await MapCache.instance.get('evac');
      if (saved != null && mounted && _evac.isEmpty) {
        setState(() => _evac = _located(_shelters, saved));
      }
    }
    try {
      final rows = await _api.getEvacuationSites();
      unawaited(_save('evac', rows));
      if (mounted) setState(() => _evac = _located(_shelters, rows));
    } catch (_) {
      // No signal: the saved copy stands.
    }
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
      final rows = await _api.getBarangays();
      if (rows.isEmpty) return;
      unawaited(_save('barangays', rows));
      if (mounted) setState(() => _barangayRows = rows.cast());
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
  /// While it asks, [_locating]; when it cannot have a fix,
  /// [_locationProblem] says why.
  /// [tapped]: someone asked for it, so a location refused before is asked
  /// for again ([LocationAsk]).
  Future<void> _locateQuietly({
    required bool recenter,
    bool tapped = false,
  }) async {
    if (mounted && _myLoc == null) {
      _bringWhenFound = recenter;
      setState(() {
        _locating = true;
        _locationProblem = null;
      });
    }
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _noFix(_NoFix.off);
        if (tapped) await _openPage(Geolocator.openLocationSettings);
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await LocationAsk.request(byItself: !tapped);
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        _noFix(_NoFix.refused);
        // Android asks no more after a second no: only its settings can.
        if (tapped && perm == LocationPermission.deniedForever) {
          await _openPage(Geolocator.openAppSettings);
        }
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
      _streetFrom = here;
      // Also where the live stream starts, now that permission is settled.
      LivePosition.instance.offer(here, accuracy: pos.accuracy);
      // Location is allowed while in use: once, RepLiT's notice for fire
      // alerts with the app closed (v1.12.67).
      unawaited(ClosedAlerts.offerOnce(context));
      LastPlace.remember(here);
      if (recenter) _bringTo(here);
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
    } on PermissionRequestInProgressException {
      // The phone still has an earlier question open. Ask again once it has
      // its answer, rather than call it refused.
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted && _myLoc == null) {
          unawaited(_locateQuietly(recenter: recenter, tapped: tapped));
        }
      });
    } catch (_) {
      // ignore — map stays on its current view
      _noFix(_NoFix.notFound);
    }
  }

  /// The page of the phone's settings where the person can turn it on.
  static Future<void> _openPage(Future<bool> Function() open) async {
    try {
      await open();
    } catch (_) {
      // This phone has no such page.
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
    // In the middle of what the drawer leaves in view (v1.12.62).
    final offset = Offset(0, -_cover.value / 2);
    try {
      final camera = _map.camera;
      if (metresBetween(middleInView(camera, _cover.value), here) < 30 &&
          (camera.zoom - _streetZoom).abs() < 0.5) {
        return;
      }
      unawaited(
        _flight.to(
          _map,
          here,
          _streetZoom,
          offset: offset,
          still: Motion.of(context).reduced,
        ),
      );
    } catch (_) {
      // No camera yet: move.
      _map.move(here, _streetZoom, offset: offset);
    }
  }

  /// No fix to measure from: the sheet says why, unless one arrived some
  /// other way in the meantime (the position stream, [_onMoved]).
  void _noFix(_NoFix why) {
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

  /// The map still owes the person a look at where they are: it goes there
  /// with the first fix, however late, unless they dragged it elsewhere.
  bool _bringWhenFound = false;

  void _onMapEvent(MapEvent event) {
    if (event.source == MapEventSource.dragStart ||
        event.source == MapEventSource.multiFingerGestureStart) {
      _bringWhenFound = false;
    }
  }

  /// The resident moved: every distance on the map is measured again.
  void _onMoved() {
    final here = LivePosition.instance.here.value;
    if (here == null || !mounted) return;
    if (_myLoc == null && _bringWhenFound) _bringTo(here);
    setState(() {
      _myLoc = here;
      _accuracy = LivePosition.instance.accuracy ?? _accuracy;
      _locating = false;
      _locationProblem = null;
      _street ??= LastPlace.streetNear(here);
    });
    LastPlace.remember(here);
    final from = _streetFrom;
    if (from == null || metresBetween(from, here) > 150) {
      _streetFrom = here;
      _streetAt(here).then((street) {
        if (street == null) return;
        LastPlace.remember(here, street: street);
        if (mounted) setState(() => _street = street);
      });
    }
  }

  /// The location card: bring the map to you and keep it with you as you
  /// move, as Google Maps' location button does. Dragging the map lets go.
  void _recenter() {
    if (_myLoc != null) {
      _follow.follow();
    } else {
      _locateQuietly(recenter: true, tapped: true);
    }
  }

  static Future<String?> _streetAt(LatLng p) async =>
      (await PlaceNames.of(p.latitude, p.longitude)).street;

  /// Great-circle metres. Distances are measured on the phone because no
  /// endpoint takes a radius — the server returns the city, the phone measures.
  double? _metresTo(double lat, double lng) {
    final me = _myLoc;
    if (me == null) return null;
    return const Distance().as(LengthUnit.Meter, me, LatLng(lat, lng));
  }

  static String _formatDistance(double metres) => formatDistance(metres);

  /// Every incident on the map, the nearest first (25 Dec 2026: "we need
  /// what's happening (so include all of the incidents on that but with a
  /// proper sort nearest to furthest)"). With no fix nothing can be measured:
  /// they stay in the server's order, the newest first.
  List<({Map<String, dynamic> area, double? metres})> _happening() {
    final all = [
      for (final a in _areas)
        (
          area: a,
          metres: _metresTo(
            (a['centroid_lat'] as num).toDouble(),
            (a['centroid_lng'] as num).toDouble(),
          ),
        ),
    ];
    // Keeps the newest first among those at the same distance.
    if (_myLoc != null) {
      mergeSort(all, compare: (x, y) => x.metres!.compareTo(y.metres!));
    }
    return all;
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
    return AppMap(
      controller: _map,
      center: _start ?? metroManilaCenter,
      zoom: _start == null ? metroManilaZoom : _streetZoom,
      follow: _follow,
      onEvent: _onMapEvent,
      children: [
        MapTiles.layer(light: context.pal.isLight),
        if (_on.contains(kBarangaysLayer) || _on.contains(kRiskLayer))
          BarangayLayer(
            shapes: _shapes(context.pal),
            outlines: _on.contains(kBarangaysLayer),
            risk: _on.contains(kRiskLayer),
            notes: _notes,
          ),
        if (_on.contains(kRiskLayer))
          PolygonLayer(
            polygons: [
              for (final r in _rows(_risk))
                ...MapAreas.riskZone(
                  context.pal,
                  r['area_geojson'],
                  level: r['risk_level'],
                ),
            ],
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
          cover: _cover,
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
      _arrivals.tell(
        _areasLoaded ? [for (final a in _areas) '${a['id']}'] : null,
      );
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
            child: DropIn(
              key: ValueKey(a['id']),
              id: '${a['id']}',
              arrivals: _arrivals,
              child: MapMarker(
                kind: MapMarkerKind.incident,
                label: fireNameOr(a['designation'] as String?, t('Incident')),
                live: _isLive(a['status'] as String?),
                onTap: () => _openArea(a),
              ),
            ),
          ),
        );
      }
    }

    // "You are here" is YouAreHereLayer's: it also shows which way you face.
    return markers;
  }

  // --------------------------------------------------------- top overlay ---
  /// A phone less high than this has no room above the list for the card of an
  /// outdated copy and everything else (v2.0.18).
  static const double _roomForAll = 800;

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
              // The card of an outdated copy takes their place on a short
              // phone, as a saved report does; × brings them back.
              ValueListenableBuilder<bool>(
                valueListenable: UpdateNudge.outdated,
                builder: (context, outdated, _) =>
                    outdated && MediaQuery.sizeOf(context).height < _roomForAll
                    ? const SizedBox.shrink()
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _chips(),
                          const SizedBox(height: 16),
                          _locationCard(),
                        ],
                      ),
              ),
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
  /// With no fix it says so, and a tap asks again or opens the settings.
  Widget _locationCard() {
    final problem = _myLoc == null ? _locationProblem : null;
    final title = problem != null
        ? problem.title
        : _myLoc == null
        ? t('LOCATING YOU')
        : _street ?? t("You're here");
    // While the fix is coming, its shape (v1.12.43), not a place: the map
    // shows where the resident last was, not where they are yet.
    final finding = _myLoc == null && _locating;
    final caption = problem != null
        ? problem.line
        : _myLoc == null
        ? (_start == null
              ? t('Showing Metro Manila until a fix arrives')
              : t('Showing where you last were'))
        : _accuracy == null
        ? t('Location on')
        : t('GPS accurate to {m} m', {'m': _accuracy!.round()});
    return Semantics(
      button: true,
      label: problem != null
          ? '$title. $caption.'
          : t('{title}. {caption}. Tap to center the map on you.', {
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
    // Not sent before somebody says that it is still burning (v2.0.17).
    final old = queued.every((r) => r.mayBeOver) ? queued.first : null;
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
              IconPlate(AppIcons.refresh, tint: context.pal.accent),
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
                      old != null
                          ? t('Written {when}', {
                              'when': whenText(old.queuedAt),
                            })
                          : _queue.offline.value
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
            old != null ? t('Is it still burning?') : savedReportText(),
            style: context.type.detail.copyWith(color: context.pal.label),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: old != null
                    ? _QueueAction(
                        label: t('Yes, send it'),
                        onTap: () =>
                            unawaited(StillBurning.answer(old, burning: true)),
                      )
                    : _QueueAction(
                        label: t('Try now'),
                        busy: _retrying,
                        onTap: _retrying ? null : _retryNow,
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: old != null
                    ? _QueueAction(
                        label: t('No, delete it'),
                        onTap: () =>
                            unawaited(StillBurning.answer(old, burning: false)),
                      )
                    : _QueueAction(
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
  /// Three 66 px list rows and their gaps, under the 12 above them.
  static const double _rowsFloor = 12 + 3 * 66 + 2 * 8;

  /// Whether it is too early to say what is happening, in its order.
  bool get _checking =>
      _loading || (_myLoc == null && _locating && !_orderWaited);

  /// "What's happening": drags down out of the way to just its title, so the
  /// map is clear, and back up — or tap the title to do either.
  Widget _sheet(double clearance) {
    final offline = _isOffline;
    final happening = _happening();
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
          CreditedHandle(credits: MapTiles.credits),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Eyebrow(
                  offline ? t('Saved on this phone') : t("What's happening"),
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
              Eyebrow(
                offline
                    ? t('Offline')
                    : _checking || _myLoc != null
                    ? t('Nearest first')
                    : t('Newest first'),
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
      body: offline
          ? _sheetRows(_offlineRows())
          : _sheetRows(
              _incidentRows(happening),
              ids: _checking || !_areasLoaded
                  ? null
                  : [for (final e in happening) '${e.area['id']}'],
            ),
    );
  }

  /// Three rows stand whole under the title (Figma 436:4318). What is more
  /// than that scrolls, so that the map keeps its room.
  Widget _sheetRows(List<Widget> rows, {List<Object>? ids}) {
    final screen = MediaQuery.sizeOf(context).height;
    // Figma CIT-04: the sheet keeps three rows' height while loading, empty
    // or failed, so nothing jumps when the list arrives. Short phones keep
    // the map instead.
    final floor = screen >= 700 ? _rowsFloor : 0.0;
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: floor,
        maxHeight: math.max(floor, screen * 0.34),
      ),
      child: ScrollFade(
        surface: MapGlass.strong(context),
        child: GlideRows(
          ids: ids,
          child: ListView(
            key: const ValueKey('incident-list'),
            // The sheet's own: pulled down from its top it folds the sheet.
            primary: true,
            shrinkWrap: true,
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.only(top: 12),
            addRepaintBoundaries: false,
            children: [
              for (final (i, row) in rows.indexed) ...[
                if (i > 0) const SizedBox(height: 8),
                row,
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// What is happening, once the server has answered and the phone has said
  /// where it is, or cannot soon ([_orderWait]).
  List<Widget> _incidentRows(
    List<({Map<String, dynamic> area, double? metres})> incidents,
  ) {
    if (_checking) {
      return [
        // Figma CIT-04 Loading: three List-row skeletons, shimmering, and no
        // words on screen (v1.12.43: "create a skeleton loading on that map
        // screen"). A screen reader still hears that the map is checking.
        SkeletonList(
          label: t('Checking what is happening…'),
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
    final located = _myLoc != null;
    final problem = _locationProblem;
    // Which shelter is the nearest takes a fix as well.
    final shelter = located ? _nearestOpenShelter() : null;
    return [
      if (!located && problem != null) _sheetNote(problem.why),
      // Figma CIT-04 Empty.
      if (incidents.isEmpty)
        EmptyState(
          card: true,
          title: t('No incidents right now'),
          body: t('Reports appear here as soon as they come in.'),
        ),
      for (final e in incidents) _areaRow(e.area, e.metres),
      // The nearest open shelter takes a free row of the three.
      if (shelter != null && incidents.length < 3) _shelterRow(shelter),
    ];
  }

  Widget _sheetNote(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(text, style: context.type.bodySm),
  );

  Widget _areaRow(Map<String, dynamic> a, double? metres) {
    final reported = a['status'] == 'reported';
    final at = DateTime.tryParse('${a['reported_at']}');
    final reports = (a['report_count'] as num?)?.toInt() ?? 0;
    return GlideRow(
      id: '${a['id']}',
      child: MapRow(
        key: ValueKey(a['id']),
        tint: context.pal.accent,
        icon: MapMarkerKind.incident.glyph,
        title: fireNameOr(a['designation'] as String?, t('Incident')),
        // What the list is sorted by, then how old it is.
        line: metres == null
            ? (at == null ? '' : tAgo(at))
            : at == null
            ? distanceAway(metres)
            : t('{distance} away · {ago}', {
                'distance': formatDistance(metres),
                'ago': tAgo(at),
              }),
        signal: AreaSignal(
          status: reported ? t('Reported') : t('Live'),
          reports: reports,
          band: a['confidence_band'] as String?,
        ),
        alarm: AlarmStatus.of(a),
        onTap: () => _openArea(a),
      ),
    );
  }

  Widget _shelterRow(Map<String, dynamic> s) {
    final capacity = (s['capacity'] as num?)?.toInt();
    final name = (s['name'] as String?) ?? t('Evacuation site');
    final city = (s['city'] as String?)?.trim() ?? '';
    final kind = MapMarkerKind.ofShelter(s);
    return GlideRow(
      id: 'shelter',
      child: MapRow(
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
      ),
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
                IconPlate(kind.glyph, tint: accent),
                const SizedBox(width: 12),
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
    final saved = savedAt;
    return StandingNote(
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
      key: const ValueKey('map-offline-note'),
      icon: AppIcons.cloudOff,
    );
  }
}
