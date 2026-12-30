import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../../location/last_place.dart';
import '../../location/live_position.dart';
import '../../location/responder_tracker.dart';
import '../../models/area_view.dart';
import '../../models/water_source.dart';
import '../../theme.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/app_map.dart';
import '../../widgets/barangay_layer.dart';
import '../../widgets/coordinator_kit.dart';
import '../../widgets/fire_ripple.dart';
import '../../widgets/design.dart';
import '../../widgets/glide_rows.dart';
import '../../widgets/map_cards.dart';
import '../../widgets/map_glass.dart';
import '../../widgets/map_marker.dart';
import '../../widgets/map_layers.dart';
import '../../widgets/map_layers_sheet.dart';
import '../../widgets/map_notes.dart';
import '../../widgets/map_tiles.dart';
import '../../widgets/new_fire_card.dart';
import '../../widgets/ops_layers.dart';
import '../../widgets/place_sheet.dart';
import '../../widgets/sheet_grip.dart';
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
/// stations — and a sheet listing the incidents running now, those of other
/// cities last (v2.0.13).
///
/// With a water layer on, the sheet also lists the water within 1 km
/// ([WaterResources]); with Fires off it lists only that (COO-19). A water
/// source opens its sheet when tapped (v1.12.55): directions for everyone,
/// and for Fire Volunteer and BFP coordinators a check, edits and switching it
/// off. They also add one. Shelters, stations and hospitals open theirs.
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
  final MapNotes _notes = MapNotes();

  /// Center (v1.12.62): a drawer pulled up over most of the map comes back
  /// to where it opens first, so there is room to show where you are.
  double? _makeRoom() {
    if (!_sheetSize.isAttached || _sheetSize.size <= 0.6) return null;
    final lower = _sheetSize.sizeToPixels(_sheetSize.size - _sheetStart);
    _sheetSize.animateTo(
      _sheetStart,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
    return _cover.value - lower;
  }

  final MapController _mapController = MapController();

  /// Which incidents are new: they drop in on the map (v2.0.9).
  final Arrivals _arrivals = Arrivals();

  /// The one on the new-fire card.
  String? _newFire;

  /// What this coordinator may do with water (backend v1.12.43).
  late final WaterPowers _powers = WaterPowers.of(widget.feed.me);

  /// The sheet, so its frozen grip can drag it.
  final DraggableScrollableController _sheetSize =
      DraggableScrollableController();

  late final List<OpsLayer> _layers = opsLayers(widget.feed.api);

  /// The layers in view; Risk zones only from its chip, as on the citizen's
  /// map (v2.0.11).
  final Set<String> _on = {'incidents', 'hydrants', 'evac'};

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
  }

  @override
  void dispose() {
    _follow.dispose();
    _cover.dispose();
    _notes.dispose();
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
    if (_on.contains(kRiskLayer) || _on.contains(kBarangaysLayer)) {
      unawaited(_loadBarangays());
    }
  }

  /// What a tap opens: a water source's, shelter's, station's or hospital's
  /// sheet; nothing for a risk zone.
  VoidCallback? _tapFor(OpsLayer layer, OpsPoint p) {
    final row = p.row;
    if (row == null || layer.key == kRiskLayer) return null;
    final source = layer.sourceOf(p);
    return source == null
        ? () => openPlace(context, layer.kindOf(p), row)
        : () => _openWater(layer, source);
  }

  Future<void> _openWater(OpsLayer layer, WaterSource source) async {
    final checked = await openWaterSource(
      context,
      source: source,
      powers: _powers,
      api: widget.feed.api,
    );
    if (checked == null || !mounted) return;
    // What the check found shows at once.
    setState(() {
      _cache[layer.key] = [
        for (final p in _cache[layer.key] ?? const <OpsPoint>[])
          p.row?['id'] == source.id
              ? OpsPoint(p.point, name: p.name, row: checked)
              : p,
      ];
    });
  }

  /// The water layers that are on.
  List<OpsLayer> get _waterOn => [
    for (final l in _layers)
      if (WaterKind.ofLayer(l.key) != null && _on.contains(l.key)) l,
  ];

  /// What the given layers hold.
  List<WaterSource> _sourcesOf(Iterable<OpsLayer> layers) => [
    for (final l in layers)
      for (final p in _cache[l.key] ?? const <OpsPoint>[]) ?l.sourceOf(p),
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
                  // Clear of the map's buttons on the right.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 86, 0),
                    child: MapNotesView(_notes),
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
            NewFireLayer(
              areas: widget.feed.loaded ? areas : null,
              onRun: ResponderTracker.instance.isSharing,
              api: widget.feed.api,
              map: _mapController,
              follow: _follow,
              cover: _cover,
              actionFor: (a) => a.toDecide ? t('Decide') : t('Open'),
              onOpen: _open,
              onShown: (id) => setState(() => _newFire = id),
            ),
          ],
        );
      },
    );
  }

  Widget _map(List<AreaView> areas) {
    final pal = context.pal;
    _arrivals.tell(widget.feed.loaded ? [for (final a in areas) a.id] : null);
    // The layers' points, drawn from street level in (v1.12.50).
    final places = [
      for (final layer in _layers)
        if (_on.contains(layer.key))
          for (final p in _cache[layer.key] ?? const <OpsPoint>[])
            opsMarker(layer, p, onTap: _tapFor(layer, p)),
    ];
    // The one on the new-fire card is there with the fires switched off, too.
    final shown = [
      for (final a in areas)
        if (_on.contains('incidents') || a.id == _newFire) a,
    ];
    final markers = <Marker>[
      for (final a in shown)
        if (a.centre != null)
          Marker(
            point: a.centre!,
            width: MapMarker.target,
            height: MapMarker.target,
            child: DropIn(
              key: ValueKey(a.id),
              id: a.id,
              arrivals: _arrivals,
              child: MapMarker(
                kind: MapMarkerKind.incident,
                label: a.name,
                live: a.live,
                selected: a.id == _newFire,
                onTap: () => _open(a),
              ),
            ),
          ),
    ];
    final start = LastPlace.start;
    return AppMap(
      controller: _mapController,
      center: start ?? metroManilaCenter,
      zoom: start == null ? metroManilaZoom : 14,
      follow: _follow,
      onEvent: _onMapEvent,
      onReady: _onMapReady,
      children: [
        MapTiles.layer(light: pal.isLight),
        // Under the fires, as on the citizen's map.
        if (_on.contains(kBarangaysLayer) || _on.contains(kRiskLayer))
          BarangayLayer(
            shapes: _shapes(pal),
            outlines: _on.contains(kBarangaysLayer),
            risk: _on.contains(kRiskLayer),
            notes: _notes,
          ),
        // A zone an Admin drew; the marker is its handle.
        if (_on.contains(kRiskLayer))
          PolygonLayer(
            polygons: [
              for (final p in _cache[kRiskLayer] ?? const <OpsPoint>[])
                ...MapAreas.riskZone(pal, p.area, level: p.row?['risk_level']),
            ],
          ),
        if (shown.isNotEmpty)
          CircleLayer(
            circles: [
              for (final a in shown)
                if (a.centre != null)
                  MapAreas.incidentRadius(
                    pal,
                    a.centre!,
                    metres: kAreaRadiusMetres,
                  ),
            ],
          ),
        if (shown.isNotEmpty)
          FireRipple(centres: [for (final a in shown) ?a.centre]),
        ZoomGatedMarkers(places: places, notes: _notes),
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
                MapPlaceCard.heightOf(context, _team) +
                10,
            right: 24,
          ),
          above: [
            MapLayersButton(
              layers: [
                for (final l in _layers)
                  (key: l.key, label: t(l.label), glyph: l.kind.glyph),
              ],
              isOn: _on.contains,
              onToggle: (key) =>
                  _toggle(_layers.firstWhere((l) => l.key == key)),
            ),
          ],
        ),
        MapTiles.attribution(fireRisk: _on.contains(kRiskLayer)),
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
          label: t(layer.label),
          tone: layer.kind.tone(context.pal),
          on: _on.contains(layer.key),
          onTap: () => _toggle(layer),
        );
      },
    );
  }

  String get _team {
    final team = (widget.feed.me['organization_name'] as String?)?.trim();
    return team == null || team.isEmpty
        ? responderAgencyLabel(widget.feed.agency)
        : team;
  }

  Widget _teamCard(List<AreaView> areas) {
    final live = areas.where((a) => a.live).length;
    return Align(
      alignment: Alignment.centerLeft,
      child: MapPlaceCard(
        icon: AppIcons.locationOn,
        title: _team,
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
            child: GlideRows(
              ids: widget.feed.loaded ? [for (final a in areas) a.id] : null,
              child: ListView(
                controller: scroll,
                padding: EdgeInsets.fromLTRB(
                  24,
                  0,
                  24,
                  MediaQuery.paddingOf(context).bottom + 24,
                ),
                addRepaintBoundaries: false,
                children: [
                  if (fires) ..._incidents(areas),
                  if (fires && water.isNotEmpty) const SizedBox(height: 24),
                  if (water.isNotEmpty)
                    GlideRow(id: 'water', child: _water(water)),
                ],
              ),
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
          feed.loaded ? t('New incidents show here.') : t('Loading…'),
          style: context.type.bodySm,
        ),
      for (final (i, a) in areas.indexed) ...[
        if (i > 0) const SizedBox(height: 8),
        GlideRow(
          id: a.id,
          child: AreaPlace(
            area: a,
            builder: (context, place) => MapRow(
              tint: context.pal.accent,
              icon: MapMarkerKind.incident.glyph,
              title: a.name,
              line: [
                if (a.elsewhere) a.inCity,
                if (!a.namesItsPlace)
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
