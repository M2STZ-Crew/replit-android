import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/session.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/location/sos_location.dart';
import 'package:replit/models/active_report.dart';
import 'package:replit/screens/camera_capture_screen.dart';
import 'package:replit/screens/sos_report_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/app_icons.dart';
import 'package:replit/widgets/map_cards.dart';

import 'citizen_flow_test.dart' show FakeGeo, fix, kPixel;
import 'real_font.dart';

/// v2.0.14: on 28 December 2026 the camera called a street in Pasay
/// "GXWP+MC9", and the map cut the name of the next one short.
void main() {
  const lat = 14.541198, lng = 121.001198; // P. Zamora Street, Pasay

  final real = PlaceNames.lookUp;
  setUp(PlaceNames.clear);
  tearDown(() {
    PlaceNames.lookUp = real;
    PlaceNames.now = DateTime.now;
    PlaceNames.clear();
  });

  // What Android answered there.
  const plusCode = geo.Placemark(
    name: 'GXWP+MC9',
    street: 'GXWP+MC9',
    locality: 'Pasay',
  );
  const road = geo.Placemark(
    street: 'Roxas Boulevard',
    thoroughfare: 'Roxas Boulevard',
    subLocality: 'Barangay 76',
    locality: 'Pasay',
  );

  group("the geocoder's answers", () {
    PlaceName said(List<geo.Placemark> marks) =>
        PlaceNames.said(marks, lat, lng);

    test('a Plus Code first: the road behind it', () {
      final name = said(const [plusCode, road]);
      expect(name.street, 'Roxas Boulevard');
      expect(name.short, 'Roxas Boulevard, Pasay');
    });

    test('nothing but a Plus Code: the city alone', () {
      final name = said(const [plusCode]);
      expect(name.street, isNull);
      expect(name.short, 'Pasay');
      expect(name.line, 'Pasay');
    });

    test('behind it, a district or a postcode is no street', () {
      final name = said(const [
        plusCode,
        geo.Placemark(street: 'Barangay 76', subLocality: 'Barangay 76'),
        geo.Placemark(street: '1300'),
      ]);
      expect(name.street, isNull);
    });

    test('the nearest answer comes first, by its road or its first line', () {
      expect(said(const [road, plusCode]).line, contains('Roxas Boulevard, '));
      const house = geo.Placemark(
        street: '2217 F. Victor Street',
        subLocality: 'Barangay 76',
        locality: 'Pasay',
      );
      expect(
        said(const [house, road]).line,
        '2217 F. Victor Street, Barangay 76, Pasay',
      );
    });

    test('a district is said once', () {
      const district = geo.Placemark(
        street: 'Barangay 76',
        subLocality: 'Barangay 76',
        locality: 'Pasay',
      );
      expect(said(const [district]).line, 'Barangay 76, Pasay');
    });

    test('a road without a name is no street', () {
      const unnamed = geo.Placemark(
        street: 'Unnamed Road',
        thoroughfare: 'Unnamed Road',
        locality: 'Pasay',
      );
      expect(said(const [unnamed]).short, 'Pasay');
      expect(said(const [unnamed, road]).street, 'Roxas Boulevard');
    });

    test('no answer at all', () {
      expect(said(const []).line, isNull);
    });
  });

  test('in short: its two closest parts', () {
    for (final (name, short) in const [
      (
        PlaceName(street: 'F. Victor Street', place: 'Barangay 76, Pasay'),
        'F. Victor Street, Barangay 76',
      ),
      (PlaceName(place: 'Barangay 76, Pasay'), 'Barangay 76, Pasay'),
      (PlaceName(street: 'Taft Ave'), 'Taft Ave'),
      (PlaceName.none, null),
    ]) {
      expect(name.short, short);
    }
  });

  test('a look-up that failed is asked again, though not at once', () async {
    var asked = 0;
    var time = DateTime(2026, 12, 28, 8);
    PlaceNames.now = () => time;
    PlaceNames.lookUp = (_, _) async {
      if (++asked == 1) throw const geo.NoResultFoundException();
      return const PlaceName(street: 'Taft Ave');
    };
    Future<String?> line() async => (await PlaceNames.of(lat, lng)).line;

    expect(await line(), isNull);
    time = time.add(const Duration(seconds: 29));
    expect(await line(), isNull);
    expect(asked, 1);
    time = time.add(const Duration(seconds: 1));
    expect(await line(), 'Taft Ave');
    time = time.add(const Duration(hours: 1));
    expect(await line(), 'Taft Ave');
    expect(asked, 2);
  });

  test('no screen asks the geocoder itself', () {
    final asking = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            f.readAsStringSync().contains('package:geocoding/'))
          f.path.replaceAll(r'\', '/'),
    ];
    expect(asking, ['lib/location/place_names.dart']);
  });

  group('a long name stands in full', () {
    const boulevard = PlaceName(
      street: 'President Diosdado Macapagal Boulevard',
      place: 'Barangay 76, Pasay',
    );
    const short = 'President Diosdado Macapagal Boulevard, Barangay 76';

    setUpAll(loadAppFont);
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      ActiveReportStore.reset();
      Session.instance.email = 'm.reyes@gmail.com';
      GeolocatorPlatform.instance = FakeGeo();
      SosLocation.instance.reset();
      PlaceNames.lookUp = (_, _) async => boulevard;
    });
    tearDown(() {
      LanguageChoice.reset();
      SosLocation.instance.reset();
    });

    Future<void> open(WidgetTester tester, Size size, Widget screen) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        LanguageScope(
          child: MaterialApp(
            key: UniqueKey(),
            theme: buildAppTheme(),
            home: screen,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    }

    /// Not one letter of it is cut.
    void whole(WidgetTester tester, Finder text) {
      expect(text, findsOneWidget);
      final drawn = tester.renderObject<RenderParagraph>(
        find.descendant(of: text, matching: find.byType(RichText)),
      );
      expect(drawn.didExceedMaxLines, isFalse);
      final box = tester.getRect(text);
      expect(box.left, greaterThanOrEqualTo(0));
      expect(box.right, lessThanOrEqualTo(tester.view.physicalSize.width));
    }

    for (final language in AppLanguage.values) {
      testWidgets('on the camera (${language.name})', (tester) async {
        LanguageChoice.current.value = language;
        SosLocation.instance.position.value = fix(lat, lng);
        await open(tester, const Size(360, 640), const CameraCaptureScreen());
        whole(tester, find.text(short));
      });

      testWidgets('on the report form, with nothing to scroll '
          '(${language.name})', (tester) async {
        LanguageChoice.current.value = language;
        SosLocation.instance.position.value = fix(lat, lng);
        for (final size in const [
          Size(360, 568),
          Size(360, 600),
          Size(360, 662),
          Size(402, 874),
        ]) {
          await open(tester, size, SosReportScreen(photoBytes: kPixel));
          whole(tester, find.textContaining(short));
          final page = tester.state<ScrollableState>(
            find.byType(Scrollable).first,
          );
          expect(page.position.maxScrollExtent, 0, reason: '$size');
        }
      });
    }

    testWidgets('on the report form when the place comes after the photo', (
      tester,
    ) async {
      await open(
        tester,
        const Size(402, 874),
        SosReportScreen(photoBytes: kPixel),
      );
      expect(find.textContaining(short), findsNothing);
      SosLocation.instance.position.value = fix(lat, lng);
      await tester.pump();
      await tester.pump();
      expect(find.textContaining(short), findsOneWidget);
    });

    testWidgets('and with only a Plus Code, the city is what they say', (
      tester,
    ) async {
      PlaceNames.lookUp = (lat, lng) async =>
          PlaceNames.said(const [plusCode], lat, lng);
      SosLocation.instance.position.value = fix(lat, lng);
      for (final screen in [
        const CameraCaptureScreen(),
        SosReportScreen(photoBytes: kPixel),
      ]) {
        await open(tester, const Size(402, 874), screen);
        expect(find.textContaining('Pasay'), findsOneWidget);
        expect(find.textContaining('GXWP'), findsNothing);
      }
    });

    testWidgets('on the map card, and the map knows how tall it is', (
      tester,
    ) async {
      final lines = <int>{};
      for (final width in const [320.0, 360.0, 402.0]) {
        for (final scale in const [1.0, 1.3, 2.0]) {
          for (final name in [
            'Taft Avenue',
            'Testing Fire Volunteers Pasay',
            boulevard.street!,
          ]) {
            late double said;
            await open(
              tester,
              Size(width, 800),
              MediaQuery(
                data: MediaQueryData(
                  size: Size(width, 800),
                  textScaler: TextScaler.linear(scale),
                ),
                child: Scaffold(
                  body: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: Builder(
                        builder: (context) {
                          said = MapPlaceCard.heightOf(context, name);
                          return MapPlaceCard(
                            icon: AppIcons.locationOn,
                            title: name,
                            line: 'Location on',
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            );
            final title = find.text(name.toUpperCase());
            whole(tester, title);
            final height = tester.getSize(find.byType(MapPlaceCard)).height;
            expect(height, closeTo(said, 0.6), reason: '$name $width $scale');
            lines.add((tester.getSize(title).height / (18 * scale)).round());
          }
        }
      }
      expect(lines, containsAll([1, 2]));
    });
  });
}
