import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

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
import '../../widgets/glide_rows.dart';
import '../../widgets/map_cards.dart';
import '../../widgets/map_glass.dart';
import '../../widgets/map_layers.dart';
import '../../widgets/map_marker.dart';
import '../../widgets/map_notes.dart';
import '../../widgets/map_tiles.dart';
import '../../widgets/new_fire_card.dart';
import '../../widgets/ops_layers.dart';
import '../../widgets/place_sheet.dart';
import '../../widgets/report_fire_button.dart' show openStaffReport;
import '../../widgets/sheet_grip.dart';
import '../../widgets/water_source_sheet.dart';
import '../../widgets/you_are_here.dart';
import 'responder_feed.dart';
import 'responder_incident_screen.dart';
import 'responder_shell.dart';
import '../../i18n/i18n.dart';
import '../../widgets/map_layer_gate.dart';
import '../../widgets/toast.dart';

/// The field map (REPLIT (MAIN) 07 · R11): every live Area the agency sees,
/// over what a crew fights a fire with — hydrants, shelters, water, cisterns
/// — and the risk zones and stations, in the same legend as every other map
/// ([MapLayerChip], [MapAreas]). The unit card says whether this phone's
/// location is going out; the sheet lists what is within 500 m.
///
/// A water source, on the map or in the list, opens its sheet (v1.12.55):
/// directions, and for Fire Volunteer and BFP responders a check of a hydrant
/// or cistern. Shelters, stations and hospitals open theirs.
class FieldMapTab extends StatefulWidget {
  const FieldMapTab({super.key, required this.feed, required this.shell});

  final ResponderFeed feed;
  final ResponderShellState shell;

  /// How far "Around you" looks.
  static const double aroundMetres = 500;

  @override
  State<FieldMapTab> createState() => _FieldMapTabState();
}

/// The "Around you" sheet's sizes, shared by the sheet and its frozen grip.
// With Figma RES-11's "Report a fire" tab on top: the sheet opens with
// "Around you" where Figma draws it (two rows above the nav bar), and at its
// smallest still shows the grip and header above the bar.
const double _sheetMin = 0.21;
const double _sheetStart = 0.45;
const double _sheetMax = 0.75;

/// Figma RES-11's "Report a fire" (Secondary, 54 px) rides on the sheet's
/// top edge: its lower 12 px sit under the sheet.
const double _reportTab = 54;
const double _reportTabTuck = 12;

/// A place on the map and how far it is from this phone.
typedef _Near = ({OpsLayer layer, OpsPoint point, double metres});

class _FieldMapTabState extends State<FieldMapTab> {
  final MapController _mapController = MapController();

  /// Which incidents are new: they drop in on the map (v2.0.9).
  final Arrivals _arrivals = Arrivals();

  /// The one on the new-fire card.
  String? _newFire;

  /// On the way to a fire or at one: nothing takes the map from them.
  bool get _onRun {
    final feed = widget.feed;
    final run = feed.runId;
    return feed.tracker.isSharing ||
        run != null && (feed.byId(run)?.live ?? false);
  }

  late final MapFollow _follow = MapFollow()..makeRoom = _makeRoom;
  final ValueNotifier<double> _cover = ValueNotifier(0);
  final MapNotes _notes = MapNotes();

