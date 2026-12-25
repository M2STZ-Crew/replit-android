import 'package:latlong2/latlong.dart';

import '../i18n/i18n.dart';
import '../location/live_position.dart' show formatDistance, metresBetween;
import '../widgets/map_marker.dart';

/// Water sources on a staff map (v1.12.55, backend v1.12.43): a hydrant, a
/// body of water or an underground cistern, as GET /map/... sends it.
///
/// 19 Nov 2026: Fire Volunteer and BFP coordinators and responders check a
/// hydrant (a cistern too since v2.0.4), and what they found is on every map
/// at once; coordinators add, change and switch off sources for an Admin to
/// approve; every staff member gets directions to any of them. Citizens see
/// where water is, never its status: the server sends them none.
enum WaterKind {
  hydrant('hydrants', 'hydrant', MapMarkerKind.hydrant),
  water('water', 'bodies_of_water', MapMarkerKind.water),
  cistern('cisterns', 'underground_cistern', MapMarkerKind.cistern);

  const WaterKind(this.layerKey, this.layerType, this.marker);

  /// The staff map's layer key (widgets/ops_layers.dart).
  final String layerKey;

  /// The server's map_layer_type, for a proposed change.
  final String layerType;

  final MapMarkerKind marker;

  /// The kind a staff map layer holds; null for a layer that is not water.
  static WaterKind? ofLayer(String key) {
    for (final kind in values) {
      if (kind.layerKey == key) return kind;
    }
    return null;
  }

  String get noun => switch (this) {
    hydrant => t('Fire hydrant'),
    water => t('Body of water'),
    cistern => t('Underground cistern'),
  };

  /// The kind in the CIAR, which is in English whatever the phone's language.
  String get recordNoun => switch (this) {
    hydrant => 'Fire hydrant',
    water => 'Body of water',
    cistern => 'Underground cistern',
  };

  /// The kind as a water reading names it (backend v1.12.56).
  String get readingType => switch (this) {
    hydrant => 'hydrant',
    water => 'body_of_water',
    cistern => 'cistern',
  };

  /// The kind a water reading names.
  static WaterKind ofReading(String type) => switch (type) {
    'cistern' => cistern,
    'body_of_water' => water,
    _ => hydrant,
  };
}

/// A hydrant's or cistern's status (backend v1.12.60; 25 Dec 2026:
/// "unverified (… because they need to verify it), functional, and
/// non-functional only"). Only a check on site gives one, and it counts for
/// six months.
enum WaterStatus {
  unverified('unknown'),
  functional('operational'),
  nonFunctional('non_operational');

  const WaterStatus(this.wire);

  /// The server's hydrant_status.
  final String wire;

  /// What someone can say after checking one.
  static const found = [functional, nonFunctional];

  static WaterStatus parse(Object? value) {
    for (final s in values) {
      if (s.wire == value) return s;
    }
    return unverified;
  }

  String get word => switch (this) {
    unverified => t('Unverified'),
    functional => t('Functional'),
    nonFunctional => t('Non-functional'),
  };

  /// What it means on site.
  String get meaning => switch (this) {
    unverified => t('Nobody has checked it yet'),
    functional => t('Water comes out'),
    nonFunctional => t('Dry, broken or blocked'),
  };
}

/// One water source, with its record as the server sent it.
class WaterSource {
  const WaterSource({
    required this.kind,
    required this.id,
    required this.point,
    required this.row,
  });

  /// Null when the row has no id or no place.
  static WaterSource? from(WaterKind kind, Map<String, dynamic> row) {
    final id = row['id'];
    final lat = row['latitude'];
    final lng = row['longitude'];
    if (id is! String || lat is! num || lng is! num) return null;
    return WaterSource(
      kind: kind,
      id: id,
      point: LatLng(lat.toDouble(), lng.toDouble()),
      row: row,
    );
  }

  final WaterKind kind;
  final String id;
  final LatLng point;
  final Map<String, dynamic> row;

  String? get code => _text(row['code']);
  String? get name => _text(row['name']);
  String? get address => _text(row['address']);
  String? get description => _text(row['description']);
  String? get waterType => _text(row['water_type']);
  bool get accessible => row['is_accessible'] != false;
  int? get capacityLitres => (row['capacity_liters'] as num?)?.toInt();

