import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:latlong2/latlong.dart';

import '../location/live_position.dart' show formatDistance, metresBetween;
import '../models/area_view.dart' show clockText;
import '../models/field_ops.dart';
import '../models/water_source.dart';
import '../privacy/contact_mask.dart';
import '../theme.dart';
import 'app_icons.dart';
import 'coordinator_kit.dart';
import 'design.dart';
import 'sheet_grip.dart';
import 'staff_shell.dart' show StaffAccount;
import '../i18n/i18n.dart';
import 'no_emoji.dart';
import 'toast.dart';
import 'whole_words.dart';

/// REPLIT (MAIN) 04 · V13 field operations (pass 6): the Choice row, the
/// on-scene Action tile and its Field actions grid, the neighbourhood Safety
/// prompt and roll call, the Help alert, the Fire-out signal, the CIAR
/// status, the Route alternative label, Water level, the Request sheet and
/// the Fire type sheet.
///
/// Every widget here is presentation only. Each act leaves through a
/// callback; a widget never calls the API, never decides an act succeeded,
/// and shows a result only when its caller hands one back. Where the backend
/// has no endpoint yet (PRD v13 §17.3) the screens that use these stay out of
/// the live app; see docs/FRONTEND_INTEGRATION_HANDOFF.md.

/// A sheet's surface: 20px top corners, the grabber, 24px sides and the
/// home indicator's clearance (04 · Request sheet, Fire type sheet).
class _PassSixSheet extends StatelessWidget {
  const _PassSixSheet({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Container(
        decoration: BoxDecoration(
          color: context.pal.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.sheet),
          ),
          border: Border(top: BorderSide(color: context.pal.line)),
        ),
        // The grabber stays put; a long sheet scrolls under it.
        child: FrozenHandleSheet(
          padding: EdgeInsets.fromLTRB(24, 0, 24, 34 + inset),
          handlePadding: const EdgeInsets.only(top: 12, bottom: 16),
          handleColor: context.pal.lineStrong,
          children: children,
        ),
      ),
    );
  }
}

/// The filled check badge, or the empty ring, at a Choice row's end.
class _ChoiceIndicator extends StatelessWidget {
  const _ChoiceIndicator({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: Motion.of(context).state,
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: selected ? context.pal.primarySolid : null,
        shape: BoxShape.circle,
        border: selected
            ? null
            : Border.all(color: context.pal.lineStrong, width: 2),
      ),
      alignment: Alignment.center,
      child: selected
          ? AppIcon(AppIcons.check, size: 16, color: context.pal.onBackground)
          : null,
    );
  }
}

