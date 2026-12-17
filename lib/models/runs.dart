/// A responder's runs (Figma RES-12; server v1.12.56 GET /incidents/runs):
/// every dispatch of theirs, newest first, and this month's counts.
library;

import '../i18n/fire_names.dart';
import '../i18n/i18n.dart';
import 'field_ops.dart';

/// One run: one dispatch of this responder to one fire.
class Run {
  const Run({
    required this.dispatchId,
    required this.areaId,
    required this.designation,
    required this.status,
    required this.dispatchStatus,
    required this.dispatchedAt,
    this.placeLine,
    this.fireType,
    this.isPractice = false,
    this.arrivedAt,
    this.endedAt,
  });

  final String dispatchId;
  final String areaId;

  /// The fire's short name ("Near F. Victor St., Brgy 76, Pasay").
  final String designation;

  /// Its full place ("Near F. Victor Street, Barangay 76 Zone 10, Pasay"),
  /// when the server has one.
  final String? placeLine;

  /// The incident's status now: fire_out, closed, declined, ...
  final String status;
  final bool isPractice;
  final FireType? fireType;

  /// active, withdrawn (stood down) or completed.
  final String dispatchStatus;
  final DateTime dispatchedAt;

  /// When this unit arrived; null if it never did.
  final DateTime? arrivedAt;
  final DateTime? endedAt;

  bool get arrived => arrivedAt != null;

  /// Ended before the unit got there.
  bool get stoodDown => arrivedAt == null && dispatchStatus != 'active';

  /// The run is still going and the unit is not there yet.
  bool get going => arrivedAt == null && dispatchStatus == 'active';

  /// The place as the fire is named: "Near F. Victor Street", "Taft Avenue
  /// corner Gil Puyat Avenue" — the first part of the full place, else of the
  /// name. Coordinates stay whole.
  String get near {
    final text = (placeLine?.isNotEmpty ?? false) ? placeLine! : designation;
    if (text.isEmpty || RegExp(r'^[-0-9]').hasMatch(text)) return text;
    return text.split(', ').first;
  }

  /// The street on its own: "F. Victor Street".
  String get street {
    const prefix = 'Near ';
    final n = near;
    return n.startsWith(prefix) ? n.substring(prefix.length) : n;
  }

  /// "Structural fire — F. Victor Street"; "No fire found — ..." when it was
  /// declined on scene; "Fire report — ..." before anyone said what burned.
  String get title {
    final where = street;
    final type = fireType;
    if (type != null) {
      return where.isEmpty
          ? t('{type} fire', {'type': t(type.label)})
          : t('{type} fire — {street}', {
              'type': t(type.label),
              'street': where,
            });
    }
    final what = status == 'declined' ? t('No fire found') : t('Fire report');
    return where.isEmpty ? what : '$what — $where';
  }

  static Run? fromJson(Object? json) {
    if (json is! Map) return null;
    final dispatchId = json['dispatch_id'];
    final areaId = json['area_id'];
    final dispatched = DateTime.tryParse('${json['dispatched_at']}');
    if (dispatchId is! String || areaId is! String || dispatched == null) {
      return null;
    }
    DateTime? at(Object? value) =>
        value is String ? DateTime.tryParse(value) : null;
    final place = (json['place_line'] as String?)?.trim();
    return Run(
      dispatchId: dispatchId,
      areaId: areaId,
      designation: (json['designation'] as String? ?? '').trim(),
      placeLine: place == null || place.isEmpty ? null : place,
      status: json['status'] as String? ?? '',
      isPractice: json['is_practice'] == true,
      fireType: FireType.fromWire(json['fire_type']),
      dispatchStatus: json['dispatch_status'] as String? ?? '',
      dispatchedAt: dispatched,
      arrivedAt: at(json['arrived_at']),
      endedAt: at(json['ended_at']),
    );
  }
}

/// The Runs tab's data: this month's counts (Manila time, as the server
/// counts them) and the runs, newest first.
class RunsSummary {
  const RunsSummary({
    this.thisMonth = 0,
    this.arrived = 0,
    this.stoodDown = 0,
    this.runs = const [],
  });

  final int thisMonth;
  final int arrived;
  final int stoodDown;
  final List<Run> runs;

  static RunsSummary fromJson(Map<String, dynamic> json) {
    int count(Object? value) => value is num ? value.toInt() : 0;
    final list = json['runs'];
    return RunsSummary(
      thisMonth: count(json['this_month']),
      arrived: count(json['arrived']),
      stoodDown: count(json['stood_down']),
      runs: [
        if (list is List)
          for (final item in list) ?Run.fromJson(item),
      ],
    );
  }
}

/// Wall-clock time in Manila (UTC+8, no daylight saving), as a DateTime whose
/// fields read Manila's date and hour wherever the phone is set.
DateTime manilaTime(DateTime at) => at.toUtc().add(const Duration(hours: 8));

const List<String> _months = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// "October", or "October 2025" outside this year (in Tagalog "Oktubre").
String monthTitle(DateTime manila, {DateTime? now}) {
  final today = now ?? manilaTime(DateTime.now());
  final month = t(_months[manila.month - 1]);
  return manila.year == today.year ? month : '$month ${manila.year}';
}

/// "Today", "Yesterday", "12 October", "12 October 2025".
String runDay(DateTime manila, {DateTime? now}) {
  final today = now ?? manilaTime(DateTime.now());
  final days = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(manila.year, manila.month, manila.day)).inDays;
  if (days == 0) return t('Today');
  if (days == 1) return t('Yesterday');
  final day = '${manila.day} ${t(_months[manila.month - 1])}';
  return manila.year == today.year ? day : '$day ${manila.year}';
}

/// The fire's name for a sentence, in the app's language ("Malapit sa ...").
String runNear(Run run) => fireName(run.near);
