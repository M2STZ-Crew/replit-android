import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../i18n/i18n.dart';
import '../location/place_names.dart';
import '../location/sos_location.dart';
import '../theme.dart';
import '../widgets/app_icons.dart';
import '../widgets/app_map.dart';
import '../widgets/coordinator_kit.dart' show ActionBar;
import '../widgets/design.dart';
import '../widgets/map_flight.dart';
import '../widgets/map_layers.dart' show MapVeil;
import '../widgets/map_tiles.dart';
import '../widgets/responsive_frame.dart';
import '../widgets/you_are_here.dart';

/// What somebody did on [PlacePinScreen]: the spot under the pin, or null when
/// they know it no better than the phone does (Skip, or a map left as it was).
/// Nothing at all comes back when they went back.
typedef PinnedPlace = ({LatLng? at});

/// A spot chosen on a map, which moves under a pin at its centre: where a new
/// water resource stands (Figma COO-19e), and where a fire is when the phone
/// can't or may not say it (v2.0.17).
class PlacePinScreen extends StatefulWidget {
  const PlacePinScreen({
    super.key,
    required this.start,
    required this.says,
    required this.tint,
    this.zoom = 18,
    this.within,
    this.guess = false,
    this.named = false,
    this.maySkip = false,
    this.layers = const [],
  });

  /// Where the pin stands at first, and how close.
  final LatLng start;

  /// The default is close enough to tell one side of a street from the other.
  final double zoom;

  /// The place is known to be this many metres around [start]: all of it is
  /// drawn and in view, instead of [zoom].
  final double? within;

  /// Nobody knows the place, [start] is only somewhere to begin: the button
  /// waits until the map has been moved.
  final bool guess;

  /// What to do, over the button.
  final String says;
  final Color tint;

  /// Says which street the pin is on.
  final bool named;
  final bool maySkip;

  /// On the map, under the pin.
  final List<Widget> layers;

  /// Farther out than this a pin stands for a whole district: the button goes
  /// closer first.
  static const double leastZoom = 15.5;
  static const double _close = 17.5;

  @override
  State<PlacePinScreen> createState() => _PlacePinScreenState();
}

class _PlacePinScreenState extends State<PlacePinScreen>
    with TickerProviderStateMixin {
  final MapController _map = MapController();
  final MapFollow _follow = MapFollow();
  late final MapFlight _flight = MapFlight(this);

  /// The street under the pin, once the map rests.
  String? _street;
  Timer? _rest;

  /// Somebody, or something, knows that the pin is right: fingers have moved
  /// the map, or it stands on the phone's own dot and that is exact by now.
  bool _placed = false;

  @override
  void dispose() {
    _rest?.cancel();
    _flight.dispose();
    _follow.dispose();
    _map.dispose();
    super.dispose();
  }

  void _onMap(MapEvent event) {
    if (!_placed && (_byHand(event.source) || _onExactDot)) {
      setState(() => _placed = true);
    }
    if (!widget.named) return;
    _rest?.cancel();
    _rest = Timer(const Duration(milliseconds: 500), _nameIt);
  }

  static bool _byHand(MapEventSource source) => switch (source) {
    MapEventSource.onDrag ||
    MapEventSource.onMultiFinger ||
    MapEventSource.flingAnimationController ||
    MapEventSource.scrollWheel ||
    MapEventSource.keyboard => true,
    _ => false,
  };

  bool get _onExactDot =>
      _follow.mode != FollowMode.free &&
      (_follow.accuracy ?? double.infinity) <= SosLocation.exactEnough;

  Future<void> _nameIt() async {
    final camera = _map.camera;
    final at = camera.center;
    final place = camera.zoom < PlacePinScreen.leastZoom
        ? PlaceName.none
        : await PlaceNames.of(at.latitude, at.longitude);
    if (!mounted || _map.camera.center != at) return;
    setState(() => _street = place.line);
  }

  void _use() {
    final camera = _map.camera;
    if (camera.zoom < PlacePinScreen.leastZoom) {
      unawaited(
        _flight.to(
          _map,
          camera.center,
          PlacePinScreen._close,
          still: Motion.of(context).reduced,
        ),
      );
      return;
    }
    Navigator.of(context).pop<PinnedPlace>((
      at: _placed || widget.within == null ? camera.center : null,
    ));
  }

  @override
  Widget build(BuildContext context) => FullBleed(child: _fullScreen(context));

  Widget _fullScreen(BuildContext context) {
    final pal = context.pal;
    final top = MediaQuery.paddingOf(context).top;
    final within = widget.within;
    return Scaffold(
      backgroundColor: pal.background,
      bottomNavigationBar: ActionBar(
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Column(
              children: [
                Text(
                  widget.says,
                  textAlign: TextAlign.center,
                  style: context.type.bodyLarge,
                ),
                // Its line is kept free, so that the map does not jump.
                if (widget.named) ...[
                  const SizedBox(height: 4),
                  Text(
                    _street ?? ' ',
                    textAlign: TextAlign.center,
                    style: context.type.bodySm.copyWith(color: pal.textSoft),
                  ),
                ],
              ],
            ),
          ),
          AppButton(
            t('Use this spot'),
            run: true,
            onPressed: widget.guess && !_placed ? null : _use,
          ),
          if (widget.maySkip)
            AppButton.secondary(
              t('Skip'),
              onPressed: () =>
                  Navigator.of(context).pop<PinnedPlace>((at: null)),
            ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: AppMap(
              controller: _map,
              center: widget.start,
              zoom: widget.zoom,
              fit: within == null
                  ? null
                  : CameraFit.bounds(
                      bounds: LatLngBounds.fromPoints([
                        const Distance().offset(
                          widget.start,
                          within * 1.5,
                          315,
                        ),
                        const Distance().offset(
                          widget.start,
                          within * 1.5,
                          135,
                        ),
                      ]),
                      padding: const EdgeInsets.all(16),
                    ),
              follow: _follow,
              onEvent: _onMap,
              children: [
                MapTiles.layer(light: pal.isLight),
                if (within != null)
                  CircleLayer(
                    circles: [
                      CircleMarker(
                        point: widget.start,
                        radius: within,
                        useRadiusInMeter: true,
                        color: widget.tint.withValues(alpha: 0.10),
                        borderColor: widget.tint.withValues(alpha: 0.55),
                        borderStrokeWidth: 1.5,
                      ),
                    ],
                  ),
                ...widget.layers,
                YouAreHereLayer(follow: _follow),
                MapLocationButtons(
                  follow: _follow,
                  alignment: Alignment.topRight,
                  padding: EdgeInsets.only(top: top + 8, right: 24),
                ),
                MapTiles.attribution(),
              ],
            ),
          ),
          const MapVeil(height: 120),
          IgnorePointer(
            child: Center(
              // The pin's point, not its middle, is on the map's centre.
              child: Transform.translate(
                offset: const Offset(0, -20),
                child: Icon(
                  AppIcons.locationOn,
                  size: 44,
                  color: widget.tint,
                  shadows: const [Shadow(color: Colors.black54, blurRadius: 6)],
                ),
              ),
            ),
          ),
          Positioned(top: top + 8, left: 24, child: const BackWell()),
        ],
      ),
    );
  }
}
