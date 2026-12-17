import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../i18n/i18n.dart';
import '../theme.dart';
import 'fire_ripple.dart';
import 'loading.dart';
import 'map_layers.dart';
import 'map_marker.dart';
import 'map_tiles.dart';
import 'you_are_here.dart';

/// A fire's 100 m, the fire and you, as a still preview (Figma CIT-10's map,
/// CIT-22's): a drag scrolls the page. The fire sits in the middle, as Figma
/// draws it, while you are within 60 m of it; farther, the view slides toward
/// you, and past 110 m it zooms out to hold you both.
class ProximityMap extends StatelessWidget {
  const ProximityMap({
    super.key,
    required this.fire,
    required this.label,
    this.you,
    this.metres = 100,
    this.height = 168,
    this.radius = AppRadius.card,
  });

  /// The fire's centre; null while it loads.
  final LatLng? fire;

  /// The fire's name on its marker, for screen readers.
  final String label;

  /// Where the phone is, when it knows.
  final LatLng? you;

  /// The circle drawn round the fire.
  final double metres;

  final double height;
  final double radius;

  /// About a metre a pixel where the fire is, so its 100 m circle is ~200 px
  /// across, as in Figma's map previews.
  static double metreZoom(LatLng at) =>
      math.log(156543.03392 * math.cos(at.latitude * math.pi / 180)) /
      math.ln2;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final c = fire;
    final me = you;
    var centre = c;
    CameraFit? fit;
    if (c != null && me != null) {
      const distance = Distance();
      final d = distance.as(LengthUnit.Meter, c, me);
      if (d > 110) {
        fit = CameraFit.coordinates(
          coordinates: [c, me],
          padding: const EdgeInsets.all(28),
          maxZoom: metreZoom(c),
        );
      } else if (d > 60) {
        centre = distance.offset(c, d - 60, distance.bearing(c, me));
      }
    }
    return Container(
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: pal.background,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: pal.line),
      ),
      child: c == null
          ? LoadingView(
              label: t('Loading the map'),
              mark: false,
              scrollable: false,
            )
          : FlutterMap(
              // Once the fix arrives the camera frames the two of you.
              key: ValueKey(me != null),
              options: MapOptions(
                initialCenter: centre ?? c,
                initialZoom: metreZoom(c),
                initialCameraFit: fit,
                backgroundColor: pal.background,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.none,
                ),
              ),
              children: [
                MapTiles.layer(light: pal.isLight),
                CircleLayer(
                  circles: [MapAreas.incidentRadius(pal, c, metres: metres)],
                ),
                FireRipple(centres: [c]),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: c,
                      width: MapMarker.target,
                      height: MapMarker.target,
                      child: MapMarker(
                        kind: MapMarkerKind.incident,
                        label: label,
                      ),
                    ),
                    if (me != null)
                      Marker(
                        point: me,
                        width: 24,
                        height: 24,
                        child: Semantics(
                          label: t('You are here'),
                          child: const YouDot(),
                        ),
                      ),
                  ],
                ),
                MapTiles.attribution(
                  alignment: AttributionAlignment.bottomRight,
                ),
              ],
            ),
    );
  }
}
