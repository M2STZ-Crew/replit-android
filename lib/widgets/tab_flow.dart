import 'package:flutter/material.dart';

import '../theme.dart';
import 'motion.dart';

/// How one tab's page takes over from another's (v2.0.9; 25 Dec 2026,
/// answered: "Pages flow"): it fades in over the page before it and glides the
/// last bit from the side its tab lies on, while the bar stays where it is.
///
/// The citizen's tabs are routes ([TabRoute]); a coordinator's and a
/// responder's live side by side in their shell ([TabStack]). Both move the
/// same. With animations removed the page is simply there.
abstract final class TabFlow {
  static const Duration duration = Duration(milliseconds: 220);

  /// How far to the side a page starts.
  static const double glide = 28;

  /// A finger slid along the bar and the page is already veiled: what comes
  /// next is uncovered with the veil and does not move by itself.
  static bool veiled = false;

  static Duration of(BuildContext context) =>
      Motion.of(context).reduced ? Duration.zero : duration;
}

/// A tab's page moving in, and how far it still has to go: the bar on it moves
/// the other way ([StaysPut]).
class _Moving extends InheritedWidget {
  const _Moving({required this.shift, required super.child});

  final Animation<double> shift;

  @override
  bool updateShouldNotify(_Moving old) => old.shift != shift;
}

/// A page on its way in: [side] is 1 when its tab lies to the right of the one
/// before, -1 to the left, 0 when there is no telling.
class TabEntrance extends StatelessWidget {
  const TabEntrance({
    super.key,
    required this.animation,
    required this.side,
    required this.child,
  });

  final Animation<double> animation;
  final int side;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final shift = animation.drive(
      Tween<double>(
        begin: TabFlow.glide * side,
        end: 0,
      ).chain(CurveTween(curve: Motion.enter)),
    );
    return FadeTransition(
      opacity: animation.drive(CurveTween(curve: Curves.easeOut)),
      child: _Moving(
        shift: shift,
        child: _Shifted(shift: shift, by: 1, child: child),
      ),
    );
  }
}

/// What does not move with the page it is on: the tab bar.
class StaysPut extends StatelessWidget {
  const StaysPut({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final moving = context.dependOnInheritedWidgetOfExactType<_Moving>();
    if (moving == null) return child;
    return _Shifted(shift: moving.shift, by: -1, child: child);
  }
}

class _Shifted extends AnimatedWidget {
  const _Shifted({
    required Animation<double> shift,
    required this.by,
    required this.child,
  }) : super(listenable: shift);

  final double by;
  final Widget child;

  @override
  Widget build(BuildContext context) => Transform.translate(
    offset: Offset((listenable as Animation<double>).value * by, 0),
    child: child,
  );
}

/// The route of one of the citizen's tabs.
class TabRoute<T> extends PageRouteBuilder<T> {
  TabRoute({
    required Widget Function() page,
    required int side,
    required Duration duration,
  }) : super(
         pageBuilder: (_, _, _) => page(),
         transitionDuration: duration,
         reverseTransitionDuration: Duration.zero,
         transitionsBuilder: (_, animation, _, child) =>
             TabEntrance(animation: animation, side: side, child: child),
       );
}

/// A staff shell's tabs side by side: each keeps its place while another is
/// shown, as in an [IndexedStack], and the one that is opened flows in.
class TabStack extends StatefulWidget {
  const TabStack({super.key, required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  State<TabStack> createState() => _TabStackState();
}

class _TabStackState extends State<TabStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _in =
      AnimationController(vsync: this, value: 1, duration: TabFlow.duration)
        ..addStatusListener((status) {
          if (status.isCompleted && mounted) setState(() => _leaving = null);
        });

  /// The tab under the one coming in, until it is covered.
  int? _leaving;
  int _side = 0;

  @override
  void didUpdateWidget(TabStack old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    if (TabFlow.veiled || Motion.of(context).reduced) {
      _leaving = null;
      _in.value = 1;
      return;
    }
    _leaving = old.index;
    _side = (widget.index - old.index).sign;
    _in.forward(from: 0);
  }

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      // The one coming in lies on top of the one it covers; both keep their
      // key, so neither loses its place.
      for (final i in _order())
        KeyedSubtree(
          key: ValueKey(i),
          child: Offstage(
            offstage: i != widget.index && i != _leaving,
            child: IgnorePointer(
              ignoring: i != widget.index,
              child: TickerMode(
                enabled: i == widget.index,
                child: TabEntrance(
                  animation: i == widget.index
                      ? _in
                      : const AlwaysStoppedAnimation(1),
                  side: _side,
                  child: ColoredBox(
                    color: context.pal.background,
                    child: widget.children[i],
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );

  Iterable<int> _order() sync* {
    for (var i = 0; i < widget.children.length; i++) {
      if (i != widget.index) yield i;
    }
    yield widget.index;
  }
}
