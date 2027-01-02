import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../alerts/fire_on_screen.dart';
import '../api/api_cache.dart';
import '../api/api_client.dart';
import '../api/last_answer.dart';
import '../api/report_queue.dart';
import '../models/active_report.dart';
import '../models/report_reach.dart';
import '../models/resident_status.dart';
import '../theme.dart';
import '../tutorial/lit_lessons.dart';
import '../tutorial/practice.dart';
import '../widgets/app_nav_bar.dart';
import '../widgets/call_911.dart';
import '../widgets/design.dart';
import '../widgets/no_connection.dart';
import '../widgets/saved_report_note.dart';
import '../widgets/still_burning.dart';
import 'live_update_screen.dart';
import '../widgets/app_icons.dart';
import '../i18n/fire_names.dart';
import '../i18n/i18n.dart';
import '../models/alarm_status.dart';
import '../widgets/alarm_status_banner.dart';
import '../widgets/rate_replit.dart';
import '../widgets/toast.dart';

/// "09 Submitting" from the REPLIT-OVERHAUL Figma — "Getting you help" — and
/// the screen a resident stays on until the fire is out.
///
/// The frame is drawn mid-upload and stops at a coordinator's confirmation.
/// Here it carries on: once someone has reported an emergency, their report is
/// what the app is for, so this screen follows it the whole way —
///
///   1. received — the photo and fix are stored (the 201 itself);
///   2. matched — clustered into an area, joined or first;
///   3. notified — responders have it, and neighbours within 100 m were asked;
///      or no station could be reached, and it says to call 911 (v2.0.17);
///   4. accepted — a coordinator or agency accepted it and responders are on
///      the way, then on scene (v11: one Accept sends everyone);
///   5. fire out — and then it says so, plainly, and the report is done.
///
/// The percentage circle stays at every stage and on every phone; while
/// there is an alarm, its banner heads the page (Figma CIT-08B).
///
/// Leaving is allowed — the map is one Back away — but the report is not
/// lost: pressing SOS again, or reopening the app, comes back here
/// ([ActiveReportStore]). It lets go when the resident presses Done, and until
/// then it is the only report they can have: the dial does not start a second
/// one, and the server refuses it.
class ReportStatusScreen extends StatefulWidget {
  const ReportStatusScreen({
    super.key,
    required this.designation,
    required this.lat,
    required this.lng,
    required this.submittedAt,
    this.message,
    this.areaId,
    this.reportId,
    this.selectedAgencies = const [],
    this.status,
    this.api,
    this.practice = false,
    this.justSent = false,
  });

  /// The screen for a report in progress.
  ReportStatusScreen.of(
    ActiveReport report, {
    Key? key,
    String? status,
    ApiClient? api,
    bool justSent = false,
  }) : this(
         key: key,
         designation: report.designation,
         lat: report.lat,
         lng: report.lng,
         submittedAt: report.submittedAt,
         message: report.message,
         areaId: report.areaId,
         reportId: report.reportId,
         selectedAgencies: report.agencies,
         status: status,
         api: api,
         justSent: justSent,
       );

  final String designation;
  final double lat;
  final double lng;
  final DateTime submittedAt;
  final String? message;
  final String? areaId;
  final String? reportId;
  final List<String> selectedAgencies;

  /// The area's status when it opens, when the caller already knows it —
  /// Track It Live handing over at fire out — so the finished screen shows at
  /// once instead of after its first read.
  final String? status;
  final ApiClient? api;

  /// The LIT tutorial's practice report: nothing was sent, so nothing is
  /// read or followed. Its stages play by themselves, a few seconds apart,
  /// and nothing on it leads anywhere real.
  final bool practice;

  /// Straight from "Send report": the circle fills from nothing and the first
  /// steps tick themselves off, one after the other (v2.0.9).
  final bool justSent;

  static int _showing = 0;

  /// A status heard elsewhere (Track It Live) for the screen on the stack.
  static final ValueNotifier<String?> _heard = ValueNotifier(null);

