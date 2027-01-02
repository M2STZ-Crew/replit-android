import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../alerts/phone_alerts.dart';
import '../../api/api_client.dart';
import '../../api/last_answer.dart';
import '../../api/live_refresh.dart';
import '../../location/responder_tracker.dart';
import '../../location/run_pick_up.dart';
import '../../models/alarm.dart';
import '../../models/area_view.dart';
import '../../i18n/i18n.dart';
import '../responder/responder_status.dart' show responderAgencyLabel;

/// What the coordinator's tabs share: the live Areas their agency sees, the
/// reports their team still owes, the overlaps waiting on a decision and,
/// for BFP, the alarm requests waiting on it.
///
/// Read once for all five tabs rather than once per tab, re-read the moment
/// the server says an incident changed ([LiveRefresh]) and every 10 s as the
/// fallback — a dropped socket costs freshness, never correctness.
class CoordinatorFeed extends ChangeNotifier {
  CoordinatorFeed({required this.me, ApiClient? api})
    : api = api ?? ApiClient();

  final Map<String, dynamic> me;
  final ApiClient api;

  String get myId => me['id'] as String? ?? '';
  String? get agency => me['agency_type'] as String?;
  bool get isBfp => agency == 'bfp';

  /// The organization, over a tab's title; its agency when it has no name.
  String get team {
    final org = (me['organization_name'] as String?)?.trim();
    return org == null || org.isEmpty ? responderAgencyLabel(agency) : org;
  }

  /// Live Areas (reported through arrived), newest first; those of other
  /// cities that have not alerted this station after them (v2.0.13).
  List<AreaView> areas = const [];

  /// Fire out, and this team has not filed its Post-Incident Report.
  List<AreaView> owed = const [];

  /// Pending overlap decisions (GET /areas/overlaps/pending), but for two
  /// fires of other cities: those are their stations' to decide.
  List<Map<String, dynamic>> overlaps = const [];

  /// BFP only: alarm requests asked of this station that no BFP Coordinator
  /// has answered, newest first. A new one reaches `agency:bfp` at once, which
  /// reloads the feed.
  List<AlarmRequest> alarmAsks = const [];

  bool loaded = false;
  String? error;
  final LastAnswer _answers = LastAnswer();

  /// How many times the lists were asked for, and the newest of those that
  /// has answered. A fire opened in between may not be in them yet
  /// ([LiveTab]).
  int asked = 0;
  int answered = 0;

  late final LiveRefresh _live = LiveRefresh(agencyChannels(agency), load);
  late final RunPickUp _runs = RunPickUp(
    api: api,
    tracker: ResponderTracker.instance,
    myId: myId,
    orgId: me['primary_org_id'] as String?,
  );
  Timer? _poll;
  bool _disposed = false;

  List<AreaView> get toDecide => [
    for (final a in areas)
      if (a.toDecide && !a.elsewhere) a,
  ];

  List<AreaView> get active => [
    for (final a in areas)
      if (a.active && !a.elsewhere) a,
  ];

  /// Other cities' fires, waiting or under way: to see and to go to, but not
  /// this station's to answer yet.
  List<AreaView> get elsewhere => [
    for (final a in areas)
      if (a.elsewhere && (a.toDecide || a.active)) a,
  ];

  AreaView? byId(String id) {
    for (final a in [...areas, ...owed]) {
      if (a.id == id) return a;
    }
    return null;
  }

  void start() {
    load();
    _live.start();
    _poll = Timer.periodic(const Duration(seconds: 10), (_) => load());
  }

  Future<void> load() async {
    unawaited(PhoneAlerts.look(agency: agency));
    final turn = ++asked;
    try {
      final results = await Future.wait([
        api.getIncidents(),
        api.getOwedPostIncidentReports().catchError((_) => <dynamic>[]),
        api.getPendingOverlaps().catchError((_) => <dynamic>[]),
        if (isBfp)
          api
              .getAlarmRequests(status: 'pending')
              .catchError((_) => <dynamic>[]),
      ]);
      // One asked for before the lists shown says less than they do.
      if (_disposed || turn < answered) return;
      answered = turn;
      alarmAsks = [
        if (isBfp)
          for (final r in results[3].whereType<Map<String, dynamic>>())
            if (AlarmRequest(r) case final ask when !ask.elsewhere) ask,
      ];
      areas = areasOf(results[0], before: areas);
      owed = [
        for (final r in results[1].cast<Map<String, dynamic>>()) AreaView(r),
      ];
      final others = {for (final a in elsewhere) a.id};
      overlaps = [
        for (final o in results[2].cast<Map<String, dynamic>>())
          if (!others.contains(o['area_a_id']) ||
              !others.contains(o['area_b_id']))
            o,
      ];
      loaded = true;
      error = null;
      CrewLine.tell(_answers..came());
      notifyListeners();
      unawaited(_runs.look(areas));
    } catch (_) {
      if (_disposed) return;
      CrewLine.tell(_answers..missed());
      // Keep the last good lists; say so only when there are none.
      if (!loaded) {
        error = t('Could not load the queue. Check your signal.');
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _poll?.cancel();
    unawaited(_live.dispose());
    CrewLine.forget();
    super.dispose();
  }
}
