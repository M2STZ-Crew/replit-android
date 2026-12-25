import 'package:flutter/material.dart';

import '../i18n/i18n.dart';
import '../location/place_names.dart';
import '../screens/directions_screen.dart';
import '../theme.dart';
import 'app_icons.dart';
import 'coordinator_kit.dart';
import 'design.dart';
import 'map_marker.dart';

/// A shelter, station or hospital tapped on a staff map: what it is, and
/// directions to it by car, no incident needed (v1.12.56; 19 Nov 2026: "in
/// citizen, the hydrants and evacuation sites can be touched. but in
/// coordinator and responder cannot", answered "shelters and hydrants for
/// staffs (4 wheeled car)"; stations and hospitals since v2.0.4). Water
/// sources have their own sheet ([openWaterSource]).
Future<void> openPlace(
  BuildContext context,
  MapMarkerKind kind,
  Map<String, dynamic> row,
) async {
  final lat = (row['latitude'] as num?)?.toDouble();
  final lng = (row['longitude'] as num?)?.toDouble();
  if (lat == null || lng == null) return;
  final go = await showFrameSheet<bool>(
    context,
    builder: (_) => PlaceSheet(kind: kind, row: row),
  );
  if (go != true || !context.mounted) return;
  await openRouteToPlace(
    context,
    lat: lat,
    lng: lng,
    name: placeName(kind, row),
    kind: kind,
  );
}

/// The place's own name, else what it is.
String placeName(MapMarkerKind kind, Map<String, dynamic> row) {
  final name = (row['name'] as String?)?.trim() ?? '';
  if (name.isNotEmpty) return name;
  return _isShelter(kind) ? t('Evacuation site') : t(kind.noun);
}

bool _isShelter(MapMarkerKind kind) =>
    kind == MapMarkerKind.shelter || kind == MapMarkerKind.openCourt;

/// Its name, where it is, for a shelter how many it holds, who to call and
/// whether it has a roof, and Directions; pops true for Directions.
class PlaceSheet extends StatelessWidget {
  const PlaceSheet({super.key, required this.kind, required this.row});

  final MapMarkerKind kind;
  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final tint = kind.ink(pal);
    final capacity = (row['capacity'] as num?)?.toInt();
    final address = (row['address'] as String?)?.trim();
    final city = (row['city'] as String?)?.trim();
    final contact = (row['contact_info'] as String?)?.trim();
    final where = [
      if (address != null && address.isNotEmpty) address,
      if (city != null && city.isNotEmpty && !(address ?? '').contains(city))
        city,
    ].join(', ');
    final lat = (row['latitude'] as num).toDouble();
    final lng = (row['longitude'] as num).toDouble();
    return SheetFrame(
      children: [
        Row(
          children: [
            IconWell(tint: tint, icon: kind.glyph, size: 40, glyph: 20),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Eyebrow(
                    _isShelter(kind) ? t('SHELTER') : t(kind.noun),
                    color: tint,
                  ),
                  const SizedBox(height: 6),
                  Semantics(
                    header: true,
                    child: Text(
                      placeName(kind, row),
                      style: context.type.sheetTitle,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          where.isEmpty ? degrees(lat, lng) : where,
          style: context.type.bodySm.copyWith(color: pal.textSoft),
        ),
        if (kind == MapMarkerKind.openCourt) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Tag(t('No roof'), color: pal.textSoft),
          ),
        ],
        if (capacity != null || (contact != null && contact.isNotEmpty)) ...[
          const SizedBox(height: 8),
          Text(
            [
              if (capacity != null) t('{n} people', {'n': capacity}),
              if (contact != null && contact.isNotEmpty) contact,
            ].join(' · '),
            style: context.type.caption.copyWith(color: pal.textSoft),
          ),
        ],
        const SizedBox(height: 20),
        AppButton(
          t('Directions'),
          icon: AppIcons.directionsCar,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    );
  }
}
