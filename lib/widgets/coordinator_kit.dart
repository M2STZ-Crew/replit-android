import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../location/place_names.dart';
import '../models/area_view.dart';
import '../theme.dart';
import 'app_icons.dart';
import 'design.dart';
import 'sheet_grip.dart';
import '../i18n/i18n.dart';
import '../models/alarm_status.dart';
import 'alarm_status_banner.dart';

/// The REPLIT (MAIN) 04 components the Coordinator Experience (06) is built
/// from and the rest of the app had not needed yet: the tab and detail screen
/// headers, the counted segment, the inline alert, the Area card, the
/// confidence meter, the lifecycle rail, the summary card, the list item, the
/// radio, the sheet frame and the action bar.
///
/// Measurements are the design's; colours and type come from the palette, so
/// the light theme follows.

/// The plate behind a leading icon that is not an agency's: color/surface/
/// subtle, a step off the card it sits on.
Color _subtle(BuildContext context) => context.pal.surfaceSubtle;

/// Screen header, Tab type: the eyebrow (whose screen this is — the team, the
/// account) over a Heading 3 title, with an optional light subtitle.
class TabHeader extends StatelessWidget {
  const TabHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? eyebrow;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (eyebrow != null) ...[
                  Eyebrow(eyebrow!, color: context.pal.accentInk),
                  const SizedBox(height: 4),
                ],
                Semantics(
                  header: true,
                  child: Text(title.toUpperCase(), style: context.type.title),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    style: context.type.body.copyWith(
                      color: context.pal.textSoft,
                    ),
                  ),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Screen header, Detail type: Back, then the eyebrow (the Area and where it
/// is), a Heading 1 title (uppercase, two lines at most) and an address line
/// that wraps to two.
class DetailHeader extends StatelessWidget {
  const DetailHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.onBack,
    this.trailing,
  });

  final String title;
  final String? eyebrow;
  final String? subtitle;
  final VoidCallback? onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              BackWell(onTap: onBack),
              const Spacer(),
              ?trailing,
            ],
          ),
          const SizedBox(height: 12),
          if (eyebrow != null) ...[
            Eyebrow(eyebrow!, color: context.pal.accentInk),
            const SizedBox(height: 4),
          ],
          Semantics(
            header: true,
            child: Text(
              title.toUpperCase(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.type.heading1,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.type.body.copyWith(color: context.pal.textSoft),
            ),
          ],
        ],
      ),
    );
  }
}

/// The one eyebrow that labels a section, with an optional count or scope on
/// the right. Content starts 12px below it.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.meta});

  final String title;
  final String? meta;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Row(
        children: [
          Expanded(child: Eyebrow(title, color: context.pal.accentInk)),
          if (meta != null) ...[
            const SizedBox(width: 12),
            Eyebrow(meta!, color: context.pal.label),
          ],
        ],
      ),
    );
  }
}

/// What a segment's count means: coral needs you, red is under way, green is
/// settled.
enum SegmentTone { attention, live, settled }

/// One tab of the counted segmented control (the Coordinator queue, the
/// Responder's Runs). The count is the headline, coloured by its meaning; the
/// selected segment gets the chip treatment — coral tint and a 1.5px coral
/// edge. A count still loading shows a dash.
class CountSegment extends StatelessWidget {
  const CountSegment({
    super.key,
    required this.count,
    required this.label,
    required this.tone,
    required this.selected,
    required this.onTap,
  });

