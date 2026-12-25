import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:latlong2/latlong.dart';

import '../../api/api_client.dart';
import '../../api/live_refresh.dart';
import '../../location/place_names.dart';
import '../../location/responder_tracker.dart';
import '../../models/fleet_unit.dart';
import '../../navigation/routing_service.dart';
import '../../theme.dart';
import '../../theme_choice.dart';
import '../../widgets/map_tiles.dart';
import '../../widgets/design.dart';
import '../../widgets/placeholder_box.dart';
import '../../widgets/staff_shell.dart';
import '../directions_screen.dart';
import '../responder/responder_status.dart';
import 'post_incident_report_screen.dart';
import '../../widgets/you_are_here.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/loading.dart';
import '../../i18n/fire_names.dart';
import '../../i18n/i18n.dart';
import '../../widgets/no_emoji.dart';
import '../../widgets/code_confirm_sheet.dart';
import '../../widgets/toast.dart';

Color get _ink => ThemeChoice.palette.onBackground;
Color get _sheet => ThemeChoice.palette.surfaceSolid;
Color get _panel => ThemeChoice.palette.glassDim;
Color get _panelBorder => ThemeChoice.palette.line;
Color get _rowBg => ThemeChoice.palette.glassDim;
Color get _orangeTint => ThemeChoice.palette.accentTint;
Color get _muted => ThemeChoice.palette.muted;
Color get _crewGrey => ThemeChoice.palette.muted;
Color get _red => ThemeChoice.palette.live;

/// A coordinator's command screen for a live (on the way / on scene) incident:
/// live map + responder GPS, address + route ETA and the road route to the
/// fire, who is responding, the escalations (Need Water / Need Assistance =
/// fire codes; Escalate to BFP = alarm request) and FIRE OUT.
///
/// v12 §2.5: the coordinator may go too — **Respond** attaches them like any
/// responder and shares their location ([ResponderTracker]) — mark Arrived,
/// and **Reject** while nobody is on scene (a mistaken verify), which releases
/// everyone responding. It follows the incident on the live socket.
class SubAdminIncidentCommandScreen extends StatefulWidget {
  const SubAdminIncidentCommandScreen({
    super.key,
    required this.areaId,
    required this.me,
    this.api,
  });

  final String areaId;
  final Map<String, dynamic> me;
  final ApiClient? api;

  @override
  State<SubAdminIncidentCommandScreen> createState() =>
      _SubAdminIncidentCommandScreenState();
}

