import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../../location/last_place.dart';
import '../../location/live_position.dart';
import '../../models/area_view.dart';
import '../../models/water_source.dart';
import '../../theme.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/barangay_layer.dart';
import '../../widgets/coordinator_kit.dart';
import '../../widgets/fire_ripple.dart';
import '../../widgets/design.dart';
import '../../widgets/map_cards.dart';
import '../../widgets/map_glass.dart';
import '../../widgets/map_marker.dart';
import '../../widgets/map_layers.dart';
import '../../widgets/map_layers_sheet.dart';
import '../../widgets/map_tiles.dart';
import '../../widgets/ops_layers.dart';
import '../../widgets/sheet_grip.dart';
import '../../widgets/shelter_sheet.dart';
import '../../widgets/water_source_sheet.dart';
import '../../widgets/you_are_here.dart';
import '../../widgets/skeleton.dart' show ListLoadError;
import '../responder/responder_status.dart';
import 'add_water_screen.dart';
import 'area_decision_screen.dart';
import 'coordinator_feed.dart';
import 'coordinator_shell.dart';
import 'water_resources.dart';
import '../../i18n/i18n.dart';
import '../../widgets/map_layer_gate.dart';
import '../../widgets/toast.dart';

/// The Map tab (06 · COO-08): every live Area the team can see, over the
/// layers a coordinator plans with — hydrants, shelters, water, risk zones,
/// stations — and a sheet listing the incidents running now.
///
/// With a water layer on, the sheet also lists the water within 1 km
/// ([WaterResources]); with Fires off it lists only that (COO-19). A water
/// source opens its sheet when tapped (v1.12.55): directions for everyone,
/// and for Fire Volunteer and BFP coordinators its status, edits and
/// switching it off. They also add one.
class MapTab extends StatefulWidget {
  const MapTab({super.key, required this.feed, required this.shell});

  final CoordinatorFeed feed;
  final CoordinatorShellState shell;

  @override
  State<MapTab> createState() => _MapTabState();
}

/// The sheet's sizes, shared by the sheet and its frozen grip. It opens with
/// room for three incidents.
const double _sheetMin = 0.16;
const double _sheetStart = 0.45;
const double _sheetMax = 0.8;

class _MapTabState extends State<MapTab> {
  late final MapFollow _follow = MapFollow()..makeRoom = _makeRoom;
  final ValueNotifier<double> _cover = ValueNotifier(0);