  final int? count;
  final String label;
  final SegmentTone tone;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final countColour = switch (tone) {
      SegmentTone.attention => pal.accentInk,
      SegmentTone.live => pal.live,
      SegmentTone.settled => pal.ok,
    };
    final shape = BorderRadius.circular(AppRadius.card);
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: count == null ? label : '$count $label',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: Colors.transparent,
        borderRadius: shape,
        child: InkWell(
          borderRadius: shape,
          onTap: onTap,
          highlightColor: pal.pressed,
          splashColor: pal.pressed,
          child: AnimatedContainer(
            duration: Motion.of(context).state,
            curve: Motion.standard,
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: selected
                  ? pal.accent.withValues(alpha: 0.16)
                  : pal.surface,
              borderRadius: shape,
              border: Border.all(
                color: selected ? pal.accent : pal.line,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  count == null ? '–' : '$count',
                  style: context.type.numeral.copyWith(
                    height: 28 / 26,
                    letterSpacing: -1,
                    color: countColour,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.label.copyWith(
                    color: selected ? pal.accentInk : pal.textSoft,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Info explains a rule; Warning flags a known limit; Danger states what
/// failed and what happens next; Success confirms.
enum AlertTone { info, warning, danger, success }

/// A message that stays in the screen (Inline alert, Solid). Icon and words,
/// never colour alone. Info sits on the card surface; the other tones on
/// their own tint with an edge in the tone.
class InlineAlert extends StatelessWidget {
  const InlineAlert({
    super.key,
    required this.body,
    this.tone = AlertTone.info,
    this.title,
    this.action,
    this.onAction,
    this.icon,
  });

  final String body;
  final AlertTone tone;
  final String? title;

  /// The glyph, when the tone's own is not the right word for it (the SOS
  /// screen's danger alert warns rather than reports a failure).
  final IconData? icon;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final (colour, glyph) = switch (tone) {
      AlertTone.info => (pal.info, AppIcons.info),
      AlertTone.warning => (pal.warn, AppIcons.warning),
      AlertTone.danger => (pal.live, AppIcons.error),
      AlertTone.success => (pal.ok, AppIcons.checkCircle),
    };
    final tinted = tone != AlertTone.info;
    // color/status/*-tint: live at 12 %, the others at 14 %.
    final tint = tone == AlertTone.danger ? 0.12 : 0.14;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: tinted
            ? Color.alphaBlend(colour.withValues(alpha: tint), pal.background)
            : pal.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: colour),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // color/icon/primary: the tint and the edge carry the tone.
          ExcludeSemantics(
            child: Icon(icon ?? glyph, size: 20, color: pal.onBackground),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) ...[
                  Text(title!, style: context.type.rowTitleLg),
                  const SizedBox(height: 4),
                ],
                Text(
                  body,
                  style: context.type.bodySm.copyWith(color: pal.textSoft),
                ),
                if (action != null && onAction != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: TextLink(action!, onTap: onAction!),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The agency's icon on its plate (40px, radius sm). Fire covers Fire
/// Volunteer and BFP; the words beside it say which. Figma's Agency plate:
/// the agency's deep 900 well on dark and its solid tile on light
/// (color/tile/*), the glyph white on both (color/icon/on-tile).
class AgencyPlate extends StatelessWidget {
  const AgencyPlate({
    super.key,
    this.agency = 'fire_volunteer',
    this.size = 40,
    this.icon,
    this.edge = false,
  });

  final String agency;
  final double size;

  /// A glyph other than the agency's own: the person on Profile's identity
  /// row (Figma RES-13).
  final IconData? icon;

  /// Figma's 1 px brand edge (color/brand/primary) around the identity tile.
  final bool edge;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final (tile, glyph) = switch (agency) {
      'police' => (pal.plateFor('police'), AppIcons.localPolice),
      'medical' => (pal.plateFor('medical'), AppIcons.medicalServices),
      'barangay' => (pal.plateFor('barangay'), AppIcons.accountBalance),
      _ => (pal.plateFor('fire_volunteer'), AppIcons.localFireDepartment),
    };
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: tile,
          borderRadius: BorderRadius.circular(8),
          border: edge ? Border.all(color: AppColors.gradientStart) : null,
        ),
        alignment: Alignment.center,
        child: Icon(icon ?? glyph, size: size / 2, color: Colors.white),
      ),
    );
  }
}

/// A 40px icon on a plate, for rows that are not an agency's (04 · Icon
/// plate). Pass 5: the glyph is always white; a tone is carried by the plate
/// and a 1px edge in the tone — the accent on its deep brown, the statuses on
/// their tint. Untinted, it sits on the subtle surface with no edge.
class IconPlate extends StatelessWidget {
  const IconPlate(this.icon, {super.key, this.tint, this.tile = false});

  final IconData icon;
  final Color? tint;

  /// Figma's light Choice rows (CIT-10): a status [tint] fills the plate as
  /// a solid tile under a white glyph (color/tile/*, color/icon/on-tile).
  /// On the dark ground it is the tinted plate either way.
  final bool tile;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final t = tint;
    final accent = t != null && (t == pal.accent || t == pal.accentInk);
    final solid = t != null && !accent && tile && pal.isLight;
    final Color plate;
    if (t == null) {
      plate = _subtle(context);
    } else if (accent) {
      // Figma Icon plate, Accent: the deep brand plate (the accent itself in
      // light) under a coral edge.
      plate = pal.isLight ? pal.accent : pal.wellFor(t);
    } else if (solid) {
      plate = t;
    } else {
      plate = pal.statusTint(t);
    }
    return ExcludeSemantics(
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: plate,
          borderRadius: BorderRadius.circular(8),
          border: t == null
              ? null
              : Border.all(color: accent ? AppColors.gradientStart : t),
        ),
        alignment: Alignment.center,
        child: Icon(
          icon,
          size: 20,
          color: t == null
              ? pal.onBackground
              : accent || solid
              ? (pal.isLight ? Colors.white : pal.onBackground)
              : pal.glyphOn(t),
        ),
      ),
    );
  }
}