/// One option in a choice list on a sheet (04 · Choice row): fire type and
/// subtype, decline category, backup agency, a safety answer. The whole row
/// is the target (≥ 56px). Selected is three cues — the coral tint, a 1.5px
/// coral edge and the filled check — never colour alone. A null [onTap]
/// draws it disabled at 38 %.
class ChoiceRow extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.meta,
    this.icon,
    this.tint,
    this.leading,
    this.multiple = false,
    this.tile = false,
  });

  final String title;
  final String? meta;

  /// The Icon plate's glyph; with [tint] it takes the tone's plate and edge.
  final IconData? icon;
  final Color? tint;

  /// The plate as a solid tile on the light ground ([IconPlate.tile]).
  final bool tile;

  /// A leading widget in place of the Icon plate (an Agency plate).
  final Widget? leading;
  final bool selected;
  final VoidCallback? onTap;

  /// One of many may be picked (a checkbox), not one of a group (a radio).
  final bool multiple;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final enabled = onTap != null;
    final shape = BorderRadius.circular(AppRadius.control);
    final lead =
        leading ??
        (icon == null ? null : IconPlate(icon!, tint: tint, tile: tile));
    return Semantics(
      button: true,
      enabled: enabled,
      checked: selected,
      inMutuallyExclusiveGroup: !multiple,
      label: meta == null ? title : '$title. $meta',
      excludeSemantics: true,
      onTap: onTap,
      child: Opacity(
        opacity: enabled ? 1 : AppColors.disabledOpacity,
        child: Material(
          color: Colors.transparent,
          borderRadius: shape,
          child: InkWell(
            onTap: onTap,
            borderRadius: shape,
            highlightColor: pal.pressed,
            splashColor: pal.pressed,
            child: AnimatedContainer(
              duration: Motion.of(context).state,
              curve: Motion.standard,
              constraints: const BoxConstraints(minHeight: 56),
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
              decoration: BoxDecoration(
                color: selected ? pal.selectedFill : pal.surface,
                borderRadius: shape,
                border: Border.all(
                  color: selected ? pal.selectedEdge : pal.line,
                  width: selected ? 1.5 : 1,
                ),
              ),
              child: Row(
                children: [
                  if (lead != null) ...[lead, const SizedBox(width: 12)],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title, style: context.type.listTitle),
                        if (meta != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            meta!,
                            style: context.type.detail.copyWith(
                              color: pal.label,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  _ChoiceIndicator(selected: selected),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A large on-scene request button (04 · Action tile): its own icon plate,
/// a name and what it does. Locked until the fire type is picked (PRD v13
/// §4.5.3) — the meta line then says why, and the tile cannot be pressed.
class ActionTile extends StatelessWidget {
  const ActionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.meta,
    required this.onTap,
    this.locked = false,
    this.lockedMeta = 'Pick the fire type first',
  });

  final IconData icon;
  final String title;
  final String meta;
  final bool locked;
  final String lockedMeta;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final shape = BorderRadius.circular(AppRadius.card);
    final active = !locked && onTap != null;
    return Semantics(
      button: true,
      enabled: active,
      label: '$title. ${t(locked ? lockedMeta : meta)}',
      excludeSemantics: true,
      onTap: active ? onTap : null,
      child: Material(
        color: pal.surface,
        borderRadius: shape,
        child: InkWell(
          onTap: active ? onTap : null,
          borderRadius: shape,
          highlightColor: pal.pressed,
          splashColor: pal.pressed,
          child: Container(
            constraints: const BoxConstraints(minHeight: 100),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: shape,
              border: Border.all(color: locked ? pal.line : pal.lineStrong),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                IconPlate(
                  locked ? AppIcons.lock : icon,
                  tint: locked ? null : pal.accent,
                ),
                const SizedBox(height: 8),
                Text(
                  title,
                  style: context.type.rowTitleLg.copyWith(
                    color: locked ? pal.label : pal.onBackground,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  t(locked ? lockedMeta : meta),
                  style: context.type.detail.copyWith(color: pal.label),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The best answer yet among the organizations a request was passed on to:
/// one that accepted counts before one that only read it.
PassedOnRequest? _bestAnswer(List<PassedOnRequest> passedOn) {
  for (final status in const [
    'done',
    'accepted',
    'acknowledged',
    'sent',
    'declined',
  ]) {
    for (final p in passedOn) {
      if (p.status == status) return p;
    }
  }
  return null;
}

/// What another organization did with the request the Admin passed on to it:
/// "BFP Pasay accepted 9:56 PM".
String _passedOnMeta(PassedOnRequest p) {
  final organization = p.organization ?? t('Another organization');
  final at = p.answeredAt == null ? null : clockText(p.answeredAt!);
  final said = {'organization': organization, 'time': at};
  return switch (p.status) {
    'accepted' ||
    'done' when at != null => t('{organization} accepted {time}', said),
    'accepted' || 'done' => t('{organization} accepted it', said),
    'acknowledged' => t('{organization} has seen it', said),
    'declined' when at != null => t('{organization} declined {time}', said),
    'declined' => t('{organization} declined it', said),
    _ => t('Passed on to {organization}', said),
  };
}

/// Where each kind's latest request from this organization stands, for the
/// tiles of [FieldActions] (Figma RES-18, COO-20e). [requests] come newest
/// first; only the newest of each kind counts. [myId] tells "Sent 9:54"
/// (this person's) from "R. Alonzo asked 9:54" (a teammate's). Once the
/// Admin passes one on, it says what that organization answered.
Map<FieldRequestType, String> requestMetas(
  List<SentRequest> requests, {
  String? myId,
}) {
  final metas = <FieldRequestType, String>{};
  final seen = <FieldRequestType>{};
  for (final r in requests) {
    if (!seen.add(r.type)) continue;
    final sent = r.createdAt == null ? null : clockText(r.createdAt!);
    final answered = switch (r.answeredAt ?? r.createdAt) {
      final at? => clockText(at),
      null => null,
    };
    final mine = myId != null && r.requestedBy == myId;
    final passedOn = _bestAnswer(r.passedOn);
    final meta = switch (r.status) {
      'sent' || 'acknowledged' when passedOn != null => _passedOnMeta(passedOn),
      'sent' when sent == null => t('Sent · waiting on Admin'),
      'sent' when mine => t('Sent {time} · waiting on Admin', {'time': sent}),
      'sent' => t('{name} asked {time} · waiting on Admin', {
        'name': r.requestedByName ?? t('Your team'),
        'time': sent,
      }),
      'acknowledged' when answered != null => t('Seen by your Admin {time}', {
        'time': answered,
      }),
      'acknowledged' => t('Seen by your Admin'),
      'declined' when answered != null => t('Declined by your Admin {time}', {
        'time': answered,
      }),
      'declined' => t('Declined by your Admin'),
      'done' when answered != null => t('Done {time}', {'time': answered}),
      'done' => t('Done'),
      _ => null,
    };
    if (meta != null) metas[r.type] = meta;
  }
  return metas;
}

/// Under a request sheet's Send (Figma RES-18, COO-20): "Goes to your
/// Admin — Pasay Fire Volunteers · incident attached".
String requestRecipientLine() {
  final org = (StaffAccount.current?['organization_name'] as String?)?.trim();
  return org == null || org.isEmpty
      ? t('Goes to your Admin · incident attached')
      : t('Goes to your Admin — {org} · incident attached', {'org': org});
}

/// The on-scene requests as a grid of two across under "On-scene requests"
/// (04 · Field actions; Figma RES-18). Locked until a fire type is set;
/// [fireType] then names it on the right. Each tile hands its request type
/// to [onRequest].
///
/// [types] are the requests this sender may make, in the grid's order: all
/// four by default. [metas] replaces a tile's line under its title, as with
/// "Sent 9:54 · waiting on Admin" once it is sent.
class FieldActions extends StatelessWidget {
  const FieldActions({
    super.key,
    required this.onRequest,
    this.fireType,
    this.types = FieldRequestType.values,
    this.metas = const {},
    this.lockedNote,
  });

  /// The confirmed classification; null keeps every tile locked.
  final FireClassification? fireType;
  final ValueChanged<FieldRequestType> onRequest;
  final List<FieldRequestType> types;
  final Map<FieldRequestType, String> metas;

  /// Under a locked grid, in place of "Pick the fire type to unlock
  /// requests…" (for someone who does not pick it).
  final String? lockedNote;

  static (IconData, String) _tile(FieldRequestType type) => switch (type) {
    FieldRequestType.water => (AppIcons.waterDrop, 'Request to your Admin'),
    FieldRequestType.equipment => (AppIcons.construction, 'Say what you need'),
    FieldRequestType.backup => (AppIcons.groupAdd, 'Pick an agency'),
    // An escalation is an alarm request: BFP's Coordinators answer it.
    FieldRequestType.escalation => (AppIcons.trendingUp, 'Ask BFP to raise it'),
  };

  @override
  Widget build(BuildContext context) {
    final locked = fireType == null;
    Widget tile(FieldRequestType type) {
      final (icon, meta) = _tile(type);
      return Expanded(
        child: ActionTile(
          key: ValueKey('field-action-${type.name}'),
          icon: icon,
          title: t(type.label),
          meta: metas[type] ?? t(meta),
          locked: locked,
          onTap: () => onRequest(type),
        ),
      );
    }

    final pal = context.pal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // The scope reads in sentence case beside the eyebrow (RES-18), and
        // under it where a narrow phone or a longer language has no room for
        // both.
        Semantics(
          header: true,
          child: OverflowBar(
            alignment: MainAxisAlignment.spaceBetween,
            spacing: 12,
            overflowSpacing: 4,
            children: [
              Eyebrow(t('On-scene requests'), color: pal.accentInk),
              Text(
                locked
                    ? t('Locked')
                    : t('Unlocked · {label}', {'label': fireType!.label}),
                style: context.type.caption.copyWith(color: pal.label),
              ),
            ],
          ),
        ),
        for (var i = 0; i < types.length; i += 2) ...[
          const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                tile(types[i]),
                const SizedBox(width: 12),
                if (i + 1 < types.length)
                  tile(types[i + 1])
                else
                  const Expanded(child: SizedBox.shrink()),
              ],
            ),
          ),
        ],
        if (locked) ...[
          const SizedBox(height: 12),
          Text(
            lockedNote ??
                t(
                  'Pick the fire type to unlock requests. Arrived is recorded '
                  'already.',
                ),
            style: context.type.detail.copyWith(color: pal.label),
          ),
        ],
      ],
    );
  }
}

/// The banner at the top of a screen once a request has gone (Figma RES-18:
/// "Request sent to your Admin"): a check and one line, on a green edge.
class SentBanner extends StatelessWidget {
  const SentBanner(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    container: true,
    child: ToastBody(text, tone: ToastTone.success),
  );
}

/// What the neighbourhood card shows once "Are you safe?" has an answer.
class _SafetyResult extends StatelessWidget {
  const _SafetyResult({required this.answer, required this.at});

  final SafetyAnswer answer;
  final String at;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final (
      Color? tone,
      IconData icon,
      String title,
      String body,
    ) = switch (answer) {
      SafetyAnswer.safe => (
        pal.ok,
        AppIcons.healthAndSafety,
        t('You’re marked safe · {at}', {'at': at}),
        t('Counted in this fire’s safety roll call.'),
      ),
      // The Coordinator and the units on scene see it (decided 14 Dec
      // 2026), so the words name the team, not the Captain alone.
      SafetyAnswer.needHelp => (
        pal.live,
        AppIcons.frontHand,
        t('Help requested · {at}', {'at': at}),
        t('The responding team now sees your location and phone number.'),
      ),
      SafetyAnswer.notInArea => (
        null,
        AppIcons.locationOff,
        t('You’re not in the area'),
        t('No more alerts or roll call for this incident.'),
      ),
    };
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: tone == null ? pal.background : pal.statusTint(tone),
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(
            color: tone == null ? pal.lineStrong : pal.statusMark(tone),
          ),
        ),
        child: Row(
          children: [
            IconPlate(icon, tint: tone, tile: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.type.rowTitleLg),
                  const SizedBox(height: 2),
                  Text(
                    body,
                    style: context.type.detail.copyWith(color: pal.textSoft),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The 100 m neighbourhood card (04 · Safety prompt; PRD v13 §4.2, §12.1):
/// "Do you see it too?" — Report or Ignore — and, below a hairline, "Are you
/// safe?" — I am safe, I need help, Not in the area. An answered state
/// replaces the three choices with what happened. "I need help" reaches the
/// responding Coordinator only (§9.4).
///
/// The safety half shows only when [onSafety] is given.
class SafetyPromptCard extends StatelessWidget {
  const SafetyPromptCard({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.place,
    required this.onReport,
    required this.onIgnore,
    this.reporting = false,
    this.ignoring = false,
    this.onSafety,
    this.answer,
    this.answeredAt,
    this.pendingAnswer,
    this.safetyError,
    this.choices = SafetyAnswer.values,
    this.onCall911,
  });

  /// "Area 1.2 · 80 m from you".
  final String eyebrow;

  /// "Fire reported near your home".
  final String title;

  /// "F. Victor Street, Barangay 76 · 9:41 PM".
  final String place;
  final VoidCallback? onReport;
  final VoidCallback? onIgnore;
  final bool reporting;
  final bool ignoring;

  /// Sends a safety answer; null hides "Are you safe?".
  final ValueChanged<SafetyAnswer>? onSafety;

  /// The answer the server has recorded, and when ("9:43").
  final SafetyAnswer? answer;
  final String? answeredAt;

  /// The answer being sent; its row shows selected while it goes.
  final SafetyAnswer? pendingAnswer;

  /// Why the last answer did not save; the choices stay open to try again.
  final String? safetyError;

  /// The answers on offer: only those the server takes ([SafetyQuestion]).
  final List<SafetyAnswer> choices;

  /// Dials 911 from a "Help requested" result.
  final VoidCallback? onCall911;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final question = context.type.label.copyWith(color: pal.textSoft);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: pal.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: pal.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconPlate(AppIcons.localFireDepartment, tint: pal.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Eyebrow(eyebrow, color: pal.accentInk),
                    const SizedBox(height: 2),
                    Semantics(
                      header: true,
                      child: Text(title, style: context.type.listTitle),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      place,
                      style: context.type.detail.copyWith(color: pal.label),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(t('Do you see it too?'), style: question),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  t('Report'),
                  busy: reporting,
                  onPressed: ignoring ? null : onReport,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton.secondary(
                  t('Ignore'),
                  busy: ignoring,
                  onPressed: reporting ? null : onIgnore,
                ),
              ),
            ],
          ),
          if (onSafety != null) ...[
            const SizedBox(height: 14),
            Divider(height: 1, thickness: 1, color: pal.line),
            const SizedBox(height: 14),
            SafetyQuestion(
              onAnswer: onSafety!,
              choices: choices,
              answer: answer,
              answeredAt: answeredAt,
              pendingAnswer: pendingAnswer,
              error: safetyError,
              onCall911: onCall911,
            ),
          ],
        ],
      ),
    );
  }
}

/// "Are you safe?": the choices, or once answered what the answer did. One tap
/// sends it, so the choices lock while it goes and a failure leaves them open.
///
/// [choices] says which to offer. The live alert offers only "I am safe": the
/// server does not take the others yet, and "I need help" promises the
/// responding Captain sees where you are, which must be true before it is said.
class SafetyQuestion extends StatelessWidget {
  const SafetyQuestion({
    super.key,
    required this.onAnswer,
    this.choices = SafetyAnswer.values,
    this.answer,
    this.answeredAt,
    this.pendingAnswer,
    this.error,
    this.onCall911,
  });

  final ValueChanged<SafetyAnswer> onAnswer;
  final List<SafetyAnswer> choices;

  /// Dials 911 under a "Help requested" result.
  final VoidCallback? onCall911;

  /// The answer the server has recorded, and when ("9:43").
  final SafetyAnswer? answer;
  final String? answeredAt;

  /// The answer being sent; its row shows selected while it goes.
  final SafetyAnswer? pendingAnswer;

  /// Why the last answer did not save.
  final String? error;

  static const _rows = [
    (
      SafetyAnswer.safe,
      'I am safe',
      'Counts you in the roll call',
      AppIcons.healthAndSafety,
    ),
    (
      SafetyAnswer.needHelp,
      'I need help',
      'The responding team sees where you are',
      AppIcons.frontHand,
    ),
    (
      SafetyAnswer.notInArea,
      'Not in the area',
      'Recorded for this fire. You won’t be alerted about it again.',
      AppIcons.locationOff,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final sending = pendingAnswer != null;
    final rows = _rows.where((r) => choices.contains(r.$1));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          t('Are you safe?'),
          style: context.type.label.copyWith(color: pal.textSoft),
        ),
        const SizedBox(height: 8),
        if (answer != null) ...[
          _SafetyResult(answer: answer!, at: answeredAt ?? ''),
          if (answer == SafetyAnswer.needHelp && onCall911 != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextLink(
                t('In danger right now? Call 911'),
                onTap: onCall911!,
              ),
            ),
        ] else ...[
          for (final (i, (value, label, meta, icon)) in rows.indexed) ...[
            if (i > 0) const SizedBox(height: 8),
            ChoiceRow(
              title: t(label),
              meta: t(meta),
              icon: icon,
              tint: switch (value) {
                SafetyAnswer.safe => pal.ok,
                SafetyAnswer.needHelp => pal.live,
                SafetyAnswer.notInArea => null,
              },
              selected: pendingAnswer == value,
              tile: true,
              onTap: sending ? null : () => onAnswer(value),
            ),
          ],
          if (sending) ...[
            const SizedBox(height: 8),
            Text(
              t('Saving your answer…'),
              style: context.type.detail.copyWith(color: pal.label),
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: 8),
            InlineAlert(body: error!, tone: AlertTone.danger),
          ],
        ],
      ],
    );
  }
}

/// The Area's safety roll call (04 · V13 field operations): how many said
/// they are safe, need help or are away, and when it was counted.
class SafetyRollCallStrip extends StatelessWidget {
  const SafetyRollCallStrip({
    super.key,
    required this.rollCall,
    required this.title,
    this.updated,
  });

  final SafetyRollCall rollCall;

  /// "Safety roll call · 100 m" — the radius is the server's, so the caller
  /// names it.
  final String title;

  /// "Updated 9:47".
  final String? updated;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    Widget count(int n, String label, Color dot) => Expanded(
      child: Semantics(
        label: '$n $label',
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: pal.background,
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: pal.statusMark(dot),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text('$n', style: context.type.rowTitleLg),
                ],
              ),
              const SizedBox(height: 2),
              WholeWords(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.caption.copyWith(color: pal.label),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: pal.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: pal.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: Eyebrow(title, color: pal.label)),
              if (updated != null)
                Text(
                  updated!,
                  style: context.type.caption.copyWith(color: pal.label),
                ),
            ],
          ),
          const SizedBox(height: 8),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                count(rollCall.safe, t('Safe'), pal.ok),
                const SizedBox(width: 8),
                count(rollCall.needHelp, t('Need help'), pal.live),
                const SizedBox(width: 8),
                count(rollCall.notInArea, t('Not in area'), pal.muted),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A resident's "I need help" on the screens of the team going to the fire
/// (04 · Help alert; PRD v13 §4.2, §9.4): where they are and how to reach
/// them, with Call and Show on map. 16 December 2026: the Coordinator and
/// the units going see it ("Coordinator and units on scene"); no other
/// resident ever does. New until this person has acted on it.
///
/// The number is masked until its eye is tapped (04 · Contact value
/// (inline)): one tap shows it, one hides it, and Call works either way.
class HelpAlertCard extends StatefulWidget {
  const HelpAlertCard({
    super.key,
    required this.raisedAt,
    required this.where,
    required this.contact,
    required this.onCall,
    required this.onShowOnMap,
    this.seenAt,
  });

  /// "9:43 PM".
  final String raisedAt;

  /// "62 m north-east of the fire · Leveriza Street".
  final String where;

  /// Their mobile number as the server sends it; null when they have none.
  final String? contact;
  final VoidCallback? onCall;
  final VoidCallback? onShowOnMap;

  /// When this person acted on it; null while it is new.
  final String? seenAt;

  /// When this phone's user acted on each "I need help" (Call or Show on
  /// map), by [HelpRequest.key], for this run of the app: the card is calm
  /// on every screen after that.
  static final Map<String, DateTime> actedOn = {};

  /// Opens the phone app; tests replace it.
  static Future<bool> Function(Uri uri) dial = launchUrl;

  /// Calls [phone], or says it could not.
  static Future<void> callResident(BuildContext context, String phone) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    var ok = false;
    try {
      ok = await dial(Uri(scheme: 'tel', path: phone));
    } catch (_) {
      ok = false;
    }
    if (!ok) {
      messenger?.toast(t('Could not open the phone app.'), ToastTone.error);
    }
  }

  @override
  State<HelpAlertCard> createState() => _HelpAlertCardState();
}

class _HelpAlertCardState extends State<HelpAlertCard> {
  /// The number shows in full.
  bool _shown = false;

  void _toggle() => setState(() => _shown = !_shown);

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final fresh = widget.seenAt == null;
    final contact = widget.contact;
    return Semantics(
      container: true,
      liveRegion: fresh,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: fresh ? pal.statusTint(pal.live) : pal.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(
            color: fresh ? pal.statusMark(pal.live) : pal.lineStrong,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                // Figma's light Help alert: the solid red tile.
                IconPlate(AppIcons.frontHand, tint: pal.live, tile: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Eyebrow(
                        fresh
                            ? t('Need help · {raisedAt}', {
                                'raisedAt': widget.raisedAt,
                              })
                            : t('Seen {seenAt}', {'seenAt': widget.seenAt}),
                        color: fresh ? pal.live : pal.label,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        t('Resident needs help'),
                        style: context.type.listTitle,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.where,
                        style: context.type.detail.copyWith(
                          color: pal.textSoft,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            // The eye answers taps over 44 px where Figma draws 32: 6 px
            // above and below keep its 12 px gaps.
            const SizedBox(height: 6),
            SizedBox(
              height: 44,
              child: Row(
                children: [
                  Text(
                    t('Contact'),
                    style: context.type.detail.copyWith(color: pal.label),
                  ),
                  const Spacer(),
                  if (contact == null)
                    Text(
                      t('No number on file'),
                      style: context.type.bodySm.copyWith(color: pal.label),
                    )
                  else
                    InkWell(
                      key: const ValueKey('help-contact-eye'),
                      onTap: _toggle,
                      excludeFromSemantics: true,
                      borderRadius: BorderRadius.circular(8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Semantics(
                            label: _shown
                                ? ContactMask.spaced(contact)
                                : t('Number ending in {last}', {
                                    'last': ContactMask.lastFour(
                                      contact,
                                    ).split(' ').last,
                                  }),
                            excludeSemantics: true,
                            child: Text(
                              _shown
                                  ? ContactMask.spaced(contact)
                                  : ContactMask.lastFour(contact),
                              style: context.type.bodySm.copyWith(
                                color: pal.onBackground,
                              ),
                            ),
                          ),
                          const SizedBox(width: 9),
                          Semantics(
                            button: true,
                            label: _shown ? t('Hide number') : t('Show number'),
                            onTap: _toggle,
                            excludeSemantics: true,
                            child: Icon(
                              _shown
                                  ? AppIcons.visibilityOff
                                  : AppIcons.visibility,
                              size: 18,
                              color: pal.onBackground,
                            ),
                          ),
                          const SizedBox(width: 7),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: AppButton.secondary(
                    t('Call'),
                    icon: AppIcons.call,
                    onPressed: widget.onCall,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton.secondary(
                    t('Show on map'),
                    icon: AppIcons.locationOn,
                    onPressed: widget.onShowOnMap,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              t(
                'Visible to the responding Coordinator and units only — '
                'never to other residents.',
              ),
              style: context.type.caption.copyWith(color: pal.label),
            ),
          ],
        ),
      ),
    );
  }
}

/// The ring that pulses round the Fire-out signal's core. Still under reduced
/// motion; the words carry the state.
class _Pulse extends StatefulWidget {
  const _Pulse({required this.active});

  final bool active;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _Pulse old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final run = widget.active && !Motion.of(context).reduced;
    if (run && !_c.isAnimating) {
      _c.repeat();
    } else if (!run && _c.isAnimating) {
      _c
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return SizedBox.square(
      dimension: 44,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final phase = _c.value;
          return Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 30 + 14 * (widget.active ? (phase == 0 ? 1 : phase) : 1),
                height:
                    30 + 14 * (widget.active ? (phase == 0 ? 1 : phase) : 1),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color:
                        (widget.active
                                ? pal.statusMark(pal.ok)
                                : pal.lineStrong)
                            .withValues(
                              alpha: widget.active && phase > 0 ? 1 - phase : 1,
                            ),
                    width: 1.5,
                  ),
                ),
              ),
              child!,
            ],
          );
        },
        child: Container(
          width: 30,
          height: 30,
          decoration: const BoxDecoration(
            color: AppColors.markerShelterSurface,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: const Icon(
            AppIcons.fireExtinguisher,
            size: 18,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

/// Citizens' "Fire looks out" votes reaching the threshold, on the
/// Coordinator's screen (04 · Fire-out signal; PRD v13 §4.11). A signal, not
/// a decision: only the Coordinator marks fire out.
class FireOutSignalCard extends StatelessWidget {
  const FireOutSignalCard({
    super.key,
    required this.votes,
    required this.window,
    this.seenAt,
  });

  final int votes;

  /// "within 100 m in the last 10 min" — the server's threshold, named by the
  /// caller.
  final String window;

  /// "9:52 PM" once seen; null while it is new and pulsing.
  final String? seenAt;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final fresh = seenAt == null;
    final residents = votes == 1
        ? t('1 resident')
        : t('{votes} residents', {'votes': votes});
    return Semantics(
      container: true,
      liveRegion: fresh,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: fresh ? pal.statusTint(pal.ok) : pal.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(
            color: fresh ? pal.statusMark(pal.ok) : pal.lineStrong,
          ),
        ),
        child: Row(
          children: [
            ExcludeSemantics(child: _Pulse(active: fresh)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    fresh
                        ? t('Citizens report fire out')
                        : t('{residents} said the fire looks out', {
                            'residents': residents,
                          }),
                    style: context.type.listTitle,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    fresh
                        ? t(
                            '{residents} {window}. Only you can mark fire out.',
                            {'residents': residents, 'window': window},
                          )
                        : t(
                            'Seen {seenAt}. Mark fire out once you have confirmed it on scene.',
                            {'seenAt': seenAt},
                          ),
                    style: context.type.detail.copyWith(color: pal.textSoft),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lit writing the CIAR (Figma COO-14, node 1892:50084): the drawing that
/// stands where his placeholder did. Still: he is writing, not talking.
class LitWriting extends StatelessWidget {
  const LitWriting({super.key});

  static const String drawing = 'assets/tutorial/lit/writing.png';

  @override
  Widget build(BuildContext context) => Image.asset(
    drawing,
    key: const ValueKey('lit-writing'),
    width: 64,
    height: 64,
    excludeFromSemantics: true,
  );
}

/// The CIAR after fire out (04 · CIAR status; PRD v13 §4.8): who it waits
/// for, Lit while it is written, what to do when it could not be, and View
/// once it is attached. There is no regenerate — the CIAR is immutable;
/// corrections go on record.
class CiarStatusCard extends StatelessWidget {
  const CiarStatusCard({
    super.key,
    required this.state,
    required this.reference,
    this.noAiKey = false,
    this.waitingOn = const [],
    this.lockedAt,
    this.onView,
  });

  final CiarState state;

  /// "IR-2026-00142"; null while it is not known.
  final String? reference;

  /// [CiarState.failed] for good: this server writes none.
  final bool noAiKey;

  /// The teams still to send their report, while [CiarState.waiting].
  final List<String> waitingOn;

  /// "10:24 PM", when [state] is ready.
  final String? lockedAt;
  final VoidCallback? onView;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final stopped = state == CiarState.failed && !noAiKey;
    final (title, body) = switch (state) {
      CiarState.waiting => (
        switch (waitingOn.length) {
          0 => t('Waiting for the other teams'),
          1 => t('Waiting for 1 more report'),
          final n => t('Waiting for {count} more reports', {'count': n}),
        },
        [
          t(
            'The CIAR is written once every team that joined has sent its '
            'Post-Incident Report.',
          ),
          if (waitingOn.isNotEmpty)
            t('Still to send: {teams}.', {'teams': waitingOn.join(', ')}),
        ].join(' '),
      ),
      CiarState.generating => (
        t('Writing the CIAR'),
        t(
          'Lit is composing the formal report from your Post-Incident Report. '
          'Usually under a minute.',
        ),
      ),
      CiarState.failed when noAiKey => (
        t('No CIAR for this incident'),
        t(
          'This server isn’t set up to write one. The reports and the audit '
          'log are on record, and the PDF has them.',
        ),
      ),
      CiarState.failed => (
        t('The CIAR couldn’t be generated'),
        t(
          'Your Post-Incident Report is saved. Tell your Admin and quote the '
          'reference above.',
        ),
      ),
      CiarState.ready => (
        t('CIAR attached'),
        t(
          'Locked {value}. Every agency on this incident can read it. It is never edited — corrections go on record.',
          {'value': lockedAt ?? ''},
        ),
      ),
    };
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: stopped ? pal.statusTint(pal.live) : pal.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(
            color: stopped
                ? pal.statusMark(pal.live)
                : state == CiarState.ready
                ? pal.lineStrong
                : pal.line,
          ),
        ),
        child: Row(
          children: [
            switch (state) {
              CiarState.generating => const LitWriting(),
              CiarState.waiting => const IconPlate(AppIcons.schedule),
              CiarState.failed when noAiKey => const IconPlate(
                AppIcons.description,
              ),
              CiarState.failed => IconPlate(AppIcons.error, tint: pal.live),
              CiarState.ready => IconPlate(AppIcons.description, tint: pal.ok),
            },
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Eyebrow(ciarName(reference), color: pal.label),
                  const SizedBox(height: 2),
                  Text(title, style: context.type.listTitle),
                  const SizedBox(height: 2),
                  Text(
                    body,
                    style: context.type.detail.copyWith(color: pal.textSoft),
                  ),
                ],
              ),
            ),
            if (state == CiarState.ready && onView != null) ...[
              const SizedBox(width: 8),
              // Figma's Text button: 12 px either side.
              TextLink(t('View'), padding: 12, onTap: onView!),
            ],
          ],
        ),
      ),
    );
  }
}

/// "CIAR · IR-2026-00142"; "CIAR" while its reference is not known.
String ciarName(String? reference) => reference == null
    ? t('CIAR')
    : t('CIAR · {reference}', {'reference': reference});

/// The fill colour a water level is drawn in: none at 0 %, amber while low
/// (5–25 %), water blue above.
Color _waterFill(AppPalette pal, int pct) =>
    WaterLevel.low(pct) ? pal.statusMark(pal.warn) : pal.water;

/// The level's header: what is measured, and the percentage — red "0 % — not
/// usable" when it is empty.
class _WaterHeader extends StatelessWidget {
  const _WaterHeader({required this.label, required this.pct});

  final String label;
  final int pct;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final empty = !WaterLevel.usable(pct);
    return Row(
      children: [
        Expanded(
          child: Text(
            t(label),
            style: context.type.label.copyWith(color: pal.textSoft),
          ),
        ),
        Text(
          empty ? t('0% · not usable') : '$pct%',
          style: context.type.rowValue.copyWith(
            color: empty ? pal.live : pal.onBackground,
          ),
        ),
      ],
    );
  }
}

/// A water source's level, for reading (04 · Water level, Style=Bar; PRD v13
/// §4.9.6): 0 % is not usable, 5–25 % low, 30–100 % in water blue.
class WaterLevelBar extends StatelessWidget {
  const WaterLevelBar({
    super.key,
    required this.pct,
    this.label = 'Water level',
  }) : assert(pct >= 0 && pct <= 100);

  final int pct;
  final String label;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Semantics(
      label: t(label),
      value: WaterLevel.usable(pct)
          ? t('{pct} percent', {'pct': pct})
          : t('0 percent, not usable'),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _WaterHeader(label: label, pct: pct),
          const SizedBox(height: 6),
          Container(
            height: 8,
            decoration: BoxDecoration(
              color: pal.background,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: pal.lineStrong),
            ),
            clipBehavior: Clip.antiAlias,
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: pct / 100,
              child: pct == 0
                  ? null
                  : DecoratedBox(
                      decoration: BoxDecoration(
                        color: _waterFill(pal, pct),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The level for updating (04 · Water level, Style=Slider): the thumb snaps
/// to 5 % steps; the steps and the rule are spelt out underneath.
class WaterLevelSlider extends StatelessWidget {
  const WaterLevelSlider({
    super.key,
    required this.pct,
    required this.onChanged,
    this.label = 'Water level',
    this.rule = true,
  }) : assert(pct >= 0 && pct <= 100);

  final int pct;

  /// Null draws it read-only.
  final ValueChanged<int>? onChanged;
  final String label;

  /// The rule under the steps. A sheet with two sliders says it once.
  final bool rule;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final steps = context.type.caption.copyWith(color: pal.label);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: _WaterHeader(label: label, pct: pct),
        ),
        const SizedBox(height: 10),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 10,
            trackShape: _WaterTrack(
              inset: pal.background,
              edge: pal.lineStrong,
              fill: _waterFill(pal, pct),
            ),
            thumbShape: const RoundSliderThumbShape(
              enabledThumbRadius: 13,
              disabledThumbRadius: 13,
              elevation: 0,
              pressedElevation: 0,
            ),
            thumbColor: pal.onBackground,
            disabledThumbColor: pal.muted,
            overlayColor: pal.accent.withValues(alpha: 0.16),
            tickMarkShape: SliderTickMarkShape.noTickMark,
            showValueIndicator: ShowValueIndicator.never,
            padding: EdgeInsets.zero,
          ),
          child: SizedBox(
            height: 44,
            child: Slider(
              value: pct.toDouble(),
              min: 0,
              max: 100,
              divisions: 100 ~/ WaterLevel.step,
              label: '$pct%',
              semanticFormatterCallback: (v) {
                final p = WaterLevel.snap(v);
                return p == 0
                    ? t('0 percent, not usable')
                    : t('{p} percent', {'p': p});
              },
              onChanged: onChanged == null
                  ? null
                  : (v) {
                      final p = WaterLevel.snap(v);
                      if (p != pct) HapticFeedback.selectionClick();
                      onChanged!(p);
                    },
            ),
          ),
        ),
        const SizedBox(height: 10),
        ExcludeSemantics(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final s in const ['0%', '25%', '50%', '75%', '100%'])
                Text(s, style: steps),
            ],
          ),
        ),
        if (rule) ...[
          const SizedBox(height: 10),
          Text(
            t('Moves in 5% steps. 0% marks the source as not usable.'),
            style: steps,
          ),
        ],
      ],
    );
  }
}

