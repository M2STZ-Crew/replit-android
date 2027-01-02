import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../alerts/phone_alerts.dart';
import '../../api/api_client.dart';
import '../../api/last_answer.dart';
import '../../api/live_refresh.dart';
import '../../location/responder_tracker.dart';
import '../../location/run_pick_up.dart';
import '../../models/area_view.dart';
import 'responder_status.dart';
import '../../i18n/i18n.dart';

/// What the responder's tabs share (REPLIT (MAIN) 07): the live Areas their
/// agency sees, the counters behind them, and the run this responder is on.
///
/// Read once for every tab, re-read the moment the server says an incident
/// changed ([LiveRefresh]) and every 10 s as the fallback.
///
/// It also picks up a run made while the responder was elsewhere — the app
/// closed mid-response, say — and resumes sharing their location for it
/// ([ResponderTracker], "5 s while dispatched", §6), as the old dashboard
/// did.
class ResponderFeed extends ChangeNotifier {
  ResponderFeed({required this.me, ApiClient? api, ResponderTracker? tracker})
    : api = api ?? ApiClient(),
      tracker = tracker ?? ResponderTracker.instance;

  final Map<String, dynamic> me;
  final ApiClient api;
  final ResponderTracker tracker;

  String get myId => me['id'] as String? ?? '';
  String? get agency => me['agency_type'] as String?;
  String? get orgId => me['primary_org_id'] as String?;

  /// The unit this responder answers for: their team ("Tanker 1"), else the
  /// agency. No endpoint assigns a truck to a responder, so the team stands
  /// in for it (§2.7.1).
  String get unit {
    final team = (me['organization_name'] as String?)?.trim();
    return team == null || team.isEmpty ? agencyLabel(agency) : team;
  }

  /// Live Areas (reported through arrived), newest first; those of other
  /// cities that have not alerted this station after them (v2.0.13).
  List<AreaView> areas = const [];

  /// GET /incidents/stats, or null until it answers.
  Map<String, dynamic>? stats;

  bool loaded = false;
  String? error;
  final LastAnswer _answers = LastAnswer();

  /// The run RUN shows when nothing is being shared: the last one this
  /// session, kept after fire out so "Stood down" can be read.
  String? _lastRun;

  late final LiveRefresh _live = LiveRefresh(agencyChannels(agency), load);
  late final RunPickUp _runs = RunPickUp(
    api: api,
    tracker: tracker,
    myId: myId,
    orgId: orgId,
  );
  Timer? _poll;
  bool _disposed = false;

  /// The Area this responder's run is for: the one their location is shared
  /// for, else the last one this session. Null when they have had none.
  String? get runId => tracker.sharingFor.value ?? _lastRun;

  /// Live Areas that are not this responder's run: what Duty offers.
  List<AreaView> get needsUnit => [
    for (final a in areas)
      if (_open(a) && !a.elsewhere) a,
  ];

  /// Other cities' fires: to see and to go to, but not this station's to
  /// answer yet.
  List<AreaView> get elsewhere => [
    for (final a in areas)
      if (_open(a) && a.elsewhere) a,
  ];

  bool _open(AreaView a) => a.id != runId && (a.toDecide || a.active);

  AreaView? byId(String id) {
    for (final a in areas) {
      if (a.id == id) return a;
    }
    return null;
  }

  void start() {
    tracker.sharingFor.addListener(_onSharing);
    load();
    _live.start();
    _poll = Timer.periodic(const Duration(seconds: 10), (_) => load());
  }

  void _onSharing() {
    final id = tracker.sharingFor.value;
    if (id != null) _lastRun = id;
    if (!_disposed) notifyListeners();
  }

  /// "Back to duty" after a run has ended. A run still shared stays.
  void clearRun() {
    if (tracker.isSharing) return;
    _lastRun = null;
    notifyListeners();
  }

  Future<void> load() async {
    unawaited(PhoneAlerts.look(agency: agency));
    try {
      final results = await Future.wait([
        api.getIncidents(),
        api.getIncidentStats().then<Object?>((s) => s).catchError((_) => null),
      ]);
      if (_disposed) return;
      areas = areasOf(results[0] as List, before: areas);
      final s = results[1];
      if (s is Map<String, dynamic>) stats = s;
      loaded = true;
      error = null;
      CrewLine.tell(_answers..came());
      notifyListeners();
      unawaited(_pickUpRun());
    } catch (_) {
      if (_disposed) return;
      CrewLine.tell(_answers..missed());
      // Keep the last good list; say so only when there is none.
      if (!loaded) {
        error = t('Could not reach command. Check your signal.');
        notifyListeners();
      }
    }
  }

  /// A run made while the responder was on another screen, or before the
  /// app was closed.
  Future<void> _pickUpRun() async {
    final mine = await _runs.look(areas);
    final last = _lastRun;
    if (_disposed || mine == null || last == null || tracker.isSharing) return;
    final area = byId(last);
    if (area == null || !(area.toDecide || area.active)) return;
    // They can't go after all, or went to another: Duty offers it again.
    if (!mine.contains(last)) {
      _lastRun = null;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    tracker.sharingFor.removeListener(_onSharing);
    _poll?.cancel();
    unawaited(_live.dispose());
    CrewLine.forget();
    super.dispose();
  }
}
