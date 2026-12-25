import 'package:flutter/material.dart';

import '../theme.dart';
import 'motion.dart';

/// Which page a row is on, for [RowOrigin].
class PageScope extends InheritedWidget {
  const PageScope({super.key, required this.route, required super.child});

  final PageRoute<dynamic> route;

  @override
  bool updateShouldNotify(PageScope old) => old.route != route;
}

/// The row a page was opened from (v2.0.9; 25 Dec 2026, answered: "Pages
/// flow"). The page grows out of it and goes back into it, so it is plain
/// where one came from.
///
/// A row says so as it is tapped ([mark]); the page that the tap opens in the
/// next frame takes it ([of]). A tap that opens a sheet, or a page only after
/// something was read, leaves it untaken. iPhones keep their own page slide,
/// which a finger can drag back.
class RowOrigin {
  RowOrigin._(this._row, this._page, this._was, this.radius);

  final BuildContext _row;
  final PageRoute<dynamic>? _page;
  Rect _was;
  final double radius;

  /// Its page has gone again.
  bool _over = false;

  static RowOrigin? _marked;

  /// Each page's row; a plain object for a page that came from none.
  static final Expando<Object> _rowOf = Expando();

  /// The row on a page that the page over it grew out of.
  static final Expando<RowOrigin> _openedOn = Expando();

  /// The row of [row] was tapped, and what it opens is about to come.
  static void mark(BuildContext row, {double radius = AppRadius.card}) {
    if (Motion.of(row).reduced) return;
    final rect = _rectOf(row);
    if (rect == null) return;
    final origin = _marked = RowOrigin._(
      row,
      row.getInheritedWidgetOfExactType<PageScope>()?.route,
      rect,
      radius,
    );
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (_marked == origin) _marked = null;
      })
      ..scheduleFrame();
  }

  static Rect? _rectOf(BuildContext row) {
    if (!row.mounted) return null;
    final box = row.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// The row [route] grows out of, if it does.
  static RowOrigin? of(PageRoute<dynamic> route, Animation<double> animation) {
    if (_rowOf[route] case final known?) {
      return known is RowOrigin ? known : null;
    }
    final origin = _marked;
    // A new page is laid out once out of sight, as if it were all there
    // already, before it starts to come in.
    final there = animation.isCompleted && !route.offstage;
    if (origin == null || origin._page == route || there) {
      _rowOf[route] = const Object();
      return null;
    }
    _marked = null;
    _rowOf[route] = origin;
    if (origin._page case final page?) _openedOn[page] = origin;
    animation.addStatusListener((status) {
      if (status.isDismissed) origin._over = true;
    });
    return origin;
  }

  /// Whether [route] holds still because the page over it grows out of one of
  /// its rows.
  static bool holdsStill(PageRoute<dynamic> route) {
    final origin = _openedOn[route];
    return origin != null && !origin._over;
  }

  /// Where the row is now: a list goes on moving under the page.
  Rect get rect => _was = _rectOf(_row) ?? _was;
}

/// A page growing out of its row, and shrinking back into it: a box from the
/// row's edges to the screen's, with the page in it as wide as the box is.
class GrowingPage extends StatefulWidget {
  const GrowingPage({
    super.key,
    required this.origin,
    required this.animation,
    required this.child,
  });

  final RowOrigin origin;

  /// Complete while something else moves the page: Android's back gesture.
  final Animation<double> animation;
  final Widget child;

  @override
  State<GrowingPage> createState() => _GrowingPageState();
}

class _GrowingPageState extends State<GrowingPage> {
  late CurvedAnimation _grown = _curved();

  CurvedAnimation _curved() => CurvedAnimation(
    parent: widget.animation,
    curve: Easing.emphasizedDecelerate,
    reverseCurve: Easing.emphasizedDecelerate.flipped,
  );

  @override
  void didUpdateWidget(GrowingPage old) {
    super.didUpdateWidget(old);
    if (old.animation == widget.animation) return;
    _grown.dispose();
    _grown = _curved();
  }

  @override
  void dispose() {
    _grown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final origin = widget.origin;
    final grown = _grown;
    return LayoutBuilder(
      builder: (context, box) {
        final screen = Offset.zero & box.biggest;
        return AnimatedBuilder(
          animation: grown,
          child: widget.child,
          builder: (context, page) {
            final t = grown.value;
            final growing = t < 1;
            final row = growing ? origin.rect : screen;
            final now = Rect.lerp(row, screen, t)!;
            final scale = now.width / screen.width;
            // The row's own words give way to the page's.
            final shown = Curves.easeOut.transform(
              ((t - 0.1) / 0.5).clamp(0, 1),
            );
            return CustomPaint(
              painter: growing
                  ? _Shade(
                      Colors.black.withValues(
                        alpha: (pal.isLight ? 0.18 : 0.36) * t,
                      ),
                    )
                  : null,
              child: ClipPath(
                clipBehavior: growing ? Clip.antiAlias : Clip.none,
                clipper: _Box(
                  now,
                  radius: growing ? origin.radius * (1 - t) : 0,
                ),
                child: ColoredBox(
                  color: growing
                      ? Color.lerp(
                          pal.surface,
                          pal.background,
                          t,
                        )!.withValues(alpha: (t * 8).clamp(0, 1))
                      : pal.background,
                  child: Opacity(
                    opacity: growing ? shown : 1,
                    child: Transform(
                      transform: Matrix4.identity()
                        ..translateByDouble(now.left, now.top, 0, 1)
                        ..scaleByDouble(scale, scale, 1, 1),
                      child: page,
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _Shade extends CustomPainter {
  const _Shade(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawColor(color, BlendMode.srcOver);

  @override
  bool shouldRepaint(_Shade old) => old.color != color;
}

class _Box extends CustomClipper<Path> {
  const _Box(this.rect, {required this.radius});

  final Rect rect;
  final double radius;

  @override
  Path getClip(Size size) =>
      Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));

  @override
  bool shouldReclip(_Box old) => old.rect != rect || old.radius != radius;
}