/// The slider's track: the inset ground with the control edge, filled from
/// the left in the level's colour.
class _WaterTrack extends SliderTrackShape with BaseSliderTrackShape {
  const _WaterTrack({
    required this.inset,
    required this.edge,
    required this.fill,
  });

  final Color inset;
  final Color edge;
  final Color fill;

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
  }) {
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    final r = RRect.fromRectAndRadius(rect, const Radius.circular(6));
    final canvas = context.canvas;
    canvas.drawRRect(r, Paint()..color = inset);
    final filled = Rect.fromLTRB(
      rect.left,
      rect.top,
      thumbCenter.dx,
      rect.bottom,
    );
    if (filled.width > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(filled, const Radius.circular(6)),
        Paint()..color = fill,
      );
    }
    canvas.drawRRect(
      r,
      Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }
}

/// The urgency chips every request but escalation asks for.
class _UrgencyChips extends StatelessWidget {
  const _UrgencyChips({required this.value, required this.onChanged});

  final Urgency? value;
  final ValueChanged<Urgency>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t('Urgency'),
          style: context.type.label.copyWith(color: context.pal.textSoft),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final u in Urgency.values)
              PickChip(
                label: t(u.label),
                selected: value == u,
                onTap: onChanged == null ? () {} : () => onChanged!(u),
              ),
          ],
        ),
      ],
    );
  }
}

