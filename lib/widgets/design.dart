import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../alerts/touch.dart';
import '../theme.dart';
import 'app_icon.dart';
import 'app_icons.dart';
import 'motion.dart';
import 'row_origin.dart';
import 'spinner.dart';
import 'whole_words.dart';
import '../i18n/i18n.dart';

export 'app_icon.dart';
export 'motion.dart';
export 'scroll_fade.dart';
export 'spinner.dart';

/// The handful of shapes the "General User App v2" hand-off repeats on every
/// screen. Building them once is what keeps forty-odd screens looking like one
/// app — and it is the only way the screens the design does *not* cover (the
/// Sub-Admin console, BFP, the responder flow) can be aligned to it without
/// guessing.

/// Design asset paths, so a rename is a one-line change rather than a hunt.
class Art {
  Art._();

  static const String _d = 'assets/design';
  static const String mark = '$_d/mark.png';

  /// The v2 lock-up: wordmark with the signal bars and pin, on a square
  /// canvas. Still used by [AppLogo].
  static const String wordmark = '$_d/wordmark.png';

  /// The flame-and-pin mark from the Figma archive's LOGO section (01 —
  /// Existing Design Archive), 410×576: four times its 100×140 on the splash.
  static const String logoMark = '$_d/logo-mark.png';

  /// The "REPLIT" wordmark from the same section, white for the dark ground
  /// ("REPLIT WORD (FOR DARK MODE)", 700×125).
  static const String wordmarkOnDark = '$_d/wordmark-on-dark.png';

  /// The same wordmark in black, for the light ground ("REPLIT WORD (FOR
  /// LIGHT MODE)", 700×127).
  static const String wordmarkOnLight = '$_d/wordmark-on-light.png';
  static const String avatar = '$_d/avatar.png';
}

/// The 10px uppercase section label used above every group in the design.
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color, this.textAlign});

  final String text;
  final Color? color;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    textAlign: textAlign,
    style: context.type.eyebrow.copyWith(color: color ?? context.pal.faint),
  );
}

/// The persistent label over a text field (04 · Text field, pass 4):
/// Type/Label, sentence case, 8 px above the field — never a placeholder
/// standing in for a label. It turns coral while its field has focus, so you
/// can see where you are typing.
class LabeledField extends StatefulWidget {
  const LabeledField({super.key, required this.label, required this.builder});

  final String label;

  /// Builds the field; pass the [FocusNode] to it.
  final Widget Function(FocusNode focus) builder;

  @override
  State<LabeledField> createState() => _LabeledFieldState();
}

class _LabeledFieldState extends State<LabeledField> {
  late final FocusNode _focus = FocusNode()..addListener(() => setState(() {}));

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        widget.label,
        style: context.type.label.copyWith(
          color: _focus.hasFocus ? context.pal.accentInk : context.pal.textSoft,
        ),
      ),
      const SizedBox(height: 8),
      widget.builder(_focus),
    ],
  );
}

/// The line under a field (Text field, Show helper and State=Error): what it
/// is for, or what to fix, in red with its icon.
class FieldNote extends StatelessWidget {
  const FieldNote(this.text, {super.key, this.wrong = false});

  final String text;
  final bool wrong;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    if (!wrong) {
      return Text(text, style: context.type.detail.copyWith(color: pal.label));
    }
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: ExcludeSemantics(
              child: Icon(AppIcons.warning, size: 14, color: pal.live),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: context.type.detail.copyWith(color: pal.live),
            ),
          ),
        ],
      ),
    );
  }
}

/// What stays on the page for as long as it holds, on the alert red's tint:
/// "You're offline" on the map (QA G-12, v1.12.44), and a report that waits
/// for a sign-in ([SavedReportNote], v2.0.16).
class StandingNote extends StatelessWidget {
  const StandingNote(this.text, {super.key, required this.icon});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: pal.statusTint(pal.live),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: pal.statusMark(pal.live).withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: pal.live),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: context.type.caption.copyWith(color: pal.label),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The plate a map card leads with: where a resident is, a team, a unit
/// (Map place card, pass 5). One treatment for every role, on
/// color/brand/primary-solid: on dark the solid #B56648 with a white glyph
/// (4.23:1), on light the coral with the dark ink (color/icon/primary).
class CoralPlate extends StatelessWidget {
  const CoralPlate(this.icon, {super.key, this.size = 40, this.radius = 8});

  final IconData icon;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: context.pal.primarySolid,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: AppIcon(icon, size: 20, color: context.pal.onBackground),
    );
  }
}

/// A non-interactive status pill (04 · Status badge): the word carries the
/// meaning; the tint and the dot reinforce it (WCAG 1.4.1). Label small in
/// the tone, on the tone's tint, after a dot in its mark.
class StatusBadge extends StatelessWidget {
  const StatusBadge(
    this.label, {
    super.key,
    required this.tone,
    this.dot = true,
  });

  final String label;
  final Color tone;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    // Tone=Accent (Figma CIT-10's "Nearby alert"): color/action/selected and
    // a brand dot on both grounds, under the text/accent word.
    final accent = tone == pal.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: accent ? pal.selectedFill : pal.statusTint(tone),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: accent ? AppColors.gradientStart : pal.statusMark(tone),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.type.labelSm.copyWith(color: tone),
            ),
          ),
        ],
      ),
    );
  }
}

