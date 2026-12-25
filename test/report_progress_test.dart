// "Report progress" (v2.0.9; 25 Dec 2026): the circle fills and counts up,
// and each step ticks itself off when crews accept, leave and arrive.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:replit/api/api_client.dart';
import 'package:replit/api/session.dart';
import 'package:replit/models/active_report.dart';
import 'package:replit/screens/report_status_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/design.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const me = 'm.reyes@gmail.com';
  var status = 'reported';

  final api = ApiClient(
    client: MockClient(
      (req) async => http.Response(
        jsonEncode({
          'id': 'a1',
          'designation': 'Near F. Victor Street',
          'status': status,
          'report_count': 1,
          'centroid_lat': 14.54,
          'centroid_lng': 121.0,
        }),
        200,
      ),
    ),
  );

  setUp(() async {
    status = 'reported';
    SharedPreferences.setMockInitialValues({});
    ActiveReportStore.reset();
    Session.instance.email = me;
  });

  Future<void> open(
    WidgetTester tester, {
    bool justSent = true,
    bool still = false,
    String? known,
  }) async {
    tester.view.physicalSize = const Size(402, 1450);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: child!,
        ),
        home: ReportStatusScreen.of(
          ActiveReport(
            owner: me,
            reportId: 'r1',
            areaId: 'a1',
            designation: 'Near F. Victor Street',
            lat: 14.54,
            lng: 121.0,
            submittedAt: DateTime.now(),
            agencies: const ['fire_volunteer'],
          ),
          api: api,
          status: known,
          justSent: justSent,
        ),
      ),
    );
    await tester.pump();
  }

  int percent(WidgetTester tester) {
    final figure = find.descendant(
      of: find.byKey(ReportStatusScreen.ringKey),
      matching: find.textContaining('%'),
    );
    return int.parse(tester.widget<Text>(figure).data!.replaceAll('%', ''));
  }

  /// How big each step's check is drawn, 0 to 1, from the top.
  List<double> checks(WidgetTester tester) => [
    for (final check
        in find
            .byWidgetPredicate((w) => w is AppIcon && w.size == 16)
            .evaluate())
      check.findAncestorWidgetOfExactType<Transform>()!.transform.entry(0, 0),
  ];

  /// Lets the page read the server again.
  Future<void> reads(WidgetTester tester, String now) async {
    status = now;
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
  }

  testWidgets('just sent: the circle counts up, the steps tick in turn', (
    tester,
  ) async {
    await open(tester);
    expect(percent(tester), 0);
    expect(checks(tester), [0, 0, 0]);
    // A screen reader hears where it is, not the counting.
    expect(find.bySemanticsLabel('60 percent. Confirming.'), findsOneWidget);
    var last = 0;
    final order = <int>[];
    for (var ms = 0; ms < 1200; ms += 50) {
      await tester.pump(const Duration(milliseconds: 50));
      final now = percent(tester);
      expect(now, greaterThanOrEqualTo(last), reason: 'it only goes up');
      last = now;
      for (final (i, size) in checks(tester).indexed) {
        if (size > 0.9 && !order.contains(i)) order.add(i);
      }
    }
    expect(percent(tester), 60);
    expect(order, [0, 1, 2]);
    expect(checks(tester), everyElement(closeTo(1, 0.001)));
    expect(find.byType(Spinner), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('each stage the crews reach fills it and ticks its step', (
    tester,
  ) async {
    await open(tester);
    await tester.pump(const Duration(milliseconds: 1200));
    expect(checks(tester), hasLength(3));

    await reads(tester, 'en_route');
    // The new check comes up at once, where the spinner was, and the circle
    // goes on from where it stood.
    expect(checks(tester), hasLength(4));
    expect(checks(tester).last, lessThan(0.2));
    expect(percent(tester), 60);
    await tester.pump(const Duration(milliseconds: 150));
    expect(checks(tester).last, greaterThan(0.3));
    expect(percent(tester), inExclusiveRange(60, 80));
    await tester.pump(const Duration(milliseconds: 1000));
    expect(percent(tester), 80);
    expect(checks(tester), everyElement(closeTo(1, 0.001)));

    await reads(tester, 'arrived');
    await tester.pump(const Duration(milliseconds: 1200));
    expect(percent(tester), 90);

    // Fire out: a check pops up in the circle.
    await reads(tester, 'fire_out');
    final big = find.descendant(
      of: find.byKey(ReportStatusScreen.ringKey),
      matching: find.byType(AppIcon),
    );
    expect(big, findsOneWidget);
    double size() => big
        .evaluate()
        .single
        .findAncestorWidgetOfExactType<Transform>()!
        .transform
        .entry(0, 0);
    expect(size(), lessThan(0.2));
    await tester.pump(const Duration(milliseconds: 1200));
    expect(size(), closeTo(1, 0.001));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('opened again: it is where it was, at once', (tester) async {
    status = 'en_route';
    await open(tester, justSent: false, known: 'en_route');
    expect(percent(tester), 80);
    expect(checks(tester), everyElement(closeTo(1, 0.001)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('with animations removed nothing counts and nothing pops', (
    tester,
  ) async {
    await open(tester, still: true);
    await tester.pump();
    expect(percent(tester), 60);
    expect(checks(tester), everyElement(closeTo(1, 0.001)));
    await reads(tester, 'en_route');
    await tester.pump();
    expect(percent(tester), 80);
    expect(checks(tester), everyElement(closeTo(1, 0.001)));
    await tester.pumpWidget(const SizedBox());
  });
}
