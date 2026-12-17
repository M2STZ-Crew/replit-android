import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../api/api_client.dart';
import '../../api/live_refresh.dart';
import '../../location/live_position.dart';
import '../../location/place_names.dart';
import '../../location/responder_tracker.dart';
import '../../models/alarm.dart';
import '../../models/area_view.dart';
import '../../models/field_ops.dart'
    show
        ArrivalAnswers,
        FieldRequestType,
        HelpRequest,
        RollCallView,
        SentRequest,
        helpWhere;
import '../../models/fleet_unit.dart';
import '../../models/water_source.dart';
import '../../navigation/routing_service.dart';
import '../../theme.dart';
import '../../widgets/alarm_ask_sheet.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/area_map_preview.dart';
import '../../widgets/coordinator_kit.dart';
import '../../widgets/design.dart';
import '../../widgets/field_ops.dart'
    show
        ArrivalChoice,
        FieldActions,
        HelpAlertCard,
        SafetyRollCallStrip,
        SentBanner,
        requestMetas,
        requestRecipientLine,
        showArrivalSheet,
        showRequestSheet,
        showWaterReadingSheet;
import '../../widgets/map_marker.dart' show MapMarkerKind;
import '../../widgets/fire_type_row.dart';
import '../../widgets/staff_shell.dart' show StaffAccount;
import '../coordinator/area_decision_screen.dart' show openRouteToArea;
import '../coordinator/report_detail_screen.dart';
import '../directions_screen.dart' show openRouteToPlace;
import 'decline_report_screen.dart';
import 'responder_status.dart';
import '../../widgets/loading.dart';
import '../../i18n/i18n.dart';
import '../../models/fire_code_rules.dart';
import '../../widgets/code_confirm_sheet.dart';
import '../coordinator/codes_tab.dart';
import '../../widgets/alarm_status_banner.dart';

/// One Area, as a responder sees it (REPLIT (MAIN) 07).
///
/// Not on it: the brief (R03) — where it is, how sure, who reported it, what
/// they asked for — and "I am going" (R04), which verifies a Reported Area
/// first and then puts this responder on the way (v12 §2.5.2), straight into
/// the route choice (R05).
///
/// On it: the run — on the way, on scene (R09) or stood down after fire out
/// (R10) — with what happens next, the crew, Mark arrived (R08) and the codes
/// a crew sends command (Need water, Need assistance, Escalate to BFP, Fire
/// out). RUN on the bar shows this view of the current run ([embedded]).
///
/// It follows the Area on the live socket ([LiveRefresh]), so a verify,
/// respond or reject by someone else shows at once. Location sharing is
/// [ResponderTracker]'s, not this screen's: it starts here when the responder
/// has an active dispatch and carries on after they leave, until the dispatch
/// ends ("5 s while dispatched", §6).
///
/// Response Teams exist in all five agencies. [agency] decides which codes
/// are offered: water and fire out to fire crews, the BFP escalation to Fire
/// Volunteer responders only — the server refuses anyone else (§2.7.1).
class ResponderIncidentScreen extends StatefulWidget {
  const ResponderIncidentScreen({
    super.key,
    required this.incidentId,
    required this.myId,
    this.agency,
    this.orgId,
    this.unit,
    this.api,
    this.tracker,
    this.embedded = false,
    this.onBackToDuty,
  });

  final String incidentId;
  final String myId;
  final String? agency;
  final String? orgId;

  /// The unit the responder goes as ("Tanker 1"); their team, when not given.
  final String? unit;
  final ApiClient? api;
  final ResponderTracker? tracker;

  /// RUN's view of the current run: a tab, so no Back.
  final bool embedded;

  /// "Back to duty" once the run is over; Back, when not given.
  final VoidCallback? onBackToDuty;

  @override
  State<ResponderIncidentScreen> createState() =>
      _ResponderIncidentScreenState();
}

class _ResponderIncidentScreenState extends State<ResponderIncidentScreen> {
  late final ApiClient _api = widget.api ?? ApiClient();
  late final ResponderTracker _tracker =
      widget.tracker ?? ResponderTracker.instance;
  final DriveTime _driveTime = DriveTime();
  Timer? _poll;
  late final LiveRefresh _live = LiveRefresh([
    incidentChannel(widget.incidentId),
  ], () => _load(silent: true));

  Map<String, dynamic>? _incident;
  List<Map<String, dynamic>> _dispatches = [];
  Map<String, dynamic>? _myDispatch;
  final Map<String, FleetUnit> _fleetByName = {};
  final Map<String, String> _fireCodeIds = {};
  final Map<String, String> _fireCodeNames = {};

  /// What residents near the fire answered (backend v1.12.55): null until
  /// read, and on a server without it.
  RollCallView? _rollCall;

  /// The street each resident who asked for help is on, once looked up.
  final Map<String, String> _helpStreets = {};

  /// This organisation's on-scene requests on the fire, newest first
  /// (backend v1.12.56): each tile says where its latest one stands.
  List<SentRequest> _requests = const [];

  /// "Request sent to your Admin", for a few seconds after one goes.
  String? _banner;
  Timer? _bannerTimer;

  String? _etaText;
  DateTime? _lastEta;
  bool _loading = true;
  String? _error;
  bool _busy = false;
  bool _pressing = false;

  /// A code's warning is up.
  bool _confirming = false;

  @override
  void initState() {
    super.initState();
    _tracker.position.addListener(_onTracker);
    _tracker.sharingFor.addListener(_onTracker);
    _load();
    _loadStatics();
    _live.start();
    _poll = Timer.periodic(
      const Duration(seconds: 6),
      (_) => _load(silent: true),
    );
  }

  @override
  void dispose() {
    _poll?.cancel();
    _bannerTimer?.cancel();
    unawaited(_live.dispose());
    // The tracker keeps sharing after this screen closes — that is the point.
    _tracker.position.removeListener(_onTracker);
    _tracker.sharingFor.removeListener(_onTracker);
    super.dispose();
  }

