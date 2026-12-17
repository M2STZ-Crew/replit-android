import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/location/last_place.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/models/hotline.dart';
import 'package:replit/screens/call_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/design.dart' show FilterChips;

/// "My city" on Hotlines (v1.12.71). 17 December 2026: "replit is now in
/// metro manila, change every "barangay 76" or "pasay" wordings there
/// especially in the app" — and "My city" listed Pasay's line for everyone.
/// Now it is 911 and the person's own city's lines, as each city's website
/// gives them.
void main() {
  final geocode = PlaceNames.lookUp;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LastPlace.reset();
    PlaceNames.clear();
  });

  tearDown(() {
    LastPlace.reset();
    PlaceNames.clear();
    PlaceNames.lookUp = geocode;
  });

  group('which city a place is in', () {
    test('reads the names a geocoder gives', () {
      expect(MetroCity.fromLocality('Pasay City'), MetroCity.pasay);
      expect(MetroCity.fromLocality('Pasay'), MetroCity.pasay);
      expect(MetroCity.fromLocality('City of Manila'), MetroCity.manila);
      expect(MetroCity.fromLocality('Quezon City'), MetroCity.quezonCity);
      expect(MetroCity.fromLocality('Las Pinas'), MetroCity.lasPinas);
      expect(MetroCity.fromLocality('Parañaque City'), MetroCity.paranaque);
      expect(MetroCity.fromLocality('Pateros'), MetroCity.pateros);
    });

    test('and nowhere outside Metro Manila', () {
      expect(MetroCity.fromLocality('Metro Manila'), isNull);
      expect(MetroCity.fromLocality('Cainta'), isNull);
      expect(MetroCity.fromLocality(null), isNull);
    });
  });

  group('the city lines', () {
    final all = [for (final lines in kCityHotlines.values) ...lines];

    test('dial a Metro Manila landline or a mobile, from any phone', () {
      expect(all, isNotEmpty);
      for (final h in all) {
        expect(
          h.dialNumber,
          matches(RegExp(r'^0(2\d{8}|9\d{9})$')),
          reason: h.name,
        );
        expect(h.category, HotlineCategory.city, reason: h.name);
        expect(h.icon.fontFamily, 'AppSymbols', reason: h.name);
        expect(h.featured, isFalse, reason: h.name);
      }
    });

    test('no line repeats a national number or another of its city', () {
      final national = kHotlines.map((h) => h.dialNumber).toSet();
      for (final MapEntry(key: city, value: lines) in kCityHotlines.entries) {
        final numbers = lines.map((h) => h.dialNumber).toList();
        expect(numbers.toSet(), hasLength(numbers.length), reason: city.label);
        expect(numbers.where(national.contains), isEmpty, reason: city.label);
      }
    });

    test("Pasay's is the line pasay.gov.ph gives today", () {
      expect(
        cityHotlines(MetroCity.pasay).first.displayNumber,
        '0917-867-2263',
      );
      expect(all.map((h) => h.dialNumber), isNot(contains('0288338534')));
    });

    test('a city whose site gave none has none, rather than a guess', () {
      for (final city in [
        MetroCity.makati,
        MetroCity.muntinlupa,
        MetroCity.navotas,
        MetroCity.paranaque,
        MetroCity.pateros,
        MetroCity.sanJuan,
      ]) {
        expect(cityHotlines(city), isEmpty, reason: city.label);
      }
    });
  });

  group('My city on Hotlines', () {
    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(402, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const CallScreen(guest: true),
        ),
      );
      await tester.pumpAndSettle();
    }

    // The last chip, past the right edge of a phone.
    Future<void> openMyCity(WidgetTester tester) async {
      await tester.scrollUntilVisible(
        find.text('My city'),
        120,
        scrollable: find.descendant(
          of: find.byType(FilterChips),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(find.text('My city'));
      await tester.pumpAndSettle();
    }

    testWidgets('a chosen city shows its own lines under 911', (tester) async {
      SharedPreferences.setMockInitialValues({
        'hotline_city.chosen.v1': 'manila',
      });
      await pump(tester);
      await openMyCity(tester);

      expect(find.text('MANILA LINES'), findsOneWidget);
      expect(find.text('911'), findsOneWidget);
      expect(find.text('Manila DRRMO'), findsOneWidget);
      expect(find.text('(02) 8568-6909'), findsOneWidget);
      expect(find.text('Manila Fire District'), findsOneWidget);
      expect(
        find.text('From the city government website, checked December 2026.'),
        findsOneWidget,
      );
      expect(find.text('Pasay DRRMO Command Center'), findsNothing);
    });

    testWidgets('Change city picks another, and keeps it', (tester) async {
      SharedPreferences.setMockInitialValues({
        'hotline_city.chosen.v1': 'manila',
      });
      await pump(tester);
      await openMyCity(tester);

      await tester.tap(find.text('Change city'));
      await tester.pumpAndSettle();
      expect(find.text('YOUR CITY'), findsOneWidget);
      expect(find.text('No verified lines yet'), findsWidgets);
      await tester.ensureVisible(find.text('Pasay'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pasay'));
      await tester.pumpAndSettle();

      expect(find.text('PASAY LINES'), findsOneWidget);
      expect(find.text('Pasay DRRMO Command Center'), findsOneWidget);
      expect(find.text('Manila DRRMO'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('hotline_city.chosen.v1'), 'pasay');
    });

    testWidgets('a city without verified lines says so, and keeps 911', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'hotline_city.chosen.v1': 'makati',
      });
      await pump(tester);
      await openMyCity(tester);

      expect(find.text('MAKATI LINES'), findsOneWidget);
      expect(find.text('911'), findsOneWidget);
      expect(
        find.text(
          'No verified lines for Makati yet, so none are listed. 911 works '
          'anywhere in Metro Manila.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('with no city yet, it asks for one', (tester) async {
      await pump(tester);
      await openMyCity(tester);

      expect(find.text('MY CITY LINES'), findsOneWidget);
      expect(find.text('Choose city'), findsOneWidget);
      expect(find.textContaining('Choose your city'), findsOneWidget);
      expect(find.text('911'), findsOneWidget);
    });

    testWidgets('the city the phone was last in is found, and kept', (
      tester,
    ) async {
      LastPlace.remember(const LatLng(14.5176, 121.0509));
      PlaceNames.lookUp = (_, _) async => const PlaceName(
        place: 'Fort Bonifacio, Taguig City',
        city: 'Taguig City',
      );
      await pump(tester);
      await openMyCity(tester);

      expect(find.text('TAGUIG LINES'), findsOneWidget);
      expect(find.text('Taguig Rescue'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('hotline_city.found.v1'), 'taguig');
    });

    testWidgets('a chosen city stays, wherever the phone was', (tester) async {
      SharedPreferences.setMockInitialValues({
        'hotline_city.chosen.v1': 'pasig',
      });
      LastPlace.remember(const LatLng(14.5176, 121.0509));
      PlaceNames.lookUp = (_, _) async => const PlaceName(city: 'Taguig City');
      await pump(tester);
      await openMyCity(tester);

      expect(find.text('PASIG LINES'), findsOneWidget);
      expect(find.text('Taguig Rescue'), findsNothing);
    });
  });
}