/// How an Area card asks for attention: Attention needs this person's
/// decision (coral edge); Live is under way (red tint and edge).
enum AreaEmphasis { normal, attention, live }

/// One incident Area — the unit of work (Area card). The status sits on its
/// own row so the title and address get the full width; the facts are
/// labelled, not a middle-dot string; the "Accepted" line is staff-only. The
/// whole card opens the Area; the button is the shortcut to the decision.
class AreaCard extends StatelessWidget {
  const AreaCard({
    super.key,
    required this.status,
    required this.title,
    required this.place,
    this.agency = 'fire_volunteer',
    this.facts = const [],
    this.note,
    this.action,
    this.alarm,
    this.onTap,
    this.emphasis = AreaEmphasis.normal,
  });

  final String status;
  final String title;
  final String place;
  final String agency;

  /// (label, value) pairs: Reports, Confidence, Reported.
  final List<(String, String)> facts;

  /// The staff-only line under the facts: who accepted, who arrived.
  final String? note;

  /// The button's words: Decide, Open, File report.
  final String? action;

  /// The badge beside the status (v1.12.60).
  final AlarmStatus? alarm;
  final VoidCallback? onTap;
  final AreaEmphasis emphasis;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final shape = BorderRadius.circular(AppRadius.card);
    final (fill, edge, width) = switch (emphasis) {
      AreaEmphasis.attention => (pal.surface, pal.accent, 1.5),
      AreaEmphasis.live => (
        Color.alphaBlend(pal.live.withValues(alpha: 0.12), pal.surface),
        pal.live,
        1.5,
      ),
      AreaEmphasis.normal => (pal.surface, pal.line, 1.0),
    };
    return Material(
      color: Colors.transparent,
      borderRadius: shape,
      child: InkWell(
        borderRadius: shape,
        onTap: onTap,
        highlightColor: pal.pressed,
        splashColor: pal.pressed,
        child: Ink(
          decoration: BoxDecoration(
            color: fill,
            borderRadius: shape,
            border: Border.all(color: edge, width: width),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      LifecycleChip(status),
                      if (alarm case final alarm? when alarm.known)
                        AlarmBadge(alarm),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AgencyPlate(agency: agency),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.type.listTitle,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            place,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.type.bodySm,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (facts.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (i, (label, value)) in facts.indexed) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(child: _Fact(label, value)),
                      ],
                    ],
                  ),
                ],
                if (note != null) ...[
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: ExcludeSemantics(
                          child: Icon(
                            AppIcons.group,
                            size: 16,
                            color: pal.label,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          note!,
                          style: context.type.bodySm.copyWith(
                            color: pal.textSoft,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (action != null) ...[
                  const SizedBox(height: 12),
                  AppButton.secondary(action!, onPressed: onTap),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: context.pal.background,
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: context.type.caption.copyWith(color: context.pal.label),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: context.type.rowValue.copyWith(
              color: context.pal.onBackground,
            ),
          ),
        ],
      ),
    );
  }
}

