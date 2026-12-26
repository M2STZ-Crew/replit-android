import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../alerts/touch.dart';
import '../i18n/i18n.dart';
import '../theme.dart';
import 'motion.dart';
import 'spinner.dart';

/// A touch that has to last (v2.0.9): under the SOS dial and a [HoldButton].
///
/// It starts with the finger ([onDown]). For a moment a scroll may still take
/// it over; once the finger has rested ([onRest]) it may wander over the
/// control, as a thumb does on a truck or in a panic, and only letting go or
/// sliding off ends it ([onGone]). Up to v2.0.8 a thumb that drifted 3 mm
/// lost the SOS dial.
class HoldArea extends StatefulWidget {
  const HoldArea({
    super.key,
    required this.onDown,
    this.onRest,
    required this.onGone,
    required this.child,
  });

  /// Null while it can't be held.
  final VoidCallback? onDown;

  /// The touch is the control's now, no longer a scroll's.
  final VoidCallback? onRest;

  /// Let go (`lifted`), slid off, or taken away by a scroll or by the phone:
  /// once for every [onDown], after the end of the hold too.
  final void Function(bool lifted) onGone;

  final Widget child;

  /// How long a finger has to rest before the touch is the control's.
  static const Duration rests = Duration(milliseconds: 120);

  /// How far past the edge a thumb may slide.
  static const double slack = 24;

  @override
  State<HoldArea> createState() => _HoldAreaState();
}

class _HoldAreaState extends State<HoldArea> {
  /// The finger that holds it.
  int? _finger;

  bool _over(Offset at) =>
      (Offset.zero & context.size!).inflate(HoldArea.slack).contains(at);

  void _end({bool lifted = false}) {
    if (_finger == null) return;
    _finger = null;
    widget.onGone(lifted);
  }

  @override
  void dispose() {
    // The page went; the finger may lift later.
    _finger = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    // Whatever became of the touch: no finger on the glass is no hold.
    onPointerUp: (up) {
      if (up.pointer == _finger) _end(lifted: true);
    },
    onPointerCancel: (cancel) {
      if (cancel.pointer == _finger) _end();
    },
    child: RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      gestures: {
        if (widget.onDown != null)
          _HoldRecognizer:
              GestureRecognizerFactoryWithHandlers<_HoldRecognizer>(
                () =>
                    _HoldRecognizer(duration: HoldArea.rests, debugOwner: this),
                (touch) => touch
                  ..onLongPressDown = (_) {
                    _finger = touch.primaryPointer;
                    widget.onDown?.call();
                  }
                  ..onLongPressStart = (_) {
                    if (_finger != null) widget.onRest?.call();
                  }
                  ..onLongPressMoveUpdate = (move) {
                    if (!_over(move.localPosition)) _end();
                  }
                  ..onLongPressEnd = ((_) => _end())
                  ..onLongPressCancel = _end
                  ..onLost = _end,
              ),
      },
      child: widget.child,
    ),
  );
}

/// A long press that also says when a scroll took the touch over. Flutter's
/// own keeps that to itself: in v2.0.9 a hold ran on without its finger, and
/// scrolling from the button marked a fire out.
class _HoldRecognizer extends LongPressGestureRecognizer {
  _HoldRecognizer({super.duration, super.debugOwner});

  VoidCallback? onLost;

  @override
  void rejectGesture(int pointer) {
    super.rejectGesture(pointer);
    if (pointer == primaryPointer && onLost != null) {
      invokeCallback<void>('onLost', onLost!);
    }
  }
}

/// A button that does its work once it was held for a second, in place of a
/// window that asks "Are you sure?" (v2.0.9; 25 Dec 2026, answered: "Hold to
/// confirm for crews"): fire out and reject, which can't be undone.
///
/// A fill grows across it and a hum under the thumb; let go before the end
/// and nothing was done. It takes the whole second on every phone, animations
/// removed or not. A quick tap is told how it works. A press that can't be a
/// hold, by a screen reader or a keyboard, does [onAsk]: it asks, as before.
class HoldButton extends StatefulWidget {
  const HoldButton(
    this.label, {
    super.key,
    required this.onHeld,
    this.onAsk,
    this.danger = false,
    this.busy = false,
    this.busyLabel,
  });

  /// That it is held, and what for: "Hold for fire out".
  final String label;

  /// Held to the end. Null while it can't be pressed.
  final VoidCallback? onHeld;

  /// For who can't hold it. Null does [onHeld] at once: the page it is on has
  /// asked already.
  final VoidCallback? onAsk;

  /// Red, for what is thrown away. Else the surface of a secondary button,
  /// that fills with the coral.
  final bool danger;

  /// At work on it: the fill and the words stay, behind a [Spinner].
  final bool busy;
  final String? busyLabel;

  /// How long it is held.
  static const Duration hold = Duration(seconds: 1);

