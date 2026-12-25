import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../api/api_cache.dart';
import '../api/api_client.dart';
import '../app_version.dart';
import '../location/closed_alerts.dart';
import '../widgets/felt.dart';
import 'change_password_screen.dart';
import '../api/push_service.dart';
import '../api/session.dart';
import '../models/verification_state.dart';
import '../privacy/contact_mask.dart';
import '../updates/app_updates.dart';
import '../models/active_report.dart';
import '../api/report_queue.dart';
import '../theme.dart';
import '../tutorial/practice.dart';
import '../widgets/app_nav_bar.dart';
import '../widgets/coordinator_kit.dart';
import '../widgets/design.dart';
import '../widgets/rate_replit.dart';
import '../widgets/theme_picker.dart';
import '../store_build.dart';
import 'delete_account_screen.dart';
import 'edit_profile_screen.dart';
import 'help_center_screen.dart';
import 'login_screen.dart';
import 'my_reports_screen.dart';
import 'notifications_screen.dart';
import 'verification_screen.dart';
import '../widgets/app_icons.dart';
import '../i18n/i18n.dart';
import '../i18n/language_switch.dart';
import '../widgets/responsive_frame.dart';
import '../widgets/confirm_log_out.dart';
import '../widgets/sheet_grip.dart';
import '../widgets/toast.dart';