  /// What the last check of a hydrant or cistern found, while it counts; a
  /// body of water has none.
  WaterStatus? get status => switch (kind) {
    WaterKind.water => null,
    _ when !verified => WaterStatus.unverified,
    WaterKind.hydrant => WaterStatus.parse(row['effective_status']),
    WaterKind.cistern => WaterStatus.parse(row['status']),
  };

  /// Whether its last check found that it works; null for one nobody has
  /// checked, and for a body of water.
  bool? get works => switch (status) {
    WaterStatus.functional => true,
    WaterStatus.nonFunctional => false,
    _ => null,
  };

  /// Its state in a word, whatever it is: a body of water is only accessible
  /// or restricted.
  String get stateWord =>
      status?.word ?? (accessible ? t('Accessible') : t('Restricted'));

  /// When someone last checked it on site, and who: their organisation, else
  /// their name.
  DateTime? get checkedAt {
    final at = row['ground_truth_at'];
    return at is String ? DateTime.tryParse(at)?.toLocal() : null;
  }

  String? get checkedBy =>
      _text(row['checked_by_org']) ?? _text(row['checked_by_name']);

  /// What whoever checked it wrote: "Weak flow at 8 PM".
  String? get note => _text(row['ground_truth_notes']);

  /// Checked on site in the last 6 months (backend v1.12.46). A citizen's
  /// copy says so only of one that works.
  bool get verified => row['verified'] == true;

  /// What the sheet and a screen reader call it: "H-17", "Tripa de
  /// Gallina", else what it is.
  String get title => switch (kind) {
    WaterKind.hydrant => code ?? kind.noun,
    _ => name ?? code ?? kind.noun,
  };

  /// What a list calls it: its name or its code with the street it stands
  /// on, "H-074 · Taft Avenue". Most hydrants have neither, only a city.
  String get listTitle {
    final code = this.code;
    final name = this.name;
    if (name != null) return code == null ? name : '$code · $name';
    return [code ?? kind.noun, ?_street].join(' · ');
  }

  /// "Bayshore Avenue" from "Barangay 76, Bayshore Avenue, Pasay City"; the
  /// barangay when that is all it says before the city.
  String? get _street {
    final parts = [
      for (final part in address?.split(',') ?? const <String>[]) part.trim(),
    ];
    if (parts.length < 2) return null;
    parts.removeLast();
    return parts.firstWhere(
      (part) => !part.startsWith('Barangay '),
      orElse: () => parts.first,
    );
  }

  /// Whether it has a name or a code of its own; else a list calls it by its
  /// kind, which needs no second mention.
  bool get named => name != null || code != null;

  /// What the CIAR calls it: "H-074 · Taft Avenue, Pasay City". Nearly every
  /// hydrant has only its city, which tells none of them apart (v2.0.5):
  /// "Fire hydrant, 225 m from the fire".
  String recordName(LatLng? fire) {
    if (kind != WaterKind.hydrant) {
      return named ? [?code, ?name].join(' · ') : kind.recordNoun;
    }
    if (_street != null) return [code ?? kind.recordNoun, address].join(' · ');
    if (fire == null) return [code ?? kind.recordNoun, ?address].join(' · ');
    return '${code ?? kind.recordNoun}, '
        '${formatDistance(metresBetween(fire, point))} from the fire';
  }

  static String? _text(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

/// What this account may do with water (backend v1.12.43). Every staff
/// member gets directions; Fire Volunteer and BFP coordinators and
/// responders check hydrants and cisterns; their coordinators propose new
/// sources, changes and switch-offs, which an Admin approves.
class WaterPowers {
  const WaterPowers({this.check = false, this.propose = false});

  factory WaterPowers.of(Map<String, dynamic>? me) {
    final role = me?['role'];
    final fire = const {'fire_volunteer', 'bfp'}.contains(me?['agency_type']);
    return WaterPowers(
      check: fire && (role == 'sub_admin' || role == 'response_team'),
      propose: fire && role == 'sub_admin',
    );
  }

  final bool check;
  final bool propose;
}
