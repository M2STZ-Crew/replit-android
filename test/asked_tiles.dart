import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

/// Notes which tiles a map loads, and none ever comes. (A layer makes one for
/// each it has a place for, without loading it: [getImage] alone asks for
/// nothing.)
class AskedTiles extends TileProvider {
  final List<TileCoordinates> asked = [];

  @override
  ImageProvider getImage(TileCoordinates at, TileLayer options) =>
      _Tile(at, asked);
}

class _Tile extends ImageProvider<_Tile> {
  const _Tile(this.at, this.asked);

  final TileCoordinates at;
  final List<TileCoordinates> asked;

  @override
  Future<_Tile> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_Tile key, ImageDecoderCallback decode) {
    asked.add(at);
    return OneFrameImageStreamCompleter(Completer<ImageInfo>().future);
  }
}