/// The on/off switch (Figma Switch 381:191): a 46 x 28 track with a 22 px
/// knob, in a 52 x 44 target. On, the track is brand coral in both themes
/// and the knob takes the ground colour; off, the track is the card with the
/// 3 : 1 control edge and a text/tertiary knob.
class AppSwitch extends StatelessWidget {
  const AppSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
  });

  final bool value;

  /// Null while it cannot be changed (saving); drawn at the disabled opacity.
  final ValueChanged<bool>? onChanged;

  /// What it switches, for a screen reader when the row does not say it.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final onChanged = this.onChanged;
    final motion = Motion.of(context).state;
    return Semantics(
      toggled: value,
      enabled: onChanged != null,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: Touch.ticks(onChanged == null ? null : () => onChanged(!value)),
        child: Opacity(
          opacity: onChanged == null ? AppColors.disabledOpacity : 1,
          child: SizedBox(
            width: 52,
            height: 44,
            child: Center(
              child: AnimatedContainer(
                duration: motion,
                curve: Motion.standard,
                width: 46,
                height: 28,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: value ? AppColors.gradientStart : pal.glass,
                  borderRadius: BorderRadius.circular(14),
                  border: value ? null : Border.all(color: pal.lineStrong),
                ),
                child: AnimatedAlign(
                  duration: motion,
                  curve: Motion.standard,
                  alignment: value
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: value ? pal.background : pal.label,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One choice in a settings picker (Figma Setting option 1166:3716): Language
/// English / Tagalog, Theme System / Light / Dark. color/surface/subtle,
/// at least 56 px tall, the whole row the target, a 24 px tick on the chosen
/// one; an optional meta line under the title.
class SettingOption extends StatelessWidget {
  const SettingOption({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.meta,
  });

  final String title;
  final String? meta;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final shape = BorderRadius.circular(AppRadius.card);
    final meta = this.meta;
    final onTap = selected ? this.onTap : Touch.ticks(this.onTap);
    return Semantics(
      button: true,
      checked: selected,
      inMutuallyExclusiveGroup: true,
      label: meta == null ? title : '$title. $meta',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: Colors.transparent,
        borderRadius: shape,
        child: InkWell(
          onTap: onTap,
          borderRadius: shape,
          highlightColor: pal.pressed,
          splashColor: pal.pressed,
          child: Ink(
            decoration: BoxDecoration(
              color: pal.surfaceSubtle,
              borderRadius: shape,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(title, style: context.type.listTitle),
                          if (meta != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              meta,
                              style: context.type.caption.copyWith(
                                color: pal.textSoft,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (selected) ...[
                      const SizedBox(width: 12),
                      AppIcon(
                        AppIcons.check,
                        size: 24,
                        color: pal.onBackground,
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

/// A text button (04 · Text button): Type/Label in the accent, sentence case
/// — a question or an instruction is not a name — over a 44 px target.
/// "Coming soon", beside an option that is shown but not open yet: mobile
/// numbers while SMS is being settled (models/phone_numbers.dart).
class ComingSoon extends StatelessWidget {
  const ComingSoon({super.key});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: context.pal.lineStrong),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: Text(
        t('Coming soon'),
        style: context.type.caption.copyWith(
          color: context.pal.muted,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

class TextLink extends StatelessWidget {
  const TextLink(
    this.label, {
    super.key,
    required this.onTap,
    this.color,
    this.icon,
    this.padding = 4,
  });

  final String label;
  final VoidCallback onTap;

  /// Defaults to the accent.
  final Color? color;

  /// Figma Text button's optional trailing icon (16 px, 6 px after the
  /// label): "Register here" opening the browser.
  final IconData? icon;

  /// Space either side of the label, inside the 44 px target. Figma's Text
  /// button has 12; rows that are tight on width keep 4.
  final double padding;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.control),
        highlightColor: context.pal.pressed,
        splashColor: context.pal.pressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: padding),
            child: Align(
              widthFactor: 1,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: context.type.label.copyWith(
                        color: color ?? context.pal.accentInk,
                      ),
                    ),
                  ),
                  if (icon != null) ...[
                    const SizedBox(width: 6),
                    AppIcon(
                      icon,
                      size: 16,
                      color: color ?? context.pal.accentInk,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A translucent card with a hairline edge — the design's only container.
///
/// The edge is drawn as a border rather than the CSS `inset box-shadow`,
/// because Flutter has no inset shadow; at 1px the two are indistinguishable
/// and a real border insets the child correctly.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = AppRadius.panel,
    this.color,
    this.border,
    this.gradient,
    this.onTap,
  });

  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final Color? color;

  /// Tint the edge to make a card read as live (coral/red) or settled (green).
  /// The design tints the hairline, never the whole card.
  final Color? border;
  final Gradient? gradient;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    final content = DecoratedBox(
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? context.pal.glass) : null,
        gradient: gradient,
        borderRadius: shape,
        border: Border.all(color: border ?? context.pal.line),
      ),
      child: Padding(padding: padding, child: child),
    );

    final onTap = this.onTap;
    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      borderRadius: shape,
      child: InkWell(
        borderRadius: shape,
        onTap: () {
          RowOrigin.mark(context, radius: radius);
          onTap();
        },
        child: content,
      ),
    );
  }
}

/// Small pill for status, agency and count labels — the Status badge
/// (REPLIT (MAIN) 04, pass 4).
///
/// The word carries the meaning; the tint and the dot only reinforce it. The
/// word is shown as given, sentence case ("On route", "On a run"): uppercase
/// is for naming things, and a status is not a name. A tone change fades over
/// 200 ms, so a status that moves on is seen to move.
class Tag extends StatelessWidget {
  const Tag(
    this.text, {
    super.key,
    required this.color,
    this.dot = false,
    this.solid = false,
  });

  final String text;
  final Color color;

  /// Leading dot. The design uses it wherever the state is live.
  final bool dot;

  /// Solid fill instead of a tint — the count on a menu item.
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final ink = solid ? AppColors.accentText : color;
    return AnimatedContainer(
      duration: Motion.of(context).state,
      curve: Motion.standard,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: solid
            ? color
            : color == context.pal.accentInk
            ? context.pal.selectedFill
            : context.pal.statusTint(color),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            ExcludeSemantics(
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: solid ? ink : context.pal.statusMark(color),
                  shape: BoxShape.circle,
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              softWrap: false,
              style: context.type.tag.copyWith(color: ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// An incident's status in the PRD words (§4.5) — the Lifecycle chip.
///
/// The labels are fixed on purpose: no "Pending", "Dispatched" or
/// "Resolved". Read by a screen reader as "Status: On route". The server still
/// sends `verified` for the act PRD v13 renamed Acknowledged (pass 6: "Status
/// reads Acknowledged"); a person's identity "Verified" is a different thing
/// and keeps its word. `declined` is drawn the day the server sends it.
class LifecycleChip extends StatelessWidget {
  const LifecycleChip(this.status, {super.key});

  final String status;

  /// The PRD word for a public.area_status value. "Fire out" is the crews'
  /// own word in Tagalog too, as on the button that marks it; residents read
  /// "Patay na ang sunog" ([residentWord]).
  static String word(String status) => switch (status) {
    'reported' || '' => t('Reported'),
    'verified' || 'acknowledged' => t('Acknowledged'),
    'declined' => t('Declined'),
    'en_route' => t('On route'),
    'arrived' => t('Arrived'),
    'fire_out' => 'Fire out',
    'post_incident_report' => t('Report pending'),
    'closed' => t('Closed'),
    'rejected' => t('Rejected'),
    'merged' => t('Merged'),
    _ =>
      '${status[0].toUpperCase()}${status.substring(1).replaceAll('_', ' ')}',
  };

  @override
  Widget build(BuildContext context) {
    final label = word(status);
    return Semantics(
      label: t('Status: {status}', {'status': label}),
      excludeSemantics: true,
      child: Tag(label, color: context.pal.forStatus(status), dot: true),
    );
  }
}

/// Rounded-square icon well. Every list row in the design leads with one.
class IconWell extends StatelessWidget {
  const IconWell({
    super.key,
    required this.tint,
    required this.icon,
    this.size = 42,
    this.glyph = 20,
  });

  final Color tint;
  final IconData icon;
  final double size;
  final double glyph;

  @override
  Widget build(BuildContext context) {
    // The DAWI wells: the accent's deep 900 shade with the glyph in white
    // (AppPalette.wellFor).
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: context.pal.wellFor(tint),
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      alignment: Alignment.center,
      child: AppIcon(icon, size: glyph, color: context.pal.glyphOn(tint)),
    );
  }
}

enum _Tone { primary, secondary, danger }

/// Primary (coral gradient), secondary (glass) and destructive buttons.
///
/// All three are the same 54px control at the same label size — the COMPONENTS
/// page draws them as one component with a Type switch, so a destructive
/// button never reads as a lesser control than the primary it sits beside.
class AppButton extends StatelessWidget {
  const AppButton(
    this.label, {
    super.key,
    this.onPressed,
    this.icon,
    this.height = 54,
    this.busy = false,
    this.busyLabel,
    this.done = false,
    this.doneLabel,
    this.large = false,
    this.run = false,
    this.inset = 0,
  }) : _tone = _Tone.primary;

  const AppButton.secondary(
    this.label, {
    super.key,
    this.onPressed,
    this.icon,
    this.height = 54,
    this.busy = false,
    this.busyLabel,
    this.done = false,
    this.doneLabel,
    this.large = false,
    this.run = false,
    this.inset = 0,
  }) : _tone = _Tone.secondary;

  /// Destructive — the design uses a red-tinted glass panel, never a red fill.
  const AppButton.danger(
    this.label, {
    super.key,
    this.onPressed,
    this.icon,
    this.height = 54,
    this.busy = false,
    this.busyLabel,
    this.done = false,
    this.doneLabel,
    this.large = false,
    this.run = false,
    this.inset = 0,
  }) : _tone = _Tone.danger;

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;

  /// At work on the press: the size, the fill and the words stay, behind a
  /// [Spinner]; it takes no other press.
  final bool busy;

  /// The space at each side of a button as wide as its words: 24 in Figma. A
  /// button that fills its row keeps 8.
  final double inset;

  /// What it is doing while [busy]: "Sending…". The [label] stays when there
  /// is no better word for it.
  final String? busyLabel;

  /// It worked: the spinner turns into a check over [doneLabel], for the
  /// moment before the page moves on ([doneFor], v2.0.9). It takes no press.
  final bool done;
  final String? doneLabel;

  /// How long a [done] button is worth seeing.
  static Duration doneFor(BuildContext context) =>
      Duration(milliseconds: Motion.of(context).reduced ? 250 : 550);

  /// Type/Button large, sentence case: the onboarding tour's call to action.
  /// A welcome screen is not the place for 12px shouting.
  final bool large;

  /// The Large button (56px, Type/Button large) that run and decision
  /// screens put in their action bar: Accept, Mark arrived, Mark fire out.
  final bool run;
  final _Tone _tone;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final enabled = onPressed != null && !busy && !done;
    // Secondary is a surface with the 3 : 1 control edge; destructive a red
    // tint with a red edge, never solid (04 · Button, pass 4).
    final (
      Color ink,
      Color? fill,
      Gradient? gradient,
      Color? edge,
    ) = switch (_tone) {
      _Tone.primary => (
        AppColors.accentText,
        null,
        AppColors.accentGradient,
        null,
      ),
      _Tone.secondary => (pal.onBackground, pal.glass, null, pal.lineStrong),
      _Tone.danger => (
        pal.live,
        pal.statusTint(pal.live),
        null,
        pal.statusMark(pal.live),
      ),
    };
    final primary = _tone == _Tone.primary;
    final words = done
        ? doneLabel ?? label
        : busy
        ? busyLabel ?? label
        : label;

    // The overhaul draws every button at the control radius and flat: glow is
    // reserved for the splash mark and the SOS disc (§2.7), so the v2 coral
    // drop shadow is gone.
    final shape = BorderRadius.circular(AppRadius.control);
    return Pressable(
      enabled: enabled,
      child: Opacity(
        // Disabled is the same button at 38 %, its coral kept (Figma Button,
        // State=Disabled); a busy one is not disabled, it is at work.
        opacity: enabled || busy || done ? 1 : AppColors.disabledOpacity,
        child: Material(
          color: Colors.transparent,
          borderRadius: shape,
          child: InkWell(
            borderRadius: shape,
            onTap: enabled
                ? () {
                    primary || _tone == _Tone.danger
                        ? Touch.firm()
                        : Touch.tick();
                    onPressed?.call();
                  }
                : null,
            // Hover and pressed are a token overlay over the same fill, so the
            // gradient still shows through (COMPONENTS: Button).
            overlayColor: const WidgetStatePropertyAll(null),
            hoverColor: pal.hover,
            highlightColor: pal.pressed,
            splashColor: pal.pressed,
            focusColor: Colors.transparent,
            child: Container(
              // Never edge to edge: a longer language, or larger text, takes
              // a second line instead, and a corner's full name ("Merge into
              // ...") makes the button taller (v2.0.5).
              constraints: BoxConstraints(minHeight: run ? 56 : height),
              padding: EdgeInsets.symmetric(
                horizontal: inset < 8 ? 8 : inset,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: fill,
                gradient: gradient,
                borderRadius: shape,
                border: edge == null ? null : Border.all(color: edge),
              ),
              child: Center(
                heightFactor: 1,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // At work, the spinner stands where the icon was; done,
                    // a check pops up in its place.
                    if (busy || done) ...[
                      AnimatedSwitcher(
                        duration: Motion.of(context).state,
                        switchInCurve: Curves.easeOutBack,
                        transitionBuilder: (child, shown) =>
                            ScaleTransition(scale: shown, child: child),
                        child: done
                            ? AppIcon(
                                AppIcons.check,
                                key: const ValueKey('button-done'),
                                size: 20,
                                color: primary ? ink : pal.onBackground,
                              )
                            : Spinner(color: primary ? ink : pal.onBackground),
                      ),
                      const SizedBox(width: 8),
                    ] else if (icon != null) ...[
                      _ButtonIcon(icon!, backed: primary),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        large ? words : words.toUpperCase(),
                        maxLines: 4,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: large
                            ? context.type.actionLarge.copyWith(color: ink)
                            : run
                            ? context.type.actionRun.copyWith(color: ink)
                            : context.type.action.copyWith(color: ink),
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

/// A button's icon: 20 px in icon/primary. On the coral it stands on a round
/// brand/primary-deep backing, which keeps it readable there; the other two
/// types need none (Figma Button, pass 5).
class _ButtonIcon extends StatelessWidget {
  const _ButtonIcon(this.icon, {required this.backed});

  final IconData icon;
  final bool backed;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final glyph = AppIcon(icon, size: 20, color: pal.onBackground);
    if (!backed) return glyph;
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(color: pal.brandDeep, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: glyph,
    );
  }
}

/// Back chevron in its own glass well — the design's only back affordance.
/// 48px square at the control radius with a hairline edge ("Back" in every
/// REPLIT-OVERHAUL frame that has one).
class BackWell extends StatelessWidget {
  const BackWell({super.key, this.onTap}) : _closes = false;

  /// The same button as Close, beside a drawer's heading (Figma COO-11b).
  const BackWell.close({super.key, this.onTap}) : _closes = true;

  final VoidCallback? onTap;
  final bool _closes;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(AppRadius.control);
    final back = onTap ?? () => Navigator.of(context).maybePop();
    return Semantics(
      button: true,
      label: _closes ? t('Close') : t('Back'),
      excludeSemantics: true,
      onTap: back,
      child: Material(
        color: context.pal.glass,
        borderRadius: shape,
        child: InkWell(
          borderRadius: shape,
          onTap: back,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              borderRadius: shape,
              border: Border.all(color: context.pal.line),
            ),
            alignment: Alignment.center,
            child: AppIcon(
              _closes ? AppIcons.close : AppIcons.chevronLeft,
              size: 24,
              color: context.pal.onBackground,
            ),
          ),
        ),
      ),
    );
  }
}

/// Screen header: back chevron (optional), eyebrow + title, trailing slot.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.eyebrowColor,
    this.showBack = true,
    this.trailing,
  });

  final String title;
  final String? eyebrow;

  /// The eyebrow's colour: text/accent unless the screen's frame says
  /// otherwise (Profile's "Account" is text/tertiary).
  final Color? eyebrowColor;
  final bool showBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (showBack) ...[const BackWell(), const SizedBox(width: 16)],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (eyebrow != null) ...[
                Eyebrow(eyebrow!, color: eyebrowColor ?? context.pal.accentInk),
                const SizedBox(height: 6),
              ],
              Text(
                title.toUpperCase(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: eyebrow == null
                    ? context.type.screenTitle
                    : context.type.title,
              ),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// The top of a page a citizen opens from another one (Figma CIT-20 and
/// CIT-26): Back alone on its line, then an eyebrow when there is one, the
/// title in Heading 1 and a line about the page. Staff pages have
/// DetailHeader, the same at COO-16's tighter spacing.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.body,
    this.showBack = true,
    this.trailing,
  });

  final String title;
  final String? eyebrow;
  final String? body;

  /// False on the one page nobody may leave yet: the phone check at sign-up.
  final bool showBack;

  /// An action at the end of Back's line.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showBack || trailing != null) ...[
          Row(
            children: [
              if (showBack) const BackWell(),
              const Spacer(),
              ?trailing,
            ],
          ),
          const SizedBox(height: 20),
        ],
        if (eyebrow != null) ...[
          Eyebrow(eyebrow!, color: context.pal.accentInk),
          const SizedBox(height: 6),
        ],
        Semantics(
          header: true,
          child: WholeWords(
            child: Text(title.toUpperCase(), style: context.type.heading1),
          ),
        ),
        if (body != null) ...[
          const SizedBox(height: 12),
          Text(
            body!,
            style: context.type.body.copyWith(color: context.pal.textSoft),
          ),
        ],
      ],
    );
  }
}

/// Avatar well in the header. Tapping it opens the profile — the design keeps
/// profile off the tab bar deliberately.
class AvatarWell extends StatelessWidget {
  const AvatarWell({super.key, this.onTap, this.initials});

  final VoidCallback? onTap;
  final String? initials;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(AppRadius.card);
    return Material(
      color: context.pal.glass,
      borderRadius: shape,
      child: InkWell(
        borderRadius: shape,
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            borderRadius: shape,
            border: Border.all(color: context.pal.lineLight),
          ),
          alignment: Alignment.center,
          child: initials != null && initials!.isNotEmpty
              ? Text(
                  initials!,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.4,
                    color: context.pal.onBackground,
                  ),
                )
              : Image.asset(Art.avatar, width: 28, height: 28),
        ),
      ),
    );
  }
}

/// A square glass well holding one icon — the header's secondary actions.
class IconWellButton extends StatelessWidget {
  const IconWellButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tint,
    this.size = 44,
    this.badge = 0,
  });

  final IconData icon;
  final VoidCallback onTap;
  final Color? tint;
  final double size;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(AppRadius.card);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Material(
          color: context.pal.glass,
          borderRadius: shape,
          child: InkWell(
            borderRadius: shape,
            onTap: onTap,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                borderRadius: shape,
                border: Border.all(color: context.pal.line),
              ),
              child: AppIcon(
                icon,
                size: size * 0.43,
                color: tint ?? context.pal.onBackground,
              ),
            ),
          ),
        ),
        if (badge > 0)
          Positioned(
            right: -2,
            top: -2,
            child: Container(
              constraints: const BoxConstraints(minWidth: 18),
              height: 18,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(
                color: context.pal.live,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: context.pal.background, width: 2),
              ),
              alignment: Alignment.center,
              child: Text(
                badge > 9 ? '9+' : '$badge',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                  color: context.pal.onBackground,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Empty / error state. Plain language, no illustration — the design never
/// shows a mascot.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.body,
    this.icon = AppIcons.inbox,
    this.tone,
    this.action,
    this.card = false,
  });

  final String title;
  final String body;
  final IconData icon;
  final Color? tone;
  final Widget? action;

  /// Figma's Empty state component (385:453) inside a list: a surface card
  /// (radius panel, 24 / 32 inside the edge) with a 40 px plate, a 17 px
  /// title and the body, at its own height rather than centred on a page.
  final bool card;

  Widget _card(BuildContext context) {
    final pal = context.pal;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      decoration: BoxDecoration(
        color: pal.surface,
        borderRadius: BorderRadius.circular(AppRadius.panel),
        border: Border.all(color: pal.line),
      ),
      child: _words(context, 12),
    );
  }

  /// The plate, the title and the body, the same on a card and on a page.
  Widget _words(BuildContext context, double beforeAction) {
    final pal = context.pal;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: pal.surfaceSubtle,
              borderRadius: BorderRadius.circular(8),
            ),
            child: AppIcon(icon, size: 20, color: tone ?? pal.onBackground),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          title.toUpperCase(),
          textAlign: TextAlign.center,
          style: context.type.headline,
        ),
        const SizedBox(height: 12),
        Text(
          body,
          textAlign: TextAlign.center,
          style: context.type.body.copyWith(color: pal.textSoft),
        ),
        if (action != null) ...[SizedBox(height: beforeAction), action!],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (card) return _card(context);
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
      child: _words(context, 24),
    );
    // Centred in the space it is given; scrolls when that is too short (a
    // 320 x 568 phone under a header, a large font) so "Try again" is still
    // reachable. It ran 29 px off BFP's alarm requests there, 127 px at 1.3x.
    return LayoutBuilder(
      builder: (context, box) {
        if (!box.maxHeight.isFinite) return Center(child: content);
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: box.maxHeight,
              minWidth: box.maxWidth.isFinite ? box.maxWidth : 0,
            ),
            child: Center(child: content),
          ),
        );
      },
    );
  }
}

