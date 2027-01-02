import 'dart:async';

import 'package:flutter/foundation.dart';

/// When a page that reads itself again and again last had an answer
/// (v2.0.17).
///
/// A list that stands still looks like a quiet night: a duty phone without a
/// signal went on saying that no incident needs it.
class LastAnswer {
  DateTime? _at;
  int _missed = 0;

  /// An answer came.
  void came() {
    _at = DateTime.now();
    _missed = 0;
  }

  /// None came. One that is missing says nothing yet: the next is seconds
  /// away.
  void missed() => _missed++;

  /// Since when there has been none, once two in a row are missing. Null with
  /// a connection, and for a page that never had one, which says so itself.
  DateTime? get lostSince => _missed >= 2 ? _at : null;

  @visibleForTesting
  set at(DateTime at) => _at = at;
}

/// Since when a crew's list has had no answer; null while it has (v2.0.17).
///
/// The list goes on asking under whatever page is open, so that every page of
/// theirs can say it: a crew that decides on a fire or drives to it must know
/// that what it reads has stood still.
abstract final class CrewLine {
  static final ValueNotifier<DateTime?> lostSince = ValueNotifier(null);

  /// The list was answered, or not ([answers]).
  static void tell(LastAnswer answers) => lostSince.value = answers.lostSince;

  /// The list is gone, and with it what it knew. Later than now: a page is
  /// closing, and may not redraw another.
  static void forget() => scheduleMicrotask(() => lostSince.value = null);
}
