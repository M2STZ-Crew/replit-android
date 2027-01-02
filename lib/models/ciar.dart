/// A fire's CIAR, as GET /incidents/{id}/ciar gives it (backend v1.12.57;
/// Figma COO-14 to COO-14d).
///
/// It has six parts: I to V come straight from the records, VI is the AI's
/// narrative of them. The server writes it once, when every team that joined
/// has sent its Post-Incident Report, and the incident closes with it. Nobody
/// edits it: an Admin puts a correction on record beside it.
///
/// It is written and locked in English, with Philippine times, so what is on
/// record is shown as it was written. What names it (the parts, their
/// headings, the rows) is in the reader's language: [ciarWord].
library;

import '../i18n/i18n.dart';
import 'area_view.dart';
import 'field_ops.dart';
import 'runs.dart' show manilaTime;

/// One line of a part: "Fire out confirmed", "10:11:02 PM".
class CiarRow {
  const CiarRow({required this.label, required this.text});

  final String label;
  final String text;
}

/// Lines that belong together inside a part: one team's report, or the
/// residents' reports in the order they came in.
class CiarGroup {
  const CiarGroup({required this.title, this.sub, this.rows = const []});

  final String title;

  /// "Reported by M. Reyes, 10:24:08 PM", or "and 12 more reports".
  final String? sub;
  final List<CiarRow> rows;
}

/// One of the six parts.
class CiarPart {
  const CiarPart({
    required this.key,
    required this.numeral,
    required this.title,
    required this.heading,
    this.summary,
    this.rows = const [],
    this.groups = const [],
    this.text,
  });

  /// timeline, scene, evidence, command, resources or narrative.
  final String key;

  /// "I" to "VI".
  final String numeral;

  /// Its name in the list, and the longer one over it once open.
  final String title;
  final String heading;

  /// What it comes to, under its name: "7 reports · 12 safe, 0 need help".
  final String? summary;
  final List<CiarRow> rows;
  final List<CiarGroup> groups;

  /// The narrative; null for the parts that are facts.
  final String? text;
}

/// A correction an Admin put on record. The CIAR itself stays as it was.
class CiarCorrection {
  const CiarCorrection({
    required this.id,
    required this.label,
    required this.now,
    this.at,
    this.byName,
    this.organization,
    this.was,
    this.reason,
  });

  final String id;
  final DateTime? at;
  final String? byName;
  final String? organization;

  /// Which line it corrects: "Fire type".
  final String label;
  final String? was;
  final String now;
  final String? reason;

  /// Longer than this, a value is not said inside a sentence.
  static const int _long = 90;

  /// "E. Navarro (Admin) recorded: fire type is Structural — Commercial, not
  /// Structural — Residential."
  String get sentence {
    // Only Admins correct a CIAR (backend routes/ciar.py).
    final who = byName != null
        ? '$byName (Admin)'
        : organization ?? t('An Admin');
    final word = ciarWord(label);
    final before = was;
    if (before == null || before.length > _long || now.length > _long) {
      return t('{who} recorded a correction of {field}: {now}', {
        'who': who,
        'field': word,
        'now': now,
      });
    }
    return t('{who} recorded: {field} is {now}, not {was}.', {
      'who': who,
      'field': word.isEmpty ? word : word[0].toLowerCase() + word.substring(1),
      'now': now,
      'was': before,
    });
  }
}

/// Where a fire's CIAR stands, and the document once it is locked.
class Ciar {
  const Ciar({
    required this.state,
    this.noAiKey = false,
    this.reference,
    this.designation,
    this.placeLine,
    this.status = 'post_incident_report',
    this.fireType,
    this.waitingOn = const [],
    this.reportsFiled = 0,
    this.reportSentAt,
    this.lockedAt,
    this.parts = const [],
    this.corrections = const [],
  });

  factory Ciar.fromJson(Map<String, dynamic> json) {
    CiarRow row(Map<String, dynamic> r) =>
        CiarRow(label: _text(r['label']) ?? '', text: _text(r['text']) ?? '');
    return Ciar(
      state: switch (json['state']) {
        'ready' => CiarState.ready,
        'failed' => CiarState.failed,
        'writing' => CiarState.generating,
        _ => CiarState.waiting,
      },
      noAiKey: json['reason'] == 'no_ai_key',
      reference: _text(json['reference']),
      designation: _text(json['designation']),
      placeLine: _text(json['place_line']),
      status: _text(json['status']) ?? 'post_incident_report',
      fireType: FireClassification.fromIncident(json),
      waitingOn: [
        for (final name in (json['waiting_on'] as List?) ?? const [])
          ?_text(name),
      ],
      reportsFiled: (json['reports_filed'] as num?)?.toInt() ?? 0,
      reportSentAt: parseTime(json['report_sent_at']),
      lockedAt: parseTime(json['locked_at']),
      parts: [
        for (final p in _maps(json['parts']))
          CiarPart(
            key: _text(p['key']) ?? '',
            numeral: _text(p['numeral']) ?? '',
            title: _text(p['title']) ?? '',
            heading: _text(p['heading']) ?? _text(p['title']) ?? '',
            summary: _text(p['summary']),
            rows: [for (final r in _maps(p['rows'])) row(r)],
            groups: [
              for (final g in _maps(p['groups']))
                CiarGroup(
                  title: _text(g['title']) ?? '',
                  sub: _text(g['sub']),
                  rows: [for (final r in _maps(g['rows'])) row(r)],
                ),
            ],
            text: _text(p['text']),
          ),
      ],
      corrections: [
        for (final c in _maps(json['corrections']))
          CiarCorrection(
            id: _text(c['id']) ?? '',
            at: parseTime(c['at']),
            byName: _text(c['by_name']),
            organization: _text(c['organization']),
            label: _text(c['label']) ?? _text(c['field']) ?? '',
            was: _text(c['was']),
            now: _text(c['now']) ?? '',
            reason: _text(c['reason']),
          ),
      ],
    );
  }