/// The grab handle at the top of every bottom sheet in the design: 80 × 4 in
/// color/border/strong (04 · Map sheet, pass 2), in both themes.
class SheetHandle extends StatelessWidget {
  const SheetHandle({
    super.key,
    this.margin = const EdgeInsets.only(bottom: 16),
  });

  final EdgeInsets margin;

  static const double width = 80;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: 4,
    margin: margin,
    decoration: BoxDecoration(
      color: context.pal.borderStrong,
      borderRadius: BorderRadius.circular(2),
    ),
  );
}

/// A count with its name under it, on a card: the counts at the top of Your
/// reports and at the foot of Duty. CountSegment is the same tile as a tab.
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.value,
    required this.label,
    this.color,
  });

  final String value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Panel(
      // CountSegment's 14 x 12, inside the 1 px edge.
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      radius: AppRadius.card,
      color: pal.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.type.numeral.copyWith(
              height: 28 / 26,
              letterSpacing: -1,
              color: color ?? pal.onBackground,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          WholeWords(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.type.label.copyWith(color: pal.textSoft),
            ),
          ),
        ],
      ),
    );
  }
}

/// A horizontal filter-chip row — the Chip component (04, pass 4): a 36 px
/// pill inside a 44 px target. The selected chip adds a check, a coral tint
/// and a 1.5 px coral edge — three cues, not colour alone — and the group
/// reads as one selection to a screen reader.
class FilterChips extends StatelessWidget {
  const FilterChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelect,
  });

  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final option = options[i];
          final on = option == selected;
          final shape = BorderRadius.circular(AppRadius.chip);
          void pick() {
            if (!on) Touch.tick();
            onSelect(option);
          }

          return Semantics(
            button: true,
            selected: on,
            inMutuallyExclusiveGroup: true,
            label: option,
            onTap: pick,
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: pick,
              child: Center(
                child: Material(
                  color: Colors.transparent,
                  borderRadius: shape,
                  child: InkWell(
                    onTap: pick,
                    borderRadius: shape,
                    hoverColor: context.pal.hover,
                    highlightColor: context.pal.pressed,
                    splashColor: context.pal.pressed,
                    child: AnimatedContainer(
                      duration: Motion.of(context).state,
                      curve: Motion.standard,
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: on
                            ? context.pal.selectedFill
                            : context.pal.surface,
                        borderRadius: shape,
                        border: Border.all(
                          color: on
                              ? context.pal.selectedEdge
                              : context.pal.line,
                          width: on ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (on) ...[
                            AppIcon(
                              AppIcons.check,
                              size: 16,
                              color: context.pal.accent,
                            ),
                            const SizedBox(width: 6),
                          ],
                          Text(
                            option,
                            style: context.type.label.copyWith(
                              color: on
                                  ? context.pal.accent
                                  : context.pal.onBackground,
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
        },
      ),
    );
  }
}

/// A dot that pulses, for anything the design marks "live".
class LiveDot extends StatefulWidget {
  const LiveDot({super.key, this.color, this.size = 8});

  /// Defaults to the palette's live red.
  final Color? color;
  final double size;

  @override
  State<LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The live pulse is the one loop the design allows, and it stops when the
    // phone asks for reduced motion — the red and the word stay.
    if (Motion.of(context).reduced) {
      _c
        ..stop()
        ..value = 0;
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mark = context.pal.statusMark(widget.color ?? context.pal.live);
    return FadeTransition(
      opacity: Tween<double>(
        begin: 1,
        end: 0.25,
      ).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: mark,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(color: mark.withValues(alpha: 0.8), blurRadius: 8),
          ],
        ),
      ),
    );
  }
}