/// Reports join an Area only from within this distance of its centre
/// (clustering, Master Context §3.4).
const double kAreaRadiusMetres = 50;

/// Area confidence (§4.3): 0.4·N + 0.3·S + 0.3·V, banded. Three segments
/// filled to the band, the band word and the score — the bar is never the
/// only signal — and the three terms with their real values, so a
/// coordinator can see why a score is low.
class ConfidenceMeter extends StatelessWidget {
  const ConfidenceMeter({super.key, required this.area, this.breakdown = true});

  /// An IncidentDetail: confidence_band/score and n/s/v_score.
  final AreaView area;

  /// The three terms under the bar. A responder's brief (Figma RES-03)
  /// shows the band and the score alone; a coordinator deciding sees why.
  final bool breakdown;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final raw = area.raw;
    final s = (raw['s_score'] as num?)?.toDouble() ?? 0;
    final v = (raw['v_score'] as num?)?.toDouble() ?? 0;
    final reports = area.reports;
    final filled = switch (area.band) {
      'high' => 3,
      'medium' => 2,
      'low' => 1,
      _ => 0,
    };
    final spread = reports < 2
        ? t('One report, no spread yet')
        : s <= 0
        ? t('Spread over 50 m')
        : t('Spread {value} m', {
            'value': ((1 - s) * kAreaRadiusMetres).round(),
          });
    final value = context.type.rowValue.copyWith(color: pal.onBackground);
    Widget row(String label, String figure) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: context.type.bodySm.copyWith(color: pal.label),
            ),
          ),
          const SizedBox(width: 12),
          // The figure keeps its width and sits at the right edge; the label
          // wraps first.
          Text(figure, textAlign: TextAlign.right, style: value),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                t('Confidence'),
                style: context.type.label.copyWith(color: pal.textSoft),
              ),
            ),
            Text(
              '${area.bandWord} — ${area.score.toStringAsFixed(2)}',
              style: value,
            ),
          ],
        ),
        const SizedBox(height: 8),
        ExcludeSemantics(
          child: Row(
            children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: Container(
                    height: 6,
                    decoration: BoxDecoration(
                      color: i < filled ? pal.accent : pal.lineStrong,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (breakdown) ...[
          const SizedBox(height: 2),
          row(
            t('Corroboration (×0.4)'),
            reports >= 10
                ? t('{reports} reports, full weight', {'reports': reports})
                : t('{reports} of 10 reports', {'reports': reports}),
          ),
          row(t('Spatial agreement (×0.3)'), spread),
          row(
            t('Source credibility (×0.3)'),
            t('Reporters average {value}%', {'value': (v * 100).round()}),
          ),
        ],
      ],
    );
  }
}

/// The six named steps of an Area's life (§4.5). Done and current fill
/// coral; the current step's name is repeated at top right and in bold
/// below, so position and colour are never the only cue. The report still
/// owed after the fire sits inside Fire out.
class LifecycleRail extends StatelessWidget {
  const LifecycleRail({super.key, required this.status});

  final String status;

