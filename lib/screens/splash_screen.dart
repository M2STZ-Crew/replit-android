import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../alerts/app_start.dart';
import '../api/account_check.dart';
import '../api/api_client.dart';
import '../api/push_service.dart';
import '../api/session.dart';
import '../api/web_only.dart';
import '../i18n/i18n.dart';
import '../theme.dart';
import '../updates/update_nudge.dart';
import '../widgets/design.dart';
import '../widgets/launch_mark.dart';
import 'call_screen.dart';
import 'login_screen.dart';
import 'role_gate.dart';

/// "01 Splash" (the Figma archive's 01 — Existing Design Archive), in two
/// states.
///
/// The trigger: the flame-and-pin mark alone in the middle of the screen,
/// where and as big as the phone's own launch screen drew it ([LaunchMark]),
/// so the hand-off from the phone to the app doesn't show. Then loading: the
/// same, with the coral loader and "Connecting to RepLiT" near the foot, until
/// the next screen is ready. No wordmark, glow or footer: the reference has
/// none.
///
/// For someone signed in, ready means their home: the splash loads the
/// account (GET /auth/me) and hands it to [RoleGate], so opening the app never
/// shows a skeleton. A slow or failed load is answered here, at the foot, with
/// the same words and ways out RoleGate gives after signing in.
///
/// Unless the phone still knows the account (v2.0.16). Then the app opens with
/// that when the server can't be reached, or has not answered within
/// [ApiClient.slowAfter]: a fire can be reported without internet, and the
/// report sends itself later. [AccountCheck] goes on asking behind it.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.api});

  /// The client the account is loaded with (tests give their own).
  final ApiClient? api;

  /// How long the trigger shows before the loader comes in.
  static const Duration triggerFor = Duration(milliseconds: 600);

  /// The least the splash shows in all, so the loader is read rather than
  /// flashed: trigger, then at least 0.8 s of loading.
  static const Duration shownAtLeast = Duration(milliseconds: 1400);

  /// What tells how long the splash has been up. Tests put one here that
  /// stands still: their timers run on a clock of their own, and the real one
  /// of a slow machine runs ahead of it.
  @visibleForTesting
  static Stopwatch Function() stopwatch = Stopwatch.new;

  /// From the foot of the screen to the foot of the status line: the
  /// reference's 58 on its 874-high phone. Never closer than 24 above a home
  /// indicator or navigation bar.
  static double footGap(EdgeInsets viewPadding) =>
      math.max(58, viewPadding.bottom + 24);

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _loader = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  late final ApiClient _api = widget.api ?? ApiClient();
  final Stopwatch _shown = SplashScreen.stopwatch()..start();
  Timer? _trigger;
  Timer? _slowTimer;

  /// Past the trigger: the loader and the status line are showing.
  bool _loading = false;

  /// The account is taking a while: say why, and offer the hotlines.
  bool _slow = false;

  /// The account didn't load: say so, and offer a way on.
  bool _failed = false;

  /// Why, when it is not the connection: the organisation is suspended or
  /// revoked (backend v1.12.28).
  String? _why;

  @override
  void initState() {
    super.initState();
    // A newer release? Looked for while the splash is up, so the home screen
    // has the banner as it appears.
    unawaited(UpdateNudge.start());
    _trigger = Timer(SplashScreen.triggerFor, () {
      if (!mounted) return;
      setState(() => _loading = true);
      _loader.repeat();
    });
    _boot();
  }

  @override
  void dispose() {
    _trigger?.cancel();
    _slowTimer?.cancel();
    _loader.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    await Session.instance.restore();
    if (!Session.instance.isAuthenticated) return _go(const LoginScreen());
    await _loadAccount();
  }

  Future<void> _loadAccount() async {
    final known = AccountCheck.remembered;
    _slowTimer?.cancel();
    if (known == null) {
      _slowTimer = Timer(ApiClient.slowAfter, () {
        if (mounted) setState(() => _slow = true);
      });
    }
    Widget? next;
    try {
      final me = await _api.getMe().timeout(
        known == null ? ApiClient.signInTimeout : ApiClient.slowAfter,
      );
      if (WebOnly.account(me)) {
        // An Admin kept signed in by an older app: the web console is its
        // place (WebOnly). Signed out, and its phone no longer told.
        await WebOnly.signOut(_api);
        next = LoginScreen(notice: WebOnly.message);
      } else {
        // The account's language, as the console or another phone left it.
        await LanguageChoice.adopt(me['language']);
        // Registered for pushes once the account is known not to be an
        // Admin's (v1.12.42; it was before the account loaded).
        unawaited(PushService.instance.syncForUser());
        next = RoleGate(initialMe: me);
      }
    } on SessionExpiredException {
      // The stored session was too old to renew and the client has cleared
      // it: sign in, rather than an error whose Retry re-sends a dead token.
      await Session.instance.clear();
      next = const LoginScreen();
    } catch (e) {
      if (known != null && noAnswerFrom(e)) {
        AccountCheck.instance.begin(
          _api,
          known,
          offline: e is! TimeoutException && e is! ApiException,
        );
        next = RoleGate(initialMe: known);
      } else if (mounted) {
        setState(() {
          _failed = true;
          _why = frozenOrganization(e) ? (e as ApiException).message : null;
        });
      }
    } finally {
      _slowTimer?.cancel();
    }
    if (next != null) await _go(next);
  }

  Future<void> _retry() async {
    setState(() {
      _failed = false;
      _slow = false;
    });
    await _loadAccount();
  }

  /// Drop whatever is stored and start again at the login screen, so nobody
  /// is cornered here by an account that won't load.
  Future<void> _signInAgain() async {
    await Session.instance.clear();
    await _go(const LoginScreen());
  }

  Future<void> _go(Widget next) async {
    final wait = SplashScreen.shownAtLeast - _shown.elapsed;
    if (wait > Duration.zero) await Future<void>.delayed(wait);
    // No home to wait for: sign-in, or a page that took the splash's place.
    // Home says for itself when it is up (RoleGate).
    if (!mounted || next is LoginScreen) AppStart.over();
    if (!mounted) return;
    final navigator = Navigator.of(context);
    final splash = ModalRoute.of(context);
    final route = MaterialPageRoute<void>(builder: (_) => next);
    if (splash != null && !splash.isCurrent) {
      // The hotlines are open over the splash: put the next screen under
      // them, so Back from the hotlines lands there, and leave the call be.
      navigator.replace(oldRoute: splash, newRoute: route);
    } else {
      unawaited(navigator.pushReplacement(route));
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Scaffold(
      backgroundColor: pal.background,
      body: LayoutBuilder(
        builder: (context, box) {
          final view = box.biggest;
          final mark = LaunchMark.sizeFor(view.shortestSide);
          final centre = LaunchMark.centreIn(context, view);
          return Stack(
            children: [
              Positioned(
                left: centre.dx - mark.width / 2,
                top: centre.dy - mark.height / 2,
                width: mark.width,
                height: mark.height,
                child: LaunchMark.image(context, semanticLabel: 'RepLiT'),
              ),
              if (_loading || _failed)
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: SplashScreen.footGap(
                    MediaQuery.viewPaddingOf(context),
                  ),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 240),
                    builder: (context, shown, child) =>
                        Opacity(opacity: shown, child: child),
                    child: _failed ? _failure() : _status(),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// The loader and "Connecting to RepLiT"; when it is slow, why, and the
  /// hotlines.
  Widget _status() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _loaderBar(),
        const SizedBox(height: 18),
        // Figma CIT-01: an eyebrow in text/muted ("CONNECTING TO REPLIT").
        Eyebrow(
          t('Connecting to RepLiT'),
          color: context.pal.muted,
          textAlign: TextAlign.center,
        ),
        if (_slow) ...[
          const SizedBox(height: 10),
          Semantics(
            liveRegion: true,
            child: Text(
              t('Still connecting. This can take up to a minute.'),
              textAlign: TextAlign.center,
              style: context.type.caption.copyWith(color: context.pal.label),
            ),
          ),
          _hotlinesLink(),
        ],
      ],
    );
  }

  /// The account didn't load: try again, sign in again, or call for help.
  Widget _failure() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            _why ?? t('Could not load your account.'),
            textAlign: TextAlign.center,
            style: context.type.detail.copyWith(color: context.pal.muted),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton(
              onPressed: _retry,
              child: Text(
                t('Retry'),
                style: TextStyle(
                  color: context.pal.accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(
              onPressed: _signInAgain,
              child: Text(
                t('Sign in again'),
                style: TextStyle(color: context.pal.muted),
              ),
            ),
          ],
        ),
        _hotlinesLink(),
      ],
    );
  }

  /// No account needed, and maybe no signal: the hotlines need neither.
  Widget _hotlinesLink() => TextButton(
    onPressed: () => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const CallScreen(guest: true)),
    ),
    child: Text(
      t('Emergency hotlines'),
      style: TextStyle(color: context.pal.accent, fontWeight: FontWeight.w700),
    ),
  );

  /// A 34px coral segment running along a 106px track: the design's loader.
  Widget _loaderBar() {
    const track = 106.0;
    const fill = 34.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: Container(
        width: track,
        height: 3,
        // color/progress/track under the brand coral, in both themes.
        color: context.pal.progressTrack,
        child: AnimatedBuilder(
          animation: _loader,
          builder: (context, _) => Stack(
            children: [
              Positioned(
                left: -fill + (track + fill) * _loader.value,
                top: 0,
                bottom: 0,
                width: fill,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    color: AppColors.gradientStart,
                    borderRadius: BorderRadius.all(Radius.circular(2)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
