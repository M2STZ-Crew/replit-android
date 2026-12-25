import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../alerts/fire_on_screen.dart';
import '../api/api_client.dart';
import '../widgets/app_icons.dart';
import '../diagnostics/report_timing.dart';
import '../location/live_position.dart';
import '../location/place_names.dart';
import '../location/sos_location.dart';
import '../models/area_view.dart';
import '../models/field_ops.dart';
import '../models/resident_status.dart';
import '../theme.dart';
import '../widgets/design.dart';
import '../widgets/map_layers.dart';
import '../widgets/map_marker.dart';
import '../widgets/map_tiles.dart';
import '../widgets/report_gate.dart';
import 'guide_screen.dart';
import 'live_update_screen.dart';
import '../widgets/coordinator_kit.dart';
import '../widgets/proximity_map.dart';
import '../widgets/fire_type_row.dart';
import '../widgets/you_are_here.dart';
import '../widgets/loading.dart';
import '../i18n/fire_names.dart';
import '../widgets/fire_ripple.dart';
import '../i18n/i18n.dart';
import '../widgets/responsive_frame.dart';
import '../models/alarm_status.dart';
import '../widgets/alarm_status_banner.dart';
import '../widgets/toast.dart';

/// Reports join an area only from within this distance of its centre
/// (clustering, Master Context §3.4) — the circle on the map extract.
const double kClusterRadiusMetres = 50;

/// Within this distance of a fire that is not over, the screen warns the
/// resident before anything else: the server's neighbourhood radius (backend
/// app/workers/neighborhood.py, 100 m).
const double kNearFireMetres = 100;

/// "06 Area detail" from the REPLIT-OVERHAUL Figma: one incident area, what
/// the system believes about it, how far it has got, and — for someone close
/// enough to see it — the way to add their own report.
///
/// Everything comes from GET /areas/{id}. The three confidence bars are the
/// server's own terms (clustering.py): corroboration is reports ÷ 10,
/// spatial agreement is 1 − spread ÷ 50 m, credibility is the reporters'
/// average verification. Two things the frame shows are absent on purpose:
/// the incident kind in the title (an area carries no type, so it is named by
/// its street), and which engine is coming (dispatch detail is staff-only).
class AreaDetailScreen extends StatefulWidget {
  const AreaDetailScreen({
    super.key,
    required this.areaId,
    this.designation,
    this.here,
    this.api,
  });

  final String areaId;

  /// Shown while the area loads.
  final String? designation;

  /// Where the viewer was when they tapped, if the map knew. The screen then
  /// follows them: the distance is measured again as they move.
  final LatLng? here;
  final ApiClient? api;

  @override
  State<AreaDetailScreen> createState() => _AreaDetailScreenState();
}

class _AreaDetailScreenState extends State<AreaDetailScreen> with ShowsFire {
  final MapFollow _follow = MapFollow();

  late final ApiClient _api = widget.api ?? ApiClient();
  Timer? _poll;

  Map<String, dynamic>? _area;
  String? _error;
  String? _street;
  String? _place;
  bool _geocoded = false;

  /// Whether one of this person's own reports is in the area. Null until
  /// /reports/mine answers.
  bool? _mine;

  /// Where the viewer is now.
  LatLng? _here;

  /// A fresh fix, taken as the screen opens.
  final SosLocation _fresh = SosLocation.instance;

  /// GET /areas/{id}/fire-out-vote (backend v1.12.55): whether this resident
  /// may say the fire looks out, and when they did. Asked only while
  /// responders are on scene; null from an older server.
  Map<String, dynamic>? _vote;
  bool _voting = false;

