import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/api/session.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/location/sos_location.dart';
import 'package:replit/models/active_report.dart';
import 'package:replit/screens/home_screen.dart';
import 'package:replit/screens/report_status_screen.dart';
import 'package:replit/screens/sos_report_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/coordinator_kit.dart' show InlineAlert;
import 'package:replit/widgets/design.dart' show StatusBadge;

import 'citizen_flow_test.dart' show FakeGeo, kPixel;
import 'real_font.dart';

/// 12 November 2026: "the "what are we sending", "getting you help", and
/// "fire out" screen is still scrollable. make it not to by removing
/// "encrypted, shared only with responders" to make it unscrollable and make
/// it responsive".
///
/// Measured in Inter, the app's own typeface, on phones from a short one to
/// the 402 × 874 frame.
void main() {
  const me = 'm.reyes@gmail.com';
  setUpAll(loadAppFont);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ActiveReportStore.reset();
    Session.instance.email = me;
    GeolocatorPlatform.instance = FakeGeo();
    SosLocation.instance.reset();
  });

  ApiClient api({String status = 'reported'}) => ApiClient(
    client: MockClient(
      (req) async => http.Response(
        jsonEncode({
          'id': 'a1',
          'designation': 'Area 1.2',
          'status': status,
          'report_count': 3,
          'centroid_lat': 14.54,
          'centroid_lng': 121.0,
        }),
        200,
      ),
    ),
  );

  Widget status({String state = 'reported'}) => ReportStatusScreen.of(
    ActiveReport(
      owner: me,
      reportId: 'r1',
      areaId: 'a1',
      designation: 'Area 1.2',
      lat: 14.54,
      lng: 121.0,
      submittedAt: DateTime.now(),
      agencies: const ['fire_volunteer'],
    ),
    api: api(status: state),
  );

  /// Opens [screen] on a phone of [size]; how far it scrolls.
  Future<double> open(WidgetTester tester, Size size, Widget screen) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: screen));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    return tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .maxScrollExtent;
  }

  /// The ring's width, or null when it stepped aside.
  double? ring(WidgetTester tester) {
    final ring = find.byKey(ReportStatusScreen.ringKey);
    return ring.evaluate().isEmpty ? null : tester.getSize(ring).width;
  }

  const phones = [
    Size(360, 600),
    Size(360, 690),
    Size(402, 778),
    Size(412, 850),
    Size(402, 874),
  ];

  for (final phone in phones) {
    testWidgets('"Getting you help" fits a ${phone.width.round()} × '
        '${phone.height.round()} phone', (tester) async {
      expect(await open(tester, phone, status()), 0);
      expect(find.text('GETTING YOU HELP'), findsOneWidget);
      expect(find.textContaining('ENCRYPTED'), findsNothing);
      expect(
        find.text('Something else? Call a hotline').hitTestable(),
        findsOneWidget,
      );
    });

    testWidgets('"Fire out" fits a ${phone.width.round()} × '
        '${phone.height.round()} phone', (tester) async {
      expect(await open(tester, phone, status(state: 'fire_out')), 0);
      expect(find.text('FIRE OUT'), findsWidgets);
      expect(find.text('DONE').hitTestable(), findsOneWidget);
    });

    testWidgets('"What are we sending?" fits a ${phone.width.round()} × '
        '${phone.height.round()} phone', (tester) async {
      expect(await open(tester, phone, SosReportScreen(photoBytes: kPixel)), 0);
      expect(find.text('REPORT A FIRE'), findsOneWidget);
      expect(find.text('SEND REPORT').hitTestable(), findsOneWidget);
    });
  }

  testWidgets('the ring takes the room there is, and never leaves', (
    tester,
  ) async {
    final sizes = <double?>[];
    var folded = false;
    for (final phone in phones) {
      await open(tester, phone, status());
      sizes.add(ring(tester));
      if (phone == phones.first) {
        folded = find.text('Photo and GPS stored').evaluate().isEmpty;
      }
    }
    // v1.12.61, "don't remove that circle with percentage": on a short
    // phone the finished steps fold to leave it its room.
    expect(folded, isTrue);
    for (final size in sizes) {
      expect(size, isNotNull);
      expect(size, greaterThanOrEqualTo(72));
    }
    expect(find.text('Waiting to be accepted'), findsOneWidget);
    // The tallest: Figma CIT-08's 120.
    expect(sizes.last, 120);
    // The figure is always there; the stage under it once there is room.
    expect(find.text('60%'), findsOneWidget);
    expect(find.text('CONFIRMING'), findsOneWidget);
  });

  testWidgets('the photo takes the room there is: 180 in the frame', (
    tester,
  ) async {
    double photo() => tester
        .getSize(find.bySemanticsLabel(RegExp('^Photo of the scene')).first)
        .height;
    await open(tester, phones.last, SosReportScreen(photoBytes: kPixel));
    expect(photo(), 180); // Figma CIT-07
    await open(tester, phones.first, SosReportScreen(photoBytes: kPixel));
    expect(photo(), inInclusiveRange(72, 179));
  });

  // v2.0.16: the tab bar covered half of the warning on a short phone. The
  // dial gives way to the words now.
  group('the SOS page', () {
    Future<double> sos(
      WidgetTester tester,
      Size phone, {
      AppLanguage language = AppLanguage.en,
      double text = 1,
    }) {
      LanguageChoice.current.value = language;
      addTearDown(() => LanguageChoice.current.value = AppLanguage.en);
      // The phone's own bars, with its three buttons at the foot.
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
      tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 48);
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      return open(tester, phone, const HomeScreen());
    }

    final page = find.byType(SingleChildScrollView);
    final warning = find.byType(InlineAlert);
    Finder readout() => find.text(t('Hold 2 seconds to send'));

    /// The button's face, 200 px across in Figma, as the waves begin at it.
    Rect face(WidgetTester tester) =>
        tester.getRect(find.byKey(const ValueKey('sos-waves')));

    for (final language in AppLanguage.values) {
      for (final phone in const [
        Size(360, 640),
        Size(360, 690),
        Size(375, 667),
        Size(360, 800),
        Size(402, 874),
      ]) {
        testWidgets('shows its whole warning on a ${phone.width.round()} × '
            '${phone.height.round()} phone (${language.name})', (tester) async {
          expect(await sos(tester, phone, language: language), 0);
          final room = tester.getRect(page);
          final card = tester.getRect(warning);
          expect(card.bottom, lessThanOrEqualTo(room.bottom - 16));
          // In the middle of the room there is.
          expect(
            tester.getRect(find.byType(StatusBadge)).top - room.top,
            moreOrLessEquals(room.bottom - card.bottom, epsilon: 0.5),
          );
          // The button gives way, and stays the largest thing to press.
          expect(face(tester).width, inInclusiveRange(110, 200));
          // Its words do not, and nothing runs into them.
          final words = tester.getRect(readout());
          expect(words.height, 15);
          expect(words.top, greaterThan(face(tester).bottom + 24));
          expect(
            card.top - words.bottom,
            moreOrLessEquals(12 + 25 * face(tester).width / 200, epsilon: 0.5),
          );
        });
      }
    }

    testWidgets('is as Figma draws it where there is room', (tester) async {
      await sos(tester, const Size(402, 874));
      expect(face(tester).size, const Size.square(200));
      expect(tester.getRect(readout()).top, face(tester).bottom + 44);
      // 8 px and the 4 px bar under the words, then 9 and 16.
      expect(
        tester.getRect(warning).top,
        tester.getRect(readout()).bottom + 37,
      );
    });

    testWidgets('is smaller on a narrow phone, with its words in full size', (
      tester,
    ) async {
      await sos(tester, const Size(360, 800));
      expect(face(tester).width, moreOrLessEquals(200 * 312 / 354));
    });

    testWidgets('scrolls where even the smallest dial leaves no room', (
      tester,
    ) async {
      final over = await sos(
        tester,
        const Size(360, 640),
        language: AppLanguage.tl,
        text: 1.3,
      );
      expect(over, greaterThan(0));
      expect(face(tester).width, moreOrLessEquals(90, epsilon: 0.1));
      await tester.drag(page, const Offset(0, -300));
      await tester.pump();
      expect(
        tester.getRect(warning).bottom,
        lessThanOrEqualTo(tester.getRect(page).bottom),
      );
    });
  });

  testWidgets('a very short phone scrolls rather than cut anything off', (
    tester,
  ) async {
    final over = await open(
      tester,
      const Size(320, 480),
      SosReportScreen(photoBytes: kPixel),
    );
    expect(over, greaterThan(0));
    await tester.scrollUntilVisible(
      find.text('SEND REPORT'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('SEND REPORT').hitTestable(), findsOneWidget);
  });
}
