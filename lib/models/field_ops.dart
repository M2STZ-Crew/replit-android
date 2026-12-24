/// The presentation models for the PRD v13 field operations that the pass 6
/// design draws (REPLIT (MAIN) 04 · V13 field operations): fire type on
/// arrival, the decline report, on-scene requests, the neighbourhood safety
/// answers, citizen fire-out votes, the CIAR's state and water levels.
///
/// None of these is sent anywhere by this file. Every one has its endpoint:
/// the roll call and the fire-out vote since backend v1.12.55, declining,
/// on-scene requests and water levels since v1.12.56, the CIAR since v1.12.57
/// (models/ciar.dart). The widgets built on these models take a callback for
/// every act, so whoever wires an endpoint owns the call and its result; see
/// docs/FRONTEND_INTEGRATION_HANDOFF.md.
library;

import 'package:latlong2/latlong.dart';

import '../i18n/i18n.dart';
import '../location/live_position.dart';

/// What is burning (PRD v13 §4.5.3). The wire values are the PRD's
/// `fire_type` enum (§6.2).
///
/// PRD v14 removed Agricultural from Structural: Pasay has no agricultural
/// land. It is not offered any more; an older report that carries it still
/// reads, because a [FireClassification] keeps its subtype as words.
enum FireType {
  structural('structural', 'Structural', [
    'Residential',
    'Commercial',
    'Industrial',
  ]),
  electrical('electrical', 'Electrical', [
    'High-tension wire',
    'Transformer',
    'Entrance wire',
    'Meter',
  ]),
  vehicular('vehicular', 'Vehicular', [
    'Motorcycle',
    'Tricycle',
    'Sedan',
    'SUV',
    'Truck',
    'E-bike',
    'E-car',
  ]),
  rubbish('rubbish', 'Rubbish', []),
  grass('grass', 'Grass', []),
  chemical('chemical', 'Chemical', []);

  const FireType(this.wire, this.label, this.subtypes);

  final String wire;
  final String label;

  /// The subtypes in the order the sheet lists them; empty when the type is
  /// confirmed directly (Rubbish, Grass, Chemical).
  final List<String> subtypes;

  bool get hasSubtypes => subtypes.isNotEmpty;

  static FireType? fromWire(Object? wire) {
    for (final type in values) {
      if (type.wire == wire) return type;
    }
    return null;
  }
}

/// A subtype as the server says it: "High-tension wire" is
/// `high_tension_wire`, "E-bike" is `e_bike`, "SUV" is `suv`
/// (app/services/fire_type.py).
String fireSubtypeWire(String label) => label
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
    .replaceAll(RegExp(r'^_+|_+$'), '');

/// A fire type, and its subtype when it has them.
class FireClassification {
  const FireClassification(this.type, [this.subtype])
    : assert(
        subtype == null || subtype != '',
        'an empty subtype is no subtype',
      );

  final FireType type;
  final String? subtype;

  /// What an incident from the server says is burning (`fire_type`,
  /// `fire_subtype`), or null while nobody has said. A subtype this app does
  /// not list is kept as the server's words.
  static FireClassification? fromIncident(Map<String, dynamic> raw) {
    final type = FireType.fromWire(raw['fire_type']);
    if (type == null) return null;
    final wire = raw['fire_subtype'] as String?;
    if (wire == null || wire.isEmpty) return FireClassification(type);
    for (final label in type.subtypes) {
      if (fireSubtypeWire(label) == wire) {
        return FireClassification(type, label);
      }
    }
    return FireClassification(type, wire.replaceAll('_', ' '));
  }

  /// The body of POST /incidents/{id}/fire-type.
  Map<String, dynamic> toJson() => {
    'fire_type': type.wire,
    'fire_subtype': subtype == null ? null : fireSubtypeWire(subtype!),
  };

  /// "Structural — Residential", or "Rubbish".
  String get label =>
      subtype == null ? t(type.label) : '${t(type.label)} — ${t(subtype!)}';

  @override
  bool operator ==(Object other) =>
      other is FireClassification &&
      other.type == type &&
      other.subtype == subtype;

  @override
  int get hashCode => Object.hash(type, subtype);
}