/// A scrolling page whose [footer] sits at the foot of the screen when the
/// content is short, and simply follows the content when it is not — the sign
/// in and sign up frames both pin their last line to the bottom.
///
/// Built from a min-height Column rather than SliverFillRemaining: that one
/// sizes itself from intrinsic heights, which text fields under-report at
/// large font scales, and the page overflowed at 1.5x.
class FootedScroll extends StatelessWidget {
  const FootedScroll({
    super.key,
    required this.content,
    required this.footer,
    this.padding = EdgeInsets.zero,
    this.gap = 32,
    this.topRoom = 0,
  });

  final List<Widget> content;
  final Widget footer;
  final EdgeInsets padding;

  /// The least space kept between the content and the footer.
  final double gap;

  /// Up to this much of the room the page has to spare goes above the
  /// content, and the rest above the footer. With less to spare, the room
  /// above shrinks first, so the page fits a shorter screen or a larger font
  /// without scrolling; with none, the content starts at the top and the
  /// page scrolls (the keyboard up, a very large font). The sign-in screen:
  /// 8 November, "why is the sign-in screen scrollable?".
  final double topRoom;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final minHeight = math.max(
          0.0,
          constraints.maxHeight - padding.vertical,
        );
        final body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: content,
        );
        final foot = Padding(
          padding: EdgeInsets.only(top: gap),
          child: footer,
        );
        return SingleChildScrollView(
          padding: padding,
          child: topRoom > 0
              ? _FootedLayout(
                  minHeight: minHeight,
                  topRoom: topRoom,
                  children: [body, foot],
                )
              : ConstrainedBox(
                  constraints: BoxConstraints(minHeight: minHeight),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [body, foot],
                  ),
                ),
        );
      },
    );
  }
}