  /// Center (v1.12.62): a drawer pulled up over most of the map comes back
  /// to where it opens first, so there is room to show where you are.
  double? _makeRoom() {
    if (!_sheetSize.isAttached || _sheetSize.size <= 0.65) return null;
    final lower = _sheetSize.sizeToPixels(_sheetSize.size - _sheetStart);
    _sheetSize.animateTo(
      _sheetStart,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
    return _cover.value - lower;
  }

  /// The "Around you" sheet, so its frozen grip can drag it.
  final DraggableScrollableController _sheetSize =
      DraggableScrollableController();
  final LivePosition _position = LivePosition.instance;

  /// What this responder may do with water (backend v1.12.43).
  late final WaterPowers _powers = WaterPowers.of(widget.feed.me);

  late final List<OpsLayer> _layers = opsLayers(widget.feed.api);

  /// The layers whose points are listed under "Around you".
  static const _resources = {'hydrants', 'evac', 'water', 'cisterns'};

  /// What one point is, in a row.
  static String _noun(String key) => switch (key) {
    'hydrants' => t('Fire hydrant'),
    'evac' => t('Evacuation site'),
    'water' => t('Body of water'),
    'cisterns' => t('Underground cistern'),
    _ => t('Place'),
  };

  final Set<String> _on = {'incidents', 'hydrants', 'evac', kRiskLayer};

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

  @override
  void initState() {
    super.initState();
    _position.acquire();
    _position.here.addListener(_moved);
    for (final l in _layers) {
      if (_on.contains(l.key)) _fetch(l);
    }
    unawaited(_loadBarangays());
  }

  @override
  void dispose() {
    _position.here.removeListener(_moved);
    _position.release();
    _follow.dispose();
    _cover.dispose();
    _notes.dispose();
    _mapController.dispose();
    _sheetSize.dispose();
    super.dispose();
  }

  void _moved() {
    if (mounted) setState(() {});
  }

  Future<void> _fetch(OpsLayer layer) async {
    final load = layer.load;
    if (load == null || _cache.containsKey(layer.key)) return;
    try {
      final points = await load();
      if (mounted) setState(() => _cache[layer.key] = points);
    } catch (_) {
      if (mounted) {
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

  Future<void> _open(AreaView a) async {
    if (a.id == widget.feed.runId) {
      widget.shell.show(ResponderTab.run);
      return;
    }
    final feed = widget.feed;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ResponderIncidentScreen(
          incidentId: a.id,
          myId: feed.myId,
          agency: feed.agency,
          orgId: feed.orgId,
          unit: feed.unit,
          api: feed.api,
          tracker: feed.tracker,
        ),
      ),
    );
    await feed.load();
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
                    child: _unitCard(),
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
                  MapCover(cover: _cover, child: _sheet(scroll)),
            ),
            NewFireLayer(
              areas: widget.feed.loaded ? areas : null,
              onRun: _onRun,
              api: widget.feed.api,
              map: _mapController,
              follow: _follow,
              cover: _cover,
              actionFor: (_) => t('Review'),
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
      // The Areas last, so they sit on top.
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
                selected: a.id == widget.feed.runId || a.id == _newFire,
                onTap: () => _open(a),
              ),
            ),
          ),
    ];
    final start = LastPlace.start;
    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: start ?? metroManilaCenter,
        initialZoom: start == null ? metroManilaZoom : 14,
        backgroundColor: pal.background,
        interactionOptions: kMapGestures,
        // Clear of the sheet from the start (Figma RES-11).
        onMapReady: () => openInView(
          _mapController,
          _mapController.camera.nonRotatedSize.height * _sheetStart,
        ),
        onMapEvent: _follow.onMapEvent,
      ),
      children: [
        MapTiles.layer(light: pal.isLight),
        if (_on.contains(kBarangaysLayer) || _on.contains(kRiskLayer))
          BarangayLayer(
            shapes: _shapes(pal),
            outlines: _on.contains(kBarangaysLayer),
            risk: _on.contains(kRiskLayer),
            notes: _notes,
          ),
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
          // Under the chips and the unit card.
          padding: EdgeInsets.only(
            top:
                MediaQuery.paddingOf(context).top +
                64 +
                MapPlaceCard.heightOf(context) +
                10,
            right: 24,
          ),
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

  /// The unit and whether its location is going out.
  Widget _unitCard() {
    final feed = widget.feed;
    final sharing = feed.tracker.isSharing;
    return Align(
      alignment: Alignment.centerLeft,
      child: MapPlaceCard(
        icon: AppIcons.fireTruck,
        title: feed.unit,
        line: sharing
            ? t('Location sharing is on')
            : t('Location sharing is off'),
        lineColour: sharing ? context.pal.ok : null,
      ),
    );
  }

  /// What is within [FieldMapTab.aroundMetres] of this phone, nearest first,
  /// from the layers that are on. A hydrant or cistern found not to work is
  /// left to the map.
  List<_Near> _around(LatLng here) {
    final found = [
      for (final layer in _layers)
        if (_resources.contains(layer.key) && _on.contains(layer.key))
          for (final p in _cache[layer.key] ?? const <OpsPoint>[])
            (layer: layer, point: p, metres: metresBetween(here, p.point)),
    ]..removeWhere((f) => f.metres > FieldMapTab.aroundMetres);
    found.sort((a, b) => a.metres.compareTo(b.metres));
    return found
        .where((f) => f.layer.sourceOf(f.point)?.works != false)
        .take(8)
        .toList();
  }

  Widget _sheet(ScrollController scroll) {
    final pal = context.pal;
    final here = _position.here.value;
    final runId = widget.feed.runId;
    final run = runId == null ? null : widget.feed.byId(runId);
    final body = DecoratedBox(
      decoration: BoxDecoration(
        color: MapGlass.strong(context),
        border: Border(top: BorderSide(color: pal.line)),
      ),
      // The grip is frozen above the list: the rows scroll under it.
      child: Column(
        children: [
          // Figma RES-11 starts "Around you" 16-20 px below the edge.
          SheetGrip(
            sheet: _sheetSize,
            minSize: _sheetMin,
            maxSize: _sheetMax,
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
          ),
          Expanded(
            // They trade places as this phone moves; none of them is news.
            child: GlideRows(
              ids: null,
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
                  SectionHeader(
                    t('Around you'),
                    meta: t('Within {aroundMetres} m', {
                      'aroundMetres': FieldMapTab.aroundMetres.round(),
                    }),
                  ),
                  const SizedBox(height: 10),
                  if (here == null)
                    Text(
                      t(
                        'Places near you show here once the phone knows where '
                        'you are.',
                      ),
                      style: context.type.bodySm,
                    )
                  else
                    ..._aroundRows(here, run),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    final sheet = ClipRRect(
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(AppRadius.sheet),
      ),
      child: MapGlass.blurs(context)
          ? BackdropFilter(filter: MapGlass.blur, child: body)
          : body,
    );
    // The tab is part of the sheet, so it moves with every drag. Beside it
    // nothing is hit, so the map there still takes the touch.
    return Stack(
      children: [
        PositionedDirectional(
          start: 24,
          top: 0,
          height: _reportTab,
          child: AppButton.secondary(
            t('Report a fire'),
            icon: AppIcons.localFireDepartment,
            inset: 24,
            onPressed: () => openStaffReport(context),
          ),
        ),
        Positioned.fill(top: _reportTab - _reportTabTuck, child: sheet),
      ],
    );
  }

  static Object _idOf(_Near f) =>
      (f.layer.key, f.point.row?['id'] ?? f.point.point);

  /// Figma RES-11: "120 m from the fire near F. Victor Street".
  String _fromRun(double metres, AreaView run) {
    final name = run.name;
    final street = name.startsWith('Near ') ? name.substring(5) : null;
    return street == null
        ? t('{formatDistance} from {name}', {
            'formatDistance': formatDistance(metres),
            'name': name,
          })
        : t('{formatDistance} from the fire near {street}', {
            'formatDistance': formatDistance(metres),
            'street': street,
          });
  }

  List<Widget> _aroundRows(LatLng here, AreaView? run) {
    final near = _around(here);
    if (near.isEmpty) {
      return [
        Text(
          t('Nothing within {aroundMetres} m. Turn on more layers.', {
            'aroundMetres': FieldMapTab.aroundMetres.round(),
          }),
          style: context.type.bodySm,
        ),
      ];
    }
    final pal = context.pal;
    final centre = run?.centre;
    // Figma RES-11: a named place by its name ("Barangay 76 covered
    // court"), anything else by how far it is from the fire. Before that,
    // what a crew should know of it.
    String? line(OpsLayer layer, OpsPoint p) {
      final words = [
        ?layer.sourceOf(p)?.stateWord,
        if (layer.kindOf(p) == MapMarkerKind.openCourt) t('No roof'),
        ?p.name ??
            (centre == null
                ? null
                : _fromRun(metresBetween(p.point, centre), run!)),
      ];
      return words.isEmpty ? null : words.join(' · ');
    }

    return [
      for (final f in near) ...[
        GlideRow(
          id: _idOf(f),
          child: ListRow(
            leading: IconPlate(
              f.layer.kindOf(f.point).glyph,
              tint: f.layer.kind.ink(pal),
            ),
            title: _noun(f.layer.key),
            subtitle: line(f.layer, f.point),
            trailing: RowValue(
              formatDistance(f.metres),
              color: pal.onBackground,
            ),
            onTap: _tapFor(f.layer, f.point),
          ),
        ),
        const SizedBox(height: 10),
      ],
    ];
  }
}
