import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// While [body] runs, every Image.network shows [bytes], which a test has no
/// network to get. Null answers 404, as for a photo that is gone.
Future<void> withPhotos(
  Uint8List? bytes,
  Future<void> Function() body, {
  List<Uri>? asked,
}) async {
  imageCache.clear();
  debugNetworkImageHttpClientProvider = () => _Http(bytes, asked);
  try {
    await body();
  } finally {
    // Before the test ends: the framework checks that it is as it was.
    debugNetworkImageHttpClientProvider = null;
    imageCache.clear();
  }
}

class _Http extends Fake implements HttpClient {
  _Http(this.bytes, this.asked);

  final Uint8List? bytes;
  final List<Uri>? asked;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    asked?.add(url);
    return _Request(bytes);
  }
}

class _Request extends Fake implements HttpClientRequest {
  _Request(this.bytes);

  final Uint8List? bytes;

  @override
  Future<HttpClientResponse> close() async => _Response(bytes);
}

class _Response extends Fake implements HttpClientResponse {
  _Response(this.bytes);

  final Uint8List? bytes;

  @override
  int get statusCode => bytes == null ? 404 : 200;

  @override
  int get contentLength => bytes?.length ?? 0;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  Future<E> drain<E>([E? futureValue]) async => futureValue as E;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream<List<int>>.value(bytes ?? const []).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
}
