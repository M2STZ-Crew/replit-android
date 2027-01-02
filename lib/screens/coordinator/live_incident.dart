import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../alerts/fire_on_screen.dart';
import '../../api/api_client.dart';
import '../../api/live_refresh.dart';
import '../../location/place_names.dart';
import '../../location/responder_tracker.dart';
import '../../models/alarm.dart';
import '../../models/area_view.dart';
import '../../models/coordinator_powers.dart';
import '../../models/field_ops.dart'
    show
        ArrivalAnswers,
        FieldRequestType,
        HelpRequest,
        RollCallView,
        SentRequest,
        helpWhere;
import '../../theme.dart';
import '../../widgets/alarm_ask_sheet.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/cannot_go_sheet.dart';
import '../../widgets/coordinator_kit.dart';
import '../../widgets/design.dart';
import '../../widgets/field_ops.dart'
    show
        ArrivalChoice,
        FieldActions,
        FireOutSignalCard,
        HelpAlertCard,
        SafetyRollCallStrip,
        requestMetas,
        requestRecipientLine,
        showArrivalSheet,
        showRequestSheet;
import '../../widgets/fire_type_row.dart';
import '../../widgets/fire_ripple.dart';
import '../../widgets/hold_button.dart';
import '../../widgets/map_flight.dart';
import '../../widgets/map_marker.dart';
import '../../widgets/map_layers.dart';
import '../../widgets/map_tiles.dart';
import '../../widgets/sheet_grip.dart';
import '../../widgets/skeleton.dart' show TabLoadError;
import '../../widgets/staff_shell.dart' show StaffAccount;
import '../../widgets/top_banner.dart';
import '../../widgets/used_water_row.dart';
import '../../widgets/you_are_here.dart';
import 'coordinator_shell.dart';
import '../bfp/bfp_alarm_requests_screen.dart';
import '../responder/decline_report_screen.dart' show openDeclineReport;
import '../responder/responder_status.dart';
import '../subadmin/post_incident_report_screen.dart';
import 'area_decision_screen.dart';
import 'codes_tab.dart';
import 'coordinator_feed.dart';
import '../../widgets/loading.dart';
import '../../i18n/i18n.dart';
import '../../widgets/responsive_frame.dart';
import '../../models/alarm_status.dart';
import '../../widgets/alarm_status_banner.dart';
import '../../widgets/app_map.dart';
import '../../widgets/withdraw_control_sheet.dart';
import '../../widgets/toast.dart';

/// How much of the screen LIVE's sheet covers when it opens (Figma COO-11).
const double _sheetStart = 0.73;
const double _sheetMin = 0.3;
const double _sheetMax = 0.94;

/// What LIVE is sending: the circle turns on the button that was pressed, and
/// the others only wait. "Hold for fire out" never looks at work on anything
/// but a fire out (v2.0.11).
enum _Sending { going, arrived, fireOut, other }

/// The LIVE tab (06 · C11): the incident under way.
///
/// Shows the Area the coordinator opened from the queue, else the one they
/// are going to, else the newest on the ground. With more than one under
/// way, chips over the map switch between them. One of another city that has
/// not alerted this station is here only once it was opened (v2.0.13).
class LiveTab extends StatelessWidget {
  const LiveTab({
    super.key,
    required this.feed,
    required this.focus,
    required this.visible,
    required this.onFocus,
    this.asked = 0,
    this.routeTo,
    this.onRouted,
  });

  final CoordinatorFeed feed;
  final String? focus;

  /// The feed's read sent for as [focus] was opened (v2.0.6). Right after
  /// "Accept and go" the lists were still those from before it: LIVE said
  /// "No incident is live", or opened on another fire, until they came.
  final int asked;

  /// The Area to open the road to by itself, and that it has been.
  final String? routeTo;
  final VoidCallback? onRouted;

  /// Polls only while showing.
  final bool visible;
  final ValueChanged<String> onFocus;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        feed,
        ResponderTracker.instance.sharingFor,
      ]),
      builder: (context, _) {
        final going = ResponderTracker.instance.sharingFor.value;
        final underWay = [
          ...feed.active,
          for (final a in feed.elsewhere)
            if (a.active && (a.id == focus || a.id == going)) a,
        ];
        final live = [
          for (final a in underWay)
            if (a.live) a,
          for (final a in underWay)
            if (!a.live) a,
        ];
        final opened = feed.answered < asked ? focus : null;
        final shown = opened ?? liveFocus(live, focus)?.id;
        if (shown == null) {
          return SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Nobody knows until the lists are read (v2.0.16): without a
                // signal it said "Nothing under way", and loaded for ever.
                feed.loaded
                    ? TabHeader(
                        eyebrow: t('Live'),
                        title: t('Nothing under way'),
                      )
                    : TabHeader(eyebrow: feed.team, title: t('Live')),
                Expanded(
                  child: feed.loaded
                      ? EmptyState(
                          icon: AppIcons.localFireDepartment,
                          title: t('No incident is live'),
                          body: t('Accepted incidents show here.'),
                        )
                      : feed.error == null
                      ? const LoadingView()
                      : TabLoadError(
                          title: t("Couldn't load live incidents"),
                          onRetry: feed.load,
                        ),
                ),
              ],
            ),
          );
        }
        return LiveIncidentView(
          key: ValueKey(shown),
          areaId: shown,
          me: feed.me,
          api: feed.api,
          active: visible,
          others: live,
          onSwitch: onFocus,
          onChanged: feed.load,
          routeNow: shown == routeTo,
          onRouted: onRouted,
        );
      },
    );
  }
}

/// Which Area LIVE shows: the one asked for, else the one this phone is
/// sharing its location for, else the first.
AreaView? liveFocus(List<AreaView> live, String? focus) {
  if (live.isEmpty) return null;
  final mine = ResponderTracker.instance.sharingFor.value;
  for (final id in [focus, mine]) {
    for (final a in live) {
      if (a.id == id) return a;
    }
  }
  return live.first;
}

