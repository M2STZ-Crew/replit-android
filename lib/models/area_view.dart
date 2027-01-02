import 'package:latlong2/latlong.dart';
import '../i18n/fire_names.dart';
import '../i18n/i18n.dart';
import '../location/live_position.dart' show aboutDistance;
import '../location/place_names.dart';
import '../location/sos_location.dart';
import 'field_ops.dart';
import 'alarm_status.dart';

/// The same of one report ([AreaView.placeCaution], [AreaView.timeCaution]).
String? placeCautionOf({
  double? exactTo,
  bool byHand = false,
  bool mocked = false,
}) => mocked
    ? t('Place comes from a fake-GPS app')
    : byHand
    ? t('Place set on the map by hand')
    : exactTo != null && exactTo > SosLocation.exactEnough
    ? t('Place may be {distance} off', {'distance': aboutDistance(exactTo)})
    : null;

String? timeCautionOf(DateTime? written) => written == null
    ? null
    : t('Written {when}, sent later', {'when': whenText(written)});

/// One incident Area as the coordinator screens read it, from a GET
/// /incidents row (IncidentSummary) or GET /incidents/{id} (IncidentDetail).
class AreaView {
  AreaView(this.raw);

  final Map<String, dynamic> raw;

  String get id => raw['id'] as String;

  /// The fire's name as the server sends it: "Near F. Victor Street",
  /// "Taft Avenue corner Gil Puyat Avenue" (v1.12.53; it was "Area 1.2").
  String get designation => (raw['designation'] as String?) ?? '';

  /// The fire's name in the app's language ("Malapit sa ..." in
  /// Tagalog), or "Incident" while it has none. Never the Area number.
  String get name => fireNameOr(designation, t('Incident'));

  /// Where it is in full, from the server (backend v1.12.45): "Near F.
  /// Victor Street, Barangay 76 Zone 10, Pasay"; "Malapit sa ..." in
  /// Tagalog. Null for a fire named before the barangays, or outside Metro
  /// Manila: the phone's own street lookup stands in.
  String? get placeLine {
    final line = (raw['place_line'] as String?)?.trim();
    return line == null || line.isEmpty ? null : fireName(line);
  }

  /// [placeLine] as an address, for a screen whose eyebrow already says
  /// "near" (Figma COO-04, RES-03): "F. Victor Street, Barangay 76 Zone 10,
  /// Pasay".
  String? get address {
    final line = withoutNear((raw['place_line'] as String?) ?? '');
    return line.isEmpty ? null : line;
  }

  /// Whether its name already says its barangay and city ([saysItsPlace]).
  bool get namesItsPlace => saysItsPlace(designation);

  /// Its street and its barangay and city in the server's words: "F. Victor
  /// Street", a corner by its first street, and "Barangay 76 Zone 10, Pasay".
  /// Null for a fire that doesn't [namesItsPlace].
  PlaceName? get place {
    if (!namesItsPlace) return null;
    // Without its number among live fires of one name, "... Pasay (2)".
    List<String> split(String name) =>
        name.replaceFirst(RegExp(r' \(\d+\)$'), '').split(', ');
    final parts = split(address ?? withoutNear(designation));
    // Counted from the end: a street can have a comma of its own ("John
    // Gokongwei, Jr. Boulevard"). The barangay and city are the last two, and
    // the full line puts a Manila district before its city.
    final cut = parts.length - (parts.last == split(designation).last ? 2 : 3);
    // With no street near it, a fire is "Brgy 76, Pasay".
    final street = cut < 1 ? null : parts.take(cut).join(', ');
    return PlaceName(
      street: street?.split(' corner ').first,
      place: parts.skip(cut < 1 ? 0 : cut).join(', '),
    );
  }

  /// The Metro Manila city it is in (backend v1.12.69); null outside it, or
  /// from an older server.
  String? get city => raw['city'] as String?;

  /// A fire of another city that has not alerted this station (v2.0.13; 27 Dec
  /// 2026, answered "Yes, without a sound"): in the lists and on the map, but
  /// not counted, until help is needed there. An older server never says so:
  /// it alerted everyone.
  bool get elsewhere => raw['alerted'] == false;

