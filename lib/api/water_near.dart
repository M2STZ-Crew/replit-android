import 'package:latlong2/latlong.dart';

import '../location/live_position.dart' show metresBetween;
import '../models/water_source.dart';
import 'api_client.dart';

/// Every source of one kind on the map.
Future<List<WaterSource>> waterSourcesOf(ApiClient api, WaterKind kind) async {
  final rows = await switch (kind) {
    WaterKind.hydrant => api.getHydrants(),
    WaterKind.cistern => api.getUndergroundCisterns(),
    WaterKind.water => api.getBodiesOfWater(),
  };
  return [
    for (final r in rows.whereType<Map<String, dynamic>>())
      ?WaterSource.from(kind, r),
  ];
}

/// The water sources within 1 km of [from], nearest first, for picking the
/// one a unit drew from; the first ones on the map where there is no place to
/// measure from. Null when none of the three layers could be read.
Future<List<WaterSource>?> waterSourcesNear(
  ApiClient api,
  LatLng? from, {
  int most = 8,
}) async {
  var failed = 0;
  Future<List<WaterSource>> layer(WaterKind kind) async {
    try {
      return await waterSourcesOf(api, kind);
    } catch (_) {
      failed++;
      return const [];
    }
  }

  final layers = await Future.wait(WaterKind.values.map(layer));
  if (failed == WaterKind.values.length) return null;
  final all = [for (final list in layers) ...list];
  if (from == null) return all.take(most).toList();
  final metres = {for (final s in all) s.id: metresBetween(from, s.point)};
  return (all.where((s) => metres[s.id]! <= 1000).toList()
        ..sort((a, b) => metres[a.id]!.compareTo(metres[b.id]!)))
      .take(most)
      .toList();
}
