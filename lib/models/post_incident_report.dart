/// Post-Incident Report (Master Context v10 §2.5; Figma COO-13).
///
/// Sent once, after fire out, by the responding team captain for everyone who
/// went: what the team saw, the water it used and the backup that arrived, the
/// units, the driver, the crew, what came off the trucks, and when it was.
///
/// Only the narrative is typed; the rest is picked. The form offers the
/// organisation's own units, members and equipment, and starts from what the
/// system already knows — the times, the water levels recorded at the fire,
/// who came and who joined — so the captain confirms and corrects rather than
/// writes.
library;

import '../i18n/i18n.dart';
import 'area_view.dart';
import 'fleet_unit.dart';
import 'water_source.dart';

/// Someone in the captain's organisation, offered as driver and for the
/// roster. From GET /organizations/mine/members.
class OrgMember {
  const OrgMember({required this.id, required this.name, this.role});

  final String id;
  final String name;

  /// 'sub_admin' (a captain) or 'response_team'.
  final String? role;

  factory OrgMember.fromJson(Map<String, dynamic> json) => OrgMember(
    id: json['id'] as String,
    name: ((json['full_name'] as String?) ?? '').trim().isEmpty
        ? t('Member')
        : (json['full_name'] as String).trim(),
    role: json['role'] as String?,
  );
}

/// One unit that went. [equipmentId] links the registered unit when it is one.
class ReportUnit {
  const ReportUnit({
    required this.name,
    this.type,
    this.equipmentId,
    this.litres,
  });

  factory ReportUnit.fromFleet(FleetUnit unit) => ReportUnit(
    name: unit.name,
    type: unit.type,
    equipmentId: unit.id,
    litres: unit.litres,
  );

  final String name;
  final String? type;
  final String? equipmentId;

  /// What its tank holds, "1,500 L", when the register says. For telling the
  /// units apart; not part of the report.
  final String? litres;

  /// What tells two choices apart: the registered unit, or else its name.
  String get key => equipmentId ?? name.toLowerCase();

  /// "Tanker 1 · tanker · 1,500 L"; its type only where the name leaves it
  /// open.
  String get label {
    final kind = type?.trim().toLowerCase() ?? '';
    return [
      name,
      if (kind.isNotEmpty && kind != name.toLowerCase()) kind,
      ?litres,
    ].join(' · ');
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'type': ?type,
    'equipment_id': ?equipmentId,
  };
}

/// Offered when an organisation has no units in its register, so its captain
/// can still say what kind of unit went without typing one.
const List<ReportUnit> kGenericUnits = [
  ReportUnit(name: 'Fire truck', type: 'Fire Truck'),
  ReportUnit(name: 'Water tanker', type: 'Water Tanker'),
  ReportUnit(name: 'Rescue vehicle', type: 'Rescue Vehicle'),
  ReportUnit(name: 'Ambulance', type: 'Ambulance'),
  ReportUnit(name: 'Command vehicle', type: 'Command Vehicle'),
];

/// Things commonly taken off a unit. Shown alongside whatever equipment the
/// organisation has registered.
const List<String> kCommonEquipment = [
  'Hose line',
  'Nozzle',
  'SCBA',
  'Fire extinguisher',
  'Ladder',
  'Axe / Halligan',
  'First aid kit',
  'Hydrant key',
];

/// The smoke the team saw (COO-13 "Tick what you saw"). The wire values are
/// the server's (backend schemas/post_incident_report.py).
enum SmokeColour {
  thickBlack('thick_black'),
  greyWhite('grey_white'),
  other('other');

  const SmokeColour(this.wire);

  final String wire;

  String get label => switch (this) {
    thickBlack => t('Thick black — petrochemicals suspected'),
    greyWhite => t('Grey-white — wood or paper'),
    other => t('Other'),
  };
}

/// What the team heard and saw besides the smoke (COO-13).
enum SceneSign {
  lpgExplosion('lpg_explosion'),
  electricalArcing('electrical_arcing'),
  other('other');

  const SceneSign(this.wire);

  final String wire;

  String get label => switch (this) {
    lpgExplosion => t('LPG or explosion profile'),
    electricalArcing => t('Electrical arcing'),
    other => t('Other'),
  };
}

