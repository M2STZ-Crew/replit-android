import '../models/hotline.dart' show MetroCity;
import 'city_outlines.dart';

/// Which of Metro Manila's 17 cities a point is in, by their own borders and
/// without data (v2.0.3).
///
/// The phone's geocoder names the nearest address it knows, and near a border
/// that can be on the other side: P. Zamora Street in Pasay read "Manila", so
/// "My city" on Hotlines listed Manila's lines (found on 25 Dec 2026). The
/// server names every fire by these same borders, so the app and the alert
/// now say the same city.
abstract final class CityBorders {
  static List<_Outline>? _outlines;

  /// The city the point is in, or null outside Metro Manila.
  static MetroCity? at(double lat, double lng) {
    for (final outline in _outlines ??= _read()) {
      if (outline.holds(lat * 1e5, lng * 1e5)) return outline.city;
    }
    return null;
  }

  static List<_Outline> _read() => [
    for (final city in MetroCity.values)
      _Outline(city, [
        for (final ring in kCityOutlines[city.name] ?? const <String>[])
          _unpack(ring),
      ]),
  ];

  /// An encoded polyline: latitude, longitude, latitude ... in 1e-5 of a
  /// degree, each a step from the one before.
  static List<int> _unpack(String text) {
    final out = <int>[];
    var lat = 0, lng = 0, i = 0;
    int step() {
      var bits = 0, shift = 0;
      while (true) {
        final c = text.codeUnitAt(i++) - 63;
        bits |= (c & 0x1f) << shift;
        shift += 5;
        if (c < 0x20) break;
      }
      return bits.isOdd ? ~(bits >> 1) : bits >> 1;
    }

    while (i < text.length) {
      out
        ..add(lat += step())
        ..add(lng += step());
    }
    return out;
  }
}

class _Outline {
  _Outline(this.city, this.rings) {
    for (final ring in rings) {
      for (var i = 0; i < ring.length; i += 2) {
        if (ring[i] < _south) _south = ring[i];
        if (ring[i] > _north) _north = ring[i];
        if (ring[i + 1] < _west) _west = ring[i + 1];
        if (ring[i + 1] > _east) _east = ring[i + 1];
      }
    }
  }

  final MetroCity city;
  final List<List<int>> rings;
  int _south = 9000000, _north = -9000000, _west = 18000000, _east = -18000000;

  /// Whether a line east from the point crosses the outline an odd number of
  /// times. Neighbours share their border, so a point on it is in one of them.
  bool holds(double y, double x) {
    if (y < _south || y > _north || x < _west || x > _east) return false;
    var inside = false;
    for (final ring in rings) {
      for (var i = 0, j = ring.length - 2; i < ring.length; j = i, i += 2) {
        final ay = ring[i], by = ring[j];
        if ((ay > y) == (by > y)) continue;
        final ax = ring[i + 1], bx = ring[j + 1];
        if (x < (bx - ax) * (y - ay) / (by - ay) + ax) inside = !inside;
      }
    }
    return inside;
  }
}
