import 'dart:convert';

/// Two barangays at High fire risk, one beside the other around the drawings'
/// phone (14.5378, 121.0014), as GET /map/barangays sends them: the north one
/// from Pasay's own list, the south one an estimate.
final List<Map<String, dynamic>> riskRows = [
  _barangay('Barangay 51', 14.5380, 14.5425, {
    'level': 'High',
    'estimate': false,
    'label': 'High fire-risk zone (research-based)',
  }),
  _barangay('Barangay 52', 14.5335, 14.5380, {
    'level': 'High',
    'estimate': true,
    'label': 'High fire risk (estimate, not from BFP)',
  }),
];

Map<String, dynamic> _barangay(
  String name,
  double south,
  double north,
  Map<String, dynamic> risk,
) => {
  'pcode': name,
  'name': name,
  'kind': 'numbered',
  'number': name.split(' ').last,
  'zone': 1,
  'district': null,
  'city': 'Metro Manila',
  'area_geojson': jsonEncode({
    'type': 'MultiPolygon',
    'coordinates': [
      [
        [
          [120.9985, south],
          [121.0040, south + 0.0006],
          [121.0046, north],
          [120.9992, north - 0.0004],
          [120.9985, south],
        ],
      ],
    ],
  }),
  'fire_risk': risk,
};