  /// "In Makati", of one that is [elsewhere].
  String get inCity => switch (city) {
    final city? => t('In {city}', {'city': city}),
    null => t('In another city'),
  };

  String get status => (raw['status'] as String?) ?? 'reported';

  /// The fire codes pressed on it, newest first (backend v1.12.46).
  List<Map<String, dynamic>> get fireCodes => [
    for (final c in (raw['fire_codes'] as List?) ?? const [])
      if (c is Map) c.cast<String, dynamic>(),
  ];

  LatLng? get centre {
    final lat = (raw['centroid_lat'] as num?)?.toDouble();
    final lng = (raw['centroid_lng'] as num?)?.toDouble();
    return lat == null || lng == null ? null : LatLng(lat, lng);
  }

  int get reports => (raw['report_count'] as num?)?.toInt() ?? 0;

  double get score => (raw['confidence_score'] as num?)?.toDouble() ?? 0;

  /// low / medium / high, or null.
  String? get band => raw['confidence_band'] as String?;

  /// "Medium" — the band in words.
  String get bandWord {
    final b = band;
    if (b == null || b.isEmpty) return t('Unscored');
    return t('${b[0].toUpperCase()}${b.substring(1)}');
  }

  /// "Medium 0.46".
  String get confidence => '$bandWord ${score.toStringAsFixed(2)}';

  int get respondingCount =>
      (raw['active_dispatch_count'] as num?)?.toInt() ?? 0;

  String? get alarmLevel => raw['alarm_level'] as String?;

  /// The level and where the fire stands (v1.12.60).
  AlarmStatus get alarm => AlarmStatus.of(raw);

  /// What is burning, once someone on scene has said (PRD v14 §4.5.3).
  FireClassification? get fireType => FireClassification.fromIncident(raw);

  /// The server asks "What's burning?" (backend v1.12.27 and later send
  /// `fire_type`, null until it is answered). An older server never says,
  /// and the app does not ask what it could not save.
  bool get asksFireType => raw.containsKey('fire_type');

  /// The team that said what is burning, and its name (backend v1.12.29);
  /// null before anyone has, or from an older server.
  String? get fireTypeOrgId => raw['fire_type_org_id'] as String?;
  String? get fireTypeOrgName => raw['fire_type_org_name'] as String?;

  /// Whether [me] may say, or correct, what is burning (12 November 2026:
  /// "the first fire organization will fill out so that the second or next
  /// fire organization arrived will not fill that out"): a fire team only,
  /// Fire Volunteer or BFP, the first to answer; after that, only that team.
  /// Police, medical and barangay see the answer.
  bool mayAnswerFireType(Map<String, dynamic>? me) {
    const fire = {'fire_volunteer', 'bfp'};
    if (!fire.contains(me?['agency_type'])) return false;
    if (fireType == null) return true;
    final answeredBy = fireTypeOrgId;
    return answeredBy == null || answeredBy == me?['primary_org_id'];
  }

  /// On scene, or after: when "What's burning?" can be answered.
  bool get onScene =>
      status == 'arrived' ||
      status == 'fire_out' ||
      status == 'post_incident_report';

  DateTime? at(String key) => parseTime(raw[key]);

  DateTime? get reportedAt => at('reported_at');

  /// What a crew has to know before it goes by the place: that no phone gave
  /// it exactly, or that it was set by hand ("Place may be 2 km off",
  /// backend v1.12.74) or made up by an app (backend v1.12.75). Null for one a
  /// phone was at.
  String? get placeCaution => placeCautionOf(
    exactTo: (raw['place_exact_to_m'] as num?)?.toDouble(),
    byHand: raw['place_by_hand'] == true,
    mocked: raw['place_mocked'] == true,
  );

  /// "Written today 2:05 PM, sent later": every report of it waited for a
  /// signal, so it burns since before it was reported (backend v1.12.74).
  String? get timeCaution => timeCautionOf(at('written_at'));

