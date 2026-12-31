import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../alerts/touch.dart';
import '../api/account_check.dart';
import '../api/api_client.dart';
import '../api/notification_router.dart';
import '../api/reporting_standing.dart';
import '../api/session.dart';
import '../api/session_end.dart';
import '../api/report_queue.dart';
import '../diagnostics/report_timing.dart';
import '../location/place_names.dart';
import '../location/sos_location.dart';
import '../models/active_report.dart';
import '../theme.dart';
import '../tutorial/lit_lessons.dart';
import '../tutorial/practice.dart';
import '../widgets/app_nav_bar.dart';
import '../widgets/coordinator_kit.dart' show AgencyCard;
import '../widgets/design.dart';
import '../widgets/staff_shell.dart' show StaffAccount;
import 'camera_capture_screen.dart';
import 'report_status_screen.dart';
import 'reporting_paused_screen.dart';
import '../widgets/app_icons.dart';
import '../i18n/i18n.dart';
import '../widgets/no_emoji.dart';
import '../widgets/toast.dart';

/// One choice in "Who should respond": the agency the server knows and the
/// word a resident knows.
typedef _Agency = ({String key, String label});

/// Fire is locked on. Every RepLiT report is a fire report, so the Fire
/// Volunteers are always asked; the other three are added on top of it. The
/// server holds to the same rule (POST /reports/submit puts fire_volunteer
/// first whatever the app sends).
const String _lockedAgency = 'fire_volunteer';

const List<_Agency> _agencies = [
  (key: 'fire_volunteer', label: 'Fire'),
  (key: 'medical', label: 'Medical'),
  (key: 'police', label: 'Police'),
  (key: 'barangay', label: 'Barangay'),
];

/// "08 Report" from the REPLIT-OVERHAUL Figma — "What are we sending?".
///
/// The frame opens this screen straight from the SOS hold with an empty
/// viewfinder ("Tap to capture"). The app keeps camera-first — the hold
/// opens the camera, the photo is the one thing the server insists on, and
/// the GPS fix finishes while it is taken (v10 §6) — so this screen arrives
/// with the photo already in the viewfinder, and tapping it retakes.
///
/// Agencies are multi-select, not the frame's single choice: /reports/submit
/// takes a list, and a resident who needs an ambulance and a fire truck should
/// be able to say so. The frame's "Location already sent" is not claimed —
/// nothing is sent until "Send report" — so the chip says whether the fix is
/// in hand.
///
/// The location is [SosLocation]'s fix, which may still be arriving when this
/// screen opens. "Send report" waits for it only if it has not. With no answer
/// from the server at all, the report is saved on the phone ([ReportQueue]).
class SosReportScreen extends StatefulWidget {
  const SosReportScreen({
    super.key,
    required this.photoBytes,
    this.address,
    this.api,
  });

  final List<int> photoBytes;
  final String? address;
  final ApiClient? api;

  @override
  State<SosReportScreen> createState() => _SosReportScreenState();
}

class _SosReportScreenState extends State<SosReportScreen> {
  late final ApiClient _api = widget.api ?? ApiClient();
  final SosLocation _location = SosLocation.instance;
  final TextEditingController _notes = TextEditingController();
  final Map<String, bool> _selected = {
    'fire_volunteer': true,
    'medical': false,
    'police': false,
    'barangay': false,
  };

  /// One list for as long as the photo is the same: with a new one at each
  /// change of the page, the picture blinked.
  late Uint8List _photo = Uint8List.fromList(widget.photoBytes);
  late String? _address = widget.address;

  bool _submitting = false;

  /// It is with the server: the button says so before the page moves on.
  bool _sent = false;

  /// True while a pressed "Send" is still waiting on the GPS fix.
  bool _waitingForFix = false;

  /// Opened in the LIT tutorial's practice report: Send is "Submit
  /// Practice Report", and sends nothing.
  final bool _practice = Practice.active;

  /// How long sending may take in an app that has not reached the server
  /// since it was opened. After that the report is saved, and goes on trying.
  static const Duration _patience = Duration(seconds: 15);

  Position? get _position => _location.position.value;

  @override
  void initState() {
    super.initState();
    ReportComposer.enter();
    unawaited(_nameThePlace());
    _location.position.addListener(_rebuild);
    _location.problem.addListener(_rebuild);
    if (_practice) {
      Practice.resets.addListener(_resetChoices);
      Practice.tell(PracticeEvent.reportOpened);
    }
  }

