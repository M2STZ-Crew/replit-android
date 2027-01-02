import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../alerts/fire_on_screen.dart';
import '../../api/api_client.dart';
import '../../api/live_refresh.dart';
import '../../location/place_names.dart';
import '../../models/area_view.dart';
import '../../models/coordinator_powers.dart';
import '../../theme.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/area_map_preview.dart';
import '../../widgets/cannot_go_sheet.dart';
import '../../widgets/coordinator_kit.dart';
import '../../widgets/design.dart';
import '../../widgets/hold_button.dart';
import '../directions_screen.dart';
import '../subadmin/incident_record_screen.dart';
import 'report_detail_screen.dart';
import '../../widgets/loading.dart';
import '../../widgets/no_connection.dart';
import '../../widgets/no_emoji.dart';
import '../../i18n/i18n.dart';
import '../../widgets/alarm_status_banner.dart';
import '../../widgets/toast.dart';

/// An Area and the decision on it (06 · C04): where it is, how sure the
/// system is and why, the summary, every report, and the one decision —
/// Accept (C05) or Reject (C06).
///
/// Once someone has accepted it the decision is whether to go: "I am going"
/// opens the same unit picker. Once someone is on the way, the live view
/// takes over ([onLive]). Pops true if anything changed.
class AreaDecisionScreen extends StatefulWidget {
  const AreaDecisionScreen({
    super.key,
    required this.areaId,
    required this.me,
    this.api,
    this.onLive,
  });

  final String areaId;
  final Map<String, dynamic> me;
  final ApiClient? api;

  /// Show the Area in LIVE. Null outside the coordinator shell.
  /// With [route], the road there opens over LIVE: this coordinator is going.
  final void Function(String areaId, {bool route})? onLive;

  @override
  State<AreaDecisionScreen> createState() => _AreaDecisionScreenState();
}