  final CiarState state;

  /// [CiarState.failed] because this server has no AI key: nothing writes one,
  /// and the incident closed without it. Any other failure is tried again.
  final bool noAiKey;

  /// "IR-2026-00142". An incident has one from its first report on.
  final String? reference;
  final String? designation;
  final String? placeLine;

  /// The incident's own status: closed, once the CIAR is attached.
  final String status;
  final FireClassification? fireType;

  /// The teams that have not sent their report, while [CiarState.waiting].
  final List<String> waitingOn;
  final int reportsFiled;
  final DateTime? reportSentAt;
  final DateTime? lockedAt;
  final List<CiarPart> parts;
  final List<CiarCorrection> corrections;

  bool get closed => status == 'closed';

  /// Nothing more will happen to it by itself.
  bool get settled => state == CiarState.ready || noAiKey;
}

String? _text(Object? value) {
  final s = value is String ? value.trim() : '';
  return s.isEmpty ? null : s;
}

Iterable<Map<String, dynamic>> _maps(Object? value) =>
    ((value as List?) ?? const []).whereType<Map<String, dynamic>>();

/// What the server calls the parts, their headings and their rows (backend
/// ciar_parts.py and incident_records.py), listed so that each one has its
/// Tagalog (test/tagalog_test.dart).
const List<String> kCiarWords = [
  'Timeline and confidence',
  'Scene profile',
  'Scene profile — Coordinator observations',
  'Evidence trail',
  'Crowdsourced evidence trail',
  'Command audit log',
  'Resources and logistics',
  'Formal narrative',
  // Part I.
  'Date',
  'First report',
  'Peak report volume',
  'First acknowledge',
  'Arrived on scene',
  'Alarm level',
  'Under control',
  'Fire out confirmed',
  'Final confidence',
  'False alarm',
  // Part II.
  'Fire type',
  'Smoke colour',
  'Sound and visual signs',
  'Agencies requested',
  'Narrative',
  // Part III.
  'Reports',
  'Reporters’ badges',
  'Citizens asked nearby',
  // As records written before server v1.12.59 have it.
  'Residents asked nearby',
  'Safety roll call',
  'Said the fire looked out',
  'Reports in the order they came in',
  // Part V.
  'On scene',
  'Water used',
  'Backup that arrived',
  'Water requested',
  'Equipment requested',
  'Backup requested',
  'Fire code',
  'Time of the incident',
  'Time the fire was out',
  'Units',
  'Driver',
  'Crew',
  'Equipment taken',
  'No report from',
  // Part IV: what the audit log says was done.
  'Routed to agencies',
  'Acknowledged',
  'Also acknowledged',
  'First unit on the way',
  'Joined the response',
  'Left the response',
  'Nobody going any more',
  'Set the fire type',
  'Declared under control',
  'Withdrew under control',
  'Marked fire out',
  'Rejected the report',
  'Declined: no fire found',
  'Sent the post-incident report',
  'Stopped waiting for a team’s report',
  'Closed without a CIAR',
  'Merged a duplicate into this fire',
  'Kept apart from a nearby fire',
  'Asked BFP to raise the alarm',
  'Raised the alarm',
  'Raised the alarm, as asked',
  'Declined the alarm request',
  'Cancelled the alarm request',
  'Deleted the alarm request',
  'Asked for help on scene',
  'Answered a request',
  'Used a water source',
  // Before v1.12.60.
  'Recorded a water level',
];

final RegExp _numbered = RegExp(r'^Report (\d+)$');
final RegExp _reportedBy = RegExp(r'^Reported by (.+?), (.+)$');
final RegExp _moreReports = RegExp(r'^and (\d+) more reports?$');

/// What names a part or a row, in the reader's language. One about a team
/// ends in its name: "Narrative · Pasay Fire Volunteers".
String ciarWord(String label) {
  final said = label.replaceAll("'", '’');
  final numbered = _numbered.firstMatch(said);
  if (numbered != null) return t('Report {number}', {'number': numbered[1]});
  final [name, ...team] = said.split(' · ');
  return [t(name), ...team].join(' · ');
}

/// The line under a group's title: who reported it and when, or how many
/// reports are not listed.
String? ciarSub(String? sub) {
  if (sub == null) return null;
  final by = _reportedBy.firstMatch(sub);
  if (by != null) {
    return t('Reported by {name}, {time}', {'name': by[1], 'time': by[2]});
  }
  final more = _moreReports.firstMatch(sub);
  if (more != null) return t('and {count} more reports', {'count': more[1]});
  return sub;
}

/// When something on record happened, in Philippine time wherever the phone is
/// set, as the record's own lines and its PDF have it.
String recordMoment(DateTime at, {DateTime? now}) =>
    momentText(manilaTime(at), now: manilaTime(now ?? DateTime.now()));

/// "10:26 PM" today, "28 Nov, 10:26 PM" on another day, with the year of
/// another one.
String momentText(DateTime at, {DateTime? now}) {
  final today = now ?? DateTime.now();
  if (at.year == today.year && at.month == today.month && at.day == today.day) {
    return clockText(at);
  }
  final year = at.year == today.year ? '' : ' ${at.year}';
  return '${dayText(at)}$year, ${clockText(at)}';
}
