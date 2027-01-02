import 'dart:async';

import 'package:flutter/material.dart';

import '../alerts/fire_on_screen.dart';
import '../i18n/i18n.dart';
import '../models/active_report.dart';
import '../screens/area_detail_screen.dart';
import '../screens/bfp/bfp_alarm_requests_screen.dart';
import '../screens/live_update_screen.dart';
import '../screens/neighbour_alert_screen.dart';
import '../screens/report_status_screen.dart';
import '../screens/reporting_paused_screen.dart';
import '../screens/responder/responder_incident_screen.dart';
import '../screens/subadmin/coordinator_nav.dart';
import '../screens/verification_screen.dart';
import '../updates/app_updates.dart' show showUpdateSheet;
import '../widgets/toast.dart';
import 'account_check.dart';
import 'api_cache.dart';
import 'api_client.dart';

/// Where a notification leads (v1.12.6).
///
/// One answer for all three ways a notification is opened: tapped in the
/// phone's notification shade (app closed or in the background), the banner
/// shown while the app is open, and a row in the Alerts list behind the bell.
enum NotificationTarget {
  /// "Do you see it too?" — a resident near a reported fire.
  nearbyFire,

  /// A verified fire anywhere, for every other resident (backend v1.12.38):
  /// its details, where only those within 100 m may add a report.
  verifiedFire,

  /// The live tracker of the resident's own report.
  myReport,

  /// Their report's own page, which no station has answered (backend
  /// v1.12.74): it says to call 911, with the button for it.
  unanswered,

  /// The incident itself, where staff verify and respond.
  staffIncident,

  /// BFP's queue of alarm escalation requests, the tapped one first.
  alarmRequests,

  /// Where a resident's verification stands, and why an ID came back.
  verification,

  /// A prank-report strike, its second check or its appeal's answer
  /// (backend v1.12.41): Reporting paused, or that they can report again.
  reporting,

  /// Check for updates: "New Update!", a new version is out (backend
  /// v1.12.29). For anyone, signed in or not.
  appUpdate,

  /// Nothing to open: a test push, or a phone whose work is on the web.
  none,
}

/// Notification types that say there is a fire: their in-app banner is red
/// and stays longer. (The sound comes from the push's `sound_category`.)
const fireAlertTypes = {
  'incident_new',
  'incident_reminder',
  'neighborhood_alert',
  'fire_alert',
  'fire_verified',
  'alarm_request',
  'alarm_raised',
  // A resident at the fire needs help (backend v1.12.55): as urgent.
  'help_requested',
  // "Call 911 now": no station could be reached, or none has answered
  // (backend v1.12.74).
  'report_unanswered',
};

/// News of one fire, which a page about that fire says itself while it is in
/// front (`ShowsFire`, v2.0.6). An alarm request is not here: BFP answers it
/// on a page of its own.
const fireNewsTypes = {
  'incident_new',
  'incident_reminder',
  'incident_routed',
  'incident_update',
  'responder_dispatch',
  'fire_alert',
  'nearby_fire_out',
  'fire_verified',
  'alarm_raised',
  'alarm_request_answered',
  'field_request_answered',
  'fire_code',
  'help_requested',
  'under_control_withdrawn',
  'report_unanswered',
};

/// Whoever works incidents in this app: every responder and every
/// organisation's coordinator (PRD v14 §4.6: no Observer tier, no web console
/// for them). What each may do once it is open is the server's.
bool worksIncidentsInApp(Map<String, dynamic>? me) {
  final role = me?['role'];
  return role == 'response_team' || role == 'sub_admin';
}