/// One live Area: the map with its units, and the sheet over it — status,
/// how many units are responding, the progress rail, each unit, the alarm
/// level, this coordinator's own response, and Mark fire out.
class LiveIncidentView extends StatefulWidget {
  const LiveIncidentView({
    super.key,
    required this.areaId,
    required this.me,
    required this.api,
    this.active = true,
    this.others = const [],
    this.onSwitch,
    this.onChanged,
    this.routeNow = false,
    this.onRouted,
    this.underBack = false,
  });

  final String areaId;
  final Map<String, dynamic> me;
  final ApiClient api;

  /// This coordinator has just said they are going: open the road there as
  /// soon as the incident is read, once ([onRouted]).
  final bool routeNow;
  final VoidCallback? onRouted;

  /// A Back arrow lies over its top left ([LiveIncidentScreen]): what it says
  /// at the top goes beside it.
  final bool underBack;

  /// Polls only while true.
  final bool active;

  /// Every Area under way, for the switcher.
  final List<AreaView> others;
  final ValueChanged<String>? onSwitch;

  /// Something here changed the Area (responded, fire out).
  final Future<void> Function()? onChanged;

  @override
  State<LiveIncidentView> createState() => _LiveIncidentViewState();
}

class _LiveIncidentViewState extends State<LiveIncidentView>
    with ShowsFire, TickerProviderStateMixin {
  late final MapFlight _flight = MapFlight(this);
  ApiClient get _api => widget.api;
  late final LiveRefresh _live = LiveRefresh([
    incidentChannel(widget.areaId),
  ], _load);
  late final MapFollow _follow = MapFollow()..makeRoom = _makeRoom;
  final ValueNotifier<double> _cover = ValueNotifier(0);

  /// Center (v1.12.62): a drawer pulled up over most of the map comes back
  /// to where it opens first, so there is room to show where you are.
  double? _makeRoom() {
    if (!_sheetSize.isAttached || _sheetSize.size <= _sheetStart + 0.05) {
      return null;
    }
    final lower = _sheetSize.sizeToPixels(_sheetSize.size - _sheetStart);
    _sheetSize.animateTo(
      _sheetStart,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
    return _cover.value - lower;
  }

  final ResponderTracker _tracker = ResponderTracker.instance;

  /// The details sheet, so its frozen grip can drag it.
  final DraggableScrollableController _sheetSize =
      DraggableScrollableController();
  Timer? _poll;

  /// The map, so Show on map can bring a resident who needs help into view.
  final MapController _mapController = MapController();

  /// What residents near the fire answered (backend v1.12.55): null until
  /// read, and on a server without it.
  RollCallView? _rollCall;

  /// The street each resident who asked for help is on, once looked up.
  final Map<String, String> _helpStreets = {};

  /// Who asked for help: only the team going is sent them, and only while
  /// the fire is live.
  List<HelpRequest> get _help => _over ? const [] : _rollCall?.help ?? const [];

  AreaView? _area;
  List<Map<String, dynamic>> _dispatches = const [];
  List<Map<String, dynamic>> _locations = const [];

  /// BFP: this Area's requests waiting on it. Whoever may ask: their own
  /// for this Area, newest first.
  List<AlarmRequest> _asks = const [];
  _Sending? _sending;
  bool get _busy => _sending != null;

  /// On scene: this organization's water, equipment and backup requests,
  /// newest first (Figma COO-11c, COO-20e).
  List<SentRequest> _requests = const [];

  /// Over the map for a few seconds: "Request sent to your Admin" (COO-20e),
  /// or news of this fire.
  final GlobalKey<TopBannerState> _top = GlobalKey();

  /// "What's burning?" has been asked on this screen: it opens by itself
  /// once, and after that waits for the red row to be tapped.
  bool _askedFireType = false;

  /// The road has been opened for [LiveIncidentView.routeNow].
  bool _routed = false;

  String get _myId => widget.me['id'] as String? ?? '';
  String? get _agency => widget.me['agency_type'] as String?;
  CoordinatorPowers get _powers => CoordinatorPowers.of(widget.me);

  AlarmRequest? get _myAsk => _asks.isEmpty ? null : _asks.first;

  Map<String, dynamic>? get _mine {
    for (final d in _dispatches) {
      if (d['responder_id'] == _myId && d['status'] == 'active') return d;
    }
    return null;
  }

  /// This coordinator, or anyone of their organization, is going or on scene
  /// (v1.12.63; 26 Nov 2026: answered "Info + 2 buttons"). Until then the
  /// panel offers I AM GOING and CLOSE, and nothing that acts on the fire.
  bool get _orgGoing {
    final org = widget.me['primary_org_id'] as String?;
    for (final d in _dispatches) {
      if (d['status'] != 'active') continue;
      if (d['responder_id'] == _myId) return true;
      if (org != null && d['organization_id'] == org) return true;
    }
    return false;
  }

  /// Fire out, or closed without one. LIVE drops such a fire once the lists
  /// are read; until then, behind "File the report now?" or opened from an
  /// alert, it says so and offers nothing that acts on a live one (v2.0.6).
  bool get _over => _area != null && !_area!.toDecide && !_area!.active;

  /// Not this organization's fire after all: back to the Queue.
  void _close([NavigatorState? from]) {
    final nav = from ?? Navigator.of(context);
    if (!CoordinatorShell.showQueue(nav)) nav.maybePop();
  }

  @override
  void initState() {
    super.initState();
    _load();
    _live.start();
    _schedule();
  }

  @override
  void didUpdateWidget(LiveIncidentView old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) {
      _schedule();
    } else if (widget.routeNow && !old.routeNow) {
      _load();
    }
  }

  void _schedule() {
    _poll?.cancel();
    if (!widget.active) return;
    _load();
    _poll = Timer.periodic(const Duration(seconds: 6), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    unawaited(_live.dispose());
    _flight.dispose();
    _follow.dispose();
    _cover.dispose();
    _sheetSize.dispose();
    _mapController.dispose();
    super.dispose();
  }

  @override
  String get fireShown => widget.areaId;

  /// Said over the map: a fire code is only a line in the sheet.
  @override
  bool onFireNews(FireNews news) {
    unawaited(_load());
    final top = _top.currentState;
    top?.news(news);
    return top != null;
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _api.getIncident(widget.areaId),
        _api.getDispatches(widget.areaId),
        _api
            .getResponderLocations(widget.areaId)
            .catchError((_) => <dynamic>[]),
        _alarmAsks().catchError((_) => <dynamic>[]),
        _api.getRollCall(widget.areaId).catchError((_) => null),
        _readRequests(),
      ]);
      if (!mounted) return;
      final roll = results[4] as Map<String, dynamic>?;
      final asked = results[5] as List<SentRequest>?;
      setState(() {
        if (asked != null) _requests = asked;
        _area = AreaView(results[0] as Map<String, dynamic>);
        _rollCall = roll == null ? null : RollCallView(roll);
        _dispatches = (results[1] as List).cast<Map<String, dynamic>>();
        _locations = (results[2] as List).cast<Map<String, dynamic>>();
        _asks = [
          for (final r
              in (results[3] as List).whereType<Map<String, dynamic>>())
            if (r['area_id'] == widget.areaId) AlarmRequest(r),
        ];
      });
      _syncSharing();
      _maybeAskFireType();
      _lookUpHelpStreets();
      if (widget.routeNow && !_routed) {
        _routed = true;
        widget.onRouted?.call();
        unawaited(_route());
      }
    } catch (_) {
      // Keep the last good picture; the next poll tries again.
    }
  }

  /// This organization's on-scene requests; null when there is nothing to
  /// ask yet or they could not be read (the tiles keep what they said).
  Future<List<SentRequest>?> _readRequests() async {
    // Until the first load, ask once; then only while on scene and going.
    if (_area case final a? when !a.onScene || !_orgGoing) return null;
    try {
      final rows = await _api.getIncidentRequests(widget.areaId);
      return [for (final r in rows) ?SentRequest.fromJson(r)];
    } catch (_) {
      return null;
    }
  }

  /// The on-scene grid (Figma COO-11c): this coordinator's organization is
  /// on scene, whether or not this coordinator went — a Medical Lead asks
  /// for backup for the unit there. The server takes requests from any of
  /// the organization's staff from then until fire out.
  bool _requestsOpen(AreaView area) => _orgGoing && area.status == 'arrived';

  /// What this coordinator may ask for: water to fire crews, the BFP ask
  /// to whoever may make it (BFP sets the level itself, from Alarm level),
  /// equipment and backup to everyone.
  List<FieldRequestType> get _requestTypes => [
    if (isFireCrew(_agency)) FieldRequestType.water,
    FieldRequestType.equipment,
    FieldRequestType.backup,
    if (_powers.requestsAlarm && !_powers.decidesAlarm)
      FieldRequestType.escalation,
  ];

  Map<FieldRequestType, String> get _requestMetas => {
    ...requestMetas(_requests, myId: _myId),
    if (_myAsk case final ask? when ask.waiting)
      FieldRequestType.escalation: t(
        'You asked for {alarmWord} · waiting for BFP',
        {'alarmWord': alarmWord(ask.level)},
      ),
  };

  Future<void> _recordWater(AreaView area) async {
    final saved = await recordUsedWater(
      context,
      api: _api,
      incidentId: widget.areaId,
      fire: area.centre,
    );
    if (saved) _top.currentState?.sent(t('Saved for the CIAR'));
  }

  /// A tile on the on-scene grid: the request sheet (COO-20, 20b, 20c), or
  /// the alarm escalation, which goes to BFP as from Alarm level.
  Future<void> _sendRequest(AreaView area, FieldRequestType type) async {
    if (type == FieldRequestType.escalation) return _alarm();
    final sent = await showRequestSheet(
      context,
      type: type,
      eyebrow: [
        '${area.name} — ${t('On scene')}',
        if (area.fireType case final fire?) t(fire.type.label),
      ].join(' · '),
      recipient: requestRecipientLine(),
      describeError: (e) => e is ApiException ? e.message : null,
      onSend: (request) async {
        await _api.sendFieldRequest(
          widget.areaId,
          kind: type.name,
          urgency: request.urgency!.name,
          amount: request.amount,
          equipment: request.equipment,
          backupAgency: request.agency?.agency,
        );
      },
    );
    if (sent == null || !mounted) return;
    _top.currentState?.sent(t('Request sent to your Admin'));
    unawaited(_load());
  }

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

  /// C11d: one resident who asked for help.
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
      onShowOnMap: at == null ? null : () => _showHelpOnMap(area, h, at),
      seenAt: seen == null ? null : clockText(seen),
    );
  }

  void _actedOn(HelpRequest h) {
    if (HelpAlertCard.actedOn.containsKey(h.key)) return;
    setState(() => HelpAlertCard.actedOn[h.key] = DateTime.now());
  }

  /// Show on map: the sheet lowers, and the map frames the resident and the
  /// fire.
  void _showHelpOnMap(AreaView area, HelpRequest h, LatLng at) {
    _actedOn(h);
    _follow.release();
    if (_sheetSize.isAttached) {
      _sheetSize.animateTo(
        _sheetMin,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    }
    final fire = area.centre;
    final size = MediaQuery.sizeOf(context);
    try {
      unawaited(
        _flight.fit(
          _mapController,
          CameraFit.coordinates(
            coordinates: [at, ?fire],
            padding: EdgeInsets.fromLTRB(
              48,
              MediaQuery.paddingOf(context).top + 72,
              48,
              size.height * _sheetMin + 48,
            ),
            maxZoom: 18,
          ),
          still: Motion.of(context).reduced,
        ),
      );
    } catch (_) {
      // No map on screen yet: nothing to move.
    }
  }

  /// On scene with nobody yet saying what is burning, and this coordinator
  /// is one of the units there: ask, once (PRD v14 §4.5.3, mandatory on
  /// arrival). The red row asks again for as long as it is unanswered.
  void _maybeAskFireType() {
    final area = _area;
    if (_askedFireType || !widget.active || area == null) return;
    if (!area.asksFireType || !area.onScene) return;
    if (area.fireType != null || _mine == null) return;
    if (!_powers.responds) return;
    // Only a fire team answers; a later one finds it answered.
    if (!area.mayAnswerFireType(StaffAccount.current)) return;
    _askedFireType = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ModalRoute.of(context)?.isCurrent != false) {
        _onSceneQuestion();
      }
    });
  }

  /// A fire team may decline this Area on scene (Figma COO-17, COO-21): the
  /// server takes it (v1.12.56), this coordinator is going, and nobody has
  /// said what is burning.
  bool _mayDecline(AreaView area) =>
      area.offersDecline &&
      _mine != null &&
      area.fireType == null &&
      area.mayAnswerFireType(StaffAccount.current);

  /// On scene with nothing yet said about the fire: "Is there a fire?"
  /// (COO-17) first, unless this coordinator already said there is; then
  /// what is burning (COO-18), or the decline report (COO-21).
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
    final street = (await placeOf(area)).street;
    return street == null ? area.name : t('Near {street}', {'street': street});
  }

  /// The decline report (COO-21, 21v, 21b); true once the incident is
  /// closed as declined.
  Future<bool> _openDecline(AreaView area) async {
    final place = await placeOf(area);
    if (!mounted) return false;
    return openDeclineReport(
      context,
      area: area,
      api: _api,
      street: place.street,
      place: place.line,
      toQueue: true,
    );
  }

  /// Declined from Live: the incident is closed (COO-21c), so back to the
  /// Queue, as its button says. LIVE drops a closed incident as soon as it
  /// hears, often under the decline report itself, so nothing here may wait
  /// for this State to be [mounted].
  Future<void> _declineHere(AreaView area) async {
    final nav = Navigator.of(context);
    final changed = widget.onChanged;
    if (!await _openDecline(area)) return;
    _close(nav);
    await changed?.call();
  }

  /// C18: what is burning, asked and saved.
  Future<void> _pickFireType() async {
    final area = _area;
    if (area == null) return;
    _askedFireType = true;
    if (await askFireType(context, api: _api, area: area)) {
      await widget.onChanged?.call();
    }
    await _load();
  }

  /// The alarm requests the Alarm level row speaks of ([_asks]). Asked,
  /// answered or taken back on any phone, they reach this screen over the
  /// Area's channel, which reloads it.
  Future<List<dynamic>> _alarmAsks() {
    if (_powers.decidesAlarm) {
      return _api.getAlarmRequests(status: 'pending', areaId: widget.areaId);
    }
    if (_powers.requestsAlarm) {
      return _api.getMyAlarmRequests(areaId: widget.areaId);
    }
    return Future.value(const <dynamic>[]);
  }

  /// Share this phone's location while this coordinator is going, and stop
  /// when their response ends here.
  void _syncSharing() {
    final dispatchId = _mine?['id'] as String?;
    final live = _area?.live ?? false;
    if (dispatchId != null && live) {
      _tracker.start(incidentId: widget.areaId, dispatchId: dispatchId);
    } else if (_tracker.sharingFor.value == widget.areaId) {
      _tracker.stop();
    }
  }

  void _toast(String m, [ToastTone tone = ToastTone.error]) =>
      ScaffoldMessenger.of(context).toast(m, tone);

  /// Whether [call] went through; [ok] says so, unless what follows does.
  Future<bool> _act(
    _Sending what,
    Future<void> Function() call, [
    String? ok,
  ]) async {
    setState(() => _sending = what);
    var done = false;
    try {
      await call();
      done = true;
      if (mounted && ok != null) _toast(ok, ToastTone.success);
      await widget.onChanged?.call();
    } on ApiException catch (e) {
      if (mounted) _toast(e.message);
    } catch (_) {
      if (mounted) _toast(t('Could not do that. Check your connection.'));
    } finally {
      await _load();
      if (mounted) setState(() => _sending = null);
    }
    return done;
  }

  /// I am going, then the road there (COO-05, COO-09).
  Future<void> _go() async {
    final area = _area;
    if (area == null) return;
    final choice = await showFrameSheet<GoChoice>(
      context,
      builder: (_) => GoSheet(area: area, api: _api, alreadyAccepted: true),
    );
    if (choice == null || !choice.going || !mounted) return;
    final going = await _act(_Sending.going, () async {
      await _api.selfDispatch(widget.areaId, vehicleName: choice.unit);
      if (choice.unit != null) await GoSheet.remember(choice.unit!);
    });
    if (going && mounted) await _route();
  }

  /// I'm at the scene (Figma COO-17): a fire team says first whether there
  /// is a fire; anyone else is marked on scene, as before.
  Future<void> _arrived() async {
    final area = _area;
    if (area == null) return;
    if (_mayDecline(area)) {
      final where = await _nearStreet(area);
      if (!mounted) return;
      final choice = await showArrivalSheet(
        context,
        eyebrow: '$where · ${clockText(DateTime.now())}',
      );
      if (!mounted || choice == null) return;
      if (choice == ArrivalChoice.noFire) return _declineHere(area);
      ArrivalAnswers.thereIsAFire(area.id);
    }
    await _act(
      _Sending.arrived,
      () => _api.markArrived(widget.areaId),
      t('Marked on scene.'),
    );
  }

  /// "I can't go" (v2.0.17): the fire stays here, with "I am going" again.
  Future<void> _cannotGo(AreaView area) async {
    if (_busy || !await confirmCannotGo(context, area) || !mounted) return;
    await _act(
      _Sending.other,
      () => _api.withdraw(widget.areaId),
      t('You are no longer going.'),
    );
  }

  Future<void> _route() async {
    final area = _area;
    if (area == null) return;
    final mine = _mine;
    final going = area.live && mine != null && mine['arrived_at'] == null;
    final nav = Navigator.of(context);
    final changed = widget.onChanged;
    var declined = false;
    await openRouteToArea(
      context,
      area,
      choose: true,
      markArrived: going ? () => _api.markArrived(widget.areaId) : null,
      declineNoFire: going && _mayDecline(area)
          ? () async {
              declined = await _openDecline(area);
              return declined;
            }
          : null,
    );
    if (declined) {
      _close(nav);
      await changed?.call();
      return;
    }
    if (mounted) await _load();
  }

  /// C12 — confirm, then fire out, for who can't hold the button: a screen
  /// reader, a keyboard. Everyone else holds it ([_fireOut], v2.0.9).
  Future<void> _askFireOut() async {
    final area = _area;
    if (area == null) return;
    final units = _units().map((u) => u.name).toList();
    final yes = await showFrameSheet<bool>(
      context,
      builder: (context) => SheetFrame(
        children: [
          SheetTitles(
            eyebrow: t('Confirm · can\'t be undone'),
            title: t('Mark {name} fire out?', {'name': area.name}),
            body: units.isEmpty
                ? t(
                    'Everyone responding stands down. The incident waits in '
                    'To file for your post-incident report.',
                  )
                : units.length == 1
                ? t(
                    '{unit} stands down. The incident waits in To file for '
                    'your post-incident report.',
                    {'unit': units.single},
                  )
                : t(
                    '{units} stand down. The incident waits in To file for '
                    'your post-incident report.',
                    {'units': andList(units)},
                  ),
          ),
          const SizedBox(height: 16),
          AppButton(
            t('Yes, mark fire out'),
            run: true,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 10),
          AppButton.secondary(
            t('Not yet, keep it live'),
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
    if (yes == true && mounted) await _fireOut();
  }

  /// The report is offered straight after.
  Future<void> _fireOut() async {
    final area = _area;
    if (area == null) return;
    setState(() => _sending = _Sending.fireOut);
    try {
      await _api.resolveIncident(widget.areaId);
      if (_tracker.sharingFor.value == widget.areaId) await _tracker.stop();
      if (!mounted) return;
      await offerPostIncidentReport(
        context,
        areaId: widget.areaId,
        designation: area.designation,
        api: _api,
      );
      await widget.onChanged?.call();
    } on ApiException catch (e) {
      if (mounted) _toast(e.message);
    } catch (_) {
      if (mounted) _toast(t('Could not mark fire out. Check your connection.'));
    } finally {
      if (mounted) setState(() => _sending = null);
    }
  }

  /// BFP: this Area's requests, in BFP's queue. Whoever may ask: ask BFP to
  /// raise the alarm, or change or take back what they asked.
  Future<void> _alarm() async {
    final area = _area;
    if (area == null) return;
    if (_powers.decidesAlarm) {
      // BFP raises the level itself (v1.12.49); the requests waiting on it
      // are a tap away.
      final raise = await showFrameSheet<AlarmAsk>(
        context,
        builder: (_) => AlarmAskSheet(
          area: area,
          bfp: true,
          requestsWaiting: _asks.where((r) => r.waiting).length,
        ),
      );
      if (raise == null || !mounted) return;
      if (raise.openRequests) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                BfpAlarmRequestsScreen(api: _api, areaId: widget.areaId),
          ),
        );
        await _load();
        return;
      }
      final level = raise.level;
      if (level == null) return;
      await _act(
        _Sending.other,
        () => _api.raiseAlarm(
          areaId: widget.areaId,
          alarmLevel: level,
          notes: raise.why,
        ),
        t('Raised to {alarmWord}.', {'alarmWord': alarmWord(level)}),
      );
      return;
    }
    final waiting = _myAsk != null && _myAsk!.waiting ? _myAsk : null;
    final ask = await showFrameSheet<AlarmAsk>(
      context,
      builder: (_) => AlarmAskSheet(area: area, waiting: waiting),
    );
    if (ask == null || !mounted) return;
    final level = ask.level;
    if (level == null) {
      if (waiting == null) return;
      await _act(
        _Sending.other,
        () => _api.cancelAlarmRequest(waiting.id),
        t('Escalation taken back.'),
      );
      return;
    }
    await _act(
      _Sending.other,
      () => _api.createAlarmRequest(
        areaId: widget.areaId,
        alarmLevel: level,
        justification: ask.why,
      ),
      t('Asked BFP for {alarmWord}.', {'alarmWord': alarmWord(level)}),
    );
  }

  /// What the Alarm level row says under its title.
  String _alarmLine(AreaView area) {
    if (_powers.decidesAlarm) {
      final n = _asks.where((r) => r.waiting).length;
      return switch (n) {
        0 => t('Set by BFP · nothing waiting on you'),
        1 => t('1 escalation waiting on you'),
        _ => t('{n} escalations waiting on you', {'n': n}),
      };
    }
    if (!_powers.requestsAlarm) return t('Set by BFP');
    final ask = _myAsk;
    final at = ask?.answeredAt;
    final when = at == null ? '' : ' ${agoText(at)}';
    return switch (ask?.status) {
      'pending' => t('You asked for {alarmWord} · waiting for BFP', {
        'alarmWord': alarmWord(ask!.level),
      }),
      'approved' when ask!.level == area.alarmLevel => t(
        'BFP set {alarmWord}{when}, as you asked',
        {'alarmWord': alarmWord(ask.level), 'when': when},
      ),
      'rejected' => t('BFP declined {alarmWord}{when}{value}', {
        'alarmWord': alarmWord(ask!.level),
        'when': when,
        'value': ask.notes == null ? '' : ': ${ask.notes}',
      }),
      _ => t('Set by BFP · ask them to raise it'),
    };
  }

  /// C06 — straight to the reject sheet: why, then reject. The Area's
  /// details are their own row ([_details]).
  Future<void> _reject() async {
    final area = _area;
    if (area == null) return;
    List<Map<String, dynamic>> reports;
    try {
      reports = (await _api.getIncidentReports(
        widget.areaId,
      )).cast<Map<String, dynamic>>();
    } catch (_) {
      reports = const [];
    }
    if (!mounted) return;
    final seen = math.max(area.reports, reports.length);
    final choice = await showFrameSheet<RejectChoice>(
      context,
      builder: (_) => RejectSheet(area: area, reports: reports),
    );
    if (choice == null || !mounted) return;
    await _act(
      _Sending.other,
      () => _api.rejectIncident(
        widget.areaId,
        choice.reason,
        prank: choice.prank,
        serious: choice.serious,
        reportsSeen: seen,
      ),
      choice.prank
          ? t('{name} rejected as a prank. The reporter gets a strike.', {
              'name': area.name,
            })
          : t('{name} rejected.', {'name': area.name}),
    );
  }

  /// Take Under control back, once asked (v1.12.60).
  Future<void> _withdrawControl(AreaView area) async {
    final yes = await confirmWithdrawUnderControl(context, fire: area.name);
    if (!yes || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    String said;
    var tone = ToastTone.error;
    try {
      await _api.withdrawUnderControl(area.id);
      said = t('Under control withdrawn.');
      tone = ToastTone.success;
    } on ApiException catch (e) {
      said = e.message;
    } catch (_) {
      said = t('That did not go through. Check your signal.');
    }
    if (!mounted) return;
    messenger.toast(said, tone);
    await _load();
  }

  /// This incident's fire codes: pressed by Fire Volunteer and BFP
  /// coordinators, read by everyone else.
  Future<void> _codes() async {
    final area = _area;
    if (area == null) return;
    await showFrameSheet<void>(
      context,
      builder: (_) => FireCodesSheet(
        api: _api,
        area: area,
        presses: _powers.pressesCodes,
        declares: _powers.declaresUnderControl,
      ),
    );
    if (mounted) await _load();
  }

  /// The Area's details — where it is, how sure, the summary, every report.
  Future<void> _details() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            AreaDecisionScreen(areaId: widget.areaId, me: widget.me, api: _api),
      ),
    );
    if (changed == true) await widget.onChanged?.call();
    await _load();
  }

  // -------------------------------------------------------------- units ---
  List<_Unit> _units() {
    // By organization and vehicle: two may each have a "Tanker 1", and were
    // one truck that jumped from street to street (v2.0.17).
    final groups = <({Object? org, String name}), List<Map<String, dynamic>>>{};
    for (final d in _dispatches) {
      if (d['status'] != 'active') continue;
      final vehicle = (d['vehicle_name'] as String?)?.trim();
      final name = vehicle == null || vehicle.isEmpty
          ? ((d['responder_name'] as String?)?.trim() ?? t('Responder'))
          : vehicle;
      groups
          .putIfAbsent((org: d['organization_id'], name: name), () => [])
          .add(d);
    }
    final byResponder = {
      for (final l in _locations) l['responder_id'] as String?: l,
    };
    final names = [for (final unit in groups.keys) unit.name];
    String say(String name, Map<String, dynamic> one) {
      final org = (one['organization_name'] as String?)?.trim();
      final alone = names.where((n) => n == name).length == 1;
      return alone || org == null || org.isEmpty ? name : '$name, $org';
    }

    return [
      for (final MapEntry(key: unit, value: crew) in groups.entries)
        _Unit(
          name: say(unit.name, crew.first),
          crew: crew,
          fix: _newestFix([
            for (final d in crew) ?byResponder[d['responder_id']],
          ]),
        ),
    ];
  }

  static Map<String, dynamic>? _newestFix(List<Map<String, dynamic>> fixes) {
    Map<String, dynamic>? best;
    for (final f in fixes) {
      final at = parseTime(f['captured_at']);
      final bestAt = best == null ? null : parseTime(best['captured_at']);
      if (best == null ||
          (at != null && bestAt != null && at.isAfter(bestAt))) {
        best = f;
      }
    }
    return best;
  }

  // ------------------------------------------------------------- build ---
  @override
  Widget build(BuildContext context) {
    final area = _area;
    final centre = area?.centre;
    if (area == null || centre == null) {
      // The map's place, then the sheet's, as they will be.
      return const LoadingView(scrollable: false);
    }
    final units = _units();
    return Stack(
      children: [
        Positioned.fill(child: _map(centre, units)),
        const MapVeil(),
        if (widget.others.length > 1)
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.only(left: 16, top: 8),
              child: FilterChips(
                options: [for (final a in widget.others) a.name],
                selected: area.name,
                onSelect: (name) {
                  for (final a in widget.others) {
                    if (a.name == name) widget.onSwitch?.call(a.id);
                  }
                },
              ),
            ),
          ),
        DraggableScrollableSheet(
          controller: _sheetSize,
          initialChildSize: _sheetStart,
          minChildSize: _sheetMin,
          maxChildSize: _sheetMax,
          builder: (context, scroll) =>
              MapCover(cover: _cover, child: _sheet(area, units, scroll)),
        ),
        Positioned(
          top: MediaQuery.paddingOf(context).top + (widget.underBack ? 16 : 8),
          left: widget.underBack ? 16 + 48 + 8 : 24,
          right: 24,
          child: TopBanner(key: _top),
        ),
      ],
    );
  }

  Widget _map(LatLng centre, List<_Unit> units) {
    // Framed 300 m around the Area in the strip the sheet leaves open, so
    // the fire and the units nearing it are in view rather than under the
    // sheet (six radii since the radius became 50 m).
    final size = MediaQuery.sizeOf(context);
    const geo = Distance();
    final area = LatLngBounds(
      geo.offset(centre, kAreaRadiusMetres * 6, 315),
      geo.offset(centre, kAreaRadiusMetres * 6, 135),
    );
    return AppMap(
      controller: _mapController,
      center: centre,
      zoom: 15.5,
      fit: CameraFit.bounds(
        bounds: area,
        padding: EdgeInsets.fromLTRB(
          24,
          MediaQuery.paddingOf(context).top + 24,
          24,
          size.height * _sheetStart + 16,
        ),
      ),
      follow: _follow,
      children: [
        MapTiles.layer(light: context.pal.isLight),
        CircleLayer(
          circles: [
            MapAreas.incidentRadius(
              context.pal,
              centre,
              metres: kAreaRadiusMetres,
            ),
          ],
        ),
        FireRipple(centres: [centre]),
        MarkerLayer(
          rotate: true,
          markers: [
            for (final u in units)
              if (u.at != null)
                Marker(
                  point: u.at!,
                  width: MapMarker.target,
                  height: MapMarker.target,
                  child: MapMarker(kind: MapMarkerKind.unit, label: u.name),
                ),
            // Residents who asked for help (backend v1.12.55).
            for (final h in _help)
              if (h.at case final at?)
                Marker(
                  point: at,
                  width: MapMarker.target,
                  height: MapMarker.target,
                  child: MapMarker(
                    kind: MapMarkerKind.help,
                    label: t('Citizen needs help'),
                  ),
                ),
            // Last, so a truck parked at the fire never hides it.
            Marker(
              point: centre,
              width: MapMarker.target,
              height: MapMarker.target,
              child: MapMarker(
                kind: MapMarkerKind.incident,
                label: _area!.name,
                selected: true,
                live: true,
              ),
            ),
          ],
        ),
        YouAreHereLayer(follow: _follow, cover: _cover),
        MapLocationButtons(
          follow: _follow,
          alignment: Alignment.topRight,
          padding: EdgeInsets.only(
            top: MediaQuery.paddingOf(context).top + 64,
            right: 16,
          ),
        ),
        MapTiles.attribution(),
      ],
    );
  }

  Widget _sheet(AreaView area, List<_Unit> units, ScrollController scroll) {
    final pal = context.pal;
    final accepted = area.at('verified_at');
    final mine = _mine;
    final going = units.length;
    final over = _over;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(AppRadius.sheet),
      ),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 9, sigmaY: 9),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: pal.glassStrong,
            border: Border(top: BorderSide(color: pal.line)),
          ),
          // The grip is frozen above the list: the rows scroll under it.
          child: Column(
            children: [
              SheetGrip(
                sheet: _sheetSize,
                minSize: _sheetMin,
                maxSize: _sheetMax,
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 12),
              ),
              Expanded(
                child: ListView(
                  controller: scroll,
                  padding: EdgeInsets.fromLTRB(
                    24,
                    0,
                    24,
                    MediaQuery.paddingOf(context).bottom + 24,
                  ),
                  children: [
                    AlarmStatusBanner(
                      area.alarm,
                      staff: true,
                      compact: true,
                      spacing: 12,
                      action:
                          _powers.declaresUnderControl &&
                              area.alarm.situation == FireSituation.underControl
                          ? t('Withdraw')
                          : null,
                      onAction: _busy ? null : () => _withdrawControl(area),
                    ),
                    Row(
                      children: [
                        LifecycleChip(area.status),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            [
                              area.name,
                              if (accepted != null)
                                t('accepted {agoText}', {
                                  'agoText': agoText(accepted),
                                }),
                            ].join(' · '),
                            textAlign: TextAlign.right,
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            style: context.type.caption.copyWith(
                              color: pal.label,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Cautions(area, padding: const EdgeInsets.only(top: 12)),
                    // A resident near the fire who needs help comes
                    // first (Figma C11d): where they are, how to call.
                    for (final h in _help) ...[
                      const SizedBox(height: 12),
                      _helpCard(area, h),
                    ],
                    const SizedBox(height: 12),
                    Semantics(
                      header: true,
                      child: Text(
                        kAfterFireOut.contains(area.status)
                            ? t('FIRE OUT')
                            : over
                            ? t('Closed').toUpperCase()
                            : going == 0
                            ? t('NOBODY GOING YET')
                            : going == 1
                            ? t('1 UNIT RESPONDING')
                            : t('{going} UNITS RESPONDING', {'going': going}),
                        style: context.type.title,
                      ),
                    ),
                    if (routingLabel(
                          area.raw,
                          agency: _agency,
                          orgId: widget.me['primary_org_id'] as String?,
                        )
                        case final routed?) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Tag(routed, color: pal.ok, dot: true),
                      ),
                    ],
                    const SizedBox(height: 12),
                    LifecycleRail(status: area.status),
                    const SizedBox(height: 12),
                    // What residents near the fire answered (Figma C11c).
                    if (_rollCall case final roll? when roll.any && !over) ...[
                      SafetyRollCallStrip(
                        title: t('Safety roll call · 100 m'),
                        rollCall: roll.counts,
                        updated: switch (roll.updatedAt) {
                          final at? => t('Updated {time}', {
                            'time': clockText(at),
                          }),
                          null => null,
                        },
                      ),
                      const SizedBox(height: 12),
                    ],
                    // On scene: what is burning, asked until answered.
                    if (area.onScene && area.asksFireType && !over) ...[
                      FireTypeRow(
                        area: area,
                        onPick:
                            _powers.responds &&
                                _orgGoing &&
                                area.mayAnswerFireType(StaffAccount.current)
                            ? _pickFireType
                            : null,
                      ),
                      const SizedBox(height: 12),
                    ],
                    // Water, equipment, backup and the BFP ask, once this
                    // organization is on scene (Figma COO-11c).
                    if (_requestsOpen(area)) ...[
                      FieldActions(
                        fireType: area.fireType,
                        types: _requestTypes,
                        metas: _requestMetas,
                        lockedNote: area.mayAnswerFireType(StaffAccount.current)
                            ? null
                            : t(
                                'Requests unlock once a fire crew says what is burning.',
                              ),
                        onRequest: (type) => _sendRequest(area, type),
                      ),
                      const SizedBox(height: 12),
                      // The server takes this only from whoever went.
                      if (isFireCrew(_agency) && _mine != null) ...[
                        UsedWaterRow(onTap: () => _recordWater(area)),
                        const SizedBox(height: 12),
                      ],
                    ],
                    // Alarm level and fire codes act on the fire: an
                    // organization that is not going sees them once it is.
                    // BFP raises the alarm from anywhere.
                    if (!over &&
                        (!_powers.responds ||
                            _orgGoing ||
                            _powers.decidesAlarm)) ...[
                      ListRow(
                        // Red while a request waits: on BFP to answer, or on BFP
                        // for the coordinator who asked.
                        leading: IconPlate(
                          AppIcons.warning,
                          tint: _asks.any((r) => r.waiting) ? pal.live : null,
                        ),
                        title: t('Alarm level'),
                        subtitle: _alarmLine(area),
                        trailing: RowValue(alarmWord(area.alarmLevel)),
                        chevron: _powers.requestsAlarm || _powers.decidesAlarm,
                        onTap:
                            _busy ||
                                !(_powers.requestsAlarm || _powers.decidesAlarm)
                            ? null
                            : _alarm,
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (!_powers.responds || _orgGoing) ...[
                      // The fire codes, for this incident only (v1.12.56: they
                      // were a tab of their own, tied to whichever fire LIVE
                      // showed).
                      ListRow(
                        leading: const IconPlate(AppIcons.gridView),
                        title: t('Fire codes'),
                        // The latest press, when there is one (v1.12.58).
                        subtitle: area.fireCodes.isNotEmpty
                            ? codeLine(area.fireCodes.first)
                            : _powers.pressesCodes
                            ? t('Press one to record it on this incident')
                            : t('What each code means'),
                        chevron: true,
                        onTap: _codes,
                      ),
                      const SizedBox(height: 12),
                    ],
                    ListRow(
                      leading: const IconPlate(AppIcons.description),
                      title: t('Incident details'),
                      subtitle: t(
                        'Where it is, confidence, summary and reports',
                      ),
                      chevron: true,
                      onTap: _details,
                    ),
                    const SizedBox(height: 12),
                    if (_powers.responds && !over)
                      ..._myActions(area, mine)
                    else if (!over) ...[
                      // Directions only: nothing is recorded, as on a responder's
                      // Area before they go.
                      AppButton(
                        t('Route to the fire'),
                        run: true,
                        icon: AppIcons.directions,
                        onPressed: _route,
                      ),
                      const SizedBox(height: 10),
                    ],
                    // Residents within 100 m say it looks out (Figma
                    // C11c): a signal for whoever marks fire out.
                    if (_powers.marksFireOut &&
                        _orgGoing &&
                        area.onScene &&
                        (_rollCall?.fireOutVotes ?? 0) > 0) ...[
                      FireOutSignalCard(
                        votes: _rollCall!.fireOutVotes,
                        window: t('within 100 m in the last {minutes} min', {
                          'minutes': _rollCall!.fireOutWindowMinutes,
                        }),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_powers.marksFireOut && _orgGoing && !over) ...[
                      HoldButton(
                        t('Hold for fire out'),
                        key: const ValueKey('hold-for-fire-out'),
                        busy: _sending == _Sending.fireOut,
                        onHeld: _busy ? null : _fireOut,
                        onAsk: _askFireOut,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        t("Everyone stands down. This can't be undone."),
                        textAlign: TextAlign.center,
                        style: context.type.detail.copyWith(color: pal.label),
                      ),
                    ],
                    if (_powers.rejects &&
                        (area.status == 'en_route' ||
                            area.status == 'verified'))
                      Center(
                        child: TextLink(
                          t('Reject this incident'),
                          color: pal.live,
                          onTap: _reject,
                        ),
                      ),
                    if (!_powers.coordinates && !over)
                      InlineAlert(
                        body: t(
                          'You can follow this incident and get directions to '
                          'it. Fire Volunteer and BFP teams run the response.',
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _myActions(AreaView area, Map<String, dynamic>? mine) {
    if (mine == null) {
      return [
        AppButton(
          t('I am going'),
          run: true,
          busy: _sending == _Sending.going,
          onPressed: _busy ? null : _go,
        ),
        const SizedBox(height: 10),
        if (!_orgGoing) ...[
          AppButton.secondary(t('Close'), onPressed: _busy ? null : _close),
          const SizedBox(height: 10),
        ],
      ];
    }
    // Their own arrival, whoever else is there (v2.0.17).
    final underWay = mine['arrived_at'] == null;
    return [
      if (underWay) ...[
        AppButton(
          t('Mark arrived'),
          run: true,
          busy: _sending == _Sending.arrived,
          onPressed: _busy ? null : _arrived,
        ),
        const SizedBox(height: 10),
      ],
      AppButton.secondary(
        t('Route to the fire'),
        icon: AppIcons.directions,
        onPressed: _route,
      ),
      if (underWay) ...[
        const SizedBox(height: 4),
        Center(
          child: TextLink(
            t("I can't go"),
            color: context.pal.textSoft,
            onTap: () => _cannotGo(area),
          ),
        ),
        const SizedBox(height: 4),
      ] else
        const SizedBox(height: 10),
    ];
  }
}

class _Unit {
  _Unit({required this.name, required this.crew, required this.fix});

  final String name;
  final List<Map<String, dynamic>> crew;

  /// The crew's newest GPS fix, if any.
  final Map<String, dynamic>? fix;

  LatLng? get at {
    final f = fix;
    if (f == null) return null;
    return LatLng((f['lat'] as num).toDouble(), (f['lng'] as num).toDouble());
  }
}

/// LIVE for one Area, opened over everything (from a notification, when the
/// coordinator shell is not showing): the same view, with a Back.
class LiveIncidentScreen extends StatelessWidget {
  const LiveIncidentScreen({
    super.key,
    required this.areaId,
    required this.me,
    this.api,
  });

  final String areaId;
  final Map<String, dynamic> me;
  final ApiClient? api;

  @override
  Widget build(BuildContext context) => FullBleed(child: _fullScreen(context));

  /// The screen, filling a tablet (v1.12.43: maps full, the rest
  /// centred).
  Widget _fullScreen(BuildContext context) {
    return Scaffold(
      backgroundColor: context.pal.background,
      body: Stack(
        children: [
          LiveIncidentView(
            areaId: areaId,
            me: me,
            api: api ?? ApiClient(),
            underBack: true,
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: BackWell(),
            ),
          ),
        ],
      ),
    );
  }
}
