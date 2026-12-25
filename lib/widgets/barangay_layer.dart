import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../i18n/i18n.dart';
import '../theme.dart';
import 'map_layers.dart';
import 'map_marker.dart';
import 'map_notes.dart';
import 'toast.dart';

/// The barangay layer (v1.12.57, backend v1.12.45; 19 Nov 2026: "barangay
/// map outline refers to the exact geographic boundary lines (polygons) of
/// each barangay, displayed as a clean layer so you can color-code and
/// highlight fire risk zones").
///
/// GET /map/barangays sends Metro Manila's 1,712 PSA/NAMRIA outlines, each
/// with its `fire_level`. Two chips on every map: Barangays draws each
/// border, dashed, from [BarangayLayer.outlineMinZoom] in (all of them at
/// once would be a tangle); Risk zones paints every barangay by its level at
/// every zoom, beside the zones Admins draw (v2.0.9, 25 Dec 2026: "high =
/// red, medium = orange, low = yellow"). A tap says which barangay it is and
/// its level.
///
/// The levels are RepLiT's own estimate, and Pasay's high ones come from the
/// user's research: none is a BFP designation. The help center and the map's
/// credits say so.

/// The chips' keys on every map.
const String kBarangaysLayer = 'barangays';
const String kRiskLayer = 'risk';

/// A place's fire risk, from the least up: the higher is painted over the
/// lower where outlines touch.
enum FireRisk {
  low,
  medium,
  high;

  /// What the server calls it. An Admin's own zone can also be `critical`.
  static FireRisk? of(Object? level) => switch (level) {
    'high' || 'critical' => high,
    'medium' => medium,
    'low' => low,
    _ => null,
  };

  /// A barangay's, as GET /map/barangays sends it. Before server v1.12.63 it
  /// named the high ones only, as `fire_risk`; before v1.12.60 as `risk`.
  static FireRisk? ofBarangay(Map<String, dynamic> row) =>
      of(row['fire_level']) ??
      ((row['fire_risk'] ?? row['risk']) is Map ? high : null);

  Color tone(AppPalette pal) => switch (this) {
    high => pal.riskHigh,
    medium => pal.riskMedium,
    low => pal.riskLow,
  };

  /// How strongly it is washed over the streets, which stay readable. Most
  /// of Metro Manila is low, so that one is faint.
  double get wash => switch (this) {
    high => 0.36,
    medium => 0.30,
    low => 0.16,
  };

  /// "High", for the legend.
  String get word => switch (this) {
    high => t('High'),
    medium => t('Medium'),
    low => t('Low'),
  };

  /// "High fire risk", for one place.
  String get words => switch (this) {
    high => t('High fire risk'),
    medium => t('Medium fire risk'),
    low => t('Low fire risk'),
  };
}

/// "Barangay 76 Zone 10, Pasay", "Barangay 70 Zone 6, Tondo, Manila",
/// "Bel-Air, Makati": the full form a fire's place uses.
String barangayPlace(Map<String, dynamic> row) {
  final name = (row['name'] as String?) ?? '';
  final zone = row['zone'];
  final full = row['kind'] == 'numbered' && zone != null
      ? '$name Zone $zone'
      : name;
  return [
    full,
    ?row['district'] as String?,
    ?row['city'] as String?,
  ].where((s) => s.isNotEmpty).join(', ');
}

/// The outlines' dash: 6 px drawn, 4 px gap.
final StrokePattern _dashed = StrokePattern.dashed(segments: const [6, 4]);

/// One barangay as a tap finds it.
class RiskPlace {
  RiskPlace._(this.place, this.risk, this._shape)
    : _bounds = LatLngBounds.fromPoints(_shape.outer);

  final String place;
  final FireRisk risk;
  final MapShape _shape;
  final LatLngBounds _bounds;

  bool holds(LatLng at) =>
      _bounds.contains(at) &&
      _inside(_shape.outer, at) &&
      !_shape.holes.any((hole) => _inside(hole, at));

