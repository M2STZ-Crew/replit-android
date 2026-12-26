import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// Where every map in the app gets its images (v2.0.10; 26 Dec 2026).
///
/// Left to itself, the map library makes a client for each map, again each
/// time that map is built, and a connection for each image. Opening directions
/// made 159 connections at once, and the map stayed black for the 4 to 10
/// seconds the phone needed to set them up (measured on an emulator). An image
/// that failed was never asked for again while it was in view, so on a weak
/// signal the black stayed.
///
/// Here all maps share one [ImageQueue].
class MapImages extends NetworkTileProvider {
  MapImages._(this._queue, {super.cachingProvider})
    // The queue lets go of what nobody waits for. The library would also cut
    // off what another map is waiting for: that one got an empty image.
    : super(httpClient: _queue, abortObsoleteRequests: false) {
    _queue.wanted = _images.containsKey;
  }

  /// [server] and [cachingProvider] are for the tests.
  factory MapImages({
    http.Client? server,
    MapCachingProvider? cachingProvider,
  }) => MapImages._(
    ImageQueue(
      server ??
          IOClient(
            HttpClient()..connectionTimeout = const Duration(seconds: 15),
          ),
    ),
    cachingProvider: cachingProvider,
  );

  static final MapImages shared = MapImages();

  final ImageQueue _queue;

  /// The images that are on a map now, and how many tiles show each.
  final Map<Uri, _OnMaps> _images = {};

  @override
  ImageProvider getImageWithCancelLoadingSupport(
    TileCoordinates coordinates,
    TileLayer options,
    Future<void> cancelLoading,
  ) {
    final image = super.getImageWithCancelLoadingSupport(
      coordinates,
      options,
      cancelLoading,
    );
    final url = Uri.parse(getTileUrl(coordinates, options));
    (_images[url] ??= _OnMaps(image)).tiles++;
    // The tile is gone.
    unawaited(cancelLoading.then((_) => _left(url)));
    return image;
  }

  void _left(Uri url) {
    final image = _images[url]!;
    if (--image.tiles > 0) return;
    _images.remove(url);
    // Forgotten at once: a tile that wants it from here on asks anew.
    if (_queue.giveUp(url)) imageCache.evict(image.image);
  }
}

class _OnMaps {
  _OnMaps(this.image);

  final ImageProvider image;
  int tiles = 0;
}

/// Asks the map server for images, a few at a time, over connections that
/// stay open: the view that was opened last first, and in it the middle
/// first. One that did not come is asked for again for as long as it is
/// [wanted].
class ImageQueue extends http.BaseClient {
  ImageQueue(this._server, {Duration Function()? clock})
    : _clock = clock ?? _sinceStart;

  /// How many are asked for at a time.
  static const int connections = 8;

  /// How long the server may say nothing, the first time and after: short at
  /// first, for a connection that died with the last network; then long
  /// enough for a slow one. The last one repeats.
  static const List<Duration> patience = [
    Duration(seconds: 8),
    Duration(seconds: 15),
    Duration(seconds: 25),
  ];

  /// The same, where the phone has an older copy to show.
  static const Duration patienceWithCopy = Duration(seconds: 4);

