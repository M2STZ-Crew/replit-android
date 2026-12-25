import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme.dart';
import 'design.dart';

/// What moves when a finger slides along the tab bar (v2.0.9; 25 Dec 2026:
/// "Tab Scrubbing / Scrubbable Tab Bar while maintaining the ui of the
/// navigation tab"): the pill, the name over it, and the page making room for
/// the one to come. The bar itself, and what a slide does, is in
/// app_nav_bar.dart.

/// The pill on its way along the bar: pulled to where it should be by a
/// spring, and longer the faster it goes.
class SlidePill extends ChangeNotifier {
  /// Its middle, in the bar's own px, and how fast it moves (px a second).
  double x = 0;
  double speed = 0;

  /// It settles in about a quarter of a second, a little past its place first.
  static const double _pull = 446;
  static const double _drag = 28.7;

  /// The most it grows.
  static const double _longest = 34;

  double get stretch => math.min(_longest, speed.abs() * 0.025);

  bool isAt(double place) => (place - x).abs() < 0.4 && speed.abs() < 10;

  void placeAt(double place) {
    x = place;
    speed = 0;
    notifyListeners();
  }

  /// [seconds] further towards [place].
  void moveTo(double place, double seconds) {
    // In small steps: the long frames of a slow phone must not make it swing.
    var left = math.min(seconds, 0.05);
    while (left > 0) {
      final dt = math.min(left, 0.004);
      speed += (_pull * (place - x) - _drag * speed) * dt;
      x += speed * dt;
      left -= dt;
    }
    if (isAt(place)) {
      x = place;
      speed = 0;
    }
    notifyListeners();
  }
}

/// Where [x] is among the tabs whose middles are [centres]: 1 on the second
/// one, 1.5 halfway to the third.
double placeAmong(List<double> centres, double x) {
  if (centres.length < 2 || x <= centres.first) return 0;
  for (var i = 1; i < centres.length; i++) {
    if (x <= centres[i]) {
      return i - 1 + (x - centres[i - 1]) / (centres[i] - centres[i - 1]);
    }
  }
  return centres.length - 1;
}

/// What stands for a tab over the page while a finger is on it: its glyph, or
/// the centre control's word.
typedef SlideMark = ({IconData? icon, String word});

/// Over the page while the finger is on another tab: the ground colour, and
/// that tab's mark, large and dim. A mark comes in from the side its tab lies
/// on, as the page itself will.
class SlideVeil extends StatelessWidget {
  const SlideVeil({
    super.key,
    required this.pill,
    required this.centres,
    required this.marks,
    required this.from,
    required this.under,
    required this.still,
    this.below = 0,
  });

  final SlidePill pill;
  final List<double> centres;
  final List<SlideMark> marks;

  /// The tab whose page this is: it has no mark, the page is there.
  final int from;

  /// The tab under the finger.
  final int under;

  /// With animations removed: its mark only, in its place.
  final bool still;

  /// The bar's height: the marks are in the middle of what is above it.
  final double below;

  static const double _apart = 90;

  @override
  Widget build(BuildContext context) {
    final color = context.pal.onBackground.withValues(alpha: 0.28);
    return ColoredBox(
      color: context.pal.background,
      child: Padding(
        padding: EdgeInsets.only(bottom: below),
        child: ListenableBuilder(
          listenable: pill,
          builder: (context, _) {
            final place = still
                ? under.toDouble()
                : placeAmong(centres, pill.x);
            return Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                for (final (i, mark) in marks.indexed)
                  if (i != from && (i - place).abs() < 0.8)
                    Transform.translate(
                      offset: Offset((i - place) * _apart, 0),
                      child: _mark(
                        mark,
                        color.withValues(
                          alpha: color.a * (1 - (i - place).abs() / 0.8),
                        ),
                      ),
                    ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _mark(SlideMark mark, Color color) {
    final icon = mark.icon;
    if (icon != null) return AppIcon(icon, size: 76, color: color);
    return Text(
      mark.word,
      style: AppText.display.copyWith(
        fontSize: 44,
        letterSpacing: 1.8,
        color: color,
      ),
    );
  }
}

/// The name of the tab under the finger, over the pill and along with it. It
/// stays on the screen at both ends of the bar.
class SlideName extends StatelessWidget {
  const SlideName(this.name, {super.key, required this.pill});

  final String name;
  final SlidePill pill;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return CustomSingleChildLayout(
      delegate: _OverPill(pill),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: pal.onBackground,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Text(
            name,
            maxLines: 1,
            style: AppText.rowTitleLg.copyWith(color: pal.background),
          ),
        ),
      ),
    );
  }
}

class _OverPill extends SingleChildLayoutDelegate {
  _OverPill(this.pill) : super(relayout: pill);

  final SlidePill pill;

  static const double _edge = 8;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints box) => BoxConstraints(
    maxWidth: math.max(0, box.maxWidth - 2 * _edge),
    maxHeight: box.maxHeight,
  );

  @override
  Offset getPositionForChild(Size size, Size child) => Offset(
    clampDouble(
      pill.x - child.width / 2,
      _edge,
      math.max(_edge, size.width - child.width - _edge),
    ),
    size.height - child.height,
  );

  @override
  bool shouldRelayout(_OverPill old) => old.pill != pill;
}