  static bool _inside(List<LatLng> ring, LatLng at) {
    var inside = false;
    for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      final a = ring[i], b = ring[j];
      if ((a.latitude > at.latitude) != (b.latitude > at.latitude) &&
          at.longitude <
              (b.longitude - a.longitude) *
                      (at.latitude - a.latitude) /
                      (b.latitude - a.latitude) +
                  a.longitude) {
        inside = !inside;
      }
    }
    return inside;
  }
}

/// The barangays of one level in one district or city, as one path: a map of
/// 1,710 separate areas would stutter, and their edges would show through
/// each other.
class _RiskGroup {
  _RiskGroup(this.risk);

  final FireRisk risk;
  final ui.Path path = ui.Path();
  late Rect bounds;
}

/// The layer's shapes, made once from the rows (doing it on every frame would
/// make the map stutter).
class BarangayShapes {
  BarangayShapes._(this.outlines, this.places, this._groups);

  factory BarangayShapes.from(List<Map<String, dynamic>> rows, AppPalette pal) {
    final edge = MapMarkerKind.barangay.tone(pal);
    final outlines = <Polygon>[];
    final places = <RiskPlace>[];
    final groups = <(FireRisk, Object?), _RiskGroup>{};
    for (final row in rows) {
      final risk = FireRisk.ofBarangay(row);
      for (final shape in MapAreas.shapes(row['area_geojson'])) {
        outlines.add(
          Polygon(
            points: shape.outer,
            holePointsList: shape.holes,
            borderColor: edge.withValues(alpha: 0.85),
            borderStrokeWidth: 1.2,
            pattern: _dashed,
          ),
        );
        if (risk == null) continue;
        places.add(RiskPlace._(barangayPlace(row), risk, shape));
        final group = groups.putIfAbsent((
          risk,
          row['district'] ?? row['city'],
        ), () => _RiskGroup(risk));
        // Every outer edge goes round one way and every hole the other, so
        // each barangay fills whatever way its outline was drawn.
        group.path.addPolygon(_drawn(shape.outer, clockwise: true), true);
        for (final hole in shape.holes) {
          group.path.addPolygon(_drawn(hole, clockwise: false), true);
        }
      }
    }
    for (final group in groups.values) {
      group.bounds = group.path.getBounds();
    }
    return BarangayShapes._(
      outlines,
      places,
      groups.values.toList()
        ..sort((a, b) => a.risk.index.compareTo(b.risk.index)),
    );
  }

  static final BarangayShapes empty = BarangayShapes._(
    const [],
    const [],
    const [],
  );

  /// Where the paths are drawn: pixels of this zoom, from Metro Manila's
  /// middle. Numbers from the world's corner would be too big to keep a
  /// street's width.
  static const double _zoom = 14;
  static const LatLng _from = LatLng(14.58, 121.03);
  static const Crs _crs = Epsg3857();
  static final Offset _origin = _crs.latLngToOffset(_from, _zoom);

  static List<Offset> _drawn(List<LatLng> ring, {required bool clockwise}) {
    final points = [
      for (final p in ring) _crs.latLngToOffset(p, _zoom) - _origin,
    ];
    var twice = 0.0;
    for (var i = 0, j = points.length - 1; i < points.length; j = i++) {
      twice += points[j].dx * points[i].dy - points[i].dx * points[j].dy;
    }
    return (twice > 0) == clockwise ? points : points.reversed.toList();
  }

  final List<Polygon> outlines;

  /// The barangays with a level.
  final List<RiskPlace> places;
  final List<_RiskGroup> _groups;

  bool get hasRisk => places.isNotEmpty;

  /// The barangay at a spot; null where none has a level.
  RiskPlace? at(LatLng spot) {
    for (final place in places) {
      if (place.holds(spot)) return place;
    }
    return null;
  }

  /// The groups' paths' pixels to the [camera]'s.
  static ({Offset origin, double scale}) _placed(MapCamera camera) => (
    origin: camera.projectAtZoom(_from) - camera.pixelOrigin,
    scale: camera.getZoomScale(camera.zoom, _zoom),
  );

  static Rect _view(MapCamera camera) {
    final (:origin, :scale) = _placed(camera);
    final size = camera.size;
    return Rect.fromLTWH(
      -origin.dx / scale,
      -origin.dy / scale,
      size.width / scale,
      size.height / scale,
    );
  }