  @override
  void dispose() {
    ReportComposer.leave();
    Practice.resets.removeListener(_resetChoices);
    _location.position.removeListener(_rebuild);
    _location.problem.removeListener(_rebuild);
    _notes.dispose();
    super.dispose();
  }

  void _rebuild() {
    if (!mounted) return;
    setState(() {});
    unawaited(_nameThePlace());
  }

  /// The place in words, when the photo was taken before the phone had it.
  Future<void> _nameThePlace() async {
    final at = _position;
    if (at == null || _address != null) return;
    final place = (await PlaceNames.of(at.latitude, at.longitude)).short;
    if (mounted && place != null) setState(() => _address = place);
  }

  /// The practice's choice of who responds, back to Fire alone.
  void _resetChoices() {
    if (!mounted) return;
    setState(() => _selected.updateAll((key, _) => key == _lockedAgency));
  }

  /// Submit Practice Report: nothing is sent, kept or timed. "Getting you
  /// help" opens on the practice report, over this form.
  void _practiceSend() {
    final at = _position;
    Navigator.of(context).push(
      ReportStatusScreen.practiceRoute(
        lat: at?.latitude ?? 0,
        lng: at?.longitude ?? 0,
      ),
    );
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).toast(message, ToastTone.error, _aboveSend);
  }

  /// A plain note, not an error: the red [_toast] is for what went wrong.
  void _note(String message) {
    ScaffoldMessenger.of(context).toast(message, ToastTone.info, _aboveSend);
  }

  final GlobalKey _send = GlobalKey();

  /// The room a message leaves free, so that it never lies on Send report:
  /// after a report that did not go out, that is what to press next (v2.0.8).
  double get _aboveSend {
    final button = _send.currentContext?.findRenderObject();
    if (button is! RenderBox || !button.hasSize) return 0;
    final view = MediaQuery.of(context);
    final foot =
        view.size.height -
        math.max(view.viewInsets.bottom, view.viewPadding.bottom);
    return math.max(0, foot - button.localToGlobal(Offset.zero).dy);
  }

  Future<void> _retake() async {
    final shot = await Navigator.of(context).push<RetakenPhoto>(
      MaterialPageRoute(
        builder: (_) => const CameraCaptureScreen(retake: true),
      ),
    );
    if (shot == null || !mounted) return;
    setState(() {
      _photo = Uint8List.fromList(shot.bytes);
      _address = shot.address ?? _address;
    });
  }

  Future<void> _requestHelp() async {
    // A report can have gone out while this one was being written — one that
    // waited offline, say. One report at a time: go to that one instead,
    // unless its fire is over.
    if (ActiveReportStore.mine != null) {
      setState(() => _submitting = true);
      await ActiveReportStore.letGoIfOver(api: _api);
      if (!mounted) return;
      setState(() => _submitting = false);
    }
    if (ReportStatusScreen.redirectIfReporting(context)) return;
    // Fire first and always; the rest as ticked.
    final agencies = {
      _lockedAgency,
      ..._selected.entries.where((e) => e.value).map((e) => e.key),
    }.toList();

    final timing = ReportTiming.instance;
    timing.mark('send_pressed');
    final session = Session.instance.current;
    setState(() {
      _submitting = true;
      _waitingForFix = _position == null;
    });
    Position? pos;
    try {
      // Usually already here: it has been working since the SOS hold began.
      pos = await _location.forReport();
      if (!mounted) return;
      setState(() => _waitingForFix = false);
      if (pos == null) {
        timing.finish(outcome: 'no_location');
        _toast(
          _location.problem.value ??
              t(
                'Could not pinpoint your location. Move near a window or outdoors and try again.',
              ),
        );
        return;
      }
      timing.mark('upload_started');
      final sending = _api.submitReport(
        lat: pos.latitude,
        lng: pos.longitude,
        accuracyM: pos.accuracy,
        agencies: agencies,
        notes: _notes.text.trim(),
        photoBytes: _photo,
      );
      // Opened without an answer from the server, and still none (v2.0.16): a
      // connection that isn't there can take two minutes to say so, and
      // nobody waits that long in front of a fire.
      final data = await (AccountCheck.instance.waiting.value
          ? sending.timeout(_patience)
          : sending);
      timing.mark('server_ack');
      timing.finish(outcome: 'sent');
      if (!mounted) return;
      setState(() => _sent = true);
      // No sound: Reported is the one stage a resident does not hear
      // (v1.12.23). The first recording plays when the incident is verified.
      await _showSuccess(data, agencies, pos);
    } on ApiException catch (e) {
      // Nothing against the report: the server is down, or something about
      // the account comes first. It is saved like one without a signal
      // (v2.0.16); before, it stayed here with a message, or went with this
      // page.
      final at = pos;
      final signedOut = e.statusCode == 401;
      final left = hasItsOwnPage(e);
      if (at != null && (signedOut || left || noAnswerFrom(e))) {
        return await _saveForLater(
          at,
          agencies,
          reached: true,
          then: signedOut
              ? () => SessionEnd.now(session)
              : left
              ? () async => true
              : null,
        );
      }
      timing.finish(outcome: 'rejected');
      // Paused after prank reports (backend v1.12.41): when they can report
      // again, why, and 911 — not a toast.
      if (e.code == ReportingStanding.errorCode && mounted) {
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => ReportingPausedScreen(api: _api),
          ),
        );
        return;
      }
      // 409: the server has a live report from this person that the phone
      // had lost track of. Follow that one rather than leave them here.
      if (e.statusCode == 409 &&
          await ActiveReportStore.recover(api: _api) != null &&
          mounted &&
          ReportStatusScreen.redirectIfReporting(context)) {
        return;
      }
      _toast(e.message);
    } catch (_) {
      // No answer at all — no signal, most likely. With a fix in hand the
      // report is not lost: it is saved on the phone and sends itself when
      // the signal returns ("05 Map — offline queue"). The map shows it.
      final at = pos;
      if (at == null) {
        timing.finish(outcome: 'failed');
        _toast(t('Could not submit the report. Check your connection.'));
      } else {
        await _saveForLater(at, agencies);
      }
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
          _waitingForFix = false;
        });
      }
    }
  }

  /// [then] goes to the page that comes after, in place of the map. False when
  /// it can't.
  Future<void> _saveForLater(
    Position pos,
    List<String> agencies, {
    bool reached = false,
    Future<bool> Function()? then,
  }) async {
    final timing = ReportTiming.instance;
    try {
      await ReportQueue.instance.enqueue(
        lat: pos.latitude,
        lng: pos.longitude,
        accuracyM: pos.accuracy,
        agencies: agencies,
        notes: _notes.text.trim(),
        photoBytes: _photo,
        testing: ReportComposer.testing,
        reached: reached,
      );
    } catch (_) {
      timing.finish(outcome: 'failed');
      _toast(
        t('Could not submit the report or save it. Check your connection.'),
      );
      return;
    }
    timing.finish(outcome: 'queued');
    if (!mounted) return;
    // It has not gone out yet.
    Touch.problem();
    if (then != null && await then()) return;
    if (!mounted) return;
    AppNavBar.switchTo(context, AppTab.map);
  }

  Future<void> _showSuccess(
    Map<String, dynamic> data,
    List<String> agencies,
    Position pos,
  ) async {
    // A coordinator's or responder's report starts acknowledged by their
    // organization (backend v1.12.44; 19 Nov 2026, "Acknowledged on
    // sending"): it opens as the incident they work, where they respond,
    // not as a resident's tracker.
    final me = StaffAccount.current;
    final areaId = data['area_id'] as String?;
    if (areaId != null && worksIncidentsInApp(me)) {
      final navigator = Navigator.of(context);
      ScaffoldMessenger.of(context).toast(
        data['acknowledged'] == true
            ? t('Reported and acknowledged. Staff on duty were alerted.')
            : t('Reported. Staff on duty were alerted.'),
        ToastTone.success,
      );
      navigator.popUntil((route) => route.isFirst);
      await NotificationRouter(
        api: _api,
      ).openStaffIncident(navigator, areaId, me!);
      return;
    }
    // Felt here: a crew's is, with the message that says it went out.
    Touch.sent();
    final createdRaw = data['created_at'] as String?;
    DateTime when;
    try {
      when = createdRaw != null
          ? DateTime.parse(createdRaw).toLocal()
          : DateTime.now();
    } catch (_) {
      when = DateTime.now();
    }
    final seen = Future<void>.delayed(AppButton.doneFor(context));
    // From here the report is the thing the app is for: reopening the app or
    // pressing SOS again comes back to it, until the resident says Done.
    final report = ActiveReport(
      owner: Session.instance.email ?? '',
      reportId: data['id'] as String?,
      areaId: data['area_id'] as String?,
      designation: (data['area_designation'] as String?) ?? '—',
      lat: pos.latitude,
      lng: pos.longitude,
      submittedAt: when,
      agencies: agencies,
      message: data['message'] as String?,
    );
    await ActiveReportStore.start(report);
    await seen;
    if (!mounted) return;
    // Over the map, with the dial and this form gone: Back from the report
    // is the map, not a filled-in form or a dial to send it again.
    ReportStatusScreen.showOverMap(context, report, justSent: true);
  }

  /// "You report as Capt. R. Alonzo, Pasay Fire Volunteers — counted as
  /// fully trusted." (C23): a staff account's report carries V = 1.0
  /// (PRD v14 §4.1). Null for a resident.
  String? _staffLine() {
    final me = StaffAccount.current;
    final role = me?['role'];
    if (me == null || (role != 'sub_admin' && role != 'response_team')) {
      return null;
    }
    final name = (me['full_name'] as String?)?.trim();
    final org = (me['organization_name'] as String?)?.trim();
    final who = [
      if (name != null && name.isNotEmpty) name,
      if (org != null && org.isNotEmpty) org,
    ].join(', ');
    return who.isEmpty
        ? t('You report as staff — counted as fully trusted.')
        : t('You report as {who} — counted as fully trusted.', {'who': who});
  }

  // -------------------------------------------------------------- build ---
  @override
  Widget build(BuildContext context) => PracticeBack(child: _page(context));

  Widget _page(BuildContext context) {
    final chosen = _selected.values.where((v) => v).length;
    return Scaffold(
      backgroundColor: context.pal.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            // 12 Nov 2026: the page fits the screen, with no scrolling. Its
            // spacing eases from a short phone to a tall one, and the photo
            // takes the room that is left: 214 tall as in the frame, and
            // never under 88. With the keyboard up, the page scrolls.
            final roomy = FitPage.roominess(context, box.maxHeight);
            double ease(double short, double tall) =>
                short + (tall - short) * roomy;
            final cramped = FitPage.cramped(context, box.maxHeight);
            final back = BackWell(
              onTap: _submitting ? () {} : () => Navigator.of(context).pop(),
            );
            final title = Text(
              t('REPORT A FIRE'),
              style: context.type.heading1,
            );
            return FitPage(
              padding: EdgeInsets.fromLTRB(24, ease(6, 26), 24, ease(12, 30)),
              gap: ease(10, 32),
              flexMin: 88,
              flexMax: 180,
              // On the shortest phones the preview gives way before the page
              // scrolls: the photo is already taken, a tap retakes it.
              flexFloor: cramped ? 56 : 72,
              keepFlex: true,
              top: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (cramped)
                    // As on the camera, the step before.
                    Row(
                      children: [
                        back,
                        const SizedBox(width: 16),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: title,
                          ),
                        ),
                      ],
                    )
                  else ...[
                    // Figma CIT-07: the back button alone; where the report
                    // is from sits over Send.
                    Align(alignment: Alignment.centerLeft, child: back),
                    SizedBox(height: ease(8, 20)),
                    title,
                  ],
                  SizedBox(height: ease(6, 10)),
                  Text(
                    // C23 / R20: a Coordinator or Responder reporting.
                    _staffLine() ??
                        t(
                          'Fire is always included. Add any other help you need.',
                        ),
                    style: context.type.bodySm.copyWith(
                      color: context.pal.textSoft,
                    ),
                  ),
                  SizedBox(height: ease(10, 20)),
                  Eyebrow(t('Who should respond'), color: context.pal.muted),
                  const SizedBox(height: 8),
                  PracticeTarget(
                    id: LitTargets.form,
                    child: _agencyGrid(roomy),
                  ),
                  SizedBox(height: ease(10, 24)),
                  Row(
                    children: [
                      Expanded(
                        child: Eyebrow(
                          t('Photo of the scene'),
                          color: context.pal.muted,
                        ),
                      ),
                      Eyebrow(t('Required'), color: context.pal.accent),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
              ),
              flex: PracticeTarget(id: LitTargets.form, child: _viewfinder()),
              bottom: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                // Its own height: with a floor, FitPage offers the bottom
                // part a most, not a size.
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(height: ease(10, 26)),
                  Text(
                    t('Anything else'),
                    style: context.type.label.copyWith(
                      color: context.pal.textSoft,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    inputFormatters: const [NoEmojiFormatter()],
                    controller: _notes,
                    minLines: 1,
                    maxLines: 4,
                    style: context.type.input,
                    decoration: InputDecoration(
                      hintText: t('Optional — what responders should know'),
                      hintStyle: context.type.input.copyWith(
                        color: context.pal.muted,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  PracticeTarget(
                    id: LitTargets.location,
                    // One line on a short phone, where every line counts.
                    child: _locationLine(lines: roomy < 0.5 ? 1 : 2),
                  ),
                ],
              ),
              footer: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_waitingForFix) ...[
                    Text(
                      t(
                        'Finding your location. Your report sends right after.',
                      ),
                      textAlign: TextAlign.center,
                      style: context.type.caption.copyWith(
                        color: context.pal.accent,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  PracticeTarget(
                    key: _send,
                    id: LitTargets.send,
                    child: AppButton(
                      _practice
                          ? Practice.sendLabel
                          : chosen == 0
                          ? t('Choose who to call')
                          : t('Send report'),
                      run: true,
                      busy: _submitting,
                      busyLabel: t('Sending…'),
                      done: _sent,
                      doneLabel: t('Sent'),
                      onPressed: _practice
                          ? _practiceSend
                          : _submitting || chosen == 0 || _photo.isEmpty
                          ? null
                          : _requestHelp,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// Where the report is from (Figma CIT-07): "Location locked ·
  /// Geotagged, F. Victor Street, Barangay 76" — or that it is still being
  /// found, or cannot be (Send says why). (The old frame's "Location already sent" would be untrue: the
  /// location goes with the report, on "Send report".) With one line to say
  /// it in, only "Geotagged, F. Victor Street, Barangay 76"; a longer place
  /// takes the lines it needs (v2.0.14).
  Widget _locationLine({int lines = 2}) {
    final pos = _position;
    if (pos == null) {
      final stuck = _location.problem.value != null;
      return Row(
        children: [
          LiveDot(color: context.pal.warn, size: 6),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              stuck ? t('No location yet') : t('Finding your location…'),
              maxLines: lines,
              overflow: TextOverflow.ellipsis,
              style: context.type.bodySm.copyWith(color: context.pal.warn),
            ),
          ),
        ],
      );
    }
    final place = _address ?? degrees(pos.latitude, pos.longitude);
    return Text(
      lines == 1
          ? t('Geotagged, {place}', {'place': place})
          : t('Location locked · Geotagged, {place}', {'place': place}),
      style: context.type.bodySm.copyWith(color: context.pal.textSoft),
    );
  }

  /// The four agencies, two by two: cards 60 tall and 16 apart as in the
  /// frame on a tall phone, 48 and 8 on a short one ([FitPage.roominess]).
  Widget _agencyGrid(double roomy) {
    Widget row(_Agency a, _Agency b) => Row(
      children: [
        Expanded(child: _agencyCard(a, roomy)),
        const SizedBox(width: 8),
        Expanded(child: _agencyCard(b, roomy)),
      ],
    );
    return Column(
      children: [
        row(_agencies[0], _agencies[1]),
        SizedBox(height: 8 + 8 * roomy),
        row(_agencies[2], _agencies[3]),
      ],
    );
  }

  Widget _agencyCard(_Agency a, double roomy) {
    final locked = a.key == _lockedAgency;
    final on = locked || (_selected[a.key] ?? false);
    final card = AgencyCard(
      agency: a.key,
      label: t(a.label),
      selected: on,
      locked: locked,
      minHeight: 48 + 12 * roomy,
      onTap: _submitting
          ? null
          : locked
          // A tap on the locked card says why it will not untick, rather
          // than doing nothing.
          ? () => _note(
              t('Fire is always included. Add any other help you need.'),
            )
          : () {
              setState(() => _selected[a.key] = !on);
              if (_practice) {
                Practice.tell(PracticeEvent.agencyChanged, (a.key, !on));
              }
            },
    );
    // The agency the LIT tutorial's practice chooses.
    return a.key == LitTargets.medicalAgency
        ? PracticeTarget(id: LitTargets.medical, child: card)
        : card;
  }

  /// The viewfinder (Figma CIT-07): the photo in coral brackets, and a tap
  /// to take it again — or "Tap to capture" until there is one.
  Widget _viewfinder() {
    final has = _photo.isNotEmpty;
    return Semantics(
      button: true,
      label: has
          ? t('Photo of the scene. Tap to take it again.')
          : t('Photo of the scene. Tap to capture.'),
      child: GestureDetector(
        onTap: _submitting ? null : _retake,
        // As tall as the page leaves it: 180 in the frame.
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: context.pal.background,
            borderRadius: BorderRadius.circular(AppRadius.panel),
            border: Border.all(color: context.pal.line),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (has) ...[
                Image.memory(_photo, fit: BoxFit.cover, gaplessPlayback: true),
                // Keeps the chip legible over a bright photo.
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x000B0B0B), Color(0xB30B0B0B)],
                      stops: [0.5, 1],
                    ),
                  ),
                ),
              ] else
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CustomPaint(
                        size: const Size.square(34),
                        painter: _CameraPainter(context.pal.label),
                      ),
                      const SizedBox(height: 10),
                      Eyebrow(t('Tap to capture'), color: context.pal.muted),
                    ],
                  ),
                ),
              CustomPaint(painter: _BracketPainter(context.pal.selectedEdge)),
              if (has)
                Positioned(
                  right: 17,
                  bottom: 19,
                  child: _FrameChip(
                    leading: Icon(
                      AppIcons.photoCamera,
                      size: 12,
                      color: Colors.white,
                    ),
                    text: t('Retake'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A dark chip laid over the viewfinder photo.
class _FrameChip extends StatelessWidget {
  const _FrameChip({required this.leading, required this.text});

  final Widget leading;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 26),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xD10B0B0B),
        borderRadius: BorderRadius.circular(AppRadius.chip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          leading,
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              text.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.type.tag.copyWith(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

/// The empty viewfinder's camera, in outline: Figma's 34 px drawing (CIT-07)
/// in two round 2.27 px strokes, the body and the lens.
class _CameraPainter extends CustomPainter {
  const _CameraPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.267
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    const round = Radius.circular(3.54);
    final body = Path()
      ..moveTo(4.25, 12.04)
      ..arcToPoint(const Offset(7.79, 8.5), radius: round)
      ..lineTo(10.2, 8.5)
      ..lineTo(12.04, 5.67)
      ..lineTo(20.54, 5.67)
      ..lineTo(22.38, 8.5)
      ..lineTo(26.21, 8.5)
      ..arcToPoint(const Offset(29.75, 12.04), radius: round)
      ..lineTo(29.75, 23.38)
      ..arcToPoint(const Offset(26.21, 26.92), radius: round)
      ..lineTo(7.79, 26.92)
      ..arcToPoint(const Offset(4.25, 23.38), radius: round)
      ..close();
    canvas
      ..drawPath(body, pen)
      ..drawCircle(const Offset(17, 17.71), 5.1, pen);
  }

  @override
  bool shouldRepaint(_CameraPainter old) => old.color != color;
}

/// The viewfinder's four coral corner brackets: 32px arms, 8px corner
/// radius, 15px in from each edge.
class _BracketPainter extends CustomPainter {
  const _BracketPainter(this.accent);

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 15.0;
    const arm = 32.0;
    const r = 8.0;
    final paint = Paint()
      ..color = accent
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    // [sx], [sy] point inward from the corner at [o].
    void corner(Offset o, double sx, double sy) {
      final path = Path()
        ..moveTo(o.dx, o.dy + sy * arm)
        ..lineTo(o.dx, o.dy + sy * r)
        ..arcToPoint(
          Offset(o.dx + sx * r, o.dy),
          radius: const Radius.circular(r),
          clockwise: sx * sy > 0,
        )
        ..lineTo(o.dx + sx * arm, o.dy);
      canvas.drawPath(path, paint);
    }

    corner(const Offset(inset, inset), 1, 1);
    corner(Offset(size.width - inset, inset), -1, 1);
    corner(Offset(inset, size.height - inset), 1, -1);
    corner(Offset(size.width - inset, size.height - inset), -1, -1);
  }

  @override
  bool shouldRepaint(_BracketPainter old) => old.accent != accent;
}
