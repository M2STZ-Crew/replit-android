import 'package:flutter/material.dart';

import '../i18n/i18n.dart';
import '../theme.dart';
import 'app_icons.dart';
import 'motion.dart';

/// What a map point is. Category is carried by the surface and the glyph
/// together, never by colour alone (REPLIT (MAIN) 04 · Map marker, pass 3).
enum MapMarkerKind {
  incident(AppColors.markerIncident, AppIcons.localFireDepartment, 'Incident'),

  /// A building (v2.0.4): a flame is a live fire here, and a truck a unit on
  /// its way.
  fireStation(AppColors.markerStation, AppIcons.warehouse, 'Fire station'),
  police(AppColors.markerPolice, AppIcons.localPolice, 'Police station'),
  hospital(AppColors.markerMedical, AppIcons.localHospital, 'Hospital'),
  medical(AppColors.markerMedical, AppIcons.medicalServices, 'Medical'),
  barangay(AppColors.markerBarangay, AppIcons.accountBalance, 'Barangay'),
  hydrant(AppColors.markerWaterSurface, AppIcons.fireHydrant, 'Hydrant'),
  water(AppColors.markerWaterSurface, AppIcons.water, 'Water'),
  cistern(AppColors.markerWaterSurface, AppIcons.oilBarrel, 'Cistern'),
  shelter(AppColors.markerShelterSurface, AppIcons.house, 'Shelter'),

  /// A basketball court or the like, open to the rain (v2.0.4).
  openCourt(
    AppColors.markerShelterSurface,
    AppIcons.sportsBasketball,
    'Shelter, no roof',
  ),
  risk(AppColors.markerRisk, AppIcons.warning, 'Risk zone'),
  unit(AppColors.markerUnit, AppIcons.fireTruck, 'Unit'),

  /// A citizen near the fire who answered "I need help" (backend v1.12.55),
  /// on the maps of the team going to it.
  help(AppColors.markerRisk, AppIcons.frontHand, 'Needs help');

  const MapMarkerKind(this.surface, this.glyph, this.noun);

  /// An evacuation site's marker, as GET /map/evacuation-sites sends it.
  factory MapMarkerKind.ofShelter(Map<String, dynamic> row) =>
      row['has_roof'] == false ? openCourt : shelter;

  /// color/map/marker-surface-*: the 700 step of the category colour, so the
  /// white glyph on it measures 3.55–7.23 : 1.
  final Color surface;
  final IconData glyph;

  /// What a screen reader calls it, before the place's own name.
  final String noun;

  /// The category's colour in the legend and on the ground (color/map/*): a
  /// layer chip's dot, wash and edge, and the area a layer draws (MapAreas).
  /// The bright mark, where [surface] is the 700 step a white glyph sits on.
  /// Incident is the fire's coral and a risk zone red, on every role's map.
  Color tone(AppPalette pal) => switch (this) {
    incident => pal.mapIncident,
    shelter || openCourt => pal.statusMark(pal.ok),
    _ => ink(pal),
  };

  /// The category's colour as words and on a row's plate: [tone], darkened
  /// on light where the mark would be too pale to read.
  Color ink(AppPalette pal) => switch (this) {
    incident => pal.accentInk,
    risk || help => pal.live,
    hydrant || water || cistern => pal.water,
    shelter || openCourt => pal.ok,
    fireStation => pal.station,
    police => pal.police,
    hospital || medical => pal.medical,
    barangay => pal.barangay,
    unit => pal.muted,
  };
}

/// One map point, in the archive MAP | ELEMENTS shape: a rounded square in
/// the category's surface colour carrying a white filled glyph, edged in
/// white for dark and busy maps, on a ground-coloured backing plate that
/// carries the edge over the light OpenStreetMap fallback (11.2 : 1).
///
/// Default 32 px (radius 8, 1.5 px edge, 20 px glyph, 38 px plate); selected
/// 40 px (radius 10, 2 px edge, 24 px glyph, 48 px plate), the edge outside
/// the square and the plate as far again outside that. Whatever its size
/// it answers taps over 48 × 48, so put it in a 48 px flutter_map Marker.
///
/// A hydrant or cistern also shows what a check on site found ([works],
/// v2.0.4): a sign at its lower right, a check or a slash, beside the colour.
class MapMarker extends StatelessWidget {
  const MapMarker({
    super.key,
    required this.kind,
    required this.label,
    this.selected = false,
    this.live = false,
    this.dimmed = false,
    this.muted = false,
    this.works,
    this.onTap,
  });

  final MapMarkerKind kind;

  /// The place, for screen readers: "Incident, F. Victor Street".
  final String label;
  final bool selected;

  /// A live Area: a halo pulses around it every 1 600 ms — the one loop the
  /// design allows, stopped under reduced motion.
  final bool live;

  /// Still marks the place, at half strength (a shelter that is closed).
  final bool dimmed;

  /// Gray in place of the category's colour (v1.12.58): a hydrant or cistern
  /// nobody has checked on site in the last 6 months.
  final bool muted;

  /// What that check found: true wears a check, false turns the marker red
  /// with a slash. Null where there is nothing to say.
  final bool? works;

  /// The gray a muted marker wears; the white glyph on it measures 4.8 : 1.
  static const Color mutedSurface = Color(0xFF6B7280);

  /// The marker's colour.
  Color get surface => works == false
      ? AppColors.markerRisk
      : muted
      ? mutedSurface
      : kind.surface;

  final VoidCallback? onTap;

  /// The tap target every marker gets.
  static const double target = 48;

  @override
  Widget build(BuildContext context) {
    final size = selected ? 40.0 : 32.0;
    final plate = selected ? 48.0 : 38.0;
    final square = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(selected ? 10 : 8),
        border: Border.all(
          color: Colors.white,
          width: selected ? 2 : 1.5,
          strokeAlign: BorderSide.strokeAlignOutside,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(kind.glyph, size: selected ? 24 : 20, color: Colors.white),
    );
    final body = Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        if (live) _LivePulse(color: kind.surface, size: plate + 8),
        Container(
          width: plate,
          height: plate,
          decoration: BoxDecoration(
            // color/background/ground: dark on the dark map, the pale
            // ground on the light one (Figma's light frames).
            color: context.pal.background,
            borderRadius: BorderRadius.circular(selected ? 14 : 11),
          ),
        ),
        square,
        if (works case final works?)
          Positioned(
            right: (target - size) / 2 - 5,
            bottom: (target - size) / 2 - 5,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: Padding(
                padding: const EdgeInsets.all(1),
                child: Icon(
                  works ? AppIcons.checkCircle : AppIcons.block,
                  size: 14,
                  color: surface,
                ),
              ),
            ),
          ),
      ],
    );
    return Semantics(
      button: onTap != null,
      selected: selected,
      label: '${t(kind.noun)}, $label',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.square(
          dimension: target,
          child: Opacity(opacity: dimmed ? 0.5 : 1, child: body),
        ),
      ),
    );
  }
}

class _LivePulse extends StatefulWidget {
  const _LivePulse({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  State<_LivePulse> createState() => _LivePulseState();
}

class _LivePulseState extends State<_LivePulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.of(context).reduced) {
      _c
        ..stop()
        ..value = 0.5;
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: CurvedAnimation(parent: _c, curve: Motion.standard),
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.size * 0.32),
          color: widget.color.withValues(alpha: 0.35),
        ),
      ),
    );
  }
}
