import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../alerts/fire_on_screen.dart';
import '../alerts/touch.dart';
import '../api/api_client.dart';
import '../api/last_answer.dart';
import '../diagnostics/report_timing.dart';
import '../location/place_names.dart';
import '../location/sos_location.dart';
import '../models/area_view.dart';
import '../models/field_ops.dart';
import '../models/resident_status.dart';
import '../theme.dart';
import '../widgets/design.dart';
import '../widgets/field_ops.dart';
import '../widgets/no_connection.dart';
import '../widgets/report_gate.dart';
import '../widgets/proximity_map.dart';
import '../i18n/fire_names.dart';
import '../i18n/i18n.dart';
import '../widgets/responsive_frame.dart';
import '../models/alarm_status.dart';
import '../widgets/alarm_status_banner.dart';
import '../widgets/toast.dart';

/// How far from a fire a neighbour is asked about it: the server's
/// NEIGHBORHOOD_RADIUS_M (app/workers/neighborhood.py; PRD v14 §4.2).
const double kNeighbourAlertMetres = 100;

/// Figma CIT-10, the 100 m neighbourhood alert: a "Nearby alert" badge, a map
/// of the fire's 100 m with you on it, and the Safety prompt card — "Do you
/// see it too?" (Report, Ignore) and "Are you safe?".
///
/// Report is a real report (v10 §2.2): it opens the same photo step as SOS,
/// with the GPS fix already started when this screen opened. Ignore is
/// exactly what POST /notifications/respond `ignore` does — it stops further
/// alerts for this area. The alert the server sends is a fire alert ("Alerto
/// sa Sunog"), so the screen says "a fire".
///
/// "Are you safe?" (PRD v14 §4.2, §4.11) offers what the server says this
/// resident may answer: "I am safe" from a server that takes only that, and
/// "I need help" and "Not in the area" once it takes them too. Nothing but
/// the resident's own tap records an answer, and once one is recorded the
/// card says what it did (Figma CIT-10B, 10C, 10D) over "Back to map".
///
/// Once the fire is over it asks nothing and says how it ended (v2.0.12):
/// whoever was told of a fire near them is told that it is out, too.
class NeighbourAlertScreen extends StatefulWidget {
  const NeighbourAlertScreen({super.key, required this.areaId, this.api});

  final String areaId;
  final ApiClient? api;

  @override
  State<NeighbourAlertScreen> createState() => _NeighbourAlertScreenState();
}