  static const steps = [
    'Reported',
    'Acknowledged',
    'On route',
    'Arrived',
    'Fire out',
    'Closed',
  ];

  /// Pass 6: declined on scene ends the rail there — no fire out, no
  /// post-incident report (Figma RES-17).
  static const declinedSteps = [
    'Reported',
    'Acknowledged',
    'On route',
    'Declined',
  ];

  List<String> get _steps => status == 'declined' ? declinedSteps : steps;

  static int indexOf(String status) => switch (status) {
    'reported' => 0,
    'declined' => 3,
    'verified' || 'acknowledged' => 1,
    'en_route' => 2,
    'arrived' => 3,
    'fire_out' || 'post_incident_report' => 4,
    'closed' => 5,
    _ => 0,
  };

  /// Figma's rail gives Acknowledged at least 85 px, so its name is never
  /// cut; the other five steps share the rest.
  static const double _acknowledgedMin = 85;

  static List<double> _widths(double total, double gap, int n) {
    final room = total - gap * (n - 1);
    final share = room / n;
    if (share >= _acknowledgedMin) return List.filled(n, share);
    final rest = math.max(0.0, (room - _acknowledgedMin) / (n - 1));
    return [for (var i = 0; i < n; i++) i == 1 ? _acknowledgedMin : rest];
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final steps = _steps;
    final at = indexOf(status);
    final declined = status == 'declined';
    return Semantics(
      label: t('Progress: {value}, step {value2} of {count}', {
        'value': t(steps[at]),
        'value2': at + 1,
        'count': steps.length,
      }),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Eyebrow(t('Progress'), color: pal.label)),
              Text(t(steps[at]).toUpperCase(), style: context.type.subtitle),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, box) {
              final rail = _widths(box.maxWidth, 4, steps.length);
              final names = _widths(box.maxWidth, 0, steps.length);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      for (var i = 0; i < steps.length; i++) ...[
                        if (i > 0) const SizedBox(width: 4),
                        Container(
                          width: rail[i],
                          height: 4,
                          decoration: BoxDecoration(
                            // color/brand/primary: coral in both themes;
                            // the decline is the muted grey of an end
                            // without a fire.
                            color: declined && i == at
                                ? pal.muted
                                : i <= at
                                ? AppColors.gradientStart
                                : pal.lineStrong,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (var i = 0; i < steps.length; i++)
                        SizedBox(
                          width: names[i],
                          child: Text(
                            t(steps[i]),
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.fade,
                            style: i == at
                                ? context.type.labelSm.copyWith(
                                    color: pal.onBackground,
                                  )
                                : context.type.caption.copyWith(
                                    color: pal.label,
                                  ),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// The Area summary (§4.8): plain operator text. A missing summary points to
/// the report list, so it never blocks a decision.
class SummaryCard extends StatelessWidget {
  const SummaryCard({
    super.key,
    this.text,
    this.meta,
    this.writing = false,
    this.empty = 'No summary yet. The reports below are the full record.',
  });

  /// The summary, or null when there is none.
  final String? text;

  /// When it was written.
  final String? meta;

  /// The server is writing it now.
  final bool writing;

  /// What the card says when there is no summary: where the record is
  /// instead.
  final String empty;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final ready = text != null && text!.trim().isNotEmpty;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: pal.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: pal.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Eyebrow(t('Summary'), color: pal.accentInk)),
              if (meta != null)
                Text(
                  meta!,
                  style: context.type.detail.copyWith(color: pal.label),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            ready
                ? text!.trim()
                : writing
                ? t(
                    'Lit is writing the summary. The reports below are the full '
                    'record until it is ready.',
                  )
                : empty,
            style: context.type.body.copyWith(
              color: ready ? pal.textSoft : pal.label,
            ),
          ),
        ],
      ),
    );
  }
}

/// A tappable row on a card (List item). The whole row is the target, at
/// least 56px tall. Leading takes an [IconPlate] or [AgencyPlate]; trailing a
/// chevron (opens detail), a value, or a switch.
class ListRow extends StatefulWidget {
  const ListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.subtitleColor,
    this.leading,
    this.trailing,
    this.chevron = false,
    this.onTap,
  });

