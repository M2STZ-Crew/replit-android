import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../alerts/touch.dart';
import '../api/api_client.dart';
import '../api/push_service.dart';
import '../api/account_check.dart';
import '../api/report_queue.dart';
import '../diagnostics/report_timing.dart';
import '../location/location_ask.dart';
import '../location/sos_location.dart';
import '../models/active_report.dart';
import '../sound/hold_tone.dart';
import '../theme.dart';
import '../tutorial/lit_lessons.dart';
import '../tutorial/practice.dart';
import '../widgets/app_nav_bar.dart';
import '../widgets/coordinator_kit.dart' show AlertTone, InlineAlert;
import '../widgets/design.dart';
import '../widgets/hold_button.dart';
import '../widgets/report_gate.dart';
import '../widgets/sos_beat.dart';
import 'camera_capture_screen.dart';
import 'report_status_screen.dart';
import 'reporting_paused_screen.dart';
import '../widgets/app_icons.dart';
import '../i18n/i18n.dart';
import '../widgets/responsive_frame.dart';

/// "CIT-06 — SOS · hold to report" from REPLIT (MAIN) — the screen behind the
/// SOS pill.
///
/// The two-second hold is deliberate friction — a single tap on a big button
/// in a pocket would flood dispatchers with false alarms. The design wraps that
/// in reassurance rather than alarm: "Ready to report", a calm status badge,
/// the promise that nothing is sent until Send, and one hard line about false
/// alerts at the bottom. The frame's badge is fixed text; this one reports
/// the real location and signal state.

