import 'package:flutter/material.dart';

import '../screens/call_screen.dart';
import '../screens/guide_screen.dart';
import '../screens/home_screen.dart';
import '../screens/map_screen.dart';
import '../models/active_report.dart';
import '../screens/profile_screen.dart';
import '../screens/report_status_screen.dart';
import '../theme.dart';
import 'responsive_frame.dart';
import '../tutorial/lit_lessons.dart';
import '../tutorial/practice.dart';
import 'app_icons.dart';
import 'design.dart';
import 'staff_shell.dart' show StaffAccount;
import '../i18n/i18n.dart';

/// The five slots of the Citizen tab bar: Map, Hotlines, SOS, Guides,
/// Profile. SOS is not a tab but the inline coral pill in the middle slot —
/// the one control that must be findable without looking.
///
/// Since the 8 Dec 2026 redesign (REPLIT (MAIN) 04 · Nav bar) the tabs show
/// icons only; each tab's name stays as its accessible name. The avatars in
/// the headers switch to Profile.
///
/// The glyphs are the design's filled icons (map, phone, document, person),
/// drawn from the app's icon font rather than tinted bitmaps.
enum AppTab {
  map('Map', AppIcons.map),
  hotlines('Hotlines', AppIcons.call),
  sos('SOS', null),
  guides('Guides', AppIcons.description),
  profile('Profile', AppIcons.person);

  const AppTab(this.label, this.icon);

  final String label;

  /// Tab glyph; null for SOS, which is drawn as the disc.
  final IconData? icon;

  Widget build() => switch (this) {
    AppTab.map => const MapScreen(),
    AppTab.hotlines => const CallScreen(),
    AppTab.sos => const HomeScreen(),
    AppTab.guides => const GuideScreen(),
    AppTab.profile => const ProfileScreen(),
  };
}

/// One slot on a bottom bar.
typedef NavBarItem = ({
  IconData icon,
  String label,
  bool selected,
  VoidCallback onTap,
});

/// The bar itself, without the tabs it carries: a 64px row of evenly spaced
/// slots on the ground colour, rounded at the top and hairlined, over the
/// phone's own gesture area (REPLIT (MAIN) 04 · Nav bar, redesigned 8 Dec
/// 2026: a full-width bar with the centre control inline, no raised disc).
///
/// Three roles have one — Map/SOS for a resident, Duty/RUN for a responder,
/// Queue/LIVE for a coordinator — and they are the same object with different
/// slots, so it lives in one place rather than three. The centre control is
/// one too: SOS, LIVE and RUN share its 72 × 44 pill, gradient, glow, label
/// and press, and differ only in the word and where it goes.
///
/// Selection follows the Nav tab component: the selected tab sits in a
/// 56 × 32 pill with a coral edge and gets a bright glyph; the others are
/// grey. Tabs show icons only; each tab's name is its accessible name. When
/// the centre control's own screen is showing, no tab is selected and the
/// pill wears a white edge and ring instead.
class NavBarShell extends StatelessWidget {
  const NavBarShell({
    super.key,
    required this.items,
    required this.disc,
    required this.discActive,
    required this.onDisc,
    this.discLabel,
    this.discSlot = 2,
    this.discTarget,
    this.attention = false,
  });

  final List<NavBarItem> items;

  /// The word on the centre pill: SOS, RUN, LIVE.
  final String disc;
  final bool discActive;
  final VoidCallback onDisc;

  /// What a screen reader calls the centre control — its full act ("SOS —
  /// hold to report"). Defaults to [disc].
  final String? discLabel;

  /// Which slot the centre control takes.
  final int discSlot;

  /// The name the LIT tutorial lights the centre control by
  /// ([PracticeTarget]), if it does.
  final String? discTarget;

  /// Whether the centre pill breathes a soft ring (Nav centre control,
  /// State=Attention): the resident's SOS while another tab is showing.
  /// Coordinator and Responder keep theirs still.
  final bool attention;

  /// Height of the tab row, excluding the safe-area inset below it.
  static const double tabs = 64;

  /// The centre control: a 72 × 44 pill, radius 22.
  static const Size pill = Size(72, 44);

  Widget _lit(Widget control) {
    final id = discTarget;
    return id == null
        ? control
        : PracticeTarget(id: id, round: true, child: control);
  }

  /// A tab's share of the row, so the centre control stays at the centre:
  /// equal shares when as many tabs flank it on each side, and the shorter
  /// side's tabs wider when not.
  int _flex(int i) {
    final left = discSlot;
    final right = items.length - discSlot - 1;
    if (left == right || left <= 0 || right <= 0) return 1;
    return i < discSlot ? right : left;
  }