  final String title;
  final String? subtitle;

  /// The subtitle in a tone (a channel in review, or refused); the tertiary
  /// text colour otherwise.
  final Color? subtitleColor;
  final Widget? leading;
  final Widget? trailing;
  final bool chevron;
  final VoidCallback? onTap;

  @override
  State<ListRow> createState() => _ListRowState();
}

/// A row's states (COMPONENTS: List item): hover and pressed are the token
/// overlays over the same fill; focus from a keyboard or switch is a ring
/// outside the row, never a fill that could be mistaken for a selection.
///
/// A row has no emphasis edge. The coral 1.5 px edge is how the app draws
/// selected and focused, so an idle row that wore one ("You can accept and
/// reject" on the coordinator's Profile) read as pressed.
class _ListRowState extends State<ListRow> {
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addHighlightModeListener(_onHighlightMode);
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_onHighlightMode);
    super.dispose();
  }

  /// A touch after a keyboard hides the ring at once, focus or not.
  void _onHighlightMode(FocusHighlightMode _) {
    if (_focused && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final shape = BorderRadius.circular(AppRadius.card);
    final title = widget.title;
    final subtitle = widget.subtitle;
    final leading = widget.leading;
    final trailing = widget.trailing;
    final chevron = widget.chevron;
    final ring =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return Container(
      // The ring sits 3 px outside the row, so focus never moves the layout.
      foregroundDecoration: ring
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.card + 3),
              border: Border.all(
                color: pal.focusRing,
                width: 2,
                strokeAlign: BorderSide.strokeAlignOutside,
              ),
            )
          : null,
      child: Material(
        color: Colors.transparent,
        borderRadius: shape,
        child: InkWell(
          borderRadius: shape,
          onTap: widget.onTap,
          onFocusChange: (on) => setState(() => _focused = on),
          hoverColor: pal.hover,
          highlightColor: pal.pressed,
          splashColor: pal.pressed,
          focusColor: Colors.transparent,
          child: Ink(
            decoration: BoxDecoration(
              color: pal.surface,
              borderRadius: shape,
              border: Border.all(color: pal.line),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    if (leading != null) ...[
                      leading,
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.type.listTitle,
                          ),
                          if (subtitle != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: context.type.bodySm.copyWith(
                                color: widget.subtitleColor,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: 12),
                      trailing,
                    ],
                    if (chevron) ...[
                      const SizedBox(width: 12),
                      ExcludeSemantics(
                        child: Icon(
                          AppIcons.chevronRight,
                          size: 20,
                          color: pal.label,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A fact at the end of a [ListRow]: tabular, in the given tone.
class RowValue extends StatelessWidget {
  const RowValue(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: context.type.rowValue.copyWith(
      color: color ?? context.pal.textSoft,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}

/// One choice of a radio group: a 22px ring and a 13px label in a 44px row.
class RadioRow extends StatelessWidget {
  const RadioRow({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: [
              AnimatedContainer(
                duration: Motion.of(context).state,
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: pal.background,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? pal.accent : pal.lineStrong,
                    width: selected ? 2 : 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: selected
                    ? Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: pal.accent,
                          shape: BoxShape.circle,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(label, style: context.type.rowTitleLg)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A bottom sheet's frame: the surface, the grabber, 24px sides, and the
/// home-indicator clearance below.
class SheetFrame extends StatelessWidget {
  const SheetFrame({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    return Container(
      decoration: BoxDecoration(
        color: context.pal.surface,
        // Figma's settings sheets (CIT-14L, 14T): 24 px top corners.
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: context.pal.line)),
      ),
      // The grabber stays put; a long sheet scrolls under it.
      child: FrozenHandleSheet(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + inset),
        children: children,
      ),
    );
  }
}

/// A sheet's titles: the eyebrow (what it is about), the question, and what
/// saying yes does.
class SheetTitles extends StatelessWidget {
  const SheetTitles({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.body,
    this.eyebrowColour,
  });

  final String eyebrow;
  final String title;
  final String body;
  final Color? eyebrowColour;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Eyebrow(eyebrow, color: eyebrowColour ?? context.pal.accentInk),
        const SizedBox(height: 8),
        Semantics(
          header: true,
          child: Text(title, style: context.type.sheetTitle),
        ),
        const SizedBox(height: 8),
        Text(body, style: context.type.bodyLarge),
      ],
    );
  }
}

/// Opens [SheetFrame] content as a bottom sheet over the scrim.
Future<T?> showFrameSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) => showAppSheet<T>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Colors.transparent,
  builder: builder,
);

/// The sticky bar on decision and run screens that have no nav bar: the one
/// primary action, an optional secondary under it, above the home
/// indicator.
class ActionBar extends StatelessWidget {
  const ActionBar({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    return Container(
      decoration: BoxDecoration(
        color: context.pal.background,
        border: Border(top: BorderSide(color: context.pal.line)),
      ),
      padding: EdgeInsets.fromLTRB(24, 16, 24, 16 + inset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) const SizedBox(height: 10),
            child,
          ],
        ],
      ),
    );
  }
}

/// Builds with an Area's place in words once the geocoder answers, and with
/// the degrees until then (or for good, when it knows nothing).
class AreaPlace extends StatelessWidget {
  const AreaPlace({super.key, required this.area, required this.builder});

  final AreaView area;
  final Widget Function(BuildContext context, PlaceName place) builder;

  @override
  Widget build(BuildContext context) {
    final c = area.centre;
    if (c == null) return builder(context, PlaceName.none);
    return FutureBuilder<PlaceName>(
      future: PlaceNames.of(c.latitude, c.longitude),
      builder: (context, snap) => builder(context, snap.data ?? PlaceName.none),
    );
  }
}

/// "F. Victor Street, Barangay 76", or the degrees when the place is unknown.
String placeLine(AreaView area, PlaceName place) {
  final c = area.centre;
  return place.line ??
      (c == null ? t('Location unknown') : degrees(c.latitude, c.longitude));
}

/// An incident card's second line (Figma RES-01, COO-01): the fire's name,
/// then its barangay and city — "Near F. Victor Street — Barangay 76 Zone
/// 10, Pasay". The city stays: RepLiT serves all of Metro Manila, where
/// barangay numbers repeat from city to city.
String cardPlace(AreaView area, PlaceName place) {
  final name = area.name;
  final full = area.placeLine;
  if (full != null && full.startsWith('$name, ')) {
    return '$name — ${full.substring(name.length + 2)}';
  }
  final where = place.place;
  if (where != null) return '$name — $where';
  return full ?? '$name — ${placeLine(area, place)}';
}

/// One box of a multi-select list (Checkbox): a 22px box and its label, the
/// whole 44px row the target. Checked fills coral with a dark check.
class CheckRow extends StatelessWidget {
  const CheckRow({
    super.key,
    required this.label,
    required this.checked,
    required this.onTap,
  });

  final String label;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Semantics(
      checked: checked,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: [
              AnimatedContainer(
                duration: Motion.of(context).state,
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: checked ? pal.accent : pal.background,
                  borderRadius: BorderRadius.circular(4),
                  border: checked
                      ? null
                      : Border.all(color: pal.lineStrong, width: 1.5),
                ),
                alignment: Alignment.center,
                child: checked
                    ? const Icon(
                        AppIcons.check,
                        size: 16,
                        color: AppColors.accentText,
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: context.type.bodySm.copyWith(color: pal.textSoft),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A choice chip that may be one of many (Chip): a 36px pill in a 44px
/// target; selected adds a check, the coral tint and a 1.5px coral edge.
class PickChip extends StatelessWidget {
  const PickChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final shape = BorderRadius.circular(AppRadius.chip);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: SizedBox(
        height: 44,
        child: Center(
          widthFactor: 1,
          child: Material(
            color: Colors.transparent,
            borderRadius: shape,
            child: InkWell(
              onTap: onTap,
              borderRadius: shape,
              child: AnimatedContainer(
                duration: Motion.of(context).state,
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: selected
                      ? pal.accent.withValues(alpha: 0.16)
                      : pal.surface,
                  borderRadius: shape,
                  border: Border.all(
                    color: selected ? pal.accent : pal.line,
                    width: selected ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (selected) ...[
                      Icon(AppIcons.check, size: 16, color: pal.accentInk),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      label,
                      style: context.type.label.copyWith(
                        color: selected ? pal.accentInk : pal.onBackground,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How far along one step of a real server process is (Progress step).
enum ProgressState { done, current, pending }

/// One step of a process (Progress step): a green check when done, a
/// spinner while under way, an empty ring when it has not happened — with
/// its name and a line on what it means. The server's work after a report
/// is filed (C14); what happens next on a run (R09, R10).
class ProgressStep extends StatelessWidget {
  const ProgressStep({
    super.key,
    required this.state,
    required this.title,
    this.detail,
  });

  final ProgressState state;
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final word = switch (state) {
      ProgressState.done => 'done',
      ProgressState.current => t('under way'),
      ProgressState.pending => t('not under way'),
    };
    return Semantics(
      label: '$title, $word${detail == null ? '' : '. $detail'}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox.square(
              dimension: 24,
              child: switch (state) {
                ProgressState.done => DecoratedBox(
                  decoration: BoxDecoration(
                    color: pal.ok,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    AppIcons.check,
                    size: 16,
                    color: AppColors.background,
                  ),
                ),
                ProgressState.current => Padding(
                  padding: const EdgeInsets.all(2),
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: pal.accent,
                    // Still under reduced motion; the words carry the state.
                    value: Motion.of(context).reduced ? 0.3 : null,
                  ),
                ),
                ProgressState.pending => DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: pal.lineStrong, width: 1.5),
                  ),
                ),
              },
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.type.listTitle),
                  if (detail != null) ...[
                    const SizedBox(height: 2),
                    Text(detail!, style: context.type.bodySm),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What a staff member may do (06 · C15b, 07 · R14): what they can, and what
/// they cannot, each with who or what decides. The server enforces every
/// line; the screen only mirrors it, so it never promises more.
class CapabilitiesScreen extends StatelessWidget {
  const CapabilitiesScreen({
    super.key,
    required this.eyebrow,
    required this.can,
    required this.cannot,
  });

  final String eyebrow;

  /// (what, how or who decides) pairs.
  final List<(String, String)> can;
  final List<(String, String)> cannot;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    Widget row((String, String) item, {required bool allowed}) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ListRow(
        leading: allowed
            ? IconPlate(AppIcons.check, tint: pal.ok)
            : const IconPlate(AppIcons.close),
        title: item.$1,
        subtitle: item.$2,
      ),
    );
    return Scaffold(
      backgroundColor: pal.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DetailHeader(eyebrow: eyebrow, title: t('What you can do')),
            Expanded(
              child: ScrollFade(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    24,
                    8,
                    24,
                    kScrollFadeEndPadding,
                  ),
                  children: [
                    SectionHeader(t('You can')),
                    const SizedBox(height: 8),
                    for (final c in can) row(c, allowed: true),
                    SectionHeader(t("You can't")),
                    const SizedBox(height: 8),
                    for (final c in cannot) row(c, allowed: false),
                    Text(
                      t(
                        'The server enforces these rules; this screen only '
                        'mirrors them.',
                      ),
                      style: AppText.detail.copyWith(color: pal.label),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
