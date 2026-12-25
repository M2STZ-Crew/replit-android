import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../alerts/touch.dart';
import '../theme.dart';
import 'app_icon.dart';
import 'app_icons.dart';
import 'barangay_layer.dart';
import 'map_glass.dart';
import 'map_marker.dart';

/// One area's edge and the holes in it.
typedef MapShape = ({List<LatLng> outer, List<List<LatLng>> holes});

/// How a map's areas and its legend are drawn, for every role (DAWI "MAP |
/// LEGENDS"): an incident's radius in the fire's coral, a risk zone in its
/// level's colour, and the chips that switch the layers in each category's
/// tone ([MapMarkerKind.tone]). One definition, so the resident's, the
/// coordinator's and the responder's maps — and their chips — agree.
abstract final class MapAreas {
  /// Incident radius (Figma Area radius 436:893): color/map/tint-incident
  /// inside a 1 px edge in the fire's own colour (color/agency/fire).
  /// [metres] is the caller's radius; this only paints it.
  static CircleMarker incidentRadius(
    AppPalette pal,
    LatLng centre, {
    required double metres,
  }) {
    return CircleMarker(
      point: centre,
      radius: metres,
      useRadiusInMeter: true,
      color: pal.incidentTint,
      borderColor: pal.accentInk,
      borderStrokeWidth: 1,
    );
  }

  /// A risk zone an Admin drew, in its [level]'s colour ([FireRisk]) inside
  /// a 1 px edge. [geojson] is the zone's Polygon or MultiPolygon as the
  /// server sends it (`area_geojson`); a zone without one draws nothing here
  /// and keeps its marker.
  static List<Polygon> riskZone(
    AppPalette pal,
    Object? geojson, {
    Object? level,
  }) {
    final risk = FireRisk.of(level) ?? FireRisk.high;
    final tone = risk.tone(pal);
    return [
      for (final shape in shapes(geojson))
        Polygon(
          points: shape.outer,
          holePointsList: shape.holes,
          color: tone.withValues(alpha: risk.wash),
          borderColor: tone,
          borderStrokeWidth: 1,
        ),
    ];
  }

  /// Polygon and MultiPolygon GeoJSON, as the server's ST_AsGeoJSON sends it.
  static List<MapShape> shapes(Object? geojson) {
    try {
      final g = geojson is String ? jsonDecode(geojson) : geojson;
      if (g is! Map) return const [];
      final coords = g['coordinates'] as List;
      final polygons = switch (g['type']) {
        'Polygon' => [coords],
        'MultiPolygon' => coords,
        _ => const <dynamic>[],
      };
      List<LatLng> ring(dynamic r) => [
        for (final c in r as List)
          LatLng(((c as List)[1] as num).toDouble(), (c[0] as num).toDouble()),
      ];
      return [
        for (final p in polygons.cast<List>())
          (outer: ring(p.first), holes: [for (final h in p.skip(1)) ring(h)]),
      ];
    } catch (_) {
      return const [];
    }
  }
}

/// The ground fading down from the top of a full-screen map (Figma "Top
/// veil"), so the status bar and what floats under it can be read. 180 px
/// under a row of chips, 120 on a run.
class MapVeil extends StatelessWidget {
  const MapVeil({super.key, this.height = 180});

  final double height;

  @override
  Widget build(BuildContext context) {
    final veil = context.pal.mapVeil;
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      height: height,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [veil, veil.withValues(alpha: 0)],
            ),
          ),
        ),
      ),
    );
  }
}

/// A Map layers chip (Figma Map layer chip 436:739): a 36 px glass pill in a
/// 44 px target. A layer that is on is washed in its tone over the glass,
/// edged in it and checked, so "on" never rests on colour alone; one that is
/// off is plain glass with its tone's dot. The label and the check stay in
/// text/primary either way.
class MapLayerChip extends StatelessWidget {
  const MapLayerChip({
    super.key,
    required this.label,
    required this.tone,
    required this.on,
    required this.onTap,
  });

  final String label;

  /// The layer's colour — [MapMarkerKind.tone] for its category.
  final Color tone;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final onTap = Touch.ticks(this.onTap);
    final shape = BorderRadius.circular(AppRadius.chip);
    final glass = MapGlass.glass(context);
    final pill = Container(
      constraints: const BoxConstraints(minHeight: 36),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: on ? Color.alphaBlend(pal.mapTint(tone), glass) : glass,
        borderRadius: shape,
        border: Border.all(color: on ? tone : pal.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (on)
            AppIcon(AppIcons.check, size: 14, color: pal.onBackground)
          else
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: tone, shape: BoxShape.circle),
            ),
          const SizedBox(width: 6),
          Text(
            label.toUpperCase(),
            style: context.type.eyebrow.copyWith(color: pal.onBackground),
          ),
        ],
      ),
    );
    return Semantics(
      button: true,
      toggled: on,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: ClipRRect(
            borderRadius: shape,
            child: MapGlass.blurs(context)
                ? BackdropFilter.grouped(filter: MapGlass.blur, child: pill)
                : pill,
          ),
        ),
      ),
    );
  }
}
