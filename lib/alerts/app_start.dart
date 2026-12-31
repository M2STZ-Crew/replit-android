import 'dart:async';

/// The app's way in: the splash, then home or the sign-in page (v2.0.12).
///
/// An alert that was tapped with the app closed opened its page 1.7 seconds
/// after the start, whatever was there by then, and home laid the citizen's
/// last report over it as it came up: a tap on "Is there a fire near you?"
/// showed how their old report had ended. Whatever the start is asked to open
/// waits here for home, and opens on top.
abstract final class AppStart {
  static Completer<Map<String, dynamic>?>? _start;

  /// Neither home nor the sign-in page is up yet.
  static bool get going => _start != null;

  /// The app is starting (main.dart).
  static void begin() => _start = Completer<Map<String, dynamic>?>();

  /// Home is up for [account], with the report in progress over it if there
  /// is one; or the sign-in page is, for nobody.
  static void over([Map<String, dynamic>? account]) {
    final start = _start;
    _start = null;
    start?.complete(account);
  }

  /// Whose home it is, once it is up. Null for nobody, and at once when the
  /// start is long over: whoever needs the account then asks the server.
  static Future<Map<String, dynamic>?> get home async => _start?.future;
}