/// Where a notification of [type] leads for the signed-in account [me].
NotificationTarget targetFor(String? type, Map<String, dynamic>? me) {
  final staff = worksIncidentsInApp(me);
  switch (type) {
    // A new fire, a coordinator's reminder of it, and the v10 types a phone
    // may still hold in its Alerts.
    case 'incident_new':
    case 'incident_reminder':
    case 'responder_dispatch':
    case 'incident_routed':
    case 'alarm_executed':
      return staff ? NotificationTarget.staffIncident : NotificationTarget.none;
    case 'alarm_request':
      final bfp = me?['role'] == 'sub_admin' && me?['agency_type'] == 'bfp';
      if (bfp) return NotificationTarget.alarmRequests;
      return staff ? NotificationTarget.staffIncident : NotificationTarget.none;
    // BFP's answer to whoever asked: the Area, where the level now shows.
    case 'alarm_request_answered':
    // Their Admin's answer to water, equipment or backup asked for on scene
    // (backend v1.12.56): the incident, whose requests show it. Until v2.0.6
    // it opened nothing.
    case 'field_request_answered':
      return staff ? NotificationTarget.staffIncident : NotificationTarget.none;
    // A fire near you: a resident is asked whether they see it; staff, who
    // can act on it, go to the incident.
    case 'neighborhood_alert':
    case 'fire_alert':
      return staff
          ? NotificationTarget.staffIncident
          : NotificationTarget.nearbyFire;
    // A verified fire, told to every resident (backend v1.12.38), and the
    // end of one, told to those who were alerted near it (backend v1.12.65).
    case 'fire_verified':
    case 'nearby_fire_out':
      return staff
          ? NotificationTarget.staffIncident
          : NotificationTarget.verifiedFire;
    // News about a report the resident made.
    case 'incident_update':
      return staff
          ? NotificationTarget.staffIncident
          : NotificationTarget.myReport;
    case 'report_unanswered':
      return staff
          ? NotificationTarget.staffIncident
          : NotificationTarget.unanswered;
    // The hub's answer about a National ID.
    case 'national_id_reviewed':
      return NotificationTarget.verification;
    // A fire code pressed on an incident (backend v1.12.46): the incident.
    case 'fire_code':
      return staff ? NotificationTarget.staffIncident : NotificationTarget.none;
    // The alarm was raised (backend v1.12.49): the fire, where it now shows.
    case 'alarm_raised':
      return staff
          ? NotificationTarget.staffIncident
          : NotificationTarget.verifiedFire;
    // A resident near the fire answered "I need help" (backend v1.12.55):
    // the incident, whose card says where they are and how to call them.
    case 'help_requested':
      return staff ? NotificationTarget.staffIncident : NotificationTarget.none;
    // Under control taken back: told to staff only.
    case 'under_control_withdrawn':
      return staff ? NotificationTarget.staffIncident : NotificationTarget.none;
    // A prank-report strike and what came of it (backend v1.12.41).
    case 'report_strike':
      return NotificationTarget.reporting;
    // A new version of the app.
    case 'app_update':
      return NotificationTarget.appUpdate;
    default:
      return NotificationTarget.none;
  }
}

/// Whether a notification has anything to open, before knowing who is asking:
/// it names an incident, or it is an alarm request, a National ID answer or
/// a new version of the app.
bool canOpen(String? type, Map<String, dynamic>? data) =>
    data?['area_id'] is String ||
    type == 'alarm_request' ||
    type == 'national_id_reviewed' ||
    type == 'report_strike' ||
    type == 'app_update';

/// Opens what a notification is about.
class NotificationRouter {
  NotificationRouter({ApiClient? api}) : _api = api ?? ApiClient();

  final ApiClient _api;

  /// The last "Do you see it too?" that was opened, and for which fire. Until
  /// its first frame [ShowsFire] knows nothing of it, and a second alert that
  /// comes with the first would open it twice.
  static ({String areaId, Route<void> route})? _question;

  /// How long a page waits for what the server says of its fire. It opens
  /// without, and asks for itself.
  static const Duration patience = Duration(seconds: 4);