  @override
  void initState() {
    super.initState();
    _here = widget.here ?? LivePosition.instance.here.value;
    LivePosition.instance.acquire();
    LivePosition.instance.here.addListener(_onMoved);
    _fresh.position.addListener(_onFix);
    // Opening a fire is when RepLiT checks where the resident is (v1.12.66,
    // 27 Nov 2026: "check the location of the user ... when someone submits
    // a report"): a fresh fix now, asking for location while the app is in
    // use if it is not allowed yet. A closed app is never asked.
    unawaited(_checkWhereIAm());
    _load();
    _checkMine();
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    LivePosition.instance.here.removeListener(_onMoved);
    LivePosition.instance.release();
    _fresh.position.removeListener(_onFix);
    _follow.dispose();
    super.dispose();
  }

  @override
  String get fireShown => widget.areaId;

  /// The page has the fire's status and its alarm.
  @override
  bool onFireNews(FireNews news) {
    unawaited(_load());
    return true;
  }

  void _onMoved() {
    final here = LivePosition.instance.here.value;
    if (here != null && mounted) setState(() => _here = here);
  }

  void _onFix() {
    final p = _fresh.position.value;
    if (p != null && mounted) {
      setState(() => _here = LatLng(p.latitude, p.longitude));
    }
  }

  Future<void> _checkWhereIAm() async {
    try {
      await _fresh.warmUp();
    } catch (_) {
      // No location service (a tablet, a test): the distance stays unknown.
    }
    if (mounted) setState(() {});
  }

