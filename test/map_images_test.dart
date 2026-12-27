import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:latlong2/latlong.dart';

import 'package:replit/widgets/map_images.dart';
import 'package:replit/widgets/map_tiles.dart';

/// One red pixel.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIA'
  'X8jx0gAAAABJRU5ErkJggg==',
);

/// A map server that answers when it is told to.
class _Server extends http.BaseClient {
  final List<String> asked = [];
  final List<http.BaseRequest> requests = [];
  final Map<String, Completer<http.StreamedResponse>> open = {};
  int most = 0;
  int hungUp = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final name = request.url.pathSegments.join('/');
    asked.add(name);
    requests.add(request);
    final answer = open[name] = Completer();
    most = math.max(most, open.length);
    if (request case http.Abortable(:final abortTrigger?)) {
      unawaited(abortTrigger.whenComplete(() => hungUp++));
    }
    return answer.future;
  }

  void answer(
    String name, {
    int status = 200,
    Map<String, String> headers = const {},
  }) => open
      .remove(name)!
      .complete(
        http.StreamedResponse(
          http.ByteStream.fromBytes(_png),
          status,
          headers: headers,
        ),
      );

  void fail(String name) =>
      open.remove(name)!.completeError(const SocketException('no signal'));
}

/// The phone's own store of images, with one that is no longer fresh.
class _Store implements MapCachingProvider {
  @override
  bool get isSupported => true;

  final Map<String, CachedMapTileMetadata> put = {};

  @override
  Future<CachedMapTile?> getTile(String url) async => (
    bytes: _png,
    metadata: CachedMapTileMetadata(
      staleAt: DateTime.utc(2026, 12, 25),
      lastModified: null,
      etag: '"yesterday"',
    ),
  );

  @override
  Future<void> putTile({
    required String url,
    required CachedMapTileMetadata metadata,
    List<int>? bytes,
  }) async => put[url] = metadata;
}

class _RealHttp extends HttpOverrides {}

Uri _at(String name) => Uri.parse('https://map.test/$name');