/// [FootedScroll] with room above: its content, then its footer, at least
/// [minHeight] tall. The room to spare goes above the content, up to
/// [topRoom], and the rest above the footer, which sits at the foot. Laid
/// out for real rather than from intrinsic heights, which a text held to a
/// narrower width than the page reports for the wrong width.
class _FootedLayout extends MultiChildRenderObjectWidget {
  const _FootedLayout({
    required this.minHeight,
    required this.topRoom,
    required super.children,
  });

  final double minHeight;
  final double topRoom;

  @override
  _RenderFootedLayout createRenderObject(BuildContext context) =>
      _RenderFootedLayout(minHeight: minHeight, topRoom: topRoom);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderFootedLayout renderObject,
  ) {
    renderObject
      ..minHeight = minHeight
      ..topRoom = topRoom;
  }
}

class _FootedParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderFootedLayout extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FootedParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FootedParentData> {
  _RenderFootedLayout({required double minHeight, required double topRoom})
    : _minHeight = minHeight,
      _topRoom = topRoom;

  double _minHeight;
  set minHeight(double value) {
    if (value == _minHeight) return;
    _minHeight = value;
    markNeedsLayout();
  }

  double _topRoom;
  set topRoom(double value) {
    if (value == _topRoom) return;
    _topRoom = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FootedParentData) {
      child.parentData = _FootedParentData();
    }
  }

  BoxConstraints _childConstraints(BoxConstraints constraints) =>
      BoxConstraints.tightFor(width: constraints.maxWidth);

  double _height(BoxConstraints constraints, double needed) =>
      constraints.constrainHeight(math.max(needed, _minHeight));

  @override
  void performLayout() {
    final content = firstChild!;
    final footer = childAfter(content)!;
    final inner = _childConstraints(constraints);
    content.layout(inner, parentUsesSize: true);
    footer.layout(inner, parentUsesSize: true);
    final needed = content.size.height + footer.size.height;
    final height = _height(constraints, needed);
    final room = math.max(0.0, height - needed);
    (content.parentData! as _FootedParentData).offset = Offset(
      0,
      math.min(room, _topRoom),
    );
    (footer.parentData! as _FootedParentData).offset = Offset(
      0,
      height - footer.size.height,
    );
    size = Size(constraints.maxWidth, height);
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final inner = _childConstraints(constraints);
    var needed = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      needed += child.getDryLayout(inner).height;
    }
    return Size(constraints.maxWidth, _height(constraints, needed));
  }

  double _sum(double Function(RenderBox child) measure) {
    var total = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      total += measure(child);
    }
    return total;
  }

  double _widest(double Function(RenderBox child) measure) {
    var widest = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      widest = math.max(widest, measure(child));
    }
    return widest;
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      math.max(_minHeight, _sum((c) => c.getMinIntrinsicHeight(width)));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      math.max(_minHeight, _sum((c) => c.getMaxIntrinsicHeight(width)));

  @override
  double computeMinIntrinsicWidth(double height) =>
      _widest((c) => c.getMinIntrinsicWidth(height));

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _widest((c) => c.getMaxIntrinsicWidth(height));

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// A page that fits its screen instead of scrolling (12 November 2026: "the
/// "what are we sending", "getting you help", and "fire out" screen is still
/// scrollable … make it responsive"). [top], [bottom] and [footer] keep
/// their own height; [flex], the part that can give (the progress ring, the
/// photo), takes the room left between [top] and [bottom], up to [flexMax].
/// With less room than [flexMin] it is left out, or held at [flexMin] when
/// [keepFlex]; only when even that does not fit (the keyboard up, a very
/// large font) does the page scroll. Room the page does not need goes above
/// the footer, which sits at the foot of the screen, or, [centred], above and
/// below the page alike.
///
/// Laid out for real, like [FootedScroll] with room above, rather than from
/// intrinsic heights.
class FitPage extends StatelessWidget {
  const FitPage({
    super.key,
    required this.top,
    required this.flex,
    required this.bottom,
    required this.footer,
    this.padding = EdgeInsets.zero,
    this.gap = 24,
    this.flexMin = 0,
    this.flexMax = double.infinity,
    this.keepFlex = false,
    this.flexFloor,
    this.centred = false,
  });

