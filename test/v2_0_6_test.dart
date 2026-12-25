import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/alerts/buzz.dart';
import 'package:replit/alerts/inbox_watcher.dart';
import 'package:replit/api/api_client.dart';
import 'package:replit/api/notification_router.dart';
import 'package:replit/api/push_service.dart';
import 'package:replit/api/tracking_socket.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/location/place_names.dart';
import 'package:replit/models/area_view.dart';
import 'package:replit/screens/area_detail_screen.dart';
import 'package:replit/screens/coordinator/area_decision_screen.dart';
import 'package:replit/screens/coordinator/coordinator_shell.dart';
import 'package:replit/screens/coordinator/live_incident.dart';
import 'package:replit/screens/live_update_screen.dart';
import 'package:replit/screens/report_status_screen.dart';
import 'package:replit/screens/responder/responder_incident_screen.dart';
import 'package:replit/sound/sound_cues.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/coordinator_kit.dart';
import 'package:replit/widgets/design.dart';
import 'package:replit/widgets/field_ops.dart';
import 'package:replit/widgets/staff_shell.dart' show StaffAccount;
import 'package:replit/widgets/toast.dart';
import 'package:replit/widgets/top_banner.dart';

/// Live tracking with no server behind it.
class _Feed implements TrackingFeed {
  @override
  final ValueListenable<bool> live = ValueNotifier(false);
  @override
  final ValueListenable<bool> denied = ValueNotifier(false);
  @override
  Stream<Map<String, dynamic>> get snapshots => const Stream.empty();
  @override
  void start() {}
  @override
  void pause() {}
  @override
  void resume() {}
  @override
  Future<void> dispose() async {}
}

