import 'package:flutter/material.dart';

import '../../alerts/phone_alerts.dart';
import '../../models/alarm.dart';
import '../../models/area_view.dart';
import '../../models/coordinator_powers.dart';
import '../../widgets/alerts_off.dart';
import '../../widgets/coordinator_kit.dart';
import '../../widgets/design.dart';
import '../../widgets/felt.dart';
import '../../widgets/glide_rows.dart';
import '../bfp/bfp_alarm_requests_screen.dart';
import '../subadmin/post_incident_report_screen.dart';
import 'area_decision_screen.dart';
import 'coordinator_feed.dart';
import 'coordinator_shell.dart';
import 'overlap_screen.dart';
import '../../widgets/skeleton.dart';
import '../../i18n/fire_names.dart';
import '../../i18n/i18n.dart';

/// Which part of the queue is showing.
enum QueueSegment { decide, active, file }

/// The Queue tab (06 · C01–C03): what needs this coordinator, in three
/// counted segments — To decide (coral), Active (red), To file (green). Fires
/// of other cities that have not alerted this station come after its own, not
/// counted (v2.0.13).
class QueueTab extends StatefulWidget {
  const QueueTab({super.key, required this.feed, required this.shell});

  final CoordinatorFeed feed;
  final CoordinatorShellState shell;

  @override
  State<QueueTab> createState() => _QueueTabState();
}

class _QueueTabState extends State<QueueTab> {
  QueueSegment _segment = QueueSegment.decide;

  /// What is new in each part, seen or not (v2.0.9): it glows when its part
  /// is next opened.
  final Map<QueueSegment, Arrivals> _news = {
    for (final s in QueueSegment.values) s: Arrivals(),
  };

  CoordinatorFeed get _feed => widget.feed;
  CoordinatorPowers get _powers => CoordinatorPowers.of(_feed.me);

  /// What a new Area asks this coordinator's agency for: "Fire", "Police".
  String get _askedWord => switch (_feed.agency) {
    'police' => t('Police'),
    'medical' => t('Medical'),
    'barangay' => t('Barangay'),
    _ => t('Fire'),
  };

