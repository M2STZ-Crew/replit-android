import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/i18n/i18n.dart';
import 'package:replit/navigation/nav_route.dart';
import 'package:replit/navigation/routing_service.dart';
import 'package:replit/navigation/voice_guide.dart';
import 'package:replit/screens/directions_screen.dart';
import 'package:replit/store_build.dart';
import 'package:replit/theme.dart';
import 'package:replit/updates/app_updates.dart';
import 'package:replit/updates/update_banner.dart';
import 'package:replit/updates/update_nudge.dart';
import 'package:replit/widgets/coordinator_kit.dart';
import 'package:replit/widgets/design.dart';
import 'package:replit/widgets/rate_replit.dart';
import 'package:replit/widgets/whole_words.dart';

import 'navigation_test.dart' as nt;
import 'real_font.dart';

/// No word is cut or broken on a phone 360 wide, the size of most Android
/// phones, in either language (v2.0.2). Figma's frames are 402 wide and in
/// English, where these all fit; they are drawn in the app's own typeface
/// here, as the letters' widths are the point.
void main() {
  setUpAll(loadAppFont);
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(LanguageChoice.reset);

  Future<void> show(WidgetTester tester, Widget child, {double width = 312}) =>
      tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: width, child: child),
            ),
          ),
        ),
      );

  RenderParagraph drawn(WidgetTester tester, String words) =>
      tester.renderObject(
        find.descendant(
          of: find.text(words),
          matching: find.byType(RichText),
          matchRoot: true,
        ),
      );

  /// Every letter is on the screen, and no word runs over two lines.
  void expectWhole(WidgetTester tester, String words) {
    final text = drawn(tester, words);
    expect(text.didExceedMaxLines, isFalse, reason: '"$words" is cut');
    expect(
      text.size.width + 0.01,
      greaterThanOrEqualTo(text.getMinIntrinsicWidth(double.infinity)),
      reason: '"$words" is broken in the middle of a word',
    );
  }

  group('WholeWords', () {
    const style = TextStyle(
      fontFamily: kAppFont,
      fontSize: 12,
      fontWeight: FontWeight.w700,
    );

    testWidgets('leaves a text that fits as it is', (tester) async {
      await show(
        tester,
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('To decide', key: ValueKey('plain'), style: style),
            WholeWords(child: Text('To decide', style: style)),
          ],
        ),
      );
      expect(
        tester.getSize(find.byType(WholeWords)),
        tester.getSize(find.byKey(const ValueKey('plain'))),
      );
    });

    testWidgets('wraps between words, at full size', (tester) async {
      await show(
        tester,
        const WholeWords(child: Text('Kailangan ng tulong', style: style)),
        width: 70,
      );
      expectWhole(tester, 'Kailangan ng tulong');
      expect(tester.getSize(find.byType(WholeWords)).width, 70);
      expect(
        tester.getRect(find.text('Kailangan ng tulong')).height,
        tester.getSize(find.byType(WholeWords)).height,
      );
    });

    testWidgets('draws a word too long for its box smaller, not broken', (
      tester,
    ) async {
      await show(
        tester,
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            WholeWords(child: Text('Tinanggihan', style: style)),
            Text('Tinanggihan', key: ValueKey('plain'), style: style),
          ],
        ),
        width: 50,
      );
      final box = tester.getRect(find.byType(WholeWords));
      expect(box.width, closeTo(50, 1));
      expect(
        box.height,
        lessThan(tester.getSize(find.byKey(const ValueKey('plain'))).height),
        reason: 'one line, a little smaller; the plain one is two',
      );
      // Drawn inside its box, where it is also found and tapped.
      final words = tester.getRect(
        find.descendant(
          of: find.byType(WholeWords),
          matching: find.byType(RichText),
        ),
      );
      expect(words.width, closeTo(box.width, 0.5));
      expect(words.topLeft, box.topLeft);
    });

    testWidgets('a row as tall as its tallest box can hold it', (tester) async {
      await show(
        tester,
        const IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: WholeWords(child: Text('Tinanggihan'))),
              Expanded(child: WholeWords(child: Text('Kailangan ng tulong'))),
              Expanded(child: Text('Ligtas')),
            ],
          ),
        ),
        width: 180,
      );
      expect(tester.takeException(), isNull);
      expectWhole(tester, 'Tinanggihan');
      expectWhole(tester, 'Kailangan ng tulong');
    });
  });

  group('on a 360-wide phone', () {
    const phone = 360.0 - 2 * 24;

    testWidgets('a count tile keeps its label', (tester) async {
      for (final label in ['Tinanggihan', 'Tinanggap na', 'Ipapasya']) {
        await show(
          tester,
          CountSegment(
            count: 1,
            label: label,
            tone: SegmentTone.attention,
            selected: true,
            onTap: () {},
          ),
          width: (phone - 16) / 3,
        );
        expectWhole(tester, label);
      }
    });

    testWidgets('a button keeps every word, off its edges', (tester) async {
      const words = 'TANGGIHAN ANG MALAPIT SA F. VICTOR STREET';
      await show(
        tester,
        const AppButton('Tanggihan ang Malapit sa F. Victor Street'),
        width: phone,
      );
      expectWhole(tester, words);
      final button = tester.getRect(find.byType(AppButton));
      final text = tester.getRect(find.text(words));
      expect(text.left - button.left, greaterThanOrEqualTo(8));
      expect(button.right - text.right, greaterThanOrEqualTo(8));
    });

    testWidgets('a list row keeps an address whole, and a corner’s name', (
      tester,
    ) async {
      const mail = 'mbautista.firres@replit.com';
      const corner = 'H-074 · Taft Avenue corner F. Victor Street';
      await show(
        tester,
        const Column(
          children: [
            ListRow(
              leading: SizedBox.square(dimension: 40),
              title: mail,
              trailing: SizedBox.square(dimension: 20),
            ),
            ListRow(
              leading: SizedBox.square(dimension: 40),
              title: corner,
              trailing: SizedBox(width: 96, child: RowValue('Non-functional')),
            ),
          ],
        ),
        width: phone,
      );
      expectWhole(tester, mail);
      expectWhole(tester, corner);
    });

    for (final lang in AppLanguage.values) {
      testWidgets('the review row and sheet fit (${lang.name})', (
        tester,
      ) async {
        LanguageChoice.current.value = lang;
        StoreBuild.playOverride = true;
        addTearDown(() => StoreBuild.playOverride = null);
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await show(
          tester,
          Column(
            children: [
              const RateRow(),
              Builder(
                builder: (context) => TextButton(
                  onPressed: () => RateRepLiT.ask(context),
                  child: const Text('ask'),
                ),
              ),
            ],
          ),
          width: 360 - 2 * 20,
        );
        expectWhole(tester, t('Rate RepLiT'));
        expectWhole(tester, t('Opens Google Play'));
        await tester.tap(find.text('ask'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expectWhole(tester, t('Your review helps others find it.'));
        expectWhole(tester, t('Open Google Play').toUpperCase());
        expectWhole(tester, t('Not now').toUpperCase());
      });
    }

    // v2.0.18: on the file of the old download page.
    for (final lang in AppLanguage.values) {
      testWidgets('"outdated" and the way to Google Play fit (${lang.name})', (
        tester,
      ) async {
        LanguageChoice.current.value = lang;
        StoreBuild.playOverride = false;
        UpdateNudge.outdated.value = true;
        addTearDown(() {
          StoreBuild.playOverride = null;
          UpdateNudge.reset();
        });
        tester.view.physicalSize = const Size(360, 690);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await show(
          tester,
          Column(
            children: [
              const UpdateBanner(),
              Builder(
                builder: (context) => TextButton(
                  onPressed: () => showUpdateSheet(context),
                  child: const Text('ask'),
                ),
              ),
            ],
          ),
          width: 360 - 2 * 16,
        );
        expect(tester.takeException(), isNull);
        expectWhole(tester, t('This RepLiT is outdated'));
        expectWhole(
          tester,
          t(
            'On Google Play, tap Uninstall, then Install. Your account and '
            'reports stay.',
          ),
        );
        expectWhole(tester, t('Open Google Play').toUpperCase());

        UpdateNudge.outdated.value = false;
        await tester.pump();
        await tester.tap(find.text('ask'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        for (final text in [
          'This RepLiT is outdated',
          'The new one is on Google Play. Your account and reports stay.',
          'Tap Open Google Play.',
          "On RepLiT's page, tap Uninstall, then Install.",
          'Open RepLiT and sign in with the same email and password.',
        ]) {
          expectWhole(tester, t(text));
        }
        expectWhole(tester, t('Open Google Play').toUpperCase());
      });
    }

    testWidgets('the turn names its street', (tester) async {
      GeolocatorPlatform.instance = _StartGeo();
      const street = 'Turn right onto Epifanio de los Santos Avenue';
      await tester.pumpWidget(
        _directions(tester, 'Epifanio de los Santos Avenue'),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.tap(find.text('START'));
      await tester.pump(const Duration(milliseconds: 300));
      expectWhole(tester, street);
    });
  });

  group('the crew’s progress rail', () {
    for (final lang in AppLanguage.values) {
      for (final width in const [272.0, 312.0, 354.0, 366.0]) {
        testWidgets('names every step at ${width.round()} (${lang.name})', (
          tester,
        ) async {
          LanguageChoice.current.value = lang;
          for (final resident in const [false, true]) {
            await show(
              tester,
              LifecycleRail(status: 'arrived', resident: resident),
              width: width,
            );
            expect(tester.takeException(), isNull);
            for (final step in LifecycleRail.steps) {
              // The crews say "Fire out" in Tagalog too; residents read
              // "Patay na ang sunog".
              expectWhole(
                tester,
                step == 'Fire out' && !resident ? step : t(step),
              );
            }
          }
        });
      }
    }

    testWidgets('keeps Figma’s widths where every name fits them', (
      tester,
    ) async {
      await show(
        tester,
        const LifecycleRail(status: 'arrived'),
        width: 402 - 2 * 24,
      );
      final acknowledged = tester.getRect(find.text('Acknowledged'));
      final next = tester.getRect(find.text('On route'));
      expect(next.left - acknowledged.left, 85);
    });
  });
}

/// The walk to a shelter, 1 km up the road and right onto [street].
Widget _directions(WidgetTester tester, String street) {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final turn = nt.at(1000);
  final end = nt.at(1000, east: 1000);
  return MaterialApp(
    theme: buildAppTheme(),
    home: DirectionsScreen(
      destLat: end.latitude,
      destLng: end.longitude,
      destName: 'Pasay Sports Complex',
      originLat: _start.latitude,
      originLng: _start.longitude,
      voice: _Quiet(),
      fetchRoute: (from, to, {headingDeg}) async => RouteSet(
        routes: parseRoutes(
          nt.answer([
            (
              points: [from, turn, end],
              steps: [
                nt.step('depart', from, distance: 1000, duration: 720),
                nt.step(
                  'turn',
                  turn,
                  modifier: 'right',
                  name: street,
                  distance: 1000,
                  duration: 720,
                ),
                nt.step('arrive', end),
              ],
              duration: 1440.0,
              summary: '',
              congestion: null,
              typical: null,
            ),
          ]),
        ),
        provider: 'mapbox',
        trafficAware: false,
      ),
    ),
  );
}

const _start = LatLng(14.5378, 121.0014);

/// A phone standing at the start with a 5 m fix.
class _StartGeo extends GeolocatorPlatform {
  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => Position(
    latitude: _start.latitude,
    longitude: _start.longitude,
    timestamp: DateTime.now(),
    accuracy: 5,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

class _Quiet extends VoiceGuide {
  @override
  Future<void> speak(String text) async {}

  @override
  Future<void> stop() async {}
}