class _AreaDecisionScreenState extends State<AreaDecisionScreen>
    with ShowsFire {
  late final ApiClient _api = widget.api ?? ApiClient();
  late final LiveRefresh _live = LiveRefresh([
    incidentChannel(widget.areaId),
  ], _load);

  Timer? _poll;
  AreaView? _area;
  List<Map<String, dynamic>> _reports = const [];
  bool _responding = false;
  String? _summary;
  DateTime? _summaryAt;

  /// The server keeps the summary to the teams that responded.
  bool _summaryNotYours = false;
  String? _error;

  /// What is being sent: a rejection, or else accepting and going. The circle
  /// turns on that button; the other only waits (v2.0.11).
  bool? _rejecting;
  bool get _busy => _rejecting != null;
  bool _changed = false;

  String get _myId => widget.me['id'] as String? ?? '';
  CoordinatorPowers get _powers => CoordinatorPowers.of(widget.me);

  @override
  void initState() {
    super.initState();
    _load();
    _live.start();
    // As every other page of a fire: without the live line it is late, not
    // wrong (v2.0.17), and by seconds (v2.0.18). Someone may be on the way.
    _poll = Timer.periodic(const Duration(seconds: 6), (timer) {
      if (!_live.live || timer.tick % 3 == 0) _load();
    });
    // Opening the Area is seeing it: no more reminder pings for it.
    if (widget.me['role'] == 'sub_admin') {
      unawaited(_api.markIncidentSeen(widget.areaId));
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    unawaited(_live.dispose());
    super.dispose();
  }

  @override
  String get fireShown => widget.areaId;

  /// A fire code or a call for help is not on this page: a message says it,
  /// clear of the buttons.
  @override
  bool onFireNews(FireNews news) {
    unawaited(_load());
    return false;
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _api.getIncident(widget.areaId),
        _api.getIncidentReports(widget.areaId).catchError((_) => <dynamic>[]),
        _api.getDispatches(widget.areaId).catchError((_) => <dynamic>[]),
      ]);
      if (!mounted) return;
      final area = AreaView(results[0] as Map<String, dynamic>);
      final dispatches = (results[2] as List).whereType<Map<String, dynamic>>();
      setState(() {
        _area = area;
        _reports = (results[1] as List).cast<Map<String, dynamic>>();
        _responding = dispatches.any(
          (d) => d['responder_id'] == _myId && d['status'] == 'active',
        );
        _error = null;
      });
      // Summaries are written once the fire is out (v1.12.5).
      if (const {
        'fire_out',
        'post_incident_report',
        'closed',
      }.contains(area.status)) {
        _poll?.cancel();
        _loadSummary();
      }
    } catch (_) {
      if (mounted && _area == null) {
        setState(
          () => _error = t('Could not load this incident. Check your signal.'),
        );
      }
    }
  }

  Future<void> _loadSummary() async {
    try {
      final rows = await _api.getIncidentSummaries(widget.areaId);
      if (rows.isEmpty || !mounted) return;
      final newest = rows.first as Map<String, dynamic>;
      setState(() {
        _summary = newest['summary_text'] as String?;
        _summaryAt = parseTime(newest['generated_at']);
      });
    } on ApiException catch (e) {
      if (e.statusCode == 403 && mounted) {
        setState(() => _summaryNotYours = true);
      }
    } catch (_) {
      // Shown when it comes; the reports are the record.
    }
  }

  void _toast(String m, [ToastTone tone = ToastTone.error]) =>
      ScaffoldMessenger.of(context).toast(m, tone);

  // ----------------------------------------------------------- actions ---

  /// Accept (C05): verify it, and — "I am going too" — respond on a unit.
  Future<void> _accept({required bool alreadyAccepted}) async {
    final area = _area;
    if (area == null) return;
    final choice = await showFrameSheet<GoChoice>(
      context,
      builder: (_) => GoSheet(
        area: area,
        api: _api,
        alreadyAccepted: alreadyAccepted,
        canGo: _powers.responds,
        organisation: widget.me['organization_name'] as String?,
      ),
    );
    if (choice == null || !mounted) return;
    setState(() => _rejecting = false);
    var leaving = false;
    try {
      if (!alreadyAccepted) {
        await _api.verifyIncident(widget.areaId);
        _changed = true;
      }
      if (choice.going) {
        await _api.selfDispatch(widget.areaId, vehicleName: choice.unit);
        _changed = true;
        if (choice.unit != null) await GoSheet.remember(choice.unit!);
        if (!mounted) return;
        // COO-05 leads to COO-09. The road opening says it went through; a
        // message would sit over Start.
        if (widget.onLive == null) {
          _toast(
            t('You are responding. Your location is shared while you go.'),
            ToastTone.success,
          );
        }
        leaving = true;
        _goLive(route: true);
        return;
      }
      if (mounted) {
        _toast(t('Accepted.'), ToastTone.success);
      }
    } on ApiException catch (e) {
      if (mounted) _toast(e.message);
    } catch (_) {
      if (mounted) _toast(t('Could not accept. Check your connection.'));
    } finally {
      // While the page slides away its buttons stay busy, rather than looking
      // ready to press again.
      if (mounted && !leaving) {
        setState(() => _rejecting = null);
        await _load();
      }
    }
  }

  /// Reject (C06): confirm, with a reason picked from the list.
  Future<void> _reject() async {
    final area = _area;
    if (area == null) return;
    // As the page shows them now: it goes on reading behind the sheet.
    final seen = math.max(area.reports, _reports.length);
    final choice = await showFrameSheet<RejectChoice>(
      context,
      builder: (_) => RejectSheet(area: area, reports: _reports),
    );
    if (choice == null || !mounted) return;
    setState(() => _rejecting = true);
    final navigator = Navigator.of(context);
    try {
      await _api.rejectIncident(
        widget.areaId,
        choice.reason,
        prank: choice.prank,
        serious: choice.serious,
        reportsSeen: seen,
        statusSeen: area.status,
      );
      if (!mounted) return;
      _toast(
        choice.prank
            ? t('{name} rejected as a prank. The reporter gets a strike.', {
                'name': area.name,
              })
            : t('{name} rejected.', {'name': area.name}),
        ToastTone.success,
      );
      navigator.pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _rejecting = null);
        _toast(e.message);
        await _load();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _rejecting = null);
        _toast(t('Could not reject. Check your connection.'));
      }
    }
  }

  void _goLive({bool route = false}) {
    final onLive = widget.onLive;
    Navigator.of(context).pop(true);
    onLive?.call(widget.areaId, route: route);
  }

  void _route() {
    final area = _area;
    if (area == null) return;
    openRouteToArea(
      context,
      area,
      choose: true,
      markArrived: _responding && area.status == 'en_route'
          ? _api.markArrived
          : null,
    );
  }

  void _openReport(Map<String, dynamic> report, int index) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReportDetailScreen(report: report, number: index + 1),
      ),
    );
  }

  // ------------------------------------------------------------- build ---
  @override
  Widget build(BuildContext context) {
    final area = _area;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        backgroundColor: context.pal.background,
        bottomNavigationBar: area == null ? null : _actions(area),
        body: SafeArea(
          bottom: false,
          child: area == null
              ? Column(
                  children: [
                    DetailHeader(
                      title: t('Incident'),
                      onBack: () => Navigator.of(context).pop(_changed),
                    ),
                    Expanded(
                      child: _error == null
                          ? const LoadingView()
                          : Center(
                              child: Text(_error!, style: context.type.body),
                            ),
                    ),
                  ],
                )
              : AreaPlace(
                  area: area,
                  builder: (context, place) => _page(area, place),
                ),
        ),
      ),
    );
  }

  Widget _page(AreaView area, PlaceName place) {
    final c = area.centre;
    final eyebrow = [
      area.name,
      if (!area.namesItsPlace) ?place.place?.split(',').first,
    ].join(' · ');
    final subtitle = [
      // The server's full place (v1.12.45), else the phone's lookup.
      ?(area.address ?? place.line),
      if (c != null) degrees(c.latitude, c.longitude),
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DetailHeader(
          eyebrow: eyebrow,
          title: t('Fire report'),
          subtitle: subtitle.isEmpty ? null : subtitle,
          onBack: () => Navigator.of(context).pop(_changed),
        ),
        Expanded(
          child: ScrollFade(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                24,
                8,
                24,
                kScrollFadeEndPadding + 8,
              ),
              children: _content(area),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _content(AreaView area) {
    final pal = context.pal;
    final bandTone = switch (area.band) {
      'high' => pal.ok,
      'medium' => pal.warn,
      _ => pal.live,
    };
    final n = _reports.isEmpty ? area.reports : _reports.length;
    final over = const {'post_incident_report', 'closed'}.contains(area.status);
    const gap = SizedBox(height: 16);
    return [
      const CrewOffline(padding: EdgeInsets.only(bottom: 16)),
      AlarmStatusBanner(area.alarm, staff: true, compact: true),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          LifecycleChip(area.status),
          Tag(
            n == 1 ? t('1 report') : t('{n} reports', {'n': n}),
            color: pal.textSoft,
          ),
          if (area.band != null)
            Tag(
              t('{bandWord} confidence', {'bandWord': area.bandWord}),
              color: bandTone,
              dot: true,
            ),
        ],
      ),
      gap,
      Cautions(area, padding: const EdgeInsets.only(bottom: 16)),
      if (ElsewhereNote.isFor(area)) ...[ElsewhereNote(area), gap],
      if (area.centre != null) ...[
        AreaMapPreview(centres: [area.centre!], label: area.name),
        gap,
      ],
      ConfidenceMeter(area: area),
      // Only once there is one: a fire still burning has none to wait for.
      if (_summary case final text? when text.trim().isNotEmpty) ...[
        gap,
        SummaryCard(
          text: text.trim(),
          meta: _summaryAt == null ? null : whenText(_summaryAt!),
        ),
      ] else if (_summaryNotYours && over) ...[
        gap,
        InlineAlert(
          body: t(
            'The summary and the post-incident reports are for the teams '
            'that responded.',
          ),
        ),
      ],
      // Its CIAR, for the teams that responded (backend v1.12.57).
      if (_powers.coordinates && !_summaryNotYours && over) ...[
        gap,
        ListRow(
          leading: const IconPlate(AppIcons.description),
          title: t('Incident record'),
          subtitle: area.status == 'closed'
              ? t('The CIAR, in six parts')
              : t('Where its CIAR stands'),
          chevron: true,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  IncidentRecordScreen(areaId: widget.areaId, api: _api),
            ),
          ),
        ),
      ],
      gap,
      SectionHeader(
        t('Reports'),
        meta: t('{n} · photos are staff-only', {'n': n}),
      ),
      gap,
      for (final (i, r) in _reports.indexed) ...[_reportRow(r, i), gap],
      if (area.status == 'rejected' || area.status == 'merged')
        InlineAlert(
          tone: AlertTone.danger,
          title: area.status == 'merged'
              ? t('{name} was merged', {'name': area.name})
              : t('{name} was rejected', {'name': area.name}),
          body: area.status == 'merged'
              ? t('Its reports joined a neighbouring incident.')
              : t('Reason: {value}.', {
                  'value':
                      (area.raw['rejection_reason'] as String?) ??
                      t('none given'),
                }),
        )
      else
        LifecycleRail(status: area.status),
    ];
  }

  Widget _reportRow(Map<String, dynamic> r, int i) {
    final pct = (r['user_verified_percent'] as num?)?.toInt() ?? 0;
    final at = parseTime(r['created_at']);
    final photo = r['photo_url'] is String;
    final asked = askedFor(
      ((r['selected_agencies'] as List?) ?? const []).whereType<String>(),
    );
    return ListRow(
      leading: IconPlate(photo ? AppIcons.photo : AppIcons.person),
      title: t('Citizen · {pct}% verified', {'pct': pct}),
      subtitle: [
        if (at != null) clockText(at),
        // It waited on a phone for a signal.
        if (parseTime(r['written_at']) case final written?)
          t('written {when}', {'when': whenText(written)}),
        if (photo) t('photo'),
        if (asked.isNotEmpty) t('asked {asked}', {'asked': asked}),
      ].join(' · '),
      chevron: true,
      onTap: () => _openReport(r, i),
    );
  }

  Widget? _actions(AreaView area) {
    switch (area.status) {
      case 'reported':
        return ActionBar(
          children: [
            AppButton(
              t('Accept'),
              run: true,
              busy: _rejecting == false,
              onPressed: _busy ? null : () => _accept(alreadyAccepted: false),
            ),
            if (_powers.rejects)
              AppButton.secondary(
                t('Reject this incident'),
                busy: _rejecting == true,
                onPressed: _busy ? null : _reject,
              ),
          ],
        );
      case 'verified':
        // Acknowledged: what is left is going, and rejecting a false one —
        // a Fire Volunteer or BFP coordinator's (CoordinatorPowers). A Police,
        // Medical or Barangay coordinator does neither, but may still need to
        // get there: directions need no power over the incident.
        if (!_powers.responds && !_powers.rejects) {
          return ActionBar(
            children: [
              AppButton(
                t('Route to the fire'),
                run: true,
                icon: AppIcons.directions,
                onPressed: _route,
              ),
            ],
          );
        }
        return ActionBar(
          children: [
            if (_powers.responds)
              _responding
                  ? AppButton(
                      t('Route to the fire'),
                      run: true,
                      icon: AppIcons.directions,
                      onPressed: _route,
                    )
                  : AppButton(
                      t('I am going'),
                      run: true,
                      busy: _rejecting == false,
                      onPressed: _busy
                          ? null
                          : () => _accept(alreadyAccepted: true),
                    ),
            if (_powers.rejects)
              AppButton.secondary(
                t('Reject this incident'),
                busy: _rejecting == true,
                onPressed: _busy ? null : _reject,
              ),
          ],
        );
      case 'en_route' || 'arrived':
        return ActionBar(
          children: [
            AppButton(
              t('Open live'),
              run: true,
              onPressed: widget.onLive == null ? null : _goLive,
            ),
          ],
        );
      default:
        return null;
    }
  }
}