void main() {
  group('the queue', () {
    late _Server server;
    late ImageQueue queue;
    late Duration now;
    late Map<String, Object> came;

    setUp(() {
      server = _Server();
      now = Duration.zero;
      queue = ImageQueue(server, clock: () => now);
      came = {};
    });

    void ask(Iterable<String> names, {Map<String, String> headers = const {}}) {
      for (final name in names) {
        unawaited(
          queue
              .send(http.Request('GET', _at(name))..headers.addAll(headers))
              .then<void>(
                (answer) => came[name] = answer.statusCode,
                onError: (Object error) => came[name] = error,
              ),
        );
      }
    }

    testWidgets('asks for eight at a time, and the next as one comes', (
      tester,
    ) async {
      ask([for (var i = 0; i < 20; i++) '$i']);
      await tester.pump();
      expect(server.asked, [for (var i = 0; i < 8; i++) '$i']);

      server.answer('3');
      await tester.pump();
      expect(came, {'3': 200});
      expect(server.asked.last, '8');

      while (server.open.isNotEmpty) {
        server.answer(server.open.keys.first);
        await tester.pump();
      }
      expect(came, hasLength(20));
      expect(server.asked, hasLength(20));
      expect(server.most, 8);
    });

    testWidgets('the view opened last comes first, its middle before the '
        'rest', (tester) async {
      ask([for (var i = 0; i < 12; i++) 'old$i']);
      now = const Duration(seconds: 1);
      ask([for (var i = 0; i < 9; i++) 'new$i']);
      while (server.open.isNotEmpty) {
        server.answer(server.open.keys.first);
        await tester.pump();
      }
      expect(server.asked, [
        for (var i = 0; i < 8; i++) 'old$i',
        for (var i = 0; i < 9; i++) 'new$i',
        for (var i = 8; i < 12; i++) 'old$i',
      ]);
    });

    testWidgets('lets go of one that nobody waits for, not of one on its way', (
      tester,
    ) async {
      ask([for (var i = 0; i < 10; i++) '$i']);
      await tester.pump();
      expect(queue.giveUp(_at('9')), isTrue);
      expect(queue.giveUp(_at('0')), isFalse);
      await tester.pump();
      expect(came['9'], isA<http.RequestAbortedException>());

      while (server.open.isNotEmpty) {
        server.answer(server.open.keys.first);
        await tester.pump();
      }
      expect(server.asked, isNot(contains('9')));
      expect(came['0'], 200);
    });

    testWidgets('no signal: asks again until it comes', (tester) async {
      ask(['a']);
      await tester.pump();
      var waited = 0;
      final asked = <int>[];
      server.fail('a');
      await tester.pump();
      while (waited < 60) {
        await tester.pump(const Duration(seconds: 1));
        waited++;
        if (server.open.isNotEmpty) {
          asked.add(waited);
          server.fail('a');
          await tester.pump();
        }
      }
      expect(asked, [1, 3, 7, 15, 30, 45, 60]);
      expect(came, isEmpty);

      await tester.pump(const Duration(seconds: 15));
      server.answer('a');
      await tester.pump();
      expect(came, {'a': 200});
    });

    testWidgets('the signal is back: all the others are asked for at once', (
      tester,
    ) async {
      ask(['a', 'b', 'c']);
      await tester.pump();
      for (var i = 0; i < 4; i++) {
        for (final name in ['a', 'b', 'c']) {
          server.fail(name);
        }
        await tester.pump();
        await tester.pump(ImageQueue.waits[i]);
      }
      for (final name in ['a', 'b', 'c']) {
        server.fail(name);
      }
      await tester.pump();
      expect(server.open, isEmpty);

      ask(['d']);
      await tester.pump();
      server.answer('d');
      await tester.pump();
      expect(server.open.keys, ['a', 'b', 'c']);
      for (final name in ['a', 'b', 'c']) {
        server.answer(name);
      }
      await tester.pump();
      expect(came, {'a': 200, 'b': 200, 'c': 200, 'd': 200});
    });

    testWidgets('stops asking for one that has left the map', (tester) async {
      var onMap = true;
      queue.wanted = (_) => onMap;
      ask(['waiting', 'on its way']);
      await tester.pump();
      server.fail('waiting');
      await tester.pump();

      onMap = false;
      expect(queue.giveUp(_at('waiting')), isTrue);
      expect(queue.giveUp(_at('on its way')), isFalse);
      server.fail('on its way');
      await tester.pump();
      expect(came.values, everyElement(isA<http.RequestAbortedException>()));
      expect(came, hasLength(2));

      ask(['too late']);
      await tester.pump(const Duration(minutes: 1));
      expect(came['too late'], isA<http.RequestAbortedException>());
      expect(server.asked, ['waiting', 'on its way']);
    });

    testWidgets('a silent server: hangs up and asks again, with more time', (
      tester,
    ) async {
      ask(['a']);
      await tester.pump(const Duration(seconds: 7));
      expect(server.hungUp, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(server.hungUp, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(server.asked, ['a', 'a']);
      await tester.pump(const Duration(seconds: 14));
      expect(server.hungUp, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(server.hungUp, 2);
      expect(came, isEmpty);
      await tester.pump(const Duration(seconds: 2));
      server.answer('a');
      await tester.pump();
      expect(came, {'a': 200});
    });

    testWidgets('an answer that stops halfway: the same', (tester) async {
      ask(['a']);
      await tester.pump();
      final body = StreamController<List<int>>();
      server.open
          .remove('a')!
          .complete(http.StreamedResponse(body.stream, 200));
      await tester.pump(const Duration(seconds: 7));
      body.add(_png.sublist(0, 20));
      await tester.pump(const Duration(seconds: 7));
      expect(server.hungUp, 0, reason: 'slow, but it comes');
      await tester.pump(const Duration(seconds: 1));
      expect(server.hungUp, 1);
      // As the phone's client does it.
      body.addError(http.RequestAbortedException());
      unawaited(body.close());
      await tester.pump(const Duration(seconds: 1));
      server.answer('a');
      await tester.pump();
      expect(came, {'a': 200});
      expect(server.asked, ['a', 'a']);
    });

    testWidgets('a busy server is left alone longer, a "no" is a no', (
      tester,
    ) async {
      ask(['none', 'busy']);
      await tester.pump();
      server.answer('none', status: 404);
      server.answer('busy', status: 503);
      await tester.pump();
      expect(came, {'none': 404});
      var waited = 0;
      final asked = <int>[];
      while (waited < 180) {
        await tester.pump(const Duration(seconds: 1));
        waited++;
        if (server.open.isNotEmpty) {
          asked.add(waited);
          server.answer('busy', status: 429);
          await tester.pump();
        }
      }
      expect(asked, [4, 12, 28, 60, 120, 180]);
      expect(server.asked.where((name) => name == 'none'), hasLength(1));

      await tester.pump(const Duration(minutes: 1));
      server.answer('busy');
      await tester.pump();
      expect(came, {'none': 404, 'busy': 200});
    });

    testWidgets('an older copy will do where the server cannot be reached', (
      tester,
    ) async {
      final copy = {'if-none-match': '"yesterday"'};
      late http.StreamedResponse said;
      unawaited(
        queue
            .send(http.Request('GET', _at('a'))..headers.addAll(copy))
            .then((answer) => said = answer),
      );
      await tester.pump();
      server.fail('a');
      await tester.pump();
      expect(said.statusCode, 304);
      final kept = CachedMapTileMetadata.fromHttpHeaders(said.headers);
      expect(kept.etag, '"yesterday"');
      expect(
        kept.staleAt.isAfter(DateTime.now().add(const Duration(seconds: 2))),
        isFalse,
        reason: 'it still counts as old',
      );

      // And where it says nothing, after four seconds.
      ask(['b'], headers: copy);
      await tester.pump(const Duration(seconds: 3));
      expect(came, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(came, {'b': 304});
      expect(server.asked, ['a', 'b']);
    });

    testWidgets('no signal: all older copies at once, the rest later', (
      tester,
    ) async {
      ask([for (var i = 0; i < 8; i++) 'none$i']);
      ask(
        [for (var i = 0; i < 30; i++) 'old$i'],
        headers: {'if-none-match': '"yesterday"'},
      );
      await tester.pump();
      server.fail('none0');
      await tester.pump();
      expect(came, {for (var i = 0; i < 30; i++) 'old$i': 304});
      expect(server.asked, hasLength(8));

      // A copy is no sign that the signal is back.
      for (var i = 1; i < 8; i++) {
        server.fail('none$i');
      }
      ask(['old30'], headers: {'if-none-match': '"yesterday"'});
      await tester.pump();
      server.fail('old30');
      await tester.pump();
      expect(came['old30'], 304);
      expect(server.asked, hasLength(9));

      await tester.pump(const Duration(seconds: 1));
      expect(server.asked, hasLength(17));
      while (server.open.isNotEmpty) {
        server.answer(server.open.keys.first);
        await tester.pump();
      }
      expect(came, hasLength(39));
    });

    test('over a few connections that stay open', () async {
      final ports = <int>{};
      final site = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => site.close(force: true));
      site.listen((request) async {
        ports.add(request.connectionInfo!.remotePort);
        await Future<void>.delayed(const Duration(milliseconds: 5));
        request.response.add(_png);
        await request.response.close();
      });
      await HttpOverrides.runWithHttpOverrides(() async {
        final real = ImageQueue(IOClient(HttpClient()));
        addTearDown(real.close);
        final base = Uri.parse('http://127.0.0.1:${site.port}/');
        for (var view = 0; view < 3; view++) {
          final all = await Future.wait([
            for (var i = 0; i < 40; i++) real.get(base.resolve('$view/$i')),
          ]);
          expect(all.map((a) => a.bodyBytes.length), everyElement(_png.length));
        }
      }, _RealHttp());
      // 120 images. One more than the eight is usual: a connection is free
      // again a moment after its answer ends.
      expect(ports.length, lessThan(17));
    });
  });

  group('the images', () {
    late _Server server;
    late MapImages images;
    late TileLayer layer;

    setUp(() {
      imageCache
        ..clear()
        ..clearLiveImages();
      server = _Server();
      images = MapImages(
        server: server,
        cachingProvider: const DisabledMapCachingProvider(),
      );
      layer = TileLayer(
        urlTemplate: 'https://map.test/{z}/{x}/{y}',
        tileProvider: images,
      );
    });

    /// A tile of a map: what it shows, and how it goes.
    (List<int>, Completer<void>) tile(int x) {
      final gone = Completer<void>();
      final shown = <int>[];
      images
          .getImageWithCancelLoadingSupport(
            TileCoordinates(x, 0, 16),
            layer,
            gone.future,
          )
          .resolve(ImageConfiguration.empty)
          .addListener(
            ImageStreamListener((info, _) async {
              final pixel = await info.image.toByteData();
              shown.add(pixel!.getUint8(3));
            }, onError: (_, _) => shown.add(-1)),
          );
      return (shown, gone);
    }

    /// Until a tile shows something, and a moment more: a busy computer needs
    /// a while to decode an image.
    Future<void> decoded(List<int> shown) async {
      for (var i = 0; i < 500 && shown.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }

    Future<void> settle(WidgetTester tester) => tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );

    testWidgets('two maps want one image: it stays when one of them goes', (
      tester,
    ) async {
      await tester.runAsync(() async {
        // Nine, so that the last one has to wait.
        final before = [for (var x = 0; x < 9; x++) tile(x)];
        final (shown, _) = tile(8);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        for (final (_, gone) in before) {
          gone.complete();
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
        server.answer('16/0/0');
        await Future<void>.delayed(const Duration(milliseconds: 20));
        server.answer('16/8/0');
        await decoded(shown);
        expect(shown, [255], reason: 'the image, not an empty one');
      });
    });

    testWidgets('one that was let go is asked for anew when it is back', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final first = [for (var x = 0; x < 9; x++) tile(x)];
        await Future<void>.delayed(const Duration(milliseconds: 20));
        first[8].$2.complete();
        await Future<void>.delayed(Duration.zero);
        final (shown, _) = tile(8);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        server.answer('16/0/0');
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(server.asked.where((name) => name == '16/8/0'), hasLength(1));
        server.answer('16/8/0');
        await decoded(shown);
        expect(shown, [255]);
        expect(first[8].$1, isNot(contains(255)));
      });
    });

    testWidgets('an older copy is shown without a signal', (tester) async {
      final store = _Store();
      images = MapImages(server: server, cachingProvider: store);
      await tester.runAsync(() async {
        final (shown, _) = tile(1);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        server.fail('16/1/0');
        await decoded(shown);
        expect(shown, [255]);
        expect(store.put.values.single.etag, '"yesterday"');
        expect(store.put.values.single.isStale, isTrue);
      });
    });

    testWidgets('a map built again and again, and closed', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final map = MapController();
      Widget page() => MaterialApp(
        home: FlutterMap(
          mapController: map,
          options: const MapOptions(
            initialCenter: LatLng(14.5378, 121.0014),
            initialZoom: 16,
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://map.test/{z}/{x}/{y}',
              tileProvider: images,
            ),
          ],
        ),
      );
      for (var i = 0; i < 5; i++) {
        await tester.pumpWidget(page());
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(server.most, 8);
      final first = server.asked.toList();

      // Zoomed in before the rest was asked for: only what is in view now is.
      map.move(const LatLng(14.5378, 121.0014), 18);
      await tester.pump();
      while (server.open.isNotEmpty) {
        server.answer(server.open.keys.first);
        await tester.pump();
      }
      expect(server.asked.take(8), first);
      expect(server.asked.skip(8), isNotEmpty);
      expect(server.asked.skip(8), everyElement(startsWith('18/')));
      expect(server.asked.toSet(), hasLength(server.asked.length));

      map.move(const LatLng(14.6, 121.05), 18);
      await tester.pump();
      expect(server.open, hasLength(8));
      server.fail(server.open.keys.first);
      await tester.pump();
      // Closed, it leaves nothing running (or the test would say so).
      await tester.pumpWidget(const SizedBox());
      while (server.open.isNotEmpty) {
        server.fail(server.open.keys.first);
        await tester.pump();
      }
      await settle(tester);
      expect(server.open, isEmpty);

      // The next map still gets its images.
      final before = server.asked.length;
      await tester.pumpWidget(page());
      await tester.pump();
      expect(server.asked.length, greaterThan(before));
      await tester.pumpWidget(const SizedBox());
      while (server.open.isNotEmpty) {
        server.answer(server.open.keys.first);
        await tester.pump();
      }
      await settle(tester);
    });

    test('every map in the app has the same source', () {
      expect(MapTiles.layer().tileProvider, same(MapImages.shared));
      expect(MapTiles.layer(light: true).tileProvider, same(MapImages.shared));
    });
  });
}