  /// Whether any painted area is on the [camera]'s screen.
  bool riskIn(MapCamera camera) {
    final view = _view(camera);
    return _groups.any((g) => g.bounds.overlaps(view));
  }
}

/// The barangays in their levels' colours.
class RiskPainter extends CustomPainter {
  const RiskPainter({
    required this.shapes,
    required this.camera,
    required this.pal,
  });

  final BarangayShapes shapes;
  final MapCamera camera;
  final AppPalette pal;

  @override
  void paint(Canvas canvas, Size size) {
    final (:origin, :scale) = BarangayShapes._placed(camera);
    final view = BarangayShapes._view(camera);
    // Further out the edges would be a tangle.
    final edges = camera.zoom >= BarangayLayer.outlineMinZoom;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(origin.dx, origin.dy)
      ..scale(scale);
    for (final group in shapes._groups) {
      if (!group.bounds.overlaps(view)) continue;
      final tone = group.risk.tone(pal);
      canvas.drawPath(
        group.path,
        Paint()..color = tone.withValues(alpha: group.risk.wash),
      );
      if (!edges) continue;
      canvas.drawPath(
        group.path,
        Paint()
          ..color = tone.withValues(alpha: 0.6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1 / scale,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(RiskPainter old) =>
      old.camera != camera || old.shapes != shapes || old.pal != pal;
}

/// What the colours mean: "Fire risk", then each with its word.
class RiskLegend extends StatelessWidget {
  const RiskLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final style = context.type.caption.copyWith(color: pal.onBackground);
    return MapNotePill(
      child: MergeSemantics(
        child: Wrap(
          spacing: 10,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(t('Fire risk'), style: style.copyWith(color: pal.textSoft)),
            for (final risk in FireRisk.values.reversed)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: risk.tone(pal),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(risk.word, style: style),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// A FlutterMap child: the outlines from [outlineMinZoom] in when [outlines]
/// is on, every barangay in its level's colour when [risk] is on.
class BarangayLayer extends StatefulWidget {
  const BarangayLayer({
    super.key,
    required this.shapes,
    required this.outlines,
    required this.risk,
    this.notes,
  });

  final BarangayShapes shapes;
  final bool outlines;
  final bool risk;

  /// Where the legend shows.
  final MapNotes? notes;

  /// About a district across: closer than this the borders are worth
  /// reading.
  static const double outlineMinZoom = 13;

  @override
  State<BarangayLayer> createState() => _BarangayLayerState();
}

class _BarangayLayerState extends State<BarangayLayer> {
  StreamSubscription<MapEvent>? _taps;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The map says a tap once it knows it is no double tap: a detector of
    // its own here would keep double taps from zooming in.
    unawaited(_taps?.cancel());
    _taps = MapController.of(context).mapEventStream.listen((event) {
      if (event is MapEventTap) _tell(event.tapPosition);
    });
  }

  @override
  void dispose() {
    unawaited(_taps?.cancel());
    widget.notes?.show(MapNote.fireRisk, when: false);
    super.dispose();
  }

  void _tell(LatLng at) {
    if (!widget.risk) return;
    final place = widget.shapes.at(at);
    if (place == null) return;
    ScaffoldMessenger.maybeOf(
      context,
    )?.toast('${place.place} · ${place.risk.words}', ToastTone.info);
  }

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final outlines =
        widget.outlines && camera.zoom >= BarangayLayer.outlineMinZoom;
    final risk = widget.risk && widget.shapes.hasRisk;
    widget.notes?.show(
      MapNote.fireRisk,
      when: risk && widget.shapes.riskIn(camera),
    );
    if (!outlines && !risk) return const SizedBox.shrink();
    return Stack(
      children: [
        if (risk)
          MobileLayerTransformer(
            child: CustomPaint(
              size: camera.size,
              isComplex: true,
              painter: RiskPainter(
                shapes: widget.shapes,
                camera: camera,
                pal: context.pal,
              ),
            ),
          ),
        if (outlines)
          PolygonLayer(
            polygons: widget.shapes.outlines,
            simplificationTolerance: 1,
          ),
      ],
    );
  }
}
