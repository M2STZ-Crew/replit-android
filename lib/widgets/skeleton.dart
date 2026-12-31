import 'dart:async';

import 'package:flutter/material.dart';

import '../i18n/i18n.dart';
import '../theme.dart';
import 'app_icons.dart';
import 'coordinator_kit.dart';
import 'design.dart';

/// Quiet shapes where something is coming, with a light passing over them
/// (Figma Skeleton 1168:3788).
///
/// 13 November 2026: "create a skeleton loading on that map screen in
/// citizen" (answered: on the map; every other screen keeps the splash's
/// loader, LoadingView). Figma's Loading frames since draw one on the lists of
/// Duty, Runs, the Queue and Responders too; the rest keep LoadingView.
///
/// The [child] is the shapes alone, in any solid colour: the light paints
/// them, so a card's surface goes underneath ([SkeletonList]). With reduced
/// motion there is no light (Motion=Static). A screen reader hears the
/// [label] once, never the shapes.
class SkeletonShimmer extends StatefulWidget {
  const SkeletonShimmer({super.key, required this.child, this.label});

  /// The placeholder shapes ([SkeletonBar]s).
  final Widget child;

  /// What is loading, for a screen reader.
  final String? label;

  /// One pass of the light, left to right.
  static const Duration period = Duration(milliseconds: 1200);

  @override
  State<SkeletonShimmer> createState() => _SkeletonShimmerState();
}

class _SkeletonShimmerState extends State<SkeletonShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _light = AnimationController(
    vsync: this,
    duration: SkeletonShimmer.period,
  );

  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_still) {
      _light.stop();
    } else if (!_light.isAnimating) {
      _light.repeat();
    }
  }

  @override
  void dispose() {
    _light.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final shapes = ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _light,
        child: widget.child,
        builder: (context, child) {
          // The band: a fifth of the width to each side of its middle, from
          // just off the left edge to just off the right.
          const half = 0.2;
          final at = _light.value * (1 + 2 * half) - half;
          return ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (bounds) => LinearGradient(
              colors: [
                pal.skeleton,
                _still ? pal.skeleton : pal.skeletonLight,
                pal.skeleton,
              ],
              stops: [
                (at - half).clamp(0.0, 1.0),
                at.clamp(0.0, 1.0),
                (at + half).clamp(0.0, 1.0),
              ],
            ).createShader(bounds),
            child: child,
          );
        },
      ),
    );
    final label = widget.label;
    return label == null
        ? shapes
        : Semantics(label: label, liveRegion: true, child: shapes);
  }
}

/// One placeholder shape inside a [SkeletonShimmer]: a rounded bar, half its
/// height round unless [radius] says otherwise.
class SkeletonBar extends StatelessWidget {
  const SkeletonBar({
    super.key,
    required this.width,
    this.height = 10,
    this.radius,
  });

  final double width;
  final double height;
  final double? radius;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(radius ?? height / 2),
    ),
  );
}

/// What a skeleton stands in for (Figma's Type): a List row, or an Area card
/// as tall as the one that replaces it.
class SkeletonShape {
  const SkeletonShape.row() : card = false, height = 66;
  const SkeletonShape.card([this.height = 136]) : card = true;

  final bool card;
  final double height;

  double get _radius => card ? AppRadius.panel : AppRadius.card;

  Widget _surface(AppPalette pal) => Container(
    height: height,
    decoration: BoxDecoration(
      color: pal.surface,
      borderRadius: BorderRadius.circular(_radius),
    ),
  );

  /// The shapes on it. On a phone too narrow for them they run under the
  /// card's edge, as the text they stand in for would wrap.
  Widget _blocks() => SizedBox(
    height: height,
    child: ClipRect(
      child: Padding(
        padding: card
            ? const EdgeInsets.all(16)
            : const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: OverflowBox(
          alignment: AlignmentDirectional.topStart,
          maxWidth: double.infinity,
          maxHeight: double.infinity,
          child: card ? _cardBlocks : _rowBlocks,
        ),
      ),
    ),
  );

  static const Widget _rowBlocks = Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      SkeletonBar(width: 40, height: 40, radius: 8),
      SizedBox(width: 12),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SkeletonBar(width: 180, height: 12),
          SizedBox(height: 8),
          SkeletonBar(width: 120),
        ],
      ),
    ],
  );

  static const Widget _cardBlocks = Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SkeletonBar(width: 72, height: 22),
          SizedBox(width: 8),
          SkeletonBar(width: 56, height: 22),
        ],
      ),
      SizedBox(height: 12),
      SkeletonBar(width: 240, height: 16),
      SizedBox(height: 10),
      SkeletonBar(width: 180),
      SizedBox(height: 12),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SkeletonBar(width: 64, height: 22),
          SizedBox(width: 8),
          SkeletonBar(width: 64, height: 22),
          SizedBox(width: 8),
          SkeletonBar(width: 88, height: 22),
        ],
      ),
    ],
  );
}

/// A list on its way: its [shapes] in the order of what replaces them, [gap]
/// apart, shimmering as one and announced once as [label] (Figma: "announce
/// Loading once and mark the region busy"). The surfaces are drawn under the
/// light, so only the shapes shimmer ("clipped to blocks").
class SkeletonList extends StatelessWidget {
  const SkeletonList({
    super.key,
    required this.label,
    this.shapes = const [
      SkeletonShape.row(),
      SkeletonShape.row(),
      SkeletonShape.row(),
      SkeletonShape.row(),
    ],
    this.gap = 12,
  });

  final String label;
  final List<SkeletonShape> shapes;
  final double gap;

  Widget _stack(Widget Function(SkeletonShape) draw) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, shape) in shapes.indexed) ...[
        if (i > 0) SizedBox(height: gap),
        draw(shape),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      _stack((shape) => shape._surface(context.pal)),
      SkeletonShimmer(label: label, child: _stack((shape) => shape._blocks())),
    ],
  );
}

/// A list that did not load, as Figma's Error frames draw it: what failed,
/// what to do, and Try again, which says so while it is asking.
class ListLoadError extends StatefulWidget {
  const ListLoadError({
    super.key,
    required this.onRetry,
    this.title,
    this.retryKey,
    this.gap = 12,
  });

  final Future<void> Function() onRetry;

  /// What did not load; "Couldn't load this list" when null.
  final String? title;

  /// The button's key, for tests.
  final Key? retryKey;
  final double gap;

  @override
  State<ListLoadError> createState() => _ListLoadErrorState();
}

class _ListLoadErrorState extends State<ListLoadError> {
  bool _asking = false;

  Future<void> _retry() async {
    setState(() => _asking = true);
    try {
      await widget.onRetry();
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      InlineAlert(
        tone: AlertTone.danger,
        title: widget.title ?? t("Couldn't load this list"),
        body: t('Check your connection, then try again.'),
        icon: AppIcons.warning,
      ),
      SizedBox(height: widget.gap),
      AppButton.secondary(
        t('Try again'),
        key: widget.retryKey,
        run: true,
        busy: _asking,
        busyLabel: t('Loading…'),
        onPressed: _asking ? null : () => unawaited(_retry()),
      ),
    ],
  );
}

/// [ListLoadError] as all a tab has to show, under its header.
class TabLoadError extends StatelessWidget {
  const TabLoadError({super.key, required this.title, required this.onRetry});

  final String title;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => ListView(
    padding: EdgeInsets.fromLTRB(
      24,
      8,
      24,
      MediaQuery.paddingOf(context).bottom + 24,
    ),
    children: [ListLoadError(title: title, onRetry: onRetry)],
  );
}