/// v2.0.6 (25 Dec 2026): the four small faults found while testing 2.0.5,
/// and the recordings for an escalation and a fire code.
void main() {
  const me = {
    'id': 'me',
    'role': 'sub_admin',
    'agency_type': 'fire_volunteer',
    'primary_org_id': 'org',
    'organization_name': 'Hercules Fire Brigade',
    'full_name': 'R. Alonzo',
  };

  const place = 'Near A. Mabini Street, Barangay 5, Caloocan';

  String ago(int minutes) => DateTime.now()
      .toUtc()
      .subtract(Duration(minutes: minutes))
      .toIso8601String();

  Map<String, dynamic> fire(String id, String status, {String? name}) => {
    'id': id,
    'designation': name ?? place,
    'place_line': name ?? place,
    'status': status,
    'centroid_lat': 14.6507,
    'centroid_lng': 120.9690,
    'report_count': 1,
    'confidence_score': 0.46,
    'confidence_band': 'medium',
    'reported_at': ago(3),
    'verified_at': status == 'reported' ? null : ago(1),
    'requested_agencies': ['fire_volunteer'],
    'accepted_agencies': status == 'reported' ? [] : ['fire_volunteer'],
    'fire_codes': <Object>[],
  };

  Map<String, dynamic> going(String who, {String org = 'org'}) => {
    'id': 'd-$who',
    'responder_id': who,
    'responder_name': 'Unit',
    'organization_id': org,
    'vehicle_name': 'Tanker 1',
    'status': 'active',
  };

  /// What GET /incidents lists, and each fire as GET /incidents/{id} reads it.
  late List<Map<String, dynamic>> listed;
  late Map<String, Map<String, dynamic>> fires;
  late List<Map<String, dynamic>> dispatches;

  /// Holds GET /incidents until completed, as a slow signal does.
  Completer<void>? slow;
  late List<String> asked;

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => Directory.systemTemp.path,
        );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PlaceNames.clear();
    PlaceNames.lookUp = (_, _) async =>
        const PlaceName(street: 'A. Mabini Street', place: 'Caloocan');
    listed = [];
    fires = {};
    dispatches = [];
    slow = null;
    asked = [];
  });

  ApiClient api() => ApiClient(
    client: MockClient((req) async {
      final path = req.url.path;
      asked.add('${req.method} $path');
      http.Response json(Object body) => http.Response(
        jsonEncode(body),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
      if (path == '/incidents') {
        final now = [...listed];
        await slow?.future;
        return json(now);
      }
      if (path.endsWith('/dispatches')) return json(dispatches);
      final parts = path.split('/');
      // /incidents/{id} for staff, /areas/{id} for a citizen.
      if (parts.length == 3 &&
          const {'incidents', 'areas'}.contains(parts[1])) {
        return json(fires[parts[2]] ?? {});
      }
      if (path.endsWith('/roll-call') || path.endsWith('/tracking')) {
        return http.Response('{}', 404);
      }
      return json([]);
    }),
  );

  /// [text] on screen, in capitals or not.
  Finder said(String text) => find.byWidgetPredicate(
    (w) => w is Text && w.data?.toLowerCase() == text.toLowerCase(),
    description: '"$text"',
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> open(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        scaffoldMessengerKey: PushService.messengerKey,
        home: page,
      ),
    );
    await settle(tester);
  }

  /// Takes the page away, so its timers and sockets go with it.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 11));
  }

  group('LIVE, right after "Accept and go"', () {
    testWidgets('never says that no incident is live', (tester) async {
      await open(tester, CoordinatorShell(me: me, api: api()));
      final shell = tester.state<CoordinatorShellState>(
        find.byType(CoordinatorShell),
      );

      // Accepted a moment ago; the lists were read before that, and the
      // signal is slow.
      fires['f1'] = fire('f1', 'en_route');
      listed = [fires['f1']!];
      dispatches = [going('me')];
      slow = Completer();
      shell.showLive('f1');
      await settle(tester);
      expect(said('No incident is live'), findsNothing);
      expect(said('Nothing under way'), findsNothing);
      // The fire itself is on screen before the lists are.
      expect(find.byType(LiveIncidentView), findsOneWidget);
      expect(find.text('1 UNIT RESPONDING'), findsOneWidget);

      slow!.complete();
      slow = null;
      await settle(tester);
      expect(find.text('1 UNIT RESPONDING'), findsOneWidget);
    });

    testWidgets('opens on that fire, not on another one under way', (
      tester,
    ) async {
      final other = fire('f0', 'en_route', name: 'Near Tramo Street');
      listed = [other];
      fires = {'f0': other, 'f1': fire('f1', 'en_route')};
      await open(tester, CoordinatorShell(me: me, api: api()));
      final shell = tester.state<CoordinatorShellState>(
        find.byType(CoordinatorShell),
      );
      listed = [fires['f1']!, other];
      slow = Completer();
      shell.showLive('f1');
      await settle(tester);
      expect(
        tester.widget<LiveIncidentView>(find.byType(LiveIncidentView)).areaId,
        'f1',
      );
      slow!.complete();
      slow = null;
      await settle(tester);
    });

    testWidgets('a list read before it does not take the fire away', (
      tester,
    ) async {
      final held = slow = Completer();
      await open(tester, CoordinatorShell(me: me, api: api()));
      final shell = tester.state<CoordinatorShellState>(
        find.byType(CoordinatorShell),
      );
      // That first read is still out when the coordinator accepts.
      fires['f1'] = fire('f1', 'en_route');
      listed = [fires['f1']!];
      slow = null;
      shell.showLive('f1');
      await settle(tester);
      expect(find.byType(LiveIncidentView), findsOneWidget);
      // It answers last, with the lists as they were.
      held.complete();
      await settle(tester);
      expect(find.byType(LiveIncidentView), findsOneWidget);
      expect(shell.feed.active, hasLength(1));
    });

    testWidgets('and says so once the lists agree that nothing is live', (
      tester,
    ) async {
      await open(tester, CoordinatorShell(me: me, api: api()));
      final shell = tester.state<CoordinatorShellState>(
        find.byType(CoordinatorShell),
      );
      shell.show(CoordinatorTab.live);
      await settle(tester);
      expect(said('No incident is live'), findsOneWidget);
    });
  });

  group('news of a fire, with that fire on screen', () {
    /// News of fire [id] comes, as a push or an inbox item says it.
    Future<void> news(
      WidgetTester tester, {
      String type = 'incident_update',
      String id = 'f1',
      String title = 'Fire out',
      String body = 'The fire you reported is out.',
      VoidCallback? onOpen,
    }) async {
      PushService.tell(
        type: type,
        data: {'area_id': id},
        title: title,
        body: body,
        onOpen: onOpen ?? () {},
      );
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 750));
    }

    Widget myReport() => ReportStatusScreen(
      areaId: 'f1',
      reportId: 'r1',
      designation: place,
      submittedAt: DateTime.now(),
      lat: 14.6507,
      lng: 120.9690,
      selectedAgencies: const ['fire_volunteer'],
      api: api(),
    );

    testWidgets('nothing covers Done on the citizen’s own report', (
      tester,
    ) async {
      fires['f1'] = fire('f1', 'arrived');
      await open(tester, myReport());
      expect(said('Done'), findsNothing);

      fires['f1'] = fire('f1', 'fire_out');
      await news(tester);
      expect(find.byType(SnackBar), findsNothing);
      // The page says it at once, not on its next read.
      expect(find.text('FIRE OUT'), findsWidgets);
      expect(said('Done').hitTestable(), findsOneWidget);
      await close(tester);
    });

    testWidgets('news of another fire still comes up, with Open', (
      tester,
    ) async {
      fires['f1'] = fire('f1', 'arrived');
      await open(tester, myReport());
      await news(
        tester,
        type: 'fire_verified',
        id: 'f2',
        title: 'Fire verified',
      );
      expect(find.text('Fire verified'), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);
      await close(tester);
    });

    testWidgets('so does its own news while another page is over it', (
      tester,
    ) async {
      fires['f1'] = fire('f1', 'arrived');
      await open(tester, myReport());
      Navigator.of(tester.element(find.byType(ReportStatusScreen))).push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Another page')),
        ),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      var opened = 0;
      await news(tester, onOpen: () => opened++);
      expect(find.text('Fire out'), findsOneWidget);
      await tester.tap(find.text('Open'));
      await tester.pump();
      expect(opened, 1);
      await close(tester);
    });

    testWidgets('a message that was up goes as its page opens', (tester) async {
      fires['f1'] = fire('f1', 'fire_out');
      await open(tester, const Scaffold(body: Text('Map')));
      await news(tester);
      expect(find.text('Fire out'), findsOneWidget);
      Navigator.of(
        tester.element(find.text('Map')),
      ).push(MaterialPageRoute<void>(builder: (_) => myReport()));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(find.byType(SnackBar), findsNothing);
      expect(said('Done').hitTestable(), findsOneWidget);
      await close(tester);
    });

    testWidgets('one about another fire stays', (tester) async {
      fires['f1'] = fire('f1', 'fire_out');
      await open(tester, const Scaffold(body: Text('Map')));
      await news(
        tester,
        type: 'fire_verified',
        id: 'f2',
        title: 'Fire verified',
      );
      Navigator.of(
        tester.element(find.text('Map')),
      ).push(MaterialPageRoute<void>(builder: (_) => myReport()));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Fire verified'), findsOneWidget);
      await close(tester);
    });

    testWidgets('Live tracking and a fire’s details say it themselves', (
      tester,
    ) async {
      fires['f1'] = fire('f1', 'verified');
      final pages = {
        'live tracking': LiveUpdateScreen(
          areaId: 'f1',
          lat: 14.6507,
          lng: 120.9690,
          api: api(),
          feed: _Feed(),
        ),
        'details': AreaDetailScreen(areaId: 'f1', api: api()),
      };
      for (final MapEntry(key: name, value: page) in pages.entries) {
        await open(tester, page);
        asked.clear();
        await news(tester, type: 'alarm_raised', title: 'Alarm raised');
        expect(find.byType(SnackBar), findsNothing, reason: name);
        expect(asked, contains('GET /areas/f1'), reason: '$name reads again');
        await close(tester);
      }
    });

    testWidgets('LIVE says it over the map, and a tap sends it away', (
      tester,
    ) async {
      fires['f1'] = fire('f1', 'en_route');
      listed = [fires['f1']!];
      dispatches = [going('me')];
      await open(
        tester,
        CoordinatorShell(me: me, api: api(), startOn: CoordinatorTab.live),
      );
      await news(
        tester,
        type: 'fire_code',
        title: 'FC-6 Water supply needed',
        body: 'Unit, Hercules Fire Brigade.',
      );
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('FC-6 Water supply needed'), findsOneWidget);
      expect(find.text('Open'), findsNothing);
      await tester.tap(find.text('FC-6 Water supply needed'));
      await settle(tester);
      expect(find.text('FC-6 Water supply needed'), findsNothing);

      // Left alone, it goes by itself.
      await news(tester, type: 'alarm_raised', title: 'Alarm raised');
      expect(find.text('Alarm raised'), findsOneWidget);
      await tester.pump(TopBanner.newsFor);
      await settle(tester);
      expect(find.text('Alarm raised'), findsNothing);
      await close(tester);
    });

    testWidgets('LIVE behind another tab says nothing: a message does', (
      tester,
    ) async {
      fires['f1'] = fire('f1', 'en_route');
      listed = [fires['f1']!];
      await open(
        tester,
        CoordinatorShell(me: me, api: api(), startOn: CoordinatorTab.live),
      );
      tester
          .state<CoordinatorShellState>(find.byType(CoordinatorShell))
          .show(CoordinatorTab.queue);
      await settle(tester);
      await news(tester, type: 'alarm_raised', title: 'Alarm raised');
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);
      await close(tester);
    });

    testWidgets('a responder’s fire says it at the top', (tester) async {
      fires['f1'] = fire('f1', 'en_route');
      dispatches = [going('me')];
      await open(
        tester,
        ResponderIncidentScreen(
          incidentId: 'f1',
          myId: 'me',
          agency: 'fire_volunteer',
          orgId: 'org',
          api: api(),
        ),
      );
      await news(tester, type: 'alarm_raised', title: 'Alarm raised');
      expect(find.byType(SnackBar), findsNothing);
      expect(
        find.descendant(
          of: find.byType(TopBanner),
          matching: find.text('Alarm raised'),
        ),
        findsOneWidget,
      );
      await close(tester);
    });

    testWidgets('never on the Back arrow', (tester) async {
      fires['f1'] = fire('f1', 'en_route');
      dispatches = [going('me')];
      for (final page in [
        LiveIncidentScreen(areaId: 'f1', me: me, api: api()),
        ResponderIncidentScreen(
          incidentId: 'f1',
          myId: 'me',
          agency: 'fire_volunteer',
          orgId: 'org',
          api: api(),
        ),
      ]) {
        await open(tester, page);
        await news(
          tester,
          type: 'fire_code',
          title: 'FC-6 Water supply needed',
          body: 'Practice Responder, Hercules Fire Brigade.',
        );
        final arrow = tester.getRect(find.byType(BackWell));
        final message = tester.getRect(find.byType(ToastBody));
        expect(arrow.overlaps(message), isFalse, reason: '$page');
        expect(message.right, lessThanOrEqualTo(402 - 24));
        await close(tester);
      }
    });

    testWidgets('the accept page keeps the message, without an Open that '
        'leads to itself', (tester) async {
      fires['f1'] = fire('f1', 'reported');
      await open(tester, AreaDecisionScreen(areaId: 'f1', me: me, api: api()));
      await news(tester, type: 'help_requested', title: 'A citizen needs help');
      expect(find.text('A citizen needs help'), findsOneWidget);
      expect(find.text('Open'), findsNothing);
      expect(said('Accept').hitTestable(), findsOneWidget);
      await close(tester);
    });

    testWidgets('BFP can still open an escalation request from its fire', (
      tester,
    ) async {
      fires['f1'] = fire('f1', 'en_route');
      await open(tester, LiveIncidentScreen(areaId: 'f1', me: me, api: api()));
      await news(tester, type: 'alarm_request', title: 'Escalation request');
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);
      await close(tester);
    });

    testWidgets('it still rings and vibrates, on an iPhone too', (
      tester,
    ) async {
      fires['f1'] = fire('f1', 'fire_out');
      await open(tester, myReport());
      final before = Buzz.buzzes;
      await InboxWatcher.instance.announce({
        'type': 'incident_update',
        'title': 'Fire out',
        'body': 'The fire you reported is out.',
        'data': {'area_id': 'f1', 'event': 'incident_resolved'},
      });
      await settle(tester);
      expect(Buzz.buzzes, before + 1);
      expect(find.byType(SnackBar), findsNothing);
      await close(tester);
    });
  });

  group('a window that asks about a fire names it once', () {
    Future<void> sheet(WidgetTester tester, Widget window) =>
        open(tester, Scaffold(body: SingleChildScrollView(child: window)));

    final waiting = AreaView(fire('f1', 'reported'));
    Finder naming(String name) => find.textContaining(name, findRichText: true);

    testWidgets('Accept, with and without going', (tester) async {
      for (final canGo in [true, false]) {
        await sheet(
          tester,
          GoSheet(
            area: waiting,
            api: api(),
            alreadyAccepted: false,
            canGo: canGo,
          ),
        );
        expect(naming(waiting.name), findsOneWidget, reason: 'canGo $canGo');
        expect(said(LifecycleChip.word('reported')), findsOneWidget);
      }
    });

    testWidgets('Go to', (tester) async {
      final accepted = AreaView(fire('f1', 'verified'));
      await sheet(
        tester,
        GoSheet(area: accepted, api: api(), alreadyAccepted: true),
      );
      expect(naming(accepted.name), findsOneWidget);
      expect(said(LifecycleChip.word('verified')), findsOneWidget);
    });

    testWidgets('Close as declined', (tester) async {
      await sheet(
        tester,
        const DeclineConfirmSheet(where: 'Near F. Victor Street'),
      );
      expect(naming('Near F. Victor Street'), findsOneWidget);
      expect(said("Confirm · can't be undone"), findsOneWidget);
    });

    testWidgets('a responder’s Go to', (tester) async {
      fires['f1'] = fire('f1', 'verified');
      await open(
        tester,
        ResponderIncidentScreen(
          incidentId: 'f1',
          myId: 'me',
          agency: 'fire_volunteer',
          orgId: 'org',
          api: api(),
        ),
      );
      await tester.tap(said('I am going'));
      await settle(tester);
      expect(
        find.descendant(
          of: find.byType(SheetTitles),
          matching: naming(AreaView(fires['f1']!).name),
        ),
        findsOneWidget,
      );
      await close(tester);
    });
  });

  group('LIVE once the fire is over', () {
    Future<void> live(WidgetTester tester, String status) async {
      fires['f1'] = fire('f1', status);
      await open(tester, LiveIncidentScreen(areaId: 'f1', me: me, api: api()));
    }

    testWidgets('says FIRE OUT, and offers nothing that acts on a live one', (
      tester,
    ) async {
      for (final status in ['fire_out', 'post_incident_report', 'closed']) {
        await live(tester, status);
        expect(find.text('FIRE OUT'), findsWidgets, reason: status);
        expect(find.text('NOBODY GOING YET'), findsNothing);
        for (final act in ['I am going', 'Close', 'Hold for fire out']) {
          expect(said(act), findsNothing, reason: '$act, $status');
        }
        expect(find.text('Incident details'), findsOneWidget);
        await close(tester);
      }
    });

    testWidgets('says CLOSED when it was rejected or no fire was found', (
      tester,
    ) async {
      for (final status in ['rejected', 'declined']) {
        await live(tester, status);
        expect(find.text('CLOSED'), findsOneWidget, reason: status);
        expect(find.text('NOBODY GOING YET'), findsNothing);
        expect(said('I am going'), findsNothing);
        await close(tester);
      }
    });

    testWidgets('and one that burns with nobody going is as it was', (
      tester,
    ) async {
      await live(tester, 'verified');
      expect(find.text('NOBODY GOING YET'), findsOneWidget);
      expect(said('I am going'), findsOneWidget);
      expect(said('Close'), findsOneWidget);
      await close(tester);
    });
  });

  group('an escalation and a fire code say what they are', () {
    const voices = ['alarm_request', 'alarm_raised', 'fire_code'];

    setUp(() => StaffAccount.current = {'agency_type': 'bfp'});
    tearDown(() {
      StaffAccount.current = null;
      LanguageChoice.current.value = AppLanguage.en;
    });

    Map<String, dynamic> news(String type, [Map<String, dynamic>? data]) => {
      'type': type,
      'data': {'area_id': 'f1', ...?data},
    };

    test('six recordings, none of them another sound of RepLiT', () {
      final own = [
        for (final voice in voices)
          for (final language in ['en', 'tl']) '${voice}_$language',
      ];
      expect(SoundCues.categories, containsAll(own));
      final files = {
        for (final name in SoundCues.categories)
          name: File('assets/sounds/sound_$name.mp3').readAsBytesSync(),
      };
      for (final name in own) {
        for (final other in files.keys.where((n) => n != name)) {
          expect(
            listEquals(files[name], files[other]),
            isFalse,
            reason: '$name is $other',
          );
        }
      }
    });

    test('in the reader’s language', () {
      final heard = {
        news('alarm_request'): 'alarm_request',
        news('alarm_request_answered', {'status': 'approved'}): 'alarm_raised',
        news('alarm_raised', {'alarm_level': 'third_alarm'}): 'alarm_raised',
        for (final code in ['FC-6', 'FC-7', 'FC-8'])
          news('fire_code', {'code': code}): 'fire_code',
      };
      for (final language in AppLanguage.values) {
        LanguageChoice.current.value = language;
        final end = language == AppLanguage.tl ? 'tl' : 'en';
        for (final MapEntry(key: item, value: voice) in heard.entries) {
          expect(InboxWatcher.soundFor(item), '${voice}_$end', reason: '$item');
        }
      }
    });

    test('the rest as before: a no is the fire alarm, and what only '
        'vibrates has no sound', () {
      expect(
        InboxWatcher.soundFor(
          news('alarm_request_answered', {'status': 'rejected'}),
        ),
        'fire',
      );
      for (final n in [1, 2, 3, 4, 5]) {
        expect(
          InboxWatcher.soundFor(news('fire_code', {'code': 'FC-$n'})),
          isNull,
          reason: 'FC-$n only reports',
        );
      }
      expect(InboxWatcher.soundFor(news('under_control_withdrawn')), isNull);

      // A citizen on that fire feels a raise and hears nothing.
      StaffAccount.current = null;
      expect(InboxWatcher.soundFor(news('alarm_raised')), isNull);
      expect(InboxWatcher.soundFor(news('fire_alert')), 'citizen');
    });

    test('the push may name it too', () {
      expect(
        InboxWatcher.soundFor(
          news('alarm_raised', {'sound_category': 'alarm_raised_tl'}),
        ),
        'alarm_raised_tl',
      );
    });
  });

  test('the answer to a request made at a fire opens that fire', () {
    const type = 'field_request_answered';
    expect(targetFor(type, me), NotificationTarget.staffIncident);
    expect(targetFor(type, {'role': 'general_user'}), NotificationTarget.none);
    expect(fireNewsTypes, contains(type));
  });
}