/// The on-scene request sheets (04 · Request sheet; PRD v13 §4.5.3, §4.7):
/// Need water (amount, urgency), Need equipment (what, urgency), Need backup
/// (agency, urgency), Alarm escalation (proposed level). On mobile every
/// request goes to the sender's own Admin; the Admins forward it on the web.
///
/// [onSend] owns the request: the sheet shows Sending while its future runs,
/// closes with the request when it completes, and keeps everything typed and
/// says what went wrong when it throws.
class RequestSheet extends StatefulWidget {
  const RequestSheet({
    super.key,
    required this.type,
    required this.eyebrow,
    required this.recipient,
    required this.onSend,
    this.currentLevel = '1st Alarm',
    this.describeError,
  });

  final FieldRequestType type;

  /// "Area 1.2 — on scene · Structural".
  final String eyebrow;

  /// "Goes to your Admin — Pasay Fire Volunteers · Area 1.2 attached".
  final String recipient;

  /// The level an escalation starts above.
  final String currentLevel;
  final Future<void> Function(FieldRequest request) onSend;

  /// What to say when [onSend] throws, as the server put it; null says to
  /// check the connection.
  final String? Function(Object error)? describeError;

  @override
  State<RequestSheet> createState() => _RequestSheetState();
}

class _RequestSheetState extends State<RequestSheet> {
  final _text = TextEditingController();
  Urgency? _urgency;
  BackupAgency? _agency;
  String? _level;
  bool _tried = false;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String? get _missing => switch (widget.type) {
    FieldRequestType.water when _text.text.trim().isEmpty => t(
      'Enter an estimate, like 2,000 litres.',
    ),
    FieldRequestType.equipment when _text.text.trim().isEmpty => t(
      'Say what you need, like a 10 m ladder.',
    ),
    FieldRequestType.backup when _agency == null => t(
      'Pick the agency to ask.',
    ),
    FieldRequestType.escalation when _level == null => t('Pick a level.'),
    FieldRequestType.water ||
    FieldRequestType.equipment ||
    FieldRequestType.backup when _urgency == null => t(
      'Pick how urgent it is.',
    ),
    _ => null,
  };

