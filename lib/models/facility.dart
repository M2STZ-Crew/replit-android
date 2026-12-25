import '../widgets/map_marker.dart';

/// Metro Manila's fire stations, police stations and hospitals (backend
/// v1.12.60, GET /map/facilities), from OpenStreetMap: a map layer each,
/// from one answer. Before v2.0.4 the app held three fire and three police
/// stations of Pasay itself.
enum FacilityKind {
  fire('fire', 'fire_station', MapMarkerKind.fireStation),
  police('police', 'police_station', MapMarkerKind.police),
  hospital('hospitals', 'hospital', MapMarkerKind.hospital);

  const FacilityKind(this.layerKey, this.wire, this.marker);

  /// The map layer that shows it.
  final String layerKey;

  /// The server's word for it.
  final String wire;

  final MapMarkerKind marker;

  /// Whether [row] is one of these.
  bool holds(Map<String, dynamic> row) => row['kind'] == wire;
}
