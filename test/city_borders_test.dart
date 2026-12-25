import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/location/city_borders.dart';
import 'package:replit/location/city_outlines.dart';
import 'package:replit/location/home_city.dart';
import 'package:replit/location/last_place.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/models/hotline.dart';

/// v2.0.3: a city is where its border says. On 25 December 2026 a phone on P.
/// Zamora Street, Pasay, listed Manila's hotlines, because the nearest address
/// its geocoder knew was in Manila.
void main() {
  const zamora = LatLng(14.541198, 121.001198);

  test('every city has an outline', () {
    expect(kCityOutlines.keys.toSet(), {
      for (final city in MetroCity.values) city.name,
    });
  });

  // The nineteen places tried on the phone, and more by their borders.
  const places = {
    'P. Zamora Street, Pasay': (14.541198, 121.001198, MetroCity.pasay),
    'SM Mall of Asia': (14.5353, 120.9826, MetroCity.pasay),
    'Pasay City Hall': (14.5378, 121.0014, MetroCity.pasay),
    'Malibay': (14.5290, 121.0110, MetroCity.pasay),
    'Villamor': (14.5246, 121.0170, MetroCity.pasay),
    'Ayala Avenue': (14.5547, 121.0244, MetroCity.makati),
    'Bangkal': (14.5440, 121.0110, MetroCity.makati),
    'BGC': (14.5503, 121.0500, MetroCity.taguig),
    'Quezon City Hall': (14.6466, 121.0495, MetroCity.quezonCity),
    'Caloocan City Hall': (14.6499, 120.9715, MetroCity.caloocan),
    'Bagong Silang, north Caloocan': (14.7780, 121.0460, MetroCity.caloocan),
    'Mandaluyong City Hall': (14.5776, 121.0337, MetroCity.mandaluyong),
    'Marikina City Hall': (14.6331, 121.0993, MetroCity.marikina),
    'Las Piñas City Hall': (14.4497, 120.9826, MetroCity.lasPinas),
    'Rizal Park': (14.5826, 120.9787, MetroCity.manila),
    'San Andres': (14.5735, 121.0010, MetroCity.manila),
    'Pinaglabanan, San Juan': (14.6040, 121.0300, MetroCity.sanJuan),
    'Ortigas Center': (14.5870, 121.0640, MetroCity.pasig),
    'Pateros church': (14.5450, 121.0670, MetroCity.pateros),
    'Malabon City Hall': (14.6570, 120.9510, MetroCity.malabon),
    'Alabang': (14.4180, 121.0390, MetroCity.muntinlupa),
    'Valenzuela City Hall': (14.6930, 120.9680, MetroCity.valenzuela),
    'BF Homes': (14.4530, 121.0250, MetroCity.paranaque),
  };
  for (final MapEntry(key: name, value: (lat, lng, city)) in places.entries) {
    test('$name is in ${city.label}', () {
      expect(CityBorders.at(lat, lng), city);
    });
  }

  test('outside Metro Manila there is none', () {
    for (final (lat, lng) in const [
      (14.4590, 120.9390), // Bacoor
      (14.5786, 121.1222), // Cainta
      (14.8139, 121.0453), // San Jose del Monte
      (14.5500, 120.9300), // Manila Bay
      (14.3122, 121.1114), // Santa Rosa
      (0.0, 0.0),
    ]) {
      expect(CityBorders.at(lat, lng), isNull, reason: '$lat, $lng');
    }
  });

  test('a border has one city on each side, and nothing between', () {
    // Every two metres from Manila Bay to Marikina's river, and from Alabang
    // to Valenzuela: no step falls between two cities.
    final seen = <MetroCity>{};
    for (var lng = 120.985; lng < 121.085; lng += 0.00002) {
      final city = CityBorders.at(14.568, lng);
      expect(city, isNotNull, reason: 'at 14.568, $lng');
      seen.add(city!);
    }
    for (var lat = 14.42; lat < 14.72; lat += 0.00002) {
      final city = CityBorders.at(lat, 121.025);
      expect(city, isNotNull, reason: 'at $lat, 121.025');
      seen.add(city!);
    }
    expect(seen.length, greaterThan(8), reason: '$seen');
  });

  group("the geocoder's answer", () {
    geo.Placemark mark({String? district, String? city}) => geo.Placemark(
      thoroughfare: 'P. Zamora Street',
      subLocality: district,
      locality: city,
    );

    test('across the border: the right city, without its district', () {
      final around = PlaceNames.around(
        mark(district: 'Malate', city: 'Manila'),
        zamora.latitude,
        zamora.longitude,
      );
      expect(around.city, 'Pasay');
      expect(around.district, isNull);
    });

    test('in the same city: its district too, and one way to say the city', () {
      for (final said in ['Pasay', 'Pasay City', 'City of Pasay']) {
        final around = PlaceNames.around(
          mark(district: 'Barangay 97', city: said),
          zamora.latitude,
          zamora.longitude,
        );
        expect(around, (district: 'Barangay 97', city: 'Pasay'));
      }
    });

    test('with no city, or outside Metro Manila, as it is', () {
      expect(
        PlaceNames.around(
          mark(district: 'Barangay 97'),
          zamora.latitude,
          zamora.longitude,
        ),
        (district: 'Barangay 97', city: 'Pasay'),
      );
      expect(PlaceNames.around(mark(city: 'Bacoor'), 14.4590, 120.9390), (
        district: null,
        city: 'Bacoor',
      ));
    });
  });

  group('My city', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      PlaceNames.clear();
    });

    test('goes by the border, without asking the geocoder', () async {
      PlaceNames.lookUp = (_, _) => fail('no data, no geocoder');
      LastPlace.remember(zamora);
      expect(await HomeCity.find(), MetroCity.pasay);
      expect(await HomeCity.kept(), (MetroCity.pasay, false));
    });

    test('asks it only where no border reaches', () async {
      PlaceNames.lookUp = (_, _) async => const PlaceName(city: 'Pasay City');
      LastPlace.remember(const LatLng(14.5500, 120.9300));
      expect(await HomeCity.find(), MetroCity.pasay);
      PlaceNames.clear();
      PlaceNames.lookUp = (_, _) async => const PlaceName(city: 'Bacoor');
      LastPlace.remember(const LatLng(14.4590, 120.9390));
      expect(await HomeCity.find(), isNull);
    });
  });

  test("no screen shows the geocoder's own city", () {
    final showing = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            f.readAsStringSync().contains(
              RegExp(r'\.(locality|subLocality)\b'),
            ))
          f.path.replaceAll(r'\', '/'),
    ];
    expect(showing, ['lib/location/place_names.dart']);
  });
}