  FieldRequest _request() => switch (widget.type) {
    FieldRequestType.water => FieldRequest.water(
      amount: _text.text.trim(),
      urgency: _urgency!,
    ),
    FieldRequestType.equipment => FieldRequest.equipment(
      equipment: _text.text.trim(),
      urgency: _urgency!,
    ),
    FieldRequestType.backup => FieldRequest.backup(
      agency: _agency!,
      urgency: _urgency!,
    ),
    FieldRequestType.escalation => FieldRequest.escalation(level: _level!),
  };

  Future<void> _send() async {
    setState(() {
      _tried = true;
      _error = null;
    });
    if (_missing != null || _sending) return;
    final request = _request();
    setState(() => _sending = true);
    try {
      await widget.onSend(request);
      if (mounted) Navigator.of(context).pop(request);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error =
            widget.describeError?.call(e) ??
            t(
              'Your request was not sent. Check your connection and send '
              'it again.',
            );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final missing = _tried ? _missing : null;
    final (String title, String body, String send) = switch (widget.type) {
      FieldRequestType.water => (
        t('Need water'),
        t(
          'Your Admin sees this at once and can ask other organizations for '
          'water.',
        ),
        t('Send request'),
      ),
      FieldRequestType.equipment => (
        t('Need equipment'),
        t('Say exactly what you need. Your Admin passes it on.'),
        t('Send request'),
      ),
      FieldRequestType.backup => (
        t('Need backup'),
        t('Pick the agency. Your Admin asks that agency’s Admins.'),
        t('Send request'),
      ),
      FieldRequestType.escalation => (
        t('Request alarm escalation'),
        t('Your Admin sends this to the BFP. Only BFP sets the alarm level.'),
        t('Send escalation request'),
      ),
    };
    final editable = !_sending;
    final above = kAlarmLevels.indexOf(widget.currentLevel);

    return _PassSixSheet(
      children: [
        SheetTitles(
          eyebrow: widget.eyebrow,
          title: title,
          body: body,
          compact: true,
        ),
        const SizedBox(height: 16),
        switch (widget.type) {
          FieldRequestType.water => _field(
            label: t('Estimated amount'),
            helper: t('Rough is fine — gallons or litres.'),
            hint: t('e.g. 2,000 litres'),
            multiline: false,
            editable: editable,
          ),
          FieldRequestType.equipment => _field(
            label: t('What do you need?'),
            helper: t('Free text for now. A picker may replace it later.'),
            hint: t('e.g. Extension ladder, 10 m. Two SCBA sets.'),
            multiline: true,
            editable: editable,
          ),
          FieldRequestType.backup => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                t('Which agency?'),
                style: context.type.label.copyWith(color: pal.textSoft),
              ),
              const SizedBox(height: 8),
              for (final (i, a) in BackupAgency.values.indexed) ...[
                if (i > 0) const SizedBox(height: 8),
                ChoiceRow(
                  title: t(a.label),
                  meta: t(a.recipients),
                  leading: AgencyPlate(agency: a.agency),
                  selected: _agency == a,
                  onTap: editable ? () => setState(() => _agency = a) : null,
                ),
              ],
            ],
          ),
          FieldRequestType.escalation => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      t('Propose a level'),
                      style: context.type.label.copyWith(color: pal.textSoft),
                    ),
                  ),
                  Text(
                    t('Now: {currentLevel}', {
                      'currentLevel': widget.currentLevel,
                    }),
                    style: context.type.detail.copyWith(color: pal.label),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final l in kAlarmLevels.skip(above + 1))
                    PickChip(
                      label: l,
                      selected: _level == l,
                      onTap: editable
                          ? () => setState(() => _level = l)
                          : () {},
                    ),
                ],
              ),
            ],
          ),
        },
        if (widget.type != FieldRequestType.escalation) ...[
          const SizedBox(height: 14),
          _UrgencyChips(
            value: _urgency,
            onChanged: editable ? (u) => setState(() => _urgency = u) : null,
          ),
        ],
        if (missing != null) ...[
          const SizedBox(height: 8),
          FieldNote(missing, wrong: true),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Icon(AppIcons.send, size: 16, color: pal.onBackground),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.recipient,
                style: context.type.detail.copyWith(color: pal.label),
              ),
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 16),
          InlineAlert(body: _error!, tone: AlertTone.danger),
        ],
        const SizedBox(height: 16),
        AppButton(
          send,
          run: true,
          busy: _sending,
          busyLabel: t('Sending…'),
          onPressed: _send,
        ),
        const SizedBox(height: 10),
        AppButton.secondary(
          t('Cancel'),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ],
    );
  }

  Widget _field({
    required String label,
    required String helper,
    required String hint,
    required bool multiline,
    required bool editable,
  }) {
    final pal = context.pal;
    return LabeledField(
      label: label,
      builder: (focus) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            inputFormatters: const [NoEmojiFormatter()],
            controller: _text,
            focusNode: focus,
            enabled: editable,
            minLines: multiline ? 4 : 1,
            maxLines: multiline ? 8 : 1,
            textInputAction: multiline
                ? TextInputAction.newline
                : TextInputAction.done,
            style: context.type.input,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: hint),
          ),
          const SizedBox(height: 8),
          Text(helper, style: context.type.detail.copyWith(color: pal.label)),
        ],
      ),
    );
  }
}

