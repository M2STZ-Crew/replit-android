import 'package:flutter/material.dart';

import '../alerts/touch.dart';
import '../theme.dart';

/// What went wrong after a press, said on the page rather than in a message:
/// a buzz as it comes up, and again when it says something else, as a message
/// that something failed has one (v2.0.9, "Same feel everywhere"; `Toasts`).
class FeltProblem extends StatefulWidget {
  const FeltProblem(this.why, {super.key, required this.child});

  final String why;
  final Widget child;

  @override
  State<FeltProblem> createState() => _FeltProblemState();
}

class _FeltProblemState extends State<FeltProblem> {
  @override
  void initState() {
    super.initState();
    Touch.problem();
  }

  @override
  void didUpdateWidget(FeltProblem old) {
    super.didUpdateWidget(old);
    if (old.why != widget.why) Touch.problem();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// A list that is read again when it is pulled down. It looks the same on
/// every page, and ticks as it is let go of and the reading starts (v2.0.9).
class PullToRefresh extends StatelessWidget {
  const PullToRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
  });

  final RefreshCallback onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    color: context.pal.accent,
    backgroundColor: context.pal.surfaceSolid,
    onRefresh: () {
      Touch.tick();
      return onRefresh();
    },
    child: child,
  );
}