  final Widget top;
  final Widget flex;
  final Widget bottom;
  final Widget footer;
  final EdgeInsets padding;

  /// The least space kept between [bottom] and [footer].
  final double gap;
  final double flexMin;
  final double flexMax;
  final bool keepFlex;

  /// With it, [flex] never leaves the page (v1.12.61). [bottom] is told
  /// the height that leaves [flex] its [flexMin], to tighten into (a
  /// [FirstThatFits]); then the [gap] closes to 8 and [flex] shrinks to
  /// this; only then does the page scroll.
  final double? flexFloor;

  /// Stands in the middle of a screen taller than it needs (v2.0.16, the SOS
  /// page).
  final bool centred;

  /// How roomy a page of [height] is, from 0 on a short phone (680 or less)
  /// to 1 on a tall one (840 or more), for a page to ease its spacing
  /// between the two. A larger font counts as less room; the keyboard does
  /// not count, so the page keeps its spacing while it is up (and scrolls).
  static double roominess(BuildContext context, double height) =>
      ((_room(context, height) - 680) / 160).clamp(0.0, 1.0);

  /// Whether a page of [height] is too short to give its back button a line
  /// of its own (v2.0.14): it then stands beside the title.
  static bool cramped(BuildContext context, double height) =>
      _room(context, height) < 660;

