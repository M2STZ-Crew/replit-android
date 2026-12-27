import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/alerts/alert_sound.dart';
import 'package:replit/alerts/buzz.dart';
import 'package:replit/alerts/inbox_watcher.dart';
import 'package:replit/alerts/ringer.dart';
import 'package:replit/api/api_client.dart';
import 'package:replit/api/live_hub.dart';
import 'package:replit/api/live_refresh.dart';
import 'package:replit/api/push_service.dart';
import 'package:replit/api/session.dart';
import 'package:replit/i18n/i18n.dart';
import 'package:replit/sound/sound_cues.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/staff_shell.dart' show StaffAccount;

/// App v2.0.12 (27 December 2026): "the sound isn't responsive to every cycle
/// (especially in notification and in the app itself). and make the
/// notification strictly on the lifecycle only (please hear the voices to
/// match their sound specifically on that function only".
void main() {
  const agencies = {'fire', 'police', 'medical', 'barangay'};

  /// Every alert the server sends (replit-backend app/), what tells it from
  /// another of its type, and the recordings of NOTIFICATION SOUNDS that are
  /// its own.
  const alerts = <(String, Map<String, String>, Set<String>)>[
    ('incident_new', {'event': 'incident_new'}, agencies),
    ('incident_reminder', {'event': 'incident_reminder'}, agencies),
    ('neighborhood_alert', {}, {'citizen'}),
    ('nearby_fire_out', {}, {'fire_out'}),
    ('fire_verified', {}, {'far_en', 'far_tl'}),
    ('incident_update', {'event': 'incident_verified'}, {'verified'}),
    ('incident_update', {'event': 'incident_en_route'}, {'on_route'}),
    ('incident_update', {'event': 'incident_arrived'}, {'on_scene'}),
    ('incident_update', {'event': 'incident_resolved'}, {'fire_out'}),
    ('incident_update', {'event': 'incident_rejected'}, {'rejected'}),
    ('incident_update', {'event': 'incident_declined'}, {'rejected'}),
    // A second crew on its way: no stage of the report. It said "Nearby
    // incident" to whoever had reported the fire.
    ('incident_update', {'event': 'responder_dispatched'}, {}),
    ('incident_update', {}, {}),
    ('national_id_reviewed', {}, {'id_verified', 'id_rejected'}),
    ('alarm_request', {}, {'alarm_request_en', 'alarm_request_tl'}),
    ('alarm_raised', {}, {'alarm_raised_en', 'alarm_raised_tl'}),
    (
      'alarm_request_answered',
      {'status': 'approved'},
      {'alarm_raised_en', 'alarm_raised_tl'},
    ),
    ('alarm_request_answered', {'status': 'rejected'}, {}),
    ('fire_code', {'code': 'FC-1'}, {}),
    ('fire_code', {'code': 'FC-5'}, {}),
    ('fire_code', {'code': 'FC-6'}, {'fire_code_en', 'fire_code_tl'}),
    ('fire_code', {'code': 'FC-7'}, {'fire_code_en', 'fire_code_tl'}),
    ('fire_code', {'code': 'FC-8'}, {'fire_code_en', 'fire_code_tl'}),
    ('test', {}, {...agencies, 'citizen'}),
    ('help_requested', {}, {}),
    ('field_request_created', {}, {}),
    ('field_request_answered', {}, {}),
    ('under_control_withdrawn', {}, {}),
    ('report_strike', {}, {}),
    ('map_request_decided', {}, {}),
    ('something_new', {}, {}),
  ];

  tearDown(() {
    StaffAccount.current = null;
    LanguageChoice.current.value = AppLanguage.en;
  });

  group('each recording plays for what it says, and for nothing else', () {
    test('in the open app, whatever a push names', () {
      for (final (type, about, own) in alerts) {
        for (final named in {...SoundCues.categories, 'update', 'none'}) {
          final data = {'type': type, ...about, 'sound_category': named};
          expect(
            AlertSound.ofPush(data),
            own.contains(named) ? named : isNull,
            reason: '$data',
          );
        }
        expect(AlertSound.ofPush({'type': type, ...about}), isNull);
      }
    });

    test('a silent reminder names none, and "New Update!" has its own', () {
      expect(
        AlertSound.ofPush(const {
          'type': 'incident_reminder',
          'sound_category': 'fire',
          'silent': 'true',
        }),
        isNull,
      );
      expect(
        AlertSound.ofPush(const {'type': 'app_update', 'version': '2.0.12'}),
        SoundCues.update,
      );
    });

    test('every recording has something to play for', () {
      expect({for (final (_, _, own) in alerts) ...own}, SoundCues.categories);
    });

    test('on an iPhone, for what is in Notifications', () {
      String? heard(String type, [Map<String, dynamic> data = const {}]) =>
          InboxWatcher.soundFor({'id': '1', 'type': type, 'data': data});
      for (final language in AppLanguage.values) {
        LanguageChoice.current.value = language;
        final end = language == AppLanguage.tl ? 'tl' : 'en';
        for (final staff in [null, ...agencies, 'bfp', 'fire_volunteer']) {
          StaffAccount.current = staff == null ? null : {'agency_type': staff};
          for (final (type, about, own) in alerts) {
            final sound = heard(type, about);
            if (sound != null) {
              expect(own, contains(sound), reason: '$staff $type $about');
            }
          }
          final alarm = staff == null
              ? 'citizen'
              : agencies.contains(staff)
              ? staff
              : 'fire';
          expect(heard('test'), alarm);
          expect(heard('fire_alert'), 'citizen');
          expect(heard('nearby_fire_out'), 'fire_out');
          expect(heard('fire_verified'), 'far_$end');
          expect(heard('app_update'), SoundCues.update);
          // A citizen at that fire feels a raise and hears nothing.
          expect(
            heard('alarm_raised'),
            staff == null ? isNull : 'alarm_raised_$end',
          );
          if (staff != null) {
            expect(heard('incident_new'), alarm);
            expect(heard('alarm_request'), 'alarm_request_$end');
            expect(heard('fire_code', {'code': 'FC-6'}), 'fire_code_$end');
          }
        }
      }
    });

    test('a list row that names another alert’s recording is not '
        'believed', () {
      expect(
        InboxWatcher.soundFor(const {
          'id': '1',
          'type': 'report_strike',
          'data': {'sound_category': 'rejected'},
        }),
        isNull,
      );
    });
  });

  group('alerts that come close together', () {
    late List<String> log;

    /// A ringer that goes by the test's clock and writes down what the phone
    /// does, and when.
    Ringer ringer(WidgetTester tester, {bool muted = false}) {
      log = [];
      final start = tester.binding.clock.now();
      Duration now() => tester.binding.clock.now().difference(start);
      return Ringer(
        now: now,
        play: (sound) async {
          if (!muted) log.add('${now().inMilliseconds} $sound');
          return !muted;
        },
        vibrate: (rhythm) => log.add('${now().inMilliseconds} ~${rhythm.name}'),
      );
    }

    testWidgets('each is heard to its end, with its own vibration and its '
        'own words', (tester) async {
      final phone = ringer(tester);
      void stage(String sound) =>
          unawaited(phone.ring(sound, onTurn: () => log.add('says $sound')));
      stage('verified');
      await tester.pump(const Duration(milliseconds: 500));
      stage('on_route');
      stage('on_scene');
      expect(log, ['says verified', '0 ~alert', '0 verified']);
      await tester.pump(const Duration(seconds: 10));

      // The vibration is the longer one here: 2.3 s, then 0.4 s of rest.
      expect(Rhythm.alert.length, const Duration(milliseconds: 2300));
      expect(log.skip(3), [
        'says on_route',
        '2700 ~alert',
        '2700 on_route',
        'says on_scene',
        '5400 ~alert',
        '5400 on_scene',
      ]);
    });

    testWidgets('a long recording is not cut off by the next', (tester) async {
      final phone = ringer(tester);
      unawaited(phone.ring('fire'));
      unawaited(phone.ring('alarm_raised_en'));
      unawaited(phone.ring(null));
      await tester.pump(const Duration(seconds: 15));
      final raised = 5120 + 400;
      expect(log, [
        '0 ~alert',
        '0 fire',
        '$raised ~raised',
        '$raised alarm_raised_en',
        '${raised + 2769 + 400} ~quiet',
      ]);
    });

    testWidgets('with alert sounds off they only keep out of each other’s '
        'vibration', (tester) async {
      final phone = ringer(tester, muted: true);
      unawaited(phone.ring('fire'));
      await tester.pump(const Duration(milliseconds: 100));
      unawaited(phone.ring('fire'));
      await tester.pump(const Duration(seconds: 6));
      expect(log, ['0 ~alert', '2700 ~alert']);
    });

    testWidgets('after 20 seconds of waiting it is said and no longer '
        'rung', (tester) async {
      final phone = ringer(tester);
      for (var i = 0; i < 6; i++) {
        unawaited(phone.ring('fire', onTurn: () => log.add('says $i')));
      }
      expect(log.last, 'says 5', reason: 'its words come at once');
      await tester.pump(const Duration(seconds: 40));
      expect(log.where((line) => line.endsWith(' fire')), hasLength(4));
      expect(log.where((line) => line.startsWith('says')), hasLength(6));
    });

    testWidgets('a push that names another alert’s recording only '
        'vibrates', (tester) async {
      Ringer.instance = ringer(tester);
      // Backend v1.12.64 sent this for every crew after the first.
      PushService.instance.onForeground(
        const RemoteMessage(
          data: {
            'type': 'incident_update',
            'event': 'responder_dispatched',
            'sound_category': 'citizen',
          },
        ),
      );
      await tester.pump(const Duration(seconds: 3));
      expect(log, ['0 ~quiet']);

      PushService.instance.onForeground(
        const RemoteMessage(
          data: {
            'type': 'incident_update',
            'event': 'incident_en_route',
            'sound_category': 'on_route',
          },
        ),
      );
      await tester.pump();
      expect(log.skip(1), ['3000 ~alert', '3000 on_route']);
    });

    testWidgets('the banner of a fire’s next stage takes the place of the '
        'one before', (tester) async {
      Ringer.instance = ringer(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          scaffoldMessengerKey: PushService.messengerKey,
          navigatorKey: PushService.navigatorKey,
          home: const Scaffold(),
        ),
      );
      void push(String event, String sound, String title, String fire) =>
          PushService.instance.onForeground(
            RemoteMessage(
              notification: RemoteNotification(title: title, body: 'Near you.'),
              data: {
                'type': 'incident_update',
                'event': event,
                'sound_category': sound,
                'area_id': fire,
              },
            ),
          );
      push('incident_verified', 'verified', 'Report acknowledged', 'f1');
      push('incident_en_route', 'on_route', 'Help is on the way', 'f1');
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(find.text('Report acknowledged'), findsOneWidget);
      expect(find.text('Help is on the way'), findsNothing);

      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Report acknowledged'), findsNothing);
      expect(find.text('Help is on the way'), findsOneWidget);

      // News of another fire waits until this has been read.
      push('incident_resolved', 'fire_out', 'Fire out', 'f2');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Help is on the way'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Fire out'), findsOneWidget);
      await tester.pump(const Duration(seconds: 12));
      await tester.pumpAndSettle();
    });
  });

  group('an iPhone, where no push arrives', () {
    late List<Map<String, dynamic>> inbox;
    late List<String> rung;
    var reads = 0;
    var next = 0;

    Map<String, dynamic> news(
      String event, {
      String type = 'incident_update',
      Duration ago = Duration.zero,
    }) => {
      'id': '${++next}',
      'type': type,
      'title': event,
      'body': 'Near Boni Avenue.',
      'created_at': DateTime.now()
          .subtract(ago)
          // Two rows never share a time.
          .add(Duration(milliseconds: next))
          .toUtc()
          .toIso8601String(),
      'data': {'event': event, 'area_id': 'f1'},
    };

    Future<void> signIn(String who) async {
      final body = base64Url.encode(utf8.encode(jsonEncode({'sub': who})));
      Session.instance.setTokens(accessToken: 'h.$body.s');
    }

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      inbox = [];
      rung = [];
      reads = 0;
      Ringer.instance = Ringer(
        now: () => Duration.zero,
        play: (sound) async {
          rung.add(sound);
          return true;
        },
        vibrate: (_) {},
      );
      InboxWatcher.instance.useApi(
        ApiClient(
          client: MockClient((_) async {
            reads++;
            return http.Response(jsonEncode(inbox), 200);
          }),
        ),
      );
      await signIn('citizen');
    });

    tearDown(() async {
      InboxWatcher.instance.stop();
      await Session.instance.clear();
    });

    testWidgets('three stages between two reads are all heard, in their '
        'order', (tester) async {
      inbox = [news('incident_new', ago: const Duration(hours: 1))];
      await InboxWatcher.instance.poll();
      expect(rung, isEmpty, reason: 'there before watching began');

      for (final stage in [
        'incident_verified',
        'incident_en_route',
        'incident_arrived',
      ]) {
        inbox.insert(0, news(stage));
      }
      await InboxWatcher.instance.poll();
      await tester.pump(const Duration(seconds: 20));
      expect(rung, ['verified', 'on_route', 'on_scene']);

      await InboxWatcher.instance.poll();
      await tester.pump(const Duration(seconds: 20));
      expect(rung, hasLength(3), reason: 'each is rung once');
    });

    testWidgets('news that came while the app was away rings once, for the '
        'newest', (tester) async {
      final watcher = InboxWatcher.instance..start(force: true);
      await tester.pump(const Duration(seconds: 1));
      watcher.didChangeAppLifecycleState(AppLifecycleState.paused);
      inbox = [news('incident_en_route'), news('incident_verified')];
      watcher.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 10));
      expect(rung, ['on_route']);
      watcher.stop();
    });

    testWidgets('another account that signs in does not hear its old '
        'news', (tester) async {
      inbox = [news('incident_verified', ago: const Duration(hours: 3))];
      await InboxWatcher.instance.poll();

      await signIn('another');
      inbox = [
        news('incident_resolved', ago: const Duration(hours: 1)),
        news('incident_arrived', ago: const Duration(hours: 2)),
      ];
      await InboxWatcher.instance.poll();
      await tester.pump(const Duration(seconds: 20));
      expect(rung, isEmpty);
    });

    testWidgets('the answer to a map change is only in the list', (
      tester,
    ) async {
      final before = Buzz.buzzes;
      inbox = [news('incident_new', ago: const Duration(hours: 1))];
      await InboxWatcher.instance.poll();
      inbox.insert(0, news('', type: 'map_request_decided'));
      await InboxWatcher.instance.poll();
      await tester.pump(const Duration(seconds: 5));
      expect(rung, isEmpty);
      expect(Buzz.buzzes, before);
    });

    testWidgets('it looks at once when the server says a fire changed', (
      tester,
    ) async {
      final saved = LiveRefresh.feedFor;
      final feeds = <String, _Feed>{};
      LiveRefresh.feedFor = (channel) => feeds[channel] = _Feed();
      addTearDown(() => LiveRefresh.feedFor = saved);
      StaffAccount.current = {'agency_type': 'bfp'};

      final watcher = InboxWatcher.instance..start(force: true);
      await tester.pump(const Duration(seconds: 1));
      expect(feeds.keys, {'map:areas', 'agency:bfp'});
      expect(reads, 1);

      // The change is told first, its news is written a moment later.
      feeds['map:areas']!.pushes.add({'type': 'area'});
      await tester.pump(const Duration(milliseconds: 300));
      expect(reads, 2);
      inbox = [news('incident_new', type: 'incident_new')];
      await tester.pump(const Duration(seconds: 3));
      expect(reads, 3);
      expect(rung, ['fire']);

      // A crew's position is no news, and 15 s without any is a read too.
      feeds['map:areas']!.pushes.add({'type': 'responder_location'});
      await tester.pump(const Duration(seconds: 1));
      expect(reads, 3);
      await tester.pump(InboxWatcher.every);
      expect(reads, 4);

      watcher.didChangeAppLifecycleState(AppLifecycleState.paused);
      expect(feeds['map:areas']!.pushes.hasListener, isFalse);
      watcher.stop();
    });
  });

  group('Android, with the app closed', () {
    const app = 'android/app/src/main';
    String read(String path) => File(path).readAsStringSync();
    String code(String name) => read('$app/kotlin/com/m2stz/replit/$name.kt');

    test('RepLiT shows its alerts itself', () {
      final manifest = read('$app/AndroidManifest.xml');
      // Two services for the same messages: Android would pick either.
      expect(
        manifest,
        matches(
          RegExp(
            r'<service\s+android:name="io\.flutter\.plugins\.firebase\.'
            r'messaging\.FlutterFirebaseMessagingService"\s+'
            r'tools:node="remove" />',
          ),
        ),
      );
      expect(
        manifest,
        matches(
          RegExp(
            r'<service\s+android:name="\.AlertService"\s+'
            r'android:exported="false">\s+<intent-filter>\s+'
            r'<action android:name="com\.google\.firebase\.MESSAGING_EVENT" />',
          ),
        ),
      );
      expect(
        read('android/app/build.gradle.kts'),
        contains('implementation("com.google.firebase:firebase-messaging")'),
      );
    });

    test('an alert about a live fire says it is an alarm', () {
      final service = code('AlertService');
      final list = service.substring(service.indexOf('val LIVE_FIRE'));
      final types = RegExp(
        r'"(\w+)"',
      ).allMatches(list.substring(0, list.indexOf(')'))).map((m) => m[1]);
      expect(types, {
        'incident_new',
        'incident_reminder',
        'neighborhood_alert',
        'nearby_fire_out',
        'incident_update',
        'alarm_request',
        'alarm_request_answered',
        'alarm_raised',
        'fire_code',
        'help_requested',
      });
      expect({for (final (type, _, _) in alerts) type}, containsAll(types));
    });

    test('a tap opens the alert that was tapped, and opens it once', () {
      // Android's own bundle opened the app and nothing more; ours names the
      // newest alert in it.
      final service = code('AlertService');
      expect(
        service,
        contains('notificationBuilder.setGroup(AlertTap.BUNDLE)'),
      );
      expect(service, contains('.setContentIntent(AlertTap.onBundle(this))'));
      // Firebase's plugin reads the intent in super: what it is to find there
      // is settled before that, both ways into the app.
      final activity = code('MainActivity');
      int at(String what) {
        final index = activity.indexOf(what);
        expect(index, isNonNegative, reason: what);
        return index;
      }

      expect(
        at('AlertTap.read(this, intent, again)'),
        lessThan(at('super.onCreate(savedInstanceState)')),
      );
      expect(
        at('AlertTap.read(this, intent)'),
        lessThan(at('super.onNewIntent(intent)')),
      );
      // Android gives the intent to the app again when it had closed it.
      expect(activity, contains('val again = savedInstanceState != null ||'));
      expect(activity, contains('FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY'));
    });

    test('its waits are longer than any recording and any rhythm', () {
      final service = code('AlertService');
      int constant(String name) => int.parse(
        RegExp(
          '$name = ([0-9_]+)L',
        ).firstMatch(service)![1]!.replaceAll('_', ''),
      );
      for (final sound in SoundCues.categories) {
        expect(
          constant('LONGEST_SOUND'),
          // And a second for a slow phone to begin.
          greaterThan(SoundCues.lengthOf(sound).inMilliseconds + 1000),
          reason: sound,
        );
      }
      for (final rhythm in Rhythm.values) {
        expect(
          constant('LONGEST_RHYTHM'),
          greaterThan(rhythm.length.inMilliseconds),
          reason: rhythm.name,
        );
      }
    });

    test('its channels vibrate as the open app does', () {
      final channels = code('AlertChannels');
      for (final rhythm in Rhythm.values) {
        expect(
          channels,
          contains('longArrayOf(${rhythm.pattern.join(', ')})'),
          reason: rhythm.name,
        );
      }
    });
  });
}

/// A channel the test pushes messages into.
class _Feed implements LiveFeed {
  final StreamController<Map<String, dynamic>> pushes =
      StreamController.broadcast(sync: true);

  @override
  ValueListenable<bool> get live => ValueNotifier(true);

  @override
  ValueListenable<bool> get denied => ValueNotifier(false);

  @override
  Stream<Map<String, dynamic>> get messages => pushes.stream;

  @override
  void start() {}

  @override
  void pause() {}

  @override
  void resume() {}

  @override
  Future<void> dispose() async {}
}
