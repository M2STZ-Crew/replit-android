import 'package:shared_preferences/shared_preferences.dart';

import '../models/hotline.dart' show MetroCity;
import 'city_borders.dart';
import 'last_place.dart';
import 'place_names.dart';

/// Which city "My city" on Hotlines shows (v1.12.71): the one the person
/// chose, else the one their phone was last in.
///
/// Kept on the phone, because Hotlines has to work without data: the city
/// found last time shows at once, and a fresh look-up only replaces it. A
/// city the person chose stays until they choose another.
abstract final class HomeCity {
  static const String _chosenKey = 'hotline_city.chosen.v1';
  static const String _foundKey = 'hotline_city.found.v1';

  /// The city kept on the phone, and whether the person chose it.
  static Future<(MetroCity?, bool)> kept() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final chosen = _named(prefs.getString(_chosenKey));
      if (chosen != null) return (chosen, true);
      return (_named(prefs.getString(_foundKey)), false);
    } catch (_) {
      return (null, false);
    }
  }

  /// Keeps [city] as the person's choice, over any city found later.
  static Future<void> choose(MetroCity city) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_chosenKey, city.name);
    } catch (_) {
      // Kept for this screen only.
    }
  }

  /// The city the phone was last in, from where it last was ([LastPlace]),
  /// and kept for next time. Null without a last place, or outside Metro
  /// Manila.
  ///
  /// By the cities' borders (v2.0.3), which need no data. The geocoder's word
  /// went across them: P. Zamora Street, Pasay, listed Manila's lines. It is
  /// asked only where no border reaches, as on land new to the bay.
  static Future<MetroCity?> find() async {
    final here = LastPlace.value;
    if (here == null) return null;
    final city =
        CityBorders.at(here.latitude, here.longitude) ??
        MetroCity.fromLocality(
          (await PlaceNames.of(here.latitude, here.longitude)).city,
        );
    if (city == null) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_foundKey, city.name);
    } catch (_) {
      // Found for this screen only.
    }
    return city;
  }

  static MetroCity? _named(String? name) {
    for (final city in MetroCity.values) {
      if (city.name == name) return city;
    }
    return null;
  }
}