/// One water source the team drew from, with how full it was before and after,
/// in percent. Either level may be unknown. It starts as the readings the
/// units recorded at the fire, and the captain can change it.
class WaterUsed {
  const WaterUsed({
    required this.sourceType,
    required this.name,
    this.sourceId,
    this.beforePct,
    this.afterPct,
    this.recordedBy,
    this.recordedAt,
  });

  /// A source nobody recorded a level for, which the captain adds.
  factory WaterUsed.fromSource(WaterSource source) => WaterUsed(
    sourceType: source.kind.readingType,
    sourceId: source.id,
    // As the server names a source it has a reading for.
    name: switch (source.kind) {
      WaterKind.hydrant => [?source.code, ?source.address].join(' · '),
      WaterKind.cistern => [?source.code, ?source.name].join(' · '),
      WaterKind.water => source.name ?? '',
    }.ifEmpty(source.kind.noun),
  );

  static WaterUsed? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final type = raw['source_type'];
    final name = raw['name'];
    if (type is! String || name is! String || name.trim().isEmpty) return null;
    return WaterUsed(
      sourceType: type,
      sourceId: raw['source_id'] as String?,
      name: name.trim(),
      beforePct: (raw['before_pct'] as num?)?.toInt(),
      afterPct: (raw['after_pct'] as num?)?.toInt(),
      recordedBy: raw['recorded_by'] as String?,
      recordedAt: parseTime(raw['recorded_at']),
    );
  }

  /// hydrant, cistern or body_of_water.
  final String sourceType;
  final String? sourceId;

  /// "H-074 · Taft Avenue".
  final String name;
  final int? beforePct;
  final int? afterPct;
  final String? recordedBy;
  final DateTime? recordedAt;

  WaterKind get kind => WaterKind.ofReading(sourceType);

  /// "80% → 20%", or what is known of it: "20% left".
  String? get levels => switch ((beforePct, afterPct)) {
    (final int before, final int after) => '$before% → $after%',
    (null, final int after) => t('{pct}% left', {'pct': after}),
    (final int before, null) => t('{pct}% before', {'pct': before}),
    _ => null,
  };

  /// These levels, said by [by] at [at].
  WaterUsed withLevels({
    required int? before,
    required int? after,
    required String? by,
    required DateTime at,
  }) => WaterUsed(
    sourceType: sourceType,
    sourceId: sourceId,
    name: name,
    beforePct: before,
    afterPct: after,
    recordedBy: by,
    recordedAt: at,
  );

  Map<String, dynamic> toJson() => {
    'source_type': sourceType,
    'source_id': ?sourceId,
    'name': name,
    'before_pct': ?beforePct,
    'after_pct': ?afterPct,
    'recorded_by': ?recordedBy,
    'recorded_at': ?recordedAt?.toUtc().toIso8601String(),
  };
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// Another organisation that answered the fire. Ticked at first when a unit of
/// it is on record as arrived.
class BackupTeam {
  const BackupTeam({
    required this.name,
    this.organizationId,
    this.agency,
    this.units,
    this.arrived = false,
  });

  static BackupTeam? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = raw['name'];
    if (name is! String || name.trim().isEmpty) return null;
    return BackupTeam(
      name: name.trim(),
      organizationId: raw['organization_id'] as String?,
      agency: raw['agency'] as String?,
      units: (raw['units'] as num?)?.toInt(),
      arrived: raw['arrived'] == true,
    );
  }

  final String name;
  final String? organizationId;
  final String? agency;
  final int? units;
  final bool arrived;

  /// "BFP Pasay — 2 units".
  String get label => switch (units) {
    null => name,
    1 => t('{name} — 1 unit', {'name': name}),
    final n => t('{name} — {count} units', {'name': name, 'count': n}),
  };

  Map<String, dynamic> toJson() => {
    'organization_id': ?organizationId,
    'name': name,
    'agency': ?agency,
    'units': ?units,
  };
}

/// What is on record for a team's report: GET
/// /incidents/{id}/post-incident-report/prefill (backend v1.12.57).
class SceneRecord {
  const SceneRecord({this.water = const [], this.backup = const []});

  factory SceneRecord.fromJson(Map<String, dynamic> json) => SceneRecord(
    water: [
      for (final w in (json['water_used'] as List?) ?? const [])
        ?WaterUsed.fromJson(w),
    ],
    backup: [
      for (final b in (json['backup'] as List?) ?? const [])
        ?BackupTeam.fromJson(b),
    ],
  );