  /// Location is off or not allowed: the phone's settings, or its question.
  Future<void> _allowLocation() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        await Geolocator.openLocationSettings();
        return;
      }
      if (await Geolocator.checkPermission() ==
          LocationPermission.deniedForever) {
        await Geolocator.openAppSettings();
        return;
      }
    } catch (_) {
      // Asked again below.
    }
    await _checkWhereIAm();
  }

  Future<void> _call911() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (await launchUrl(Uri(scheme: 'tel', path: '911'))) return;
    } catch (_) {
      // Said below.
    }
    messenger.toast(t('Could not open the dialer for 911.'), ToastTone.error);
  }

  Future<void> _load() async {
    try {
      final area = await _api.getArea(widget.areaId);
      if (!mounted) return;
      setState(() {
        _area = area;
        _error = null;
      });
      if (!_geocoded) _lookUpPlace();
      unawaited(_loadVote());
    } catch (_) {
      if (mounted && _area == null) {
        setState(
          () => _error = t('Could not load this area. Check your signal.'),
        );
      }
    }
  }

  /// The vote is only for a fire with responders on scene (Figma CIT-22).
  Future<void> _loadVote() async {
    if (_status != 'arrived') {
      if (_vote != null && mounted) setState(() => _vote = null);
      return;
    }
    try {
      final vote = await _api.getFireOutVote(widget.areaId);
      if (mounted) setState(() => _vote = vote);
    } catch (_) {
      // No signal: the screen keeps what it had.
    }
  }

  Future<void> _checkMine() async {
    try {
      final mine = await _api.getMyReports();
      final hit = mine.cast<Map<String, dynamic>>().any(
        (r) => r['area_id'] == widget.areaId,
      );
      if (mounted) setState(() => _mine = hit);
    } catch (_) {
      if (mounted) setState(() => _mine = false);
    }
  }

  Future<void> _lookUpPlace() async {
    final c = _centre;
    if (c == null || _said != null) return;
    _geocoded = true;
    try {
      final marks = await geo.placemarkFromCoordinates(c.latitude, c.longitude);
      if (marks.isEmpty) return;
      final m = marks.first;
      String? clean(String? s) {
        final v = s?.trim() ?? '';
        // Android answers with a Plus Code where it knows no street.
        return v.isEmpty || v.contains('+') ? null : v;
      }

      final street = clean(m.thoroughfare) ?? clean(m.street);
      final around = PlaceNames.around(m, c.latitude, c.longitude);
      final place = [
        around.district,
        around.city,
      ].whereType<String>().join(', ');
      if (mounted) {
        setState(() {
          _street = street;
          _place = place.isEmpty ? null : place;
        });
      }
    } catch (_) {
      // No geocoder or no signal — the area keeps its designation as its name.
    }
  }

  /// Its street, barangay and city in the server's words (v2.0.5).
  PlaceName? get _said => switch (_area) {
    final area? => AreaView(area).place,
    null => null,
  };

  /// The title (Figma CIT-05): the street the fire is named after — "Near F.
  /// Victor Street" and "F. Victor Street corner Taft Avenue" both give "F.
  /// Victor Street" — or its barangay when no street is near it. The
  /// geocoder's street stands in for a fire whose name has no place in it.
  String get _title {
    if (_said case final said?) {
      return said.street ?? said.place!.split(', ').first;
    }
    final street = _street;
    if (street != null) return street;
    var name = ((_area?['designation'] as String?) ?? widget.designation ?? '')
        .trim();
    if (name.startsWith('Near ')) name = name.substring(5);
    final corner = name.indexOf(' corner ');
    if (corner > 0) name = name.substring(0, corner);
    return name.isEmpty || name.startsWith('Area ') ? t('Incident') : name;
  }

  /// "Near F. Victor Street, Barangay 76 Zone 10, Pasay" (backend v1.12.45).
  String? get _placeLine {
    final line = (_area?['place_line'] as String?)?.trim();
    return line == null || line.isEmpty ? null : fireName(line);
  }

  LatLng? get _centre {
    final lat = (_area?['centroid_lat'] as num?)?.toDouble();
    final lng = (_area?['centroid_lng'] as num?)?.toDouble();
    return lat == null || lng == null ? null : LatLng(lat, lng);
  }

  double? get _metresAway {
    final c = _centre;
    final me = _here;
    if (c == null || me == null) return null;
    return const Distance().as(LengthUnit.Meter, me, c);
  }

  String get _status => residentStatus(
    _area?['status'] as String?,
    declinedAt: _area?['declined_at'],
  );

  bool get _over => residentOver(_status);

  /// The resident is within [kNearFireMetres] of a fire that is still going.
  bool get _near {
    final away = _metresAway;
    return away != null && away <= kNearFireMetres && !_over;
  }

  int get _reports => (_area?['report_count'] as num?)?.toInt() ?? 0;

  /// The server's own radius for the vote, 100 m (backend v1.12.55).
  double get _voteMetres =>
      (_vote?['radius_m'] as num?)?.toDouble() ?? kNearFireMetres;

  /// This resident already said the fire looks out (Figma CIT-22B).
  bool get _voted => _status == 'arrived' && _vote?['voted_at'] != null;

  /// Responders are on scene and the resident is within 100 m: they may say
  /// the fire looks out (Figma CIT-22). The server checks the distance again.
  bool get _mayVote {
    final away = _metresAway;
    return _status == 'arrived' &&
        _vote?['open'] == true &&
        !_voted &&
        away != null &&
        away <= _voteMetres;
  }

  bool get _onScene => _mayVote || _voted;

  static DateTime? _at(Object? iso) =>
      iso is String ? DateTime.tryParse(iso)?.toLocal() : null;

  static String _distance(double m) => formatDistance(m);

  static String _meaning(String status) => switch (status) {
    'reported' => t('Waiting for a responding agency to accept it.'),
    'verified' => t('A responding organization is checking it.'),
    'declined' => t('Responders checked it and found no emergency.'),
    'en_route' => t('Responders are on the way.'),
    'arrived' => t('Responders are on scene.'),
    'fire_out' => t('Responders have finished here.'),
    'rejected' => t('Closed — it could not be confirmed as an incident.'),
    'merged' => t('Joined to a neighbouring incident.'),
    _ => '',
  };

  void _addMyReport() {
    ReportTiming.instance.start('corroborate');
    SosLocation.instance.warmUp();
    // "Reporting paused" instead, when the phone knows it is (v1.12.52).
    openReportCamera(context);
  }

  void _openGuides() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const GuideScreen()));
  }

  /// "Fire looks out" (Figma CIT-22): sent from where the phone is now.
  Future<void> _voteFireOut() async {
    final messenger = ScaffoldMessenger.of(context);
    final here = _here;
    if (here == null) {
      messenger.toast(
        t('Turn on location so RepLiT can check you are near the fire.'),
        ToastTone.info,
      );
      return;
    }
    setState(() => _voting = true);
    try {
      final vote = await _api.voteFireOut(
        widget.areaId,
        lat: here.latitude,
        lng: here.longitude,
        accuracyM: LivePosition.instance.accuracy,
      );
      if (mounted) setState(() => _vote = vote);
    } on ApiException catch (e) {
      messenger.toast(switch (e.code) {
        'too_far' => t(
          'You are more than 100 m from the fire, so your vote was not sent.',
        ),
        'not_on_scene' => t(
          'Responders are no longer on scene, so your vote was not sent.',
        ),
        _ => e.message,
      }, ToastTone.error);
      if (e.code == 'not_on_scene') unawaited(_load());
    } finally {
      if (mounted) setState(() => _voting = false);
    }
  }

  void _followMine() {
    final c = _centre;
    if (c == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LiveUpdateScreen(
          areaId: widget.areaId,
          lat: c.latitude,
          lng: c.longitude,
        ),
      ),
    );
  }

  // -------------------------------------------------------------- build ---
  @override
  Widget build(BuildContext context) => FullBleed(child: _fullScreen(context));

  /// The screen, filling a tablet (v1.12.43: maps full, the rest
  /// centred).
  Widget _fullScreen(BuildContext context) {
    final designation = fireNameOr(
      (_area?['designation'] as String?) ?? widget.designation,
      t('Incident'),
    );
    return Scaffold(
      backgroundColor: context.pal.background,
      body: SafeArea(
        child: FootedScroll(
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 30),
          content: [
            Row(
              children: [
                const BackWell(),
                const SizedBox(width: 16),
                Expanded(
                  child: Eyebrow(
                    _onScene
                        ? '$designation · ${residentWord('arrived')}'
                        : designation,
                    color: context.pal.accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (_area == null)
              _error == null
                  ? const LoadingInline()
                  : Padding(
                      padding: const EdgeInsets.only(top: 40),
                      child: Text(_error!, style: context.type.body),
                    )
            else if (_onScene)
              ..._onSceneDetails()
            else
              ..._details(),
          ],
          footer: _onScene ? _onSceneFooter() : _footer(),
        ),
      ),
    );
  }

  List<Widget> _details() {
    final away = _metresAway;
    final tone = residentTone(_status, context.pal);
    return [
      Text(_title.toUpperCase(), style: context.type.heading1),
      const SizedBox(height: 6),
      // The server's full place (v1.12.45): street, barangay, district,
      // city; else what the phone's geocoder said.
      Text(_placeLine ?? _place ?? t('Metro Manila'), style: context.type.body),
      const SizedBox(height: 18),
      // Close enough to be in danger: what to do, before anything else.
      if (_near) ...[
        _NearFire(metres: away!, onCall911: _call911),
        const SizedBox(height: 14),
      ],
      AlarmStatusBanner(AlarmStatus.of(_area)),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _Fact(residentWord(_status), tone: tone),
          _Fact(
            _reports == 1 ? t('1 report') : t('{n} reports', {'n': _reports}),
          ),
          if (away != null)
            _Fact(t('{distance} away', {'distance': _distance(away)})),
        ],
      ),
      // No distance because location is off or not allowed: say how to see it.
      if (away == null && !_over && _fresh.problem.value != null) ...[
        const SizedBox(height: 6),
        _LocationHint(onAllow: _allowLocation),
      ],
      // What is burning, once the first fire team on scene says (v1.12.49).
      if (_area?['fire_type'] != null) ...[
        const SizedBox(height: 12),
        ResidentFireTypeRow(area: _area),
      ],
      const SizedBox(height: 16),
      _mapExtract(),
      const SizedBox(height: 20),
      _confidence(),
      const SizedBox(height: 20),
      _progress(),
    ];
  }

  /// Figma CIT-22, and CIT-22B once this resident has voted: responders are
  /// on scene and the resident is within 100 m of the fire.
  List<Widget> _onSceneDetails() {
    final away = _metresAway;
    final soft = context.type.bodySm.copyWith(color: context.pal.textSoft);
    return [
      Text(_title.toUpperCase(), style: context.type.heading1),
      const SizedBox(height: 6),
      Text(
        away == null
            ? t('Fire Incident')
            : '${t('Fire Incident')} | ${_distance(away).toUpperCase()}',
        style: context.type.body,
      ),
      const SizedBox(height: 18),
      ProximityMap(
        fire: _centre,
        you: _here,
        metres: _voteMetres,
        label: _title,
        height: 240,
        radius: AppRadius.panel,
      ),
      const SizedBox(height: 16),
      _onSceneCard(),
      const SizedBox(height: 8),
      if (!_voted) ...[
        ListRow(
          title: t('Read fire safety guides'),
          chevron: true,
          onTap: _openGuides,
        ),
        const SizedBox(height: 16),
      ],
      LifecycleRail(
        status: (_area?['status'] as String?) ?? 'arrived',
        resident: true,
      ),
      if (_voted) ...[
        const SizedBox(height: 16),
        _voteSent(),
      ] else ...[
        const SizedBox(height: 8),
        Text(
          t('You are within 100 m of the fire near {street}.', {
            'street': _title,
          }),
          style: soft,
        ),
        const SizedBox(height: 14),
        Text(
          t(
            'Only tap if you can see the fire is out. The Captain still decides.',
          ),
          style: soft,
        ),
      ],
    ];
  }

  /// "Responders are on scene" and when they arrived, with what is burning
  /// once the first fire team on scene has said.
  Widget _onSceneCard() {
    final arrived = _at(_vote?['arrived_at']);
    final fire = FireType.fromWire(_area?['fire_type']);
    final facts = [
      if (arrived != null) t('Arrived {time}', {'time': clockText(arrived)}),
      if (fire != null) t('fire type: {type}', {'type': t(fire.label)}),
    ].join(' · ');
    return Panel(
      padding: const EdgeInsets.all(18),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t('Responders are on scene').toUpperCase(),
                style: context.type.cardTitle.copyWith(height: 16 / 14),
              ),
              if (facts.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(facts, style: context.type.detail),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Figma CIT-22B: the vote went in, and how many nearby said the same in
  /// the server's window.
  Widget _voteSent() {
    final at = _at(_vote?['voted_at']);
    final n = (_vote?['votes'] as num?)?.toInt() ?? 0;
    final captain = t(
      'The Captain marks fire out once it is confirmed on scene.',
    );
    final body = switch (n) {
      <= 0 => captain,
      1 => '${t('1 citizen nearby says the fire looks out.')} $captain',
      _ =>
        '${t('{n} citizens nearby say the fire looks out.', {'n': n})} $captain',
    };
    return InlineAlert(
      key: const ValueKey('fire-out-vote-sent'),
      tone: AlertTone.success,
      icon: AppIcons.check,
      title: at == null
          ? t('Sent — thank you')
          : t('Sent {time} — thank you', {'time': clockText(at)}),
      body: body,
    );
  }

  Widget _onSceneFooter() {
    if (_voted) {
      return AppButton.secondary(
        t('Back to map'),
        onPressed: () => Navigator.of(context).maybePop(),
      );
    }
    return AppButton(
      t('Fire looks out'),
      run: true,
      busy: _voting,
      onPressed: _voting ? null : _voteFireOut,
    );
  }

  /// The area's centre and the 50 m it gathers reports from.
  Widget _mapExtract() {
    final c = _centre!;
    return Container(
      height: 140,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: context.pal.background,
        borderRadius: BorderRadius.circular(AppRadius.panel),
        border: Border.all(color: context.pal.line),
      ),
      child: FlutterMap(
        options: MapOptions(
          initialCenter: c,
          // ~1 m a pixel here, so the 50 m circle is ~100 px across.
          initialZoom: 17.2,
          backgroundColor: context.pal.background,
          interactionOptions: kMapGestures,
          onMapEvent: _follow.onMapEvent,
        ),
        children: [
          MapTiles.layer(light: context.pal.isLight),
          CircleLayer(
            circles: [
              MapAreas.incidentRadius(
                context.pal,
                c,
                metres: kClusterRadiusMetres,
              ),
            ],
          ),
          FireRipple(centres: [c]),
          MarkerLayer(
            rotate: true,
            markers: [
              Marker(
                point: c,
                width: MapMarker.target,
                height: MapMarker.target,
                child: MapMarker(kind: MapMarkerKind.incident, label: _title),
              ),
            ],
          ),
          YouAreHereLayer(follow: _follow),
          MapLocationButtons(
            follow: _follow,
            alignment: Alignment.bottomRight,
            padding: const EdgeInsets.all(8),
          ),
          MapTiles.attribution(),
        ],
      ),
    );
  }

  Widget _confidence() {
    final band = _area?['confidence_band'] as String?;
    final n = (_area?['n_score'] as num?)?.toDouble() ?? 0;
    final s = (_area?['s_score'] as num?)?.toDouble() ?? 0;
    final v = (_area?['v_score'] as num?)?.toDouble() ?? 0;
    final filled = switch (band) {
      'high' => 3,
      'medium' => 2,
      'low' => 1,
      _ => 0,
    };
    final spread = _reports < 2
        ? t('One report — no spread yet')
        : s <= 0
        ? t('Spread over 50 m')
        : t('Spread {m} m', {'m': ((1 - s) * kClusterRadiusMetres).round()});
    return Panel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Eyebrow(t('Confidence'), color: context.pal.muted),
              ),
              if (band != null) ...[
                Eyebrow(switch (band) {
                  'high' => t('High'),
                  'medium' => t('Medium'),
                  _ => t('Low'),
                }, color: context.pal.accent),
                const SizedBox(width: 8),
              ],
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: 3),
                Container(
                  width: 12,
                  height: 4,
                  decoration: BoxDecoration(
                    color: i < filled
                        ? AppColors.gradientStart
                        : context.pal.borderStrong,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          _Score(
            t('Corroboration'),
            _reports >= 10
                ? t('{n} reports — full weight', {'n': _reports})
                : t('{n} of 10 reports', {'n': _reports}),
            n,
          ),
          const SizedBox(height: 14),
          _Score(t('Spatial agreement'), spread, s),
          const SizedBox(height: 14),
          _Score(
            t('Source credibility'),
            t('Reporters average {n}%', {'n': (v * 100).round()}),
            v,
          ),
        ],
      ),
    );
  }

  Widget _progress() {
    final at = kResidentRail.indexOf(_status);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Eyebrow(t('Progress'), color: context.pal.muted),
        const SizedBox(height: 12),
        Semantics(
          label: t('Step {n} of {of}', {
            'n': at + 1,
            'of': kResidentRail.length,
          }),
          excludeSemantics: true,
          child: Row(
            children: [
              for (var i = 0; i < kResidentRail.length; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: i <= at
                          ? AppColors.gradientStart
                          : context.pal.borderStrong,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(residentWord(_status).toUpperCase(), style: context.type.subtitle),
        const SizedBox(height: 5),
        Text(
          _meaning(_status),
          style: context.type.bodySm.copyWith(color: context.pal.textSoft),
        ),
      ],
    );
  }

  /// The one action, and when it is not offered, why not.
  Widget _footer() {
    if (_area == null || _over) return const SizedBox.shrink();
    if (_mine == true) {
      return AppButton.secondary(
        t('You reported this — follow it'),
        height: 54,
        onPressed: _followMine,
      );
    }
    final away = _metresAway;
    if (away != null && away > kClusterRadiusMetres) {
      // A report joins an area only from within 50 m. From farther off it
      // would open a new incident where the reporter stands — not this one.
      return Text(
        t(
          "You're {distance} away. Reports join this fire only from within 50 "
          "m. For another fire, use SOS.",
          {'distance': _distance(away)},
        ),
        textAlign: TextAlign.center,
        style: context.type.caption.copyWith(color: context.pal.label),
      );
    }
    return AppButton(
      t('I see it too — add my report'),
      height: 54,
      onPressed: _addMyReport,
    );
  }
}

/// Within [kNearFireMetres] of a fire that is still going (v1.12.66): how
/// close, and what to do now. The live tone, as the 911 panels have it.
class _NearFire extends StatelessWidget {
  const _NearFire({required this.metres, required this.onCall911});

  final double metres;
  final VoidCallback onCall911;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Panel(
        key: const ValueKey('near-fire'),
        // Call 911's own 44 px tap height stands in for the bottom padding.
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        radius: AppRadius.card,
        color: pal.statusTint(pal.live),
        border: pal.statusMark(pal.live).withValues(alpha: 0.5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(AppIcons.warning, color: pal.live),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    t('This fire is about {distance} from you', {
                      'distance': formatDistance(metres),
                    }),
                    style: context.type.rowTitleLg,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              t(
                'Move away from the smoke and the fire, and keep the road '
                'clear for fire trucks. If anyone is trapped, call 911.',
              ),
              style: context.type.body,
            ),
            const SizedBox(height: 4),
            TextLink(t('Call 911'), onTap: onCall911, color: pal.live),
          ],
        ),
      ),
    );
  }
}

