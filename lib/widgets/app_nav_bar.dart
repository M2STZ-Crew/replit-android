import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../alerts/touch.dart';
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
import 'nav_slide.dart';
import 'sos_beat.dart';
import 'staff_shell.dart' show StaffAccount;
import 'tab_flow.dart';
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
///
/// A finger can also slide along it (v2.0.9; 25 Dec 2026: "Tab Scrubbing /
/// Scrubbable Tab Bar while maintaining the ui of the navigation tab"). The
/// pill goes with it, the tab under it is named, each new one ticks, and
/// letting go opens it. Up and away from the bar nothing opens. Letting go on
/// SOS opens its page, no more: a report still takes its two seconds.
class NavBarShell extends StatefulWidget {
  const NavBarShell({
    super.key,
    required this.items,
    required this.disc,
    required this.discActive,
    required this.onDisc,
    this.discLabel,
    this.discSlot = 2,
    this.discTarget,
    this.beats = false,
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

  /// Whether the centre pill beats ([SosBeat]): the resident's SOS, on every
  /// tab. Coordinator and Responder keep theirs still.
  final bool beats;

  /// Height of the tab row, excluding the safe-area inset below it.
  static const double tabs = 64;

  /// The centre control: a 72 × 44 pill, radius 22.
  static const Size pill = Size(72, 44);

  /// The selected tab's pill.
  static const Size mark = Size(56, 32);

  /// How far a finger goes sideways before it slides rather than taps, and
  /// how far above the bar it lets the page be.
  static const double slideAfter = 8;
  static const double awayAbove = 70;

  @override
  State<NavBarShell> createState() => _NavBarShellState();
}

class _NavBarShellState extends State<NavBarShell>
    with SingleTickerProviderStateMixin {
  /// The bars on screen, the front one last: a citizen's tab is a page with a
  /// bar of its own, whose pill goes on from where the last one's is.
  static final List<_NavBarShellState> _bars = [];

  final SlidePill _pill = SlidePill();

  /// Made in [initState], not on first use: on a page whose pill never moved
  /// that would be in [dispose], where Flutter allows no new one.
  late final Ticker _ticker;
  Duration _ticked = Duration.zero;

  /// The pill is on its way, rather than at rest on the selected tab.
  bool _moves = false;

  /// The bar's width, and where each slot's middle is in it.
  double _width = 0;
  List<double> _middles = const [];
  double _slot = 0;

  /// A finger slides: the tab it is on, how far it is past its middle, and
  /// the tab whose page it set out from.
  int? _under;
  double _give = 0;
  bool _away = false;
  int? _from;

  /// The page is veiled, or was until just now.
  bool _veil = false;
  Timer? _unveil;

  /// The tab whose page this is; null when no tab is.
  int? get _selected {
    if (widget.discActive) return widget.discSlot;
    final i = widget.items.indexWhere((item) => item.selected);
    return i < 0 ? null : i;
  }

  /// Where the pill belongs now; null when nowhere.
  double? get _place {
    if (_middles.isEmpty) return null;
    final under = _away ? _selected : _under;
    if (_under != null && under != null) {
      return _middles[under] + (_away ? 0 : _give);
    }
    final selected = _selected;
    return selected == null ? null : _middles[selected];
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    final before = _bars.lastOrNull;
    if (before != null && before.mounted) {
      final at = before._moves ? before._pill.x : before._place;
      if (at != null) {
        _width = before._width;
        _pill
          ..x = at
          ..speed = before._pill.speed;
        _moves = true;
      }
    }
    _bars.add(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.of(context).reduced) {
      _rest();
    } else if (_moves) {
      _go();
    }
  }

  @override
  void didUpdateWidget(NavBarShell old) {
    super.didUpdateWidget(old);
    final was = old.discActive
        ? old.discSlot
        : old.items.indexWhere((item) => item.selected);
    if (was == (_selected ?? -1)) return;
    if (_middles.isEmpty || Motion.of(context).reduced) return;
    if (!_moves && was >= 0 && was < _middles.length) {
      _pill
        ..x = _middles[was]
        ..speed = 0;
    }
    _go();
  }

  @override
  void dispose() {
    _bars.remove(this);
    _unveil?.cancel();
    _ticker.dispose();
    _pill.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------- the pill

  void _go() {
    _moves = true;
    if (!_ticker.isActive) {
      _ticked = Duration.zero;
      _ticker.start();
    }
  }

  void _rest() {
    _moves = false;
    if (_ticker.isActive) _ticker.stop();
  }

  void _tick(Duration elapsed) {
    final seconds = (elapsed - _ticked).inMicroseconds / 1e6;
    _ticked = elapsed;
    final place = _place;
    if (place == null) return;
    _pill.moveTo(place, seconds);
    if (!_pill.isAt(place)) return;
    _ticker.stop();
    if (_under == null) setState(() => _moves = false);
  }

  // ------------------------------------------------------------ the finger

  void _slideStarts(DragStartDetails details) {
    // The tutorial lights one control and takes no other.
    if (Practice.session != null || _middles.isEmpty) return;
    _unveil?.cancel();
    if (!_moves) _pill.placeAt(_place ?? details.localPosition.dx);
    _moves = true;
    _from = _selected;
    _under = _from ?? _nearest(details.localPosition.dx);
    _slidesTo(details.localPosition);
  }

  int _nearest(double x) {
    var nearest = 0;
    for (var i = 1; i < _middles.length; i++) {
      if ((_middles[i] - x).abs() < (_middles[nearest] - x).abs()) nearest = i;
    }
    return nearest;
  }

  void _slidesTo(Offset at) {
    if (_under == null) return;
    final away = at.dy < -NavBarShell.awayAbove;
    final under = _nearest(at.dx);
    // Between two tabs it leans towards the finger, and no farther: it is on
    // one tab at a time.
    _give = ((at.dx - _middles[under]) * 0.35).clamp(-16.0, 16.0);
    final from = _selected;
    if (away != _away ? from != null && under != from : under != _under) {
      if (!away || !_away) Touch.tick();
    }
    setState(() {
      _away = away;
      _under = under;
      _veil = !away && under != from;
    });
    if (Motion.of(context).reduced) {
      _pill.placeAt(_place ?? _middles[under]);
    } else {
      _go();
    }
  }

  void _slideEnds() {
    final under = _under;
    if (under == null) return;
    final opens = !_away && under != _selected;
    if (opens) {
      TabFlow.veiled = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => TabFlow.veiled = false,
      );
      _open(under);
    }
    _letGo(opened: opens);
  }

  /// The finger is gone. Where another page came over this one, the veil stays
  /// until that covers it: this page must not flash up in between.
  void _letGo({bool opened = false}) {
    if (_under == null || !mounted) return;
    final covered = opened && ModalRoute.isCurrentOf(context) == false;
    setState(() {
      _away = false;
      _give = 0;
      if (!covered) {
        _under = null;
        _veil = false;
      }
    });
    if (covered) {
      _unveil = Timer(const Duration(milliseconds: 500), () {
        if (!mounted) return;
        setState(() {
          _under = null;
          _veil = false;
          _rest();
        });
      });
    } else if (Motion.of(context).reduced) {
      _rest();
    } else {
      _go();
    }
  }

  void _open(int i) =>
      i == widget.discSlot ? widget.onDisc() : widget.items[i].onTap();

  void _tapped(int i) {
    if (i != _selected) Touch.tick();
    _open(i);
  }

  // ------------------------------------------------------------- the look

  Widget _lit(Widget control) {
    final id = widget.discTarget;
    return id == null
        ? control
        : PracticeTarget(id: id, round: true, child: control);
  }

  /// A tab's share of the row, so the centre control stays at the centre:
  /// equal shares when as many tabs flank it on each side, and the shorter
  /// side's tabs wider when not.
  int _flex(int i) {
    final left = widget.discSlot;
    final right = widget.items.length - left - 1;
    if (left == right || left <= 0 || right <= 0) return 1;
    return i < left ? right : left;
  }

  /// The slots' room beside the edge, and beside the centre control.
  static const double _side = 8;
  static const double _discSide = 4;

  /// Where the row's slots fall in a bar this wide.
  void _measure(double width) {
    // Another width (a turned tablet): what moved has no way to go on.
    if (_width != 0 && _width != width) {
      _under = null;
      _veil = false;
      _rest();
    }
    _width = width;
    final row = math.min(width, ResponsiveFrame.maxWidth) - 2 * _side;
    final disc = NavBarShell.pill.width + 2 * _discSide;
    final count = widget.items.length;
    var shares = 0;
    for (var i = 0; i < count; i++) {
      if (i != widget.discSlot) shares += _flex(i);
    }
    final share = math.max(0.0, row - disc) / math.max(1, shares);
    final middles = <double>[];
    var at = (width - row) / 2;
    _slot = double.infinity;
    for (var i = 0; i < count; i++) {
      final own = i == widget.discSlot ? disc : share * _flex(i);
      middles.add(at + own / 2);
      at += own;
      if (i != widget.discSlot) _slot = math.min(_slot, own);
    }
    _middles = middles;
  }

  @override
  Widget build(BuildContext context) => StaysPut(
    child: LayoutBuilder(
      builder: (context, box) {
        _measure(box.maxWidth);
        return _bar(context);
      },
    ),
  );

  Widget _bar(BuildContext context) {
    final pal = context.pal;
    final motion = Motion.of(context);
    // The design's bar is 98px: a 64px tab row over the 34px iOS home
    // indicator. On a real handset the gesture bar sits under it, so the
    // safe-area inset is added rather than baked in.
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    final below = inset > 0 ? inset : 10.0;
    final height = NavBarShell.tabs + below;
    final screen = MediaQuery.sizeOf(context).height;
    final selected = _selected;
    final under = _under;
    // The tab that is lit: the one under the finger, or the page's own.
    final lit = under == null || _away ? selected : under;

    return Stack(
      // The veil and the name reach over the page above the bar.
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: screen,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: AnimatedOpacity(
                key: const ValueKey('nav-veil'),
                opacity: _veil ? 0.94 : 0,
                duration: motion.fade,
                child: under == null && !_veil && !_moves
                    ? const SizedBox.shrink()
                    : SlideVeil(
                        pill: _pill,
                        centres: _middles,
                        marks: [
                          for (final (i, item) in widget.items.indexed)
                            (
                              icon: i == widget.discSlot ? null : item.icon,
                              word: widget.disc,
                            ),
                        ],
                        // Its own page's still, while the veil goes.
                        from: _from ?? -1,
                        under: under ?? selected ?? 0,
                        still: motion.reduced,
                        below: height,
                      ),
              ),
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: pal.background,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadius.sheet),
            ),
            border: Border(top: BorderSide(color: pal.line)),
          ),
          child: Padding(
            padding: EdgeInsets.only(bottom: below),
            child: RawGestureDetector(
              excludeFromSemantics: true,
              behavior: HitTestBehavior.translucent,
              gestures: {
                _Slide: GestureRecognizerFactoryWithHandlers<_Slide>(
                  _Slide.new,
                  (slide) => slide
                    ..onStart = _slideStarts
                    ..onUpdate = ((details) => _slidesTo(details.localPosition))
                    ..onEnd = ((_) => slide.taken ? _letGo() : _slideEnds())
                    ..onCancel = _letGo,
                ),
              },
              child: SizedBox(
                height: NavBarShell.tabs,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (under != null &&
                        selected != null &&
                        selected != widget.discSlot)
                      _behind(
                        _middles[selected],
                        // Where the page still is, while the pill is away.
                        DecoratedBox(
                          key: const ValueKey('nav-stays'),
                          decoration: BoxDecoration(
                            color: pal.pressed,
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    if (_moves || selected != widget.discSlot) _marker(pal),
                    Positioned.fill(child: _row(lit)),
                  ],
                ),
              ),
            ),
          ),
        ),
        // The name of the tab under the finger.
        Positioned(
          left: 0,
          right: 0,
          bottom: height + 6,
          height: 96,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: AnimatedOpacity(
                key: const ValueKey('nav-name'),
                opacity: under == null ? 0 : 1,
                duration: motion.fade,
                child: under == null
                    ? const SizedBox.shrink()
                    : SlideName(
                        _away
                            ? t('Let go to stay')
                            : under == widget.discSlot
                            ? widget.disc
                            : widget.items[under].label,
                        pill: _pill,
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Positioned _behind(double middle, Widget child, {double longer = 0}) {
    // Smaller rather than clipped on a very narrow phone.
    final wide = math.min(NavBarShell.mark.width, _slot) + longer;
    return Positioned(
      left: middle - wide / 2,
      top: (NavBarShell.tabs - NavBarShell.mark.height) / 2,
      width: wide,
      height: NavBarShell.mark.height,
      child: IgnorePointer(child: child),
    );
  }

  /// The selected tab's pill, wherever it is.
  Widget _marker(AppPalette pal) => ListenableBuilder(
    listenable: _pill,
    builder: (context, _) {
      final at = _moves ? _pill.x : _place;
      if (at == null) return const SizedBox.shrink();
      return _behind(
        at,
        DecoratedBox(
          key: const ValueKey('nav-pill'),
          decoration: BoxDecoration(
            color: pal.selectedFill,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: pal.selectedEdge, width: 1.5),
          ),
        ),
        longer: _moves ? _pill.stretch : 0,
      );
    },
  );

  // Edge to edge on a tablet; its slots keep the column's width, centred
  // (v1.12.43).
  Widget _row(int? lit) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: ResponsiveFrame.maxWidth),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: _side, vertical: 4),
        child: Row(
          children: [
            for (final (i, item) in widget.items.indexed)
              if (i == widget.discSlot)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: _discSide),
                  child: _lit(
                    _CentreControl(
                      label: widget.disc,
                      semantics: widget.discLabel ?? widget.disc,
                      active: widget.discActive,
                      ringed: lit == i,
                      beats: widget.beats,
                      onTap: () => _tapped(i),
                    ),
                  ),
                )
              else
                Expanded(
                  flex: _flex(i),
                  child: _NavItem(
                    item: item,
                    lit: lit == i,
                    onTap: () => _tapped(i),
                    position: i + 1,
                    of: widget.items.length,
                  ),
                ),
          ],
        ),
      ),
    ),
  );
}

