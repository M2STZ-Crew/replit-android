import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/api/push_service.dart';
import 'package:replit/api/report_job.dart';
import 'package:replit/api/report_queue.dart';
import 'package:replit/api/session.dart';
import 'package:replit/models/active_report.dart';
import 'package:replit/screens/report_status_screen.dart';
import 'package:replit/theme.dart';
import 'package:replit/widgets/saved_report_note.dart';
import 'package:replit/widgets/still_burning.dart';

class _Scheduler extends ReportJobScheduler {
  final List<String> calls = [];

  @override
  Future<void> schedule(String name) async => calls.add('schedule');

  @override
  Future<void> cancel(String name) async => calls.add('cancel');
}

/// A report saved without a signal goes out with RepLiT closed, and one that
/// waited for more than an hour only when it is still burning (v2.0.17).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final queue = ReportQueue.instance;
  const key = 'report_queue_v1';
  late Directory dir;
  late _Scheduler scheduler;

  /// The form of each report the server was sent.
  late List<String> sent;
  late bool connected;
  late int status;

  ApiClient api() => ApiClient(
    client: MockClient.streaming((req, body) async {
      final form = utf8.decode(await body.toBytes(), allowMalformed: true);
      if (!connected) throw http.ClientException('No signal');
      if (req.url.path.endsWith('/reports/mine')) {
        return http.StreamedResponse(Stream.value(utf8.encode('[]')), 200);
      }
      if (req.url.path.endsWith('/reports/submit')) sent.add(form);
      return http.StreamedResponse(
        Stream.value(
          utf8.encode(
            jsonEncode({'id': 'r1', 'area_id': 'a1', 'message': 'Not now.'}),
          ),
        ),
        status,
      );
    }),
  );

  Map<String, String> fields() => {
    for (final field in RegExp(
      r'name="(\w+)"\r\n\r\n(.*)\r\n',
    ).allMatches(sent.single))
      field.group(1)!: field.group(2)!,
  };

  Future<QueuedReport> save({bool byHand = false, bool mocked = false}) =>
      queue.enqueue(
        lat: 14.5378,
        lng: 121.0014,
        accuracyM: byHand ? null : 6,
        byHand: byHand,
        mocked: mocked,
        agencies: const ['fire_volunteer'],
        notes: '',
        photoBytes: const [0xFF, 0xD8, 0xFF, 0xD9],
      );

  /// As if it had been written [minutes] ago, and the app started since.
  Future<void> ago(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    final list = (jsonDecode(prefs.getString(key)!) as List)
        .cast<Map<String, dynamic>>();
    for (final report in list) {
      report['queued_at'] = DateTime.now()
          .toUtc()
          .subtract(Duration(minutes: minutes))
          .toIso8601String();
    }
    await prefs.setString(key, jsonEncode(list));
    queue.reset();
    await queue.load();
  }

  Future<List<String>> stored() async {
    final raw = (await SharedPreferences.getInstance()).getString(key);
    return [
      for (final r in raw == null ? const <dynamic>[] : jsonDecode(raw) as List)
        (r as Map)['id'] as String,
    ];
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'access_token': 'a1',
      'refresh_token': 'r1',
    });
    Session.instance.setTokens(accessToken: 'a1', refreshToken: 'r1');
    dir = Directory.systemTemp.createTempSync('saved_report_job_test');
    sent = [];
    connected = true;
    status = 201;
    ReportJob.schedulerOverride = scheduler = _Scheduler();
    StillBurning.reset();
    ActiveReportStore.reset();
    queue.reset();
    queue.configureForTest(api: api(), dir: dir);
  });

  tearDown(() {
    queue.reset();
    ReportJob.stopListening();
    ReportJob.schedulerOverride = null;
    debugDefaultTargetPlatformOverride = null;
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  group('the job', () {
    test('is given while a report waits, and taken back', () async {
      await save();
      expect(scheduler.calls.last, 'schedule');
      await queue.flush();
      expect(scheduler.calls.last, 'cancel');
      expect(queue.pending.value, isEmpty);
    });

    test('is there again after the app was started again', () async {
      await save();
      scheduler.calls.clear();
      queue.reset();
      await queue.load();
      expect(scheduler.calls, ['schedule']);
    });

    test('sends it with the app closed, and is then done', () async {
      await save();
      queue.reset();
      expect(await ReportJob.run(), isTrue);
      expect(sent, hasLength(1));
      expect(await stored(), isEmpty);
    });

    test('tries again without a signal or while the server is down', () async {
      await save();
      queue.reset();
      connected = false;
      expect(await ReportJob.run(), isFalse);
      queue.reset();
      connected = true;
      status = 503;
      expect(await ReportJob.run(), isFalse);
      expect(await stored(), hasLength(1));
    });

    test('has nothing to do while nobody is signed in', () async {
      await save();
      queue.reset();
      await Session.instance.clear();
      expect(await ReportJob.run(), isTrue);
      expect(sent, isEmpty);
      expect(await stored(), hasLength(1));
    });

    test('leaves a report from long ago until somebody is asked', () async {
      await save();
      await ago(61);
      expect(scheduler.calls.last, 'cancel');
      queue.reset();
      expect(await ReportJob.run(), isTrue, reason: 'no use in trying again');
      expect(sent, isEmpty);
      expect(await stored(), hasLength(1));
    });

    test('lets the open app do it', () async {
      ReportJob.listen();
      await save();
      expect(await ReportJob.run(), isTrue);
      expect(sent, hasLength(1));
      expect(queue.pending.value, isEmpty, reason: 'the open app knows');
    });

    test('does it itself when the open app does not answer', () async {
      await save();
      queue.reset();
      // A start before, whose isolate is gone.
      final gone = ReceivePort();
      IsolateNameServer.registerPortWithName(
        gone.sendPort,
        'replit-saved-report',
      );
      gone.close();
      expect(
        await ReportJob.run(patience: const Duration(milliseconds: 50)),
        isTrue,
      );
      expect(sent, hasLength(1));
    });

    test('an iPhone has none, and says to keep the app open', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await save();
      expect(scheduler.calls, isEmpty);
      expect(
        savedReportText(),
        'Saved on this phone. Keep RepLiT open until it is sent.',
      );
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(savedReportText(), contains('sends itself'));
    });

    test('what the job sent is not sent again by the app', () async {
      final first = await save();
      // The job ran beside it, and changed the list on the phone.
      await (await SharedPreferences.getInstance()).setString(key, '[]');
      final second = await save();
      expect(await stored(), [second.id]);
      expect([for (final r in queue.pending.value) r.id], [second.id]);
      expect(first.id, isNot(second.id));
    });
  });

  group('what goes with it', () {
    test('how long it waited, and a place set on the map', () async {
      await save(byHand: true);
      await ago(25);
      await queue.flush();
      expect(
        int.parse(fields()['waited_s']!),
        inInclusiveRange(25 * 60, 25 * 60 + 30),
      );
      expect(fields()['place'], 'by_hand');
      expect(fields().containsKey('device_gps_accuracy_m'), isFalse);
    });

    test('that an app made its place up (v2.0.18)', () async {
      await save(mocked: true);
      await ago(1);
      await queue.flush();
      expect(fields()['place'], 'mocked');
    });

    test('nothing of a place that the phone was at', () async {
      await save();
      await queue.flush();
      expect(fields().containsKey('place'), isFalse);
    });

    test('no time at all from a clock that went back', () async {
      await save();
      await ago(-90);
      expect(queue.pending.value.single.mayBeOver, isFalse);
      await queue.flush();
      expect(fields()['waited_s'], '0');
      expect(fields().containsKey('place'), isFalse);
    });
  });

  group('after more than an hour', () {
    test('it is asked about once there is a signal', () async {
      await save();
      await ago(61);
      connected = false;
      await queue.flush();
      expect(queue.asks.value, isNull);
      connected = true;
      await queue.flush();
      expect(queue.asks.value?.id, queue.pending.value.single.id);
      expect(sent, isEmpty);
    });

    test('still burning: it goes out, with its age', () async {
      await save();
      await ago(200);
      expect(await queue.confirm(queue.pending.value.single), 1);
      expect(int.parse(fields()['waited_s']!), greaterThanOrEqualTo(200 * 60));
      expect(queue.asks.value, isNull);
    });

    test('said without a signal, it holds for another hour', () async {
      await save();
      await ago(200);
      connected = false;
      await queue.confirm(queue.pending.value.single);
      queue.reset();
      await queue.load();
      expect(queue.pending.value.single.mayBeOver, isFalse);
      expect(scheduler.calls.last, 'schedule');
    });

    test('no longer: it is gone, photo and all', () async {
      final report = await save();
      await ago(200);
      await queue.flush();
      await queue.discard(queue.pending.value.single);
      expect(sent, isEmpty);
      expect(await stored(), isEmpty);
      expect(queue.asks.value, isNull);
      expect(File(report.photoPath).existsSync(), isFalse);
      expect(scheduler.calls.last, 'cancel');
    });
  });

  group('"Is it still burning?"', () {
    Future<void> app(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          navigatorKey: PushService.navigatorKey,
          scaffoldMessengerKey: PushService.messengerKey,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    ReportStatusScreen.redirectIfReporting(context),
                child: const Text('SOS'),
              ),
            ),
          ),
        ),
      );
    }

    /// Two hours old. The photo is on the disk, which a pretend clock can't
    /// wait for.
    Future<void> old(WidgetTester tester) => tester.runAsync(() async {
      await save();
      await ago(120);
    });

    /// Presses it, and lets the disk do its part.
    Future<void> press(WidgetTester tester, String label) async {
      await tester.tap(find.text(label));
      for (var i = 0; i < 8; i++) {
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
      }
      await tester.pumpAndSettle();
    }

    testWidgets('comes up over any page, and sends it', (tester) async {
      await app(tester);
      await old(tester);
      queue.asks.value = queue.pending.value.single;
      unawaited(StillBurning.offer());
      await tester.pumpAndSettle();
      expect(find.text('Is it still burning?'), findsOneWidget);
      expect(find.textContaining('could not be sent.'), findsOneWidget);
      await press(tester, 'Yes, send it');
      expect(sent, hasLength(1));
      expect(find.text('Is it still burning?'), findsNothing);
    });

    testWidgets('waits while a new report is being written', (tester) async {
      await app(tester);
      await old(tester);
      queue.asks.value = queue.pending.value.single;
      ReportComposer.enter();
      unawaited(StillBurning.offer());
      await tester.pumpAndSettle();
      expect(find.text('Is it still burning?'), findsNothing);
      ReportComposer.leave();
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Is it still burning?'), findsOneWidget);
    });

    testWidgets('an old one does not stand in the way of a new fire', (
      tester,
    ) async {
      await app(tester);
      await old(tester);
      await tester.tap(find.text('SOS'));
      await tester.pumpAndSettle();
      expect(find.text('Is it still burning?'), findsOneWidget);
      await press(tester, 'No, delete it');
      expect(queue.pending.value, isEmpty);
      await tester.tap(find.text('SOS'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('closed without an answer, it asks again later', (
      tester,
    ) async {
      await app(tester);
      await old(tester);
      queue.asks.value = queue.pending.value.single;
      unawaited(StillBurning.offer());
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(queue.pending.value, hasLength(1));
      unawaited(StillBurning.offer());
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
    });
  });
}