  /// True while this screen is on the stack, so nothing opens a second one.
  static bool get isShowing => _showing > 0;

  static const String routeName = '/report-in-progress';

  /// The route for a report in progress, named so it can be found again.
  static MaterialPageRoute<void> route(
    ActiveReport report, {
    String? status,
    ApiClient? api,
    bool justSent = false,
  }) => MaterialPageRoute(
    settings: const RouteSettings(name: routeName),
    builder: (_) => ReportStatusScreen.of(
      report,
      status: status,
      api: api,
      justSent: justSent,
    ),
  );

  /// "Getting you help" for the LIT tutorial's practice report.
  static MaterialPageRoute<void> practiceRoute({
    required double lat,
    required double lng,
  }) => MaterialPageRoute(
    builder: (_) => ReportStatusScreen(
      designation: t('Near you (practice)'),
      lat: lat,
      lng: lng,
      submittedAt: DateTime.now(),
      practice: true,
      justSent: true,
    ),
  );

  /// The report is over — the fire is out, there was none, or it was not
  /// confirmed — while
  /// the resident is on another screen (Track It Live). Take them to this one
  /// next, which says so and has Done, instead of leaving them to back out to
  /// find it: back down to it if it is on the stack, or in place of the
  /// screen they are on.
  static void showFinished(
    BuildContext context,
    ActiveReport report,
    String status, {
    ApiClient? api,
  }) {
    final nav = Navigator.of(context);
    if (isShowing) {
      _heard
        ..value = null
        ..value = status;
      nav.popUntil(ModalRoute.withName(routeName));
      return;
    }
    nav.pushReplacement(route(report, status: status, api: api));
  }

  /// Bring the resident back to their report: to the front if it is already
  /// open underneath something else, otherwise opened fresh.
  static Future<void> open(BuildContext context, ActiveReport report) async {
    final nav = Navigator.of(context);
    if (isShowing) {
      nav.popUntil(ModalRoute.withName(routeName));
      return;
    }
    await nav.push(route(report));
  }

  /// One report at a time: a resident who already has one out is taken to
  /// it instead of starting another — or, while it still waits on the phone
  /// for a signal, to the map, which shows it. True when they were sent on.
  static bool redirectIfReporting(BuildContext context) {
    final messenger = ScaffoldMessenger.of(context);
    final report = ActiveReportStore.mine;
    if (report != null) {
      showOverMap(context, report);
      messenger.toast(
        t('You have a report open until the fire is out.'),
        ToastTone.info,
      );
      return true;
    }
    final saved = ReportQueue.instance.pending.value;
    if (saved.isNotEmpty) {
      // One from long ago must not stand in the way of a new fire.
      if (saved.every((r) => r.mayBeOver)) {
        unawaited(StillBurning.ask(context, saved.first));
        return true;
      }
      AppNavBar.switchTo(context, AppTab.map);
      messenger.toast(savedReportText(), ToastTone.info);
      return true;
    }
    return false;
  }

  /// The report with only the map under it, so Back is the map — never the
  /// SOS dial or the form it was sent from.
  static void showOverMap(
    BuildContext context,
    ActiveReport report, {
    bool justSent = false,
  }) {
    final nav = Navigator.of(context);
    AppNavBar.switchTo(context, AppTab.map);
    nav.push(route(report, justSent: justSent));
  }

  /// The percentage circle, for tests.
  static const Key ringKey = ValueKey('status-ring');

  @override
  State<ReportStatusScreen> createState() => _ReportStatusScreenState();
}

enum _Step { done, now, later, stopped }

/// How the five steps are drawn, from roomy to tight. The first that
/// leaves the circle its room is shown (v1.12.61; answered "Only if
/// needed"): as designed; the finished ones folded to a line; all five
/// close together, where only the current one keeps its second line.
enum _Fit { roomy, folded, tight }