  /// The waits before it asks again; the last one repeats. A busy server is
  /// left alone four times as long.
  static const List<Duration> waits = [
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 15),
  ];

  static final Stopwatch _running = Stopwatch()..start();
  static Duration _sinceStart() => _running.elapsed;

  final http.Client _server;
  final Duration Function() _clock;

  /// Whether an image is still on a map.
  bool Function(Uri url) wanted = (_) => true;

  final List<_Ask> _waiting = [];
  int _open = 0;
  bool _noSignal = false;

  /// Images asked for within a moment of each other belong to one view.
  int _view = 0;
  Duration? _lastAsked;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (!wanted(request.url)) {
      return Future.error(http.RequestAbortedException(request.url));
    }
    final now = _clock();
    if (_lastAsked case final last? when now - last > _moment) _view++;
    _lastAsked = now;
    final ask = _Ask(request, _view);
    _waiting.add(ask);
    _next();
    return ask.answer.future;
  }

  static const Duration _moment = Duration(milliseconds: 100);

  /// Lets go of the image at [url]. False if it is not waiting: then it is on
  /// its way, and is kept for the next map that needs it.
  bool giveUp(Uri url) {
    final gone = [
      for (final ask in _waiting)
        if (ask.request.url == url) ask,
    ];
    for (final ask in gone) {
      _waiting.remove(ask);
      ask.end();
    }
    return gone.isNotEmpty;
  }

  void _next() {
    while (_open < connections) {
      _Ask? next;
      for (final ask in _waiting) {
        if (ask.again == null && (next == null || ask.view > next.view)) {
          next = ask;
        }
      }
      if (next == null) return;
      _waiting.remove(next);
      _open++;
      unawaited(_fetch(next));
    }
  }

  Future<void> _fetch(_Ask ask) async {
    try {
      final answer = await _answerTo(ask);
      ask.answer.complete(answer);
      if (_noSignal && answer.statusCode < 400) _signalIsBack();
    } on _Busy catch (_) {
      _failed(ask, ask.wait * 4);
    } on Exception catch (_) {
      // No signal, or one that comes and goes.
      _noSignal = true;
      _failed(ask, ask.wait);
    } catch (error, stack) {
      ask.answer.completeError(error, stack);
    }
    _open--;
    _next();
  }

  void _failed(_Ask failed, Duration wait) {
    if (failed.hasCopy || wanted(failed.request.url)) {
      _waiting.add(failed);
      failed.sleep(wait, _next);
    } else {
      failed.end();
    }
    // An older map is better than none: all copies are shown now.
    for (final ask in [..._waiting]) {
      if (!ask.hasCopy) continue;
      _waiting.remove(ask);
      ask.useCopy();
    }
  }

  void _signalIsBack() {
    _noSignal = false;
    for (final ask in _waiting) {
      ask.wake();
    }
  }

  /// All of the server's answer.
  Future<http.StreamedResponse> _answerTo(_Ask ask) async {
    final limit = ask.hasCopy
        ? patienceWithCopy
        : patience[ask.tries.clamp(0, patience.length - 1)];
    final hangUp = Completer<void>();
    Timer? silence;
    void heard() {
      silence?.cancel();
      silence = Timer(limit, hangUp.complete);
    }

    try {
      final said = await _server
          .send(
            http.AbortableRequest(
              ask.request.method,
              ask.request.url,
              abortTrigger: hangUp.future,
            )..headers.addAll(ask.request.headers),
          )
          .timeout(limit);
      final bytes = BytesBuilder(copy: false);
      heard();
      await for (final part in said.stream) {
        heard();
        bytes.add(part);
      }
      if (said.statusCode == 429 || said.statusCode >= 500) throw _Busy();
      return http.StreamedResponse(
        http.ByteStream.fromBytes(bytes.takeBytes()),
        said.statusCode,
        request: ask.request,
        headers: said.headers,
        reasonPhrase: said.reasonPhrase,
      );
    } catch (_) {
      if (!hangUp.isCompleted) hangUp.complete();
      rethrow;
    } finally {
      silence?.cancel();
    }
  }

  @override
  void close() => _server.close();
}

class _Busy implements Exception {}

class _Ask {
  _Ask(this.request, this.view);

  final http.BaseRequest request;
  final int view;
  final Completer<http.StreamedResponse> answer = Completer();
  int tries = 0;

  /// Runs until it is asked for again.
  Timer? again;

  /// Whether the phone has it from before, and only asks if it has changed.
  bool get hasCopy =>
      request.headers.containsKey(HttpHeaders.ifNoneMatchHeader) ||
      request.headers.containsKey(HttpHeaders.ifModifiedSinceHeader);

  /// Says "it has not changed" for a server that cannot be reached. The copy
  /// still counts as old, so the next time the server is asked again.
  void useCopy() {
    wake();
    answer.complete(
      http.StreamedResponse(
        const Stream.empty(),
        HttpStatus.notModified,
        request: request,
        headers: {
          HttpHeaders.cacheControlHeader: 'max-age=0',
          HttpHeaders.dateHeader: HttpDate.format(DateTime.now()),
          HttpHeaders.etagHeader:
              ?request.headers[HttpHeaders.ifNoneMatchHeader],
          HttpHeaders.lastModifiedHeader:
              ?request.headers[HttpHeaders.ifModifiedSinceHeader],
        },
      ),
    );
  }

  Duration get wait =>
      ImageQueue.waits[tries.clamp(0, ImageQueue.waits.length - 1)];

  void sleep(Duration wait, VoidCallback next) {
    tries++;
    again = Timer(wait, () {
      again = null;
      next();
    });
  }

  void wake() {
    again?.cancel();
    again = null;
  }

  /// Nobody waits for it any more.
  void end() {
    wake();
    answer.completeError(http.RequestAbortedException(request.url));
  }
}
