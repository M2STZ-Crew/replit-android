import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../api/api_cache.dart';
import '../api/api_client.dart';
import '../api/live_refresh.dart';
import '../api/push_service.dart';
import '../api/session.dart';
import '../widgets/staff_shell.dart' show StaffAccount;
import 'alert_sound.dart';
import 'ringer.dart';

/// Sounds and vibration for news while the app is open, where push does not
/// reach (12 November 2026: "notification sound triggers inside the app when
/// it's open (to make sound work on iOS when the app is open)").
///
/// The iPhone build has no Apple push, so a Firebase message never arrives
/// there. Everything RepLiT pushes is also written to the account's inbox
/// (GET /notifications), so while the app is open this reads the inbox every
/// [every] and, for anything new, plays the sound the push would have —
/// the report's stage, the agency's alarm, the fire near you — vibrates, and
/// says it ([PushService.tell]). On Android, Firebase delivers to the open
/// app and PushService does the same, so this stays off there, except on a
/// phone without Google Play services (v2.0.17, [PushService.unreachable]).
///
/// v2.0.12: also the moment the server says a fire changed ([LiveRefresh]), so
/// a stage is heard within a second or two and not up to 15 seconds later; and
/// each of several is rung, oldest first, where only the newest was.
class InboxWatcher with WidgetsBindingObserver {
  InboxWatcher._();

  static final InboxWatcher instance = InboxWatcher._();

  static const Duration every = Duration(seconds: 15);

  /// Once more this long after the server said a fire changed: the news of it
  /// may be written a moment later.
  static const Duration onceMore = Duration(seconds: 3);

  /// News older than this when the app comes back is not rung: it is in the
  /// Alerts list.
  static const Duration freshFor = Duration(minutes: 5);

  /// At most this many at once, the newest.
  static const int _atOnce = 5;

  /// The longest one read may take: the next waits for it.
  static const Duration _patience = Duration(seconds: 20);

  /// Where push does not reach the open app.
  static bool get needed =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  ApiClient _api = ApiClient();
  Timer? _timer;
  Timer? _later;
  LiveRefresh? _live;
  List<String> _following = const [];
  bool _started = false;
  bool _reading = false;
  bool _readAgain = false;

  /// The app was away: what came meanwhile rings once, for the newest.
  bool _away = true;

  /// Whose inbox was read last: another account's is read as if anew.
  String? _whose;

  /// The newest inbox item already rung (or already there when watching
  /// began); null until the first read.
  String? _newestId;
  DateTime? _newestAt;

  @visibleForTesting
  void useApi(ApiClient api) => _api = api;

  /// Start watching (main.dart, once). Does nothing where push reaches.
  void start({bool force = false}) {
    if (_started || !(needed || force)) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _resume();
  }

  /// Push reaches this phone after all.
  void stop() {
    _pause();
    if (_started) WidgetsBinding.instance.removeObserver(this);
    _started = false;
    _reading = false;
    _readAgain = false;
    _whose = null;
    _newestId = null;
    _newestAt = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _resume();
    } else if (state == AppLifecycleState.paused) {
      _pause();
    }
  }

  void _resume() {
    _timer?.cancel();
    _timer = Timer.periodic(every, (_) => unawaited(poll()));
    unawaited(poll());
  }

  void _pause() {
    _timer?.cancel();
    _timer = null;
    _later?.cancel();
    _later = null;
    _follow(const []);
    _away = true;
  }

  /// Listen for changes on these channels: every fire on the live map, and
  /// for staff what concerns their agency.
  void _follow(List<String> channels) {
    if (listEquals(channels, _following)) return;
    _following = channels;
    unawaited(_live?.dispose());
    _live = channels.isEmpty ? null : (LiveRefresh(channels, _soon)..start());
  }

  void _soon() {
    unawaited(poll());
    _later?.cancel();
    _later = Timer(onceMore, () => unawaited(poll()));
  }

  /// Read the inbox and ring for what is new; once more if asked again
  /// meanwhile. Public for tests.
  @visibleForTesting
  Future<void> poll() async {
    if (_reading) {
      _readAgain = true;
      return;
    }
    _reading = true;
    try {
      do {
        _readAgain = false;
        await _read();
      } while (_readAgain);
    } finally {
      _reading = false;
    }
  }

  static String? _account() =>
      Session.instance.isAuthenticated ? Session.instance.owner ?? '' : null;

  Future<void> _read() async {
    final whose = _account();
    if (whose != _whose) {
      _whose = whose;
      _newestId = null;
      _newestAt = null;
    }
    if (whose == null) {
      _follow(const []);
      return;
    }
    if (_started) {
      _follow([
        'map:areas',
        ...agencyChannels(StaffAccount.current?['agency_type'] as String?),
      ]);
    }
    List<Map<String, dynamic>> items;
    try {
      items = (await _api.getNotifications().timeout(
        _patience,
      )).whereType<Map<String, dynamic>>().toList();
    } catch (_) {
      return; // No signal: the next read tries again.
    }
    // Signed out while it was read: not this account's news any more.
    if (_account() != whose) return;
    final away = _away;
    _away = false;
    if (items.isEmpty) return;
    final newest = items.first;
    final first = _newestId == null && _newestAt == null;
    final fresh = <Map<String, dynamic>>[];
    for (final item in items) {
      if (item['id'] == _newestId) break;
      final at = DateTime.tryParse('${item['created_at'] ?? ''}');
      if (_newestAt != null && at != null && !at.isAfter(_newestAt!)) break;
      fresh.add(item);
    }
    _newestId = newest['id'] as String?;
    _newestAt = DateTime.tryParse('${newest['created_at'] ?? ''}');
    if (fresh.isEmpty) return;
    if (first || away) {
      // What was there before watching began rings only if it just came.
      final at = DateTime.tryParse('${newest['created_at'] ?? ''}');
      if (at == null ||
          DateTime.now().toUtc().difference(at.toUtc()) > freshFor) {
        return;
      }
      unawaited(announce(newest));
      return;
    }
    // Oldest first: each takes its turn (Ringer).
    for (final item in fresh.take(_atOnce).toList().reversed) {
      unawaited(announce(item));
    }
  }

  /// Ring for one inbox item: its recording, a vibration, its words, when its
  /// turn has come. Public for tests.
  @visibleForTesting
  Future<void> announce(Map<String, dynamic> item) async {
    final type = item['type'] as String?;
    // The account's own news: Profile, showing it, asks again (v1.12.42).
    if (type == 'national_id_reviewed') ApiCache.instance.accountChangedNow();
    if (AlertSound.listOnly.contains(type)) return;
    await Ringer.instance.ring(
      soundFor(item),
      onTurn: () => PushService.tell(
        type: type,
        data: switch (item['data']) {
          final Map<String, dynamic> data => data,
          _ => const {},
        },
        title: (item['title'] as String?) ?? 'RepLiT',
        body: (item['body'] as String?) ?? '',
      ),
    );
  }

  /// The recording for one inbox item: what its push names for Android (a
  /// SoundCues category); null plays none. Public for tests.
  @visibleForTesting
  static String? soundFor(Map<String, dynamic> item) =>
      AlertSound.ofRow(item, staff: StaffAccount.current);
}
