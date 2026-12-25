import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import 'map_marker.dart';
import 'map_notes.dart';

/// The zoom from which a map draws its layers' places: shelters, hydrants,
/// cisterns, bodies of water, stations (v1.12.50).
///
/// 18 Nov 2026: Metro Manila's layers went from about 40 points to about
/// 3,100, and "Only nearby, when zoomed in" keeps an older phone's map
/// smooth. Everything is still downloaded and kept for offline use; the map
/// only leaves the points out until zoomed in this far (a few streets
/// across), and says so. Incidents and "you are here" are drawn at every
/// zoom.
const double kLayerMinZoom = 14;

/// The zoom from which each place is its marker; before it, a dot in the
/// marker's colour (v2.0.4). With every city's courts, stations and
/// hospitals there are about 4,600 places, and hundreds of markers on one
/// screen would hide the streets.
const double kMarkerMinZoom = 15;

/// A place from one of the map's layers, as [ZoomGatedMarkers] draws it.
class PlaceMarker extends Marker {
  const PlaceMarker({required super.point, required this.marker})
    : super(width: MapMarker.target, height: MapMarker.target, child: marker);

  final MapMarker marker;
}

/// A FlutterMap child: [places] from [kLayerMinZoom] in, as dots until
/// [kMarkerMinZoom]; before that, while there are any to show, a hint to
/// zoom in. It follows the map's own camera, so panning and zooming need no
/// rebuild of the screen around it.
class ZoomGatedMarkers extends StatelessWidget {
  const ZoomGatedMarkers({
    super.key,
    required this.places,
    this.hintAlignment = const Alignment(0, -0.55),
    this.notes,
  });

  final List<PlaceMarker> places;

  /// Where the "zoom in" hint sits on the map, clear of each screen's chips.
  final Alignment hintAlignment;

  /// A map that shows its notes under its own card has the hint there.
  final MapNotes? notes;

  @override
  Widget build(BuildContext context) {
    final zoom = MapCamera.of(context).zoom;
    final hint = places.isNotEmpty && zoom < kLayerMinZoom;
    notes?.show(MapNote.zoomIn, when: hint);
    if (hint && notes == null) {
      return IgnorePointer(
        child: Align(alignment: hintAlignment, child: const ZoomInHint()),
      );
    }
    if (places.isEmpty || hint) return const SizedBox.shrink();
    if (zoom >= kMarkerMinZoom) {
      return MarkerLayer(rotate: true, markers: places);
    }
    return _Dots(places);
  }
}

/// The places as dots, painted in one go. A tap opens the place nearest the
/// finger; one that is near none is the map's own.
class _Dots extends StatelessWidget {
  const _Dots(this.places);

  final List<PlaceMarker> places;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final painter = _DotsPainter(places, camera);
    return MobileLayerTransformer(
      child: GestureDetector(
        onTapUp: (tap) =>
            painter.nearest(tap.localPosition)?.marker.onTap?.call(),
        child: CustomPaint(
          key: const ValueKey('place-dots'),
          painter: painter,
          size: camera.size,
        ),
      ),
    );
  }
}

class _DotsPainter extends CustomPainter {
  _DotsPainter(this.places, this.camera);

  final List<PlaceMarker> places;
  final MapCamera camera;

  static const double _radius = 5;

  /// The places in view, and where on the canvas.
  late final List<(PlaceMarker, Offset)> _inView = [
    for (final place in places)
      if (camera.visibleBounds.contains(place.point))
        (place, camera.getOffsetFromOrigin(place.point)),
  ];

  /// The place nearest [at], within the reach of a marker's tap target.
  PlaceMarker? nearest(Offset at) {
    PlaceMarker? found;
    var least = MapMarker.target / 2;
    for (final (place, centre) in _inView) {
      final away = (centre - at).distance;
      if (away <= least) {
        least = away;
        found = place;
      }
    }
    return found;
  }

  @override
  bool hitTest(Offset position) => nearest(position) != null;

  @override
  void paint(Canvas canvas, Size size) {
    final edge = Paint()..color = Colors.white;
    final slash = Paint()
      ..color = Colors.white
      ..strokeWidth = 1.5;
    for (final (place, centre) in _inView) {
      final marker = place.marker;
      canvas
        ..drawCircle(centre, _radius + 1.5, edge)
        ..drawCircle(centre, _radius, Paint()..color = marker.surface);
      // One that does not work, by more than its colour.
      if (marker.works == false) {
        const arm = Offset(_radius * 0.6, _radius * 0.6);
        canvas.drawLine(centre - arm, centre + arm, slash);
      }
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) =>
      old.camera != camera || old.places != places;
}