  // ------------------------------------------------------------- state ---
  AreaView? get _area => _incident == null ? null : AreaView(_incident!);
  String get _status => (_incident?['status'] as String?) ?? 'reported';
  bool get _hasActiveDispatch => _myDispatch != null;
  bool get _streaming => _tracker.sharingFor.value == widget.incidentId;
  bool get _onGround => const {'en_route', 'arrived'}.contains(_status);
  bool get _shouldStream => _hasActiveDispatch && _onGround;
  bool get _fireCrew => isFireCrew(widget.agency);

  /// This responder went: any dispatch of theirs on it, ended or not.
  bool get _wentToIt =>
      _dispatches.any((d) => d['responder_id'] == widget.myId);

  /// The run view: on the way or on scene, or stood down from it.
  bool get _onRun =>
      _hasActiveDispatch || (_wentToIt && kAfterFireOut.contains(_status));

  String get _unit {
    final given = widget.unit?.trim();
    if (given != null && given.isNotEmpty) return given;
    final team = (StaffAccount.current?['organization_name'] as String?)
        ?.trim();
    if (team != null && team.isNotEmpty) return team;
    return agencyLabel(widget.agency);
  }

  LatLng? get _here {
    final p = _tracker.position.value;
    if (p != null) return LatLng(p.latitude, p.longitude);
    return LivePosition.instance.here.value;
  }