/// What a Responder found instead of a fire (PRD v13 §4.5.3, decline report).
enum DeclineCategory {
  prank('prank', 'Prank'),
  alreadyOut('already_extinguished', 'Already extinguished'),
  wrongAddress('wrong_address', 'Wrong address'),
  other('other', 'Other');

  const DeclineCategory(this.wire, this.label);

  final String wire;
  final String label;

  /// The category the server sent, or null for one this build does not know.
  static DeclineCategory? fromWire(Object? wire) {
    for (final c in values) {
      if (c.wire == wire) return c;
    }
    return null;
  }
}

/// The brief decline report a declined Area needs before it ends (Figma
/// RES-15, RES-17): what the unit found, and whether a photo went with it.
class DeclineReport {
  const DeclineReport({
    required this.category,
    required this.narrative,
    this.hasPhoto = false,
    this.declinedAt,
    this.declinedByName,
    this.declinedByOrg,
  });

  final DeclineCategory category;
  final String narrative;
  final bool hasPhoto;
  final DateTime? declinedAt;
  final String? declinedByName;
  final String? declinedByOrg;

  /// The incident's `decline` (server v1.12.56), or null when it has none.
  static DeclineReport? fromJson(Object? json) {
    if (json is! Map) return null;
    final category = DeclineCategory.fromWire(json['category']);
    final narrative = (json['narrative'] as String?)?.trim() ?? '';
    if (category == null || narrative.isEmpty) return null;
    final at = json['declined_at'];
    return DeclineReport(
      category: category,
      narrative: narrative,
      hasPhoto: json['has_photo'] == true,
      declinedAt: at is String ? DateTime.tryParse(at)?.toLocal() : null,
      declinedByName: (json['declined_by_name'] as String?)?.trim(),
      declinedByOrg: (json['declined_by_org'] as String?)?.trim(),
    );
  }
}

/// The Areas this phone's unit said "Arrived — there is a fire" for (Figma
/// RES-08): the on-scene question then goes straight to what is burning.
abstract final class ArrivalAnswers {
  static final Set<String> _fire = {};

  static void thereIsAFire(String areaId) => _fire.add(areaId);

  static bool saidFire(String areaId) => _fire.contains(areaId);

  /// Tests start from nothing said.
  static void clear() => _fire.clear();
}

/// The four on-scene requests (PRD v13 §4.5.3, §4.7). On mobile every one
/// goes to the sender's own Admin.
enum FieldRequestType {
  water('Need water'),
  equipment('Need equipment'),
  backup('Need backup'),
  escalation('Alarm escalation');

  const FieldRequestType(this.label);

  final String label;

  /// The kind a request is sent as (backend v1.12.56): water, equipment or
  /// backup. An escalation is an alarm request to BFP, not one of these.
  static FieldRequestType? fromWire(Object? wire) => switch (wire) {
    'water' => water,
    'equipment' => equipment,
    'backup' => backup,
    _ => null,
  };
}

enum Urgency {
  low('Low'),
  medium('Medium'),
  high('High');

  const Urgency(this.label);

  final String label;
}

/// Who a Need backup asks for (PRD v13 §4.5.3).
enum BackupAgency {
  firefighter('Firefighter', 'Fire Volunteer and BFP Admins', 'fire_volunteer'),
  medical('Medical', 'Medical Admins', 'medical'),
  police('Police', 'PNP Admins', 'police'),
  barangayTanod('Barangay Tanod', 'Barangay Admins', 'barangay');

  const BackupAgency(this.label, this.recipients, this.agency);

  final String label;

  /// Whose Admins the request reaches.
  final String recipients;

  /// The agency_type its plate is drawn for.
  final String agency;
}

/// The alarm levels a Fire Volunteer may propose (PRD v13 §0.3, §19.3). The
/// sheet offers the levels above the current one; BFP alone sets it.
const List<String> kAlarmLevels = [
  '1st Alarm',
  '2nd Alarm',
  '3rd Alarm',
  '4th Alarm',
  '5th Alarm',
  'TF Alpha',
  'TF Bravo',
  'TF Charlie',
  'TF Delta',
  'TF Echo',
  'TF Hotel',
  'TF India',
  'General Alarm',
];

