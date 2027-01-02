import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:replit/api/api_client.dart';
import 'package:replit/api/report_queue.dart';
import 'package:replit/api/session.dart';
import 'package:replit/location/live_position.dart';
import 'package:replit/location/responder_tracker.dart';

import 'caching_geo.dart';

/// A phone with signal bars, or a Wi-Fi, and no answer (v2.0.17). "I am
/// going", a crew's position and a saved report waited for ever then.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Session.instance.setTokens(accessToken: 'token');
  });

  Future<Object?> report(ApiClient api) => api.submitReport(
    lat: 14.5,
    lng: 121,
    agencies: const ['fire_volunteer'],
    photoBytes: const [1, 2, 3],
  );

  final calls = <String, (Future<Object?> Function(ApiClient), int)>{
    'going': ((api) => api.selfDispatch('a1'), 25),
    'arrived': ((api) => api.markArrived('a1'), 25),
    'the fires': ((api) => api.getMyReports(), 25),
    'a report with its photo': (report, 75),
    'a crew\'s position': (
      (api) => api.postResponderLocation(
        'a1',
        lat: 14.5,
        lng: 121,
        at: DateTime(2027),
      ),
      10,
    ),
    'the account, behind a server that wakes up': ((api) => api.getMe(), 75),
    // Nobody is signed in yet: it may be the first to wake the server.
    'signing in': (
      (api) => api.login(email: 'a@x.ph', password: 'x').then((_) => null),
      75,
    ),
    'a forgotten password': ((api) => api.requestPasswordReset('a@x.ph'), 75),
  };
  for (final MapEntry(key: what, value: (call, seconds)) in calls.entries) {
    testWidgets('$what: no connection after $seconds s', (tester) async {
      Object? came;
      call(
        ApiClient(client: _Silent()),
      ).then<void>((v) => came = v, onError: (Object e) => came = e);
      await tester.pump(Duration(seconds: seconds - 1));
      expect(came, isNull);
      await tester.pump(const Duration(seconds: 1));
      expect(came, isA<http.ClientException>());
      expect(came, isA<TimeoutException>(), reason: 'some pages say which');
      expect(noAnswerFrom(came!), isTrue, reason: 'as without a signal');
    });
  }

  testWidgets('an answer that stops halfway', (tester) async {
    Object? came;
    final body = StreamController<List<int>>()..add(utf8.encode('[{"id": '));
    addTearDown(body.close);
    final api = ApiClient(
      client: _Answering((_) => http.StreamedResponse(body.stream, 200)),
    );
    api.getMyReports().then<void>((_) {}, onError: (Object e) => came = e);
    await tester.pump(const Duration(seconds: 24));
    expect(came, isNull);
    await tester.pump(const Duration(seconds: 1));
    expect(came, isA<http.ClientException>());
  });

  testWidgets('what is given up does not go on behind the next ones', (
    tester,
  ) async {
    final client = _Silent();
    ApiClient(client: client).markArrived('a1').ignore();
    await tester.pump(const Duration(seconds: 24));
    expect(client.stopped, isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(client.stopped, isTrue);
  });

  test('a report arrives whole', () async {
    late http.Request seen;
    final api = ApiClient(
      client: MockClient((req) async {
        seen = req;
        return http.Response('{"id": "r1"}', 201);
      }),
    );
    await report(api);
    final boundary = RegExp(
      r'^multipart/form-data; boundary=(.+)$',
    ).firstMatch(seen.headers['content-type']!)!.group(1)!;
    expect(seen.headers['Authorization'], 'Bearer token');
    final body = latin1.decode(seen.bodyBytes);
    expect(boundary.allMatches(body), hasLength(5), reason: '4 parts, 1 end');
    expect(body, contains('name="device_lat"'));
    expect(body, contains('\x01\x02\x03'));
  });

  group('a saved report', () {
    final queue = ReportQueue.instance;
    late Directory dir;
    late List<Map<String, dynamic>> mine;
    late Completer<void> held;
    var sent = 0;
    var silent = false;
    var refuse = false;

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('no_answer_test');
      mine = [];
      held = Completer();
      sent = 0;
      silent = refuse = false;
      queue.reset();
      queue.configureForTest(
        dir: dir,
        api: ApiClient(
          client: MockClient((req) async {
            if (req.url.path.endsWith('/reports/mine')) {
              return http.Response(jsonEncode(mine), 200);
            }
            sent++;
            if (silent) await held.future;
            if (refuse) {
              mine = [onRecord(null)];
              return http.Response('{"error": "already_reporting"}', 409);
            }
            return http.Response('{"id": "r1", "area_id": "a1"}', 201);
          }),
        ),
      );
      await queue.enqueue(
        lat: 14.5378,
        lng: 121.0014,
        agencies: const ['fire_volunteer'],
        notes: '',
        photoBytes: const [1],
      );
    });

    tearDown(() {
      queue.reset();
      dir.deleteSync(recursive: true);
    });

    test(
      'on record without a fire waits for it, and is not sent again',
      () async {
        mine = [onRecord(null)];
        expect(await queue.flush(), 0);
        expect(queue.pending.value, hasLength(1));
        expect(queue.offline.value, isFalse);
        mine = [onRecord('a1')];
        expect(await queue.flush(), 1);
        expect(queue.pending.value, isEmpty);
        expect(sent, 0);
      },
    );

    test('the same when it landed while it was sent again', () async {
      refuse = true;
      expect(await queue.flush(), 0);
      expect(queue.pending.value, hasLength(1), reason: 'kept, not dropped');
      expect(queue.lastRejection.value, isNull);
    });

    testWidgets('is tried again when nothing answers', (tester) async {
      silent = true;
      // Reading the photo takes real time.
      Future<void> tries() async {
        unawaited(queue.flush());
        for (var i = 0; i < 10; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }
      }

      await tries();
      expect(sent, 1);
      await tester.pump(const Duration(minutes: 2, seconds: 59));
      await tries();
      expect(sent, 1, reason: 'the first may still get there');
      await tester.pump(const Duration(seconds: 1));
      await tries();
      expect(sent, 2);
      await tester.pump(const Duration(minutes: 3));
      expect(queue.pending.value, hasLength(1));
    });
  });

  group('a crew\'s position', () {
    late final tracker = ResponderTracker.instance;
    final live = LivePosition.instance;
    late CachingGeo geo;
    late List<Map<String, dynamic>> posted;
    var silent = false;

    setUp(() {
      live.debugReset();
      GeolocatorPlatform.instance = geo = CachingGeo();
      posted = [];
      silent = false;
      tracker.api = ApiClient(
        client: MockClient((req) async {
          posted.add(jsonDecode(req.body) as Map<String, dynamic>);
          if (silent) await Completer<void>().future;
          return http.Response('{"message": "Location recorded."}', 200);
        }),
      );
    });

    tearDown(() async {
      await tracker.stop();
      live.debugReset();
    });

    testWidgets('goes out once, with the time the phone was there', (
      tester,
    ) async {
      await tracker.start(incidentId: 'a1', dispatchId: 'd1');
      final first = at(14.5);
      geo.add(first);
      // The GPS says nothing more for a minute.
      await tester.pump(const Duration(seconds: 60));
      expect(
        posted.single['captured_at'],
        first.timestamp.toUtc().toIso8601String(),
      );

      geo.add(at(14.51));
      await tester.pump(const Duration(seconds: 6));
      expect(posted.map((p) => p['lat']), [14.5, 14.51]);
      await tracker.stop();
    });

    testWidgets('goes on ten seconds after one without an answer', (
      tester,
    ) async {
      await tracker.start(incidentId: 'a1', dispatchId: 'd1');
      silent = true;
      geo.add(at(14.5));
      await tester.pump(const Duration(seconds: 1));
      geo.add(at(14.51));
      silent = false;
      await tester.pump(const Duration(seconds: 8));
      expect(posted, hasLength(1));
      await tester.pump(const Duration(seconds: 7));
      expect(posted.map((p) => p['lat']), [14.5, 14.51]);
      await tracker.stop();
    });
  });
}

Map<String, dynamic> onRecord(String? area) => {
  'id': 'r1',
  'device_lat': 14.5378,
  'device_lng': 121.0014,
  'area_id': area,
  'created_at': DateTime.now().toUtc().toIso8601String(),
};

/// Takes every request and never answers.
class _Silent extends http.BaseClient {
  bool stopped = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.finalize();
    (request as http.Abortable).abortTrigger!.then((_) => stopped = true);
    return Completer<http.StreamedResponse>().future;
  }
}

class _Answering extends http.BaseClient {
  _Answering(this.answer);

  final http.StreamedResponse Function(http.BaseRequest) answer;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    await request.finalize().drain<void>();
    return answer(request);
  }
}