/// Road directions to a fire. A Coordinator picks the road first ([choose],
/// Figma COO-09); a Responder's run starts at once (RES-06).
///
/// [markArrived] is given only to someone responding: it puts "I'm at the
/// scene" on the run panel (COO-10). It and [declineNoFire] are told which
/// fire it is by then: [area] may have been joined to another one on the way.
Future<void> openRouteToArea(
  BuildContext context,
  AreaView area, {
  bool choose = false,
  Future<void> Function(String areaId)? markArrived,
  Future<bool> Function(AreaView area)? declineNoFire,
}) async {
  final c = area.centre;
  if (c == null) return;
  final place = await placeOf(area);
  if (!context.mounted) return;
  await openRouteToFire(
    context,
    lat: c.latitude,
    lng: c.longitude,
    name: area.name,
    choose: choose,
    run: FireRun(
      areaId: area.id,
      areaName: area.designation,
      place: place.line,
      street: place.street,
      markArrived: markArrived,
      declineNoFire: declineNoFire == null
          ? null
          : (joined) => declineNoFire(joined ?? area),
    ),
  );
}

/// What the Accept sheet decided: whether this coordinator is going, and on
/// which unit.
class GoChoice {
  const GoChoice({required this.going, this.unit});

  final bool going;
  final String? unit;
}

