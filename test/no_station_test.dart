import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/alerts/alert_sound.dart';
import 'package:replit/api/api_client.dart';
import 'package:replit/api/notification_router.dart';
import 'package:replit/api/push_service.dart';
import 'package:replit/api/session.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/models/active_report.dart';
import 'package:replit/models/area_view.dart' show clockText;
import 'package:replit/models/report_reach.dart';
import 'package:replit/screens/live_update_screen.dart';
import 'package:replit/screens/report_status_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/no_connection.dart';

import 'real_font.dart';
import 'track_it_live_test.dart' show FakeFeed;

/// "Responders notified" stood on every report with a green tick, whether the
/// alarm had reached anybody or not (v2.0.17).
void main() {
  const me = 'm.reyes@gmail.com';
  const citizen = {'id': 'u1', 'role': 'general_user'};
  setUpAll(loadAppFont);

  late Map<String, dynamic> area;
  late bool connected;
  late List<String> dialled;

  ApiClient api() => ApiClient(
    client: MockClient((req) async {
      if (!connected) throw http.ClientException('No signal');
      if (req.url.path.endsWith('/reports/mine')) {
        return http.Response(
          jsonEncode([
            {
              'id': 'r1',
              'area_id': 'a1',
              'area_designation': 'Near F. Victor Street',
              'area_status': area['status'],
              'device_lat': 14.54,
              'device_lng': 121.0,
              'created_at': DateTime.now().toUtc().toIso8601String(),
              'selected_agencies': ['fire_volunteer'],
            },
          ]),
          200,
        );
      }
      return http.Response(jsonEncode(area), 200);
    }),
  );

  ActiveReport report({Duration ago = Duration.zero}) => ActiveReport(
    owner: me,
    reportId: 'r1',
    areaId: 'a1',
    designation: 'Near F. Victor Street',
    lat: 14.54,
    lng: 121.0,
    submittedAt: DateTime.now().subtract(ago),
    agencies: const ['fire_volunteer'],
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ActiveReportStore.reset();
    Session.instance.setTokens(accessToken: 'token', email: me);
    connected = true;
    dialled = [];
    area = {
      'id': 'a1',
      'designation': 'Near F. Victor Street',
      'status': 'reported',
      'report_count': 1,
      'centroid_lat': 14.54,
      'centroid_lng': 121.0,
      'stations_reached': null,
    };
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/url_launcher'),
          (call) async {
            if (call.method == 'launch') {
              dialled.add('${(call.arguments as Map)['url']}');
            }
            return true;
          },
        );
  });

  Future<void> pump(
    WidgetTester tester,
    Widget page, {
    Size size = const Size(402, 874),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        navigatorKey: PushService.navigatorKey,
        scaffoldMessengerKey: PushService.messengerKey,
        home: page,
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  Widget page({Duration ago = Duration.zero}) =>
      ReportStatusScreen.of(report(ago: ago), api: api());

  /// The page's next look, and what it changes.
  Future<void> look(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1200));
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }

  test('how far the alarm got', () {
    final sent = DateTime(2027, 1, 2, 14);
    ReportReach at(Object? reached, {int minutes = 0, bool told = true}) =>
        reportReach(
          {if (told) 'stations_reached': reached},
          sentAt: sent,
          now: sent.add(Duration(minutes: minutes)),
        );
    expect(at(null), ReportReach.ringing);
    expect(at(0), ReportReach.nobody);
    expect(at(3), ReportReach.reached);
    expect(at(3, minutes: 5), ReportReach.reached);
    expect(at(3, minutes: 6), ReportReach.noAnswer);
    expect(at(null, minutes: 6), ReportReach.noAnswer);
    expect(at(0, minutes: 6), ReportReach.nobody, reason: 'the worse of both');
    expect(at(null, told: false), ReportReach.reached, reason: 'an old server');
    expect(
      reportReach(null, sentAt: sent, now: sent),
      ReportReach.ringing,
      reason: 'not read yet',
    );
    for (final reach in ReportReach.values) {
      expect(
        reach.call911,
        reach == ReportReach.nobody || reach == ReportReach.noAnswer,
      );
    }
  });

  group('the page of a report', () {
    testWidgets('ticks a station off once it was reached, not before', (
      tester,
    ) async {
      await pump(tester, page());
      expect(find.text('Notifying responders'), findsOneWidget);
      expect(find.text('Responders notified'), findsNothing);
      expect(find.text('Now'), findsNothing, reason: 'not their turn yet');
      expect(find.text('TRACK IT LIVE'), findsOneWidget);

      area['stations_reached'] = 2;
      await look(tester);
      expect(find.text('Notifying responders'), findsNothing);
      expect(find.text('Responders notified'), findsOneWidget);
      expect(find.text('Waiting to be accepted'), findsOneWidget);
      expect(find.text('Now'), findsOneWidget);
      expect(find.text('CALL 911'), findsNothing);
      await close(tester);
    });

    testWidgets('no station reached: call 911 now, with the button for it', (
      tester,
    ) async {
      area['stations_reached'] = 0;
      await pump(tester, page());
      await tester.pump(const Duration(milliseconds: 1200));
      expect(find.text('CALL 911 NOW'), findsOneWidget);
      expect(
        find.text('RepLiT could not reach a fire station.'),
        findsOneWidget,
      );
      expect(find.text('No station could be reached'), findsOneWidget);
      expect(find.text('40%'), findsOneWidget);
      for (final promise in [
        'GETTING YOU HELP',
        'Responders notified',
        'TRACK IT LIVE',
        'Once responders are on scene',
      ]) {
        expect(find.text(promise), findsNothing, reason: promise);
      }
      await tester.tap(find.text('CALL 911'));
      await tester.pump();
      expect(dialled, ['tel:911']);

      // A coordinator opened RepLiT after all.
      area
        ..['stations_reached'] = null
        ..['status'] = 'verified';
      await look(tester);
      expect(find.text('CALL 911 NOW'), findsNothing);
      expect(find.text('GETTING YOU HELP'), findsOneWidget);
      expect(find.text('Responders notified'), findsOneWidget);
      expect(
        find.text('A responding organization is checking it'),
        findsOneWidget,
      );
      expect(find.text('TRACK IT LIVE'), findsOneWidget);
      await close(tester);
    });

    testWidgets('nobody has answered for six minutes: call 911 too', (
      tester,
    ) async {
      area['stations_reached'] = 4;
      await pump(tester, page(ago: const Duration(minutes: 7)));
      await tester.pump(const Duration(milliseconds: 1200));
      expect(find.text('NO ANSWER YET'), findsOneWidget);
      expect(find.text('Responders notified'), findsOneWidget);
      expect(find.text('Waiting to be accepted'), findsOneWidget);
      expect(find.text('Call 911 too'), findsOneWidget);
      expect(find.text('GETTING YOU HELP'), findsNothing);
      await tester.tap(find.text('CALL 911'));
      await tester.pump();
      expect(dialled, ['tel:911']);
      await close(tester);
    });

    testWidgets('a practice never says any of it', (tester) async {
      await pump(
        tester,
        ReportStatusScreen(
          designation: 'Near you (practice)',
          lat: 14.54,
          lng: 121,
          submittedAt: DateTime.now().subtract(const Duration(hours: 1)),
          practice: true,
        ),
      );
      expect(find.text('Responders notified'), findsOneWidget);
      expect(find.text('CALL 911'), findsNothing);
      await close(tester);
    });

    testWidgets('without a connection it says since when', (tester) async {
      area['stations_reached'] = 4;
      final at = DateTime.now();
      await pump(tester, page());
      connected = false;
      await look(tester);
      expect(find.byType(NoConnection), findsNothing, reason: 'one miss only');
      await look(tester);
      // The minute may turn while the page is drawn.
      final since = [
        for (final time in [at, DateTime.now()])
          'No connection since ${clockText(time)}.',
      ];
      expect(
        find.byWidgetPredicate(
          (w) => w is Text && since.any((s) => w.data?.contains(s) ?? false),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      connected = true;
      await look(tester);
      expect(find.textContaining('No connection'), findsNothing);
      await close(tester);
    });

    for (final language in AppLanguage.values) {
      for (final size in const [
        Size(360, 600),
        Size(360, 690),
        Size(402, 778),
        Size(402, 874),
      ]) {
        testWidgets('fits a ${size.width.round()} × ${size.height.round()} '
            'phone whatever it says (${language.name})', (tester) async {
          LanguageChoice.current.value = language;
          addTearDown(() => LanguageChoice.current.value = AppLanguage.en);
          for (final (reached, minutes) in [(null, 0), (0, 0), (3, 7)]) {
            for (final lost in [false, true]) {
              connected = true;
              area['stations_reached'] = reached;
              await pump(
                tester,
                page(ago: Duration(minutes: minutes)),
                size: size,
              );
              if (lost) {
                connected = false;
                await look(tester);
                await look(tester);
              }
              final why = '$reached reached, $minutes min, lost: $lost';
              expect(
                find.byType(NoConnection),
                lost ? findsOneWidget : findsNothing,
                reason: why,
              );
              expect(tester.takeException(), isNull, reason: why);
              expect(
                tester
                    .state<ScrollableState>(find.byType(Scrollable).first)
                    .position
                    .maxScrollExtent,
                0,
                reason: why,
              );
              expect(
                find.byKey(ReportStatusScreen.ringKey),
                findsOneWidget,
                reason: why,
              );
              expect(
                find
                    .text(
                      t(
                        reached == 0 || minutes > 0
                            ? 'Call 911'
                            : 'Track it live',
                      ).toUpperCase(),
                    )
                    .hitTestable(),
                findsOneWidget,
                reason: why,
              );
              await close(tester);
            }
          }
        });
      }
    }
  });

  group('Track it live', () {
    Widget tracker() => LiveUpdateScreen(
      areaId: 'a1',
      lat: 14.54,
      lng: 121,
      api: api(),
      feed: FakeFeed(),
    );

    testWidgets('says to call 911 as well', (tester) async {
      area['reported_at'] = DateTime.now().toUtc().toIso8601String();
      area['stations_reached'] = 0;
      await pump(tester, tracker());
      await tester.scrollUntilVisible(
        find.text('Call 911 now'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('have your location'), findsNothing);
      await tester.tap(find.text('Call 911'));
      await tester.pump();
      expect(dialled, ['tel:911']);

      area['stations_reached'] = 2;
      await tester.pump(const Duration(seconds: 12));
      await tester.pump();
      expect(find.text('Call 911 now'), findsNothing);
      expect(
        find.textContaining('Responders have your location and photo.'),
        findsOneWidget,
      );
      await close(tester);
    });

    testWidgets('and since when there is no connection', (tester) async {
      await pump(tester, tracker());
      expect(find.textContaining('No connection'), findsNothing);
      connected = false;
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 6));
      }
      expect(find.textContaining('No connection since'), findsOneWidget);
      connected = true;
      await tester.pump(const Duration(seconds: 12));
      await tester.pump();
      expect(find.textContaining('No connection'), findsNothing);
      await close(tester);
    });
  });

  group('its alert', () {
    const type = 'report_unanswered';
    const data = {'area_id': 'a1', 'event': 'nobody_reached'};

    test('is urgent, has something to open, and has no recording', () {
      expect(fireAlertTypes, contains(type));
      expect(canOpen(type, data), isTrue);
      expect(targetFor(type, citizen), NotificationTarget.unanswered);
      expect(AlertSound.ofPush({'type': type, ...data}), isNull);
      expect(AlertSound.ofRow({'type': type, 'data': data}), isNull);
    });

    testWidgets('opens the report, where the button is', (tester) async {
      area['stations_reached'] = 0;
      await pump(tester, const Scaffold(body: Text('Home')));
      final opened = NotificationRouter(api: api()).open(
        PushService.navigatorKey.currentState!,
        type: type,
        data: data,
        me: citizen,
      );
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(await opened, isTrue);
      expect(find.byType(ReportStatusScreen), findsOneWidget);
      await close(tester);
    });

    testWidgets('over the report itself, the page says it', (tester) async {
      area['stations_reached'] = null;
      await pump(tester, page());
      expect(find.text('CALL 911 NOW'), findsNothing);
      area['stations_reached'] = 0;
      PushService.tell(
        type: type,
        data: data,
        title: 'Call 911 now',
        body: 'RepLiT could not reach a fire station.',
        onOpen: () {},
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('CALL 911 NOW'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      await close(tester);
    });

    testWidgets('anywhere else it comes up in red', (tester) async {
      await pump(tester, const Scaffold(body: Text('Home')));
      PushService.tell(
        type: type,
        data: data,
        title: 'Call 911 now',
        body: 'RepLiT could not reach a fire station.',
        onOpen: () {},
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 750));
      expect(find.text('Call 911 now'), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);
      await close(tester);
    });
  });
}