  List<String> _agencies(String key) =>
      ((raw[key] as List?) ?? const []).whereType<String>().toList();

  /// Agencies the reporters asked for.
  List<String> get requested => _agencies('requested_agencies');

  /// Agencies that have accepted (verified) it.
  List<String> get accepted => _agencies('accepted_agencies');

  /// Waiting on a decision: nobody has accepted it yet.
  bool get toDecide => status == 'reported';

  /// The server takes an on-scene decline (v1.12.56 sends `declined_at`).
  bool get offersDecline =>
      raw.containsKey('declined_at') || raw.containsKey('decline');

  /// Under way: accepted, or crews on the way or on scene.
  bool get active => const {'verified', 'en_route', 'arrived'}.contains(status);

  /// Every Post-Incident Report is in; the incident closes when its CIAR is
  /// attached (backend v1.12.57).
  bool get ciarPending => raw['ciar_pending'] == true;

  /// On the ground: someone is on the way or there.
  bool get live => const {'en_route', 'arrived'}.contains(status);
}

/// The fires of a GET /incidents answer as a crew's screens list them: newest
/// first, those [AreaView.elsewhere] after the others.
///
/// The server may not be able to say whether a fire has alerted this station.
/// One that was elsewhere in [before] stays so then: not knowing is no call.
List<AreaView> areasOf(List<dynamic> rows, {List<AreaView> before = const []}) {
  final quiet = {
    for (final a in before)
      if (a.elsewhere) a.id,
  };
  final areas = [
    for (final r in rows.cast<Map<String, dynamic>>())
      AreaView(
        r['alerted'] == null && quiet.contains(r['id'])
            ? {...r, 'alerted': false}
            : r,
      ),
  ];
  return [
    ...areas.where((a) => !a.elsewhere),
    ...areas.where((a) => a.elsewhere),
  ];
}

DateTime? parseTime(Object? iso) =>
    iso is String ? DateTime.tryParse(iso)?.toLocal() : null;

/// "Fire Volunteer", "BFP", "Medical"…
String agencyWord(String agency) => switch (agency) {
  'fire_volunteer' => t('Fire Volunteer'),
  'bfp' => t('BFP'),
  'medical' => t('Medical'),
  'police' => t('Police'),
  'barangay' => t('Barangay'),
  _ => agency,
};

/// What a reporter asked for, with the two fire agencies said once as "Fire".
List<String> askedAgencies(Iterable<String> agencies) => {
  for (final a in agencies)
    a == 'fire_volunteer' || a == 'bfp' ? t('Fire') : agencyWord(a),
}.toList();

/// [askedAgencies] as "Fire, Medical".
String askedFor(Iterable<String> agencies) =>
    askedAgencies(agencies).join(', ');

/// "Fire Volunteer and Medical".
String andList(List<String> words) => switch (words.length) {
  0 => '',
  1 => words.single,
  _ => t('{list} and {last}', {
    'list': words.sublist(0, words.length - 1).join(', '),
    'last': words.last,
  }),
};

/// "just now", "2 min ago", "3 h ago", "yesterday", "14 Sep".
String agoText(DateTime at, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final d = n.difference(at);
  if (d.inMinutes < 1) return t('just now');
  if (d.inMinutes < 60) return t('{n} min ago', {'n': d.inMinutes});
  if (d.inHours < 24) return t('{n} h ago', {'n': d.inHours});
  if (d.inHours < 48) return t('yesterday');
  return dayText(at);
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "14 Sep".
String dayText(DateTime at) => '${at.day} ${t(_months[at.month - 1])}';

/// "9:41 PM".
String clockText(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return '$h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// "today 9:41 PM", "yesterday 5:40 PM", "14 Sep".
String whenText(DateTime at, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final day = DateTime(at.year, at.month, at.day);
  final days = today.difference(day).inDays;
  if (days == 0) return t('today {time}', {'time': clockText(at)});
  if (days == 1) return t('yesterday {time}', {'time': clockText(at)});
  return dayText(at);
}
