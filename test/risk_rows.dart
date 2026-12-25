import 'dart:convert';

/// Barangays around the drawings' phone (14.5378, 121.0014), as GET
/// /map/barangays sends them: one of each fire risk level.
final List<Map<String, dynamic>> riskRows = [
  _barangay('Barangay 51', 14.5380, 14.5425, 120.9985, 'high'),
  _barangay('Barangay 52', 14.5335, 14.5380, 120.9985, 'medium'),
  _barangay('Barangay 53', 14.5335, 14.5380, 121.0040, 'low'),
];

Map<String, dynamic> _barangay(
  String name,
  double south,
  double north,
  double west,
  String level,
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
          [west, south],
          [west + 0.0055, south + 0.0006],
          [west + 0.0061, north],
          [west + 0.0007, north - 0.0004],
          [west, south],
        ],
      ],
    ],
  }),
  'fire_level': level,
};