  @override
  Widget build(BuildContext context) {
    // The design's bar is 98px: a 64px tab row over the 34px iOS home
    // indicator. On a real handset the gesture bar sits under it, so the
    // safe-area inset is added rather than baked in.
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    final below = inset > 0 ? inset : 10.0;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.pal.background,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
        border: Border(top: BorderSide(color: context.pal.line)),
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: below),
        // Edge to edge on a tablet; its slots keep the column's width,
        // centred (v1.12.43).
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: ResponsiveFrame.maxWidth,
            ),
            child: SizedBox(
              height: tabs,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  children: [
                    for (final (i, item) in items.indexed)
                      if (i == discSlot)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: _lit(
                            _CentreControl(
                              label: disc,
                              semantics: discLabel ?? disc,
                              active: discActive,
                              attention: attention && !discActive,
                              onTap: onDisc,
                            ),
                          ),
                        )
                      else
                        Expanded(
                          flex: _flex(i),
                          child: _NavItem(
                            item: item,
                            position: i + 1,
                            of: items.length,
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

/// The resident's bar.
///
/// Each tab is its own route rather than a page in an IndexedStack, because
/// that is how the rest of the app already navigates. Switching clears the
/// stack and shows the tab with no transition, so tabs never pile up behind
/// each other and Back never walks you through five tabs to leave the app —
/// even when the bar was reached on a pushed screen (Hotlines from the help
/// centre, say).
class AppNavBar extends StatelessWidget {
  const AppNavBar({super.key, required this.active});

  final AppTab active;

  /// Switch to [tab] from anywhere — the header avatars use this for Profile.
  static void switchTo(BuildContext context, AppTab tab) {
    // A Coordinator or Responder who reported a fire (C23 / R20) goes back
    // to their own app, not to a resident's tab.
    if (StaffAccount.isStaff) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => tab.build(),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      ),
      (_) => false,
    );
  }

  void _go(BuildContext context, AppTab tab) {
    // With a report already out, SOS goes back to it rather than to a blank
    // dial: a second hold would send a second report of the same fire. The
    // report screen keeps a way to report something different.
    if (tab == AppTab.sos) {
      final report = ActiveReportStore.mine;
      if (report != null) {
        ReportStatusScreen.open(context, report);
        return;
      }
    }
    if (tab == active) return;
    switchTo(context, tab);
  }

  @override
  Widget build(BuildContext context) {
    // In the LIT tutorial, Back on the map and the SOS screen is the
    // tutorial's, and SOS is the control Lit lights first.
    return PracticeBack(child: _bar(context));
  }

  Widget _bar(BuildContext context) {
    return NavBarShell(
      disc: 'SOS',
      discLabel: t('SOS — hold to report'),
      discActive: active == AppTab.sos,
      onDisc: () => _go(context, AppTab.sos),
      discTarget: LitTargets.sosDisc,
      // Citizen SOS attention (11 Dec 2026): on Map, Hotlines, Guides and
      // Profile the SOS pill breathes; on its own screen it does not.
      attention: active != AppTab.sos,
      items: [
        for (final tab in AppTab.values)
          (
            icon: tab.icon ?? AppIcons.circle,
            label: t(tab.label),
            selected: tab == active,
            onTap: () => _go(context, tab),
          ),
      ],
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.item,
    required this.position,
    required this.of,
  });

  final NavBarItem item;

  /// Where the tab sits among the bar's destinations, for "tab 2 of 5".
  final int position;
  final int of;

  @override
  Widget build(BuildContext context) {
    final on = item.selected;
    // Bright on the pill, grey elsewhere — a filled glyph in both states, so
    // selection never rests on colour alone: the pill and its edge say it
    // too.
    final color = on ? context.pal.onBackground : context.pal.label;
    final fade = Motion.of(context).fade;
    return Semantics(
      button: true,
      selected: on,
      label: t('{tab}, tab {n} of {of}', {
        'tab': t(item.label),
        'n': position,
        'of': of,
      }),
      // The tap has to be on this node: excluding the children's semantics
      // also drops the InkResponse's tap, and TalkBack's double-tap needs it.
      onTap: item.onTap,
      excludeSemantics: true,
      child: InkResponse(
        onTap: item.onTap,
        radius: 36,
        highlightColor: context.pal.pressed,
        splashColor: context.pal.pressed,
        child: SizedBox(
          height: NavBarShell.tabs - 8,
          child: Center(
            // Scaled down rather than clipped on a very narrow phone.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: AnimatedContainer(
                key: on ? const ValueKey('nav-pill') : null,
                duration: fade,
                curve: Motion.standard,
                width: 56,
                height: 32,
                decoration: BoxDecoration(
                  color: on ? context.pal.selectedFill : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: on
                        ? context.pal.selectedEdge
                        : Colors.transparent,
                    width: 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(item.icon, size: 24, color: color),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The centre control (Nav centre control): a 72 × 44 pill, radius 22, the
/// coral gradient top to bottom with the SOS glow, its word in Type/Button
/// large. On its own screen it gains a 3px white edge and a 2px white ring
/// 8px outside it (88 × 60), so its permanent emphasis never reads as
/// selected by itself. SOS, LIVE and RUN are this one pill.
class _CentreControl extends StatelessWidget {
  const _CentreControl({
    required this.label,
    required this.semantics,
    required this.active,
    required this.attention,
    required this.onTap,
  });

  final String label;
  final String semantics;
  final bool active;
  final bool attention;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // color/text/primary: the white edge and ring of the active state.
    final edge = context.pal.onBackground;
    const size = NavBarShell.pill;
    return Semantics(
      button: true,
      selected: active,
      label: semantics,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Pressable(
          child: SizedBox.fromSize(
            size: size,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                // The rings sit outside the pill's box, so the bar's layout
                // is the same whichever screen is showing.
                if (attention) const Positioned.fill(child: _AttentionRing()),
                Positioned(
                  left: -8,
                  top: -8,
                  right: -8,
                  bottom: -8,
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      key: const ValueKey('nav-disc-ring'),
                      opacity: active ? 1 : 0,
                      duration: Motion.of(context).fade,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(30),
                          border: Border.all(color: edge, width: 2),
                        ),
                      ),
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: AppColors.accentGradient,
                    borderRadius: BorderRadius.circular(22),
                    border: active ? Border.all(color: edge, width: 3) : null,
                    // Effect/Glow · SOS: #FF9066 at 30%, 14 blur, both themes.
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.gradientStart.withValues(alpha: 0.3),
                        blurRadius: 14,
                      ),
                    ],
                  ),
                  child: SizedBox.fromSize(
                    size: size,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        // Type/Button large on the gradient, which both
                        // themes share — so the dark-brown ink, not a
                        // palette's.
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(label, style: AppText.actionRun),
                        ),
                      ),
                    ),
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

/// The resident's SOS attention ring (Nav centre control, State=Attention,
/// 11 Dec 2026): a soft coral ring outside the pill that breathes slowly.
/// Rest — 4px out, 1.5px, 30% — holds 1.2s, eases out to the peak — 7px out,
/// 2px, 65% — over 1.2s and back over 1.2s: about 3.6s a cycle, never more
/// than one change a second. The pill itself never changes, so its label
/// stays readable and nothing flashes. Under reduced motion the ring holds
/// still at 55%.
class _AttentionRing extends StatefulWidget {
  const _AttentionRing();

  /// One breath: rest, swell, ease back.
  static const Duration period = Duration(milliseconds: 3600);

  /// How far the ring has swelled at [t] of a breath: 0 at rest, 1 at the
  /// peak.
  static double swell(double t) {
    if (t < 1 / 3) return 0;
    if (t < 2 / 3) return Curves.easeInOut.transform((t - 1 / 3) * 3);
    return Curves.easeInOut.transform(1 - (t - 2 / 3) * 3);
  }

  @override
  State<_AttentionRing> createState() => _AttentionRingState();
}

class _AttentionRingState extends State<_AttentionRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: _AttentionRing.period,
  );
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = Motion.of(context).reduced;
    if (_still) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // color/icon/accent.
    final color = context.pal.accent;
    if (_still) return _ring(color, out: 4, width: 1.5, opacity: 0.55);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final s = _AttentionRing.swell(_c.value);
        return _ring(
          color,
          out: 4 + 3 * s,
          width: 1.5 + 0.5 * s,
          opacity: 0.30 + 0.35 * s,
        );
      },
    );
  }

  Widget _ring(
    Color color, {
    required double out,
    required double width,
    required double opacity,
  }) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: -out,
          top: -out,
          right: -out,
          bottom: -out,
          child: IgnorePointer(
            child: DecoratedBox(
              key: const ValueKey('nav-attention-ring'),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22 + out),
                border: Border.all(
                  color: color.withValues(alpha: opacity),
                  width: width,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
