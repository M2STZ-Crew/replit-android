import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../alerts/fire_on_screen.dart';
import '../api/api_client.dart';
import '../api/last_answer.dart';
import '../api/tracking_socket.dart';
import '../location/live_position.dart';
import '../widgets/fire_ripple.dart';
import '../models/active_report.dart';
import '../models/report_reach.dart';
import '../models/resident_status.dart';
import '../models/responder_unit.dart';
import '../models/tracking.dart';
import '../theme.dart';
import '../widgets/fire_type_row.dart';
import '../widgets/coordinator_kit.dart';
import '../widgets/design.dart';
import '../widgets/sheet_grip.dart';
import '../widgets/map_flight.dart';
import '../widgets/map_layers.dart';
import '../widgets/map_tiles.dart';
import '../widgets/map_marker.dart';
import '../widgets/unit_groups.dart';
import 'area_detail_screen.dart' show kClusterRadiusMetres;
import 'directions_screen.dart';
import 'report_status_screen.dart';
import '../widgets/you_are_here.dart';
import '../widgets/app_icons.dart';
import '../i18n/fire_names.dart';
import '../i18n/i18n.dart';
import '../widgets/responsive_frame.dart';
import '../models/alarm_status.dart';
import '../widgets/alarm_status_banner.dart';
import '../widgets/app_map.dart';
import '../widgets/call_911.dart';
import '../widgets/no_connection.dart';
import '../widgets/toast.dart';
import '../widgets/whole_words.dart';

/// How much of the screen the sheet covers when open: the map keeps the top
/// 44%, where the fire and the trucks are framed.
const double _kSheetOpen = 0.56;

/// "10 Live tracking" from the REPLIT-OVERHAUL Figma — Track It Live: the
/// resident's own incident, followed live.
///
/// Reported → Verified → On the way → On scene → Fire out, as a labelled rail.
/// Once the incident is on the way, each responding unit is on the map as a
/// moving marker, and in the sheet as "Apollo · On the way · 850 m from the
/// fire". Deliberately no line between truck and fire: the truck's route is
/// its own business, and a drawn road would promise an arrival time nobody
/// computed.
///
/// Where it comes from. The server pushes a fresh snapshot over the socket
/// (`track:<areaId>`, see [TrackingSocket]) after every responder fix and
/// every status change. While the socket is down — no signal, the server
/// waking up — the screen polls GET /areas/{id}/tracking instead, so it never
/// freezes. GET /areas/{id} still supplies what the snapshot does not carry
/// (how many reports, when). The snapshot names units, never people: a
/// truck's name or "Unit 2", and its brigade. Someone who did not report this
/// incident — a neighbour opening it from an alert — is refused the snapshot
/// and sees the status without the trucks.
///
/// A position nobody has updated for a minute is not hidden but greyed and
/// labelled "location lost", and it keeps counting by itself: when a phone
/// goes quiet, no new snapshot arrives to say so.
///
/// Kept from before, below the frame's content, because both work: the way
/// to the nearest shelter, and "add more help" (POST /areas/{id}/
/// request-agencies). Left out on purpose: the frame's "I'm safe — stand
/// down" — no endpoint lets a resident withdraw a report, and a button that
/// looks like it calls off a truck but does not is the worst kind to ship
/// (§2.7.1).
class LiveUpdateScreen extends StatefulWidget {
  const LiveUpdateScreen({
    super.key,
    required this.areaId,
    required this.lat,
    required this.lng,
    this.alreadySelected = const [],
    this.api,
    this.feed,
  });

  final String areaId;

  /// Where the report was sent from.
  final double lat;
  final double lng;

  /// Agencies the citizen already asked for, as far as the caller knows. The
  /// server's record is read too; neither is offered again under "add more
  /// help".
  final List<String> alreadySelected;
  final ApiClient? api;

  /// Where live snapshots come from. The screen opens a [TrackingSocket] when
  /// none is given; tests give their own.
  final TrackingFeed? feed;

  @override
  State<LiveUpdateScreen> createState() => _LiveUpdateScreenState();
}