/// Opens [RequestSheet] over the scrim; completes with the request once
/// [onSend] has, or null when the sheet is put away.
Future<FieldRequest?> showRequestSheet(
  BuildContext context, {
  required FieldRequestType type,
  required String eyebrow,
  required String recipient,
  required Future<void> Function(FieldRequest request) onSend,
  String currentLevel = '1st Alarm',
  String? Function(Object error)? describeError,
}) => showFrameSheet<FieldRequest>(
  context,
  builder: (_) => RequestSheet(
    type: type,
    eyebrow: eyebrow,
    recipient: recipient,
    onSend: onSend,
    currentLevel: currentLevel,
    describeError: describeError,
  ),
);

String _sourceName(WaterSource s) => s.name ?? s.code ?? s.kind.noun;

/// The water sources to pick from, nearest first, each with its kind and how
/// far it is from the [fire] (null leaves that out); or that there is none.
List<Widget> waterSourceChoices(
  BuildContext context, {
  required List<WaterSource> sources,
  required LatLng? fire,
  required ValueChanged<WaterSource> onPick,
}) {
  if (sources.isEmpty) {
    return [
      InlineAlert(
        icon: AppIcons.info,
        title: t('No water source mapped near this fire'),
        body: t('Only sources on the map within 1 km of the fire are listed.'),
      ),
    ];
  }
  return [
    for (final (i, s) in sources.indexed) ...[
      if (i > 0) const SizedBox(height: 8),
      ChoiceRow(
        key: ValueKey('water-source-${s.id}'),
        title: _sourceName(s),
        meta: fire == null
            ? s.kind.noun
            : t('{kind} · {distance} from the fire', {
                'kind': s.kind.noun,
                'distance': formatDistance(metresBetween(fire, s.point)),
              }),
        leading: IconPlate(s.kind.marker.glyph, tint: context.pal.water),
        selected: false,
        onTap: () => onPick(s),
      ),
    ],
  ];
}