class _ReportStatusScreenState extends State<ReportStatusScreen>
    with WidgetsBindingObserver, ShowsFire {
  late final ApiClient _api = widget.api ?? ApiClient();
  late String? _areaId = widget.areaId;
  Timer? _poll;

  /// The area as last read; null until it answers (or with no area id).
  Map<String, dynamic>? _area;
  final LastAnswer _answers = LastAnswer();

  /// The stations were still being rung as the page opened: that step ticks
  /// itself off when it is done, not with the two before it.
  late final bool _openedRinging;

  /// Until the two before it have: one that is done sooner waits for its turn.
  Timer? _ticking;

  @override
  void initState() {
    super.initState();
    if (widget.practice) {
      _openedRinging = false;
      _playPractice();
      return;
    }
    ReportStatusScreen._showing++;
    WidgetsBinding.instance.addObserver(this);
    ReportStatusScreen._heard.addListener(_onHeard);
    final known = widget.status;
    // The area as this session last read it (ApiCache, v1.12.42), with the
    // stage this screen was opened at, if it was given one.
    final id = _areaId;
    final cached = id == null
        ? null
        : ApiCache.instance.peek<Map<String, dynamic>>(ApiCache.area(id));
    if (cached != null) {
      _area = {...cached, 'status': ?known};
    } else if (known != null) {
      _area = {'status': known};
    }
    _openedRinging = _reach == ReportReach.ringing;
    if (widget.justSent) {
      _ticking = Timer(const Duration(milliseconds: 500), () {});
    }
    if (_areaId != null && !_over) {
      _load();
      _poll = Timer.periodic(const Duration(seconds: 5), (_) => _load());
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _ticking?.cancel();
    if (!widget.practice) {
      ReportStatusScreen._showing--;
      WidgetsBinding.instance.removeObserver(this);
      ReportStatusScreen._heard.removeListener(_onHeard);
    }
    super.dispose();
  }

  /// The practice report's stages, one every [_practiceBeat] (12 November
  /// 2026, answered: "play the stages"): waiting to be accepted, on the
  /// way, on scene, fire out.
  static const List<String> _practiceStages = [
    'reported',
    'en_route',
    'arrived',
    'fire_out',
  ];
  static const Duration _practiceBeat = Duration(seconds: 3);

  void _playPractice() {
    var at = 0;
    _area = {
      'status': _practiceStages[at],
      'report_count': 1,
      'designation': widget.designation,
    };
    _poll = Timer.periodic(_practiceBeat, (timer) {
      if (!mounted) return;
      at++;
      setState(() => _area = {...?_area, 'status': _practiceStages[at]});
      if (at == _practiceStages.length - 1) timer.cancel();
    });
    Practice.tell(PracticeEvent.statusOpened);
  }

  @override
  String? get fireShown => widget.practice ? null : _areaId;

  /// The title and the rail say where the report is.
  @override
  bool onFireNews(FireNews news) {
    unawaited(_load());
    return true;
  }

  /// Track It Live saw the report finish: show it now, not on the next read.
  void _onHeard() {
    final status = ReportStatusScreen._heard.value;
    if (status == null || !mounted) return;
    setState(() => _area = {...?_area, 'status': status});
    if (_over) _poll?.cancel();
  }

  // Back from the background: read it now rather than on the next tick, so
  // the first thing a returning resident sees is where their report is.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_over) _load();
  }

  Future<void> _load() async {
    final id = _areaId;
    if (id == null) return;
    try {
      final area = await _api.getArea(id);
      if (!mounted) return;
      _answers.came();
      setState(() => _area = area);
      if ('${area['status']}' == 'merged') {
        await _followMerge();
        return;
      }
      if (_over) _poll?.cancel();
    } catch (_) {
      // Keep the last reading, and say from when it is; the next tick tries
      // again.
      if (mounted) setState(_answers.missed);
    }
  }

  /// The area was folded into a neighbouring one. The report went with it, and
  /// the server says where: `/reports/mine` names each report's live area.
  Future<void> _followMerge() async {
    final reportId = widget.reportId;
    if (reportId == null) return;
    try {
      final mine = await _api.getMyReports();
      for (final raw in mine) {
        final r = raw as Map<String, dynamic>;
        if (r['id'] != reportId) continue;
        final next = r['area_id'] as String?;
        if (next == null || next == _areaId) return;
        _areaId = next;
        final active = ActiveReportStore.mine;
        if (active != null && active.reportId == reportId) {
          await ActiveReportStore.start(
            active.movedTo(
              areaId: next,
              designation: r['area_designation'] as String?,
            ),
          );
        }
        await _load();
        return;
      }
    } catch (_) {
      // Stay on the last area; the next tick tries again.
    }
  }

  /// Where the report is, as a resident would say it.
  String get _stage => residentStatus(
    _area?['status'] as String?,
    declinedAt: _area?['declined_at'],
  );

  bool get _fireOut => _stage == 'fire_out';

  /// A unit went, checked the place and found no fire (v1.12.71; words of its
  /// own here since v2.0.3).
  bool get _noFire => _stage == 'declined';

  bool get _refused => _stage == 'rejected';

  /// Nothing more is coming: out, no fire found, or not confirmed.
  bool get _over => _fireOut || _noFire || _refused;

  bool get _accepted =>
      _noFire ||
      const {'verified', 'en_route', 'arrived', 'fire_out'}.contains(_stage);

  /// A crew has left for it. An accepted report nobody has left for yet is
  /// only being checked, and says so: no one may wait for a truck that was
  /// never sent (v2.0.15).
  bool get _onTheWay => _stage == 'en_route';

  bool get _onScene =>
      _noFire || const {'arrived', 'fire_out'}.contains(_stage);

  /// How far the alarm got; null once somebody answered it, and where it
  /// can't be known.
  ReportReach? get _reach =>
      widget.practice || _areaId == null || _stage != 'reported'
      ? null
      : reportReach(_area, sentAt: widget.submittedAt);

  int? get _reports => (_area?['report_count'] as num?)?.toInt();

  void _follow() {
    final id = _areaId;
    if (id == null) return;
    // Everything asked for so far — at the SOS and on earlier visits to Live
    // tracking — so none of it is offered again.
    final active = ActiveReportStore.mine;
    final asked = active != null && active.reportId == widget.reportId
        ? active.agencies
        : widget.selectedAgencies;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LiveUpdateScreen(
          areaId: id,
          lat: widget.lat,
          lng: widget.lng,
          alreadySelected: asked,
        ),
      ),
    );
  }

  /// The report is finished with: stop following it, ask for a review now and
  /// then, and go to the map.
  Future<void> _done() async {
    final active = ActiveReportStore.mine;
    if (active == null ||
        active.reportId == widget.reportId ||
        active.areaId == _areaId) {
      await ActiveReportStore.finish();
    }
    if (mounted) await RateRepLiT.ask(context);
    if (!mounted) return;
    AppNavBar.switchTo(context, AppTab.map);
  }

  /// A different emergency while this one is live: not a second report,
  /// which the server refuses, but a call.
  void _callHotline() => AppNavBar.switchTo(context, AppTab.hotlines);

  @override
  Widget build(BuildContext context) => PracticeBack(child: _page(context));

  Widget _page(BuildContext context) {
    final designation =
        (_area?['designation'] as String?) ?? widget.designation;
    final reports = _reports;
    final matchLine = reports == null
        ? t('Grouped with reports within 50 m')
        : reports > 1
        ? t('Within 50 m of an active incident')
        : t('A new incident — the first report here');
    final reach = _reach;
    final ringing = reach == ReportReach.ringing;
    final noAnswer = reach == ReportReach.noAnswer;
    final nobody = reach == ReportReach.nobody;
    final call = reach?.call911 ?? false;
    final lost = _over ? null : _answers.lostSince;

    final (String phase, double fraction) = switch (_stage) {
      _ when nobody => (t('No answer'), 0.4),
      _ when noAnswer => (t('No answer'), 0.6),
      'fire_out' => (t('Fire out'), 1.0),
      'rejected' || 'declined' => (t('Closed'), 1.0),
      'arrived' => (t('On scene'), 0.9),
      'en_route' => (t('On the way'), 0.8),
      'verified' => (t('Acknowledged'), 0.7),
      _ => (t('Confirming'), 0.6),
    };

    final alarm = AlarmStatus.of(_area);
    // While there is one, the alarm is the title. At fire out the title
    // says it already.
    final alarmIsTitle = !_over && alarm.known;

    final (String eyebrow, Color eyebrowTone) = widget.practice
        ? (t('Practice report'), context.pal.warn)
        : _fireOut
        ? (t('Report done'), context.pal.ok)
        : _over
        ? (t('Report closed'), context.pal.muted)
        : (t('Report sent'), context.pal.accentInk);

    final heading = _fireOut
        ? t('FIRE OUT')
        : _noFire
        ? t('No emergency found').toUpperCase()
        : _refused
        ? t('NOT CONFIRMED')
        : nobody
        ? t('CALL 911 NOW')
        : noAnswer
        ? t('NO ANSWER YET')
        : t('GETTING YOU HELP');

    final lead = widget.practice
        ? _fireOut
              ? t('Practice done. A real report ends when the fire is out.')
              : t(
                  'A practice: nothing was sent. A real report moves like '
                  'this.',
                )
        : _fireOut
        ? t('Responders put the fire out. Thank you for reporting.')
        : _noFire
        ? t('Responders found no fire. Still see one? Report it again.')
        : _refused
        ? t(
            'A coordinator could not confirm it. Still happening? Report '
            'again or call a hotline.',
          )
        : nobody
        ? t('RepLiT could not reach a fire station.')
        : noAnswer
        ? t('No fire station has answered your report. Call 911 too.')
        : t('This screen follows your report until the fire is out.');

    final steps = <_StepInfo>[
      (
        state: _Step.done,
        title: t('Report received'),
        line: widget.practice
            ? t('Nothing was sent or stored')
            : t('Photo and GPS stored'),
      ),
      (
        state: _Step.done,
        title: reports == 1
            ? t('New incident: {name}', {'name': fireName(designation)})
            : t('Matched to {fire}', {'fire': fireAt(designation)}),
        line: matchLine,
      ),
      (
        state: ringing
            ? _Step.now
            : nobody
            ? _Step.stopped
            : _Step.done,
        title: ringing
            ? t('Notifying responders')
            : nobody
            ? t('No station could be reached')
            : t('Responders notified'),
        line: widget.practice
            ? t('In a real report, neighbours within 100 m are alerted too')
            : ringing
            ? t('The fire stations are being alerted')
            : nobody
            ? t('Call 911 now')
            : t('Neighbours within 100 m were alerted too'),
      ),
      (
        state: _refused
            ? _Step.stopped
            : _accepted
            ? _Step.done
            : ringing || nobody
            ? _Step.later
            : _Step.now,
        title: _refused
            ? t('Not confirmed')
            : _accepted
            ? t('Accepted')
            : t('Waiting to be accepted'),
        line: ringing
            ? t('Once a station has it')
            : nobody
            ? t('A station sees it once it opens RepLiT')
            : noAnswer
            ? t('Call 911 too')
            : _refused
            ? t('Closed by a coordinator')
            : _onScene
            ? t('Responders reached the scene')
            : _onTheWay
            ? t('Responders are on the way')
            : _accepted
            ? t('A responding organization is checking it')
            : _areaId == null && !widget.practice
            ? t('Open it from Your reports to follow it')
            : t('Now'),
      ),
      if (!_refused && !call)
        (
          state: _over
              ? _Step.done
              : _onScene
              ? _Step.now
              : _Step.later,
          title: _noFire ? t('No fire found') : t('Fire out'),
          line: _over
              ? t('Your report is done')
              : _onScene
              ? t('Responders are working on it')
              : t('Once responders are on scene'),
        ),
    ];

    return Scaffold(
      backgroundColor: context.pal.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            // 12 Nov 2026: the page fits the screen, with no scrolling. Its
            // spacing eases from a short phone to a tall one, and the ring
            // takes the room that is left. 23 Nov 2026 ("don't remove that
            // circle with percentage"): the steps tighten to leave the ring
            // its room, so it never leaves. Dec 2026, Figma CIT-08 and
            // CIT-08B: the alarm banner under the eyebrow, a 120 ring, and
            // the steps as plain rows.
            final roomy = FitPage.roominess(context, box.maxHeight);
            double ease(double short, double tall) =>
                short + (tall - short) * roomy;
            // On the shortest pages, and at a large type, the margins give
            // way too. A tall phone's stay as designed.
            final snug = (1 - roomy * 4).clamp(0.0, 1.0);
            return FitPage(
              padding: EdgeInsets.fromLTRB(
                24,
                ease(16, 46) - 6 * snug,
                24,
                ease(4, 8) - 4 * snug,
              ),
              gap: ease(12, 16),
              flexMin: _ringLeast,
              flexMax: _ringMost,
              flexFloor: _ringFloor,
              top: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Eyebrow(
                    alarmIsTitle ? '$eyebrow · $heading' : eyebrow,
                    color: eyebrowTone,
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: ease(8, 12)),
                  if (alarmIsTitle)
                    // On a short page, the word and what it means: the
                    // circle keeps its room.
                    AlarmStatusBanner(
                      alarm,
                      showDetail: false,
                      compact: snug > 0,
                      spacing: 0,
                    )
                  else ...[
                    Text(
                      heading,
                      textAlign: TextAlign.center,
                      style: context.type.heading1,
                    ),
                    SizedBox(height: ease(8, 10)),
                    Center(
                      child: SizedBox(
                        width: 290,
                        child: Text(
                          lead,
                          textAlign: TextAlign.center,
                          style: context.type.body.copyWith(
                            color: context.pal.muted,
                          ),
                        ),
                      ),
                    ),
                  ],
                  SizedBox(height: alarmIsTitle ? ease(14, 26) : 16 - 8 * snug),
                  if (lost != null)
                    NoConnection(
                      lost,
                      padding: EdgeInsets.only(bottom: 16 - 8 * snug),
                    ),
                ],
              ),
              flex: _ringSlot(fraction, phase),
              bottom: PracticeTarget(
                id: LitTargets.updates,
                child: FirstThatFits(
                  children: [
                    for (final fit in _Fit.values) _stepList(fit, steps, roomy),
                  ],
                ),
              ),
              // Nothing to follow or call from a practice.
              footer: widget.practice
                  ? const SizedBox.shrink()
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_over)
                          AppButton(t('Done'), run: true, onPressed: _done)
                        else ...[
                          if (call)
                            AppButton(
                              t('Call 911'),
                              icon: AppIcons.call,
                              run: true,
                              onPressed: () => unawaited(call911(context)),
                            )
                          else if (_areaId != null)
                            AppButton(
                              t('Track it live'),
                              run: true,
                              onPressed: _follow,
                            ),
                          TextButton(
                            onPressed: _callHotline,
                            style: TextButton.styleFrom(
                              foregroundColor: context.pal.label,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            child: Text(
                              call
                                  ? t('All hotlines')
                                  : t('Something else? Call a hotline'),
                              style: context.type.label.copyWith(
                                color: context.pal.label,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
            );
          },
        ),
      ),
    );
  }

  /// The steps as [fit] draws them (Figma Progress step): plain rows, a
  /// marker and two lines, 8 apart on a tall phone.
  Widget _stepList(_Fit fit, List<_StepInfo> steps, double roomy) {
    // The last step reached: its line is where the report is now.
    final reach = _reach;
    final current = _onScene
        ? 4
        : reach == ReportReach.ringing || reach == ReportReach.nobody
        ? 2
        : 3;
    final waits = !_openedRinging || (_ticking?.isActive ?? false);
    final gap = switch (fit) {
      _Fit.roomy => 4 + 4 * roomy,
      _Fit.folded => 2.0,
      _Fit.tight => 0.0,
    };
    final double pad = switch (fit) {
      _Fit.roomy => 7 + 3 * roomy,
      _Fit.folded => 6,
      _Fit.tight => 3,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, step) in steps.indexed) ...[
          if (i > 0) SizedBox(height: gap),
          _StepRow(
            state: step.state,
            title: step.title,
            line: switch (fit) {
              _Fit.roomy => step.line,
              _Fit.folded when i == current || step.state == _Step.later =>
                step.line,
              _Fit.tight when i == current => step.line,
              _ => null,
            },
            pad: pad,
            // Those that are done as the page opens; a later one when it is
            // reached.
            tickAt: widget.justSent && i < (waits ? 3 : 2) ? i : null,
          ),
        ],
      ],
    );
  }

  /// The ring's room on the page, under the space below the title: at most
  /// Figma's 120 ring with 24 below it, and an 80 ring with 14 below for as
  /// long as the steps can tighten to leave it that. Then down to a 56 ring
  /// with 8 below, and never less.
  static const double _ringMost = 120 + 24;
  static const double _ringLeast = 80 + 14;
  static const double _ringFloor = 56 + 8;

  /// The ring in the room the page leaves it: the more room, the bigger the
  /// ring and the more air under it.
  Widget _ringSlot(double fraction, String phase) => LayoutBuilder(
    builder: (context, box) {
      final room = box.maxHeight;
      final grown = ((room - _ringLeast) / (_ringMost - _ringLeast)).clamp(
        0.0,
        1.0,
      );
      final squeezed = ((_ringLeast - room) / (_ringLeast - _ringFloor)).clamp(
        0.0,
        1.0,
      );
      final below = 14 + 10 * grown - 6 * squeezed;
      return Padding(
        padding: EdgeInsets.only(bottom: below),
        child: Center(
          child: _ring(fraction, phase, math.min(120, room - below)),
        ),
      );
    },
  );

  /// The ring, [size] across (120 in Figma's CIT-08): how far the report
  /// has come, and the stage it is at, named under the figure when the ring
  /// is big enough to hold it (the steps name it too).
  ///
  /// It fills and counts up to a new stage rather than jumping there.
  Widget _ring(double fraction, String phase, double size) =>
      TweenAnimationBuilder<double>(
        tween: Tween(begin: widget.justSent ? 0 : fraction, end: fraction),
        duration: Motion.of(context).reduced ? Duration.zero : _filling,
        curve: Motion.standard,
        builder: (context, shown, _) => _ringAt(shown, fraction, phase, size),
      );

  static const Duration _filling = Duration(milliseconds: 1100);

  Widget _ringAt(double shown, double fraction, String phase, double size) {
    final pal = context.pal;
    // Figma draws the arc coral in both themes, on a faint track.
    final tone = _fireOut
        ? pal.statusMark(pal.ok)
        : _refused
        ? pal.muted
        : AppColors.gradientStart;
    final k = size / 120;
    return Semantics(
      label: t('{pct} percent. {phase}.', {
        'pct': (fraction * 100).round(),
        'phase': phase,
      }),
      excludeSemantics: true,
      child: SizedBox(
        key: ReportStatusScreen.ringKey,
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(
            fraction: shown,
            stroke: 3.75 * k,
            track: pal.isLight
                ? const Color(0x0F17140F)
                : const Color(0x2D484847),
            tone: tone,
          ),
          child: Center(
            child: SizedBox(
              width: size * 0.62,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_fireOut)
                      _Pop(
                        from: widget.status == null,
                        child: AppIcon(
                          AppIcons.check,
                          size: 30 * k,
                          color: tone,
                        ),
                      )
                    else
                      Text(
                        '${(shown * 100).round()}%',
                        style: context.type.numeralXl.copyWith(
                          fontSize: 25.5 * k,
                          letterSpacing: -1.2 * k,
                        ),
                      ),
                    if (size >= 100) ...[
                      SizedBox(height: 3 * k),
                      Text(
                        phase.toUpperCase(),
                        style: context.type.eyebrow.copyWith(
                          fontSize: 7.5 * k,
                          height: 9 / 7.5,
                          letterSpacing: 0.75 * k,
                          color: _fireOut ? tone : pal.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Figma's progress ring: a faint track and the arc from the top, round at
/// both ends, 108 across in its box of 120.
class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.fraction,
    required this.stroke,
    required this.track,
    required this.tone,
  });

  final double fraction;
  final double stroke;
  final Color track;
  final Color tone;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2 * 0.9 - stroke / 2;
    final c = size.center(Offset.zero);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(c, r, paint..color = track);
    if (fraction <= 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2,
      2 * math.pi * fraction.clamp(0.0, 1.0),
      false,
      paint..color = tone,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fraction != fraction ||
      old.stroke != stroke ||
      old.track != track ||
      old.tone != tone;
}

/// Its child, popped up from nothing when it is new ([from]).
class _Pop extends StatelessWidget {
  const _Pop({required this.child, this.from = true, this.after = 0});

  final Widget child;
  final bool from;

  /// How far into [_whole] it waits its turn, 0 to 1.
  final double after;

  static const Duration _whole = Duration(milliseconds: 1100);

  @override
  Widget build(BuildContext context) {
    final whole = Motion.of(context).reduced || !from
        ? Duration.zero
        : after == 0
        ? const Duration(milliseconds: 380)
        : _whole;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: whole,
      curve: after == 0
          ? Curves.easeOutBack
          : Interval(
              after,
              math.min(1, after + 0.35),
              curve: Curves.easeOutBack,
            ),
      builder: (context, size, child) =>
          Transform.scale(scale: size, child: child),
      child: child,
    );
  }
}

/// One step as the screen reads it.
typedef _StepInfo = ({_Step state, String title, String line});

/// One step (Figma Progress step): a 24 marker (a green tick when done, a
/// spinner while it is the open one, an empty ring until it is reached, a
/// red cross where it stopped), then the step, and what it amounts to unless
/// it is folded.
class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.state,
    required this.title,
    required this.line,
    this.pad = 10,
    this.tickAt,
  });

  final _Step state;
  final String title;

  /// Null folds the step to its title.
  final String? line;

  /// Above and below the row: 10 on a tall phone, as in the frame.
  final double pad;

  /// Its place among the steps that tick themselves off as the page opens;
  /// null for one that is done already.
  final int? tickAt;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final later = state == _Step.later;
    final Widget marker = switch (state) {
      // As Figma's Progress step draws one that stopped.
      _Step.stopped => Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: pal.failedSolid,
          shape: BoxShape.circle,
        ),
        child: AppIcon(AppIcons.close, size: 16, color: pal.onBackground),
      ),
      _Step.done => Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: pal.successSolid,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: AppIcon(AppIcons.check, size: 16, color: pal.onBackground),
      ),
      _Step.now => const SizedBox(
        width: 24,
        height: 24,
        child: Center(child: Spinner()),
      ),
      _Step.later => Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: pal.lineStrong, width: 1.5),
        ),
      ),
    };
    return Padding(
      padding: EdgeInsets.symmetric(vertical: pad),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // A step reached while the page is open ticks itself off: its
          // check pops up where the spinner was.
          ExcludeSemantics(
            child: AnimatedSwitcher(
              duration: Motion.of(context).reduced
                  ? Duration.zero
                  : const Duration(milliseconds: 380),
              switchInCurve: Curves.easeOutBack,
              switchOutCurve: const Threshold(0.99),
              transitionBuilder: (child, shown) =>
                  ScaleTransition(scale: shown, child: child),
              child: KeyedSubtree(
                key: ValueKey(state),
                child: tickAt == null
                    ? marker
                    : _Pop(after: 0.12 + 0.2 * tickAt!, child: marker),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: context.type.listTitle.copyWith(
                    color: later ? pal.label : pal.onBackground,
                  ),
                ),
                if (line case final line?) ...[
                  const SizedBox(height: 2),
                  Text(line, style: context.type.bodySm),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