class _LiveUpdateScreenState extends State<LiveUpdateScreen>
    with WidgetsBindingObserver, ShowsFire, TickerProviderStateMixin {
  final MapFollow _follow = MapFollow();
  late final MapFlight _flight = MapFlight(this);
  final ValueNotifier<double> _cover = ValueNotifier(0);

  late final ApiClient _api = widget.api ?? ApiClient();
  late final TrackingFeed _feed = widget.feed ?? TrackingSocket(widget.areaId);
  StreamSubscription<Map<String, dynamic>>? _feedSub;
  Timer? _poll;
  int _ticks = 0;
  Map<String, dynamic>? _area;
  final LastAnswer _answers = LastAnswer();
  bool _loading = true;

  /// The status as last heard, from the snapshot or the area read.
  String? _rawStatus;
  TrackingSnapshot? _snap;

  /// The server will not show this account the units (it did not report
  /// this incident). The status still shows.
  bool _trackingDenied = false;

  final MapController _camera = MapController();
  bool _mapReady = false;

  /// The sheet: open at [_kSheetOpen] of the screen, or dragged down to its
  /// status line so the map is clear (DAWI "09 LIVE TRACKING").
  final DraggableScrollableController _sheetSize =
      DraggableScrollableController();

  /// The sheet's least size, and whether it is down at it (v1.12.61): the
  /// alarm is then a badge on the status line, the only line in view.
  double _peek = 0;
  bool _folded = false;

  /// The sheet's list, to bring the status line back into view as it folds.
  ScrollController? _list;

  /// Whether the camera has been moved to take in the trucks. Once only: after
  /// that the resident decides where the map looks.
  bool _framed = false;

  /// The one shelter on the map: the nearest open one (v1.12.56).
  Map<String, dynamic>? _shelter;
  double? _shelterMetres;

  /// Every open shelter, kept to pick the nearest again as the resident
  /// moves.
  List<Map<String, dynamic>> _sites = const [];

  /// Every agency already asked for on this incident. Null until the
  /// server has said, so "add more help" never flashes up with one that was
  /// added on an earlier visit and then takes it away again.
  Set<String>? _asked;

  List<ResponderUnit> get _available => [
    for (final u in kResponderUnits)
      if (!(_asked ?? const {}).contains(u.key)) u,
  ];
  final Set<String> _extra = {};
  bool _adding = false;

  LatLng get _from => LatLng(widget.lat, widget.lng);

  LatLng? get _centre {
    final snap = _snap;
    if (snap != null) return snap.centre;
    final lat = (_area?['centroid_lat'] as num?)?.toDouble();
    final lng = (_area?['centroid_lng'] as num?)?.toDouble();
    return lat == null || lng == null ? null : LatLng(lat, lng);
  }

  String get _status => residentStatus(_rawStatus);
  int get _reports => (_area?['report_count'] as num?)?.toInt() ?? 0;

  /// The units to draw. The server sends none outside On the way and On scene.
  List<TrackedUnit> get _units =>
      _trackingDenied ? const [] : (_snap?.units ?? const []);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _feedSub = _feed.snapshots.listen(_onSnapshot);
    _feed.live.addListener(_rebuild);
    _feed.denied.addListener(_onFeedDenied);
    _feed.start();
    _sheetSize.addListener(_onSheetMoved);
    // Where the resident is now, for the nearest shelter as they move.
    LivePosition.instance.acquire();
    LivePosition.instance.here.addListener(_pickNearestShelter);
    _load();
    _startPolling();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _feed.live.removeListener(_rebuild);
    _feed.denied.removeListener(_onFeedDenied);
    unawaited(_feedSub?.cancel());
    // The screen closes only the socket it opened; a feed handed in belongs
    // to whoever handed it in.
    if (widget.feed == null) unawaited(_feed.dispose());
    LivePosition.instance.here.removeListener(_pickNearestShelter);
    LivePosition.instance.release();
    _sheetSize.dispose();
    _flight.dispose();
    _camera.dispose();
    _follow.dispose();
    _cover.dispose();
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  String get fireShown => widget.areaId;

  /// The sheet says where the report is.
  @override
  bool onFireNews(FireNews news) {
    _tick(catchUp: true);
    return true;
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 6), (_) => _tick());
  }

  /// In the background there is nobody to show a truck to: close the socket
  /// and stop polling, and catch up at once on the way back.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _feed.pause();
      _poll?.cancel();
      _poll = null;
    } else if (state == AppLifecycleState.resumed && _poll == null) {
      if (!_trackingDenied) _feed.resume();
      _startPolling();
      _tick(catchUp: true);
    }
  }

  /// Every six seconds. With the socket live the snapshots arrive by
  /// themselves, so this only re-reads the area now and then and lets "last
  /// seen" count on. With it down, this is how the screen keeps moving.
  void _tick({bool catchUp = false}) {
    _ticks++;
    final live = _feed.live.value;
    if (!_trackingDenied && (!live || catchUp)) unawaited(_refreshTracking());
    if (_trackingDenied || catchUp || _ticks % (live ? 5 : 2) == 0) {
      unawaited(_refreshStatus());
    } else if (_units.isNotEmpty) {
      _rebuild();
    }
  }

  Future<void> _load() async {
    await Future.wait([
      _refreshStatus(),
      _refreshTracking(),
      _loadNearestShelter(),
      _loadAsked(),
    ]);
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _refreshTracking() async {
    if (_trackingDenied) return;
    final asked = _changes;
    try {
      _onSnapshot(await _api.getTracking(widget.areaId), asked: asked);
    } on ApiException catch (e) {
      if (e.statusCode == 403 || e.statusCode == 404) _deny();
    } catch (_) {
      // No signal: keep what is on screen, and say from when it is; the next
      // tick tries again.
      if (mounted) setState(_answers.missed);
    }
  }

  void _onFeedDenied() {
    if (_feed.denied.value) _deny();
  }

  void _deny() {
    if (_trackingDenied || !mounted) return;
    _feed.pause();
    setState(() => _trackingDenied = true);
  }

  void _onSnapshot(Map<String, dynamic> json, {int? asked}) {
    final snap = TrackingSnapshot.tryParse(json);
    if (snap == null || !mounted) return;
    _answers.came();
    setState(() {
      _snap = snap;
      _adopt(snap.status, asked: asked);
    });
    _frameOnce();
    _finishIfOver();
  }

  /// Whether this screen has handed the resident to the finished screen.
  bool _handedOver = false;

  /// The fire is out (or there was none, or the report was not confirmed) on
  /// the resident's own report in progress: take them straight to the report's
  /// finished screen,
  /// with its Done, rather than leave them to back out to find it
  /// ([ReportStatusScreen.showFinished]). A report already finished with —
  /// opened again from Your reports — just shows here as it ended.
  void _finishIfOver() {
    if (_handedOver || !mounted) return;
    final status = _status;
    if (status != 'fire_out' && !residentNoFire(status)) return;
    final report = ActiveReportStore.mine;
    if (report == null || report.areaId != widget.areaId) return;
    _handedOver = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ReportStatusScreen.showFinished(context, report, status, api: _api);
      }
    });
  }

  /// How often the status changed here: what a read that set out before the
  /// last time says is older than what is shown.
  int _changes = 0;

  /// Take a status from either source. A step back along the rail is one too
  /// (v2.0.17): the only crew can't come, and its stations are alerted again.
  /// The page went on saying "On the way". Not from a read that was [asked]
  /// for before the last change, though: it must not undo that when it lands.
  void _adopt(String? raw, {int? asked}) {
    if (raw == null || raw == _rawStatus) return;
    final next = kResidentRail.indexOf(residentStatus(raw));
    final now = kResidentRail.indexOf(residentStatus(_rawStatus));
    final back = _rawStatus != null && next >= 0 && now >= 0 && next < now;
    if (back && asked != null && asked != _changes) return;
    _changes++;
    _rawStatus = raw;
  }

  /// Bring the trucks into view the first time there are any to see.
  void _frameOnce() {
    final snap = _snap;
    final centre = _centre;
    if (!_mapReady || _framed || !mounted || snap == null || centre == null) {
      return;
    }
    final points = [
      centre,
      for (final u in _units)
        if (!snap.isStale(u)) u.position!,
    ];
    if (points.length < 2) return;
    _framed = true;
    // Someone who asked for themselves on the map keeps that.
    if (_follow.mode != FollowMode.free) return;
    try {
      unawaited(
        _flight.fit(
          _camera,
          _inView(points, maxZoom: 16.5),
          still: Motion.of(context).reduced,
        ),
      );
    } catch (_) {
      // A screen too small to frame into: the map stays on the fire.
    }
  }

  /// [points] in what the banner and the open sheet leave of the map.
  CameraFit _inView(List<LatLng> points, {required double maxZoom}) =>
      CameraFit.coordinates(
        coordinates: points,
        padding: EdgeInsets.fromLTRB(
          56,
          130,
          56,
          MediaQuery.sizeOf(context).height * _kSheetOpen + 40,
        ),
        maxZoom: maxZoom,
      );

  void _focus(TrackedUnit unit) {
    final at = unit.position;
    if (at == null || !_mapReady) return;
    _follow.release();
    // In the middle of what the drawer leaves in view (v1.12.62).
    unawaited(
      _flight.to(
        _camera,
        at,
        16.2,
        offset: Offset(0, -_cover.value / 2),
        still: Motion.of(context).reduced,
      ),
    );
  }

  /// "Hercules Fire Brigade · On the way · 850 m from the fire".
  String _unitLine(TrackedUnit u) {
    final snap = _snap!;
    final org = u.organization?.trim() ?? '';
    final String state;
    final at = u.position;
    if (at == null) {
      state = t('Waiting for its location');
    } else if (snap.isStale(u)) {
      final age = snap.ageOf(u);
      state = age == null
          ? t('Location lost')
          : t('Location lost · last seen {when}', {'when': _since(age)});
    } else {
      final d = metresBetween(at, snap.centre);
      state = d <= snap.arrivalRadiusMetres
          ? t('On scene')
          : t('On the way · {distance} from the fire', {
              'distance': formatDistance(d),
            });
    }
    return org.isEmpty ? state : '$org · $state';
  }

  static String _since(Duration d) {
    if (d.inMinutes < 1) return t('just now');
    if (d.inMinutes < 60) return t('{n} min ago', {'n': d.inMinutes});
    return t('{n} h ago', {'n': d.inHours});
  }

  /// What was asked for on this incident: at the SOS, and on any visit here
  /// since — the server appends those to the resident's own report.
  Future<void> _loadAsked() async {
    final asked = {...widget.alreadySelected};
    try {
      for (final raw in await _api.getMyReports()) {
        final r = raw as Map<String, dynamic>;
        if (r['area_id'] != widget.areaId) continue;
        asked.addAll([
          for (final a in (r['selected_agencies'] as List? ?? const [])) '$a',
        ]);
      }
    } catch (_) {
      // What the caller passed is all there is to go on.
    }
    if (mounted) setState(() => _asked = asked);
  }

  Future<void> _refreshStatus() async {
    final asked = _changes;
    try {
      final area = await _api.getArea(widget.areaId);
      if (!mounted) return;
      _answers.came();
      setState(() {
        _area = area;
        _adopt(
          residentStatus(
            area['status'] as String?,
            declinedAt: area['declined_at'],
          ),
          asked: asked,
        );
      });
      _finishIfOver();
    } catch (_) {
      // Keep the last known status.
      if (mounted) setState(_answers.missed);
    }
  }

  Future<void> _loadNearestShelter() async {
    try {
      _sites = (await _api.getEvacuationSites())
          .cast<Map<String, dynamic>>()
          .where(
            (s) =>
                s['latitude'] != null &&
                s['longitude'] != null &&
                s['is_active'] != false,
          )
          .toList();
      if (mounted) _pickNearestShelter();
    } catch (_) {
      // leave the shelter row out
    }
  }

  /// The one shelter this map shows (19 Nov 2026: "the evacuation centers
  /// bombarded the map so that the citizen cannot see where the firefighters
  /// are"): the nearest open one to the resident, else to the fire, else to
  /// where they reported. Redrawn only when it changes, or its distance by
  /// more than 25 m.
  void _pickNearestShelter() {
    if (!mounted || _sites.isEmpty) return;
    final from = LivePosition.instance.here.value ?? _centre ?? _from;
    Map<String, dynamic>? best;
    double? bestM;
    for (final s in _sites) {
      final m = const Distance().as(
        LengthUnit.Meter,
        from,
        LatLng(
          (s['latitude'] as num).toDouble(),
          (s['longitude'] as num).toDouble(),
        ),
      );
      if (bestM == null || m < bestM) {
        best = s;
        bestM = m;
      }
    }
    final was = _shelterMetres;
    if (identical(best, _shelter) &&
        was != null &&
        bestM != null &&
        (bestM - was).abs() <= 25) {
      return;
    }
    setState(() {
      _shelter = best;
      _shelterMetres = bestM;
    });
  }

  void _toast(String message, [ToastTone tone = ToastTone.error]) {
    ScaffoldMessenger.of(context).toast(message, tone);
  }

  /// In-app directions to the nearest shelter — a map with the route drawn
  /// on it, no external maps app.
  void _showMeTheWay() {
    final s = _shelter;
    if (s == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DirectionsScreen(
          destLat: (s['latitude'] as num).toDouble(),
          destLng: (s['longitude'] as num).toDouble(),
          destName: (s['name'] as String?) ?? t('Evacuation site'),
          originLat: widget.lat,
          originLng: widget.lng,
        ),
      ),
    );
  }

  /// Add more responders to THIS incident — no new photo, no unit picker.
  /// POST /areas/{id}/request-agencies appends the chosen agencies to the
  /// citizen's own report in this area, so dispatch can tell them.
  Future<void> _addMoreHelp() async {
    if (_extra.isEmpty) return;
    final extras = _extra.toList();
    setState(() => _adding = true);
    try {
      final result = await _api.requestAreaAgencies(widget.areaId, extras);
      final now = [
        ...extras,
        for (final a in (result['agencies'] as List? ?? const [])) '$a',
      ];
      // Remembered on the phone too, for the next time this screen opens.
      await ActiveReportStore.addAgencies(widget.areaId, now);
      if (!mounted) return;
      setState(() {
        _asked = {...?_asked, ...now};
        _extra.clear();
      });
      _refreshStatus();
      final names = extras.map(_titleFor).join(', ');
      _toast(t('Added: {names}.', {'names': names}), ToastTone.success);
    } on ApiException catch (e) {
      if (mounted) _toast(e.message);
    } catch (_) {
      if (mounted) {
        _toast(t('Could not add responders. Check your connection.'));
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  String _titleFor(String key) {
    for (final u in kResponderUnits) {
      if (u.key == key) return t(u.title);
    }
    return key;
  }

  /// What comes next, or, while no station has answered, that it is time to
  /// call 911 (v2.0.17).
  Widget _whatNext(String status, DateTime? reported) {
    final reach = status != 'reported' || reported == null
        ? null
        : reportReach(_area, sentAt: reported);
    if (reach == null || !reach.call911) {
      return InlineAlert(
        title: t('What happens next'),
        body: reach == ReportReach.ringing
            ? t('The fire stations are being alerted. Stay somewhere safe.')
            : _next(status),
      );
    }
    final nobody = reach == ReportReach.nobody;
    return InlineAlert(
      tone: AlertTone.danger,
      title: nobody ? t('Call 911 now') : t('No answer yet'),
      body: nobody
          ? t('RepLiT could not reach a fire station.')
          : t('No fire station has answered your report. Call 911 too.'),
      action: t('Call 911'),
      onAction: () => unawaited(call911(context)),
    );
  }

  String _next(String status) => switch (status) {
    'reported' => t(
      'Responders have your location and photo. Stay somewhere safe.',
    ),
    'verified' => t(
      'A responding organization is checking it. Stay somewhere safe.',
    ),
    'declined' => t(
      'Responders found no fire. Still see one? Report it again.',
    ),
    'en_route' => t(
      'Responders are on the way. Keep the street clear and stay somewhere '
      'safe.',
    ),
    'arrived' => t('Responders are at the fire. Follow their instructions.'),
    'fire_out' => t('Resolved. Thank you for reporting.'),
    'rejected' => t(
      'A coordinator could not confirm it. Still happening? Report again or '
      'call a hotline.',
    ),
    'merged' => t(
      'Joined to a neighbouring incident — the same responders have it.',
    ),
    _ => '',
  };

  // -------------------------------------------------------------- build ---
  /// Folded past half way, or opened again.
  void _onSheetMoved() {
    if (!mounted || !_sheetSize.isAttached) return;
    final folded = _sheetSize.size < (_peek + _kSheetOpen) / 2;
    if (folded == _folded) return;
    _folded = folded;
    void show() {
      if (!mounted) return;
      setState(() {});
      final list = _list;
      if (!_folded || list == null || !list.hasClients) return;
      if (list.offset > 0) list.jumpTo(0);
    }

    // The sheet can also say so while it is being built (a turned phone).
    final binding = SchedulerBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      binding.addPostFrameCallback((_) => show());
    } else {
      show();
    }
  }

  /// Folded down to its status line, or open again — the handle's tap.
  void _toggleSheet(double peek) {
    if (!_sheetSize.isAttached) return;
    final open = _sheetSize.size > (peek + _kSheetOpen) / 2;
    _sheetSize.animateTo(
      open ? peek : _kSheetOpen,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) => FullBleed(child: _fullScreen(context));

  /// The screen, filling a tablet (v1.12.43: maps full, the rest
  /// centred).
  Widget _fullScreen(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    // Folded, the sheet keeps its handle, "STATUS" and the status word in
    // view above the home indicator.
    final peek = ((112 + MediaQuery.paddingOf(context).bottom) / height).clamp(
      0.08,
      _kSheetOpen - 0.05,
    );
    _peek = peek;
    return Scaffold(
      backgroundColor: context.pal.background,
      body: Stack(
        children: [
          Positioned.fill(child: _map()),
          const Positioned.fill(child: IgnorePointer(child: _Vignette())),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 26, 24, 0),
                child: Row(
                  children: [
                    const BackWell(),
                    const SizedBox(width: 12),
                    Expanded(child: _banner()),
                  ],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DraggableScrollableSheet(
              controller: _sheetSize,
              initialChildSize: _kSheetOpen,
              minChildSize: peek,
              maxChildSize: _kSheetOpen,
              snap: true,
              builder: (context, scroll) =>
                  MapCover(cover: _cover, child: _sheet(scroll, peek)),
            ),
          ),
          if (_loading)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(
                minHeight: 2,
                backgroundColor: Colors.transparent,
              ),
            ),
        ],
      ),
    );
  }

  Widget _map() {
    final centre = _centre;
    final status = _status;
    final units = _units;
    return AppMap(
      controller: _camera,
      // Over the sheet, close enough to tell the fire from where it was
      // reported (Figma CIT-09), as on the incident's own page.
      fit: _inView([?centre, _from], maxZoom: 17.2),
      follow: _follow,
      onReady: () {
        _mapReady = true;
        _frameOnce();
      },
      children: [
        MapTiles.layer(light: context.pal.isLight),
        if (centre != null)
          CircleLayer(
            circles: [
              // DAWI "INCIDENT RADIUS | FIRE": the fire's coral.
              MapAreas.incidentRadius(
                context.pal,
                centre,
                metres: kClusterRadiusMetres,
              ),
            ],
          ),
        if (centre != null) FireRipple(centres: [centre]),
        MarkerLayer(
          rotate: true,
          markers: [
            // Where the report was sent from, under the fire: with one
            // report they are the same place.
            Marker(
              point: _from,
              width: 34,
              height: 34,
              child: Container(
                decoration: BoxDecoration(
                  color: context.pal.accent.withValues(alpha: 0.28),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: context.pal.accent,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: context.pal.surfaceSolid,
                      width: 3,
                    ),
                  ),
                ),
              ),
            ),
            if (_shelter case final s?)
              Marker(
                point: LatLng(
                  (s['latitude'] as num).toDouble(),
                  (s['longitude'] as num).toDouble(),
                ),
                width: MapMarker.target,
                height: MapMarker.target,
                child: MapMarker(
                  kind: MapMarkerKind.ofShelter(s),
                  label: (s['name'] as String?) ?? t('Evacuation site'),
                ),
              ),
            if (centre != null)
              Marker(
                point: centre,
                width: MapMarker.target,
                height: MapMarker.target,
                // The fire is the Incident kind; its status is the word on
                // the sheet, and it pulses while it is being responded to.
                child: MapMarker(
                  kind: MapMarkerKind.incident,
                  label: t('your report'),
                  live: const {
                    'reported',
                    'verified',
                    'en_route',
                    'arrived',
                  }.contains(status),
                ),
              ),
          ],
        ),
        // Above the fire and the resident, so a truck is never hidden under
        // them. No polyline: see the class comment.
        if (units.isNotEmpty && _snap != null)
          _UnitsLayer(units: units, snapshot: _snap!),
        YouAreHereLayer(follow: _follow, cover: _cover),
        MapLocationButtons(
          follow: _follow,
          alignment: const Alignment(1, -0.35),
        ),
        MapTiles.attribution(),
      ],
    );
  }

  /// The alarm status: the snapshot follows a raise at once, the slower
  /// area read adds who set it (v1.12.60).
  AlarmStatus _alarmStatus(String? status) {
    final read = AlarmStatus.of({...?_area, 'status': ?status});
    final snap = _snap;
    if (snap == null || !snap.hasAlarm) return read;
    return read.withLive(
      status: read.status,
      level: snap.alarmLevel,
      setAt: snap.alarmSetAt,
      underControlAt: snap.underControlAt,
    );
  }

  /// "Your report is live" — or, once it is over, what became of it.
  Widget _banner() {
    final status = _status;
    final over = residentOver(status);
    // Figma "Live banner" (Inline alert, Glass): glass strong under the
    // fire's wash, the selected edge, the red live dot and LIVE. Once it is
    // over (CIT-09B): plain glass, the default edge, a muted dot, CLOSED.
    final pal = context.pal;
    final tone = over ? pal.label : pal.accentInk;
    final closed = over && status != 'merged';
    final designation = fireNameOr(
      _area?['designation'] as String?,
      t('Your area'),
    );
    final shape = BorderRadius.circular(AppRadius.card);
    return ClipRRect(
      borderRadius: shape,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 9, sigmaY: 9),
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: over
                ? pal.glassStrong
                : Color.alphaBlend(pal.incidentTint, pal.glassStrong),
            borderRadius: shape,
            border: Border.all(color: over ? pal.lineStrong : pal.selectedEdge),
          ),
          child: Row(
            children: [
              if (over)
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: pal.muted,
                    shape: BoxShape.circle,
                  ),
                )
              else
                LiveDot(color: pal.live),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      closed
                          ? t('YOUR REPORT IS CLOSED')
                          : over
                          ? t('YOUR REPORT IS {status}', {
                              'status': residentWord(status).toUpperCase(),
                            })
                          : t('YOUR REPORT IS LIVE'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.type.cardTitleSm,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      designation,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: context.type.caption.copyWith(
                        color: context.pal.textSoft,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                closed
                    ? t('CLOSED')
                    : over
                    ? residentWord(status).toUpperCase()
                    : t('LIVE'),
                style: context.type.eyebrow.copyWith(color: tone),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The sheet's content. [scroll] is the draggable sheet's: pulling the list
  /// down from its top folds the whole sheet. The grab handle is frozen above
  /// the list: dragging it moves the sheet too, and a tap folds or opens it.
  Widget _sheet(ScrollController scroll, double peek) {
    final status = _status;
    final at = kResidentRail.indexOf(status);
    final reported = DateTime.tryParse('${_area?['reported_at']}')?.toLocal();
    final others = _reports > 0 ? _reports - 1 : 0;
    final alarm = _alarmStatus(status);
    final over = residentOver(status);
    // Figma CIT-09B: no fire — the rail, who saw it, a thank-you; nothing
    // about who is coming.
    final noFire = residentNoFire(status) || status == 'merged';
    final seen = _Row(
      tint: context.pal.accent,
      icon: AppIcons.groups,
      title: switch (others) {
        0 => t('No nearby citizens have confirmed yet'),
        1 => t('Seen by 1 nearby citizen'),
        _ => t('Seen by {n} nearby citizens', {'n': '$others'}),
      },
      line: t('Asked within 100 m of the fire'),
    );
    _list = scroll;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(AppRadius.sheet),
      ),
      child: BackdropFilter(
        // Figma CIT-09 status sheet: glass strong over a 9 px blur, a
        // subtle top edge, its rows solid cards.
        filter: ImageFilter.blur(sigmaX: 9, sigmaY: 9),
        child: Container(
          decoration: BoxDecoration(
            color: context.pal.glassStrong,
            border: Border(top: BorderSide(color: context.pal.line)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                SheetGrip(
                  sheet: _sheetSize,
                  minSize: peek,
                  maxSize: _kSheetOpen,
                  // The sheet snaps open or folded; so does a slow drag on
                  // its grip.
                  snapSizes: const [],
                  onTap: () => _toggleSheet(peek),
                  semanticsLabel: t('Fold or open the incident details'),
                  padding: const EdgeInsets.fromLTRB(24, 14, 24, 12),
                ),
                Expanded(
                  child: ListView(
                    controller: scroll,
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                    children: [
                      Eyebrow(t('Status'), color: context.pal.muted),
                      const SizedBox(height: 12),
                      if (_folded && alarm.known)
                        _statusWithAlarm(status, alarm)
                      else
                        // Figma CIT-09: the word, and when it was reported
                        // under it.
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (residentNoFire(status)
                                      ? t('No emergency found')
                                      : residentWord(status))
                                  .toUpperCase(),
                              style: context.type.heading2,
                            ),
                            if (residentNoFire(status)) ...[
                              const SizedBox(height: 4),
                              Text(_checkedLine(), style: context.type.caption),
                            ] else if (reported != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                t('Reported {when}', {'when': tAgo(reported)}),
                                style: context.type.caption,
                              ),
                            ],
                          ],
                        ),
                      NoConnection(
                        over ? null : _answers.lostSince,
                        padding: const EdgeInsets.only(top: 12),
                      ),
                      // What is burning, once the first fire team on scene
                      // says (v1.12.49).
                      if (_area?['fire_type'] != null) ...[
                        const SizedBox(height: 12),
                        ResidentFireTypeRow(area: _area),
                      ],
                      const SizedBox(height: 14),
                      if (residentNoFire(status))
                        _closedRail(status)
                      else
                        _rail(at),
                      if (noFire) ...[
                        const SizedBox(height: 20),
                        seen,
                        const SizedBox(height: 10),
                        InlineAlert(
                          body: status == 'merged'
                              ? _next(status)
                              : t(
                                  'Thank you for reporting. If you see fire '
                                  'here again, report it again.',
                                ),
                        ),
                      ],
                      // Between the stages and who acknowledged (v1.12.61;
                      // "put the alarm level between incident lifecycle
                      // and who acknowledge it").
                      if (!noFire &&
                          alarm.applies &&
                          (alarm.known || _area != null)) ...[
                        const SizedBox(height: 16),
                        AlarmStatusBanner(alarm, compact: true, spacing: 0),
                      ],
                      if (!noFire) ...[
                        ..._verified(),
                        ..._responders(status),
                        const SizedBox(height: 22),
                        _whatNext(status, reported),
                        const SizedBox(height: 10),
                        seen,
                      ],
                      if (!over && _shelter != null) ...[
                        const SizedBox(height: 10),
                        _Row(
                          tint: context.pal.ok,
                          icon: MapMarkerKind.ofShelter(_shelter!).glyph,
                          title:
                              (_shelter!['name'] as String?) ??
                              t('Evacuation site'),
                          line: [
                            if (_shelterMetres case final metres?)
                              t('Nearest open shelter · {distance}', {
                                'distance': formatDistance(metres),
                              })
                            else
                              t('Nearest open shelter'),
                            if (_shelter!['has_roof'] == false) t('No roof'),
                          ].join(' · '),
                          trailing: t('WAY'),
                          onTap: _showMeTheWay,
                        ),
                      ],
                      if (!residentOver(status) &&
                          _asked != null &&
                          _available.isNotEmpty)
                        ..._moreHelp(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The status line of a folded sheet: the alarm's badge in the time's
  /// place (answered "Small badge"). One line, as only one is in view: the
  /// status shrinks rather than push the badge out of it.
  Widget _statusWithAlarm(String status, AlarmStatus alarm) => LayoutBuilder(
    builder: (context, box) => Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                residentWord(status).toUpperCase(),
                style: context.type.heading2,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: box.maxWidth * 0.58),
          child: AlarmBadge(alarm),
        ),
      ],
    ),
  );

  /// The five steps, each named, the current one in full colour (Figma
  /// Lifecycle rail): PROGRESS and the step over the segments, so position
  /// and colour are never the only cue.
  Widget _rail(int at) {
    final pal = context.pal;
    final now = residentWord(at < 0 ? _status : kResidentRail[at]);
    return Semantics(
      label: at < 0
          ? residentWord(_status)
          : t('Step {n} of {of}: {step}', {
              'n': at + 1,
              'of': kResidentRail.length,
              'step': residentWord(kResidentRail[at]),
            }),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Eyebrow(t('Progress'), color: pal.label),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  now.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: context.type.subtitle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < kResidentRail.length; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: i <= at ? AppColors.gradientStart : pal.lineStrong,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < kResidentRail.length; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: WholeWords(
                    child: Text(
                      residentWord(kResidentRail[i]),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: i == at
                          ? context.type.labelSm.copyWith(
                              color: pal.onBackground,
                            )
                          : context.type.caption.copyWith(color: pal.label),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  /// "Checked 9:52 PM — no fire found. Resolved." (Figma CIT-09B): the time
  /// it was closed, when the server says.
  String _checkedLine() {
    final at = DateTime.tryParse(
      '${_area?['resolved_at'] ?? _area?['closed_at'] ?? _area?['updated_at']}',
    )?.toLocal();
    if (at == null) return t('No fire found');
    return t('Checked {time} — no fire found', {
      'time': TimeOfDay.fromDateTime(at).format(context),
    });
  }

  /// A report closed with no fire (Figma CIT-09B): Reported, Acknowledged,
  /// On route, then how it ended, in muted grey. A step is coral only if the
  /// incident reached it; declined on scene means the crew went.
  Widget _closedRail(String status) {
    final pal = context.pal;
    final went = status == 'declined';
    final snap = _snap;
    final area = _area;
    final done = [
      true,
      went ||
          area?['verified_at'] != null ||
          snap?.verifiedBy != null ||
          snap?.verifiedAt != null,
      went ||
          area?['en_route_at'] != null ||
          area?['dispatched_at'] != null ||
          _units.isNotEmpty,
    ];
    final labels = [
      t('Reported'),
      t('Acknowledged'),
      t('On route'),
      // The frame's own word for a unit's finding; elsewhere a resident reads
      // "No fire found".
      went ? t('Declined') : residentWord(status),
    ];
    final end = labels.last;
    return Semantics(
      label: t('Step {n} of {of}: {step}', {'n': 4, 'of': 4, 'step': end}),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Eyebrow(t('Progress'), color: pal.label),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  end.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: context.type.subtitle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < labels.length; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: i == labels.length - 1
                          ? pal.muted
                          : done[i]
                          ? AppColors.gradientStart
                          : pal.lineStrong,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < labels.length; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: WholeWords(
                    child: Text(
                      labels[i],
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: i == labels.length - 1
                          ? context.type.labelSm.copyWith(
                              color: pal.onBackground,
                            )
                          : context.type.caption.copyWith(color: pal.label),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  /// Which team verified the fire: "Hercules Fire Brigade". The team, never
  /// the person — the server sends no name.
  List<Widget> _verified() {
    final snap = _snap;
    final team = snap?.verifiedBy;
    if (_trackingDenied || snap == null || team == null) return const [];
    final at = snap.verifiedAt?.toLocal();
    return [
      const SizedBox(height: 18),
      _Row(
        tint: snap.verifiedByAgency == null
            ? context.pal.ok
            : context.pal.forAgency(snap.verifiedByAgency),
        icon: AppIcons.verified,
        title: t('Acknowledged by {team}', {'team': team}),
        line: at == null
            ? t('Seen and being checked')
            : t('Seen and being checked · {when}', {'when': tAgo(at)}),
      ),
    ];
  }

  /// Each responding unit, or — on the way but no position yet — a line
  /// saying the crew will appear.
  List<Widget> _responders(String status) {
    final snap = _snap;
    if (_trackingDenied || snap == null) return const [];
    final units = _units;
    if (units.isEmpty) {
      if (status != 'en_route') return const [];
      return [
        const SizedBox(height: 18),
        _Row(
          tint: context.pal.accent,
          icon: AppIcons.fireTruck,
          title: t('A crew is on the way'),
          line: t('You will see the truck here when it shares its location.'),
        ),
      ];
    }
    return [
      const SizedBox(height: 22),
      Eyebrow(t('Responders'), color: context.pal.muted),
      const SizedBox(height: 10),
      for (final u in units) ...[
        _Row(
          tint: snap.isStale(u)
              ? context.pal.muted
              : context.pal.forAgency(u.agency),
          icon: AppIcons.fireTruck,
          title: u.label,
          line: _unitLine(u),
          onTap: u.position == null ? null : () => _focus(u),
        ),
        const SizedBox(height: 10),
      ],
    ];
  }

  List<Widget> _moreHelp() {
    return [
      const SizedBox(height: 24),
      Eyebrow(t('Need more help?'), color: context.pal.accent),
      const SizedBox(height: 8),
      Text(
        t('Add another kind of responder. No new photo needed.'),
        style: context.type.bodySm,
      ),
      const SizedBox(height: 12),
      for (final u in _available) ...[
        AgencyCard(
          agency: u.key,
          label: t(u.title),
          selected: _extra.contains(u.key),
          onTap: () => setState(() {
            if (!_extra.remove(u.key)) _extra.add(u.key);
          }),
        ),
        const SizedBox(height: 8),
      ],
      const SizedBox(height: 6),
      AppButton.secondary(
        _extra.isEmpty ? t('Choose who to add') : t('Add more help'),
        height: 48,
        busy: _adding,
        onPressed: _adding || _extra.isEmpty ? null : _addMoreHelp,
      ),
    ];
  }
}

/// The responding units on the map, gliding from one fix to the next rather
/// than jumping five seconds at a time.
class _UnitsLayer extends StatefulWidget {
  const _UnitsLayer({required this.units, required this.snapshot});

  final List<TrackedUnit> units;
  final TrackingSnapshot snapshot;

  @override
  State<_UnitsLayer> createState() => _UnitsLayerState();
}

class _UnitsLayerState extends State<_UnitsLayer>
    with TickerProviderStateMixin {
  late final MapFlight _flight = MapFlight(this);
  late final AnimationController _glide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    value: 1,
  );
  final Map<String, LatLng> _from = {};
  final Map<String, LatLng> _to = {};

  @override
  void initState() {
    super.initState();
    _retarget();
  }

  @override
  void didUpdateWidget(_UnitsLayer old) {
    super.didUpdateWidget(old);
    _retarget();
  }

  @override
  void dispose() {
    _flight.dispose();
    _glide.dispose();
    super.dispose();
  }

  /// Start each marker from wherever it is drawn now, so a fix that lands
  /// mid-glide bends the path instead of snapping back.
  void _retarget() {
    final t = Curves.easeInOut.transform(_glide.value);
    final drawn = {for (final k in _to.keys) k: _at(k, t)};
    _from.clear();
    _to.clear();
    var moved = false;
    for (final u in widget.units) {
      final p = u.position;
      if (p == null) continue;
      final start = drawn[u.key] ?? p;
      _from[u.key] = start;
      _to[u.key] = p;
      moved = moved || start != p;
    }
    if (moved) {
      _glide.forward(from: 0);
    } else {
      _glide.value = 1;
    }
  }

  LatLng _at(String key, double t) {
    final a = _from[key]!;
    final b = _to[key]!;
    return LatLng(
      a.latitude + (b.latitude - a.latitude) * t,
      a.longitude + (b.longitude - a.longitude) * t,
    );
  }

  /// Trucks that would overlap at this zoom share one marker with their count
  /// (v1.12.7, [groupOnScreen]); they split again as the resident zooms in or
  /// the trucks spread out. Regrouped on every frame of the glide and every
  /// camera move — the layer reads the camera, so it rebuilds with it.
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _glide,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_glide.value);
        final camera = MapCamera.of(context);
        final placed = [
          for (final u in widget.units)
            if (_to.containsKey(u.key)) (unit: u, at: _at(u.key, t)),
        ];
        final groups = groupOnScreen([
          for (final p in placed) camera.latLngToScreenOffset(p.at),
        ]);
        return MarkerLayer(
          rotate: true,
          markers: [
            for (final g in groups)
              g.length == 1
                  ? _single(context, placed[g.single])
                  : _merged(context, [for (final i in g) placed[i]]),
          ],
        );
      },
    );
  }

  Color _colourOf(BuildContext context, TrackedUnit u) =>
      widget.snapshot.isStale(u)
      ? context.pal.muted
      : context.pal.forAgency(u.agency);

  Marker _single(BuildContext context, ({TrackedUnit unit, LatLng at}) p) {
    final stale = widget.snapshot.isStale(p.unit);
    return Marker(
      point: p.at,
      width: 38,
      height: 38,
      child: _UnitMarker(
        label: p.unit.label,
        colour: _colourOf(context, p.unit),
        stale: stale,
      ),
    );
  }

  /// One marker for several trucks: where they are on average, in the colour
  /// most of them share — the disc behind it in another agency's colour when
  /// they are mixed, so a BFP truck travelling with Fire Volunteers still shows.
  Marker _merged(
    BuildContext context,
    List<({TrackedUnit unit, LatLng at})> members,
  ) {
    final units = [for (final m in members) m.unit];
    final live = units.where((u) => !widget.snapshot.isStale(u)).toList();
    final colours = <Color, int>{};
    for (final u in live.isEmpty ? units : live) {
      final c = _colourOf(context, u);
      colours[c] = (colours[c] ?? 0) + 1;
    }
    final ranked = colours.keys.toList()
      ..sort((a, b) => colours[b]!.compareTo(colours[a]!));
    final names = units.map((u) => u.label).join(', ');
    return Marker(
      point: LatLng(
        members.map((m) => m.at.latitude).reduce((a, b) => a + b) /
            members.length,
        members.map((m) => m.at.longitude).reduce((a, b) => a + b) /
            members.length,
      ),
      width: UnitGroupMarker.size,
      height: UnitGroupMarker.size,
      child: UnitGroupMarker(
        count: units.length,
        colour: ranked.first,
        behind: ranked.length > 1 ? ranked[1] : ranked.first,
        stale: live.isEmpty,
        label: t('{n} trucks: {names}', {'n': units.length, 'names': names}),
        onTap: () => _openGroup(context, members),
      ),
    );
  }

  /// Tapping a merged marker zooms in until its trucks separate. Trucks
  /// parked together that no zoom would separate are listed instead.
  void _openGroup(
    BuildContext context,
    List<({TrackedUnit unit, LatLng at})> members,
  ) {
    const distance = Distance();
    var span = 0.0;
    for (final a in members) {
      for (final b in members) {
        final d = distance(a.at, b.at);
        if (d > span) span = d;
      }
    }
    if (span > 30) {
      unawaited(
        _flight.fit(
          MapController.of(context),
          CameraFit.coordinates(
            coordinates: [for (final m in members) m.at],
            padding: const EdgeInsets.all(96),
            maxZoom: 18,
          ),
          still: Motion.of(context).reduced,
        ),
      );
      return;
    }
    showAppSheet<void>(
      context: context,
      backgroundColor: context.pal.surfaceSolid,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
      ),
      builder: (sheet) => SafeArea(
        child: FrozenHandleSheet(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          children: [
            Text(
              t('{n} TRUCKS HERE', {'n': members.length}),
              style: sheet.type.headline,
            ),
            const SizedBox(height: 14),
            for (final m in members) ...[
              Row(
                children: [
                  IconPlate(
                    AppIcons.fireTruck,
                    tint: _colourOf(context, m.unit),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.unit.label, style: sheet.type.rowTitleLg),
                        if (m.unit.organization != null ||
                            widget.snapshot.isStale(m.unit))
                          Text(
                            [
                              ?m.unit.organization,
                              if (widget.snapshot.isStale(m.unit))
                                t('Location lost'),
                            ].join(' · '),
                            style: sheet.type.caption,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }
}

class _UnitMarker extends StatelessWidget {
  const _UnitMarker({
    required this.label,
    required this.colour,
    required this.stale,
  });

  final String label;
  final Color colour;
  final bool stale;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: stale ? t('{label}, location lost', {'label': label}) : label,
      child: Opacity(
        opacity: stale ? 0.6 : 1,
        child: Container(
          decoration: BoxDecoration(
            color: colour,
            shape: BoxShape.circle,
            border: Border.all(color: context.pal.surfaceSolid, width: 3),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 6,
              ),
            ],
          ),
          alignment: Alignment.center,
          child: const Icon(AppIcons.fireTruck, size: 18, color: Colors.white),
        ),
      ),
    );
  }
}

class _Vignette extends StatelessWidget {
  const _Vignette();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          context.pal.background.withValues(alpha: 0.82),
          context.pal.background.withValues(alpha: 0),
          context.pal.background.withValues(alpha: 0),
          context.pal.background.withValues(alpha: 0.9),
        ],
        stops: [0, 0.24, 0.52, 1],
      ),
    ),
  );
}

/// A 64px row in the sheet: a tinted plate, two lines, an optional action
/// word.
class _Row extends StatelessWidget {
  const _Row({
    required this.tint,
    required this.icon,
    required this.title,
    required this.line,
    this.trailing,
    this.onTap,
  });

  final Color tint;
  final IconData icon;
  final String title;
  final String line;
  final String? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // Figma List item: a 40 Icon plate, Row title large over Body small.
    return Panel(
      radius: AppRadius.card,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          IconPlate(icon, tint: tint),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: context.type.listTitle),
                const SizedBox(height: 2),
                Text(line, style: context.type.bodySm),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 10),
            Text(
              trailing!,
              style: context.type.tag.copyWith(color: context.pal.ok),
            ),
            AppIcon(AppIcons.chevronRight, size: 18, color: context.pal.ok),
          ],
        ],
      ),
    );
  }
}
