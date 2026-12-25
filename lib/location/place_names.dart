import 'package:geocoding/geocoding.dart' as geo;

import '../models/hotline.dart' show MetroCity;
import 'city_borders.dart';

/// Where a point is, in words: its street and the barangay or city around it.
///
/// An Area carries no address and no incident type (the server stores a
/// centroid), so the coordinator screens name an Area by its street, as the
/// resident's Area detail does, and fall back to the degrees (PRD §4.10) when
/// the phone's geocoder knows nothing.
class PlaceName {
  const PlaceName({this.street, this.place, this.city});

  /// "F. Victor Street", or null.
  final String? street;

  /// "Barangay 76, Pasay", or null.
  final String? place;

  /// "Pasay": the city whose border the point is in, the geocoder's word for
  /// it outside Metro Manila (v2.0.3), or null.
  final String? city;

  static const PlaceName none = PlaceName();

  /// "F. Victor Street, Barangay 76" — whichever parts are known.
  String? get line {
    final parts = [street, place].whereType<String>();
    return parts.isEmpty ? null : parts.join(', ');
  }
}

/// Looks each point up once per run: a queue of a dozen Areas re-read every
/// few seconds must not ask the geocoder a dozen times a poll.
abstract final class PlaceNames {
  static final Map<String, Future<PlaceName>> _cache = {};

  /// How a point is looked up. Replaceable in tests, which have no geocoder.
  static Future<PlaceName> Function(double lat, double lng) lookUp = _geocode;

  static Future<PlaceName> of(double lat, double lng) => _cache.putIfAbsent(
    // ~11 m: an Area's centre moves a little as reports join it.
    '${lat.toStringAsFixed(4)},${lng.toStringAsFixed(4)}',
    () => lookUp(lat, lng).catchError((_) => PlaceName.none),
  );

  /// For tests.
  static void clear() => _cache.clear();

  static Future<PlaceName> _geocode(double lat, double lng) async {
    final marks = await geo.placemarkFromCoordinates(lat, lng);
    if (marks.isEmpty) return PlaceName.none;
    final m = marks.first;
    final (:district, :city) = around(m, lat, lng);
    final place = [district, city].whereType<String>().toSet().join(', ');
    return PlaceName(
      street: _clean(m.thoroughfare) ?? _clean(m.street),
      place: place.isEmpty ? null : place,
      city: city,
    );
  }

  /// The district and city in a geocoder's answer for a point.
  ///
  /// The city goes by its border ([CityBorders], v2.0.3): the geocoder names
  /// the nearest address it knows, which can be across it. Its district is
  /// then the other city's too, and is left out.
  static ({String? district, String? city}) around(
    geo.Placemark mark,
    double lat,
    double lng,
  ) {
    final district = _clean(mark.subLocality);
    final said = _clean(mark.locality);
    final city = CityBorders.at(lat, lng);
    if (city == null) return (district: district, city: said);
    final across = said != null && MetroCity.fromLocality(said) != city;
    return (district: across ? null : district, city: city.label);
  }

  static String? _clean(String? s) {
    final v = s?.trim() ?? '';
    // Android answers with a Plus Code where it knows no street.
    return v.isEmpty || v.contains('+') ? null : v;
  }
}

/// "14.5378° N, 121.0014° E".
String degrees(double lat, double lng) {
  final ns = lat >= 0 ? 'N' : 'S';
  final ew = lng >= 0 ? 'E' : 'W';
  return '${lat.abs().toStringAsFixed(4)}° $ns, '
      '${lng.abs().toStringAsFixed(4)}° $ew';
}
