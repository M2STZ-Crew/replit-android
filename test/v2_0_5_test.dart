import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/models/area_view.dart';
import 'package:replit/models/post_incident_report.dart';
import 'package:replit/models/water_source.dart';
import 'package:replit/screens/area_detail_screen.dart';
import 'package:replit/screens/change_password_screen.dart';
import 'package:replit/screens/delete_account_screen.dart';
import 'package:replit/screens/edit_profile_screen.dart';
import 'package:replit/screens/help_center_screen.dart';
import 'package:replit/screens/my_reports_screen.dart';
import 'package:replit/screens/notifications_screen.dart';
import 'package:replit/screens/phone_verify_screen.dart';
import 'package:replit/screens/verification_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/app_icons.dart';
import 'package:replit/widgets/coordinator_kit.dart';
import 'package:replit/widgets/design.dart';
import 'package:replit/widgets/field_ops.dart';
import 'package:replit/widgets/map_cards.dart';

import 'real_font.dart';

/// v2.0.5 (25 Dec 2026): "look at that bell icon, it is too big. why the
/// design is inconsistent?" Profile's own rows are in profile_test.dart; the
/// pages Profile opens are here.
void main() {
  String daysAgo(int days) => DateTime.now()
      .toUtc()
      .subtract(Duration(days: days, minutes: 5))
      .toIso8601String();

  Map<String, dynamic> report(String id, String status, {int days = 0}) => {
    'id': id,
    'device_lat': 14.5378,
    'device_lng': 121.0014,
    'selected_agencies': ['fire_volunteer'],
    'gps_discrepancy_flag': false,
    'created_at': daysAgo(days),
    'area_id': 'a-$id',
    'area_designation': 'Near Tramo Street',
    'area_status': status,
    'area_alarm_level': null,
    'area_confidence_band': 'high',
  };

  ApiClient api() => ApiClient(
    client: MockClient((req) async {
      final body = switch (req.url.path) {
        '/notifications' => [
          {
            'id': 'n1',
            'type': 'fire_alert',
            'title': 'Fire reported near you',
            'body': 'F. Victor Street, 80 m away.',
            'data': {'area_id': 'a1'},
            'is_read': false,
            'created_at': daysAgo(0),
          },
          {
            'id': 'n2',
            'type': 'test',
            'title': 'RepLiT test',
            'body': 'Push notifications are working.',
            'data': <String, dynamic>{},
            'is_read': true,
            'created_at': daysAgo(3),
          },
        ],
        '/reports/mine' => [
          report('r1', 'en_route'),
          report('r2', 'closed', days: 40),
          report('r3', 'rejected', days: 41),
          report('r4', 'declined', days: 42),
        ],
        '/verification/status' => {
          'verified_percent': 10,
          'badge': 'orange',
          'channels': [
            {'type': 'email', 'status': 'verified'},
          ],
        },
        _ => <String, dynamic>{},
      };
      return http.Response(
        jsonEncode(body),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }),
  );

  Future<void> pump(
    WidgetTester tester,
    Widget page, {
    double width = 402,
    double height = 874,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: page));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  // Widths are the phone's, not the test font's.
  setUpAll(loadAppFont);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final pages = <String, Widget Function()>{
    'VERIFY YOUR ACCOUNT': () => VerificationScreen(api: api()),
    'DELETE MY ACCOUNT': () => DeleteAccountScreen(api: api()),
    'CHANGE PASSWORD': () => ChangePasswordScreen(api: api()),
    'EDIT PROFILE': () => const EditProfileScreen(),
    'YOUR REPORTS': () => MyReportsScreen(api: api()),
    'HELP CENTER': () => const HelpCenterScreen(),
    'VERIFY YOUR NUMBER': () => PhoneVerifyScreen(api: api()),
    // An eyebrow says how many are unread, so its title is lower.
    'NOTIFICATIONS': () => NotificationsScreen(api: api()),
  };

  group('every page a citizen opens from Profile starts the same way', () {
    for (final MapEntry(key: title, value: page) in pages.entries) {
      testWidgets(title, (tester) async {
        await pump(tester, page());
        expect(tester.takeException(), isNull);

        // Back alone on its line, 26 px down, at the page's edge.
        final back = tester.getRect(find.byType(BackWell));
        expect(back, const Rect.fromLTWH(24, 26, 48, 48));

        // The title in Heading 1 under it.
        final header = find.byType(PageHeader);
        final heading = find.descendant(of: header, matching: find.text(title));
        expect(heading, findsOneWidget);
        expect(tester.widget<Text>(heading).style!.fontSize, 28);
        expect(tester.getTopLeft(heading).dx, 24);
        if (title != 'NOTIFICATIONS') {
          expect(tester.getTopLeft(heading).dy, back.bottom + 20);
        }

        // One icon square in the whole app: 40 px, radius 8.
        expect(find.byType(IconWell), findsNothing);
      });
    }

    testWidgets('a coordinator\'s Alerts has the header of their other pages', (
      tester,
    ) async {
      await pump(tester, NotificationsScreen(api: api(), staff: true));
      expect(find.byType(DetailHeader), findsOneWidget);
      expect(find.text('ALERTS'), findsOneWidget);
      expect(find.text('NOTIFICATIONS'), findsNothing);
      expect(find.text('Mark all read'), findsOneWidget);
    });
  });

  group('Notifications', () {
    testWidgets('its rows are the rows of Profile', (tester) async {
      await pump(tester, NotificationsScreen(api: api()));
      final pal = AppPalette.dark;
      expect(find.byType(IconPlate), findsNWidgets(2));
      for (final plate in find.byType(IconPlate).evaluate()) {
        expect(plate.size, const Size(40, 40));
        expect(
          tester.getTopLeft(find.byWidget(plate.widget)).dx,
          24 + 1 + 14,
          reason: 'inside the card\'s edge, as in a ListRow',
        );
      }
      expect(
        tester
            .widget<Text>(find.text('Fire reported near you'))
            .style!
            .fontSize,
        15,
      );
      // Only one of the two opens something; its arrow is Profile's.
      final arrow = tester.widget<Icon>(find.byKey(const ValueKey('opens')));
      expect((arrow.size, arrow.color), (20, pal.onBackground));
    });
  });

  group('Your reports', () {
    /// The card a status word is on.
    Rect cardOf(WidgetTester tester, String word) => tester.getRect(
      find
          .ancestor(
            of: find.widgetWithText(Tag, word),
            matching: find.byType(Panel),
          )
          .first,
    );

    for (final (language, words) in [
      (AppLanguage.en, ['On the way', 'Fire out', 'Not confirmed']),
      (AppLanguage.tl, null),
    ]) {
      testWidgets('each status stands at its card\'s edge ($language)', (
        tester,
      ) async {
        addTearDown(LanguageChoice.reset);
        await LanguageChoice.set(language);
        for (final width in <double>[402, 360]) {
          await pump(
            tester,
            MyReportsScreen(api: api()),
            width: width,
            height: 1200,
          );
          expect(tester.takeException(), isNull);
          final tags = find.byType(Tag);
          expect(tags, findsNWidgets(4));
          // "Walang nakitang sunog" used to be smaller than its neighbours.
          if (width == 402) {
            expect({
              for (final e in tags.evaluate())
                tester.getRect(find.byWidget(e.widget)).height.round(),
            }, hasLength(1));
          }
          for (final e in tags.evaluate()) {
            final tag = tester.getRect(find.byWidget(e.widget));
            expect(
              tag.right,
              moreOrLessEquals(width - 24 - 17, epsilon: 1.5),
              reason: '${(e.widget as Tag).text} at $width',
            );
          }
          for (final word in words ?? const <String>[]) {
            expect(cardOf(tester, word).width, width - 48);
          }
        }
      });
    }

    testWidgets('a fire that is out says so once', (tester) async {
      await pump(tester, MyReportsScreen(api: api()));
      expect(find.text('Fire out'), findsOneWidget);
      expect(find.text('FIRE OUT'), findsNothing);
    });

    testWidgets('one that ended without a fire is grey', (tester) async {
      await pump(tester, MyReportsScreen(api: api()));
      final plates = [
        for (final e in find.byType(IconPlate).evaluate())
          (e.widget as IconPlate).tint,
      ];
      expect(plates, [AppPalette.dark.live, AppPalette.dark.ok, null, null]);
    });

    testWidgets('every month is headed alike', (tester) async {
      await pump(tester, MyReportsScreen(api: api()));
      final colours = {
        for (final e in find.byType(Eyebrow).evaluate())
          (e.widget as Eyebrow).color,
      };
      expect(colours, {AppPalette.dark.muted});
    });
  });

  group('forms', () {
    for (final filled in [true, false]) {
      testWidgets('Edit profile: four fields of one height, filled: $filled', (
        tester,
      ) async {
        await pump(
          tester,
          EditProfileScreen(
            fullName: filled ? 'Maria Santos' : null,
            mobile: filled ? '+639171234567' : null,
            dateOfBirth: filled ? '1998-04-12' : null,
            gender: filled ? 'Female' : null,
          ),
        );
        final fields = find.byType(InputDecorator);
        expect(fields, findsNWidgets(4));
        expect(
          {for (final e in fields.evaluate()) e.size},
          {const Size(402 - 48, 54)},
        );
        for (final label in [
          'Full name',
          'Mobile number',
          'Date of birth',
          'Gender',
        ]) {
          expect(
            find.widgetWithText(LabeledField, label),
            findsOneWidget,
            reason: label,
          );
        }
        // It was drawn in the phone's own font, not the app's.
        final shown = tester.widget<DropdownButton<String>>(
          find.byType(DropdownButton<String>),
        );
        expect(shown.style!.fontFamily, kAppFont);
      });
    }

    testWidgets('the date of birth opens the calendar', (tester) async {
      await pump(tester, const EditProfileScreen());
      await tester.tap(find.text('mm/dd/yyyy'));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
    });

    testWidgets('Show passwords shows all three', (tester) async {
      await pump(tester, ChangePasswordScreen(api: api()));
      bool hidden() => tester
          .widgetList<TextField>(find.byType(TextField))
          .every((f) => f.obscureText);
      expect(hidden(), isTrue);
      await tester.tap(find.text('Show passwords'));
      await tester.pump();
      expect(
        tester
            .widgetList<TextField>(find.byType(TextField))
            .any((f) => f.obscureText),
        isFalse,
      );
    });
  });

  // Found trying 2.0.4: "Near M. H. del Pilar St., Santo Tomas, Pasig ·
  // Pasig". The server's name has the barangay and city in it, and staff
  // pages added the phone's own words for them.
  group('where a fire is', () {
    AreaView fire(String name, [String? line]) => AreaView({
      'id': 'a1',
      'designation': name,
      'place_line': ?line,
      'centroid_lat': 14.5644,
      'centroid_lng': 121.0810,
    });
    final pasig = fire(
      'Near M. H. del Pilar St., Santo Tomas, Pasig',
      'Near M. H. del Pilar Street, Santo Tomas, Pasig',
    );
    final tondo = fire(
      'Concha St. corner Camba St., Brgy 70, Tondo (2)',
      'Concha Street corner Camba Street, Barangay 70 Zone 6, Tondo, Manila '
          '(2)',
    );
    // What the phone's geocoder answered there.
    const lookup = PlaceName(place: 'Pasig');

    tearDown(LanguageChoice.reset);

    test('its barangay and city are said once', () {
      expect(
        cardPlace(pasig, lookup),
        'Near M. H. del Pilar Street — Santo Tomas, Pasig',
      );
      expect(
        placeEyebrow(pasig, lookup),
        'Near M. H. del Pilar Street · Santo Tomas, Pasig',
      );
      expect(pasig.place?.street, 'M. H. del Pilar Street');
      expect(pasig.place?.line, 'M. H. del Pilar Street, Santo Tomas, Pasig');
    });

    test('a corner keeps both streets on a card, and goes by its first', () {
      expect(
        cardPlace(tondo, lookup),
        'Concha Street corner Camba Street — Barangay 70 Zone 6, Tondo, '
        'Manila (2)',
      );
      expect(tondo.place?.street, 'Concha Street');
      expect(tondo.place?.place, 'Barangay 70 Zone 6, Tondo, Manila');
    });

    test('a street with a comma in it stays whole', () {
      final blvd = fire(
        'Near John Gokongwei, Jr. Blvd., Ugong, Pasig',
        'Near John Gokongwei, Jr. Boulevard, Ugong, Pasig',
      );
      expect(
        cardPlace(blvd, lookup),
        'Near John Gokongwei, Jr. Boulevard — Ugong, Pasig',
      );
      expect(blvd.place?.street, 'John Gokongwei, Jr. Boulevard');
      expect(blvd.place?.place, 'Ugong, Pasig');
    });

    test('with no street near it, the barangay stands alone', () {
      final pasay = fire('Brgy 76, Pasay', 'Barangay 76 Zone 10, Pasay');
      expect(cardPlace(pasay, lookup), 'Barangay 76 Zone 10, Pasay');
      expect(pasay.place?.street, isNull);
      expect(pasay.place?.line, 'Barangay 76 Zone 10, Pasay');
      final quiapo = fire(
        'Brgy 391, Quiapo',
        'Barangay 391 Zone 40, Quiapo, Manila',
      );
      expect(cardPlace(quiapo, lookup), 'Barangay 391 Zone 40, Quiapo, Manila');
      expect(quiapo.place?.street, isNull);
    });

    test('a name with no place in it still gets the phone\'s words', () {
      const bacoor = PlaceName(street: 'Aguinaldo Highway', place: 'Bacoor');
      for (final name in [
        'Near Aguinaldo Highway',
        '14.4590° N, 120.9390° E',
        'Area 1.2',
      ]) {
        expect(fire(name, name).place, isNull);
        expect(cardPlace(fire(name, name), bacoor), '$name — Bacoor');
      }
    });

    test('Tagalog says "Malapit sa"', () {
      LanguageChoice.current.value = AppLanguage.tl;
      expect(
        cardPlace(pasig, lookup),
        'Malapit sa M. H. del Pilar Street — Santo Tomas, Pasig',
      );
    });

    test('the phone looks nothing up that the server said', () async {
      addTearDown(PlaceNames.clear);
      PlaceNames.clear();
      final before = PlaceNames.lookUp;
      addTearDown(() => PlaceNames.lookUp = before);
      PlaceNames.lookUp = (_, _) => fail('the server said it');
      expect((await placeOf(pasig)).street, 'M. H. del Pilar Street');
      PlaceNames.lookUp = (_, _) async => lookup;
      expect((await placeOf(fire('Near Aguinaldo Highway'))).place, 'Pasig');
    });

    testWidgets('a citizen\'s page is headed by its street alone', (
      tester,
    ) async {
      await pump(
        tester,
        AreaDetailScreen(
          areaId: 'a1',
          here: const LatLng(14.5647, 121.0810),
          api: ApiClient(
            client: MockClient(
              (req) async => http.Response(
                jsonEncode(
                  req.url.path.endsWith('/reports/mine')
                      ? <Object>[]
                      : {...pasig.raw, 'status': 'verified', 'report_count': 1},
                ),
                200,
              ),
            ),
          ),
        ),
      );
      expect(find.text('M. H. DEL PILAR STREET'), findsOneWidget);
      expect(find.text(pasig.placeLine!), findsOneWidget);
    });
  });

  // Narrow phones cut "Brgy 391, Quiapo" off a corner's name, and that is what
  // tells it from the fire on the other side of the street.
  testWidgets('the longest name a fire has had is never cut, at 360 px', (
    tester,
  ) async {
    const name = 'Bilibid Viejo St. corner Progreso St., Brgy 391, Quiapo (2)';
    const place =
        'Bilibid Viejo Street corner Progreso Street — Barangay 391 Zone 40, '
        'Quiapo, Manila (2)';
    await pump(
      tester,
      Scaffold(
        body: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          children: [
            const DetailHeader(
              title: 'Merge these incidents?',
              subtitle: '$name has grown to within 80 m of $name.',
            ),
            const AreaCard(
              status: 'reported',
              title: 'Fire report',
              place: place,
            ),
            const MapRow(
              icon: AppIcons.localFireDepartment,
              tint: AppColors.accent,
              title: name,
              line: '3 reports',
              signal: AreaSignal(
                status: 'reported',
                band: 'medium',
                reports: 3,
              ),
            ),
            const ListRow(
              title: '$name · Fire out, report filed',
              subtitle: 'Electrical fire · yesterday 12:58 PM',
            ),
            AppButton('Merge into $name', run: true, onPressed: () {}),
            AppButton('Open', run: true, onPressed: () {}),
            AppButton('Open', onPressed: () {}),
          ],
        ),
      ),
      width: 360,
      height: 1400,
    );
    expect(tester.takeException(), isNull);
    final cut = [
      for (final one in find.byType(RichText).evaluate())
        if (one.renderObject case final RenderParagraph text
            when text.didExceedMaxLines)
          text.text.toPlainText(),
    ];
    expect(cut, isEmpty);
    // Only the button with a long name grows.
    expect(
      [
        for (final one in find.byType(AppButton).evaluate())
          one.size!.height > 56 ? 'taller' : '${one.size!.height.round()}',
      ],
      ['taller', '56', '54'],
    );
  });

  // The same run: the CIAR said "Water from Pasig City was used", and the
  // list to pick from said "Fire hydrant" twice in each row.
  group('a hydrant with no name of its own', () {
    const fire = LatLng(14.5644, 121.0810);
    WaterSource hydrant({String? code, String? address}) => WaterSource(
      kind: WaterKind.hydrant,
      id: 'h1',
      point: const LatLng(14.5664, 121.0810),
      row: {'id': 'h1', 'code': ?code, 'address': ?address},
    );
    String recorded(WaterSource source, {LatLng? at = fire}) =>
        WaterUsed.fromSource(source, fire: at).name;

    test('goes into the CIAR by how far it is from the fire', () {
      expect(
        recorded(hydrant(address: 'Pasig City')),
        'Fire hydrant, 221 m from the fire',
      );
      expect(recorded(hydrant(code: 'H-074')), 'H-074, 221 m from the fire');
      expect(
        recorded(hydrant(address: 'Pasig City'), at: null),
        'Fire hydrant · Pasig City',
      );
      // The record is in English on a phone in Tagalog.
      LanguageChoice.current.value = AppLanguage.tl;
      addTearDown(LanguageChoice.reset);
      expect(
        recorded(hydrant(address: 'Pasig City')),
        'Fire hydrant, 221 m from the fire',
      );
    });

    test('one with a street goes by it', () {
      const address = 'Barangay 76, Bayshore Avenue, Pasay City';
      final one = hydrant(address: address);
      expect(one.listTitle, 'Fire hydrant · Bayshore Avenue');
      expect(recorded(one), 'Fire hydrant · $address');
      expect(
        recorded(hydrant(code: 'H-074', address: 'Taft Avenue, Pasay City')),
        'H-074 · Taft Avenue, Pasay City',
      );
      expect(
        hydrant(address: 'Barangay 183, Pasay City').listTitle,
        'Fire hydrant · Barangay 183',
      );
    });

    testWidgets('is a fire hydrant once in the list', (tester) async {
      await pump(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: waterSourceChoices(
                context,
                sources: [
                  hydrant(address: 'Pasig City'),
                  WaterSource(
                    kind: WaterKind.water,
                    id: 'w1',
                    point: fire,
                    row: const {'id': 'w1', 'name': 'Parian Creek'},
                  ),
                ],
                fire: fire,
                onPick: (_) {},
              ),
            ),
          ),
        ),
      );
      expect(find.text('Fire hydrant'), findsOneWidget);
      expect(find.text('221 m from the fire'), findsOneWidget);
      expect(find.text('Parian Creek'), findsOneWidget);
      expect(find.text('Body of water · 0 m from the fire'), findsOneWidget);
    });
  });

  testWidgets('a question in Help center opens on its answer', (tester) async {
    await pump(tester, const HelpCenterScreen());
    const answer = 'Tap a shelter on the map for directions to it.';
    expect(find.text(answer), findsNothing);
    await tester.tap(find.text('How do I find a safe area?'));
    await tester.pumpAndSettle();
    expect(find.text(answer), findsOneWidget);
    final arrow = find.descendant(
      of: find.ancestor(
        of: find.text('How do I find a safe area?'),
        matching: find.byType(Panel),
      ),
      matching: find.byType(AnimatedRotation),
    );
    expect(tester.widget<AnimatedRotation>(arrow).turns, 0.5);
    expect(
      tester
          .widget<Icon>(
            find.descendant(
              of: arrow,
              matching: find.byIcon(AppIcons.keyboardArrowDown),
            ),
          )
          .size,
      20,
    );
  });
}