/// C05 — Accept Area 1.2? The toggle "I am going too" responds with this
/// Accept, on the unit picked below it; the last unit used comes first.
class GoSheet extends StatefulWidget {
  const GoSheet({
    super.key,
    required this.area,
    required this.api,
    required this.alreadyAccepted,
    this.canGo = true,
    this.organisation,
  });

  final AreaView area;
  final ApiClient api;

  /// Someone has accepted it already: the only question is going.
  final bool alreadyAccepted;

  /// This coordinator may go to the scene (Fire Volunteer, BFP). A Police,
  /// Medical or Barangay coordinator's Accept only acknowledges.
  final bool canGo;

  /// Whose acknowledgement it is.
  final String? organisation;

  static const String _lastUnitKey = 'coordinator.last_unit';

  static Future<void> remember(String unit) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_lastUnitKey, unit);
    } catch (_) {
      // Only the order of the list is lost.
    }
  }

  @override
  State<GoSheet> createState() => GoSheetState();
}

class GoSheetState extends State<GoSheet> {
  /// Equipment-register categories that are units (as the report uses).
  static const Set<String> _unitCategories = {'fire_truck', 'vehicle', 'truck'};

  late bool _going = widget.alreadyAccepted;
  List<String>? _units;
  String? _last;
  String? _unit;