  static double _room(BuildContext context, double height) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final screen = height + MediaQuery.viewInsetsOf(context).bottom;
    return screen / math.max(1.0, scale);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: padding,
        child: _FitLayout(
          minHeight: math.max(0.0, constraints.maxHeight - padding.vertical),
          gap: gap,
          flexMin: flexMin,
          flexMax: flexMax,
          keepFlex: keepFlex,
          flexFloor: flexFloor,
          centred: centred,
          children: [top, flex, bottom, footer],
        ),
      ),
    );
  }
}

/// [FitPage]'s four parts: top, flex, bottom and footer.
class _FitLayout extends MultiChildRenderObjectWidget {
  const _FitLayout({
    required this.minHeight,
    required this.gap,
    required this.flexMin,
    required this.flexMax,
    required this.keepFlex,
    required this.flexFloor,
    required this.centred,
    required super.children,
  });

  final double minHeight;
  final double gap;
  final double flexMin;
  final double flexMax;
  final bool keepFlex;
  final double? flexFloor;
  final bool centred;

  @override
  _RenderFitLayout createRenderObject(BuildContext context) => _RenderFitLayout(
    minHeight: minHeight,
    gap: gap,
    flexMin: flexMin,
    flexMax: flexMax,
    keepFlex: keepFlex,
    flexFloor: flexFloor,
    centred: centred,
  );

  @override
  void updateRenderObject(BuildContext context, _RenderFitLayout renderObject) {
    renderObject
      ..minHeight = minHeight
      ..gap = gap
      ..flexMin = flexMin
      ..flexMax = flexMax
      ..keepFlex = keepFlex
      ..flexFloor = flexFloor
      ..centred = centred;
  }
}

class _RenderFitLayout extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FootedParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FootedParentData> {
  _RenderFitLayout({
    required double minHeight,
    required double gap,
    required double flexMin,
    required double flexMax,
    required bool keepFlex,
    required double? flexFloor,
    required bool centred,
  }) : _minHeight = minHeight,
       _gap = gap,
       _flexMin = flexMin,
       _flexMax = flexMax,
       _keepFlex = keepFlex,
       _flexFloor = flexFloor,
       _centred = centred;

  double _minHeight;
  set minHeight(double value) {
    if (value == _minHeight) return;
    _minHeight = value;
    markNeedsLayout();
  }

  double _gap;
  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    markNeedsLayout();
  }

  double _flexMin;
  set flexMin(double value) {
    if (value == _flexMin) return;
    _flexMin = value;
    markNeedsLayout();
  }

  double _flexMax;
  set flexMax(double value) {
    if (value == _flexMax) return;
    _flexMax = value;
    markNeedsLayout();
  }

  bool _keepFlex;
  set keepFlex(bool value) {
    if (value == _keepFlex) return;
    _keepFlex = value;
    markNeedsLayout();
  }

  double? _flexFloor;
  set flexFloor(double? value) {
    if (value == _flexFloor) return;
    _flexFloor = value;
    markNeedsLayout();
  }

  bool _centred;
  set centred(bool value) {
    if (value == _centred) return;
    _centred = value;
    markNeedsLayout();
  }

  /// The least a [_gap] closes to, where there is a [_flexFloor].
  double get _gapLeast => math.min(_gap, 8);

  /// Whether the flex part made it onto the page at the last layout.
  bool _flexShown = true;

  RenderBox get _top => firstChild!;
  RenderBox get _flex => childAfter(_top)!;
  RenderBox get _bottom => childAfter(_flex)!;
  RenderBox get _footer => childAfter(_bottom)!;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FootedParentData) {
      child.parentData = _FootedParentData();
    }
  }

  /// The flex part's height, with [room] left for it.
  double _flexHeight(double room) {
    if (room >= _flexMin) return math.min(room, _flexMax);
    return _keepFlex ? _flexMin : 0;
  }

  /// What the bottom part may take: as tall as it likes, or with a
  /// [_flexFloor] what leaves the flex part its least, but never under its
  /// own tightest.
  BoxConstraints _bottomRoom(double width, double others) {
    if (_flexFloor == null) return BoxConstraints.tightFor(width: width);
    final tightest = _bottom.getMinIntrinsicHeight(width);
    final left = _minHeight - others - _gap - _flexMin;
    return BoxConstraints(
      minWidth: width,
      maxWidth: width,
      maxHeight: math.max(tightest, left),
    );
  }

  /// The gap and the flex part, with [room] left for the two.
  ({double gap, double flex}) _share(double room) {
    final floor = _flexFloor;
    if (floor == null || room >= _gap + _flexMin) {
      return (gap: _gap, flex: _flexHeight(room - _gap));
    }
    final gap = (room - _flexMin).clamp(_gapLeast, _gap).toDouble();
    return (gap: gap, flex: math.max(floor, room - gap));
  }

  double _height(BoxConstraints constraints, double needed) =>
      constraints.constrainHeight(math.max(needed, _minHeight));

  void _place(RenderBox child, double y) =>
      (child.parentData! as _FootedParentData).offset = Offset(0, y);

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final inner = BoxConstraints.tightFor(width: width);
    _top.layout(inner, parentUsesSize: true);
    _footer.layout(inner, parentUsesSize: true);
    final others = _top.size.height + _footer.size.height;
    _bottom.layout(_bottomRoom(width, others), parentUsesSize: true);
    final used = others + _bottom.size.height;
    final (:gap, :flex) = _share(_minHeight - used);
    _flexShown = flex > 0;
    _flex.layout(BoxConstraints.tightFor(width: width, height: flex));
    final height = _height(constraints, used + gap + flex);
    final lead = _centred ? (height - used - gap - flex) / 2 : 0.0;
    _place(_top, lead);
    _place(_flex, lead + _top.size.height);
    _place(_bottom, lead + _top.size.height + flex);
    _place(_footer, height - _footer.size.height - lead);
    size = Size(width, height);
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final width = constraints.maxWidth;
    final inner = BoxConstraints.tightFor(width: width);
    final others =
        _top.getDryLayout(inner).height + _footer.getDryLayout(inner).height;
    final used =
        others + _bottom.getDryLayout(_bottomRoom(width, others)).height;
    final (:gap, :flex) = _share(_minHeight - used);
    return Size(width, _height(constraints, used + gap + flex));
  }

  double _fixed(double Function(RenderBox child) measure) =>
      measure(_top) + measure(_bottom) + _gap + measure(_footer);

  double _widest(double Function(RenderBox child) measure) {
    var widest = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      widest = math.max(widest, measure(child));
    }
    return widest;
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      math.max(_minHeight, switch (_flexFloor) {
        final floor? =>
          _fixed((c) => c.getMinIntrinsicHeight(width)) -
              _gap +
              _gapLeast +
              floor,
        null =>
          _fixed((c) => c.getMinIntrinsicHeight(width)) +
              (_keepFlex ? _flexMin : 0),
      });

  @override
  double computeMaxIntrinsicHeight(double width) => math.max(
    _minHeight,
    _fixed((c) => c.getMaxIntrinsicHeight(width)) + (_keepFlex ? _flexMin : 0),
  );

  @override
  double computeMinIntrinsicWidth(double height) =>
      _widest((c) => c.getMinIntrinsicWidth(height));

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _widest((c) => c.getMaxIntrinsicWidth(height));

  @override
  void paint(PaintingContext context, Offset offset) {
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if (child == _flex && !_flexShown) continue;
      context.paintChild(
        child,
        (child.parentData! as _FootedParentData).offset + offset,
      );
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if (child == _flex && !_flexShown) continue;
      visitor(child);
    }
  }
}

