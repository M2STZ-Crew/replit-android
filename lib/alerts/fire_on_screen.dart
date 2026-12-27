import 'package:flutter/material.dart';

import '../api/push_service.dart';
import '../widgets/toast.dart';

/// What an alert about a fire says. [urgent] is told in red, with a flame;
/// [type] is the push's own word for it ("incident_new").
typedef FireNews = ({String title, String body, bool urgent, String? type});

/// A page about one fire (v2.0.6).
///
/// News of a fire came up over that same fire's page: "Fire out" stood on
/// the Done button of the page that had just turned to FIRE OUT, with an
/// Open that led to where the reader already was. With the page in front,
/// its fire's news goes to the page ([onFireNews]); the sound and the
/// vibration stay. Everything else still comes up as a message
/// ([PushService.tell]).
mixin ShowsFire<T extends StatefulWidget> on State<T> {
  static final List<ShowsFire> _open = [];
  static final Set<String> _shown = {};

  /// Whether a page about [areaId] has been opened since the app was: what a
  /// map's card says of it is known then (v2.0.9).
  static bool wasShown(String areaId) => _shown.contains(areaId);

  @visibleForTesting
  static void forget() => _shown.clear();

  /// Whether a page that asks about [areaId] is open, in front or under
  /// another page (v2.0.12). A neighbour is alerted again every minute until
  /// they answer, and each alert opened the question anew, over the last.
  static bool isAsked(String? areaId) =>
      _open.any((page) => page.asks && page.fireShown == areaId);

  /// The incident this page is about; null while it has none.
  String? get fireShown;

  /// This page asks a neighbour about its fire: "Do you see it too?".
  bool get asks => false;

  /// News of it has come: read it again. True when the page says it, so that
  /// nothing comes up over it.
  bool onFireNews(FireNews news);

  @override
  void initState() {
    super.initState();
    _open.add(this);
    // A message that was up as the page opened has nothing to add to it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(inFront(fireShown), this)) return;
      _shown.add(fireShown!);
      PushService.messengerKey.currentState?.dropAlert(fireShown!);
    });
  }

  @override
  void dispose() {
    _open.remove(this);
    super.dispose();
  }

  /// The page about [areaId] that is in front, if one is: not one under
  /// another page, nor in a tab that is not showing. Both have their
  /// animations off.
  static ShowsFire? inFront(String? areaId) {
    if (areaId == null) return null;
    for (final page in _open.reversed) {
      if (page.fireShown == areaId &&
          TickerMode.getValuesNotifier(page.context).value.enabled) {
        return page;
      }
    }
    return null;
  }
}
