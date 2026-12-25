import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/models/field_ops.dart';
import 'package:replit/screens/coordinator/area_decision_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/design.dart';
import 'package:replit/widgets/field_ops.dart';

/// v2.0.7 (25 Dec 2026): the freeze found while testing 2.0.6, and two small
/// things seen on the way.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PlaceNames.clear();
    PlaceNames.lookUp = (_, _) async =>
        const PlaceName(street: 'A. Mabini Street', place: 'Caloocan');
  });

  /// [text] on screen, in capitals or not.
  Finder said(String text) => find.byWidgetPredicate(
    (w) => w is Text && w.data?.toLowerCase() == text.toLowerCase(),
    description: '"$text"',
  );

  Future<void> open(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: page));
    await tester.pump(const Duration(milliseconds: 100));
  }

  // The location plugin asked Android for the GPS chip's raw messages with
  // every position, on the thread that draws the app. When Android's location
  // service got stuck, that thread waited for it and RepLiT froze (geolocator
  // issue 1795, fixed in geolocator_android 5.2.1).
  group('the GPS chip’s raw messages', () {
    test('the plugin listens to them only for the altitude', () {
      final lock = File('pubspec.lock').readAsLinesSync();
      final from = lock.indexOf('  geolocator_android:');
      expect(from, isNonNegative);
      final version = lock
          .skip(from)
          .firstWhere((line) => line.startsWith('    version:'));
      final [major, minor, patch, ...] = [
        for (final n in RegExp(r'\d+').allMatches(version)) int.parse(n[0]!),
      ];
      expect(
        major * 10000 + minor * 100 + patch,
        greaterThanOrEqualTo(50201),
        reason: version.trim(),
      );
    });

    test('and RepLiT never asks for that altitude', () {
      final asking = [
        for (final file in Directory('lib').listSync(recursive: true))
          if (file is File &&
              file.path.endsWith('.dart') &&
              file.readAsStringSync().contains('useMSLAltitude'))
            file.path,
      ];
      expect(asking, isEmpty);
    });
  });

  testWidgets('"Accept and go" leaves its page with the buttons still busy', (
    tester,
  ) async {
    const place = 'Near A. Mabini Street, Barangay 5, Caloocan';
    final fire = {
      'id': 'f1',
      'designation': place,
      'place_line': place,
      'status': 'reported',
      'report_count': 1,
      'requested_agencies': ['fire_volunteer'],
      'accepted_agencies': <Object>[],
    };
    final posted = <String>[];
    final api = ApiClient(
      client: MockClient((req) async {
        final path = req.url.path;
        if (req.method == 'POST') posted.add(path.split('/').last);
        final body = path == '/incidents/f1' || req.method == 'POST'
            ? fire
            : <Object>[];
        return http.Response(jsonEncode(body), 200);
      }),
    );
    String? live;
    await open(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<bool>(
              builder: (_) => AreaDecisionScreen(
                areaId: 'f1',
                me: const {
                  'id': 'me',
                  'role': 'sub_admin',
                  'agency_type': 'fire_volunteer',
                  'primary_org_id': 'org',
                },
                api: api,
                onLive: (id, {bool route = false}) => live = id,
              ),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await tester.tap(find.text('open'));
    await settle();
    await tester.tap(said('Accept'));
    await settle();
    await tester.tap(said('I am going too'));
    await settle();
    await tester.tap(said('Accept and go'));
    // The window closes, both calls are answered, and the page slides away.
    for (var i = 0; i < 20 && live == null; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.pump(const Duration(milliseconds: 50));
    expect(live, 'f1');
    expect(posted, containsAllInOrder(['verify', 'self-dispatch']));
    final accept = find.descendant(
      of: find.byType(AreaDecisionScreen),
      matching: find.byWidgetPredicate((w) => w is AppButton && w.busy),
    );
    expect(accept, findsOneWidget);

    await settle();
    expect(find.byType(AreaDecisionScreen), findsNothing);
  });

  testWidgets('the CIAR’s card says when it was locked, as its record does', (
    tester,
  ) async {
    Future<void> card() => open(
      tester,
      Scaffold(
        body: CiarStatusCard(
          state: CiarState.ready,
          reference: 'IR-2026-00142',
          lockedAt: '10:24 PM',
          onView: () {},
        ),
      ),
    );
    await card();
    expect(find.text('Locked 10:24 PM · read only'), findsOneWidget);
    expect(find.textContaining('can read it'), findsNothing);

    LanguageChoice.current.value = AppLanguage.tl;
    addTearDown(() => LanguageChoice.current.value = AppLanguage.en);
    await card();
    expect(find.text('Na-lock 10:24 PM · basahin lang'), findsOneWidget);
  });
}
