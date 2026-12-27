import '../sound/sound_cues.dart';

/// What each recording is for, as the folder NOTIFICATION SOUNDS has it
/// (v2.0.12; 27 Dec 2026: "make the notification strictly on the lifecycle
/// only (please hear the voices to match their sound specifically on that
/// function only"). The server has the same table (recordings_for in
/// app/integrations/fcm.py, backend v1.12.65).
///
/// Until then a second crew on its way said "Nearby incident" to whoever had
/// reported the fire, and a call for help, a request for water and a "no" from
/// BFP all rang as a new fire. Now an alert plays its own recording or none:
/// without one it only vibrates, whatever a push or a list row names.
abstract final class AlertSound {
  /// FIRE, POLICE, MEDICAL and BARANGAY_NEW INCIDENT: staff, by their agency.
  static const Set<String> agencyAlarms = {
    'fire',
    'police',
    'medical',
    'barangay',
  };

  /// The stages of a report, for whoever sent it: 02 REPORT ACKNOWLEDGED,
  /// 03 ON ROUTE, 04 ON SCENE, 05 FIRE OUT and REJECTED. A crew that found no
  /// fire (declined) ends the report as a rejection does.
  static const Map<String, String> stages = {
    'incident_verified': 'verified',
    'incident_en_route': 'on_route',
    'incident_arrived': 'on_scene',
    'incident_resolved': 'fire_out',
    'incident_rejected': 'rejected',
    'incident_declined': 'rejected',
  };

  /// Water, more units, a casualty: the fire codes that ask for something.
  /// The others report progress (backend app/services/fire_code_notify.py).
  static const Set<String> codesThatAsk = {'FC-6', 'FC-7', 'FC-8'};

  /// No part of a fire: found in Notifications, and the phone stays quiet.
  static const Set<String> listOnly = {'map_request_decided'};

  /// The recordings an alert of [type] with [data] may play.
  static Set<String> allowed(String? type, Map<dynamic, dynamic> data) =>
      switch (type) {
        // A new fire, and its reminders to a coordinator who has not seen it.
        'incident_new' || 'incident_reminder' => agencyAlarms,
        // 01 NEARBY INCIDENT; the list calls the same alert fire_alert.
        'neighborhood_alert' || 'fire_alert' => const {'citizen'},
        // 05 FIRE OUT, for whoever heard "Nearby incident" (backend v1.12.65).
        'nearby_fire_out' => const {'fire_out'},
        // OUTSIDE INCIDENT: a fire verified farther away.
        'fire_verified' => const {'far_en', 'far_tl'},
        'incident_update' => {?stages[data['event']]},
        // ID VERIFIED, ID NOT VERIFIED.
        'national_id_reviewed' => const {'id_verified', 'id_rejected'},
        // Fire Escalation Request, Fire Escalated (BFP's yes, not its no) and
        // FIRE CODE.
        'alarm_request' => const {'alarm_request_en', 'alarm_request_tl'},
        'alarm_raised' => const {'alarm_raised_en', 'alarm_raised_tl'},
        'alarm_request_answered' when data['status'] == 'approved' => const {
          'alarm_raised_en',
          'alarm_raised_tl',
        },
        'fire_code' when codesThatAsk.contains(data['code']) => const {
          'fire_code_en',
          'fire_code_tl',
        },
        'app_update' => const {SoundCues.update},
        // "Send a test alert": the alarm that person would hear.
        'test' => const {...agencyAlarms, 'citizen'},
        _ => const {},
      };

  /// The recording of a push that came while the app is open: the one it
  /// names, if that is its own. Null: it only vibrates.
  static String? ofPush(Map<String, dynamic> data) {
    if (data['silent'] == 'true') return null;
    final type = data['type'] as String?;
    // "New Update!" names no recording: it has one per language.
    final named = type == 'app_update'
        ? SoundCues.update
        : data['sound_category'];
    return allowed(type, data).contains(named) ? named as String : null;
  }

  /// The recording of a row in Notifications, which seldom names one: what an
  /// iPhone rings for, where no push arrives (InboxWatcher). [staff] is the
  /// signed-in staff account, null for a citizen.
  static String? ofRow(
    Map<String, dynamic> row, {
    Map<String, dynamic>? staff,
  }) {
    final type = row['type'] as String?;
    final data = switch (row['data']) {
      final Map<dynamic, dynamic> data => data,
      _ => const <String, dynamic>{},
    };
    final may = allowed(type, data);
    final named = data['sound_category'];
    if (may.contains(named)) return named as String;
    final agency = SoundCues.categoryForAgency(
      staff?['agency_type'] as String?,
    );
    return switch (type) {
      _ when may.length == 1 => may.single,
      'incident_new' || 'incident_reminder' => agency,
      'test' => staff == null ? 'citizen' : agency,
      'fire_verified' => SoundCues.farVoice,
      'alarm_request' => SoundCues.alarmRequestVoice,
      // A citizen at that fire feels it and hears nothing.
      'alarm_raised' => staff == null ? null : SoundCues.alarmRaisedVoice,
      'alarm_request_answered' when may.isNotEmpty =>
        SoundCues.alarmRaisedVoice,
      'fire_code' when may.isNotEmpty => SoundCues.fireCodeVoice,
      _ => null,
    };
  }
}