  /// Center (v1.12.62): a drawer pulled up over most of the map comes back
  /// to where it opens first, so there is room to show where you are.
  void _makeRoom() {
    if (_sheetSize.isAttached && _sheetSize.size > 0.6) {
      _sheetSize.animateTo(
        _sheetStart,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    }
  }

  final MapController _mapController = MapController();

  /// What this coordinator may do with water (backend v1.12.43).
  late final WaterPowers _powers = WaterPowers.of(widget.feed.me);

  /// The sheet, so its frozen grip can drag it.
  final DraggableScrollableController _sheetSize =
      DraggableScrollableController();

  /// The staff layers in the design's chip order: Areas, then what a crew
  /// fights a fire with, then the rest.
  late final List<OpsLayer> _layers = [
    for (final key in _order)
      ...opsLayers(widget.feed.api).where((l) => l.key == key),
  ];

  static const _order = [
    'incidents',
    'hydrants',
    'evac',
    'water',
    'cisterns',
    'risk',
    kFireRiskLayer,
    kBarangaysLayer,
    'fire',
    'police',
  ];

  /// The chip's word: short, as over a map it must be.
  static String _chipLabel(OpsLayer layer) => switch (layer.key) {
    'incidents' => t('Fires'),
    'hydrants' => t('Hydrants'),
    'evac' => t('Shelters'),
    'water' => t('Water'),
    'risk' => t('Risk zones'),
    kFireRiskLayer => t('High fire risk'),
    kBarangaysLayer => t('Barangays'),
    'fire' => t('Fire stations'),
    'police' => t('Police'),
    _ => t(layer.label),
  };
  final Set<String> _on = {'incidents', 'hydrants', 'evac', kFireRiskLayer};

  /// The barangay layer's polygons (v1.12.57), read once either chip is on.
  List<Map<String, dynamic>> _barangayRows = const [];
  BarangayShapes _barangayShapes = BarangayShapes.empty;
  Brightness? _barangayShade;
  bool _barangaysAsked = false;

  Future<void> _loadBarangays() async {
    if (_barangaysAsked) return;
    _barangaysAsked = true;
    try {
      final rows = (await widget.feed.api.getBarangays())
          .cast<Map<String, dynamic>>();
      if (mounted) setState(() => _barangayRows = rows);
    } catch (_) {
      _barangaysAsked = false; // try again when a chip is next turned on
    }
  }

  BarangayShapes _shapes(AppPalette pal) {
    final shade = pal.isLight ? Brightness.light : Brightness.dark;
    if (_barangayShade != shade ||
        (_barangayShapes.outlines.isEmpty && _barangayRows.isNotEmpty)) {
      _barangayShade = shade;
      _barangayShapes = BarangayShapes.from(_barangayRows, pal);
    }
    return _barangayShapes;
  }

  final Map<String, List<OpsPoint>> _cache = {};

  /// Layers that did not load, for the list that would show them.
  final Set<String> _failed = {};

  /// The middle of the map, where the water's kilometre is measured from on
  /// a phone that does not know where it is.
  late final ValueNotifier<LatLng> _centre = ValueNotifier(
    LastPlace.start ?? metroManilaCenter,
  );

  void _onMapEvent(MapEvent event) {
    _follow.onMapEvent(event);
    if (event is MapEventMoveEnd || event is MapEventFlingAnimationEnd) {
      _centre.value = _inView;
    }
  }

  /// The point in the middle of the map left in view over the sheet.
  LatLng get _inView => middleInView(_mapController.camera, _cover.value);

  /// Where the map opens is put there too, clear of the sheet.
  void _onMapReady() => openInView(
    _mapController,
    _mapController.camera.nonRotatedSize.height * _sheetStart,
  );

  @override
  void initState() {
    super.initState();
    for (final l in _layers) {
      if (_on.contains(l.key)) _fetch(l);
    }
    unawaited(_loadBarangays());
  }

  @override
  void dispose() {
    _follow.dispose();
    _cover.dispose();
    _centre.dispose();
    _mapController.dispose();
    _sheetSize.dispose();
    super.dispose();
  }

  Future<void> _fetch(OpsLayer layer) async {
    final load = layer.load;
    if (load == null || _cache.containsKey(layer.key)) return;
    _failed.remove(layer.key);
    try {
      final points = await load();
      if (mounted) setState(() => _cache[layer.key] = points);
    } catch (_) {
      if (mounted) {
        setState(() => _failed.add(layer.key));
        ScaffoldMessenger.of(context).toast(
          t('Could not load {label}.', {'label': t(layer.label).toLowerCase()}),
          ToastTone.error,
        );
      }
    }
  }

  void _toggle(OpsLayer layer) {
    setState(() {
      if (!_on.remove(layer.key)) _on.add(layer.key);
    });
    if (_on.contains(layer.key)) _fetch(layer);
    if (_on.contains(kFireRiskLayer) || _on.contains(kBarangaysLayer)) {
      unawaited(_loadBarangays());
    }
  }

  /// A water source's or shelter's sheet, on a tap (v1.12.55, v1.12.56);
  /// risk zones and stations open nothing.
  VoidCallback? _tapFor(OpsLayer layer, OpsPoint p) {
    final kind = WaterKind.ofLayer(layer.key);
    final row = p.row;
    if (layer.key == 'evac' && row != null) {
      return () => openStaffShelter(context, row);
    }
    final source = kind == null || row == null
        ? null
        : WaterSource.from(kind, row);
    if (source == null) return null;
    return () => _openWater(layer, source);
  }

  Future<void> _openWater(OpsLayer layer, WaterSource source) async {
    final changed = await openWaterSource(
      context,
      source: source,
      powers: _powers,
      api: widget.feed.api,
    );
    if (changed) await _reload(layer);
  }

  /// Reads a layer again, keeping what is drawn until the new points come:
  /// a status just saved shows at once.
  Future<void> _reload(OpsLayer layer) async {
    final load = layer.load;
    if (load == null) return;
    try {
      final points = await load();
      if (mounted) setState(() => _cache[layer.key] = points);
    } catch (_) {
      // What was drawn stays.
    }
  }

  /// The water layers that are on.
  List<OpsLayer> get _waterOn => [
    for (final l in _layers)
      if (WaterKind.ofLayer(l.key) != null && _on.contains(l.key)) l,
  ];

  /// What the given layers hold.
  List<WaterSource> _sourcesOf(Iterable<OpsLayer> layers) => [
    for (final l in layers)
      if (WaterKind.ofLayer(l.key) case final kind?)
        for (final p in _cache[l.key] ?? const <OpsPoint>[])
          if (p.row case final row?) ?WaterSource.from(kind, row),
  ];

  Future<void> _addWater() async {
    await addWaterSource(
      context,
      api: widget.feed.api,
      agency: responderAgencyLabel(widget.feed.agency),
      start: _inView,
      existing: _sourcesOf(_layers),
    );
  }

  Future<void> _open(AreaView a) async {
    if (a.live) {
      widget.shell.showLive(a.id);
      return;
    }
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AreaDecisionScreen(
          areaId: a.id,
          me: widget.feed.me,
          api: widget.feed.api,
          onLive: widget.shell.showLive,
        ),
      ),
    );
    await widget.feed.load();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.feed,
      builder: (context, _) {
        final areas = widget.feed.areas;
        return Stack(
          children: [
            Positioned.fill(child: _map(areas)),
            const MapVeil(),
            SafeArea(
              bottom: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 8),
                  SizedBox(height: 44, child: _chips()),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                    child: _teamCard(areas),
                  ),
                ],
              ),
            ),
            DraggableScrollableSheet(
              controller: _sheetSize,
              initialChildSize: _sheetStart,
              minChildSize: _sheetMin,
              maxChildSize: _sheetMax,
              builder: (context, scroll) =>
                  MapCover(cover: _cover, child: _sheet(areas, scroll)),
            ),
          ],
        );
      },
    );
  }

  Widget _map(List<AreaView> areas) {
    final pal = context.pal;
    // The layers' points, drawn from street level in (v1.12.50).
    final layerMarkers = <Marker>[
      for (final layer in _layers)
        if (layer.key != 'incidents' && _on.contains(layer.key))
          for (final p in _cache[layer.key] ?? const <OpsPoint>[])
            opsMarker(pal, layer, p, onTap: _tapFor(layer, p)),
    ];
    final markers = <Marker>[
      if (_on.contains('incidents'))
        for (final a in areas)
          if (a.centre != null)
            Marker(
              point: a.centre!,
              width: MapMarker.target,
              height: MapMarker.target,
              child: MapMarker(
                kind: MapMarkerKind.incident,
                label: a.name,
                live: a.live,
                onTap: () => _open(a),
              ),
            ),
    ];
    final start = LastPlace.start;
    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: start ?? metroManilaCenter,
        initialZoom: start == null ? metroManilaZoom : 14,
        backgroundColor: context.pal.background,
        interactionOptions: kMapGestures,
        onMapReady: _onMapReady,
        onMapEvent: _onMapEvent,
      ),
      children: [
        MapTiles.layer(light: pal.isLight),
        // Risk zones in red, as on the resident's map; the marker is the
        // zone's handle.
        if (_on.contains('risk'))
          PolygonLayer(
            polygons: [
              for (final p in _cache['risk'] ?? const <OpsPoint>[])
                ...MapAreas.riskZone(pal, p.area),
            ],
          ),
        if (_on.contains('incidents'))
          CircleLayer(
            circles: [
              for (final a in areas)
                if (a.centre != null)
                  MapAreas.incidentRadius(
                    pal,
                    a.centre!,
                    metres: kAreaRadiusMetres,
                  ),
            ],
          ),
        if (_on.contains('incidents'))
          FireRipple(centres: [for (final a in areas) ?a.centre]),
        if (_on.contains(kBarangaysLayer) || _on.contains(kFireRiskLayer))
          BarangayLayer(
            shapes: _shapes(pal),
            outlines: _on.contains(kBarangaysLayer),
            risk: _on.contains(kFireRiskLayer),
          ),
        ZoomGatedMarkers(markers: layerMarkers),
        MarkerLayer(rotate: true, markers: markers),
        YouAreHereLayer(follow: _follow, cover: _cover),
        MapLocationButtons(
          follow: _follow,
          alignment: Alignment.topRight,
          // Under the chips and the place card.
          padding: EdgeInsets.only(
            top:
                MediaQuery.paddingOf(context).top +
                64 +
                MapPlaceCard.heightOf(context) +
                10,
            right: 24,
          ),
          above: [
            MapLayersButton(
              layers: [
                for (final l in _layers)
                  (
                    key: l.key,
                    label: _chipLabel(l),
                    glyph: l.kind?.glyph ?? AppIcons.fireTruck,
                  ),
              ],
              isOn: _on.contains,
              onToggle: (key) =>
                  _toggle(_layers.firstWhere((l) => l.key == key)),
            ),
          ],
        ),
        MapTiles.attribution(),
      ],
    );
  }

  Widget _chips() {
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      itemCount: _layers.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (_, i) {
        final layer = _layers[i];
        return MapLayerChip(
          label: _chipLabel(layer),
          tone: layer.colour(context.pal),
          on: _on.contains(layer.key),
          onTap: () => _toggle(layer),
        );
      },
    );
  }

  Widget _teamCard(List<AreaView> areas) {
    final me = widget.feed.me;
    final team = (me['organization_name'] as String?)?.trim();
    final live = areas.where((a) => a.live).length;
    return Align(
      alignment: Alignment.centerLeft,
      child: MapPlaceCard(
        icon: AppIcons.locationOn,
        title: team == null || team.isEmpty
            ? responderAgencyLabel(widget.feed.agency)
            : team,
        // The sheet says when nothing is running.
        line: live == 0
            ? t('Monitoring Metro Manila')
            : t('Monitoring Metro Manila · {value}', {
                'value': t('{live} on the ground', {'live': live}),
              }),
      ),
    );
  }

  Widget _sheet(List<AreaView> areas, ScrollController scroll) {
    final pal = context.pal;
    final water = _waterOn;
    final fires = _on.contains('incidents') || water.isEmpty;
    final body = DecoratedBox(
      decoration: BoxDecoration(
        color: MapGlass.strong(context),
        border: Border(top: BorderSide(color: pal.line)),
      ),
      // The grip is frozen above the list: the rows scroll under it.
      child: Column(
        children: [
          SheetGrip(
            sheet: _sheetSize,
            minSize: _sheetMin,
            maxSize: _sheetMax,
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 14),
          ),
          Expanded(
            child: ListView(
              controller: scroll,
              padding: EdgeInsets.fromLTRB(
                24,
                0,
                24,
                MediaQuery.paddingOf(context).bottom + 24,
              ),
              children: [
                if (fires) ..._incidents(areas),
                if (fires && water.isNotEmpty) const SizedBox(height: 24),
                if (water.isNotEmpty) _water(water),
              ],
            ),
          ),
        ],
      ),
    );
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(AppRadius.sheet),
      ),
      child: MapGlass.blurs(context)
          ? BackdropFilter(filter: MapGlass.blur, child: body)
          : body,
    );
  }

  List<Widget> _incidents(List<AreaView> areas) {
    final feed = widget.feed;
    final running = areas.length;
    return [
      SectionHeader(
        t('Live incidents'),
        meta: !feed.loaded
            ? null
            : running == 1
            ? t('1 running now')
            : t('{running} running now', {'running': running}),
      ),
      const SizedBox(height: 14),
      if (!feed.loaded && feed.error != null)
        ListLoadError(onRetry: feed.load)
      else if (areas.isEmpty)
        Text(
          feed.loaded
              ? t('Nothing is running. New incidents appear here and on the map.')
              : t('Loading…'),
          style: context.type.bodySm,
        ),
      for (final (i, a) in areas.indexed) ...[
        if (i > 0) const SizedBox(height: 8),
        AreaPlace(
          area: a,
          builder: (context, place) => MapRow(
            tint: context.pal.accent,
            icon: MapMarkerKind.incident.glyph,
            title: a.name,
            line: [
              place.place?.split(',').first ??
                  place.street ??
                  placeLine(a, place),
              if (a.requested.isNotEmpty) askedFor(a.requested),
            ].join(' · '),
            alarm: a.alarm,
            signal: AreaSignal(
              status: LifecycleChip.word(a.status),
              band: a.band,
              reports: a.reports,
            ),
            onTap: () => _open(a),
          ),
        ),
      ],
    ];
  }

  Widget _water(List<OpsLayer> layers) {
    final here = LivePosition.instance.here;
    return ListenableBuilder(
      listenable: Listenable.merge([here, _centre]),
      builder: (context, _) => WaterResources(
        sources: layers.every((l) => _cache.containsKey(l.key))
            ? _sourcesOf(layers)
            : null,
        failed: layers.any((l) => _failed.contains(l.key)),
        from: here.value ?? _centre.value,
        onRetry: () => Future.wait(layers.map(_fetch)),
        onOpen: (source) => _openWater(
          layers.firstWhere((l) => l.key == source.kind.layerKey),
          source,
        ),
        onAdd: _powers.propose ? _addWater : null,
      ),
    );
  }
}
