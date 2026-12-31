import 'dart:async';

import 'session.dart';

/// The sign-in on this phone is over: the server was asked to renew it and
/// said no. Only signing in again helps (v2.0.16).
///
/// The splash sees to that when the app starts. Found out later, the session
/// was forgotten and nobody was told: the map kept the fires it had, alerts
/// stopped, and a report could not be sent, until the app was started again.
/// An app that opened without internet finds it out that way every time, so
/// whoever does says so here, and the app goes to the sign-in page as soon as
/// it may. A report saved on the phone waits there ([SavedReportNote]).
///
/// Kept free of widgets, like [AccountFreeze], so the API layer can use it.
abstract final class SessionEnd {
  /// Goes to the sign-in page. False when that has to wait: the app is still
  /// starting, a report is being written, or the tutorial is on. Never with
  /// `now`. Set in main.dart.
  static bool Function({required bool now})? onTrip;

  /// Time for the screen that asked to go there by itself, as the splash
  /// does.
  static const Duration after = Duration(milliseconds: 500);

  /// How often it looks again while it has to wait.
  static const Duration again = Duration(seconds: 3);

  static Timer? _timer;

  /// Forgets the session and says so. [asked] is the [Session.current] the
  /// refused request went out with: nothing happens when nobody was signed in
  /// then, or somebody has signed in since.
  static Future<void> of(int? asked) async {
    if (asked == null || Session.instance.current != asked) return;
    await Session.instance.clear();
    if (onTrip == null) return;
    _timer ??= Timer(after, _go);
  }

  /// The same from the report form, once the report is saved on the phone: at
  /// once, whatever is open. False when there is nobody to go there.
  static Future<bool> now(int? asked) async {
    if (asked != null && Session.instance.current == asked) {
      await Session.instance.clear();
    }
    _timer?.cancel();
    _timer = null;
    // Signed in meanwhile, by an answer that came late: nothing is over.
    if (Session.instance.isAuthenticated) return false;
    return onTrip?.call(now: true) ?? false;
  }

  static void _go() {
    _timer = null;
    if (Session.instance.isAuthenticated) return;
    if (onTrip?.call(now: false) == false) _timer = Timer(again, _go);
  }
}