/// How long the SOS button is held to start a report (12 Nov 2026: "changed
/// the 3-seconds hold to 2-seconds hold of SOS button. 3-seconds are too
/// long"). The LIT tutorial's practice dial holds for the same.
const Duration kSosHold = Duration(seconds: 2);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _hold =
      AnimationController(
        vsync: this,
        duration: kSosHold,
        // Two seconds on every phone: with animations removed Flutter would
        // cut it to a tenth of one, and a touch would do (until v2.0.8).
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((status) {
        _held.value = status != AnimationStatus.dismissed;
        if (status == AnimationStatus.completed) _triggerSos();
      });

  /// A thumb is on the dial, and the hold is running.
  final ValueNotifier<bool> _held = ValueNotifier(false);

  /// Location services on and permitted. Null until checked, or when the
  /// platform will not say.
  bool? _locationOk;

  /// Only the approximate location is allowed, which is up to 2 km off. Better
  /// put right now than in front of a fire (v2.0.17).
  bool _approximate = false;

  /// Opened in the LIT tutorial's practice report: the hold is the real
  /// one, and opens the real camera, but nothing is timed or redirected.
  final bool _practice = Practice.active;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ReportQueue.instance.offline.addListener(_rebuild);
    AccountCheck.instance.waiting.addListener(_rebuild);
    _checkLocation();
    HoldTone.instance.ready();
    if (_practice) {
      Practice.tell(PracticeEvent.sosOpened);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkReporting());
    }
  }

  /// One report at a time: with one already out, the dial is not where the
  /// resident belongs. The server is asked too, for a report this phone lost
  /// track of (a reinstall, a second phone).
  Future<void> _checkReporting() async {
    if (!mounted || ReportStatusScreen.redirectIfReporting(context)) return;
    final report = await ActiveReportStore.recover();
    if (mounted && report != null) {
      ReportStatusScreen.redirectIfReporting(context);
      return;
    }
    // Whether reporting is paused after prank reports (v1.12.52), kept for
    // the SOS button; and the lesson once, when a new strike's is due.
    if (mounted) await showStrikeLessonIfDue(context, ApiClient());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Keep location fresh so this user stays reachable by nearby-incident
      // alerts — and re-read the pill, in case they just switched GPS on.
      PushService.instance.refreshLocation();
      _checkLocation();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ReportQueue.instance.offline.removeListener(_rebuild);
    AccountCheck.instance.waiting.removeListener(_rebuild);
    if (_hold.isAnimating) _quiet();
    _hold.dispose();
    _held.dispose();
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  Future<void> _checkLocation() async {
    try {
      final on = await Geolocator.isLocationServiceEnabled();
      final perm = await Geolocator.checkPermission();
      final ok =
          on &&
          (perm == LocationPermission.always ||
              perm == LocationPermission.whileInUse);
      final approximate = ok && !await LocationAsk.isExact();
      if (mounted) {
        setState(() {
          _locationOk = ok;
          _approximate = approximate;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _locationOk = null);
    }
  }

  Future<void> _fixLocation() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        await Geolocator.openLocationSettings();
      } else {
        final perm = _approximate
            ? await Geolocator.checkPermission()
            : await LocationAsk.request();
        if (perm == LocationPermission.deniedForever) {
          await Geolocator.openAppSettings();
        } else if (perm != LocationPermission.denied) {
          await LocationAsk.exact(orSettings: _approximate);
        }
      }
    } catch (_) {
      // Nothing more to offer from here; the pill stays as it is.
    }
    await _checkLocation();
  }

  void _startHold() {
    if (!_practice && ReportStatusScreen.redirectIfReporting(context)) return;
    // One long vibration that grows, and a tone that climbs, for as long as
    // the thumb stays (25 Dec 2026).
    Touch.hum(kSosHold);
    HoldTone.instance.start();
    // The two seconds of the hold are free time for the GPS: start the fix
    // now rather than when the camera opens (v10 §6). Without asking for
    // permission — a dialog here would cancel the hold under the thumb.
    if (!_practice) ReportTiming.instance.start('sos');
    SosLocation.instance.warmUp(requestPermission: false);
    _hold.forward();
  }

  /// Let go. After the full two seconds the thumb lifts too: by then the hold
  /// is over, and its bells may ring out.
  void _cancelHold() {
    if (!_hold.isAnimating) return;
    _quiet();
    _hold.reset();
  }

  void _quiet() {
    Touch.hush();
    HoldTone.instance.stop();
  }

  Future<void> _triggerSos() async {
    Touch.held();
    HoldTone.instance.ringOut();
    if (!_practice) ReportTiming.instance.mark('hold_complete');
    _hold.reset();
    if (_practice) {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const CameraCaptureScreen()));
      return;
    }
    // "Reporting paused" instead, when the phone knows it is (v1.12.52).
    await openReportCamera(context);
  }

  @override
  Widget build(BuildContext context) => FullBleed(child: _fullScreen(context));

  /// The screen, filling a tablet (v1.12.43: maps full, the rest
  /// centred).
  Widget _fullScreen(BuildContext context) {
    return Scaffold(
      backgroundColor: context.pal.background,
      bottomNavigationBar: const AppNavBar(active: AppTab.sos),
      body: ReadingSafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, box) {
            const padding = EdgeInsets.fromLTRB(24, 16, 24, 16);
            return FitPage(
              padding: padding,
              centred: true,
              gap: 0,
              top: Column(
                children: [
                  _statusPill(),
                  const SizedBox(height: 12),
                  Text(
                    t('READY TO REPORT'),
                    textAlign: TextAlign.center,
                    style: context.type.heading2,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    t(
                      'Hold for 2 seconds to start. Nothing is sent until you '
                      'tap Send.',
                    ),
                    textAlign: TextAlign.center,
                    style: context.type.body,
                  ),
                ],
              ),
              // The words keep their size and the dial takes the room left:
              // up to v2.0.15 the tab bar covered half of the warning on a
              // short phone.
              flex: _holdControl(),
              flexMin: _controlHeight(_leastDial),
              flexMax: _controlHeight(
                math.min(1, (box.maxWidth - padding.horizontal) / 354),
              ),
              keepFlex: true,
              bottom: _cautionCard(),
              footer: const SizedBox.shrink(),
            );
          },
        ),
      ),
    );
  }

  /// The least of its size the dial is drawn at, its face 90 px across; on a
  /// phone with less room than that the page scrolls.
  static const double _leastDial = 0.45;

  /// The height of [_holdControl] with its dial at [scale]: 20 px above it,
  /// the dial down to where the readout begins, and 25 px under the readout
  /// all scale; the readout does not.
  double _controlHeight(double scale) => 349 * scale + _readoutHeight;

  double get _readoutHeight =>
      MediaQuery.textScalerOf(context).scale(_readoutLine) + 12;

  /// CIT-06 / SOS hold control: the 320 px dial, its readout tucked 16 px
  /// into the halo's lower edge. Figma draws it in a 354 px column; the dial
  /// is smaller on a narrower phone, and on a shorter one.
  Widget _holdControl() => LayoutBuilder(
    builder: (context, box) {
      final scale = math.min(
        math.min(1.0, box.maxWidth / 354),
        (box.maxHeight - _readoutHeight) / 349,
      );
      return Stack(
        alignment: Alignment.topCenter,
        children: [
          Positioned(
            top: 20 * scale,
            width: 320 * scale,
            height: 320 * scale,
            child: FittedBox(child: _sosDial()),
          ),
          Positioned(top: 324 * scale, left: 0, right: 0, child: _holdLabel()),
        ],
      );
    },
  );

  /// What the phone can actually do right now, in one line.
  Widget _statusPill() {
    final offline = ReportQueue.instance.offline.value;
    final (
      Color tone,
      String text,
      VoidCallback? onTap,
    ) = switch (_locationOk) {
      false => (
        context.pal.live,
        t('Location off — tap to turn on'),
        _fixLocation,
      ),
      _ when _approximate => (
        context.pal.warn,
        t('Approximate location — tap to fix'),
        _fixLocation,
      ),
      _ when offline => (
        context.pal.warn,
        t('No signal — reports will wait'),
        null,
      ),
      // Opened before the server answered (v2.0.16).
      _ when AccountCheck.instance.waiting.value => (
        context.pal.warn,
        t('Connecting to RepLiT'),
        null,
      ),
      true => (context.pal.ok, t('Connected, location on'), null),
      null => (context.pal.ok, t('Connected'), null),
    };
    final pill = StatusBadge(text, tone: tone);
    if (onTap == null) return pill;
    return Semantics(
      button: true,
      child: GestureDetector(onTap: onTap, child: pill),
    );
  }

  Widget _sosDial() {
    return Semantics(
      button: true,
      label: t('SOS. Press and hold for two seconds to start a report.'),
      child: HoldArea(
        onDown: _startHold,
        onGone: (_) => _cancelHold(),
        child: SizedBox(
          width: 320,
          height: 320,
          child: Stack(
            alignment: Alignment.center,
            children: [
              _halo(),
              // The 6px hold ring, 236px across: the selected tint as its
              // track, the selected edge as it fills. The ring is what the
              // LIT tutorial lights to hold.
              PracticeTarget(
                id: LitTargets.sosDial,
                round: true,
                child: SizedBox(
                  width: 236,
                  height: 236,
                  child: AnimatedBuilder(
                    animation: _hold,
                    builder: (context, _) => CircularProgressIndicator(
                      value: _hold.value,
                      strokeWidth: 6,
                      strokeCap: StrokeCap.round,
                      backgroundColor: context.pal.selectedFill,
                      valueColor: AlwaysStoppedAnimation(
                        context.pal.selectedEdge,
                      ),
                    ),
                  ),
                ),
              ),
              _face(),
            ],
          ),
        ),
      ),
    );
  }

  /// "SOS glow (permitted §2.7)", one of the two places the design allows
  /// glow: Figma's halo (1855:7360), at 60 % and full with each beat, and the
  /// beat's waves out from the hold ring (25 Dec 2026: "the whole circle SOS
  /// button pulse too"). Under a thumb the waves are gone: the ring tells.
  Widget _halo() => SosBeat(
    builder: (context, beat) => Stack(
      alignment: Alignment.center,
      children: [
        ValueListenableBuilder(
          valueListenable: beat,
          builder: (context, t, halo) =>
              Opacity(opacity: 0.6 + 0.4 * SosBeat.swell(t), child: halo),
          child: Container(
            width: 320,
            height: 320,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  AppColors.gradientStart.withValues(alpha: 0.2),
                  AppColors.gradientStart.withValues(alpha: 0),
                ],
                stops: const [0, 0.62],
              ),
            ),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: _held,
          builder: (context, held, waves) => AnimatedOpacity(
            opacity: held ? 0 : 1,
            duration: Motion.of(context).press,
            child: waves,
          ),
          child: CustomPaint(
            key: const ValueKey('sos-waves'),
            size: const Size.square(200),
            painter: SosWaves(
              beat: beat,
              color: context.pal.accent,
              near: 18,
              far: 62,
              under: 44,
              still: Motion.of(context).reduced,
            ),
          ),
        ),
      ],
    ),
  );

  /// The button's face, swelling with the beat; at rest under a thumb.
  Widget _face() => SosBeat(
    builder: (context, beat) => ValueListenableBuilder(
      valueListenable: _held,
      builder: (context, held, _) => TweenAnimationBuilder<double>(
        tween: Tween(end: held ? 0 : 0.05),
        duration: Motion.of(context).press,
        builder: (context, by, face) =>
            SosSwell(beat: beat, by: by, child: face!),
        child: _DialFace(held: held),
      ),
    ),
  );

  /// A line of the readout under the dial.
  static const double _readoutLine = 15;

  Widget _holdLabel() {
    return AnimatedBuilder(
      animation: _hold,
      builder: (context, _) {
        final label = _hold.value == 0
            ? t('Hold 2 seconds to send')
            : _hold.value < 1
            ? t('Keep holding')
            : t('Release');
        // Hold readout: 12px Regular in the accent, over the 106 × 4 hold
        // bar (the selected tint, filling in the selected edge): 12 px more
        // than its line ([_readoutHeight]).
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              textAlign: TextAlign.center,
              style: AppText.caption.copyWith(
                fontSize: 12,
                height: _readoutLine / 12,
                color: context.pal.accent,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              width: 106,
              height: 4,
              decoration: BoxDecoration(
                color: context.pal.selectedFill,
                borderRadius: BorderRadius.circular(2),
              ),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: _hold.value,
                child: Container(
                  decoration: BoxDecoration(
                    color: context.pal.selectedEdge,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Inline alert, Danger, no title.
  Widget _cautionCard() {
    return InlineAlert(
      tone: AlertTone.danger,
      icon: AppIcons.warning,
      body: t(
        'Only for real emergencies. A false alert takes a truck from someone '
        'who needs it.',
      ),
    );
  }
}

/// The dial's button face (CIT-06 / SOS hold control, 1854:7524): the surface
/// with a soft white sheen from the top, a 2 px rim in the selected edge, a
/// two-part shadow, and a thread of light inside its top edge. Under a thumb
/// it sinks 8 px, lighter, with a shade inside it instead.
class _DialFace extends StatelessWidget {
  const _DialFace({required this.held});

  final bool held;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final motion = Motion.of(context);
    // With reduced motion it does not move: the tint says it is held.
    final size = held && !motion.reduced ? 192.0 : 200.0;
    final sheen = Color.alphaBlend(
      Colors.white.withValues(alpha: 0.09),
      pal.surface,
    );
    return AnimatedContainer(
      duration: motion.press,
      curve: Curves.easeOut,
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            for (final colour in [sheen, pal.surface])
              held ? Color.alphaBlend(pal.pressed, colour) : colour,
          ],
        ),
        border: Border.all(color: pal.selectedEdge, width: 2),
        boxShadow: held
            ? const [
                BoxShadow(
                  color: Color(0x1F000000),
                  offset: Offset(0, 1),
                  blurRadius: 2,
                ),
                BoxShadow(
                  color: Color(0x29000000),
                  offset: Offset(0, 3),
                  blurRadius: 8,
                  spreadRadius: -4,
                ),
              ]
            : const [
                BoxShadow(
                  color: Color(0x24000000),
                  offset: Offset(0, 2),
                  blurRadius: 4,
                ),
                BoxShadow(
                  color: Color(0x3D000000),
                  offset: Offset(0, 10),
                  blurRadius: 24,
                  spreadRadius: -6,
                ),
              ],
      ),
      child: CustomPaint(
        painter: held
            ? const _InsideEdge(color: Color(0x2E000000), drop: 2, blur: 6)
            : const _InsideEdge(color: Color(0x1AFFFFFF), drop: 1.5),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // The flame-and-pin mark, 45.7 × 64.
            Image.asset(Art.logoMark, width: 45.7, height: 64),
            const SizedBox(height: 10),
            Text(t('SOS'), style: context.type.dial),
          ],
        ),
      ),
    );
  }
}

/// A shadow, or a light, inside a round face's edge, [drop] px down from it:
/// what a [BoxShadow] cannot draw.
class _InsideEdge extends CustomPainter {
  const _InsideEdge({required this.color, required this.drop, this.blur = 0});

  final Color color;
  final double drop;
  final double blur;

  @override
  void paint(Canvas canvas, Size size) {
    final face = Offset.zero & size;
    final around = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(face.inflate(drop + 2 * blur))
      ..addOval(face.shift(Offset(0, drop)));
    canvas
      ..save()
      ..clipPath(Path()..addOval(face))
      ..drawPath(
        around,
        Paint()
          ..color = color
          ..maskFilter = blur == 0
              ? null
              : MaskFilter.blur(BlurStyle.normal, blur / 2),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_InsideEdge old) =>
      old.color != color || old.drop != drop || old.blur != blur;
}