/// A finger that goes sideways: sooner a slide than on a list, because a tap
/// here is short.
class _Slide extends HorizontalDragGestureRecognizer {
  _Slide() {
    gestureSettings = const DeviceGestureSettings(
      touchSlop: NavBarShell.slideAfter,
    );
  }

  /// The phone took the finger away (its own back swipe, a call): that is the
  /// end of the slide as well, but nothing was chosen.
  bool taken = false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    taken = false;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerCancelEvent) taken = true;
    super.handleEvent(event);
  }
}

/// The resident's bar.
///
/// Each tab is its own route rather than a page in an IndexedStack, because
/// that is how the rest of the app already navigates. Switching clears the
/// stack, so tabs never pile up behind each other and Back never walks you
/// through five tabs to leave the app — even when the bar was reached on a
/// pushed screen (Hotlines from the help centre, say). The page flows in from
/// the side its tab lies on ([TabRoute], v2.0.9).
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
    final from = _NavBarShellState._bars.lastOrNull?._selected;
    Navigator.of(context).pushAndRemoveUntil(
      TabRoute<void>(
        page: tab.build,
        // After a slide the page comes up from under the veil, in its place.
        side: from == null || TabFlow.veiled ? 0 : (tab.index - from).sign,
        duration: TabFlow.of(context),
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
      // It beats on every tab, its own included (25 Dec 2026).
      beats: true,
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
    required this.lit,
    required this.onTap,
    required this.position,
    required this.of,
  });

  final NavBarItem item;

  /// The pill is on it: it is selected, or under a sliding finger.
  final bool lit;
  final VoidCallback onTap;

  /// Where the tab sits among the bar's destinations, for "tab 2 of 5".
  final int position;
  final int of;

  @override
  Widget build(BuildContext context) {
    // Bright on the pill, grey elsewhere — a filled glyph in both states, so
    // selection never rests on colour alone: the pill and its edge say it
    // too.
    final color = lit ? context.pal.onBackground : context.pal.label;
    return Semantics(
      button: true,
      selected: item.selected,
      label: t('{tab}, tab {n} of {of}', {
        'tab': t(item.label),
        'n': position,
        'of': of,
      }),
      // The tap has to be on this node: excluding the children's semantics
      // also drops the InkResponse's tap, and TalkBack's double-tap needs it.
      onTap: onTap,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 36,
        highlightColor: context.pal.pressed,
        splashColor: context.pal.pressed,
        child: SizedBox(
          height: NavBarShell.tabs - 8,
          child: Center(
            child: TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: color),
              duration: Motion.of(context).fade,
              builder: (_, shade, _) =>
                  AppIcon(item.icon, size: 24, color: shade ?? color),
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
    required this.ringed,
    required this.beats,
    required this.onTap,
  });

  final String label;
  final String semantics;

  /// Its own screen is showing.
  final bool active;

  /// It wears the white edge and ring: on its own screen, and under a sliding
  /// finger.
  final bool ringed;
  final bool beats;
  final VoidCallback onTap;

  /// How much it swells with a beat, and how far the waves go.
  static const double _swell = 0.09;
  static const double _waves = 16;

  @override
  Widget build(BuildContext context) {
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
          // The beat repaints this control only, not the page behind it.
          child: RepaintBoundary(
            child: SizedBox.fromSize(
              size: size,
              child: SosBeat(
                beating: beats,
                builder: (context, beat) => Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    // The rings sit outside the pill's box, so the bar's
                    // layout is the same whichever screen is showing.
                    if (beats)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            key: const ValueKey('nav-waves'),
                            painter: SosWaves(
                              beat: beat,
                              color: context.pal.accent,
                              far: _waves,
                              radius: size.height / 2,
                              still: Motion.of(context).reduced,
                            ),
                          ),
                        ),
                      ),
                    _ring(context),
                    SosSwell(beat: beat, by: _swell, child: _face(context)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _ring(BuildContext context) => Positioned(
    left: -8,
    top: -8,
    right: -8,
    bottom: -8,
    child: IgnorePointer(
      child: AnimatedOpacity(
        key: const ValueKey('nav-disc-ring'),
        opacity: ringed ? 1 : 0,
        duration: Motion.of(context).fade,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            // color/text/primary, as the edge below.
            border: Border.all(color: context.pal.onBackground, width: 2),
          ),
        ),
      ),
    ),
  );

  Widget _face(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: AppColors.accentGradient,
      borderRadius: BorderRadius.circular(22),
      border: ringed
          ? Border.all(color: context.pal.onBackground, width: 3)
          : null,
      // Effect/Glow · SOS: #FF9066 at 30%, 14 blur, both themes.
      boxShadow: [
        BoxShadow(
          color: AppColors.gradientStart.withValues(alpha: 0.3),
          blurRadius: 14,
        ),
      ],
    ),
    child: SizedBox.fromSize(
      size: NavBarShell.pill,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          // Type/Button large on the gradient, which both themes share — so
          // the dark-brown ink, not a palette's.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, style: AppText.actionRun),
          ),
        ),
      ),
    ),
  );
}
