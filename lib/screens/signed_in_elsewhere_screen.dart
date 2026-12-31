import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../api/report_queue.dart';
import '../api/session.dart';
import '../i18n/i18n.dart';
import '../location/responder_tracker.dart';
import '../security/developer_mode.dart';
import '../theme.dart';
import '../widgets/app_icons.dart';
import '../widgets/design.dart';
import '../widgets/saved_report_note.dart';
import '../widgets/staff_shell.dart' show StaffAccount;
import 'login_screen.dart';

/// One phone per account (12 November 2026: "single device only policy. if
/// the account is opened in another device it has a warning and a button will
/// lead to exit"). The newest sign-in wins: the server refuses this phone's
/// session with `signed_in_elsewhere` (backend app/services/one_device.py),
/// and every screen gives way to this one.
///
/// Exit forgets the session on this phone — without signing out on the
/// server, which would sign the newer phone out too — and closes the app; an
/// iPhone, which apps may not close, goes to the sign-in screen instead.
///
/// So does a phone with a report still saved on it, on a button that says so
/// (v2.0.16): only signing in here again sends it.
class SignedInElsewhereScreen extends StatelessWidget {
  const SignedInElsewhereScreen({super.key});

  Future<void> _exit(BuildContext context) async {
    final nav = Navigator.of(context);
    try {
      await ResponderTracker.instance.stop();
    } catch (_) {
      // Not sharing, or no location service: nothing to stop.
    }
    await Session.instance.clear();
    StaffAccount.current = null;
    final waiting = ReportQueue.instance.pending.value.isNotEmpty;
    if (!waiting &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android) {
      await DeveloperMode.exit();
      return;
    }
    await nav.pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: pal.background,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            // Figma CIT-25: the message starts about a fifth of the way down
            // (146 under the status bar on its phone), Exit at the foot. On a
            // small phone or at a large font it scrolls instead, and Exit
            // stays on screen (it ran 48 px off a 320 x 568 phone, 314 px at
            // 1.3x).
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) => SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: box.maxHeight),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              height: (box.maxHeight * 0.2).clamp(16.0, 146.0),
                            ),
                            ..._message(context),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                ValueListenableBuilder(
                  valueListenable: ReportQueue.instance.pending,
                  builder: (context, waiting, _) => AppButton(
                    (waiting.isEmpty ? t('Exit') : t('Sign in')).toUpperCase(),
                    run: true,
                    onPressed: () => _exit(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _message(BuildContext context) {
    final pal = context.pal;
    return [
      Center(
        // A lock on an amber plate at 16 %.
        child: Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: pal.statusMark(pal.warn).withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
          child: Icon(AppIcons.lock, size: 30, color: pal.warn),
        ),
      ),
      const SizedBox(height: 24),
      Semantics(
        header: true,
        child: Text(
          t('OPENED ON ANOTHER PHONE'),
          textAlign: TextAlign.center,
          style: context.type.heading1,
        ),
      ),
      const SizedBox(height: 12),
      Text(
        t(
          'Your RepLiT account was signed in on another phone. Only one phone '
          'can use it at a time.',
        ),
        textAlign: TextAlign.center,
        style: context.type.body.copyWith(color: pal.textSoft),
      ),
      const SizedBox(height: 12),
      Text(
        t(
          'If that was not you, sign in again and change your '
          'password.',
        ),
        textAlign: TextAlign.center,
        style: context.type.body.copyWith(color: pal.textSoft),
      ),
      const SavedReportNote(padding: EdgeInsets.only(top: 24)),
    ];
  }
}