  /// Open the screen for a notification of [type] carrying [data], for the
  /// account [me] if it has just been loaded. Returns false when there is
  /// nothing to open for this account — never throws: a notification that will
  /// not open must not crash the app it was meant to bring someone into.
  ///
  /// With a weak signal it opens by what the phone knows (v2.0.18): a tap on a
  /// new fire asked the server first who is signed in, and gave up without a
  /// word. What needs the server says so, with a way to try again.
  Future<bool> open(
    NavigatorState nav, {
    required String? type,
    required Map<String, dynamic> data,
    Map<String, dynamic>? me,
  }) async {
    // A new version: Check for updates, which needs no account.
    if (targetFor(type, null) == NotificationTarget.appUpdate) {
      if (!nav.mounted) return false;
      unawaited(showUpdateSheet(nav.context));
      return true;
    }
    try {
      me ??= AccountCheck.remembered ?? await _api.getMe();
      final target = targetFor(type, me);
      final areaId = data['area_id'] as String?;
      // A coordinator who taps a new fire has seen it: stop their reminders
      // (PRD v14 §4.13.2), whether or not this app can open it for them.
      if (me['role'] == 'sub_admin' &&
          areaId != null &&
          (type == 'incident_new' || type == 'incident_reminder')) {
        unawaited(_api.markIncidentSeen(areaId));
      }
      if (target == NotificationTarget.none) return false;
      if (areaId == null &&
          target != NotificationTarget.alarmRequests &&
          target != NotificationTarget.verification &&
          target != NotificationTarget.reporting) {
        return false;
      }
      switch (target) {
        case NotificationTarget.nearbyFire:
          // They were on that page already as they left the app.
          if (ShowsFire.inFront(areaId)?.asks ?? false) return true;
          final open = _question;
          if (open?.areaId == areaId && open!.route.isCurrent) return true;
          final route = MaterialPageRoute<void>(
            builder: (_) => NeighbourAlertScreen(areaId: areaId!),
          );
          _question = (areaId: areaId!, route: route);
          nav.push(route);
        case NotificationTarget.verifiedFire:
          nav.push(
            MaterialPageRoute<void>(
              builder: (_) => AreaDetailScreen(
                areaId: areaId!,
                designation: data['designation'] as String?,
              ),
            ),
          );
        case NotificationTarget.unanswered:
          final report = await ActiveReportStore.recover(api: _api);
          if (!nav.mounted) return false;
          if (report?.areaId != areaId) return await _track(nav, areaId!);
          unawaited(ReportStatusScreen.open(nav.context, report!));
        case NotificationTarget.myReport:
          return await _track(nav, areaId!);
        case NotificationTarget.staffIncident:
          return await openStaffIncident(nav, areaId!, me);
        case NotificationTarget.alarmRequests:
          nav.push(
            MaterialPageRoute<void>(
              builder: (_) => BfpAlarmRequestsScreen(
                api: _api,
                focusRequestId: data['request_id'] as String?,
              ),
            ),
          );
        case NotificationTarget.verification:
          nav.push(
            MaterialPageRoute<void>(
              builder: (_) => VerificationScreen(api: _api),
            ),
          );
        case NotificationTarget.reporting:
          nav.push(
            MaterialPageRoute<void>(
              builder: (_) => ReportingPausedScreen(api: _api),
            ),
          );
        case NotificationTarget.appUpdate:
        case NotificationTarget.none:
          return false;
      }
      return true;
    } on SessionExpiredException {
      return false;
    } catch (e) {
      if (!noAnswerFrom(e) || !nav.mounted) return false;
      ScaffoldMessenger.maybeOf(nav.context)?.failed(
        t('Could not open it. Check your signal.'),
        again: () => unawaited(open(nav, type: type, data: data, me: me)),
      );
      return true;
    }
  }

  /// The live tracker of the signed-in citizen's own report.
  Future<bool> _track(NavigatorState nav, String areaId) async {
    final mine = ActiveReportStore.mine;
    var area = ApiCache.instance.peek<Map<String, dynamic>>(
      ApiCache.area(areaId),
    );
    // Where its map begins; the page reads the rest for itself.
    if (area == null && mine?.areaId == areaId) {
      area = {'centroid_lat': mine!.lat, 'centroid_lng': mine.lng};
    }
    area ??= await _api.getArea(areaId);
    final lat = (area['centroid_lat'] as num?)?.toDouble();
    final lng = (area['centroid_lng'] as num?)?.toDouble();
    if (lat == null || lng == null || !nav.mounted) return false;
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => LiveUpdateScreen(areaId: areaId, lat: lat, lng: lng),
      ),
    );
    return true;
  }

  /// A responder lands on the incident, where Verify, Respond, On route and
  /// Arrived are; a coordinator where their dashboard would send them for its
  /// current state (review, command, or the report owed).
  /// The incident as the staff account [me] works it: a responder's incident
  /// screen, or a coordinator's. Also where a staff member's own report
  /// lands (v1.12.56).
  Future<bool> openStaffIncident(
    NavigatorState nav,
    String areaId,
    Map<String, dynamic> me,
  ) async {
    if (me['role'] == 'response_team') {
      nav.push(
        MaterialPageRoute<void>(
          builder: (_) => ResponderIncidentScreen(
            incidentId: areaId,
            myId: me['id'] as String? ?? '',
            agency: me['agency_type'] as String?,
            orgId: me['primary_org_id'] as String?,
          ),
        ),
      );
      return true;
    }
    Map<String, dynamic> incident;
    try {
      incident = await _api.getIncident(areaId).timeout(patience);
    } catch (e) {
      if (e is SessionExpiredException || !noAnswerFrom(e)) rethrow;
      // Its page opens all the same, and goes on asking.
      incident = {'id': areaId};
    }
    if (!nav.mounted) return false;
    await openCoordinatorIncident(
      nav.context,
      incident: incident,
      me: me,
      api: _api,
    );
    return true;
  }
}
