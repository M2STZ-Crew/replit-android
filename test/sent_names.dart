/// A fire's name as the server sends it since v1.12.45, for tests and
/// drawings: "Near F. Victor St., Brgy 76, Pasay" from "Near F. Victor
/// Street". Drawings with the bare street never showed that staff pages said
/// the city twice (25 Dec 2026).
///
/// SHOTS_LONG=1 draws every fire with as long a name as the server has sent,
/// for a look at whether anything is cut.
library;

import 'dart:io';

final bool _long = Platform.environment['SHOTS_LONG'] == '1';

String sentName(String street) => _long
    ? 'Bilibid Viejo St. corner Progreso St., Brgy 391, Quiapo (2)'
    : '${_short(street)}, Brgy 76, Pasay';

/// The same fire's full place: "Near F. Victor Street, Barangay 76 Zone 10,
/// Pasay".
String sentPlace(String street) => _long
    ? 'Bilibid Viejo Street corner Progreso Street, Barangay 391 Zone 40, '
          'Quiapo, Manila (2)'
    : '$street, Barangay 76 Zone 10, Pasay';

/// [fire] in Makati, not having alerted a station in Pasay, as the server sends
/// it since v1.12.69.
Map<String, dynamic> inMakati(Map<String, dynamic> fire) => {
  ...fire,
  'designation': 'Near Kalayaan Ave., Brgy Poblacion, Makati',
  'place_line': 'Near Kalayaan Avenue, Barangay Poblacion, Makati',
  'city': 'Makati',
  'alerted': false,
};

const _shortWords = {
  'Street': 'St.',
  'Avenue': 'Ave.',
  'Boulevard': 'Blvd.',
  'Road': 'Rd.',
  'Drive': 'Dr.',
};

String _short(String street) => [
  for (final one in street.split(' corner '))
    one.replaceFirstMapped(
      RegExp(r' (Street|Avenue|Boulevard|Road|Drive)$'),
      (m) => ' ${_shortWords[m[1]]}',
    ),
].join(' corner ');
