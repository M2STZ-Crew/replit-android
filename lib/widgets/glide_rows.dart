import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../theme.dart';
import 'motion.dart';

/// Which of a changing set of things are new to the person looking at it.
class Arrivals {
  /// Every one there ever was here: one that goes and comes back is no news.
  Set<Object>? _known;
  final Set<Object> _fresh = {};

  /// What there is now, or null while it is still being read. The first
  /// answer is how things are, not news.
  void tell(Iterable<Object>? ids) {
    if (ids == null) return;
    final now = ids.toSet();
    final known = _known;
    if (known == null) {
      _known = now;
      return;
    }
    _fresh
      ..retainAll(now)
      ..addAll(now.difference(known));
    known.addAll(now);
  }

  /// True once for each new one: its moment to show that it is.
  bool take(Object id) => _fresh.remove(id);
}

/// A list whose rows glide (v2.0.9; 25 Dec 2026, answered: "Lists glide"). A
/// row that moves up or down because the order changed glides to its new
/// place; a new one slides in and glows once.
///
/// Put it around a ListView or a Column and a [GlideRow] around each row. A
/// ListView needs `addRepaintBoundaries: false`, or a row is moved without
/// being told: each [GlideRow] brings a boundary of its own.
class GlideRows extends StatefulWidget {
  const GlideRows({
    super.key,
    required this.ids,
    this.arrivals,
    required this.child,
  });

  /// The ids of the rows that can be new; null while they are being read. A
  /// row that is always there, as a heading, needs no mention.
  final List<Object>? ids;

  /// What is new, for a list that is not always up: its keeper goes on
  /// telling it, and a row that came meanwhile glows when it is first seen.
  final Arrivals? arrivals;
  final Widget child;

  @override
  State<GlideRows> createState() => _GlideRowsState();
}

class _GlideRowsState extends State<GlideRows> {
  late final _Glide _glide = _Glide(widget.arrivals ?? Arrivals());

  @override
  void initState() {
    super.initState();
    _glide.tell(widget.ids);
  }

  @override
  void didUpdateWidget(GlideRows old) {
    super.didUpdateWidget(old);
    if (_glide.tell(widget.ids)) {
      _glide.changed = SchedulerBinding.instance.currentFrameTimeStamp;
    }
  }

  @override
  Widget build(BuildContext context) => _GlideScope(
    glide: _glide,
    child: _GlideArea(glide: _glide, child: widget.child),
  );
}

/// One row of a [GlideRows], told apart by its [id].
class GlideRow extends StatelessWidget {
  GlideRow({
    required this.id,
    required this.child,
    this.radius = AppRadius.card,
  }) : super(key: ValueKey(('glide', id)));

  final Object id;
  final Widget child;

  /// The row's corners, which its glow follows.
  final double radius;

  static const Duration glide = Duration(milliseconds: 320);
  static const Duration entrance = Duration(milliseconds: 420);
  static const Duration glow = Duration(milliseconds: 1500);

  @override
  Widget build(BuildContext context) {
    final glide = context.dependOnInheritedWidgetOfExactType<_GlideScope>();
    if (glide == null || Motion.of(context).reduced) return child;
    return _GlideBox(
      glide: glide.glide,
      id: id,
      radius: radius,
      tone: context.pal.accent,
      child: RepaintBoundary(child: child),
    );
  }
}

/// What a list knows of its rows between one frame and the next.
class _Glide {
  _Glide(this.arrivals);

  final Arrivals arrivals;
  final Map<Object, _Place> places = {};
  RenderBox? area;
  List<Object> _ids = const [];

  /// The frame in which the rows, or their order, last changed.
  Duration? changed;

  /// True when these are not the rows, or not the order, of last time.
  bool tell(List<Object>? ids) {
    arrivals.tell(ids);
    if (ids == null || listEquals(ids, _ids)) return false;
    final now = ids.toSet();
    for (final gone in _ids) {
      if (!now.contains(gone)) places.remove(gone);
    }
    _ids = ids;
    return true;
  }
}

/// Where a row lies, and what it is doing about it.
class _Place {
  /// In its list, scrolled or not; and in the part of it on screen.
  ({double list, double screen})? at;

  /// How far from its place it was when it started to glide, and when.
  double from = 0;
  Duration? left;

  /// When a new one was first seen.
  Duration? entered;

  static double _done(Duration? since, Duration now, Duration whole) {
    if (since == null) return 1;
    return ((now - since).inMicroseconds / whole.inMicroseconds).clamp(0, 1);
  }

  double gliding(Duration now) => _done(left, now, GlideRow.glide);
  double entering(Duration now) => _done(entered, now, GlideRow.entrance);
  double glowing(Duration now) => _done(entered, now, GlideRow.glow);

  double shift(Duration now) =>
      from * (1 - Motion.standard.transform(gliding(now)));
}

class _GlideScope extends InheritedWidget {
  const _GlideScope({required this.glide, required super.child});

  final _Glide glide;

  @override
  bool updateShouldNotify(_GlideScope old) => old.glide != glide;
}

/// The box a list's rows are measured in when nothing in it scrolls.
class _GlideArea extends SingleChildRenderObjectWidget {
  const _GlideArea({required this.glide, super.child});

  final _Glide glide;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGlideArea(glide);
}

class _RenderGlideArea extends RenderProxyBox {
  _RenderGlideArea(this.glide);

  final _Glide glide;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    glide.area = this;
  }

  @override
  void detach() {
    if (glide.area == this) glide.area = null;
    super.detach();
  }
}

class _GlideBox extends SingleChildRenderObjectWidget {
  const _GlideBox({
    required this.glide,
    required this.id,
    required this.radius,
    required this.tone,
    super.child,
  });