  void _onTracker() {
    if (!mounted) return;
    setState(() {});
    // The route ETA is a network call; once every 15 s is plenty.
    final now = DateTime.now();
    if (_lastEta == null ||
        now.difference(_lastEta!) > const Duration(seconds: 15)) {
      _lastEta = now;
      _computeEta();
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && _incident == null) setState(() => _loading = true);
    try {
      final results = await Future.wait([
        _api.getIncident(widget.incidentId),
        _api.getDispatches(widget.incidentId),
        _api.getRollCall(widget.incidentId).catchError((_) => null),
      ]);
      final incident = results[0] as Map<String, dynamic>;
      final roll = results[2] as Map<String, dynamic>?;
      final dispatches = (results[1] as List).cast<Map<String, dynamic>>();
      Map<String, dynamic>? mine;
      for (final d in dispatches) {
        if (d['responder_id'] == widget.myId && d['status'] == 'active') {
          mine = d;
          break;
        }
      }
      if (!mounted) return;
      setState(() {
        _incident = incident;
        _dispatches = dispatches;
        _myDispatch = mine;
        _rollCall = roll == null ? null : RollCallView(roll);
        _loading = false;
        _error = null;
      });
      _syncStreaming();
      _computeEta();
      _maybeAskFireType();
      _lookUpHelpStreets();
      if (_requestsOpen) unawaited(_loadRequests());
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        // Keep showing what was there; say so only when there is nothing.
        if (_incident == null) {
          _error = e is ApiException
              ? e.message
              : t('Could not load this incident. Check your signal.');
        }
      });
    }
  }

  /// Who asked for help: only the units going are sent them, and only
  /// while the fire is live.
  List<HelpRequest> get _help =>
      kAfterFireOut.contains(_status) || _status == 'rejected'
      ? const []
      : _rollCall?.help ?? const [];

  /// The street of each resident who asked for help, for their card.
  void _lookUpHelpStreets() {
    for (final h in _help) {
      final at = h.at;
      if (at == null || _helpStreets.containsKey(h.key)) continue;
      _helpStreets[h.key] = '';
      PlaceNames.of(at.latitude, at.longitude).then((place) {
        if (mounted) setState(() => _helpStreets[h.key] = place.street ?? '');
      }, onError: (_) {});
    }
  }

  /// A resident near the fire who answered "I need help" (16 Dec 2026: the
  /// units going see it, as the Coordinator does).
  Widget _helpCard(AreaView area, HelpRequest h) {
    final seen = HelpAlertCard.actedOn[h.key];
    final phone = h.phone;
    final at = h.at;
    final raised = h.raisedAt;
    return HelpAlertCard(
      key: ValueKey('help-${h.key}'),
      raisedAt: raised == null ? '' : clockText(raised),
      where: helpWhere(fire: area.centre, at: at, street: _helpStreets[h.key]),
      contact: phone,
      onCall: phone == null
          ? null
          : () {
              _actedOn(h);
              HelpAlertCard.callResident(context, phone);
            },
      // Directions to them, on the map.
      onShowOnMap: at == null
          ? null
          : () {
              _actedOn(h);
              openRouteToPlace(
                context,
                lat: at.latitude,
                lng: at.longitude,
                name: t('Resident needs help'),
                kind: MapMarkerKind.help,
              );
            },
      seenAt: seen == null ? null : clockText(seen),
    );
  }

  void _actedOn(HelpRequest h) {
    if (HelpAlertCard.actedOn.containsKey(h.key)) return;
    setState(() => HelpAlertCard.actedOn[h.key] = DateTime.now());
  }

  /// "What's burning?" has been asked on this screen: it opens by itself
  /// once, and after that the red row asks.
  bool _askedFireType = false;

  /// On scene with nobody yet saying what is burning: ask this responder,
  /// once (PRD v14 §4.5.3, R08b — mandatory on arrival).
  void _maybeAskFireType() {
    final area = _area;
    if (_askedFireType || area == null || !_hasActiveDispatch) return;
    if (!area.asksFireType || !area.onScene || area.fireType != null) return;
    // Only a fire team answers; a later one finds it answered.
    if (!area.mayAnswerFireType(StaffAccount.current)) return;
    _askedFireType = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ModalRoute.of(context)?.isCurrent != false) {
        _onSceneQuestion();
      }
    });
  }

  /// A fire team may decline this Area on scene: the server takes it
  /// (v1.12.56), this unit is going, and nobody has said what is burning.
  bool _mayDecline(AreaView area) =>
      area.offersDecline &&
      _hasActiveDispatch &&
      area.fireType == null &&
      area.mayAnswerFireType(StaffAccount.current);

  /// On scene with nothing yet said about the fire: "Is there a fire?"
  /// (RES-08) first, unless this unit already said there is; then what is
  /// burning (RES-08b), or the decline report (RES-15).
  Future<void> _onSceneQuestion() async {
    final area = _area;
    if (area == null) return;
    _askedFireType = true;
    if (_mayDecline(area) && !ArrivalAnswers.saidFire(area.id)) {
      final where = await _nearStreet(area);
      if (!mounted) return;
      final arrived = area.at('arrived_at');
      final choice = await showArrivalSheet(
        context,
        eyebrow: arrived == null
            ? where
            : t('{where} — arrived {time}', {
                'where': where,
                'time': clockText(arrived),
              }),
      );
      if (!mounted || choice == null) return;
      if (choice == ArrivalChoice.noFire) return _declineHere(area);
      ArrivalAnswers.thereIsAFire(area.id);
    }
    await _pickFireType();
  }

  /// "Near F. Victor Street", or the Area's name when the street is unknown.
  Future<String> _nearStreet(AreaView area) async {
    final street = (await _placeOf(area)).street;
    return street == null ? area.name : t('Near {street}', {'street': street});
  }

  Future<PlaceName> _placeOf(AreaView area) async {
    final c = area.centre;
    if (c == null) return PlaceName.none;
    try {
      return await PlaceNames.of(c.latitude, c.longitude);
    } catch (_) {
      return PlaceName.none;
    }
  }

  /// The decline report (Figma J4); true once the incident is declined.
  Future<bool> _openDecline(AreaView area) async {
    final place = await _placeOf(area);
    if (!mounted) return false;
    return openDeclineReport(
      context,
      area: area,
      api: _api,
      street: place.street,
      place: place.line,
    );
  }

  /// Declined from this screen: the run is over, so back to Duty.
  Future<void> _declineHere(AreaView area) async {
    if (!await _openDecline(area) || !mounted) return;
    await _load(silent: true);
    if (mounted) _backToDuty();
  }

  /// I'm at the scene (Figma RES-08): a fire team says first whether there
  /// is a fire; anyone else confirms, as before (R08).
  Future<void> _atTheScene(AreaView area) async {
    if (!_mayDecline(area)) return _markArrived(area);
    final where = await _nearStreet(area);
    if (!mounted) return;
    final choice = await showArrivalSheet(context, eyebrow: where);
    if (!mounted || choice == null) return;
    if (choice == ArrivalChoice.noFire) return _declineHere(area);
    ArrivalAnswers.thereIsAFire(area.id);
    await _action(
      () => _api.markArrived(widget.incidentId),
      t('Marked on scene.'),
    );
  }

  /// R08b: what is burning, asked and saved.
  Future<void> _pickFireType() async {
    final area = _area;
    if (area == null) return;
    _askedFireType = true;
    await askFireType(context, api: _api, area: area);
    if (mounted) await _load(silent: true);
  }

  Future<void> _loadStatics() async {
    try {
      final eq = await _api.getEquipment();
      for (final e in eq.cast<Map<String, dynamic>>()) {
        final u = FleetUnit.fromEquipment(e);
        _fleetByName[u.name] = u;
      }
    } catch (_) {
      // The crew row just says "Fire truck".
    }
    try {
      final codes = await _api.getFireCodes();
      for (final c in codes.cast<Map<String, dynamic>>()) {
        final n = c['code_number'] as String?;
        final id = c['id'] as String?;
        if (n != null && id != null) {
          _fireCodeIds[n] = id;
          final name = c['name'] as String?;
          if (name != null) _fireCodeNames[n] = name;
        }
      }
    } catch (_) {
      // The code rows say they are unavailable when pressed.
    }
    if (mounted) setState(() {});
  }

  /// Start sharing when this responder has an active dispatch on an Area on
  /// the ground; stop when the read shows it has ended here (fire out). The
  /// tracker also stops itself when the server refuses a point.
  void _syncStreaming() {
    final dispatchId = _myDispatch?['id'] as String?;
    if (_shouldStream && dispatchId != null) {
      _tracker.start(incidentId: widget.incidentId, dispatchId: dispatchId);
    } else if (!_shouldStream && _streaming) {
      _tracker.stop();
    }
  }

  Future<void> _computeEta() async {
    final to = _area?.centre;
    final from = _here;
    if (to == null || from == null || _status != 'en_route') {
      if (mounted && _etaText != null) setState(() => _etaText = null);
      return;
    }
    // By road, traffic-aware, as the directions route it; else at 30 km/h.
    final secs =
        await _driveTime.seconds(from, to) ??
        metresBetween(from, to) / (30000 / 3600);
    final s = secs.round();
    if (mounted) {
      setState(
        () => _etaText = '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}',
      );
    }
  }

  void _toast(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  // ----------------------------------------------------------- actions ---
  Future<void> _action(Future<Object?> Function() call, String done) async {
    setState(() => _busy = true);
    try {
      await call();
      if (mounted) _toast(done);
    } on ApiException catch (e) {
      // Refused because the screen was behind (someone acted first): the
      // read below shows what is true now.
      if (mounted) _toast(e.message);
    } catch (_) {
      if (mounted) _toast(t('That did not go through. Check your signal.'));
    } finally {
      await _load(silent: true);
      if (mounted) setState(() => _busy = false);
    }
  }

  /// R04 — Go to Area 1.2? Then R05, the route choice.
  Future<void> _go(AreaView area) async {
    final reported = area.status == 'reported';
    final yes = await showFrameSheet<bool>(
      context,
      builder: (context) => SheetFrame(
        children: [
          SheetTitles(
            eyebrow: '${area.name} — ${LifecycleChip.word(area.status)}',
            title: t('Go to {name}?', {'name': area.name}),
            body: t(
              'You go as {_unit}. Your position is shared every 5 seconds until the Captain marks fire out.',
              {'_unit': _unit},
            ),
          ),
          if (reported) ...[
            const SizedBox(height: 16),
            InlineAlert(
              body: t(
                'This incident is still Reported. Going now verifies it for every agency — Coordinators can still reject it later.',
              ),
            ),
          ] else if (acknowledgedBy(area.raw) case (final who, final at)) ...[
            // Figma RES-04: who acknowledged it, and what going changes.
            const SizedBox(height: 16),
            InlineAlert(
              body: t(
                '{who} acknowledged this incident at {when}. Going moves it to On route for every agency.',
                {'who': who, 'when': clockText(at)},
              ),
            ),
          ],
          const SizedBox(height: 20),
          AppButton(
            t('I am going'),
            run: true,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 10),
          AppButton.secondary(
            t('Cancel, go back'),
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    try {
      // Verify first: responding is only open once an Area is verified.
      if (reported) await _api.verifyIncident(widget.incidentId);
      await _api.selfDispatch(widget.incidentId);
      await _load(silent: true);
      if (!mounted) return;
      _toast(t('You are going. Your location is shared while you go.'));
      setState(() => _busy = false);
      await _navigate();
    } on ApiException catch (e) {
      if (mounted) _toast(e.message);
      await _load(silent: true);
    } catch (_) {
      if (mounted) _toast(t('That did not go through. Check your signal.'));
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  void _verifyOnly() => _action(
    () => _api.verifyIncident(widget.incidentId),
    t('Verified. Go from here if you are going.'),
  );

  /// Turn-by-turn to the Area (R05, R06). While on the way, arriving ends
  /// the navigation and marks this responder arrived (R08).
  Future<void> _navigate() async {
    final area = _area;
    if (area == null) return;
    final going = _hasActiveDispatch && _status == 'en_route';
    var declined = false;
    await openRouteToArea(
      context,
      area,
      markArrived: going ? () => _api.markArrived(widget.incidentId) : null,
      declineNoFire: going && _mayDecline(area)
          ? () async {
              declined = await _openDecline(area);
              return declined;
            }
          : null,
    );
    if (!mounted) return;
    await _load(silent: true);
    if (declined && mounted) _backToDuty();
  }

  /// R08 — Mark arrived?
  Future<void> _markArrived(AreaView area) async {
    final yes = await showFrameSheet<bool>(
      context,
      builder: (context) => SheetFrame(
        children: [
          SheetTitles(
            eyebrow: '${area.name} — ${LifecycleChip.word(area.status)}',
            title: t('Mark arrived?'),
            body: t(
              'Command and the other units see you on scene. It is the last '
              'status you set; the Captain marks fire out.',
            ),
          ),
          const SizedBox(height: 20),
          AppButton(
            t('Mark arrived'),
            run: true,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 10),
          AppButton.secondary(
            t('Not yet'),
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    await _action(
      () => _api.markArrived(widget.incidentId),
      t('Marked on scene.'),
    );
  }

  Future<void> _pressCode(String codeNumber, String label) async {
    if (_pressing) return;
    final id = _fireCodeIds[codeNumber];
    if (id == null) {
      _toast(t('{label} is unavailable.', {'label': label}));
      return;
    }
    final area = _area;
    if (_confirming || area == null) return;
    // A shortcut asks first, like the drawer (v1.12.59).
    _confirming = true;
    final send = await confirmFireCode(
      context,
      number: codeNumber,
      name: _fireCodeNames[codeNumber] ?? label,
      fire: area.name,
    );
    _confirming = false;
    if (!send || !mounted) return;
    setState(() => _pressing = true);
    try {
      await _api.pressFireCode(id, areaId: widget.incidentId);
      if (mounted) _toast(t('{label} sent to command.', {'label': label}));
    } on ApiException catch (e) {
      if (mounted) _toast(e.message);
    } catch (_) {
      if (mounted) _toast(t('Could not send. Check your signal.'));
    } finally {
      if (mounted) setState(() => _pressing = false);
    }
  }

  /// Fire out completed this responder's response on it.
  bool get _finished => _dispatches.any(
    (d) => d['responder_id'] == widget.myId && d['status'] == 'completed',
  );

  bool _mayPressCode(String? code) => responderMayPress(
    code,
    fireCrew: _fireCrew,
    going: _hasActiveDispatch,
    finished: _finished,
  );

  /// The same Fire codes drawer as a coordinator's (v1.12.59; 22 Nov 2026,
  /// answered "Same drawer"): what was pressed, by whom and when, and the
  /// codes this responder may press.
  Future<void> _openCodes(AreaView area) async {
    final presses = [
      ...kCallForHelpCodes,
      ...kAfterFireCodes,
    ].any(_mayPressCode);
    await showFrameSheet<void>(
      context,
      builder: (_) => FireCodesSheet(
        api: _api,
        area: area,
        presses: presses,
        allowed: _mayPressCode,
        readOnlyNote: t(
          'You can press codes while you are on this fire. You can see each one here.',
        ),
      ),
    );
    if (mounted) await _load(silent: true);
  }

  Widget _codesRow(AreaView area) => ListRow(
    leading: const IconPlate(AppIcons.gridView),
    title: t('Fire codes'),
    subtitle: area.fireCodes.isEmpty
        ? t('What was pressed, and every code')
        : codeLine(area.fireCodes.first),
    chevron: true,
    onTap: () => _openCodes(area),
  );

  /// Ask BFP to raise the alarm: the levels above the Area's now, and this
  /// responder's request still waiting, if any, to change or take back.
  Future<void> _escalateBfp(AreaView area) async {
    AlarmRequest? waiting;
    try {
      final mine = await _api.getMyAlarmRequests(areaId: widget.incidentId);
      for (final r in mine.whereType<Map<String, dynamic>>()) {
        final ask = AlarmRequest(r);
        if (ask.areaId == widget.incidentId && ask.waiting) {
          waiting = ask;
          break;
        }
      }
    } catch (_) {
      // Ask anyway: the server answers a repeat with the request waiting.
    }
    if (!mounted) return;
    final ask = await showFrameSheet<AlarmAsk>(
      context,
      builder: (_) => AlarmAskSheet(area: area, waiting: waiting),
    );
    if (ask == null || !mounted) return;
    final level = ask.level;
    try {
      if (level == null) {
        if (waiting == null) return;
        await _api.cancelAlarmRequest(waiting.id);
        if (mounted) _toast(t('Escalation taken back. BFP no longer sees it.'));
        return;
      }
      await _api.createAlarmRequest(
        areaId: widget.incidentId,
        alarmLevel: level,
        justification: ask.why,
      );
      if (mounted) {
        _toast(
          t('Asked BFP for {alarmWord}. You are told when they answer.', {
            'alarmWord': alarmWord(level),
          }),
        );
      }
    } on ApiException catch (e) {
      if (mounted) _toast(e.message);
    } catch (_) {
      if (mounted) _toast(t('Could not send the request. Check your signal.'));
    }
  }

  // ------------------------------------------------ on-scene requests ---
  /// On scene with the unit: water, equipment and backup go to this
  /// organisation's Admin (Figma RES-18, backend v1.12.56).
  bool get _requestsOpen => _hasActiveDispatch && _status == 'arrived';

  /// What this responder may ask for: water to fire crews, the BFP
  /// escalation to Fire Volunteers, equipment and backup to everyone.
  List<FieldRequestType> get _requestTypes => [
    if (_fireCrew) FieldRequestType.water,
    FieldRequestType.equipment,
    FieldRequestType.backup,
    if (mayRequestAlarm(widget.agency)) FieldRequestType.escalation,
  ];

  Future<void> _loadRequests() async {
    try {
      final rows = await _api.getIncidentRequests(widget.incidentId);
      if (!mounted) return;
      setState(
        () => _requests = [for (final r in rows) ?SentRequest.fromJson(r)],
      );
    } catch (_) {
      // Keep what the tiles say; the next refresh tries again.
    }
  }

  /// Where each kind's latest request from this organization stands.
  Map<FieldRequestType, String> get _requestMetas =>
      requestMetas(_requests, myId: widget.myId);

  void _showBanner(String text) {
    _bannerTimer?.cancel();
    setState(() => _banner = text);
    _bannerTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _banner = null);
    });
  }

  /// A tile on the on-scene grid: the request sheet, or the BFP ask.
  Future<void> _sendRequest(AreaView area, FieldRequestType type) async {
    if (type == FieldRequestType.escalation) return _escalateBfp(area);
    final sent = await showRequestSheet(
      context,
      type: type,
      eyebrow: [
        '${area.name} — ${t('On scene')}',
        if (area.fireType case final fire?) fire.type.label,
      ].join(' · '),
      recipient: requestRecipientLine(),
      describeError: (e) => e is ApiException ? e.message : null,
      onSend: (request) async {
        await _api.sendFieldRequest(
          widget.incidentId,
          kind: type.name,
          urgency: request.urgency!.name,
          amount: request.amount,
          equipment: request.equipment,
          backupAgency: request.agency?.agency,
        );
      },
    );
    if (sent == null || !mounted) return;
    _showBanner(t('Request sent to your Admin'));
    unawaited(_loadRequests());
  }

  /// "Used a hydrant?": the water sources within 1 km of the fire, nearest
  /// first, then how much is left in the one the unit drew from.
  Future<void> _recordWater(AreaView area) async {
    var failed = 0;
    Future<List<WaterSource>> layer(WaterKind kind) async {
      try {
        final rows = await switch (kind) {
          WaterKind.hydrant => _api.getHydrants(),
          WaterKind.cistern => _api.getUndergroundCisterns(),
          WaterKind.water => _api.getBodiesOfWater(),
        };
        return [
          for (final r in rows.whereType<Map<String, dynamic>>())
            ?WaterSource.from(kind, r),
        ];
      } catch (_) {
        failed++;
        return const [];
      }
    }

    final all = [
      for (final list in await Future.wait([
        for (final kind in WaterKind.values) layer(kind),
      ]))
        ...list,
    ];
    if (!mounted) return;
    if (failed == WaterKind.values.length) {
      _toast(t('Could not load the water sources. Check your signal.'));
      return;
    }
    final fire = area.centre;
    final from = fire ?? _here;
    final List<WaterSource> sources;
    if (from == null) {
      sources = all.take(8).toList();
    } else {
      final metres = {for (final s in all) s.id: metresBetween(from, s.point)};
      sources =
          (all.where((s) => metres[s.id]! <= 1000).toList()
                ..sort((a, b) => metres[a.id]!.compareTo(metres[b.id]!)))
              .take(8)
              .toList();
    }
    final saved = await showWaterReadingSheet(
      context,
      sources: sources,
      fire: fire,
      describeError: (e) => e is ApiException ? e.message : null,
      onSave: (source, pct, note) async {
        await _api.recordWaterLevel(
          widget.incidentId,
          sourceType: source.kind.readingType,
          sourceId: source.id,
          levelPct: pct,
          note: note,
        );
      },
    );
    if (saved == null || !mounted) return;
    _showBanner(t('Water level saved for the CIAR'));
  }

  /// Every report in the Area, each opening as staff see it.
  Future<void> _openReports(AreaView area) async {
    List<Map<String, dynamic>> reports;
    try {
      reports = (await _api.getIncidentReports(
        widget.incidentId,
      )).cast<Map<String, dynamic>>();
    } catch (_) {
      if (mounted) _toast(t('Could not load the reports. Check your signal.'));
      return;
    }
    if (!mounted) return;
    await showFrameSheet<void>(
      context,
      builder: (sheet) => SheetFrame(
        children: [
          SheetTitles(
            eyebrow: area.name,
            title: reports.length == 1
                ? t('1 report')
                : t('{count} reports', {'count': reports.length}),
            body: t('Photos are for staff only.'),
          ),
          const SizedBox(height: 16),
          if (reports.isEmpty)
            Text(t('No reports could be read.'), style: context.type.bodySm),
          for (final (i, r) in reports.indexed) ...[
            _reportRow(r, i, sheet),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  Widget _reportRow(Map<String, dynamic> r, int i, BuildContext sheet) {
    final pct = (r['user_verified_percent'] as num?)?.toInt() ?? 0;
    final at = parseTime(r['created_at']);
    final photo = r['photo_url'] is String;
    return ListRow(
      leading: IconPlate(photo ? AppIcons.photo : AppIcons.person),
      title: t('Resident · {pct}% verified', {'pct': pct}),
      subtitle: [if (at != null) clockText(at), if (photo) 'photo'].join(' · '),
      chevron: true,
      onTap: () => Navigator.of(sheet).push(
        MaterialPageRoute<void>(
          builder: (_) => ReportDetailScreen(report: r, number: i + 1),
        ),
      ),
    );
  }

  void _backToDuty() {
    final back = widget.onBackToDuty;
    if (back != null) {
      back();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  // ------------------------------------------------------------- build ---
  @override
  Widget build(BuildContext context) {
    final area = _area;
    final Widget body;
    if (area == null) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(title: t('Incident')),
          Expanded(
            child: _loading
                ? const LoadingView()
                : EmptyState(
                    icon: AppIcons.cloudOff,
                    tone: context.pal.live,
                    title: t('Could not load this incident'),
                    body: _error ?? t('Check your signal and try again.'),
                    action: AppButton.secondary(
                      t('Try again'),
                      onPressed: () => _load(),
                    ),
                  ),
          ),
        ],
      );
    } else {
      body = AreaPlace(
        area: area,
        builder: (context, place) =>
            _onRun ? _run(area, place) : _brief(area, place),
      );
    }
    // "Request sent to your Admin" over the top (Figma RES-18).
    final banner = _banner;
    final shown = Stack(
      fit: StackFit.expand,
      children: [
        body,
        Positioned(
          top: 8,
          left: 24,
          right: 24,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: banner == null
                ? const SizedBox.shrink()
                : SentBanner(banner, key: ValueKey(banner)),
          ),
        ),
      ],
    );
    if (widget.embedded) return SafeArea(bottom: false, child: shown);
    return Scaffold(
      backgroundColor: context.pal.background,
      bottomNavigationBar: area == null || _onRun ? null : _briefActions(area),
      body: SafeArea(bottom: _onRun || area == null, child: shown),
    );
  }

  Widget _header({required String title, String? eyebrow, String? subtitle}) =>
      widget.embedded
      ? TabHeader(title: title, eyebrow: eyebrow, subtitle: subtitle)
      : DetailHeader(title: title, eyebrow: eyebrow, subtitle: subtitle);

  Widget _list(List<Widget> children) => Expanded(
    child: ScrollFade(
      child: RefreshIndicator(
        onRefresh: () => _load(silent: true),
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            24,
            8,
            24,
            (widget.embedded ? MediaQuery.paddingOf(context).bottom : 0) +
                kScrollFadeEndPadding,
          ),
          children: children,
        ),
      ),
    ),
  );

  // --------------------------------------------------- R03 Area brief ---
  Widget _brief(AreaView area, PlaceName place) {
    final pal = context.pal;
    final here = _here;
    final centre = area.centre;
    final away = here == null || centre == null
        ? null
        : t('{formatDistance} from you', {
            'formatDistance': formatDistance(metresBetween(here, centre)),
          });
    // The server's full place (v1.12.45), else the phone's lookup.
    final subtitle = [?(area.placeLine ?? place.line), ?away].join(' — ');
    final reported = area.reportedAt;
    final asked = askedFor(area.requested);
    final routing = routingLabel(
      area.raw,
      agency: widget.agency,
      orgId: widget.orgId,
    );
    final acknowledged = acknowledgedLine(area.raw);
    const gap = SizedBox(height: 8);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(
          eyebrow: area.name,
          title: t('Fire report'),
          subtitle: subtitle.isEmpty ? null : subtitle,
        ),
        _list([
          // Figma RES-03 has no alarm line: one shows once BFP sets a level.
          if (area.alarm.known) ...[
            AlarmStatusBanner(area.alarm, staff: true, compact: true),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              LifecycleChip(area.status),
              if (routing != null) Tag(routing, color: pal.ok, dot: true),
            ],
          ),
          const SizedBox(height: 16),
          if (centre != null) ...[
            AreaMapPreview(centres: [centre], label: area.name),
            const SizedBox(height: 16),
          ],
          ConfidenceMeter(area: area, breakdown: false),
          const SizedBox(height: 16),
          ListRow(
            title: t('Reports'),
            trailing: RowValue(
              area.reports == 1
                  ? t('1 resident')
                  : t('{reports} residents', {'reports': area.reports}),
              color: pal.onBackground,
            ),
            chevron: true,
            onTap: () => _openReports(area),
          ),
          gap,
          // Who acknowledged it and when (Figma RES-03); until someone has,
          // when it was first reported.
          if (acknowledged != null)
            ListRow(
              title: t('Acknowledged'),
              trailing: RowValue(acknowledged, color: pal.onBackground),
            )
          else
            ListRow(
              title: t('First reported'),
              trailing: RowValue(
                reported == null ? '—' : clockText(reported),
                color: pal.onBackground,
              ),
            ),
          gap,
          ListRow(
            title: t('Agencies asked'),
            trailing: RowValue(
              asked.isEmpty ? '—' : asked,
              color: pal.onBackground,
            ),
          ),
          gap,
          _codesRow(area),
          if (centre != null && area.active) ...[
            gap,
            ListRow(
              leading: const IconPlate(AppIcons.directions),
              title: t('Route to the fire'),
              subtitle: t('Directions only — going is I am going'),
              chevron: true,
              onTap: _navigate,
            ),
          ],
          if (!area.toDecide && !area.active) ...[
            const SizedBox(height: 16),
            InlineAlert(
              tone: area.status == 'rejected' || area.status == 'merged'
                  ? AlertTone.danger
                  : AlertTone.info,
              title: switch (area.status) {
                'rejected' => t('{name} was rejected', {'name': area.name}),
                'merged' => t('{name} was merged', {'name': area.name}),
                'declined' => t('{name} was declined on scene', {
                  'name': area.name,
                }),
                _ => t('{name} is over', {'name': area.name}),
              },
              body: switch (area.status) {
                'rejected' => t('A coordinator rejected it. Nobody goes.'),
                'declined' => t(
                  'A fire team found no fire. The decline report is in the '
                  'audit log.',
                ),
                'merged' => t(
                  'Its reports joined a neighbouring incident. Go from that one.',
                ),
                _ => t(
                  'The fire is out. Nothing is asked of a unit that did not '
                  'go.',
                ),
              },
            ),
          ],
        ]),
      ],
    );
  }

  Widget _briefActions(AreaView area) {
    final open = area.toDecide || area.active;
    return ActionBar(
      children: [
        if (open)
          AppButton(
            t('I am going'),
            run: true,
            busy: _busy,
            onPressed: _busy ? null : () => _go(area),
          ),
        if (area.toDecide)
          AppButton.secondary(
            t('Verify, without going'),
            onPressed: _busy ? null : _verifyOnly,
          )
        else
          AppButton.secondary(t('Back to duty'), onPressed: _backToDuty),
      ],
    );
  }

  // ------------------------------------------------- R09 / R10 the run ---
  Widget _run(AreaView area, PlaceName place) {
    final over = kAfterFireOut.contains(_status);
    final out = area.at('resolved_at');
    final title = switch (_status) {
      'en_route' => t('On the way'),
      'arrived' => t('On scene'),
      'rejected' => t('Rejected'),
      'declined' => t('No fire found'),
      _ => t('Stood down'),
    };
    final outBy = (area.raw['resolved_by_name'] as String?)?.trim();
    final subtitle = over && out != null
        ? outBy != null && outBy.isNotEmpty
              ? t('{name} marked fire out at {time}.', {
                  'name': outBy,
                  'time': clockText(out),
                })
              : t('Fire out at {clockText}.', {'clockText': clockText(out)})
        : [
            ?place.line,
            if (_status == 'en_route' && _etaText != null)
              t('ETA {_etaText}', {'_etaText': _etaText}),
          ].join(' — ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(
          eyebrow: [
            '${area.name} — ${LifecycleChip.word(_status)}',
            if (area.fireType case final fire? when !over) fire.type.label,
          ].join(' · '),
          title: title,
          subtitle: subtitle.isEmpty ? null : subtitle,
        ),
        _list([
          // Figma RES-09: BFP's alarm while the fire burns; RES-10 drops it.
          if (!over && area.alarm.known) ...[
            AlarmStatusBanner(area.alarm, staff: true, compact: true),
          ],
          for (final h in _help) ...[
            _helpCard(area, h),
            const SizedBox(height: 16),
          ],
          if (_status == 'rejected')
            InlineAlert(
              tone: AlertTone.danger,
              title: t('{name} was rejected', {'name': area.name}),
              body: t(
                'A coordinator rejected it while you were going. Your '
                'location sharing has stopped.',
              ),
            )
          else
            LifecycleRail(status: _status),
          // What residents near the fire answered (Figma C11c).
          if (_rollCall case final roll?
              when roll.any && !over && _status != 'rejected') ...[
            const SizedBox(height: 16),
            SafetyRollCallStrip(
              title: t('Safety roll call · 100 m'),
              rollCall: roll.counts,
              updated: switch (roll.updatedAt) {
                final at? => t('Updated {time}', {'time': clockText(at)}),
                null => null,
              },
            ),
          ],
          // On scene: what is burning, asked until answered. Stood down
          // (Figma RES-10) it is the Captain's report's, not this screen's.
          if (!over &&
              area.onScene &&
              area.asksFireType &&
              (_hasActiveDispatch || area.fireType != null)) ...[
            const SizedBox(height: 16),
            FireTypeRow(
              area: area,
              onPick:
                  _hasActiveDispatch &&
                      area.mayAnswerFireType(StaffAccount.current)
                  ? _onSceneQuestion
                  : null,
            ),
          ],
          // On scene with the unit: ask your Admin (Figma RES-18).
          if (_requestsOpen) ...[
            const SizedBox(height: 20),
            FieldActions(
              fireType: area.fireType,
              types: _requestTypes,
              metas: _requestMetas,
              lockedNote: area.mayAnswerFireType(StaffAccount.current)
                  ? null
                  : t('Requests unlock once a fire crew says what is burning.'),
              onRequest: (type) => _sendRequest(area, type),
            ),
            if (_fireCrew) ...[
              const SizedBox(height: 12),
              ListRow(
                key: const ValueKey('used-a-hydrant'),
                leading: const IconPlate(AppIcons.fireHydrant),
                title: t('Used a hydrant?'),
                subtitle: t(
                  'Update how much water is left — it goes into the CIAR',
                ),
                chevron: true,
                onTap: () => _recordWater(area),
              ),
            ],
          ],
          const SizedBox(height: 16),
          _sharingAlert(over),
          if (_status == 'en_route') ...[
            const SizedBox(height: 16),
            AppButton(
              t('Navigate'),
              run: true,
              icon: AppIcons.directions,
              onPressed: _busy ? null : _navigate,
            ),
            const SizedBox(height: 10),
            AppButton.secondary(
              t('I’m at the scene'),
              onPressed: _busy ? null : () => _atTheScene(area),
            ),
          ],
          const SizedBox(height: 20),
          SectionHeader(over ? t('What happened') : t('What happens next')),
          const SizedBox(height: 4),
          ..._steps(area),
          if (_crew() case final crew?) ...[
            const SizedBox(height: 16),
            SectionHeader(t('Your unit')),
            const SizedBox(height: 12),
            crew,
          ],
          if (_codes(area) case final codes
              when _hasActiveDispatch && _onGround && codes.isNotEmpty) ...[
            const SizedBox(height: 20),
            SectionHeader(
              _fireCrew ? t('Codes to command') : t('Call for help'),
            ),
            const SizedBox(height: 12),
            ...codes,
          ] else if (!over)
            const SizedBox(height: 20),
          if (!over) _codesRow(area),
          if (over || _status == 'rejected') ...[
            const SizedBox(height: 20),
            AppButton.secondary(t('Back to duty'), onPressed: _backToDuty),
          ],
        ]),
      ],
    );
  }

  Widget _sharingAlert(bool over) {
    if (over || _status == 'rejected') {
      return InlineAlert(
        tone: AlertTone.success,
        title: t('Location sharing stopped'),
        body: t('Nothing more is asked of you for this incident.'),
      );
    }
    if (!_streaming) {
      return InlineAlert(
        tone: AlertTone.warning,
        title: t('Your location is not going out'),
        body: t(
          'Allow RepLiT to use your location, so command can see you while '
          'you are on this run.',
        ),
      );
    }
    return InlineAlert(
      title: _status == 'arrived'
          ? t('Your location is still shared')
          : t('Your location is shared'),
      body: _status == 'arrived'
          ? t('It stops on its own when the Captain marks fire out.')
          : t(
              'Every 5 seconds while you go. It stops when the Captain marks '
              'fire out.',
            ),
    );
  }

  /// What happens next on a run (R09), and what has (R10): real times from
  /// the Area, never an invented one.
  List<Widget> _steps(AreaView area) {
    final mine = _dispatches
        .where((d) => d['responder_id'] == widget.myId)
        .map((d) => parseTime(d['arrived_at']))
        .nonNulls
        .firstOrNull;
    final arrived = mine ?? area.at('arrived_at');
    final out = area.at('resolved_at');
    final closed = _status == 'closed';
    final filed = area.at('closed_at');
    return [
      ProgressStep(
        state: arrived == null ? ProgressState.pending : ProgressState.done,
        title: arrived == null
            ? t('Arrived')
            : t('Arrived {clockText}', {'clockText': clockText(arrived)}),
        detail: arrived == null
            ? t('Marked on its own when you reach the fire, or by you')
            : mine != null
            ? t('Recorded from your phone')
            : t('The incident was marked arrived'),
      ),
      ProgressStep(
        state: out == null ? ProgressState.pending : ProgressState.done,
        title: out == null
            ? t('Fire out')
            : t('Fire out {clockText}', {'clockText': clockText(out)}),
        detail: out == null
            ? t('The Captain calls it on scene')
            : t('Called by the Captain on scene'),
      ),
      ProgressStep(
        state: out == null ? ProgressState.pending : ProgressState.done,
        title: out == null
            ? t('Stood down')
            : t('Stood down {clockText}', {'clockText': clockText(out)}),
        detail: out == null
            ? t('Location sharing stops')
            : t('Your location is no longer shared'),
      ),
      ProgressStep(
        state: closed ? ProgressState.done : ProgressState.pending,
        title: closed && filed != null
            ? t('Post-incident report {clockText}', {
                'clockText': clockText(filed),
              })
            : t('Post-incident report'),
        detail: t('The Captain files it for the whole team — not yours to do'),
      ),
    ];
  }

  /// The unit this responder is on and who crews it, from the dispatches.
  Widget? _crew() {
    final mine =
        _myDispatch ??
        _dispatches.where((d) => d['responder_id'] == widget.myId).firstOrNull;
    final vehicle = (mine?['vehicle_name'] as String?)?.trim();
    if (vehicle == null || vehicle.isEmpty) return null;
    final crew = _dispatches
        .where((d) => (d['vehicle_name'] as String?)?.trim() == vehicle)
        .toList();
    String? driver;
    for (final c in crew) {
      final role = (c['crew_role'] as String?)?.toLowerCase() ?? '';
      if (role.contains('driver')) {
        driver = c['responder_name'] as String?;
        break;
      }
    }
    final kind = _fleetByName[vehicle]?.subtitle ?? t('Fire truck');
    return ListRow(
      leading: const IconPlate(AppIcons.fireTruck),
      title: vehicle,
      subtitle: [
        kind,
        if (driver != null) t('Driver {driver}', {'driver': driver}),
        crew.length == 1
            ? t('1 on it')
            : t('{count} on it', {'count': crew.length}),
      ].join(' · '),
    );
  }

  List<Widget> _codes(AreaView area) {
    final pal = context.pal;
    Widget code(
      IconData icon,
      Color tint,
      String title,
      String subtitle,
      VoidCallback onTap,
    ) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ListRow(
        leading: IconPlate(icon, tint: tint),
        title: title,
        subtitle: subtitle,
        chevron: true,
        onTap: _pressing ? null : onTap,
      ),
    );
    // On scene the request tiles ask for water, backup and the alarm
    // (Figma RES-18); the codes drawer still has FC-6 and FC-7.
    final asks = _requestsOpen;
    return [
      if (_fireCrew && !asks)
        code(
          AppIcons.waterDrop,
          pal.water,
          t('Need water'),
          t('More water supply to this fire'),
          () => _pressCode('FC-6', t('Need water')),
        ),
      if (!asks)
        code(
          AppIcons.groupAdd,
          pal.warn,
          t('Need assistance'),
          t('Backup responders to this fire'),
          () => _pressCode('FC-7', t('Need assistance')),
        ),
      if (mayRequestAlarm(widget.agency) && !asks)
        code(
          AppIcons.campaign,
          pal.live,
          t('Escalate to BFP'),
          t('Ask BFP to raise the alarm'),
          () => _escalateBfp(area),
        ),
      // Fire out is the Captain's to mark; a crew on scene tells command.
      if (_fireCrew && _status == 'arrived')
        code(
          AppIcons.flag,
          pal.ok,
          t('Fire is out'),
          t('Tell command — the Captain marks it'),
          () => _pressCode('FC-3', t('Fire out')),
        ),
    ];
  }
}