/// "Used a hydrant?" (Figma RES-18; backend v1.12.56): which water source the
/// unit drew from, then how much is left in 5 % steps, for the CIAR's water
/// record. One sheet, two steps: the sources near the fire, nearest first,
/// then the level, laid out as "How is this hydrant?" (COO-19c).
///
/// [onSave] owns the reading: the sheet shows Saving while it runs, closes
/// with the source when it completes, and keeps the level and says what went
/// wrong when it throws.
class WaterReadingSheet extends StatefulWidget {
  const WaterReadingSheet({
    super.key,
    required this.sources,
    required this.fire,
    required this.onSave,
    this.describeError,
  });

  /// The sources to offer, nearest first.
  final List<WaterSource> sources;

  /// Where the fire is, for "120 m from the fire"; null leaves it out.
  final LatLng? fire;
  final Future<void> Function(WaterSource source, int pct, String? note) onSave;
  final String? Function(Object error)? describeError;

  @override
  State<WaterReadingSheet> createState() => _WaterReadingSheetState();
}

class _WaterReadingSheetState extends State<WaterReadingSheet> {
  final _note = TextEditingController();
  WaterSource? _source;
  int _pct = 50;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // One source near the fire: straight to its level.
    if (widget.sources.length == 1) _source = widget.sources.single;
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final source = _source;
    if (source == null || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final note = _note.text.trim();
    try {
      await widget.onSave(source, _pct, note.isEmpty ? null : note);
      if (mounted) Navigator.of(context).pop(source);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error =
            widget.describeError?.call(e) ??
            t('The level was not saved. Check your connection and try again.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final source = _source;
    if (source == null) {
      return _PassSixSheet(
        children: [
          SheetTitles(
            compact: true,
            eyebrow: t('Water for the CIAR'),
            title: t('Used a hydrant?'),
            body: t('Pick the water source you drew from.'),
          ),
          const SizedBox(height: 16),
          ...waterSourceChoices(
            context,
            sources: widget.sources,
            fire: widget.fire,
            onPick: (s) => setState(() => _source = s),
          ),
          const SizedBox(height: 16),
          AppButton.secondary(
            t('Cancel'),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      );
    }
    final editable = !_saving;
    return _PassSixSheet(
      children: [
        SheetTitles(
          compact: true,
          eyebrow: {?source.code, _sourceName(source)}.join(' · '),
          title: t('How much water is left?'),
          body: t(
            'Set what was left after you drew from it. It goes into the CIAR.',
          ),
        ),
        const SizedBox(height: 16),
        WaterLevelSlider(
          pct: _pct,
          onChanged: editable ? (v) => setState(() => _pct = v) : null,
        ),
        const SizedBox(height: 16),
        LabeledField(
          label: t('What you saw (optional)'),
          builder: (focus) => TextField(
            inputFormatters: const [NoEmojiFormatter()],
            controller: _note,
            focusNode: focus,
            enabled: editable,
            maxLength: 300,
            minLines: 1,
            maxLines: 3,
            style: context.type.input,
            decoration: InputDecoration(
              hintText: t('e.g. Pressure dropped after 20 minutes'),
              counterText: '',
            ),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 16),
          InlineAlert(body: _error!, tone: AlertTone.danger),
        ],
        const SizedBox(height: 16),
        AppButton(
          t('Save'),
          key: const ValueKey('water-level-save'),
          run: true,
          busy: _saving,
          busyLabel: t('Saving…'),
          onPressed: _save,
        ),
        const SizedBox(height: 10),
        AppButton.secondary(
          widget.sources.length > 1 ? t('Back') : t('Cancel'),
          onPressed: !editable
              ? null
              : widget.sources.length > 1
              ? () => setState(() {
                  _source = null;
                  _error = null;
                })
              : () => Navigator.of(context).maybePop(),
        ),
      ],
    );
  }
}

/// Opens [WaterReadingSheet] over the scrim; completes with the source once
/// [onSave] has, or null when the sheet is put away.
Future<WaterSource?> showWaterReadingSheet(
  BuildContext context, {
  required List<WaterSource> sources,
  required LatLng? fire,
  required Future<void> Function(WaterSource source, int pct, String? note)
  onSave,
  String? Function(Object error)? describeError,
}) => showFrameSheet<WaterSource>(
  context,
  builder: (_) => WaterReadingSheet(
    sources: sources,
    fire: fire,
    onSave: onSave,
    describeError: describeError,
  ),
);

/// The mandatory fire classification on arrival (04 · Fire type sheet; PRD
/// v13 §4.5.3): the type first, then the subtype for Structural, Electrical
/// and Vehicular; Rubbish, Grass and Chemical confirm directly. Pops with the
/// [FireClassification] picked — sending it is the caller's.
class FireTypeSheet extends StatefulWidget {
  const FireTypeSheet({super.key, required this.areaLabel, this.arrivedAt});

  /// "Area 1.2".
  final String areaLabel;

  /// "9:49 PM".
  final String? arrivedAt;

  @override
  State<FireTypeSheet> createState() => _FireTypeSheetState();
}

/// Each fire type's glyph (Figma R08b / C18, and the fire type row).
const Map<FireType, IconData> kFireTypeGlyphs = {
  FireType.structural: AppIcons.apartment,
  FireType.electrical: AppIcons.localFireDepartment,
  FireType.vehicular: AppIcons.fireTruck,
  FireType.rubbish: AppIcons.delete,
  FireType.grass: AppIcons.waves,
  FireType.chemical: AppIcons.warning,
};

class _FireTypeSheetState extends State<FireTypeSheet> {
  FireType? _type;
  String? _subtype;
  bool _subtypeStep = false;

  void _continue() {
    final type = _type;
    if (type == null) return;
    if (type.hasSubtypes && !_subtypeStep) {
      setState(() => _subtypeStep = true);
      return;
    }
    if (type.hasSubtypes && _subtype == null) return;
    Navigator.of(context).pop(FireClassification(type, _subtype));
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final type = _type;
    if (_subtypeStep && type != null) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _subtypeStep = false);
        },
        child: _PassSixSheet(
          children: [
            SheetTitles(
              compact: true,
              gap: 14,
              eyebrow: t('{areaLabel} — {label} · step 2 of 2', {
                'areaLabel': widget.areaLabel,
                'label': t(type.label),
              }),
              title: t('{label} — which kind?', {'label': t(type.label)}),
              body: t(
                'Pick the closest match. The Captain can correct it in '
                'the post-incident report.',
              ),
            ),
            const SizedBox(height: 14),
            for (final (i, s) in type.subtypes.indexed) ...[
              if (i > 0) const SizedBox(height: 8),
              ChoiceRow(
                title: t(s),
                selected: _subtype == s,
                onTap: () => setState(() => _subtype = s),
              ),
            ],
            const SizedBox(height: 14),
            AppButton(
              _subtype == null
                  ? t('Pick one to confirm')
                  : t('Confirm {label} — {_subtype}', {
                      'label': t(type.label),
                      '_subtype': t(_subtype!),
                    }),
              run: true,
              onPressed: _subtype == null ? null : _continue,
            ),
          ],
        ),
      );
    }

    final arrived = widget.arrivedAt == null
        ? ''
        : t(' — arrived {arrivedAt}', {'arrivedAt': widget.arrivedAt});
    return _PassSixSheet(
      children: [
        SheetTitles(
          compact: true,
          gap: 14,
          eyebrow: t('{areaLabel}{arrived} · required', {
            'areaLabel': widget.areaLabel,
            'arrived': arrived,
          }),
          title: t('What’s burning?'),
          body: t(
            'Pick the fire type. Requests for water, equipment, backup '
            'and escalation unlock once it is set.',
          ),
        ),
        const SizedBox(height: 14),
        for (final (i, type) in FireType.values.indexed) ...[
          if (i > 0) const SizedBox(height: 8),
          ChoiceRow(
            title: t(type.label),
            meta: type.hasSubtypes ? type.subtypes.map(t).join(' · ') : null,
            icon: kFireTypeGlyphs[type],
            tint: pal.accent,
            selected: _type == type,
            onTap: () => setState(() {
              if (_type != type) _subtype = null;
              _type = type;
            }),
          ),
        ],
        const SizedBox(height: 14),
        AppButton(
          type == null || type.hasSubtypes
              ? t('Continue')
              : t('Confirm {label}', {'label': t(type.label)}),
          run: true,
          onPressed: type == null ? null : _continue,
        ),
      ],
    );
  }
}