  @override
  void initState() {
    super.initState();
    if (widget.canGo) _loadUnits();
  }

  Future<void> _loadUnits() async {
    String? last;
    try {
      last = (await SharedPreferences.getInstance()).getString(
        GoSheet._lastUnitKey,
      );
    } catch (_) {}
    List<String> units;
    try {
      final rows = (await widget.api.getEquipment())
          .whereType<Map<String, dynamic>>();
      units = [
        for (final e in rows)
          if (_unitCategories.contains(e['category']) &&
              (e['status'] == null || e['status'] == 'available'))
            ((e['name'] as String?) ?? t('Unit')).trim(),
      ];
    } catch (_) {
      units = const [];
    }
    if (last != null && units.remove(last)) units.insert(0, last);
    if (!mounted) return;
    setState(() {
      _units = units;
      _last = last;
      _unit = units.isEmpty ? null : units.first;
    });
  }

  /// What accepting does (Figma COO-05): whose acknowledgement it is.
  String _whatAcceptDoes() {
    final org = widget.organisation?.trim();
    return t('This acknowledges it for {team}.', {
      'team': org == null || org.isEmpty ? t('your organization') : org,
    });
  }

  @override
  Widget build(BuildContext context) {
    final area = widget.area;
    if (!widget.canGo) {
      return SheetFrame(
        children: [
          SheetTitles(
            eyebrow: LifecycleChip.word(area.status),
            title: t('Accept {name}?', {'name': area.name}),
            body: _whatAcceptDoes(),
          ),
          const SizedBox(height: 16),
          AppButton(
            t('Accept'),
            run: true,
            onPressed: () =>
                Navigator.of(context).pop(const GoChoice(going: false)),
          ),
          const SizedBox(height: 10),
          AppButton.secondary(
            t('Cancel'),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      );
    }
    final units = _units;
    return SheetFrame(
      children: [
        SheetTitles(
          eyebrow: LifecycleChip.word(area.status),
          title: widget.alreadyAccepted
              ? t('Go to {name}?', {'name': area.name})
              : t('Accept {name}?', {'name': area.name}),
          body: widget.alreadyAccepted
              ? t(
                  'It is verified already. Going shares your location until '
                  'you arrive.',
                )
              : _whatAcceptDoes(),
        ),
        if (!widget.alreadyAccepted) ...[
          const SizedBox(height: 16),
          ListRow(
            title: t('I am going too'),
            subtitle: t('Dispatch a unit with this Accept'),
            trailing: AppSwitch(
              value: _going,
              onChanged: (v) => setState(() => _going = v),
            ),
            onTap: () => setState(() => _going = !_going),
          ),
        ],
        if (_going) ...[
          LeavesAnotherFire(area.id),
          const SizedBox(height: 16),
          SectionHeader(
            t('Unit'),
            meta: _last == null ? null : t('Last used first'),
          ),
          const SizedBox(height: 8),
          if (units == null)
            const LoadingInline()
          else if (units.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                t('No unit is available. You can still go.'),
                style: context.type.bodySm,
              ),
            )
          else
            for (final u in units)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: RadioRow(
                  label: u == _last ? t('{u} · last used', {'u': u}) : u,
                  selected: u == _unit,
                  onTap: () => setState(() => _unit = u),
                ),
              ),
          const SizedBox(height: 12),
        ] else
          const SizedBox(height: 16),
        AppButton(
          _going
              ? (widget.alreadyAccepted ? t('I am going') : t('Accept and go'))
              : t('Accept'),
          run: true,
          onPressed: _going && units == null
              ? null
              : () => Navigator.of(
                  context,
                ).pop(GoChoice(going: _going, unit: _going ? _unit : null)),
        ),
        const SizedBox(height: 10),
        AppButton.secondary(
          t('Cancel'),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// What the Reject sheet decided: why, and whether it was a prank (v1.12.52).
class RejectChoice {
  const RejectChoice({
    required this.reason,
    this.prank = false,
    this.serious = false,
  });

  /// What the server keeps; for a prank, also what the resident reads.
  final String reason;

  /// "Prank or misuse": the first resident who reported it gets a strike
  /// (backend v1.12.41). Every other reason is an honest mistake: none.
  final bool prank;

  /// A truck went out, or a real household was targeted: at least the 3rd
  /// strike.
  final bool serious;
}

/// C06 — Reject Area 2.1? Destructive and final, so it says what the Area
/// is, what rejecting does, and asks why (the server keeps the reason).
class RejectSheet extends StatefulWidget {
  const RejectSheet({super.key, required this.area, required this.reports});

  final AreaView area;
  final List<Map<String, dynamic>> reports;

  @override
  State<RejectSheet> createState() => _RejectSheetState();
}

class _RejectSheetState extends State<RejectSheet> {
  static const _prank = 'Prank or misuse';
  static const _reasons = [
    'False alarm — no fire found',
    'Duplicate of another incident',
    'Not an emergency',
    _prank,
  ];

  String? _reason;
  bool _serious = false;
  final _found = TextEditingController();

  @override
  void initState() {
    super.initState();
    _found.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _found.dispose();
    super.dispose();
  }

  bool get _isPrank => _reason == _prank;

  /// A prank needs what staff found: the resident reads it.
  bool get _ready =>
      _reason != null && (!_isPrank || _found.text.trim().length >= 3);

  RejectChoice _choice() {
    if (!_isPrank) return RejectChoice(reason: _reason!);
    return RejectChoice(
      reason: '$_prank: ${_found.text.trim()}',
      prank: true,
      serious: _serious,
    );
  }

  String _describe() {
    final area = widget.area;
    final reported = area.reportedAt;
    final people = widget.reports
        .map((r) => r['reporter_id'] ?? r['id'])
        .toSet()
        .length;
    final who = people <= 1
        ? t('by 1 person')
        : t('by {people} people', {'people': people});
    return [
      t('{name}, reported {value}{who}. {bandWord} confidence.', {
        'name': area.name,
        'value': reported == null ? '' : '${agoText(reported)} ',
        'who': who,
        'bandWord': area.bandWord,
      }),
      t(
        'A rejected incident leaves the live feed for everyone and cannot be '
        'reopened.',
      ),
    ].join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final area = widget.area;
    return SheetFrame(
      children: [
        SheetTitles(
          eyebrow: t('Confirm · can\'t be undone'),
          eyebrowColour: context.pal.live,
          title: t('Reject {name}?', {'name': area.name}),
          body: _describe(),
        ),
        const SizedBox(height: 16),
        InlineAlert(
          body: t('Only Fire Volunteer and BFP coordinators can reject.'),
        ),
        const SizedBox(height: 16),
        SectionHeader(t('Why')),
        const SizedBox(height: 16),
        Text(
          t('Only “Prank or misuse” gives the reporter a strike.'),
          style: context.type.bodySm.copyWith(color: context.pal.textSoft),
        ),
        const SizedBox(height: 16),
        for (final (i, r) in _reasons.indexed) ...[
          if (i > 0) const SizedBox(height: 4),
          SettingOption(
            title: t(r),
            selected: r == _reason,
            onTap: () => setState(() => _reason = r),
          ),
        ],
        if (_isPrank) ...[
          const SizedBox(height: 16),
          InlineAlert(
            tone: AlertTone.warning,
            title: t('The first citizen who reported it gets a strike'),
            body: t(
              'Their reporting pauses: 24 hours the first time, longer each '
              'time after. Neighbours who confirmed it are not affected.',
            ),
          ),
          const SizedBox(height: 16),
          LabeledField(
            label: t('What showed it was a prank? They read this'),
            builder: (focus) => TextField(
              key: const ValueKey('prank-found'),
              inputFormatters: const [NoEmojiFormatter()],
              controller: _found,
              focusNode: focus,
              maxLength: 400,
              minLines: 4,
              maxLines: 8,
              textCapitalization: TextCapitalization.sentences,
              style: context.type.input,
              decoration: InputDecoration(
                hintText: t('No fire, and the photo was from the internet'),
                counterText: '',
                constraints: const BoxConstraints(minHeight: 128),
              ),
            ),
          ),
          const SizedBox(height: 16),
          ListRow(
            title: t('Serious case'),
            subtitle: t(
              'A truck went out, or a real household was targeted: at least '
              'the 3rd strike',
            ),
            trailing: AppSwitch(
              value: _serious,
              onChanged: (v) => setState(() => _serious = v),
            ),
            onTap: () => setState(() => _serious = !_serious),
          ),
        ],
        const SizedBox(height: 16),
        // Held, not tapped (v2.0.9): the last word on it.
        HoldButton(
          t('Hold to reject'),
          key: const ValueKey('hold-to-reject'),
          danger: true,
          onHeld: _ready ? () => Navigator.of(context).pop(_choice()) : null,
        ),
        const SizedBox(height: 10),
        AppButton.secondary(
          t('Keep it'),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
