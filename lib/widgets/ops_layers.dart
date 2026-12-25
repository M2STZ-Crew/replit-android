import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../api/api_client.dart';
import '../i18n/i18n.dart';
import '../models/facility.dart';
import '../models/water_source.dart';
import 'barangay_layer.dart';
import 'map_layer_gate.dart';
import 'map_marker.dart';

/// The operational map layers every staff map draws (Master Context v10
/// §2.4), in chip order: the fires, what a crew fights one with, then the
/// rest. Every layer has data behind it (§2.7.1), and all of it covers Metro
/// Manila since v2.0.4.
///
/// Each layer's colour is its category's legend tone ([MapMarkerKind.tone]),
/// the same as on the citizen's map: incidents coral, risk zones red, water
/// blue, shelters green.

/// A map point. A risk zone also carries its drawn [area] (GeoJSON), when the
/// server has one.
class OpsPoint {
  const OpsPoint(this.point, {this.name, this.area, this.row});

  final LatLng point;

  /// The place's own name, for a screen reader and a list of what is near.
  final String? name;

  /// A risk zone's Polygon or MultiPolygon, as `area_geojson` sends it.
  final Object? area;

  /// The record as the server sent it, for the sheet a tap opens (a water
  /// source's status and who checked it, v1.12.55).
  final Map<String, dynamic>? row;
}

class OpsLayer {
  const OpsLayer(this.key, this.label, this.kind, this.load);

  final String key;

  /// The chip's word: short, as over a map it must be.
  final String label;

  /// The marker this layer's points wear, and so its legend tone.
  final MapMarkerKind kind;

  /// Null for the fires and the barangay borders, which each map draws
  /// itself.
  final Future<List<OpsPoint>> Function()? load;

  /// The water source [p] is; null on a layer of anything else.
  WaterSource? sourceOf(OpsPoint p) {
    final water = WaterKind.ofLayer(key);
    final row = p.row;
    return water == null || row == null ? null : WaterSource.from(water, row);
  }

  /// What [p] is drawn as: a shelter with no roof has a marker of its own.
  MapMarkerKind kindOf(OpsPoint p) {
    final row = p.row;
    return key == 'evac' && row != null ? MapMarkerKind.ofShelter(row) : kind;
  }
}

List<OpsPoint> _points(
  Iterable<dynamic> rows, {
  String latKey = 'latitude',
  String lngKey = 'longitude',
  String? areaKey,
}) => [
  for (final r in rows.cast<Map<String, dynamic>>())
    if (r[latKey] != null && r[lngKey] != null)
      OpsPoint(
        LatLng((r[latKey] as num).toDouble(), (r[lngKey] as num).toDouble()),
        name: r['name'] as String?,
        area: areaKey == null ? null : r[areaKey],
        row: r,
      ),
];

/// The layers, in chip order. 'incidents' is first and has no loader.
List<OpsLayer> opsLayers(ApiClient api) {
  // Stations and hospitals come in one answer, which their three layers
  // share; one that failed is asked for again.
  Future<List<dynamic>>? facilities;
  Future<List<OpsPoint>> placesOf(FacilityKind kind) async {
    final asked = facilities ??= api.getFacilities();
    try {
      final rows = (await asked).cast<Map<String, dynamic>>();
      return _points(rows.where(kind.holds));
    } catch (_) {
      if (identical(facilities, asked)) facilities = null;
      rethrow;
    }
  }

  return [
    const OpsLayer('incidents', 'Fires', MapMarkerKind.incident, null),
    OpsLayer(
      'hydrants',
      'Hydrants',
      MapMarkerKind.hydrant,
      () async => _points(await api.getHydrants()),
    ),
    OpsLayer(
      'evac',
      'Shelters',
      MapMarkerKind.shelter,
      () async => _points(await api.getEvacuationSites()),
    ),
    OpsLayer(
      'water',
      'Water',
      MapMarkerKind.water,
      () async => _points(await api.getBodiesOfWater()),
    ),
    OpsLayer(
      'cisterns',
      'Cisterns',
      MapMarkerKind.cistern,
      () async => _points(await api.getUndergroundCisterns()),
    ),
    // The zones Admins draw. The barangays at High risk are in the same
    // layer, drawn by each map ([BarangayLayer]).
    OpsLayer(
      kRiskLayer,
      'Risk zones',
      MapMarkerKind.risk,
      () async => _points(
        await api.getRiskZones(),
        latKey: 'centroid_lat',
        lngKey: 'centroid_lng',
        areaKey: 'area_geojson',
      ),
    ),
    const OpsLayer(kBarangaysLayer, 'Barangays', MapMarkerKind.barangay, null),
    for (final (kind, label) in const [
      (FacilityKind.fire, 'Fire stations'),
      (FacilityKind.police, 'Police stations'),
      (FacilityKind.hospital, 'Hospitals'),
    ])
      OpsLayer(kind.layerKey, label, kind.marker, () => placesOf(kind)),
  ];
}

/// The marker for one point of [layer]. [onTap] opens what it is (a water
/// source's sheet, v1.12.55).
PlaceMarker opsMarker(OpsLayer layer, OpsPoint p, {VoidCallback? onTap}) {
  final source = layer.sourceOf(p);
  if (source != null) return waterMarker(source, onTap: onTap);
  return PlaceMarker(
    point: p.point,
    marker: MapMarker(
      kind: layer.kindOf(p),
      label: p.name ?? t(layer.label),
      onTap: onTap,
    ),
  );
}

/// A water source on a staff map: a hydrant or cistern is gray until someone
/// checks it, then blue with a check or red with a slash (v2.0.4); a body of
/// water is blue.
PlaceMarker waterMarker(WaterSource source, {VoidCallback? onTap}) =>
    PlaceMarker(
      point: source.point,
      marker: MapMarker(
        kind: source.kind.marker,
        label: [?source.name ?? source.code, source.stateWord].join(', '),
        muted: source.status == WaterStatus.unverified,
        works: source.works,
        onTap: onTap,
      ),
    );
