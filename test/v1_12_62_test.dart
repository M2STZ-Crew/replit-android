import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_location_marker/flutter_map_location_marker.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:replit/models/area_view.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/alarm_ask_sheet.dart';
import 'package:replit/widgets/app_map.dart';
import 'package:replit/widgets/coordinator_kit.dart';
import 'package:replit/widgets/you_are_here.dart';

/// v1.12.62 (23 November 2026): "it centers the whole screen but the drawer
/// blocks it" (answered "Visible center"), and "before to proceed with
/// positive fire alarm, someone should fill the fire type first".
void main() {
  group('the map centres in what the drawer leaves in view', () {
    test('the middle of what shows, or low in it while navigating', () {
      const map = Size(360, 800);
      final still = YouAreHereLayer.focalFor(navigating: false, covered: 400);
      // From the map's centre: 200 px up, the middle of the top 400 px.
      expect(still.project(map).dy, -200);
      final driving = YouAreHereLayer.focalFor(navigating: true, covered: 400);
      // 70% of the way down what shows: 280 px from the top.
      expect(400 + driving.project(map).dy, closeTo(280, 0.001));
      // With nothing over the map, as before.
      expect(
        YouAreHereLayer.focalFor(navigating: false, covered: 0).project(map),
        Offset.zero,
      );
      expect(
        400 +
            YouAreHereLayer.focalFor(
              navigating: true,
              covered: 0,
            ).project(map).dy,
        closeTo(560, 0.001),
      );
    });

    testWidgets('MapCover says how much of the screen the drawer covers', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final cover = ValueNotifier<double>(0);
      final sheet = DraggableScrollableController();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                DraggableScrollableSheet(
                  controller: sheet,
                  initialChildSize: 0.5,
                  minChildSize: 0.2,
                  maxChildSize: 0.9,
                  builder: (context, scroll) => MapCover(
                    cover: cover,
                    child: ListView(
                      controller: scroll,
                      children: const [SizedBox(height: 2000)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(cover.value, closeTo(400, 1));

      sheet.jumpTo(0.2);
      await tester.pump();
      await tester.pump();
      expect(cover.value, closeTo(160, 1));
    });

    testWidgets('a following map goes back to the person; a free one stays', (
      tester,
    ) async {
      final map = MapController();
      final gps = StreamController<LocationMarkerPosition?>.broadcast();
      final follow = MapFollow(
        positions: gps.stream,
        headings: const Stream.empty(),
      );
      addTearDown(follow.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: AppMap(
            controller: map,
            follow: follow,
            children: [YouAreHereLayer(follow: follow)],
          ),
        ),
      );
      await tester.pump();
      Future<void> settle() async {
        for (var i = 0; i < 25; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      final opened = map.camera.center;
      gps.add(
        LocationMarkerPosition(latitude: 14.55, longitude: 121.01, accuracy: 5),
      );
      await settle();
      follow.realign();
      await settle();
      expect(map.camera.center, opened);

      follow.follow();
      await settle();
      expect(map.camera.zoom, closeTo(MapFollow.followZoom, 1e-6));
      map.move(opened, 14);
      follow.realign();
      await settle();
      expect(map.camera.center.latitude, closeTo(14.55, 1e-6));
      expect(map.camera.center.longitude, closeTo(121.01, 1e-6));
      expect(map.camera.zoom, 14);
    });

    test('Center first makes room when the screen asks it to', () {
      final follow = MapFollow(
        positions: const Stream.empty(),
        headings: const Stream.empty(),
      );
      var asked = 0;
      follow.makeRoom = () {
        asked++;
        return 200;
      };
      expect(follow.makeRoom?.call(), 200);
      expect(asked, 1);
      follow.dispose();
    });
  });

  group('the alarm waits for the fire type', () {
    Future<void> sheet(WidgetTester tester, Map<String, dynamic> raw) =>
        tester.pumpWidget(
          MaterialApp(
            theme: buildAppTheme(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: AlarmAskSheet(area: AreaView(raw), bfp: true),
              ),
            ),
          ),
        );

    const area = {
      'id': 'a1',
      'designation': 'Area 1',
      'status': 'arrived',
      'alarm_level': null,
    };

    testWidgets('nobody has said what is burning: no level to pick', (
      tester,
    ) async {
      await sheet(tester, {...area, 'fire_type': null});
      expect(find.text('What is burning comes first'), findsOneWidget);
      expect(find.byType(PickChip), findsNothing);
    });

    testWidgets('once they have, the levels are offered', (tester) async {
      await sheet(tester, {
        ...area,
        'fire_type': 'structural',
        'fire_subtype': 'residential',
        'alarm_level': 'positive_fire_alarm',
      });
      expect(find.text('What is burning comes first'), findsNothing);
      expect(find.byType(PickChip), findsWidgets);
    });

    testWidgets('an older server that sends no fire type is not locked', (
      tester,
    ) async {
      await sheet(tester, {...area, 'alarm_level': 'positive_fire_alarm'});
      expect(find.text('What is burning comes first'), findsNothing);
    });
  });
}