class _NeighbourAlertScreenState extends State<NeighbourAlertScreen>
    with ShowsFire {
  late final ApiClient _api = widget.api ?? ApiClient();
  final SosLocation _location = SosLocation.instance;
  Timer? _poll;

  Map<String, dynamic>? _area;
  String? _street;

  /// The answers the server says this resident may give now.
  List<SafetyAnswer> _choices = const [];
  SafetyAnswer? _answer;
  DateTime? _answeredAt;
  SafetyAnswer? _sendingAnswer;
  String? _answerError;

  Position? get _me => _location.position.value;

  /// An alert said it is out while this page was open: true at once, however
  /// slow the signal, and whatever an older read still says.
  bool _heardOut = false;

  /// How the fire ended ([residentOver]); null while it is live.
  String? get _ended {
    final status = residentStatus(
      _area?['status'] as String?,
      declinedAt: _area?['declined_at'],
    );
    return residentOver(status)
        ? status
        : _heardOut
        ? 'fire_out'
        : null;
  }

  @override
  String get fireShown => widget.areaId;

  @override
  bool get asks => _ended == null;

  @override
  bool onFireNews(FireNews news) {
    setState(() => _heardOut |= news.type == 'nearby_fire_out');
    unawaited(_load());
    return true;
  }

  @override
  void initState() {
    super.initState();
    _location.position.addListener(_rebuild);
    // Whichever way they answer, knowing where they are helps: the distance
    // and the map, a head start on the fix if they report, and where to
    // find them if they need help.
    _location.warmUp();
    _load();
    _loadAnswer();
    // As the fire's own page does: a fire that is not confirmed ends without
    // an alert to its neighbours.
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _location.position.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  final LastAnswer _answers = LastAnswer();

  Future<void> _load() async {
    try {
      final area = await _api.getArea(widget.areaId);
      if (!mounted) return;
      _answers.came();
      setState(() => _area = area);
      if (_ended != null) _poll?.cancel();
      final c = _centre;
      if (c == null || _street != null || AreaView(area).place != null) return;
      final name = await PlaceNames.of(c.latitude, c.longitude);
      if (mounted) setState(() => _street = name.street);
    } catch (_) {
      // Without the area the screen still asks the question. With one, it
      // says from when it is.
      if (mounted) setState(_answers.missed);
    }
  }

  /// What this resident has said about this fire, and what they may say. With
  /// no reply "Are you safe?" stays hidden: a button the server may refuse
  /// is worse than none, and Report and the hotlines do not depend on it.
  ///
  /// `choices` names the answers a server takes (backend v1.12.55); an
  /// older one says only whether "I am safe" is open (`can_say_safe`).
  Future<void> _loadAnswer() async {
    try {
      final state = await _api.getAlertAnswer(widget.areaId);
      if (!mounted) return;
      final said = _answerFor(state['response']);
      final offered = state['choices'];
      setState(() {
        _choices = offered is List
            ? [
                for (final a in SafetyAnswer.values)
                  if (offered.contains(a.wire)) a,
              ]
            : [if (state['can_say_safe'] == true) SafetyAnswer.safe];
        _answer = said;
        _answeredAt = said == null ? null : parseTime(state['responded_at']);
      });
    } catch (_) {}
  }

  static SafetyAnswer? _answerFor(Object? wire) {
    for (final a in SafetyAnswer.values) {
      if (a.wire == wire) return a;
    }
    return null;
  }

  Future<void> _say(SafetyAnswer answer) async {
    if (_sendingAnswer != null) return;
    setState(() {
      _sendingAnswer = answer;
      _answerError = null;
    });
    // "I need help" tells the responding team where to come: the fix this
    // screen has been warming up, or none, and the server uses the last one
    // the phone sent.
    final at = answer == SafetyAnswer.needHelp ? _me : null;
    try {
      await _api.respondToAlert(
        widget.areaId,
        answer.wire,
        lat: at?.latitude,
        lng: at?.longitude,
        accuracyM: at?.accuracy,
      );
      if (!mounted) return;
      Touch.sent();
      setState(() {
        _answer = answer;
        _answeredAt = DateTime.now();
        _sendingAnswer = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sendingAnswer = null;
        _answerError = e is ApiException && e.statusCode != 0
            ? e.message
            : t(
                'Your answer did not reach RepLiT. Check your signal and try '
                'again.',
              );
      });
    }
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

  LatLng? get _centre {
    final lat = (_area?['centroid_lat'] as num?)?.toDouble();
    final lng = (_area?['centroid_lng'] as num?)?.toDouble();
    return lat == null || lng == null ? null : LatLng(lat, lng);
  }

  double? get _metresAway {
    final c = _centre;
    final me = _me;
    if (c == null || me == null) return null;
    return const Distance().as(
      LengthUnit.Meter,
      LatLng(me.latitude, me.longitude),
      c,
    );
  }

  /// "Near F. Victor Street · 80 m from you": the card's eyebrow, in the
  /// accent ink on both grounds (6 November list; Figma CIT-10).
  String get _where {
    final away = _metresAway;
    final name = fireName(_area?['designation'] as String?);
    final parts = [
      if (name.isNotEmpty) name,
      if (away != null)
        t('{distance} from you', {
          'distance': away < 1000
              ? '${away.round()} m'
              : '${(away / 1000).toStringAsFixed(1)} km',
        }),
    ];
    return parts.isEmpty ? t('Nearby') : parts.join(' · ');
  }

  /// "F. Victor Street" from "Near F. Victor Street, Barangay 76 Zone 10,
  /// Pasay" (v2.0.5) and from "Near F. Victor Street corner Tramo Street", or
  /// the phone's own street lookup.
  String? get _streetName {
    final area = _area;
    final said = area == null ? null : AreaView(area).place;
    if (said != null) return said.street ?? said.place;
    var name = ((_area?['designation'] as String?) ?? '').trim();
    if (!name.startsWith('Near ')) return _street;
    name = name.substring(5);
    final corner = name.indexOf(' corner ');
    if (corner > 0) name = name.substring(0, corner);
    return name.isEmpty ? _street : name;
  }

  /// "F. Victor Street, Barangay 76 · 9:41 PM": where, from the server's
  /// place line (the eyebrow already says "near"), and when it was reported.
  String get _place {
    var line = withoutNear((_area?['place_line'] as String?) ?? '');
    if (line.isEmpty) line = _street ?? '';
    final at = DateTime.tryParse('${_area?['reported_at']}')?.toLocal();
    return [
      if (line.isNotEmpty) line,
      if (at != null) clockText(at),
    ].join(' · ');
  }

  String get _footnote =>
      t('Report opens the camera. Ignore stops alerts for this fire.');

  void _yes() {
    // Best-effort: the photo report that follows is the real answer, and
    // filing it stops the alerts for this Area by itself.
    unawaited(
      _api.respondToAlert(widget.areaId, 'report').catchError((Object _) {}),
    );
    ReportTiming.instance.start('neighbour_alert');
    _location.warmUp();
    // "Reporting paused" instead, when the phone knows it is (v1.12.52).
    openReportCamera(context, replace: true);
  }

  bool _sending = false;

  Future<void> _no() async {
    if (_sending) return;
    setState(() => _sending = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _api.respondToAlert(widget.areaId, 'ignore');
    } catch (_) {
      // Not recorded: the alerts would keep coming, so say so and stay.
      if (!mounted) return;
      setState(() => _sending = false);
      messenger.toast(
        t('Your answer did not reach RepLiT. Check your signal and try again.'),
        ToastTone.error,
      );
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    messenger.toast(
      t("You won't be asked about this one again."),
      ToastTone.info,
    );
  }

  @override
  Widget build(BuildContext context) => FullBleed(child: _fullScreen(context));

  Widget _fullScreen(BuildContext context) {
    final ended = _ended;
    return Scaffold(
      backgroundColor: context.pal.background,
      body: SafeArea(
        child: FootedScroll(
          padding: const EdgeInsets.fromLTRB(24, 36, 24, 30),
          gap: 24,
          content: [
            NoConnection(
              ended == null ? _answers.lostSince : null,
              padding: const EdgeInsets.only(bottom: 16),
            ),
            _badges(ended),
            const SizedBox(height: 16),
            _proximityMap(ended),
            const SizedBox(height: 16),
            AnimatedSwitcher(
              duration: Motion.of(context).state,
              layoutBuilder: (now, before) => Stack(
                alignment: Alignment.topCenter,
                children: [...before, ?now],
              ),
              child: Column(
                key: ValueKey(ended),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: ended == null ? _questions() : _over(ended),
              ),
            ),
          ],
          // Answered, or over, the card says what happened; this takes them
          // on.
          footer: _answer == null && ended == null
              ? const SizedBox.shrink()
              : AppButton.secondary(
                  t('Back to map'),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
        ),
      ),
    );
  }

  Widget _call911Link() => Align(
    alignment: Alignment.centerLeft,
    child: TextLink(t('Need help now? Call 911'), onTap: _call911),
  );

  List<Widget> _questions() {
    final asking = _choices.isNotEmpty || _answer != null;
    return [
      SafetyPromptCard(
        eyebrow: _where,
        // Near *you*: the server finds neighbours by where their phone last
        // was, not by a home address.
        title: t('Fire reported near you'),
        place: _place,
        onReport: _yes,
        onIgnore: _no,
        ignoring: _sending,
        onSafety: asking ? _say : null,
        choices: _choices,
        answer: _answer,
        answeredAt: _answeredAt == null ? null : clockText(_answeredAt!),
        pendingAnswer: _sendingAnswer,
        safetyError: _answerError,
        onCall911: _call911,
      ),
      // A server that does not take "I need help" yet: 911 is the way.
      if (_answer == null &&
          _choices.isNotEmpty &&
          !_choices.contains(SafetyAnswer.needHelp))
        _call911Link(),
      const SizedBox(height: 12),
      Text(
        _footnote,
        style: context.type.caption.copyWith(color: context.pal.label),
      ),
    ];
  }

  /// How it ended. Whoever had asked for help may still need it.
  List<Widget> _over(String ended) => [
    NearbyOverCard(status: ended, eyebrow: _where, place: _place),
    if (_answer == SafetyAnswer.needHelp) _call911Link(),
  ];

  /// "Nearby alert", and BFP's alarm level beside it once there is one
  /// (22 Nov 2026: the alarm status is seen everywhere). The card says that a
  /// fire is out, larger.
  Widget _badges(String? ended) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          StatusBadge(
            t('Nearby alert'),
            tone: ended == null ? context.pal.accent : context.pal.muted,
          ),
          if (ended == null) AlarmBadge(AlarmStatus.of(_area)),
        ],
      ),
    );
  }

  /// The fire's 100 m, the fire and you (Figma CIT-10).
  Widget _proximityMap(String? ended) {
    final me = _me;
    return ProximityMap(
      fire: _centre,
      you: me == null ? null : LatLng(me.latitude, me.longitude),
      metres: kNeighbourAlertMetres,
      label: _streetName ?? t('Incident'),
      live: ended == null,
    );
  }
}
