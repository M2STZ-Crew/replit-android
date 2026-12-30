import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:geocoding/geocoding.dart' as geo;

import '../models/hotline.dart' show MetroCity;
import 'city_borders.dart';

/// Where a point is, in words: its street and the barangay or city around it.
///
/// The server says it for a fire in Metro Manila ([AreaView.place], backend
/// v1.12.45). For one named before that, or elsewhere, the phone's geocoder
/// stands in, and the degrees (PRD §4.10) when it knows nothing.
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

  /// Its two closest parts, as a report says where it is from (Figma CIT-07):
  /// "F. Victor Street, Barangay 76", or "Barangay 76, Pasay" with no street.
  String? get short {
    final parts = [?street, ...?place?.split(', ')].take(2);
    return parts.isEmpty ? null : parts.join(', ');
  }
}

/// Looks each point up once per run: a queue of a dozen Areas re-read every
/// few seconds must not ask the geocoder a dozen times a poll.
///
/// Every screen asks here (v2.0.14). Six had a look-up of their own, and
/// three of those showed Android's Plus Codes for a street.
abstract final class PlaceNames {
  static final Map<String, Future<PlaceName>> _cache = {};

  /// When a point's look-up failed, mostly for want of a signal. It is asked
  /// again after [_patience]: not at every rebuild, nor only after a restart.
  static final Map<String, DateTime> _failed = {};
  static const Duration _patience = Duration(seconds: 30);

  /// How a point is looked up. Replaceable in tests, which have no geocoder.
  static Future<PlaceName> Function(double lat, double lng) lookUp = _geocode;

  @visibleForTesting
  static DateTime Function() now = DateTime.now;

  static Future<PlaceName> of(double lat, double lng) {
    // ~11 m: an Area's centre moves a little as reports join it.
    final key = '${lat.toStringAsFixed(4)},${lng.toStringAsFixed(4)}';
    final failed = _failed[key];
    if (failed != null && now().difference(failed) >= _patience) {
      _failed.remove(key);
      _cache.remove(key);
    }
    return _cache.putIfAbsent(
      key,
      () => lookUp(lat, lng).catchError((_) {
        _failed[key] = now();
        return PlaceName.none;
      }),
    );
  }

  /// For tests.
  static void clear() {
    _cache.clear();
    _failed.clear();
  }

  static Future<PlaceName> _geocode(double lat, double lng) async =>
      said(await geo.placemarkFromCoordinates(lat, lng), lat, lng);

  /// The name in the geocoder's answers for a point, the nearest first.
  ///
  /// Android's first is often a Plus Code alone ("GXWP+MC9"), with the road
  /// in one behind it. Of those only a road counts: their first line can be a
  /// district or a postcode.
  @visibleForTesting
  static PlaceName said(List<geo.Placemark> marks, double lat, double lng) {
    final nearest = marks.firstOrNull;
    if (nearest == null) return PlaceName.none;
    final (:district, :city) = around(nearest, lat, lng);
    final place = [district, city].whereType<String>().toSet().join(', ');
    final line = _clean(nearest.street);
    final isDistrict =
        line == _clean(nearest.subLocality) || line == _clean(nearest.locality);
    return PlaceName(
      street:
          _clean(nearest.thoroughfare) ??
          (isDistrict ? null : line) ??
          marks.map((m) => _clean(m.thoroughfare)).nonNulls.firstOrNull,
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
    // Android answers with a Plus Code where it knows no street, and with
    // "Unnamed Road" where the road has no name.
    return v.isEmpty || v.contains('+') || v.startsWith('Unnamed') ? null : v;
  }
}

/// "14.5378° N, 121.0014° E".
String degrees(double lat, double lng) {
  final ns = lat >= 0 ? 'N' : 'S';
  final ew = lng >= 0 ? 'E' : 'W';
  return '${lat.abs().toStringAsFixed(4)}° $ns, '
      '${lng.abs().toStringAsFixed(4)}° $ew';
}
