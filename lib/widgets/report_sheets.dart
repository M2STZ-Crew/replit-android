import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import '../i18n/i18n.dart';
import '../models/post_incident_report.dart';
import '../models/water_source.dart';
import '../theme.dart';
import 'app_icons.dart';
import 'coordinator_kit.dart';
import 'design.dart';
import 'field_ops.dart';

/// What the captain said of a water source: its new levels, or null in
/// [water] to take it off the report.
typedef WaterAnswer = ({WaterUsed? water});

/// How full a source was before the team drew from it and after (Figma
/// COO-13b "From hydrant updates · editable"). A level nobody looked at stays
/// unknown rather than guessed. Null when the sheet is put away.
Future<WaterAnswer?> showWaterUsedSheet(
  BuildContext context, {
  required WaterUsed water,
  required String? by,
}) => showFrameSheet<WaterAnswer>(
  context,
  builder: (_) => _WaterUsedSheet(water: water, by: by),
);

class _WaterUsedSheet extends StatefulWidget {
  const _WaterUsedSheet({required this.water, required this.by});

  final WaterUsed water;

  /// Who says so: the captain.
  final String? by;

  @override
  State<_WaterUsedSheet> createState() => _WaterUsedSheetState();
}

class _WaterUsedSheetState extends State<_WaterUsedSheet> {
  late int? _before = widget.water.beforePct;
  late int? _after = widget.water.afterPct;

  Widget _level(
    String label, {
    required int? pct,
    required int start,
    required ValueChanged<int?> onChanged,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (pct != null)
        WaterLevelSlider(
          label: label,
          pct: pct,
          rule: false,
          onChanged: onChanged,
        )
      else
        Text(
          label,
          style: context.type.label.copyWith(color: context.pal.textSoft),
        ),
      CheckRow(
        label: t('Not known'),
        checked: pct == null,
        onTap: () => onChanged(pct == null ? start : null),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final before = _before;
    final after = _after;
    return SheetFrame(
      children: [
        SheetTitles(
          eyebrow: t('Water used'),
          title: widget.water.name,
          body: t(
            'How full it was before your team drew from it, and what was left.',
          ),
        ),
        const SizedBox(height: 16),
        _level(
          t('Before'),
          pct: before,
          start: widget.water.beforePct ?? 100,
          onChanged: (v) => setState(() => _before = v),
        ),
        const SizedBox(height: 16),
        _level(
          t('After'),
          pct: after,
          start: widget.water.afterPct ?? 50,
          onChanged: (v) => setState(() => _after = v),
        ),
        const SizedBox(height: 8),
        Text(
          before != null && after != null && after > before
              ? t('That is more water after than before. Check the levels.')
              : t('Moves in 5% steps. 0% marks the source as not usable.'),
          style: context.type.detail.copyWith(
            color: before != null && after != null && after > before
                ? pal.warn
                : pal.label,
          ),
        ),
        const SizedBox(height: 16),
        AppButton(
          t('Save'),
          key: const ValueKey('water-used-save'),
          run: true,
          onPressed: () => Navigator.of(context).pop<WaterAnswer>((
            water: widget.water.withLevels(
              before: before,
              after: after,
              by: widget.by,
              at: DateTime.now(),
            ),
          )),
        ),
        const SizedBox(height: 10),
        AppButton.secondary(
          t('Take it off the report'),
          onPressed: () =>
              Navigator.of(context).pop<WaterAnswer>((water: null)),
        ),
      ],
    );
  }
}

/// Which water source the team drew from, for one nobody recorded at the
/// fire. Null when the sheet is put away.
Future<WaterSource?> showWaterSourceSheet(
  BuildContext context, {
  required List<WaterSource> sources,
  required LatLng? fire,
}) => showFrameSheet<WaterSource>(
  context,
  builder: (sheet) => SheetFrame(
    children: [
      SheetTitles(
        eyebrow: t('Water used'),
        title: t('Which source?'),
        body: t('Pick the water source your team drew from.'),
      ),
      const SizedBox(height: 16),
      ...waterSourceChoices(
        sheet,
        sources: sources,
        fire: fire,
        onPick: (s) => Navigator.of(sheet).pop(s),
      ),
    ],
  ),
);

/// How many of each item left the unit (Figma COO-13c "Equipment taken"):
/// counted, not typed. [counts] is changed in place, and [onChanged] called
/// after each step, so nothing is lost when the sheet is put away.
Future<void> showEquipmentSheet(
  BuildContext context, {
  required List<String> items,
  required Map<String, int> counts,
  required VoidCallback onChanged,
}) => showFrameSheet<void>(
  context,
  builder: (sheet) => StatefulBuilder(
    builder: (sheet, set) => SheetFrame(
      children: [
        SheetTitles(
          eyebrow: t('Equipment taken'),
          title: t('What left the unit?'),
          body: t('Count what your team took off the trucks.'),
        ),
        const SizedBox(height: 12),
        for (final item in items)
          CountRow(
            label: item,
            count: counts[item] ?? 0,
            onChanged: (n) {
              set(() => n == 0 ? counts.remove(item) : counts[item] = n);
              onChanged();
            },
          ),
        const SizedBox(height: 16),
        AppButton(
          t('Done'),
          run: true,
          onPressed: () => Navigator.of(sheet).pop(),
        ),
      ],
    ),
  ),
);

/// An item and how many of it: one fewer, the number, one more.
class CountRow extends StatelessWidget {
  const CountRow({
    super.key,
    required this.label,
    required this.count,
    required this.onChanged,
  });

  final String label;
  final int count;
  final ValueChanged<int> onChanged;

  /// As many as one item can sensibly be on a report.
  static const int most = 99;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    Widget step(IconData icon, String name, int to) {
      final on = to >= 0 && to <= most;
      final shape = BorderRadius.circular(AppRadius.control);
      return Semantics(
        button: true,
        enabled: on,
        label: name,
        excludeSemantics: true,
        onTap: on ? () => onChanged(to) : null,
        child: Material(
          color: pal.surfaceSubtle,
          shape: RoundedRectangleBorder(
            borderRadius: shape,
            side: BorderSide(color: on ? pal.lineStrong : pal.line),
          ),
          child: InkWell(
            borderRadius: shape,
            onTap: on
                ? () {
                    HapticFeedback.selectionClick();
                    onChanged(to);
                  }
                : null,
            child: SizedBox.square(
              dimension: 44,
              child: AppIcon(
                icon,
                size: 20,
                color: on ? pal.onBackground : pal.label,
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: context.type.bodySm.copyWith(
                color: count > 0 ? pal.onBackground : pal.textSoft,
              ),
            ),
          ),
          const SizedBox(width: 12),
          step(
            AppIcons.remove,
            t('One fewer {item}', {'item': label}),
            count - 1,
          ),
          SizedBox(
            width: 40,
            child: Semantics(
              label: t('{item}: {count}', {'item': label, 'count': count}),
              excludeSemantics: true,
              child: Text(
                '$count',
                textAlign: TextAlign.center,
                style: context.type.rowValue.copyWith(
                  color: count > 0 ? pal.onBackground : pal.label,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          step(AppIcons.add, t('One more {item}', {'item': label}), count + 1),
        ],
      ),
    );
  }
}
