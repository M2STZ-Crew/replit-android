import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../i18n/i18n.dart';
import '../../location/live_position.dart';
import '../../models/field_ops.dart' show WaterLevel;
import '../../models/water_source.dart';
import '../../theme.dart';
import '../../widgets/coordinator_kit.dart';
import '../../widgets/design.dart';
import '../../widgets/skeleton.dart' show ListLoadError;

/// The water near a coordinator, in the map's sheet (Figma COO-19): each
/// source within 1 km, how long ago it was checked and by whom, and its
/// level. Fire Volunteer and BFP coordinators add one from here.
///
/// Most hydrants came from public maps with no code, street or check, so
/// what tells two rows apart is how far they are: the line starts with it.
class WaterResources extends StatelessWidget {
  const WaterResources({
    super.key,
    required this.sources,
    required this.from,
    required this.onOpen,
    required this.onRetry,
    this.onAdd,
    this.failed = false,
  });

  /// From the water layers that are on; null while one is still loading.
  final List<WaterSource>? sources;

  /// Where the kilometre is measured from.
  final LatLng from;
  final ValueChanged<WaterSource> onOpen;

  /// Null for a coordinator who may not add one.
  final VoidCallback? onAdd;

  /// A layer did not load.
  final bool failed;
  final Future<void> Function() onRetry;

  static const double withinMetres = 1000;

  /// The nearest are listed; the rest are on the map.
  static const int listed = 20;

  @override
  Widget build(BuildContext context) {
    final sources = this.sources;
    final near = [
      for (final s in sources ?? const <WaterSource>[])
        (source: s, metres: metresBetween(from, s.point)),
    ]..removeWhere((f) => f.metres > withinMetres);
    near.sort((a, b) => a.metres.compareTo(b.metres));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _heading(context, failed || sources == null ? null : near.length),
        const SizedBox(height: 12),
        if (failed)
          ListLoadError(onRetry: onRetry)
        else if (sources == null)
          Text(t('Loading…'), style: context.type.bodySm)
        else if (near.isEmpty)
          Text(
            t('None is mapped this close. Tap one on the map to open it.'),
            style: context.type.bodySm,
          )
        else ...[
          for (final (i, f) in near.take(listed).indexed) ...[
            if (i > 0) const SizedBox(height: 8),
            _row(f.source, f.metres),
          ],
          if (near.length > listed) ...[
            const SizedBox(height: 12),
            Text(
              t('The nearest {n} are listed. The rest are on the map.', {
                'n': listed,
              }),
              style: context.type.bodySm,
            ),
          ],
        ],
      ],
    );
  }

  Widget _heading(BuildContext context, int? count) {
    return Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Eyebrow(t('Water resources'), color: context.pal.accentInk),
                  if (count != null)
                    Text(
                      (count == 0
                              ? t('None within 1 km')
                              : t('{n} within 1 km', {'n': count}))
                          .toUpperCase(),
                      style: context.type.cardTitle,
                    ),
                ],
              ),
            ),
          ),
        ),
        if (onAdd != null) ...[
          const SizedBox(width: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 120),
            child: AppButton.secondary(t('Add'), height: 44, onPressed: onAdd),
          ),
        ],
      ],
    );
  }

  Widget _row(WaterSource source, double metres) {
    final check = source.lastCheck;
    final level = source.levels.firstOrNull;
    final status = source.status;
    final state = level != null
        ? WaterLevel.usable(level.pct)
              ? '${level.pct}%'
              : t('0% · not usable')
        : status == null || status == WaterStatus.unknown
        ? null
        : status.word;
    return ListRow(
      leading: IconPlate(source.kind.marker.glyph),
      title: source.listTitle,
      subtitle: [
        distanceAway(metres),
        if (check != null) ...[
          t('Checked {when}', {'when': tAgo(check.at)}),
          ?check.by,
        ] else if (status != null)
          t('Not checked yet'),
      ].join(' · '),
      // Narrow, so a long one leaves the name its room.
      trailing: state == null
          ? null
          : ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 96),
              child: DefaultTextStyle.merge(
                textAlign: TextAlign.end,
                child: RowValue(state),
              ),
            ),
      onTap: () => onOpen(source),
    );
  }
}