/// One request as the sheet hands it to its caller.
class FieldRequest {
  const FieldRequest.water({required this.amount, required this.urgency})
    : type = FieldRequestType.water,
      equipment = null,
      agency = null,
      level = null;

  const FieldRequest.equipment({required this.equipment, required this.urgency})
    : type = FieldRequestType.equipment,
      amount = null,
      agency = null,
      level = null;

  const FieldRequest.backup({required this.agency, required this.urgency})
    : type = FieldRequestType.backup,
      amount = null,
      equipment = null,
      level = null;

  const FieldRequest.escalation({required this.level})
    : type = FieldRequestType.escalation,
      amount = null,
      equipment = null,
      agency = null,
      urgency = null;

  final FieldRequestType type;

  /// Need water: the estimate as typed ("2,000 litres").
  final String? amount;

  /// Need equipment: what is needed, in the sender's words.
  final String? equipment;

  final BackupAgency? agency;

  /// Alarm escalation: one of [kAlarmLevels].
  final String? level;

  final Urgency? urgency;
}

/// An on-scene request as the server keeps it (backend v1.12.56): what was
/// asked, who asked, and whether their Admin has seen it or done it. An
/// organisation's staff see its own requests, newest first.
class SentRequest {
  const SentRequest({
    required this.id,
    required this.type,
    required this.status,
    this.requestedBy,
    this.requestedByName,
    this.createdAt,
    this.answeredAt,
    this.passedOn = const [],
  });

  /// Null for a row without an id or a kind this app does not know.
  static SentRequest? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final type = FieldRequestType.fromWire(raw['kind']);
    if (id is! String || type == null) return null;
    DateTime? at(Object? value) =>
        value is String ? DateTime.tryParse(value)?.toLocal() : null;
    String? text(Object? value) {
      final s = value is String ? value.trim() : '';
      return s.isEmpty ? null : s;
    }

    return SentRequest(
      id: id,
      type: type,
      status: text(raw['status']) ?? 'sent',
      requestedBy: text(raw['requested_by']),
      requestedByName: text(raw['requested_by_name']),
      createdAt: at(raw['created_at']),
      answeredAt: at(raw['answered_at']),
      passedOn: [
        for (final p in (raw['passed_on'] as List?) ?? const [])
          if (p is Map)
            PassedOnRequest(
              organization: text(p['organization_name']),
              status: text(p['status']) ?? 'sent',
              answeredAt: at(p['answered_at']),
            ),
      ],
    );
  }

  final String id;
  final FieldRequestType type;

  /// sent, acknowledged (the Admin has seen it), declined, done or cancelled.
  final String status;
  final String? requestedBy;
  final String? requestedByName;
  final DateTime? createdAt;
  final DateTime? answeredAt;

  /// The organizations the Admin passed it on to, and what each answered
  /// (backend v1.12.57). Empty while the Admin keeps it.
  final List<PassedOnRequest> passedOn;
}

/// An on-scene request as another organization has it.
class PassedOnRequest {
  const PassedOnRequest({
    required this.organization,
    required this.status,
    this.answeredAt,
  });

  final String? organization;

  /// sent, acknowledged, accepted, declined, done or cancelled.
  final String status;
  final DateTime? answeredAt;
}

/// A resident's answer to "Are you safe?" (PRD v13 §4.2). The wire values are
/// the PRD's additions to `neighborhood_response` (§6.2).
enum SafetyAnswer {
  safe('safe'),
  needHelp('need_help'),
  notInArea('not_in_area');

  const SafetyAnswer(this.wire);

  final String wire;
}

/// The Area's safety roll call (PRD v13 §4.2, CIAR Part III).
class SafetyRollCall {
  const SafetyRollCall({
    required this.safe,
    required this.needHelp,
    required this.notInArea,
  });

  final int safe;
  final int needHelp;
  final int notInArea;
}

/// Where the CIAR is (PRD v13 §4.8): waiting for every team's report, being
/// written, stopped, or locked. There is no regenerate: it is immutable.
enum CiarState { waiting, generating, failed, ready }

/// Water levels move in 5 % steps from 0 to 100 (PRD v13 §4.9.6).
abstract final class WaterLevel {
  static const int step = 5;