  /// "Pasay Fire Volunteers · Team 2": whose queue this is.
  Future<void> _decide(AreaView area) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AreaDecisionScreen(
          areaId: area.id,
          me: _feed.me,
          api: _feed.api,
          onLive: widget.shell.showLive,
        ),
      ),
    );
    await _feed.load();
  }

  Future<void> _file(AreaView area) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PostIncidentReportScreen(
          areaId: area.id,
          designation: area.designation,
          api: _feed.api,
        ),
      ),
    );
    await _feed.load();
  }

  Future<void> _review(Map<String, dynamic> overlap) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => OverlapScreen(overlap: overlap, feed: _feed),
      ),
    );
    await _feed.load();
  }

  Future<void> _answerAlarm(AlarmRequest first) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            BfpAlarmRequestsScreen(api: _feed.api, focusRequestId: first.id),
      ),
    );
    await _feed.load();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_feed, PhoneAlerts.trouble]),
      builder: (context, _) => SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TabHeader(eyebrow: _feed.team, title: t('Queue')),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
              child: _segments(),
            ),
            const SizedBox(height: 12),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _segments() {
    final counts = {
      QueueSegment.decide: _feed.toDecide.length,
      QueueSegment.active: _feed.active.length,
      QueueSegment.file: _feed.owed.length,
    };
    Widget segment(QueueSegment s, String label, SegmentTone tone) => Expanded(
      child: CountSegment(
        // Still loading: a dash, not "nothing".
        count: _feed.loaded ? counts[s] : null,
        label: label,
        tone: tone,
        selected: _segment == s,
        onTap: () => setState(() => _segment = s),
      ),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          segment(QueueSegment.decide, t('To decide'), SegmentTone.attention),
          const SizedBox(width: 8),
          segment(QueueSegment.active, t('Active'), SegmentTone.live),
          const SizedBox(width: 8),
          segment(QueueSegment.file, t('To file'), SegmentTone.settled),
        ],
      ),
    );
  }

  Widget _body() {
    final children = !_feed.loaded
        ? [
            // Figma COO-01 Loading: an overlap, a heading and the cards.
            if (_feed.error == null)
              SkeletonList(
                label: t('Loading the queue…'),
                shapes: const [
                  SkeletonShape.card(),
                  SkeletonShape.row(),
                  SkeletonShape.card(251),
                  SkeletonShape.card(234),
                  SkeletonShape.row(),
                ],
              )
            // COO-01 Error.
            else
              ListLoadError(onRetry: _feed.load),
          ]
        : [
            if (PhoneAlerts.trouble.value case final trouble?)
              AlertsOff(trouble),
            ...switch (_segment) {
              QueueSegment.decide => _decideList(),
              QueueSegment.active => _activeList(),
              QueueSegment.file => _fileList(),
            },
          ];
    for (final s in QueueSegment.values) {
      _news[s]!.tell(_feed.loaded ? _idsOf(s) : null);
    }
    return PullToRefresh(
      onRefresh: _feed.load,
      child: ScrollFade(
        child: GlideRows(
          key: ValueKey(_segment),
          ids: _feed.loaded ? _idsOf(_segment) : null,
          arrivals: _news[_segment],
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              24,
              4,
              24,
              MediaQuery.paddingOf(context).bottom + kScrollFadeEndPadding,
            ),
            addRepaintBoundaries: false,
            children: [
              for (final (i, child) in children.indexed) ...[
                if (i > 0) const SizedBox(height: 12),
                child,
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// The rows of a part that can be new, as [GlideRow] knows them.
  List<Object> _idsOf(QueueSegment s) => switch (s) {
    QueueSegment.decide => [
      if (_feed.alarmAsks.isNotEmpty) _askId(_feed.alarmAsks.first),
      for (final o in _feed.overlaps.take(1)) _overlapId(o),
      for (final a in _feed.toDecide) a.id,
      for (final a in _feed.elsewhere)
        if (a.toDecide) _elsewhereId(a),
    ],
    QueueSegment.active => [
      for (final a in _feed.active) a.id,
      for (final a in _feed.elsewhere)
        if (a.active) _elsewhereId(a),
    ],
    QueueSegment.file => [for (final a in _feed.owed) a.id],
  };

  static Object _askId(AlarmRequest ask) => ('ask', ask.id);
  static Object _overlapId(Map<String, dynamic> o) => ('overlap', o['id']);

  /// Once it alerts this station it is a new row, among its own.
  static Object _elsewhereId(AreaView a) => ('elsewhere', a.id);

  String _areas(int n) =>
      n == 1 ? t('1 incident') : t('{n} incidents', {'n': n});

  List<Widget> _decideList() {
    final areas = _feed.toDecide;
    return [
      if (_feed.alarmAsks.isNotEmpty)
        GlideRow(
          id: _askId(_feed.alarmAsks.first),
          child: _alarmAlert(_feed.alarmAsks),
        ),
      for (final o in _feed.overlaps.take(1))
        GlideRow(id: _overlapId(o), child: _overlapAlert(o)),
      if (areas.isEmpty)
        // Figma COO-01 Empty.
        EmptyState(
          card: true,
          title: t('Nothing waiting right now'),
          body: t('New incidents for your agency appear here.'),
        )
      else ...[
        GlideRow(
          id: 'waiting',
          child: SectionHeader(t('Waiting on you'), meta: _areas(areas.length)),
        ),
        for (final (i, a) in areas.indexed)
          _card(
            a,
            action: t('Decide'),
            onTap: () => _decide(a),
            // The newest is the one to look at first.
            emphasis: i == 0 ? AreaEmphasis.attention : AreaEmphasis.normal,
            facts: true,
          ),
      ],
      ..._elsewhereList([
        for (final a in _feed.elsewhere)
          if (a.toDecide) a,
      ]),
      GlideRow(
        id: 'rule',
        child: InlineAlert(
          body: _powers.rejects
              ? t('Only Fire Volunteer and BFP coordinators can reject.')
              // 06 · C01P: a PNP Coordinator's queue.
              : t(
                  'These incidents asked for {_askedWord}. Only Fire Volunteer '
                  'and BFP coordinators can reject.',
                  {'_askedWord': _askedWord},
                ),
        ),
      ),
    ];
  }

  /// Fires of other cities: no sound was made for them, and this coordinator
  /// may look and go all the same.
  List<Widget> _elsewhereList(List<AreaView> areas) => [
    if (areas.isNotEmpty) ...[
      GlideRow(
        id: 'elsewhere',
        child: ElsewhereHeader(meta: _areas(areas.length)),
      ),
      for (final a in areas)
        _card(
          a,
          id: _elsewhereId(a),
          action: t('Open'),
          onTap: () => a.live ? widget.shell.showLive(a.id) : _decide(a),
          facts: a.toDecide,
          note: a.live
              ? _groundNote(a)
              : a.active
              ? _acceptedNote(a)
              : null,
        ),
    ],
  ];

  /// BFP: the alarm requests waiting on it, newest named, red because a fire
  /// is getting bigger.
  Widget _alarmAlert(List<AlarmRequest> asks) {
    final first = asks.first;
    final asked = first.askedAt;
    final who = [
      first.askedBy,
      ?first.organisation,
      if (asked != null) agoText(asked),
    ].join(' · ');
    return InlineAlert(
      tone: AlertTone.danger,
      title: asks.length == 1
          ? t('{areaName} asks for {alarmWord}', {
              'areaName': first.areaName,
              'alarmWord': alarmWord(first.level),
            })
          : t('{count} alarm escalations waiting', {'count': asks.length}),
      body: asks.length == 1
          ? t('{who}. Only BFP sets the alarm level.', {'who': who})
          : t('Newest: {areaName} asks for {alarmWord} · {who}.', {
              'areaName': first.areaName,
              'alarmWord': alarmWord(first.level),
              'who': who,
            }),
      action: asks.length == 1 ? t('Answer') : t('Answer them'),
      onAction: () => _answerAlarm(first),
    );
  }

  Widget _overlapAlert(Map<String, dynamic> o) {
    final a = _designation(o['area_a_designation']);
    final b = _designation(o['area_b_designation']);
    final metres = (o['distance_m'] as num?)?.round();
    return InlineAlert(
      tone: AlertTone.warning,
      title: t('{a} and {b} overlap', {'a': a, 'b': b}),
      body: t('{value}. Merge them or keep them separate.', {
        'value': metres == null
            ? t('They are close')
            : t('They are {metres} m apart', {'metres': metres}),
      }),
      action: t('Review'),
      onAction: () => _review(o),
    );
  }

  List<Widget> _activeList() {
    final ground = [
      for (final a in _feed.active)
        if (a.live) a,
    ];
    final nobody = [
      for (final a in _feed.active)
        if (!a.live) a,
    ];
    return [
      if (ground.isEmpty && nobody.isEmpty)
        EmptyState(
          card: true,
          title: t('Nothing under way'),
          body: t('Accepted incidents show here until the fire is out.'),
        ),
      if (ground.isNotEmpty) ...[
        GlideRow(
          id: 'ground',
          child: SectionHeader(t('On the ground'), meta: _areas(ground.length)),
        ),
        for (final a in ground)
          _card(
            a,
            action: t('Open'),
            onTap: () => widget.shell.showLive(a.id),
            emphasis: AreaEmphasis.live,
            note: _groundNote(a),
          ),
      ],
      if (nobody.isNotEmpty) ...[
        GlideRow(
          id: 'nobody',
          child: SectionHeader(
            t('Accepted, nobody going yet'),
            meta: _areas(nobody.length),
          ),
        ),
        for (final a in nobody)
          _card(
            a,
            action: t('Open'),
            onTap: () => _decide(a),
            emphasis: AreaEmphasis.attention,
            note: _acceptedNote(a),
          ),
      ],
      ..._elsewhereList([
        for (final a in _feed.elsewhere)
          if (a.active) a,
      ]),
      GlideRow(
        id: 'rule',
        child: InlineAlert(body: t('Only staff see who accepted.')),
      ),
    ];
  }

  String? _acceptedNote(AreaView a) {
    final at = a.at('verified_at');
    final who = andList([for (final g in a.accepted) agencyWord(g)]);
    if (at == null && who.isEmpty) return null;
    return [
      if (at != null) t('Accepted {clockText}', {'clockText': clockText(at)}),
      if (who.isNotEmpty) who,
    ].join(' · ');
  }

  String? _groundNote(AreaView a) {
    final arrived = a.at('arrived_at');
    if (a.status == 'arrived' && arrived != null) {
      final who = andList([for (final g in a.accepted) agencyWord(g)]);
      return t('Arrived {clockText}{value}', {
        'clockText': clockText(arrived),
        'value': who.isEmpty ? '' : ' · $who',
      });
    }
    final going = a.respondingCount;
    final accepted = _acceptedNote(a);
    final units = going == 1
        ? t('1 responding')
        : t('{going} responding', {'going': going});
    return [?accepted, if (going > 0) units].join(' · ');
  }

  List<Widget> _fileList() {
    final owed = _feed.owed;
    return [
      if (owed.isEmpty)
        EmptyState(
          card: true,
          title: t('Nothing to file'),
          body: t('Reports your team still has to file show here.'),
        )
      else ...[
        SectionHeader(t('Reports to file'), meta: _areas(owed.length)),
        for (final a in owed)
          _card(
            a,
            action: t('File report'),
            onTap: () => _file(a),
            emphasis: _waitingLong(a)
                ? AreaEmphasis.attention
                : AreaEmphasis.normal,
            note: _fileNote(a),
          ),
      ],
      InlineAlert(
        body: t(
          'An incident closes once its CIAR is written from every team’s '
          'report. The form has no draft.',
        ),
      ),
    ];
  }

  bool _waitingLong(AreaView a) {
    final out = a.at('resolved_at');
    return out != null && DateTime.now().difference(out).inHours >= 12;
  }

  String? _fileNote(AreaView a) {
    final out = a.at('resolved_at');
    if (out == null) return null;
    final hours = DateTime.now().difference(out).inHours;
    return t('Fire out {whenText} · {value}', {
      'whenText': whenText(out),
      'value': hours >= 1
          ? t('waiting {hours} h', {'hours': hours})
          : t('ready to file'),
    });
  }

  Widget _card(
    AreaView a, {
    required String action,
    required VoidCallback onTap,
    Object? id,
    AreaEmphasis emphasis = AreaEmphasis.normal,
    bool facts = false,
    String? note,
  }) {
    final reported = a.reportedAt;
    return GlideRow(
      id: id ?? a.id,
      child: AreaPlace(
        area: a,
        builder: (context, place) => AreaCard(
          status: a.status,
          alarm: a.alarm,
          city: a.elsewhere ? a.inCity : null,
          cautions: Cautions(a, padding: const EdgeInsets.only(top: 6)),
          agency: _feed.agency ?? 'fire_volunteer',
          title: t('Fire report'),
          place: cardPlace(a, place),
          facts: facts
              ? [
                  (t('Reports'), '${a.reports}'),
                  (t('Confidence'), a.confidence),
                  (t('Reported'), reported == null ? '—' : agoText(reported)),
                ]
              : const [],
          note: note,
          action: action,
          onTap: onTap,
          emphasis: emphasis,
        ),
      ),
    );
  }
}

/// The fire's name (v1.12.53; it was "Area 1.2").
String _designation(Object? d) => fireNameOr(d as String?, t('Incident'));