  final _Glide glide;
  final Object id;
  final double radius;
  final Color tone;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGlide(glide, id, radius, tone);

  @override
  void updateRenderObject(BuildContext context, _RenderGlide renderObject) {
    renderObject
      ..glide = glide
      ..id = id
      ..radius = radius
      ..tone = tone;
  }
}

/// Paints a row on its way to where it was laid out. It is told of a move the
/// moment it is painted, so the first frame already shows it where it was.
class _RenderGlide extends RenderProxyBox {
  _RenderGlide(this.glide, this.id, this.radius, this.tone);

  _Glide glide;
  Object id;
  double radius;
  Color tone;

  /// Has been on screen. One that only now scrolls into view knows where it
  /// was long ago, and has nothing to glide from.
  bool _seen = false;
  int? _next;

  @override
  void detach() {
    if (_next case final next?) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(next);
      _next = null;
    }
    super.detach();
  }

  ({double list, double screen})? _find() {
    final area = glide.area;
    if (area == null || !area.attached) return null;
    RenderObject below = this;
    var node = parent;
    while (node != null && node != area) {
      if (node is RenderAbstractViewport) {
        final screen = _topIn(node);
        return (
          list: node is RenderViewportBase
              ? screen + node.offset.pixels
              : _topIn(below),
          screen: screen,
        );
      }
      below = node;
      node = node.parent;
    }
    if (node == null) return null;
    final top = _topIn(area);
    return (list: top, screen: top);
  }

  double _topIn(RenderObject frame) =>
      MatrixUtils.transformPoint(getTransformTo(frame), Offset.zero).dy;

  @override
  void paint(PaintingContext context, Offset offset) {
    final now = SchedulerBinding.instance.currentFrameTimeStamp;
    final place = glide.places.putIfAbsent(id, _Place.new);
    if (_find() case final at?) {
      final last = place.at;
      if (last == null) {
        if (glide.arrivals.take(id)) place.entered = now;
      } else if ((_seen || glide.changed == now) &&
          (last.list - at.list).abs() > 0.5 &&
          (last.screen - at.screen).abs() > 0.5) {
        // Never from further off than the list is tall.
        final most = glide.area!.size.height;
        place
          ..from = (last.list + place.shift(now) - at.list).clamp(-most, most)
          ..left = now;
      }
      place.at = at;
      _seen = true;
    }

    final entering = place.entering(now);
    final glowing = place.glowing(now);
    final gliding = place.gliding(now);
    final where =
        offset +
        Offset(
          -40 * (1 - Motion.enter.transform(entering)),
          gliding < 1 ? place.shift(now) : 0,
        );
    if (entering < 1) {
      layer = context.pushOpacity(
        where,
        (255 * Curves.easeOut.transform(entering)).round(),
        super.paint,
        oldLayer: layer as OpacityLayer?,
      );
    } else {
      layer = null;
      super.paint(context, where);
    }
    if (glowing < 1) _glow(context.canvas, where & size, glowing);
    if (entering < 1 || glowing < 1 || gliding < 1) _again();
  }

  /// A ring that comes and goes once along the edge of a new row: inside it,
  /// where a list that ends at its rows' edges cannot cut it off.
  void _glow(Canvas canvas, Rect row, double done) {
    final strength = done < 1 / 3 ? done * 3 : 1 - (done - 1 / 3) * 1.5;
    if (strength <= 0) return;
    final width = 3 * strength;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        row.deflate(width / 2),
        Radius.circular(math.max(0, radius - width / 2)),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = tone.withValues(alpha: strength),
    );
  }

  void _again() {
    _next ??= SchedulerBinding.instance.scheduleFrameCallback((_) {
      _next = null;
      if (attached) markNeedsPaint();
    });
  }
}

/// Something new on a map drops in, once (v2.0.9; answered: "New fires drop
/// in"). Told by [Arrivals], so that panning back to it is not another drop.
class DropIn extends StatefulWidget {
  const DropIn({
    super.key,
    required this.id,
    required this.arrivals,
    required this.child,
  });

  final Object id;
  final Arrivals arrivals;
  final Widget child;

  @override
  State<DropIn> createState() => _DropInState();
}

class _DropInState extends State<DropIn> with SingleTickerProviderStateMixin {
  AnimationController? _fall;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _look();
  }

  @override
  void didUpdateWidget(DropIn old) {
    super.didUpdateWidget(old);
    _look();
  }

  void _look() {
    if (_fall != null || !widget.arrivals.take(widget.id)) return;
    if (Motion.of(context).reduced) return;
    _fall = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..forward();
  }

  @override
  void dispose() {
    _fall?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fall = _fall;
    if (fall == null) return widget.child;
    return AnimatedBuilder(
      animation: fall,
      builder: (context, child) {
        final t = fall.value;
        // Down for the first 70 %, squashed as it lands, then itself again.
        final down = Curves.easeIn.transform((t / 0.7).clamp(0, 1));
        final settle = Curves.easeOut.transform(((t - 0.7) / 0.3).clamp(0, 1));
        final wide = t < 0.7 ? 0.6 + 0.55 * down : 1.15 - 0.15 * settle;
        final tall = t < 0.7 ? 0.6 + 0.25 * down : 0.85 + 0.15 * settle;
        return Opacity(
          opacity: down,
          child: Transform.translate(
            offset: Offset(0, -70 * (1 - down)),
            child: Transform.scale(
              scaleX: wide,
              scaleY: tall,
              alignment: Alignment.bottomCenter,
              child: child,
            ),
          ),
        );
      },
      child: widget.child,
    );
  }
}