  static bool isValid(int pct) => pct >= 0 && pct <= 100 && pct % step == 0;

  /// The nearest valid level.
  static int snap(num pct) => ((pct.clamp(0, 100) / step).round() * step);

  /// 0 % marks the source as not usable.
  static bool usable(int pct) => pct > 0;

  /// 5–25 % is low.
  static bool low(int pct) => pct > 0 && pct <= 25;
}

/// One resident near a fire who answered "I need help" (backend v1.12.55,
/// `GET /incidents/{id}/roll-call`): who, how to reach them, where and when.
/// Only the team going to the fire is sent these.
class HelpRequest {
  const HelpRequest(this.raw);

  final Map<String, dynamic> raw;

  String get userId => raw['user_id'] as String? ?? '';

  String get name => (raw['name'] as String?)?.trim() ?? '';

  /// Their mobile number; null when they have none on file.
  String? get phone {
    final p = (raw['phone'] as String?)?.trim();
    return p == null || p.isEmpty ? null : p;
  }

  /// Where they were when they answered; null when their phone sent none.
  LatLng? get at {
    final lat = (raw['lat'] as num?)?.toDouble();
    final lng = (raw['lng'] as num?)?.toDouble();
    return lat == null || lng == null ? null : LatLng(lat, lng);
  }

  DateTime? get raisedAt =>
      DateTime.tryParse(raw['raised_at'] as String? ?? '')?.toLocal();

  /// The same while this answer stands; asking again makes a new one.
  String get key => '$userId@${raw['raised_at']}';
}

/// A fire's safety roll call as the team sees it (backend v1.12.55): how
/// residents near it answered, who needs help, and the "Fire looks out"
/// votes of the last minutes.
class RollCallView {
  const RollCallView(this.raw);

  final Map<String, dynamic> raw;

  static int _int(Object? v) => (v as num?)?.toInt() ?? 0;

  SafetyRollCall get counts => SafetyRollCall(
    safe: _int(raw['safe']),
    needHelp: _int(raw['need_help']),
    notInArea: _int(raw['not_in_area']),
  );

  /// Somebody has answered.
  bool get any {
    final c = counts;
    return c.safe + c.needHelp + c.notInArea > 0;
  }

  /// When the last answer came in.
  DateTime? get updatedAt =>
      DateTime.tryParse(raw['updated_at'] as String? ?? '')?.toLocal();

  /// Who asked for help: sent only to the team going to the fire.
  List<HelpRequest> get help => raw['help_visible'] == true
      ? [
          for (final h in (raw['help'] as List? ?? const []))
            if (h is Map<String, dynamic>) HelpRequest(h),
        ]
      : const [];

  /// Residents within 100 m who said the fire looks out, in the window.
  int get fireOutVotes => _int(raw['fire_out_votes']);

  int get fireOutWindowMinutes {
    final m = _int(raw['fire_out_window_minutes']);
    return m > 0 ? m : 10;
  }
}

/// One of the eight compass points, for "62 m north-east of the fire".
String compassWord(double bearing) =>
    switch ((((bearing % 360) + 360) % 360 / 45).round() % 8) {
      0 => t('north'),
      1 => t('north-east'),
      2 => t('east'),
      3 => t('south-east'),
      4 => t('south'),
      5 => t('south-west'),
      6 => t('west'),
      _ => t('north-west'),
    };

/// Where a resident who asked for help is, from the fire: "62 m north-east
/// of the fire · Leveriza Street" (04 · Help alert).
String helpWhere({LatLng? fire, LatLng? at, String? street}) {
  if (at == null) return t('Location not shared. Call them to find them.');
  final parts = <String>[];
  if (fire != null) {
    const geo = Distance();
    final metres = geo.as(LengthUnit.Meter, fire, at);
    parts.add(
      metres < 10
          ? t('At the fire')
          : t('{distance} {direction} of the fire', {
              'distance': formatDistance(metres),
              'direction': compassWord(geo.bearing(fire, at)),
            }),
    );
  }
  if (street != null && street.isNotEmpty) parts.add(street);
  return parts.isEmpty ? t('Location shared') : parts.join(' · ');
}