/// Opens [FireTypeSheet]; completes with the classification, or null when the
/// sheet is put away without one.
Future<FireClassification?> showFireTypeSheet(
  BuildContext context, {
  required String areaLabel,
  String? arrivedAt,
}) => showFrameSheet<FireClassification>(
  context,
  builder: (_) => FireTypeSheet(areaLabel: areaLabel, arrivedAt: arrivedAt),
);

/// What a fire team found on reaching the fire (Figma RES-08).
enum ArrivalChoice { fire, noFire }

/// RES-08 — "Is there a fire?", the Arrival sheet. Arrived starts on-scene
/// work and asks what is burning; declined closes the incident as no
/// emergency, with a short decline report. Pops with the [ArrivalChoice].
class ArrivalSheet extends StatelessWidget {
  const ArrivalSheet({super.key, required this.eyebrow});

  /// "Near F. Victor Street — about 30 m away".
  final String eyebrow;

  @override
  Widget build(BuildContext context) => _PassSixSheet(
    children: [
      SheetTitles(
        eyebrow: eyebrow,
        title: t('Is there a fire?'),
        body: t(
          'Arrived starts on-scene work and asks what is burning. Declined '
          'closes the incident as no emergency, with a short decline report '
          'and no post-incident report.',
        ),
      ),
      const SizedBox(height: 16),
      AppButton(
        t('Arrived — there is a fire'),
        run: true,
        onPressed: () => Navigator.of(context).pop(ArrivalChoice.fire),
      ),
      const SizedBox(height: 10),
      AppButton.secondary(
        t('Declined — no fire found'),
        onPressed: () => Navigator.of(context).pop(ArrivalChoice.noFire),
      ),
    ],
  );
}

/// Opens [ArrivalSheet]; null when it is put away unanswered.
Future<ArrivalChoice?> showArrivalSheet(
  BuildContext context, {
  required String eyebrow,
}) => showFrameSheet<ArrivalChoice>(
  context,
  builder: (_) => ArrivalSheet(eyebrow: eyebrow),
);

/// RES-16 — Close as declined? The decline cannot be undone, so the yes is
/// the red button (Confirm sheet, destructive) and Go back is always there.
class DeclineConfirmSheet extends StatelessWidget {
  const DeclineConfirmSheet({super.key, required this.where});

  /// "Near F. Victor Street".
  final String where;

  @override
  Widget build(BuildContext context) => _PassSixSheet(
    children: [
      SheetTitles(
        eyebrow: t('{where} — can’t be undone', {'where': where}),
        eyebrowColour: context.pal.live,
        title: t('Close {where} as declined?', {'where': where}),
        body: t(
          'Every organisation sees it end as Declined. Units stand down and '
          'stop sharing their location. Residents who reported are told no '
          'emergency was found.',
        ),
      ),
      const SizedBox(height: 16),
      AppButton.danger(
        t('Yes, close as declined'),
        run: true,
        onPressed: () => Navigator.of(context).pop(true),
      ),
      const SizedBox(height: 10),
      AppButton.secondary(
        t('Go back'),
        onPressed: () => Navigator.of(context).pop(false),
      ),
    ],
  );
}

/// Opens [DeclineConfirmSheet]; true only for the yes.
Future<bool?> showDeclineConfirm(
  BuildContext context, {
  required String where,
}) => showFrameSheet<bool>(
  context,
  builder: (_) => DeclineConfirmSheet(where: where),
);