class _SubAdminIncidentCommandScreenState
    extends State<SubAdminIncidentCommandScreen> {
  final MapFollow _follow = MapFollow();

  late final ApiClient _api = widget.api ?? ApiClient();
  Timer? _poll;
  final ResponderTracker _tracker = ResponderTracker.instance;
  final DriveTime _driveTime = DriveTime();
  late final LiveRefresh _live = LiveRefresh([
    incidentChannel(widget.areaId),
  ], _refresh);
  final MapController _map = MapController();

  Map<String, dynamic>? _incident;
  List<Map<String, dynamic>> _responders = [];
  List<Map<String, dynamic>> _dispatches = [];
  final Map<String, FleetUnit> _fleetByName = {};
  final Map<String, String> _fireCodeIds = {}; // code_number -> id

  String? _address;
  String? _etaText;
  bool _loading = true;
  bool _busy = false;

  LatLng? get _centroid {
    final i = _incident;
    final lat = (i?['centroid_lat'] as num?)?.toDouble();
    final lng = (i?['centroid_lng'] as num?)?.toDouble();
    if (lat == null || lng == null) return null;
    return LatLng(lat, lng);
  }

  String get _status => (_incident?['status'] as String?) ?? '';

  /// "Routed to your team" when Admin has sent this incident to it (§2.6.2).
  String? get _routing => _incident == null
      ? null
      : routingLabel(
          _incident!,
          agency: widget.me['agency_type'] as String?,
          orgId: widget.me['primary_org_id'] as String?,
        );

  @override
  void initState() {
    super.initState();
    _loadAll();
    _live.start();
    _poll = Timer.periodic(const Duration(seconds: 6), (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    unawaited(_live.dispose());
    // Like a responder's, a coordinator's location sharing outlives this
    // screen: it stops when their response ends.
    _follow.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    try {
      final results = await Future.wait([
        _api.getIncident(widget.areaId),
        _api.getDispatches(widget.areaId),
        _api.getResponderLocations(widget.areaId),
        _api.getEquipment().catchError((_) => <dynamic>[]),
        _api.getFireCodes().catchError((_) => <dynamic>[]),
      ]);
      if (!mounted) return;
      _incident = results[0] as Map<String, dynamic>;
      _dispatches = (results[1] as List).cast<Map<String, dynamic>>();
      _responders = (results[2] as List).cast<Map<String, dynamic>>();
      for (final e in (results[3] as List).cast<Map<String, dynamic>>()) {
        final u = FleetUnit.fromEquipment(e);
        _fleetByName[u.name] = u;
      }
      for (final c in (results[4] as List).cast<Map<String, dynamic>>()) {
        final num = c['code_number'] as String?;
        final id = c['id'] as String?;
        if (num != null && id != null) _fireCodeIds[num] = id;
      }
      setState(() => _loading = false);
      _syncStreaming();
      final c = _centroid;
      if (c != null) _reverseGeocode(c);
      _computeEta();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refresh() async {
    try {
      final results = await Future.wait([
        _api.getIncident(widget.areaId),
        _api.getDispatches(widget.areaId),
        _api.getResponderLocations(widget.areaId),
      ]);
      if (!mounted) return;
      setState(() {
        _incident = results[0] as Map<String, dynamic>;
        _dispatches = (results[1] as List).cast<Map<String, dynamic>>();
        _responders = (results[2] as List).cast<Map<String, dynamic>>();
      });
      _syncStreaming();
      _computeEta();
    } catch (_) {
      // keep last good data
    }
  }

  Future<void> _reverseGeocode(LatLng p) async {
    try {
      final marks = await geo.placemarkFromCoordinates(p.latitude, p.longitude);
      if (marks.isEmpty) return;
      final m = marks.first;
      final around = PlaceNames.around(m, p.latitude, p.longitude);
      final parts = [
        m.street,
        around.district,
        around.city,
      ].where((s) => s != null && s.isNotEmpty).cast<String>().toList();
      if (mounted && parts.isNotEmpty) {
        setState(() => _address = parts.take(2).join(', '));
      }
    } catch (_) {
      // address stays null
    }
  }

  static double _haversineM(LatLng a, LatLng b) {
    const r = 6371000.0;
    final dLat = (b.latitude - a.latitude) * math.pi / 180;
    final dLng = (b.longitude - a.longitude) * math.pi / 180;
    final s =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(a.latitude * math.pi / 180) *
            math.cos(b.latitude * math.pi / 180) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return r * 2 * math.atan2(math.sqrt(s), math.sqrt(1 - s));
  }

  String _fmtDuration(double seconds) {
    final s = seconds.round();
    final m = s ~/ 60;
    final r = s % 60;
    return '$m:${r.toString().padLeft(2, '0')}';
  }

  // Live route ETA from the nearest responder to the incident (OSRM, free/no key;
  // falls back to a straight-line estimate at ~30 km/h).
  Future<void> _computeEta() async {
    final c = _centroid;
    final locs = [
      for (final r in _responders)
        if ((r['lat'] as num?) != null && (r['lng'] as num?) != null)
          LatLng((r['lat'] as num).toDouble(), (r['lng'] as num).toDouble()),
    ];
    if (c == null || locs.isEmpty) {
      if (mounted) setState(() => _etaText = null);
      return;
    }
    LatLng nearest = locs.first;
    double best = double.infinity;
    for (final l in locs) {
      final d = _haversineM(l, c);
      if (d < best) {
        best = d;
        nearest = l;
      }
    }
    // By road, traffic-aware with Mapbox (the same routes as the directions).
    final byRoad = await _driveTime.seconds(nearest, c);
    if (byRoad != null) {
      if (mounted) setState(() => _etaText = _fmtDuration(byRoad));
      return;
    }
    if (mounted) setState(() => _etaText = _fmtDuration(best / (30000 / 3600)));
  }

  void _toast(String m, [ToastTone tone = ToastTone.error]) =>
      ScaffoldMessenger.of(context).toast(m, tone);

  // ----------------------------------------------------------- actions ---
  Future<void> _pressCode(String codeNumber, String label) async {
    final id = _fireCodeIds[codeNumber];
    if (id == null) {
      _toast(t('{label} is unavailable.', {'label': label}));
      return;
    }
    final send = await confirmFireCode(
      context,
      number: codeNumber,
      name: label,
      fire: t('This incident'),
    );
    if (!send || !mounted) return;
    try {
      await _api.pressFireCode(id, areaId: widget.areaId);
      if (mounted) {
        _toast(
          t('{label} broadcast to units.', {'label': label}),
          ToastTone.success,
        );
      }
    } on ApiException catch (e) {
      if (mounted) _toast(e.message);
    } catch (_) {
      if (mounted) _toast(t('Could not broadcast. Check your connection.'));
    }
  }

  Future<void> _escalateBfp() async {
    const levels = <(String, String)>[
      ('first_alarm', 'First Alarm'),
      ('second_alarm', 'Second Alarm'),
      ('general_alarm', 'General Alarm'),
    ];
    final level = await showAppSheet<String>(
      context: context,
      backgroundColor: context.pal.surfaceSolid,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t('Request alarm escalation'),
                style: TextStyle(
                  color: _ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                t('Sent to BFP for review.'),
                style: TextStyle(color: context.pal.muted, fontSize: 12),
              ),
              const SizedBox(height: 14),
              for (final (value, label) in levels)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(label, style: TextStyle(color: _ink)),
                  trailing: AppIcon(AppIcons.chevronRight, color: _muted),
                  onTap: () => Navigator.of(context).pop(value),
                ),
            ],
          ),
        ),
      ),
    );
    if (level == null) return;
    try {
      await _api.createAlarmRequest(areaId: widget.areaId, alarmLevel: level);
      if (mounted) _toast(t('Alarm escalation requested.'), ToastTone.success);
    } on ApiException catch (e) {
      if (mounted) _toast(e.message);
    } catch (_) {
      if (mounted) _toast(t('Could not request escalation.'));
    }
  }

  /// This coordinator's own active response, if they are going.
  Map<String, dynamic>? get _myDispatch {
    final myId = widget.me['id'];
    for (final d in _dispatches) {
      if (d['responder_id'] == myId && d['status'] == 'active') return d;
    }
    return null;
  }

  /// Share location while responding to a live incident; stop when the
  /// response ends here (rejected, fire out). The tracker also stops itself
  /// when the server refuses a point.
  void _syncStreaming() {
    final dispatchId = _myDispatch?['id'] as String?;
    final live = const {'en_route', 'arrived'}.contains(_status);
    if (dispatchId != null && live) {
      _tracker.start(incidentId: widget.areaId, dispatchId: dispatchId);
    } else if (_tracker.sharingFor.value == widget.areaId) {
      _tracker.stop();
    }
  }

  Future<void> _act(
    Future<Map<String, dynamic>> Function() call,
    String ok,
  ) async {
    setState(() => _busy = true);
    try {
      await call();
      if (mounted) _toast(ok, ToastTone.success);
    } on ApiException catch (e) {
      if (mounted) _toast(e.message);
    } catch (_) {
      if (mounted) _toast(t('Action failed. Check your connection.'));
    } finally {
      await _refresh();
      if (mounted) setState(() => _busy = false);
    }
  }

  void _respond() => _act(
    () => _api.selfDispatch(widget.areaId),
    t('You are responding. Your location is shared while you go.'),
  );

  void _arrived() =>
      _act(() => _api.markArrived(widget.areaId), t('Marked on scene.'));

  Future<void> _reject() async {
    final reason = await showAppDialog<String>(
      context: context,
      builder: (dctx) {
        final ctrl = TextEditingController();
        return AlertDialog(
          backgroundColor: context.pal.surface,
          title: Text(
            t('Reject incident'),
            style: TextStyle(color: _ink, fontWeight: FontWeight.w800),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t('Anyone responding will be told to stand down.'),
                style: TextStyle(color: context.pal.muted, fontSize: 13),
              ),
              TextField(
                inputFormatters: const [NoEmojiFormatter()],
                controller: ctrl,
                autofocus: true,
                style: TextStyle(color: _ink),
                decoration: InputDecoration(
                  hintText: t('Reason (e.g. verified by mistake)'),
                  hintStyle: TextStyle(color: context.pal.darkText),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dctx).pop(),
              child: Text(
                t('CANCEL'),
                style: TextStyle(color: context.pal.muted),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(dctx).pop(ctrl.text.trim()),
              child: Text(
                t('REJECT'),
                style: TextStyle(color: _red, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        );
      },
    );
    if (reason == null || reason.isEmpty || !mounted) return;
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    try {
      await _api.rejectIncident(widget.areaId, reason);
      if (!mounted) return;
      _toast(
        t('Incident rejected. Anyone responding was stood down.'),
        ToastTone.success,
      );
      navigator.pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _toast(e.message);
        await _refresh();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        _toast(t('Could not reject. Check your connection.'));
      }
    }
  }

  void _route() {
    final c = _centroid;
    if (c == null) return;
    openRouteToFire(
      context,
      lat: c.latitude,
      lng: c.longitude,
      name: fireNameOr(_incident?['designation'] as String?, t('The fire')),
      areaId: widget.areaId,
    );
  }

  /// Respond / Arrived / Reject for this coordinator, by where things stand.
  Widget _myResponse() {
    final mine = _myDispatch;
    final buttons = <Widget>[];
    if (_status == 'en_route' || _status == 'arrived') {
      if (mine == null) {
        buttons.add(
          AppButton(
            t("Respond — I'm going"),
            height: 52,
            busy: _busy,
            onPressed: _busy ? null : _respond,
          ),
        );
      } else if (_status == 'en_route') {
        buttons.add(
          AppButton(
            t('Mark arrived'),
            height: 52,
            busy: _busy,
            onPressed: _busy ? null : _arrived,
          ),
        );
      } else {
        buttons.add(
          Text(
            t('You are on scene.'),
            style: TextStyle(color: _muted, fontSize: 13),
          ),
        );
      }
    }
    if (_status == 'en_route') {
      buttons.addAll([
        const SizedBox(height: 10),
        AppButton.secondary(
          t('Reject incident'),
          height: 48,
          onPressed: _busy ? null : _reject,
        ),
      ]);
    }
    if (buttons.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: buttons,
      ),
    );
  }

  Future<void> _fireOut() async {
    final confirm = await showAppDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        backgroundColor: context.pal.surface,
        title: Text(
          t('Fire out?'),
          style: TextStyle(color: _ink, fontWeight: FontWeight.w800),
        ),
        content: Text(
          t('Mark this incident resolved and stop the response.'),
          style: TextStyle(color: context.pal.muted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dctx).pop(false),
            child: Text(
              t('CANCEL'),
              style: TextStyle(color: context.pal.muted),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dctx).pop(true),
            child: Text(
              t('FIRE OUT'),
              style: TextStyle(
                color: context.pal.accent,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    try {
      await _api.resolveIncident(widget.areaId);
      if (!mounted) return;
      // Fire out ends the response; the paperwork comes after (v10 §2.5).
      await offerPostIncidentReport(
        context,
        areaId: widget.areaId,
        designation: _incident?['designation'] as String?,
        api: _api,
      );
      if (mounted) navigator.pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _toast(e.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        _toast(t('Could not resolve. Check your connection.'));
      }
    }
  }

  Future<void> _openReport() async {
    final navigator = Navigator.of(context);
    final filed = await navigator.push<bool>(
      MaterialPageRoute(
        builder: (_) => PostIncidentReportScreen(
          areaId: widget.areaId,
          designation: _incident?['designation'] as String?,
          api: _api,
        ),
      ),
    );
    if (filed == true && mounted) navigator.pop(true);
  }

  // ------------------------------------------------------------- build ---
  @override
  Widget build(BuildContext context) {
    return StaffScaffold(
      me: widget.me,
      page: StaffPage.incidents,
      title: fireNameOr(_incident?['designation'] as String?, t('Incident')),
      body: _loading
          ? const LoadingView()
          : Column(
              children: [
                SizedBox(height: 260, child: _mapHeader()),
                Expanded(child: _panelContent()),
              ],
            ),
      bottom: _loading
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
                child: _fireOutButton(),
              ),
            ),
    );
  }

  Widget _mapHeader() {
    final c = _centroid;
    return Stack(
      children: [
        Positioned.fill(
          child: c == null
              ? PlaceholderBox(
                  width: double.infinity,
                  height: double.infinity,
                  label: t('NO LOCATION'),
                )
              : FlutterMap(
                  mapController: _map,
                  options: MapOptions(
                    initialCenter: c,
                    initialZoom: 15.5,
                    interactionOptions: kMapGestures,
                    onMapEvent: _follow.onMapEvent,
                  ),
                  children: [
                    MapTiles.layer(light: context.pal.isLight),
                    MarkerLayer(rotate: true, markers: _markers(c)),
                    YouAreHereLayer(follow: _follow),
                    MapLocationButtons(follow: _follow),
                  ],
                ),
        ),
        // Back and the menu are in the staff top bar above the map.
      ],
    );
  }

  List<Marker> _markers(LatLng centroid) {
    final markers = <Marker>[
      Marker(
        point: centroid,
        width: 28,
        height: 28,
        child: Container(
          decoration: BoxDecoration(
            color: _red,
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.3),
              width: 2,
            ),
            boxShadow: const [
              BoxShadow(color: Color(0x7FFF544E), blurRadius: 14),
            ],
          ),
          child: const Icon(
            AppIcons.localFireDepartment,
            color: Colors.white,
            size: 15,
          ),
        ),
      ),
    ];
    for (final r in _responders) {
      final lat = (r['lat'] as num?)?.toDouble();
      final lng = (r['lng'] as num?)?.toDouble();
      if (lat == null || lng == null) continue;
      markers.add(
        Marker(
          point: LatLng(lat, lng),
          width: 24,
          height: 24,
          child: Container(
            decoration: BoxDecoration(
              color: context.pal.accent,
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.3),
                width: 2,
              ),
              boxShadow: const [
                BoxShadow(color: Color(0x7FFF9066), blurRadius: 12),
              ],
            ),
            child: const Icon(
              AppIcons.localShipping,
              color: Colors.white,
              size: 12,
            ),
          ),
        ),
      );
    }
    return markers;
  }

  Widget _panelContent() {
    final groups = _groupedDispatches();
    return Transform.translate(
      offset: const Offset(0, -16),
      child: Container(
        decoration: BoxDecoration(
          color: _sheet,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _addressCard(),
              const SizedBox(height: 12),
              _myResponse(),
              if (_routing != null) ...[
                Tag(_routing!, color: context.pal.ok, dot: true),
                const SizedBox(height: 12),
              ],
              if (groups.isEmpty)
                _emptyUnits()
              else
                for (final entry in groups.entries) ...[
                  _unitCard(entry.key, entry.value),
                  const SizedBox(height: 12),
                ],
              const SizedBox(height: 8),
              Text(
                t('Escalate alarm'),
                style: TextStyle(color: _ink, fontSize: 16),
              ),
              const SizedBox(height: 4),
              Text(
                t('Broadcast a fire code to all responding units'),
                style: TextStyle(color: _muted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              _escalationRow(
                icon: AppIcons.waterDrop,
                tint: const Color(0x1E3B82F6),
                iconColor: context.pal.info,
                title: t('Need Water'),
                subtitle: t('Request additional water supply'),
                onTap: () => _pressCode(t('FC-6'), t('Need Water')),
              ),
              const SizedBox(height: 10),
              _escalationRow(
                icon: AppIcons.groupAdd,
                tint: const Color(0x1EF59E0B),
                iconColor: const Color(0xFFF59E0B),
                title: t('Need Assistance'),
                subtitle: t('Request backup responders'),
                onTap: () => _pressCode(t('FC-7'), t('Need Assistance')),
              ),
              const SizedBox(height: 10),
              _escalationRow(
                icon: AppIcons.campaign,
                tint: const Color(0x23EF4444),
                iconColor: context.pal.live,
                title: t('Escalate to BFP'),
                subtitle: t('Request alarm escalation to BFP'),
                onTap: _escalateBfp,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _addressCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _panelBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _orangeTint,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              AppIcons.locationOn,
              color: context.pal.accent,
              size: 20,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: context.pal.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      t('Live'),
                      style: TextStyle(color: context.pal.accent, fontSize: 11),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  _address ?? t('Locating incident…'),
                  style: TextStyle(color: _ink, fontSize: 16, height: 1.2),
                ),
                if (verifierLine(_incident) case final verifier?) ...[
                  const SizedBox(height: 4),
                  Text(
                    t('Acknowledged by {verifier}', {'verifier': verifier}),
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 5),
                if (_centroid != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _route,
                      icon: Icon(
                        AppIcons.directions,
                        size: 18,
                        color: context.pal.accent,
                      ),
                      label: Text(
                        t('ROUTE TO THE FIRE'),
                        style: TextStyle(
                          color: context.pal.accent,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  ),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: t('ETA'),
                        style: TextStyle(color: _muted, fontSize: 16),
                      ),
                      TextSpan(
                        text: _etaText == null ? ' —' : ' $_etaText',
                        style: TextStyle(color: _ink, fontSize: 16),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static const String _noUnit = 'Unit not recorded';

  // Group active dispatches by truck. Since v10 §2.5 the truck is optional at
  // dispatch (it is recorded in the Post-Incident Report), so people sent
  // without one — or who self-selected — share one group.
  Map<String, List<Map<String, dynamic>>> _groupedDispatches() {
    final m = <String, List<Map<String, dynamic>>>{};
    for (final d in _dispatches) {
      if (d['status'] != 'active') continue;
      final v = (d['vehicle_name'] as String?)?.trim();
      m.putIfAbsent(v == null || v.isEmpty ? _noUnit : v, () => []).add(d);
    }
    return m;
  }

  // v11 removed 'send more responders' with manual dispatch (§2.5):
  // responders self-select onto an accepted incident instead.

  Widget _emptyUnits() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _panelBorder),
      ),
      child: Text(
        t('No active units on this incident.'),
        style: TextStyle(color: context.pal.muted, fontSize: 13),
      ),
    );
  }

  Widget _unitCard(String vehicleName, List<Map<String, dynamic>> crew) {
    final unit = _fleetByName[vehicleName];
    final subtitle = vehicleName == _noUnit
        ? t('Recorded in the Post-Incident Report')
        : unit?.subtitle ?? t('Fire Truck');
    Map<String, dynamic>? driver;
    final others = <Map<String, dynamic>>[];
    for (final d in crew) {
      final role = (d['crew_role'] as String?)?.toLowerCase() ?? '';
      if (driver == null && role.contains('driver')) {
        driver = d;
      } else {
        others.add(d);
      }
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _panelBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: _orangeTint,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  AppIcons.fireTruck,
                  color: context.pal.accent,
                  size: 22,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t(vehicleName),
                      style: TextStyle(
                        color: _ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: _muted,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _driverBox(driver)),
              const SizedBox(width: 12),
              Expanded(child: _crewBox(others)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _driverBox(Map<String, dynamic>? driver) {
    return Container(
      // Grows with a large font rather than clipping it.
      constraints: const BoxConstraints(minHeight: 87),
      padding: EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(AppIcons.localTaxi, color: _crewGrey, size: 14),
              SizedBox(width: 6),
              Text(
                t('Driver'),
                style: TextStyle(color: _crewGrey, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            driver == null
                ? '—'
                : ((driver['responder_name'] as String?) ?? t('Responder')),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: _ink, fontSize: 15),
          ),
          const SizedBox(height: 2),
          Text(
            driver == null ? '' : ((driver['crew_role'] as String?) ?? ''),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: _muted, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _crewBox(List<Map<String, dynamic>> crew) {
    return Container(
      // Grows with a large font rather than clipping it.
      constraints: const BoxConstraints(minHeight: 87),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(AppIcons.groups, color: _crewGrey, size: 14),
              const SizedBox(width: 6),
              Text(
                t('Crew · {count}', {'count': crew.length}),
                style: TextStyle(color: _crewGrey, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 8),
          crew.isEmpty
              ? Text('—', style: TextStyle(color: _muted, fontSize: 13))
              : _avatarStack(crew),
        ],
      ),
    );
  }

  Widget _avatarStack(List<Map<String, dynamic>> crew) {
    final shown = crew.take(4).toList();
    return SizedBox(
      height: 28,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: i * 20.0,
              child: Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                  border: Border.all(color: _rowBg),
                ),
                child: Text(
                  _initial((shown[i]['responder_name'] as String?) ?? '?'),
                  style: TextStyle(color: _ink, fontSize: 10),
                ),
              ),
            ),
        ],
      ),
    );
  }

  static String _initial(String name) {
    final t = name.trim();
    if (t.isEmpty) return '?';
    return t.split(RegExp(r'\s+')).last[0].toUpperCase();
  }

  Widget _escalationRow({
    required IconData icon,
    required Color tint,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _rowBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: tint,
                borderRadius: BorderRadius.circular(14),
              ),
              child: AppIcon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: _ink,
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(subtitle, style: TextStyle(color: _muted, fontSize: 11)),
                ],
              ),
            ),
            AppIcon(AppIcons.chevronRight, color: _muted, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _fireOutButton() {
    // Fire out: the one thing left to do here is file the report, or see the
    // CIAR written from it.
    if (_status == 'post_incident_report') {
      return AppButton(
        _incident?['ciar_pending'] == true
            ? t('Post-Incident Report')
            : t('File Post-Incident Report'),
        icon: AppIcons.assignment,
        height: 56,
        onPressed: _openReport,
      );
    }
    final ended = const {
      'fire_out',
      'closed',
      'rejected',
      'declined',
    }.contains(_status);
    if (ended) {
      return Container(
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: context.pal.glass,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Text(
          _status == 'closed'
              ? t('INCIDENT CLOSED')
              : _status == 'rejected'
              ? t('INCIDENT REJECTED')
              : _status == 'declined'
              ? t('Closed — no fire found').toUpperCase()
              : t('INCIDENT RESOLVED'),
          style: TextStyle(
            color: context.pal.muted,
            fontSize: 14,
            fontWeight: FontWeight.w800,
            letterSpacing: 1,
          ),
        ),
      );
    }
    return Opacity(
      opacity: _busy ? 0.5 : 1,
      child: GestureDetector(
        onTap: _busy ? null : _fireOut,
        child: Container(
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: AppColors.accentGradient,
            borderRadius: BorderRadius.circular(AppRadius.card),
            boxShadow: [
              BoxShadow(
                color: context.pal.accentTint,
                blurRadius: 32,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: _busy
              ? Spinner(color: AppColors.accentText, label: t('Loading'))
              : Text(
                  t('FIRE OUT'),
                  style: TextStyle(
                    color: AppColors.accentText,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.6,
                  ),
                ),
        ),
      ),
    );
  }
}
