import 'package:flutter/material.dart';

import '../theme.dart';

/// The design's motion (REPLIT (MAIN) 03 · Visual properties · Motion).
///
/// Every duration on screen comes from here, so the one rule that matters —
/// the phone's "remove animations" setting — is honoured in one place. Under
/// reduced motion nothing moves: presses and sheets snap, decorative fades
/// stop, and a state change is at most a 150 ms cross-fade. A spinner stays
/// still too: the words beside it carry the state (Figma Spinner, 380:2).
@immutable
class Motion {
  const Motion._(this.reduced);

  /// Whether the system asked for reduced motion (Android: Settings ›
  /// Accessibility › Remove animations).
  final bool reduced;

  static Motion of(BuildContext context) =>
      Motion._(MediaQuery.maybeDisableAnimationsOf(context) ?? false);

  /// Press feedback: 100 ms, ease-out.
  Duration get press =>
      reduced ? Duration.zero : const Duration(milliseconds: 100);

  /// A state change — a chip, a switch, a status word: 200 ms. Under reduced
  /// motion it stays a cross-fade, shortened to 150 ms.
  Duration get state => Duration(milliseconds: reduced ? 150 : 200);

  /// A decorative fade (a scroll fade appearing, the selected-tab pill):
  /// 150 ms, and none at all under reduced motion.
  Duration get fade =>
      reduced ? Duration.zero : const Duration(milliseconds: 150);

  /// Sheets and dialogs: 280 ms in, 200 ms out — exit faster than enter.
  Duration get sheetIn =>
      reduced ? Duration.zero : const Duration(milliseconds: 280);
  Duration get sheetOut =>
      reduced ? Duration.zero : const Duration(milliseconds: 200);

  /// Standard easing, cubic-bezier(0.2, 0, 0, 1).
  static const Curve standard = Easing.standard;

  /// Entering (sheets in): decelerate. Leaving: accelerate.
  static const Curve enter = Easing.standardDecelerate;
  static const Curve exit = Easing.standardAccelerate;

  /// The sheet and dialog timing as an [AnimationStyle], for
  /// showModalBottomSheet and showDialog.
  AnimationStyle get sheet => AnimationStyle(
    duration: sheetIn,
    reverseDuration: sheetOut,
    curve: enter,
    reverseCurve: exit,
  );
}

/// Shrinks its child a little while a finger is down on it — press feedback
/// you can feel before the tap lands (100 ms, ease-out).
///
/// It listens to raw pointers rather than claiming the gesture, so the
/// button inside still gets its tap and its ripple. Under reduced motion it
/// draws its child unchanged; the pressed overlay still shows.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down && mounted) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final motion = Motion.of(context);
    if (!widget.enabled || motion.reduced) {
      // A control disabled mid-press (busy while it saves) loses its
      // Listener, so the pointer's release never arrives. Let the press go
      // here, or the control comes back scaled down: pressed while idle.
      _down = false;
      return widget.child;
    }
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? 0.97 : 1,
        duration: motion.press,
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// The most of the screen a drawer takes: what is under it stays in view,
/// and its handle stays clear of the status bar (v1.12.59).
const double kSheetMaxHeight = 0.9;

/// [showModalBottomSheet] with the design's sheet timing — 280 ms in,
/// decelerating; 200 ms out, accelerating; a snap under reduced motion —
/// over the scrim (color/surface/scrim).
///
/// Every drawer stops below the status bar and at [kSheetMaxHeight] of the
/// screen (v1.12.59; 22 Nov 2026: "fire code drawer slider can be slide down
/// like alarm level to get back to incident detail but it isn't"). A long
/// one used to fill the screen, its handle under the status bar, where a
/// swipe down pulls the phone's own notifications instead.
///
/// A field somebody was writing in gives up the keyboard first: it got it back
/// as the sheet closed, and the page jumped to it (v2.0.18, the post-incident
/// report).
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? backgroundColor,
  ShapeBorder? shape,
  bool isScrollControlled = true,
  bool useSafeArea = true,
  bool isDismissible = true,
  bool enableDrag = true,
  bool useRootNavigator = false,
  BoxConstraints? constraints,
}) {
  final focus = FocusManager.instance.primaryFocus;
  if (focus?.context?.findAncestorStateOfType<EditableTextState>() != null) {
    focus!.unfocus();
  }
  return showModalBottomSheet<T>(
    context: context,
    builder: (sheet) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(sheet).height * kSheetMaxHeight,
      ),
      child: Builder(builder: builder),
    ),
    backgroundColor: backgroundColor,
    shape: shape,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    useRootNavigator: useRootNavigator,
    constraints: constraints,
    barrierColor: context.pal.scrim,
    sheetAnimationStyle: Motion.of(context).sheet,
  );
}

/// [showDialog] with the same timing and scrim as [showAppSheet].
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool useRootNavigator = true,
}) => showDialog<T>(
  context: context,
  builder: builder,
  barrierDismissible: barrierDismissible,
  useRootNavigator: useRootNavigator,
  barrierColor: context.pal.scrim,
  animationStyle: Motion.of(context).sheet,
);