  @override
  State<HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<HoldButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hold =
      AnimationController(
        vsync: this,
        duration: HoldButton.hold,
        // A second is a second: with animations removed Flutter would cut it
        // to a twentieth, and a tap would mark a fire out.
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) _done();
      });

  /// Tapped rather than held: it says how it works.
  bool _tapped = false;
  bool _focused = false;
  Timer? _later;

  bool get _enabled => widget.onHeld != null && !widget.busy;
  bool get _holding => _hold.status == AnimationStatus.forward;

  @override
  void didUpdateWidget(HoldButton old) {
    super.didUpdateWidget(old);
    // It did not work, or the page stays: ready again.
    if (old.busy && !widget.busy) _drain();
    // Taken away under the thumb: someone else marked it, say.
    if (!_enabled && _holding) {
      Touch.hush();
      _drain();
    }
  }

  @override
  void dispose() {
    _later?.cancel();
    if (_holding) Touch.hush();
    _hold.dispose();
    super.dispose();
  }

  void _start() {
    _later?.cancel();
    if (_tapped) setState(() => _tapped = false);
    _hold.forward(from: 0);
  }

  void _gone(bool lifted) {
    if (!_holding) return;
    Touch.hush();
    _drain();
    if (!lifted) return;
    setState(() => _tapped = true);
    _later = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _tapped = false);
    });
  }

  void _done() {
    Touch.held();
    widget.onHeld?.call();
    // Its page goes, or it is at work now; else it is ready again.
    _later = Timer(const Duration(milliseconds: 600), () {
      if (mounted && !widget.busy) _drain();
    });
  }

  void _drain() {
    if (Motion.of(context).reduced) {
      _hold.value = 0;
    } else {
      _hold.animateBack(
        0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  }

  void _ask() {
    Touch.firm();
    (widget.onAsk ?? widget.onHeld)?.call();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final shape = BorderRadius.circular(AppRadius.control);
    final words = widget.busy
        ? widget.busyLabel ?? widget.label
        : _tapped
        ? t('Hold for 1 second')
        : widget.label;

    // The same words twice, in the same place: over the ground, and over the
    // fill as far as it has come.
    Widget face(Color ink, BoxDecoration ground) => Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: ground.copyWith(borderRadius: shape),
      child: Center(
        heightFactor: 1,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.busy) ...[Spinner(color: ink), const SizedBox(width: 8)],
            Flexible(
              child: Text(
                words.toUpperCase(),
                maxLines: 4,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: context.type.actionRun.copyWith(color: ink),
              ),
            ),
          ],
        ),
      ),
    );

    return FocusableActionDetector(
      enabled: _enabled,
      onShowFocusHighlight: (on) => setState(() => _focused = on),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            _ask();
            return null;
          },
        ),
      },
      child: Semantics(
        button: true,
        enabled: _enabled,
        label: words,
        onTap: _enabled ? _ask : null,
        excludeSemantics: true,
        child: Container(
          foregroundDecoration: _focused
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.control + 3),
                  border: Border.all(
                    color: pal.focusRing,
                    width: 2,
                    strokeAlign: BorderSide.strokeAlignOutside,
                  ),
                )
              : null,
          child: Opacity(
            opacity: _enabled || widget.busy ? 1 : AppColors.disabledOpacity,
            child: HoldArea(
              onDown: _enabled ? _start : null,
              onRest: () => Touch.hum(HoldButton.hold - HoldArea.rests),
              onGone: _gone,
              child: Pressable(
                enabled: _enabled,
                child: Stack(
                  children: [
                    face(
                      widget.danger ? pal.live : pal.onBackground,
                      BoxDecoration(
                        color: widget.danger
                            ? pal.statusTint(pal.live)
                            : pal.glass,
                        border: Border.all(
                          color: widget.danger
                              ? pal.statusMark(pal.live)
                              : pal.lineStrong,
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: AnimatedBuilder(
                        animation: _hold,
                        builder: (context, filled) => _hold.value == 0
                            ? const SizedBox.shrink()
                            : filled!,
                        child: ClipRect(
                          clipper: _UpTo(_hold),
                          child: face(
                            widget.danger
                                ? const Color(0xFF1B0605)
                                : AppColors.accentText,
                            BoxDecoration(
                              color: widget.danger ? pal.liveSolid : null,
                              gradient: widget.danger
                                  ? null
                                  : AppColors.accentGradient,
                              // As wide as the edge under it, so that the
                              // words fall on each other.
                              border: Border.all(color: Colors.transparent),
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
        ),
      ),
    );
  }
}

class _UpTo extends CustomClipper<Rect> {
  _UpTo(this.hold) : super(reclip: hold);

  final Animation<double> hold;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * hold.value, size.height);

  @override
  bool shouldReclip(_UpTo old) => old.hold != hold;
}
