import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../api/api_client.dart';
import 'live_position.dart';
import 'location_ask.dart';

/// Shares a dispatched responder's position with command every five seconds
/// (Master Context v10 §6) for as long as the dispatch lasts.
///
/// This used to live inside the incident screen: a timer that asked the GPS
/// for a brand-new fix every five seconds and posted it. Two things were wrong
/// with that. Leaving the screen — to check the map, answer the phone — stopped
/// the sharing, and a fix slower than five seconds let requests pile up behind
/// one another. Now one tracker per app takes the continuous position stream
/// and posts the latest point on a steady five-second beat, whichever screen
/// is showing.
///
/// The stream itself is [LivePosition]'s (v1.12.69): sharing asks it to run
/// as an Android foreground service with an ongoing notification, so it keeps
/// going with the screen off or another app in front. The tracker used to
/// open a stream of its own, but the map's was always open first and the
/// platform handed that one back, without the foreground service.
///
/// It stops by itself when the server refuses a point (403/404): the dispatch
/// ended — fire out, withdrawn — and there is nothing left to share.
///
/// Every point goes out once, with the time the phone was there (v2.0.17). A
/// phone that had lost the GPS kept sending its last point as a new one: it
/// stood still on every map and looked alive, and two of them near the fire
/// counted as having arrived.
class ResponderTracker {
  ResponderTracker._();

  static final ResponderTracker instance = ResponderTracker._();

  static const Duration interval = Duration(seconds: 5);

  /// The API the points go to. Replaceable in tests.
  @visibleForTesting
  ApiClient api = ApiClient();

  /// Where the positions come from. Replaceable in tests.
  @visibleForTesting
  LivePosition live = LivePosition.instance;

  /// The latest position, for the incident screen's map.
  final ValueNotifier<Position?> position = ValueNotifier(null);

  /// The incident being shared for, or null when not sharing.
  final ValueNotifier<String?> sharingFor = ValueNotifier(null);

  StreamSubscription<Position>? _sub;
  Timer? _beat;
  String? _dispatchId;
  Position? _latest;
  Position? _posted;
  bool _posting = false;

  /// Bumped by every [stop], so a [start] still waiting on the permission
  /// check knows it was overtaken.
  int _ticket = 0;

  bool get isSharing => sharingFor.value != null;

  /// Share for this dispatch. Harmless to call again for the same one.
  Future<void> start({
    required String incidentId,
    required String dispatchId,
  }) async {
    if (sharingFor.value == incidentId && _dispatchId == dispatchId) return;
    // Not waited for: two pages that start at the same moment had the same
    // ticket, and one of their two timers and GPS streams was never stopped
    // (v2.0.17).
    unawaited(stop());
    final ticket = _ticket;
    if (!await _permitted(dispatchId)) return;
    if (ticket != _ticket) return; // stopped, or started again, meanwhile
    sharingFor.value = incidentId;
    _dispatchId = dispatchId;
    // Listening before the stream opens, so its first fix is not missed.
    _sub = live.positions.listen(_onPosition);
    _beat = Timer.periodic(interval, (_) => _post());
    await live.startSharing();
  }

  Future<void> stop() async {
    _ticket++;
    _beat?.cancel();
    _beat = null;
    _dispatchId = null;
    _latest = null;
    _posted = null;
    sharingFor.value = null;
    unawaited(_sub?.cancel());
    _sub = null;
    live.stopSharing();
  }

  void _onPosition(Position p) {
    final first = _latest == null;
    _latest = p;
    position.value = p;
    if (first) {
      unawaited(_post()); // the first point goes at once, not 5 s later
    }
  }

  /// The run the location was last asked for. Its pages call [start] again
  /// with every read; the question comes once.
  String? _askedFor;

  Future<bool> _permitted(String dispatchId) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return false;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        final again = _askedFor == dispatchId;
        _askedFor = dispatchId;
        perm = await LocationAsk.request(byItself: again);
      }
      return perm == LocationPermission.whileInUse ||
          perm == LocationPermission.always;
    } catch (_) {
      return false;
    }
  }

  Future<void> _post() async {
    final p = _latest;
    final incidentId = sharingFor.value;
    if (p == null || incidentId == null || _posting) return;
    if (identical(p, _posted)) return;
    _posting = true;
    try {
      await api.postResponderLocation(
        incidentId,
        lat: p.latitude,
        lng: p.longitude,
        at: p.timestamp,
        accuracyM: p.accuracy >= 0 ? p.accuracy : null,
        speedMps: p.speed >= 0 ? p.speed : null,
        headingDeg: (p.heading >= 0 && p.heading < 360) ? p.heading : null,
        dispatchId: _dispatchId,
      );
      _posted = p;
    } on ApiException catch (e) {
      // No active dispatch any more (fire out, withdrawn), or no incident.
      if (e.statusCode == 403 || e.statusCode == 404) await stop();
    } catch (_) {
      // Offline for a moment — the next beat tries again with a newer point.
    } finally {
      _posting = false;
    }
  }
}