/// The first of [children] no taller than the height it is given, else the
/// last: one thing drawn from roomy to tight (v1.12.61). Only that one is
/// painted, pressed and read out.
class FirstThatFits extends MultiChildRenderObjectWidget {
  const FirstThatFits({super.key, required super.children});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFirstThatFits();

  @override
  MultiChildRenderObjectElement createElement() => _FirstThatFitsElement(this);
}

class _FirstThatFitsElement extends MultiChildRenderObjectElement {
  _FirstThatFitsElement(FirstThatFits super.widget);

  // So a test finds what is on the screen, not the forms waiting behind it.
  @override
  void debugVisitOnstageChildren(ElementVisitor visitor) {
    final shown = (renderObject as _RenderFirstThatFits)._shown;
    for (final child in children) {
      if (identical(child.renderObject, shown)) visitor(child);
    }
  }
}

class _FitsParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderFirstThatFits extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FitsParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FitsParentData> {
  RenderBox? _shown;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FitsParentData) {
      child.parentData = _FitsParentData();
    }
  }

  /// The child to show, with each as tall as [measure] says.
  (RenderBox?, Size) _pick(BoxConstraints constraints, ChildLayouter measure) {
    final inner = BoxConstraints.tightFor(width: constraints.maxWidth);
    RenderBox? picked;
    var height = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final tall = measure(child, inner).height;
      if (picked != null) continue;
      // A hundredth of a pixel is rounding, not a want of room.
      if (tall <= constraints.maxHeight + 0.01 || child == lastChild) {
        picked = child;
        height = tall;
      }
    }
    return (picked, constraints.constrain(Size(constraints.maxWidth, height)));
  }

  @override
  void performLayout() {
    final (picked, box) = _pick(constraints, ChildLayoutHelper.layoutChild);
    if (!identical(picked, _shown)) {
      _shown = picked;
      markNeedsPaint();
      markNeedsSemanticsUpdate();
    }
    size = box;
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      _pick(constraints, ChildLayoutHelper.dryLayoutChild).$2;

  @override
  double computeMinIntrinsicHeight(double width) =>
      lastChild?.getMinIntrinsicHeight(width) ?? 0;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      firstChild?.getMaxIntrinsicHeight(width) ?? 0;

  @override
  double computeMinIntrinsicWidth(double height) =>
      lastChild?.getMinIntrinsicWidth(height) ?? 0;

  @override
  double computeMaxIntrinsicWidth(double height) =>
      firstChild?.getMaxIntrinsicWidth(height) ?? 0;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_shown case final shown?) context.paintChild(shown, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      _shown?.hitTest(result, position: position) ?? false;

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (_shown case final shown?) visitor(shown);
  }
}

/// Standard page padding: 24px sides, matching the 402px design frame.
const EdgeInsets kPagePadding = EdgeInsets.symmetric(horizontal: 24);

/// Figma's Checkbox (381:159): a 22 px box, coral once ticked (the deeper
/// #B56648 on dark) with a check in the text colour, on a row of at least
/// 44 px that is the whole target.
class AppCheckbox extends StatelessWidget {
  const AppCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.alignTop = false,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;

  /// The box beside the first line of a long sentence (Figma CIT-26),
  /// rather than in the middle (CIT-03).
  final bool alignTop;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Semantics(
      checked: value,
      child: GestureDetector(
        onTap: Touch.ticks(() => onChanged(!value)),
        behavior: HitTestBehavior.opaque,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            crossAxisAlignment: alignTop
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: value ? pal.primarySolid : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                  border: value
                      ? null
                      : Border.all(color: pal.lineStrong, width: 1.5),
                ),
                child: value
                    ? AppIcon(AppIcons.check, size: 16, color: pal.onBackground)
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
