import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_cache.dart';
import 'package:replit/api/api_client.dart';
import 'package:replit/api/map_cache.dart';
import 'package:replit/api/report_queue.dart';
import 'package:replit/api/session.dart';
import 'package:replit/api/session_end.dart';

/// The offline report queue ("05 Map — offline queue"). A report is an
/// emergency call in another form: the queue must not lose one, and must not
/// send one twice — a duplicate counts one resident as two corroborating
/// reporters.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final queue = ReportQueue.instance;
  late Directory dir;

  // What the fake server has been asked, and what it will answer.
  late List<http.BaseRequest> seen;
  late List<Map<String, dynamic>> mine;
  late http.Response Function() submitReply;
  late bool reachable;

  /// Answers /reports/mine in place of [mine], when set.
  late http.Response Function()? mineReply;

  ApiClient api() => ApiClient(
    client: MockClient((req) async {
      seen.add(req);
      if (!reachable) throw http.ClientException('no route to host');
      if (req.url.path.endsWith('/reports/mine')) {
        return mineReply?.call() ?? http.Response(jsonEncode(mine), 200);
      }
      if (req.url.path.endsWith('/reports/submit')) return submitReply();
      return http.Response('{}', 404);
    }),
  );

  int submits() =>
      seen.where((r) => r.url.path.endsWith('/reports/submit')).length;

  Future<QueuedReport> enqueueOne({
    double lat = 14.5378,
    bool? testing,
    bool reached = false,
  }) => queue.enqueue(
    lat: lat,
    lng: 121.0014,
    accuracyM: 6,
    agencies: const ['fire_volunteer'],
    notes: 'smoke from the second floor',
    photoBytes: const [0xFF, 0xD8, 0xFF, 0xD9],
    testing: testing,
    reached: reached,
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('report_queue_test');
    seen = [];
    mine = [];
    reachable = true;
    mineReply = null;
    submitReply = () => http.Response(
      jsonEncode({'id': 'r1', 'area_id': 'a1', 'area_designation': 'Area 1.2'}),
      201,
    );
    queue.reset();
    queue.configureForTest(api: api(), dir: dir);
  });

  tearDown(() {
    queue.reset();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('a queued report keeps its photo on the phone and waits', () async {
    final r = await enqueueOne();
    expect(queue.pending.value, hasLength(1));
    expect(queue.offline.value, isTrue);
    expect(File(r.photoPath).readAsBytesSync(), [0xFF, 0xD8, 0xFF, 0xD9]);
  });

  test(
    'when the signal returns it sends, and cleans up after itself',
    () async {
      final r = await enqueueOne();
      final delivered = queue.delivered.first;

      expect(await queue.flush(), 1);
      expect(submits(), 1);
      expect(queue.pending.value, isEmpty);
      expect(queue.offline.value, isFalse);
      expect(File(r.photoPath).existsSync(), isFalse);
      expect((await delivered).id, r.id);
    },
  );

  test('a report that already landed is not sent a second time', () async {
    // The first attempt reached the server; only its reply was lost.
    final r = await enqueueOne();
    mine = [
      {
        'id': 'r1',
        'device_lat': r.lat,
        'device_lng': r.lng,
        'area_id': 'a1',
        'created_at': DateTime.now().toUtc().toIso8601String(),
      },
    ];

    expect(await queue.flush(), 1);
    expect(submits(), 0, reason: 'a resend would double-count the reporter');
    expect(queue.pending.value, isEmpty);
  });

  test(
    'a neighbour a few metres away is not mistaken for this report',
    () async {
      await enqueueOne(lat: 14.5378);
      mine = [
        {
          'device_lat': 14.53781,
          'device_lng': 121.0014,
          'created_at': DateTime.now().toUtc().toIso8601String(),
        },
      ];
      await queue.flush();
      expect(submits(), 1);
    },
  );

  test('with still no signal it keeps the report and says offline', () async {
    await enqueueOne();
    reachable = false;

    expect(await queue.flush(), 0);
    expect(queue.pending.value, hasLength(1));
    expect(queue.offline.value, isTrue);
  });

  test('a server error is not a refusal: the report waits for later', () async {
    await enqueueOne();
    submitReply = () => http.Response('{"detail":"try later"}', 503);

    await queue.flush();
    expect(queue.pending.value, hasLength(1));
    expect(queue.offline.value, isFalse, reason: 'the server did answer');
  });

  test('a report the server refuses is dropped, and says why', () async {
    await enqueueOne();
    submitReply = () =>
        http.Response('{"detail":"Photo must be JPEG or PNG."}', 400);

    await queue.flush();
    expect(queue.pending.value, isEmpty, reason: 'resending gets the same no');
    expect(queue.lastRejection.value, isNotNull);
  });

  // v2.0.16: an app opened without internet finds out late what the server
  // has against the account. None of it is about the fire.
  group('what the server has against the account costs no report', () {
    http.Response refusal(int status, String code) =>
        http.Response(jsonEncode({'error': code, 'message': 'No.'}), status);

    late int ended;

    setUp(() async {
      ended = 0;
      SessionEnd.onTrip = ({required now}) {
        ended++;
        return true;
      };
      await Session.instance.clear();
      ApiClient.signedInHere();
      Session.instance.setTokens(accessToken: 't', email: 'm@example.com');
    });

    tearDown(() async {
      SessionEnd.onTrip = null;
      ApiClient.signedInHere();
      await Session.instance.clear();
    });

    for (final (name, status, code) in [
      ('opened on another phone', 403, 'signed_in_elsewhere'),
      ('set to be deleted', 403, 'account_pending_deletion'),
      ('its organization suspended', 403, 'organization_suspended'),
      ('its email to confirm', 403, 'email_not_verified'),
    ]) {
      test('$name: asked about earlier reports', () async {
        await enqueueOne();
        mineReply = () => refusal(status, code);
        expect(await queue.flush(), 0);
        expect(submits(), 0);
        expect(queue.pending.value, hasLength(1));
        expect(queue.lastRejection.value, isNull);

        // Put right, it goes out.
        mineReply = null;
        expect(await queue.flush(), 1);
        expect(queue.pending.value, isEmpty);
      });
    }

    for (final code in [
      'signed_in_elsewhere',
      'account_pending_deletion',
      'email_not_verified',
      'phone_not_verified',
    ]) {
      test('$code: asked to take the report', () async {
        await enqueueOne();
        submitReply = () => refusal(403, code);
        expect(await queue.flush(), 0);
        expect(submits(), 1);
        expect(queue.pending.value, hasLength(1));
        expect(queue.lastRejection.value, isNull);
      });
    }

    for (final early in [true, false]) {
      test('the sign-in is over (${early ? 'the look' : 'the report'}): it '
          'waits for the next one', () async {
        await enqueueOne();
        if (early) {
          mineReply = () => refusal(401, 'unauthorized');
        } else {
          submitReply = () => refusal(401, 'unauthorized');
        }
        expect(await queue.flush(), 0);
        expect(queue.pending.value, hasLength(1));
        expect(queue.lastRejection.value, isNull);
        expect(Session.instance.isAuthenticated, isFalse);
        await Future<void>.delayed(SessionEnd.after * 1.2);
        expect(ended, 1, reason: 'the app goes to the sign-in page');
      });
    }

    test('too many ask at once, or another page answers: later', () async {
      await enqueueOne();
      for (final reply in [
        () => refusal(429, 'too_many_requests'),
        () => http.Response('<html>Sign in to CAFE</html>', 200),
        () => http.Response('<html>403</html>', 403),
      ]) {
        submitReply = reply;
        expect(await queue.flush(), 0);
        expect(queue.pending.value, hasLength(1));
        expect(queue.lastRejection.value, isNull);
      }
      expect(submits(), 3);
    });
  });

  group('a report the server has already', () {
    http.Response open() => http.Response(
      '{"error":"report_in_progress","message":"You have a report open."}',
      409,
    );

    test(
      'arrived after the look: sent, and nobody hears it was refused',
      () async {
        final r = await enqueueOne();
        submitReply = () {
          mine = [
            {
              'device_lat': r.lat,
              'device_lng': r.lng,
              'area_id': 'a1',
              'created_at': DateTime.now().toUtc().toIso8601String(),
            },
          ];
          return open();
        };
        final delivered = queue.delivered.first;
        expect(await queue.flush(), 1);
        expect((await delivered).id, r.id);
        expect(queue.pending.value, isEmpty);
        expect(queue.lastRejection.value, isNull);
      },
    );

    test('another one is open: refused, and it says why', () async {
      await enqueueOne();
      submitReply = open;
      expect(await queue.flush(), 0);
      expect(queue.pending.value, isEmpty);
      expect(queue.lastRejection.value, 'You have a report open.');
    });

    test('nobody can say which: refused, as before', () async {
      await enqueueOne();
      submitReply = () {
        mineReply = () => http.Response('{"error":"down"}', 503);
        return open();
      };
      expect(await queue.flush(), 0);
      expect(queue.lastRejection.value, 'You have a report open.');
    });
  });

  // The developers test with accounts of their own on the live system, whose
  // fires reach only each other (server v1.12.66).
  group('a testing account’s report stays among the testing accounts', () {
    void signIn({required bool? testing}) => ApiCache.instance.put(
      ApiCache.me,
      testing == null ? null : {'id': 'u', 'is_practice': testing},
    );

    for (final (report, account, what) in [
      (true, true, 'sent'),
      (true, false, 'dropped'),
      (true, null, 'kept'),
      (false, false, 'sent'),
      (false, true, 'kept'),
      (false, null, 'sent'),
      (null, false, 'sent'),
      (null, true, 'sent'),
      (null, null, 'sent'),
    ]) {
      String of(bool? testing) => switch (testing) {
        true => 'a testing',
        false => 'a real',
        null => 'an unknown',
      };
      test('${of(report)} one with ${of(account)} account: $what', () async {
        final r = await enqueueOne(testing: report);
        signIn(testing: account);
        expect(await queue.flush(), what == 'sent' ? 1 : 0);
        expect(submits(), what == 'sent' ? 1 : 0);
        expect(queue.pending.value, hasLength(what == 'kept' ? 1 : 0));
        expect(File(r.photoPath).existsSync(), what == 'kept');
        expect(queue.lastRejection.value, isNull);
      });
    }

    test('one that has to wait holds nothing back', () async {
      await enqueueOne(testing: true);
      await enqueueOne(testing: false, lat: 14.6);
      signIn(testing: true);
      expect(await queue.flush(), 1);
      expect(queue.pending.value.single.testing, isFalse);
      signIn(testing: false);
      expect(await queue.flush(), 1);
      expect(queue.pending.value, isEmpty);
    });

    test('known from the account on the phone', () {
      expect(ReportQueue.testingAccount, isNull);
      signIn(testing: true);
      expect(ReportQueue.testingAccount, isTrue);
      signIn(testing: false);
      expect(ReportQueue.testingAccount, isFalse);
      ApiCache.instance.put(ApiCache.me, {'id': 'u'});
      expect(ReportQueue.testingAccount, isFalse);
    });

    test('kept with the report, and read from one saved before', () async {
      for (final testing in [true, false, null]) {
        final r = await enqueueOne(testing: testing);
        final json = jsonDecode(jsonEncode(r.toJson())) as Map<String, dynamic>;
        expect(QueuedReport.fromJson(json).testing, testing);
        json.remove('testing');
        expect(QueuedReport.fromJson(json).testing, isNull);
      }
    });
  });

  test('saved with the server in reach, it does not say there is no '
      'signal', () async {
    await enqueueOne(reached: true);
    expect(queue.offline.value, isFalse);
  });

  test('a queued report survives the app being closed', () async {
    final r = await enqueueOne();
    queue.reset(); // as if the process died
    queue.configureForTest(api: api(), dir: dir);

    await queue.load();
    expect(queue.pending.value.single.id, r.id);
    expect(queue.pending.value.single.agencies, ['fire_volunteer']);
  });

  test('one whose photo is gone is not kept pretending to wait', () async {
    final r = await enqueueOne();
    File(r.photoPath).deleteSync();
    queue.reset();
    queue.configureForTest(api: api(), dir: dir);

    await queue.load();
    expect(queue.pending.value, isEmpty);
  });

  group('an update that moves the app to another folder (v2.0.18)', () {
    /// What an iPhone does: everything is there, under another address.
    Future<Directory> update() async {
      final next = Directory.systemTemp.createTempSync('report_queue_next');
      Directory(
        '${dir.path}/report_queue',
      ).renameSync('${next.path}/report_queue');
      dir.deleteSync(recursive: true);
      dir = next;
      queue.reset();
      queue.configureForTest(api: api(), dir: dir);
      await queue.load();
      return next;
    }

    test('keeps what waits, with its photo, and sends it', () async {
      final r = await enqueueOne();
      final next = await update();
      final kept = queue.pending.value.single;
      expect(kept.id, r.id);
      expect(kept.photoPath, startsWith(next.path));
      expect(await queue.flush(), 1);
      expect(submits(), 1);
      expect(File(kept.photoPath).existsSync(), isFalse, reason: 'cleaned up');
    });

    test('and again at the next one', () async {
      await enqueueOne();
      await update();
      final second = await enqueueOne();
      final next = await update();
      expect(queue.pending.value, hasLength(2));
      expect(queue.pending.value.last.id, second.id);
      for (final r in queue.pending.value) {
        expect(r.photoPath, startsWith(next.path));
        expect(File(r.photoPath).existsSync(), isTrue);
      }
    });

    test('one whose photo is gone is still not kept', () async {
      final r = await enqueueOne();
      File(r.photoPath).deleteSync();
      await update();
      expect(queue.pending.value, isEmpty);
    });
  });

  group('map cache', () {
    test('each layer keeps its own age, and the oldest is reported', () async {
      SharedPreferences.setMockInitialValues({
        'map_cache_v1_hydrants': '[]',
        'map_cache_v1_hydrants_at': DateTime.now()
            .subtract(const Duration(days: 3))
            .toUtc()
            .toIso8601String(),
      });
      await MapCache.instance.put('evac', const [
        {'name': 'Pasay Sports Complex'},
      ]);

      final saved = await MapCache.instance.savedAt();
      expect(
        DateTime.now().difference(saved!).inDays,
        3,
        reason: 'fresh shelters must not make old hydrants look fresh',
      );
      final stale = await MapCache.instance.stale();
      expect(stale, contains('hydrants'));
      expect(stale, isNot(contains('evac')));
      expect(stale, contains('water'), reason: 'never saved');
      expect(await MapCache.instance.get('evac'), hasLength(1));
    });
  });
}