/// No distance, because location is off or not allowed: the way to see it.
class _LocationHint extends StatelessWidget {
  const _LocationHint({required this.onAllow});

  final VoidCallback onAllow;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(AppIcons.myLocation, size: 18, color: context.pal.label),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            t('Allow location to see how far this fire is from you.'),
            style: context.type.caption.copyWith(color: context.pal.label),
          ),
        ),
        TextLink(t('Allow'), onTap: onAllow),
      ],
    );
  }
}

/// A 28px fact chip under the title: status (tinted), reports, distance.
class _Fact extends StatelessWidget {
  const _Fact(this.text, {this.tone});

  final String text;
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final t = tone;
    // Figma CIT-05: dark draws the status in its tone at 16 % inside 45 %;
    // light fills the chip with it, under white (color/alarm/on-raised).
    final solid = t == null || !pal.isLight
        ? null
        : t == pal.live
        ? pal.liveSolid
        : t;
    return Container(
      constraints: const BoxConstraints(minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: t == null
            ? pal.surfaceGlass
            : solid ?? t.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(
          color: t == null ? pal.line : solid ?? t.withValues(alpha: 0.45),
        ),
      ),
      child: Text(
        text.toUpperCase(),
        style: context.type.tag.copyWith(
          color: solid != null ? Colors.white : t ?? pal.textSoft,
        ),
      ),
    );
  }
}

/// One confidence component: its name, the plain-language figure, the bar.
class _Score extends StatelessWidget {
  const _Score(this.label, this.value, this.fraction);

  final String label;
  final String value;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          // The figure at the right edge (Figma CIT-05), whatever the name
          // leaves of its half.
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: Text(
                label,
                style: context.type.label.copyWith(color: context.pal.textSoft),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: context.type.caption.copyWith(color: context.pal.label),
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Container(
          height: 4,
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: context.pal.borderStrong,
            borderRadius: BorderRadius.circular(2),
          ),
          child: FractionallySizedBox(
            widthFactor: fraction.clamp(0.0, 1.0).toDouble(),
            heightFactor: 1,
            child: const DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.gradientStart,
                borderRadius: BorderRadius.all(Radius.circular(2)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
