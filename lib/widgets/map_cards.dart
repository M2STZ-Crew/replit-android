import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../i18n/i18n.dart';
import '../models/alarm_status.dart';
import '../theme.dart';
import 'alarm_status_banner.dart';
import 'app_icon.dart';
import 'design.dart' show CoralPlate, SheetHandle;
import 'map_glass.dart';
import 'row_origin.dart';
import 'skeleton.dart';

/// The cards every map screen shares (REPLIT (MAIN) 04 · Map place card and
/// Area row): the resident's map, the Coordinator's and the Responder's.

/// Where you are, or who you are, over a map (04 · Map place card): a 44 px
/// coral plate, a name in capitals and one line under it. A long name takes
/// a second line: it was cut, "PRESIDENT DIOSDADO MACAPA…" (v2.0.14).
class MapPlaceCard extends StatelessWidget {
  const MapPlaceCard({
    super.key,
    required this.icon,
    required this.title,
    required this.line,
    this.lineColour,
    this.finding = false,
  });

  final IconData icon;
  final String title;
  final String line;

  /// The line's colour when it is a state ("Location sharing is on").
  final Color? lineColour;

  /// The place is still being found: a shimmering bar stands for the line.
  final bool finding;

  static const double _padding = 14;
  static const double _plate = 44;

  static const double _side = 18;
  static const double _gap = 14;