/// "15 Profile" from the REPLIT-OVERHAUL Figma — "Your profile", now a tab.
///
/// Wired to GET /auth/me (name, email, mobile) and GET /verification/status
/// (the ring, the badge, and which step to suggest next). Settings are only
/// the ones that do something: "Barangay alerts" registers or unregisters this
/// phone for pushes. "Notification sounds" went with the "salamat" cue it
/// switched (v1.12.23: sending a report plays nothing). The frame's "Share
/// location always" and "Language" are left out —
/// there is no background sharing for residents and no second language yet,
/// and a switch that changes nothing is a lie (§2.7.1). Below the frame: your
/// reports, the notification inbox (the bell moved here from the SOS screen),
/// help, and log out.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.api});

  final ApiClient? api;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with WidgetsBindingObserver {
  late final ApiClient _api = widget.api ?? ApiClient();

  Map<String, dynamic>? _me;
  VerificationState _verification = VerificationState.empty;

  /// /verification/status has answered, now or before (ApiCache). Until it
  /// has, the badge is the account's own percentage and no next step shows:
  /// never a made-up 0% and "Add your National ID" (v1.12.42).
  bool _verificationKnown = false;
  bool _alerts = true;
  bool _alertsBusy = false;

  /// Location allowed "All the time" (Android): fire alerts while closed.
  bool _allTheTime = false;
  bool _testing = false;
  String? _testNote;
  bool _loggingOut = false;

  @override
  void initState() {
    super.initState();
    // The account and its verification as this phone last saw them
    // (ApiCache): drawn at once, refreshed behind them (13 November 2026:
    // "it is verified but after I've pressing the home and going back to
    // profile it is still fetching").
    _me = ApiCache.instance.peek<Map<String, dynamic>>(ApiCache.me);
    final status = ApiCache.instance.peek<Map<String, dynamic>>(
      ApiCache.verification,
    );
    if (status != null) {
      _verification = VerificationState.fromJson(status);
      _verificationKnown = true;
    }
    // "National ID verified" arrived (PushService, InboxWatcher): ask again.
    ApiCache.instance.accountChanged.addListener(_reload);
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    ApiCache.instance.accountChanged.removeListener(_reload);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the shade, where a review's result may have been read.
    if (state == AppLifecycleState.resumed) _reload();
  }

  void _reload() => unawaited(_load());

  Future<void> _load() async {
    try {
      final me = await _api.getMe();
      if (mounted) setState(() => _me = me);
    } catch (_) {
      // Falls back to the cached session email below.
    }
    try {
      final status = await _api.getVerificationStatus();
      if (mounted) {
        setState(() {
          _verification = VerificationState.fromJson(status);
          _verificationKnown = true;
        });
      }
    } catch (_) {
      // What is on screen stays rather than a guess.
    }
    try {
      final alerts = await PushService.instance.isEnabled();
      if (mounted) setState(() => _alerts = alerts);
    } catch (_) {
      // Keep the defaults.
    }
    unawaited(_loadClosedAlerts());
  }

  /// Whether fire alerts reach this phone with RepLiT closed (ClosedAlerts).
  Future<void> _loadClosedAlerts() async {
    final on = await ClosedAlerts.isOn();
    if (mounted) setState(() => _allTheTime = on);
  }

  /// Already on: Settings is where it is turned off. Off: RepLiT's notice,
  /// then Android's question (ClosedAlerts.ask).
  Future<void> _closedAlerts() async {
    if (_allTheTime) {
      await Geolocator.openAppSettings();
      return;
    }
    final on = await ClosedAlerts.ask(context);
    if (mounted) setState(() => _allTheTime = on);
  }

  String get _name {
    final n = _me?['full_name'] as String?;
    if (n != null && n.trim().isNotEmpty) return n;
    final email = _email;
    if (email != null && email.contains('@')) return email.split('@').first;
    return t('RepLiT user');
  }

  String? get _email => (_me?['email'] as String?) ?? Session.instance.email;

  String? get _mobile {
    final m = _me?['mobile'] as String?;
    return (m != null && m.trim().isNotEmpty) ? m : null;
  }

  // ------------------------------------------------------------ actions ---
  Future<void> _openVerification() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const VerificationScreen()));
    _load();
  }

  Future<void> _editProfile() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EditProfileScreen(
          fullName: _me?['full_name'] as String?,
          mobile: _me?['mobile'] as String?,
          dateOfBirth: _me?['date_of_birth'] as String?,
          gender: _me?['gender'] as String?,
        ),
      ),
    );
    if (changed == true) _load();
  }

  Future<void> _setAlerts(bool on) async {
    setState(() {
      _alerts = on;
      _alertsBusy = true;
    });
    await PushService.instance.setEnabled(on);
    if (mounted) setState(() => _alertsBusy = false);
  }

  /// The answer goes on the row, not in a banner: the test alert itself
  /// arrives as a banner (or in the shade) moments later, and a second banner
  /// would queue behind it and hold the screen for its whole run.
  Future<void> _sendTest() async {
    setState(() {
      _testing = true;
      _testNote = null;
    });
    String note;
    try {
      await _api.sendTestPush();
      note = t('Sent. It should reach this phone in a few seconds.');
    } on ApiException catch (e) {
      note = e.message;
    } catch (_) {
      note = t('Could not send a test alert. Check your signal.');
    }
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testNote = note;
    });
  }

  Future<void> _logout() async {
    if (!await confirmLogOut(context) || !mounted) return;
    setState(() => _loggingOut = true);
    final navigator = Navigator.of(context);
    await PushService.instance.unregister();
    await _api.logout();
    await Session.instance.clear();
    if (!mounted) return;
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  void _push(Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  /// The LIT tutorial again, on the real screens: never over a report in
  /// progress or one waiting to send, which those screens belong to.
  void _replayTutorial() {
    if (ActiveReportStore.mine != null ||
        ReportQueue.instance.pending.value.isNotEmpty) {
      ScaffoldMessenger.of(context).toast(
        t(
          'You have a report in progress. Replay the tutorial once it is '
          'done.',
        ),
        ToastTone.info,
      );
      return;
    }
    LitPractice.open(
      context,
      account: Session.instance.email ?? '',
      replay: true,
    );
  }

  void _about() {
    showAppSheet<void>(
      context: context,
      backgroundColor: context.pal.surfaceSolid,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
      ),
      builder: (_) => SafeArea(
        child: FrozenHandleSheet(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t('ABOUT REPLIT'), style: context.type.title),
            SizedBox(height: 14),
            Text(
              t('RepLiT is the emergency reporting network for Metro Manila.'),
              style: context.type.body,
            ),
            SizedBox(height: 14),
            Text(
              t('In a real emergency, hold SOS or call 911.'),
              style: context.type.bodySm,
            ),
          ],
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
    // As a tab it is the only route: it carries the bar and has nothing to go
    // back to. Opened from elsewhere it keeps a back chevron. Not the
    // navigator's canPop: the language sheet over this page can be popped, and
    // changing the language in it left a Back button on the tab (v2.0.5).
    final route = ModalRoute.of(context);
    final pushed = route != null && !route.isFirst;
    final next = _verificationKnown ? _verification.nextStep : null;
    return Scaffold(
      backgroundColor: context.pal.background,
      bottomNavigationBar: const AppNavBar(active: AppTab.profile),
      body: ReadingSafeArea(
        bottom: false,
        child: ScrollFade(
          child: PullToRefresh(
            onRefresh: _load,
            child: ListView(
              // Figma CIT-14: 24 px sides, the eyebrow 26 under the status
              // bar.
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 40),
              children: [
                ScreenHeader(
                  eyebrow: t('Account'),
                  eyebrowColor: context.pal.label,
                  title: t('Your profile'),
                  showBack: pushed,
                ),
                const SizedBox(height: 18),
                _identity(),
                if (next != null) ...[
                  const SizedBox(height: 16),
                  _nextStep(next),
                ],
                const SizedBox(height: 20),
                _Section(t('Account details')),
                const SizedBox(height: 8),
                _contactRow(ContactField.email),
                const SizedBox(height: 8),
                _contactRow(ContactField.mobile),
                const SizedBox(height: 20),
                _Section(t('Settings')),
                const SizedBox(height: 8),
                ListRow(
                  key: const ValueKey('barangay-alerts-row'),
                  // Figma CIT-14 draws this bell twice as big and without a
                  // plate. Its component is the plate every other row has, so
                  // this one has it too (25 December: "too big").
                  leading: const IconPlate(AppIcons.notifications),
                  title: t('Barangay alerts'),
                  subtitle: t('Fires within 100 m, and your reports'),
                  trailing: AppSwitch(
                    value: _alerts,
                    onChanged: _alertsBusy ? null : _setAlerts,
                  ),
                  onTap: _alertsBusy ? null : () => _setAlerts(!_alerts),
                ),
                if (ClosedAlerts.available && _alerts) ...[
                  const SizedBox(height: 8),
                  _Link(
                    key: const ValueKey('closed-alerts-row'),
                    icon: AppIcons.myLocation,
                    title: t('Fire alerts with the app closed'),
                    line: _allTheTime
                        ? t(
                            'On. Fires within 100 m reach you even when RepLiT '
                            'is closed.',
                          )
                        : t(
                            'Allow location "All the time" so fires within '
                            '100 m reach you when RepLiT is closed.',
                          ),
                    onTap: _closedAlerts,
                  ),
                ],
                const SizedBox(height: 8),
                // System, Light or Dark (Figma 14T, with System).
                const ThemeRow(),
                const SizedBox(height: 8),
                // English or Tagalog (Figma 14L).
                LanguageRow(api: _api),
                const SizedBox(height: 8),
                _Link(
                  icon: AppIcons.key,
                  title: t('Change password'),
                  line: t('Signs you out of your other phones'),
                  onTap: () => ChangePasswordScreen.open(context, api: _api),
                ),
                const SizedBox(height: 8),
                _Link(
                  icon: AppIcons.send,
                  title: t('Send a test alert'),
                  line: _testNote ?? t('Check this phone receives them'),
                  busy: _testing,
                  onTap: _testing ? null : _sendTest,
                ),
                const SizedBox(height: 20),
                _Section(t('More')),
                const SizedBox(height: 8),
                _Link(
                  icon: AppIcons.assignment,
                  title: t('Your reports'),
                  line: t('What you sent, and where it got to'),
                  onTap: () => _push(const MyReportsScreen()),
                ),
                const SizedBox(height: 8),
                _Link(
                  icon: AppIcons.notifications,
                  title: t('Notifications'),
                  line: t('Alerts and updates sent to you'),
                  onTap: () => _push(const NotificationsScreen()),
                ),
                const SizedBox(height: 8),
                if (RateRepLiT.available) ...[
                  const RateRow(),
                  const SizedBox(height: 8),
                ],
                // The LIT tutorial, watched again (12 November 2026: "put
                // the replay tutorial in profile"; answered: Profile
                // only).
                _Link(
                  icon: AppIcons.restartAlt,
                  title: t('Replay the tutorial'),
                  line: t('Practice a report with Lit. Nothing is sent.'),
                  onTap: _replayTutorial,
                ),
                const SizedBox(height: 8),
                _Link(
                  icon: AppIcons.help,
                  title: t('Help center'),
                  line: t('How reporting works'),
                  onTap: () => _push(const HelpCenterScreen()),
                ),
                const SizedBox(height: 8),
                _Link(
                  icon: AppIcons.info,
                  title: t('About RepLiT'),
                  line: t('Emergency reporting for Metro Manila'),
                  onTap: _about,
                ),
                const SizedBox(height: 8),
                // Google Play (v1.12.44): the policy, from inside the app.
                _Link(
                  icon: AppIcons.shield,
                  title: t('Privacy policy'),
                  line: t('What RepLiT keeps, and why'),
                  onTap: () => unawaited(PolicyLinks.openPrivacy()),
                ),
                const SizedBox(height: 8),
                _Link(
                  icon: AppIcons.description,
                  title: t('Terms'),
                  line: t('What you agree to when you use RepLiT'),
                  onTap: () => unawaited(PolicyLinks.openTerms()),
                ),
                if (AppUpdates.supported) ...[
                  const SizedBox(height: 8),
                  _Link(
                    icon: AppIcons.download,
                    title: t('Check for updates'),
                    line: AppVersion.label.isEmpty
                        ? t('Get the newest version of RepLiT')
                        : t('Version {v} installed', {'v': AppVersion.label}),
                    onTap: () => showUpdateSheet(context),
                  ),
                ],
                const SizedBox(height: 24),
                // Figma Button, Secondary, large: the card with the control
                // edge (the red outline stays for deleting the account).
                AppButton.secondary(
                  t('Log out'),
                  height: 56,
                  run: true,
                  busy: _loggingOut,
                  busyLabel: t('Logging out…'),
                  onPressed: _loggingOut ? null : _logout,
                ),
                const SizedBox(height: 8),
                // Google Play's account deletion (v1.12.44).
                Center(
                  child: TextLink(
                    t('Delete my account'),
                    color: context.pal.live,
                    onTap: () => DeleteAccountScreen.open(context, api: _api),
                  ),
                ),
                // The version stays in sight on every platform (12 November
                // 2026). Where Check for updates shows it, that row does.
                if (!AppUpdates.supported && AppVersion.label.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Center(
                    child: Text(
                      [
                        t('REPLIT · METRO MANILA'),
                        'V${AppVersion.label}',
                      ].join(' · '),
                      style: context.type.tag.copyWith(
                        color: context.pal.faint,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Figma CIT-14 Identity: the avatar, the name, and the verified badge. A
  /// tap opens verification, where the badge's percentage comes from.
  Widget _identity() {
    final v = _verificationKnown
        ? _verification
        // Before /verification/status answers: the account's own percentage
        // and badge (GET /auth/me), not a made-up 0%.
        : VerificationState.fromJson({
            'verified_percent': _me?['verified_percent'] ?? 0,
            'badge': _me?['badge'] ?? 'yellow',
          });
    final pct = v.percent.clamp(0, 100);
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      onTap: _openVerification,
      child: Row(
        children: [
          const SizedBox(
            width: 64,
            height: 64,
            child: Center(child: _Avatar()),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _name.toUpperCase(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.headline,
                ),
                const SizedBox(height: 6),
                _VerifiedBadge(
                  t('{pct}% verified', {'pct': pct}),
                  green: v.badge != 'yellow',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// "Add your National ID for +50%" — whatever is most worth doing next
  /// (Figma CIT-14 Add National ID: the selected edge, a coral plate).
  Widget _nextStep(VerifyChannel next) {
    final inReview = _verification.isInReview(next);
    final (IconData icon, String title, String line) = switch (next) {
      VerifyChannel.nationalId when inReview => (
        AppIcons.localPolice,
        t('Your National ID is being checked'),
        t('Its 50% applies once an administrator approves it'),
      ),
      VerifyChannel.nationalId => (
        AppIcons.localPolice,
        t('Add your National ID for +50%'),
        t('Responders weigh verified reports more heavily'),
      ),
      VerifyChannel.email => (
        AppIcons.mail,
        t('Confirm your email for +10%'),
        t('One tap on a link we send you'),
      ),
      VerifyChannel.phone => (
        AppIcons.call,
        t('Add your mobile number for +40%'),
        t('Confirmed with a code by SMS'),
      ),
    };
    final pal = context.pal;
    return Semantics(
      button: true,
      label: '$title. $line',
      excludeSemantics: true,
      child: Panel(
        radius: AppRadius.card,
        color: pal.surface,
        border: pal.selectedEdge,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: _openVerification,
        child: Row(
          children: [
            _AccentPlate(icon),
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
            const SizedBox(width: 12),
            AppIcon(AppIcons.chevronRight, size: 20, color: pal.onBackground),
          ],
        ),
      ),
    );
  }

  /// The email or the mobile number, masked until its own eye is tapped. A
  /// tap on the row edits them.
  Widget _contactRow(ContactField field) {
    final email = field == ContactField.email;
    final raw = email ? _email : _mobile;
    return _ContactRow(
      field: field,
      icon: email ? AppIcons.mail : AppIcons.call,
      title: email ? t('Email') : t('Mobile'),
      value: raw,
      onTap: _editProfile,
    );
  }
}

/// A section's eyebrow (Figma CIT-14: text/muted).
class _Section extends StatelessWidget {
  const _Section(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Semantics(header: true, child: Eyebrow(text, color: context.pal.muted));
}

/// The resident's avatar (Figma Verification ring, Group 8): a 50 px disc in
/// brand/primary-deep with a coral edge and the person glyph.
class _Avatar extends StatelessWidget {
  const _Avatar();

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return ExcludeSemantics(
      child: Container(
        width: 50,
        height: 50,
        decoration: BoxDecoration(
          // brand/primary-deep: #6B3C2B dark, #FFCCB9 light.
          color: pal.isLight ? const Color(0xFFFFCCB9) : AppColors.wellFire,
          shape: BoxShape.circle,
          border: Border.all(color: pal.selectedEdge),
        ),
        alignment: Alignment.center,
        child: Icon(AppIcons.person, size: 25, color: pal.onBackground),
      ),
    );
  }
}

/// "50% verified" (Figma Badge): a 22 px pill, the tone's tint and edge, the
/// label in text/primary. Green from 50%, yellow under it.
class _VerifiedBadge extends StatelessWidget {
  const _VerifiedBadge(this.text, {required this.green});

  final String text;
  final bool green;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final light = pal.isLight;
    // map/shelter and map/tint-shelter; the warning pair for yellow.
    final bright = green ? const Color(0xFF22C55E) : AppColors.warn;
    final edge = green
        ? (light ? AppColors.markerShelterSurface : bright)
        : pal.statusMark(pal.warn);
    return Container(
      // The edge takes a pixel of Figma's 10 and 4.
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bright.withValues(alpha: light ? 0.14 : 0.10),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: edge),
      ),
      child: Text(
        text.toUpperCase(),
        style: context.type.eyebrow.copyWith(color: pal.onBackground),
      ),
    );
  }
}

/// The next step's plate (Figma Add National ID, Leading): brand/primary-deep
/// with a coral edge in dark; tile/accent with a white glyph in light.
class _AccentPlate extends StatelessWidget {
  const _AccentPlate(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return ExcludeSemantics(
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: pal.isLight ? pal.accent : AppColors.wellFire,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.gradientStart),
        ),
        alignment: Alignment.center,
        child: AppIcon(
          icon,
          size: 20,
          color: pal.isLight ? Colors.white : pal.onBackground,
        ),
      ),
    );
  }
}

/// A row in "Account details" (Figma Contact row): the plate, the name of the
/// detail over its value, and the eye that masks it. Not added yet, a tap
/// adds it.
class _ContactRow extends StatelessWidget {
  const _ContactRow({
    required this.field,
    required this.icon,
    required this.title,
    required this.value,
    required this.onTap,
  });

  final ContactField field;
  final IconData icon;
  final String title;
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final raw = value;
    final shape = BorderRadius.circular(AppRadius.card);
    final email = field == ContactField.email;
    return Material(
      color: Colors.transparent,
      borderRadius: shape,
      child: InkWell(
        onTap: onTap,
        borderRadius: shape,
        highlightColor: pal.pressed,
        splashColor: pal.pressed,
        child: Ink(
          // The edge and the height of a [ListRow].
          decoration: BoxDecoration(
            color: pal.surface,
            borderRadius: shape,
            border: Border.all(color: pal.line),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
              child: Row(
                children: [
                  IconPlate(icon),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title, style: context.type.listTitle),
                        const SizedBox(height: 2),
                        if (raw == null)
                          Text(
                            t('Not added yet'),
                            style: context.type.bodySm.copyWith(
                              color: pal.muted,
                            ),
                          )
                        else
                          ValueListenableBuilder<bool>(
                            valueListenable: ContactMask.of(field),
                            builder: (context, hidden, _) => Text(
                              !hidden
                                  ? raw
                                  : email
                                  ? ContactMask.email(raw)
                                  : ContactMask.mobile(raw),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.type.bodySm.copyWith(
                                color: pal.textSoft,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  // In line with the arrows of the rows below.
                  if (raw == null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 10, 0),
                      child: AppIcon(
                        AppIcons.chevronRight,
                        size: 20,
                        color: pal.onBackground,
                      ),
                    )
                  else
                    ContactMaskToggle(field),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A row that opens something: the shared [ListRow], icon plate first, with
/// a chevron, or a spinner while it works.
class _Link extends StatelessWidget {
  const _Link({
    super.key,
    required this.icon,
    required this.title,
    required this.line,
    this.onTap,
    this.busy = false,
  });

  final IconData icon;
  final String title;
  final String line;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return ListRow(
      leading: IconPlate(icon),
      title: title,
      subtitle: line,
      chevron: !busy,
      trailing: busy ? const Spinner() : null,
      onTap: onTap,
    );
  }
}