  final List<WaterUsed> water;
  final List<BackupTeam> backup;
}

/// How many of an item left the unit, as the report says it: "1 Nozzle",
/// "2 × Hose line". An item named by a size takes the × either way: "1 × 15 m
/// hose".
String equipmentText(String item, int count) =>
    count == 1 && !item.startsWith(RegExp(r'\d'))
    ? '1 $item'
    : '$count × $item';

/// v11 §2.5.3: a false alarm must say what the team found. These are the
/// cases the spec names, to pick from; the one chosen is sent as the note.
const List<String> kFalseAlarmReasons = [
  'Prank call',
  'Fire was already out',
  'Wrong address',
  'Nothing found at the scene',
];

class RosterMember {
  const RosterMember({required this.name, this.role, this.userId});

  final String name;

  /// What they did, from the dispatch: "Driver", "Nozzle".
  final String? role;
  final String? userId;

  Map<String, dynamic> toJson() => {
    'name': name,
    if (role != null && role!.trim().isNotEmpty) 'role': role!.trim(),
    'user_id': ?userId,
  };
}

/// What the dispatch log can tell the form before the captain picks anything.
class PostIncidentPrefill {
  const PostIncidentPrefill({
    this.truckLabel,
    this.driverName,
    this.driverUserId,
    this.roster = const [],
  });

  final String? truckLabel;
  final String? driverName;
  final String? driverUserId;
  final List<RosterMember> roster;

  /// From GET /incidents/{id}/dispatches. Withdrawn dispatches are left out —
  /// those responders did not go. The truck is the one most responders crewed;
  /// the driver is whoever was dispatched in a driver role.
  factory PostIncidentPrefill.fromDispatches(
    List<Map<String, dynamic>> dispatches,
  ) {
    final went = dispatches.where((d) => d['status'] != 'withdrawn').toList()
      ..sort(
        (a, b) => ((a['dispatched_at'] as String?) ?? '').compareTo(
          (b['dispatched_at'] as String?) ?? '',
        ),
      );

    final trucks = <String, int>{};
    for (final d in went) {
      final v = (d['vehicle_name'] as String?)?.trim();
      if (v != null && v.isNotEmpty) trucks[v] = (trucks[v] ?? 0) + 1;
    }
    String? truck;
    for (final e in trucks.entries) {
      if (truck == null || e.value > trucks[truck]!) truck = e.key;
    }

    Map<String, dynamic>? driver;
    for (final d in went) {
      if (((d['crew_role'] as String?) ?? '').toLowerCase().contains(
        'driver',
      )) {
        driver = d;
        break;
      }
    }

    final seen = <String>{};
    final roster = <RosterMember>[];
    for (final d in went) {
      final id = d['responder_id'] as String?;
      final name = ((d['responder_name'] as String?) ?? '').trim();
      if (name.isEmpty || (id != null && !seen.add(id))) continue;
      roster.add(
        RosterMember(name: name, role: d['crew_role'] as String?, userId: id),
      );
    }

    return PostIncidentPrefill(
      truckLabel: truck,
      driverName: (driver?['responder_name'] as String?)?.trim(),
      driverUserId: driver?['responder_id'] as String?,
      roster: roster,
    );
  }
}

/// What is still unpicked, in the order the form asks for it, in the reader's
/// language. The server refuses a report with any of it missing (there is no
/// draft state), so the form will not send until this is empty.
List<String> missingPostIncidentFields({
  required int units,
  required bool hasDriver,
  required int roster,
  required int equipment,
  DateTime? incidentAt,
  DateTime? fireOutAt,
  bool falseAlarm = false,
  String? falseAlarmReason,
}) => [
  if (units == 0) t('truck'),
  if (!hasDriver) t('driver'),
  if (roster == 0) t('crew'),
  if (equipment == 0) t('equipment taken'),
  // v11 §2.5.3: mirrors the server's check, so the captain is told here rather
  // than after a refused submit.
  if (falseAlarm && (falseAlarmReason ?? '').trim().isEmpty)
    t('what the team found'),
  if (incidentAt != null && fireOutAt != null && fireOutAt.isBefore(incidentAt))
    t('a fire-out time after the incident'),
];