  /// How tall it is at the phone's text size, for what a map draws under it:
  /// with [title] on it, between the 24 px edges of the map.
  static double heightOf(BuildContext context, [String title = '']) {
    final scaler = MediaQuery.textScalerOf(context);
    final name = TextPainter(
      text: TextSpan(text: title.toUpperCase(), style: AppText.subtitle),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    );
    name.layout(
      maxWidth: math.max(
        0,
        MediaQuery.sizeOf(context).width - 2 * (24 + 1 + _side) - _plate - _gap,
      ),
    );
    const caption = AppText.caption;
    final text =
        name.height + 4 + scaler.scale(caption.fontSize!) * caption.height!;
    name.dispose();
    return 2 + 2 * _padding + math.max(text, _plate);
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return MapGlassPanel(
      padding: const EdgeInsets.symmetric(
        horizontal: _side,
        vertical: _padding,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CoralPlate(icon, size: _plate, radius: AppRadius.control),
          const SizedBox(width: _gap),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title.toUpperCase(), style: context.type.subtitle),
                const SizedBox(height: 4),
                if (finding)
                  const SkeletonShimmer(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 3),
                      child: SkeletonBar(width: 150),
                    ),
                  )
                else
                  // The words are longer in one language than in the other:
                  // the line shrinks a little before any of it is cut.
                  LayoutBuilder(
                    builder: (context, box) => FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: box.maxWidth / 0.9,
                        ),
                        child: Text(
                          line,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.type.caption.copyWith(
                            color: lineColour ?? pal.label,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One row of a map's sheet (04 · Area row): a 32 px plate, a name and a
/// line under it, and what is true of it at the end.
class MapRow extends StatelessWidget {
  const MapRow({
    super.key,
    required this.icon,
    required this.tint,
    required this.title,
    required this.line,
    this.signal,
    this.alarm,
    this.edge,
    this.onTap,
  });

  final IconData icon;

  /// The plate's tone: [AppPalette.wellFor].
  final Color tint;
  final String title;
  final String line;

  /// At the end of the row: an [AreaSignal], or one word.
  final Widget? signal;

  /// A fire's alarm status, on its own line under the name (v1.12.60).
  final AlarmStatus? alarm;
  final Color? edge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final shape = BorderRadius.circular(AppRadius.card);
    final alarm = this.alarm;
    final onTap = this.onTap;
    return Material(
      color: Colors.transparent,
      borderRadius: shape,
      child: InkWell(
        borderRadius: shape,
        onTap: onTap == null
            ? null
            : () {
                RowOrigin.mark(context);
                onTap();
              },
        child: Ink(
          decoration: BoxDecoration(
            color: pal.surface,
            borderRadius: shape,
            border: Border.all(color: edge ?? pal.line),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: pal.wellFor(tint),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: AppIcon(icon, size: 16, color: pal.onBackground),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // A corner's name takes three lines on a narrow
                        // phone: which streets meet, and in which barangay,
                        // is what tells two fires apart.
                        Text(
                          title,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: context.type.rowTitle.copyWith(
                            height: 15 / 12,
                          ),
                        ),
                        if (line.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            line,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.type.caption,
                          ),
                        ],
                        if (alarm != null && alarm.known) ...[
                          const SizedBox(height: 4),
                          AlarmBadge(alarm),
                        ],
                      ],
                    ),
                  ),
                  if (signal != null) ...[const SizedBox(width: 12), signal!],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Where a fire stands, at the end of its [MapRow]: its status, how many
/// reported it, and the confidence they add up to as three short bars.
class AreaSignal extends StatelessWidget {
  const AreaSignal({
    super.key,
    required this.status,
    required this.band,
    required int this.reports,
  });

  /// Two fires side by side (Figma COO-07): the confidence in words, since
  /// the reports are on the row's own line.
  const AreaSignal.confidence({
    super.key,
    required this.status,
    required this.band,
  }) : reports = null;

  /// The status in words: "On the way".
  final String status;

  /// The server's confidence band: high, medium or low.
  final String? band;
  final int? reports;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final style = context.type.eyebrow.copyWith(height: 12 / 10);
    final filled = switch (band) {
      'high' => 3,
      'medium' => 2,
      'low' => 1,
      _ => 0,
    };
    final confidence = t(band ?? 'unknown');
    final reports = this.reports;
    final said = switch (reports) {
      null => null,
      1 => t('1 report'),
      _ => t('{reports} reports', {'reports': reports}),
    };
    return Semantics(
      label: [
        status,
        ?said,
        t('{bandWord} confidence', {'bandWord': confidence}),
      ].join(', '),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            status.toUpperCase(),
            style: style.copyWith(color: pal.accentInk),
          ),
          const SizedBox(height: 6),
          Text(
            (said ?? confidence).toUpperCase(),
            style: style.copyWith(color: pal.muted),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: 2),
                Container(
                  width: 9,
                  height: 3,
                  decoration: BoxDecoration(
                    color: i < filled ? pal.accent : pal.lineStrong,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// One word at the end of a [MapRow]: "QUEUED", "SPACE FOR 200".
class MapRowWord extends StatelessWidget {
  const MapRowWord(this.word, {super.key, this.colour});

  final String word;
  final Color? colour;

  @override
  Widget build(BuildContext context) => Text(
    word.toUpperCase(),
    style: context.type.eyebrow.copyWith(
      height: 12 / 10,
      color: colour ?? context.pal.muted,
    ),
  );
}

/// The handle of a sheet over a map, with the map's credit on its line: the
/// sheet covers the corner a map has it in. It stands at the right end
/// (CIT-04). On a narrow phone, or with larger text, it ran into the handle
/// there: then a name stands at either end (v2.0.16).
class CreditedHandle extends StatelessWidget {
  const CreditedHandle({super.key, required this.credits});

  /// Who the map is by, name by name (`MapTiles.credits`).
  final List<String> credits;

  /// The least space between the handle and a name.
  static const double gap = 8;

  @override
  Widget build(BuildContext context) {
    final style = context.type.captionSm.copyWith(
      fontSize: 9,
      color: context.pal.faint,
    );
    final whole = credits.join(' ');
    return LayoutBuilder(
      builder: (context, box) {
        final line = TextPainter(
          text: TextSpan(text: whole, style: style),
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        final apart =
            credits.length > 1 &&
            line.width > (box.maxWidth - SheetHandle.width) / 2 - gap;
        line.dispose();
        // Too long even so, with the largest text on the narrowest phone:
        // smaller rather than cut, the licence asks for all of it.
        Widget name(String text, Alignment at) => Align(
          alignment: at,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(text, style: style),
          ),
        );
        return Row(
          children: [
            Expanded(
              child: apart
                  ? name(credits.first, Alignment.centerLeft)
                  : const SizedBox.shrink(),
            ),
            const SizedBox(width: gap),
            const SheetHandle(margin: EdgeInsets.zero),
            const SizedBox(width: gap),
            Expanded(
              child: name(
                apart ? credits.skip(1).join(' ') : whole,
                Alignment.centerRight,
              ),
            ),
          ],
        );
      },
    );
  }
}
