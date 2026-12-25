import 'dart:async';

import 'package:flutter/widgets.dart';

/// One permission question at a time (v2.0.8).
///
/// Android shows a single question at a time, and a second one asked in the
/// meantime is not kept for later: Android answers it at once, with nothing.
/// What becomes of that nothing depends on who asked. The camera takes it for
/// "refused", the notifications too, and the location plugin tells nobody: not
/// the second asker, and since its version 5.3 not the first one either.
///
/// On a first start RepLiT asked for notifications, and for the location from
/// the map, from its blue dot and for the alerts, all in the same second.
/// Whoever lost waited for ever: the map said "Locating you", and SEND REPORT
/// never sent (found on 25 Dec 2026, checking 2.0.7).
///
/// So every question the app asks goes through here and waits for the one
/// before it.
abstract final class PhoneQuestion {
  /// A question that is gone from the screen gives its answer before the app
  /// is in front again. This long after, there is none coming.
  static const Duration goneAfter = Duration(seconds: 2);

  /// A question that never came up at all: the app stayed in front.
  static const Duration neverShownAfter = Duration(seconds: 10);

  /// Done when the last question in the row is; null when none is open.
  static Future<void>? _last;

  /// Asks [question] once no other question is open or waiting before it.
  ///
  /// Null when the phone never said the answer: another app's question or a
  /// closed window swallowed it. What the person allowed is then to be read
  /// from the phone; nobody waits for ever, and neither does the next question.
  static Future<T?> ask<T>(Future<T> Function() question) async {
    final before = _last;
    final done = Completer<void>();
    final mine = _last = done.future;
    try {
      if (before != null) await before;
      return await _hear(question);
    } finally {
      if (identical(_last, mine)) _last = null;
      done.complete();
    }
  }

  /// Done when no question is open or waiting. For the camera, which asks for
  /// itself as it starts.
  static Future<void> clear() async {
    for (var open = _last; open != null; open = _last) {
      await open;
    }
  }

  static Future<T?> _hear<T>(Future<T> Function() question) {
    final heard = Completer<T?>();
    Timer? wait;
    void giveUpAfter(Duration time) {
      wait?.cancel();
      wait = Timer(time, () {
        if (!heard.isCompleted) heard.complete(null);
      });
    }

    // A question on the screen takes the app from the front, for as long as
    // the person needs. Only then is there no limit.
    final app = AppLifecycleListener(
      onInactive: () => wait?.cancel(),
      onResume: () => giveUpAfter(goneAfter),
    );
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == null || state == AppLifecycleState.resumed) {
      giveUpAfter(neverShownAfter);
    }

    Future.sync(question).then(
      (answer) {
        if (!heard.isCompleted) heard.complete(answer);
      },
      onError: (Object error, StackTrace stack) {
        if (!heard.isCompleted) heard.completeError(error, stack);
      },
    );
    return heard.future.whenComplete(() {
      wait?.cancel();
      app.dispose();
    });
  }

  /// Nothing asked, for tests that leave a question open.
  @visibleForTesting
  static void reset() => _last = null;
}
