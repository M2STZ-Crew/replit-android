import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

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
/// GET /map/barangays sends Metro Manila's 1,712 PSA/NAMRIA outlines, and a
/// `fire_risk` on those at High risk of fire. Two chips on every map:
/// Barangays draws each border, dashed, from [BarangayLayer.outlineMinZoom]
/// in (all of them at once would be a tangle); Risk zones fills the High
/// ones at every zoom, beside the zones Admins draw, and a tap on one says
/// what it is.
///
/// Pasay's 86 come from the user's research. Everywhere else it is an
/// estimate from how crowded a barangay is and how far its nearest fire
/// station (v2.0.4), drawn fainter, and the map says so while one is in view
/// (map_notes.dart). Neither is a BFP designation.

/// The chips' keys on every map.
const String kBarangaysLayer = 'barangays';
const String kRiskLayer = 'risk';

/// A barangay at High risk of fire, as a tap finds it.
typedef HighRisk = ({String place, bool estimate});

/// What the map calls it, and where that comes from.
String highRiskLabel({required bool estimate}) => estimate
    ? t('High fire risk (estimate, not from BFP)')
    : t('High fire-risk zone (research-based)');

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

/// The outlines' dash: 6 px drawn, 4 px gap; an estimate's is finer.
final StrokePattern _dashed = StrokePattern.dashed(segments: const [6, 4]);
final StrokePattern _dotted = StrokePattern.dashed(segments: const [3, 3]);

/// The layer's polygons, made once from the rows (rebuilding 1,712 polygons
/// on every frame would make the map stutter).
class BarangayShapes {
  BarangayShapes._(this.outlines, this.highRisk);

  factory BarangayShapes.from(List<Map<String, dynamic>> rows, AppPalette pal) {
    final edge = MapMarkerKind.barangay.tone(pal);
    final risk = MapMarkerKind.risk.tone(pal);
    final outlines = <Polygon>[];
    final highRisk = <Polygon<HighRisk>>[];
    for (final row in rows) {
      // `risk` was Pasay's alone, before server v1.12.60.
      final high = row['fire_risk'] ?? row['risk'];
      final estimate = high is Map && high['estimate'] == true;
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
        if (high is Map) {
          highRisk.add(
            Polygon(
              points: shape.outer,
              holePointsList: shape.holes,
              color: risk.withValues(alpha: estimate ? 0.08 : 0.16),
              borderColor: risk.withValues(alpha: estimate ? 0.7 : 0.9),
              borderStrokeWidth: estimate ? 1 : 1.5,
              pattern: estimate ? _dotted : const StrokePattern.solid(),
              hitValue: (place: barangayPlace(row), estimate: estimate),
            ),
          );
        }
      }
    }
    return BarangayShapes._(outlines, highRisk);
  }

  static final BarangayShapes empty = BarangayShapes._(const [], const []);

  final List<Polygon> outlines;
  final List<Polygon<HighRisk>> highRisk;

  /// Whether an estimate is in [view].
  bool estimateIn(LatLngBounds view) => highRisk.any(
    (p) => p.hitValue!.estimate && p.boundingBox.isOverlapping(view),
  );
}

/// An estimate as the map draws it, in small: faint, with a broken edge.
class EstimateMark extends StatelessWidget {
  const EstimateMark({super.key});

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.square(12),
    painter: _EstimateMarkPainter(MapMarkerKind.risk.tone(context.pal)),
  );
}

class _EstimateMarkPainter extends CustomPainter {
  const _EstimateMarkPainter(this.tone);

  final Color tone;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    canvas.drawRect(box, Paint()..color = tone.withValues(alpha: 0.2));
    final edge = Paint()
      ..color = tone
      ..strokeWidth = 1.5;
    final corners = [
      box.topLeft,
      box.topRight,
      box.bottomRight,
      box.bottomLeft,
    ];
    for (var i = 0; i < 4; i++) {
      final a = corners[i], b = corners[(i + 1) % 4];
      for (final (from, to) in const [(0.0, 0.25), (0.45, 0.75)]) {
        canvas.drawLine(Offset.lerp(a, b, from)!, Offset.lerp(a, b, to)!, edge);
      }
    }
  }

  @override
  bool shouldRepaint(_EstimateMarkPainter old) => old.tone != tone;
}

/// A FlutterMap child: the outlines from [outlineMinZoom] in when [outlines]
/// is on, the barangays at High risk when [risk] is on.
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

  /// Where it says that an estimate is in view.
  final MapNotes? notes;

  /// About a district across: closer than this the borders are worth
  /// reading.
  static const double outlineMinZoom = 13;

  @override
  State<BarangayLayer> createState() => _BarangayLayerState();
}

class _BarangayLayerState extends State<BarangayLayer> {
  final LayerHitNotifier<HighRisk> _hits = ValueNotifier(null);

  @override
  void dispose() {
    widget.notes?.show(MapNote.riskEstimate, when: false);
    _hits.dispose();
    super.dispose();
  }

  void _tell() {
    final high = _hits.value?.hitValues.firstOrNull;
    if (high == null) return;
    ScaffoldMessenger.maybeOf(context)?.toast(
      '${high.place} · ${highRiskLabel(estimate: high.estimate)}',
      ToastTone.info,
    );
  }

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final outlines =
        widget.outlines && camera.zoom >= BarangayLayer.outlineMinZoom;
    final risk = widget.risk && widget.shapes.highRisk.isNotEmpty;
    widget.notes?.show(
      MapNote.riskEstimate,
      when: risk && widget.shapes.estimateIn(camera.visibleBounds),
    );
    if (!outlines && !risk) return const SizedBox.shrink();
    return Stack(
      children: [
        if (outlines)
          PolygonLayer(
            polygons: widget.shapes.outlines,
            simplificationTolerance: 1,
          ),
        if (risk)
          GestureDetector(
            onTap: _tell,
            child: PolygonLayer(
              polygons: widget.shapes.highRisk,
              hitNotifier: _hits,
            ),
          ),
      ],
    );
  }
}
