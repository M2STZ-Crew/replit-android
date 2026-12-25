import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../alerts/touch.dart';
import '../api/api_client.dart';
import '../i18n/i18n.dart';
import '../models/verification_state.dart';
import '../theme.dart';
import 'app_icons.dart';
import 'design.dart';
import 'felt.dart';
import 'sheet_grip.dart';

/// Confirming the email with a link (+10%), in a sheet.
///
/// The last step of a resident's sign-up while SMS is unavailable
/// (7 November: "instead of OTP, they will confirm it via email in Gmail"),
/// and Profile > Verify next to the email. At sign-up the link is sent as the
/// sheet opens; from Profile it waits for Send the link ([sendNow]).
///
/// Then it watches for the confirmation: when the app comes back from Gmail,
/// and every few seconds while it is open, so a link opened on a computer
/// counts too. Resolves true once the email is confirmed.
///
/// [required] (sign-up, v1.12.49): RepLiT stays locked until the email is
/// confirmed, so the sheet cannot be swiped away and has no "Later"; "Wrong
/// email? Start over" resolves false instead (18 Nov 2026: "an illegitimate
/// email can still sign up, because of the Later button").
Future<bool> showEmailLinkSheet(
  BuildContext context, {
  required String? email,
  ApiClient? api,
  bool sendNow = true,
  bool required = false,
}) async {
  final confirmed = await showAppSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: !required,
    enableDrag: !required,
    backgroundColor: context.pal.surfaceSolid,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppRadius.sheet),
      ),
    ),
    builder: (sheet) => PopScope(
      canPop: !required,
      child: EmailLinkSheet(
        email: email,
        api: api,
        sendNow: sendNow,
        onStartOver: required ? () => Navigator.of(sheet).pop(false) : null,
      ),
    ),
  );
  return confirmed == true;
}

/// An address Gmail holds: the sheet says Gmail and opens it.
bool isGmailAddress(String? email) {
  final at = (email ?? '').trim().toLowerCase().split('@');
  return at.length == 2 &&
      const {'gmail.com', 'googlemail.com'}.contains(at[1]);
}

const MethodChannel _device = MethodChannel('replit/device');

/// Opens Gmail ([gmail]) or the phone's email app at the inbox; false when
/// neither opens. Android starts it by intent (MainActivity, "openMailApp"),
/// an iPhone by Gmail's address, then Mail's.
Future<bool> openMailApp({required bool gmail}) async {
  if (kIsWeb) return false;
  try {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        final opened = await _device.invokeMethod<bool>('openMailApp', {
          'gmail': gmail,
        });
        return opened ?? false;
      case TargetPlatform.iOS:
        for (final app in [if (gmail) 'googlegmail://', 'message://']) {
          final opened = await launchUrl(
            Uri.parse(app),
            mode: LaunchMode.externalApplication,
          );
          if (opened) return true;
        }
        return false;
      default:
        return false;
    }
  } catch (_) {
    // An older Android side, no email app, or a test.
    return false;
  }
}

class EmailLinkSheet extends StatefulWidget {
  const EmailLinkSheet({
    super.key,
    required this.email,
    this.api,
    this.sendNow = true,
    this.onStartOver,
    this.onContinue,
    this.handle = true,
  });

  /// The account's email, as shown; null while it is not known.
  final String? email;
  final ApiClient? api;

  /// Send the link as the sheet opens (sign-up), or wait for Send the link
  /// (Profile, and Confirm your email).
  final bool sendNow;

  /// Confirming is required (v1.12.49): "Wrong email? Start over" in place
  /// of "Later".
  final VoidCallback? onStartOver;

  /// Continue once confirmed; the sheet pops itself with true without one.
  final VoidCallback? onContinue;

  /// The grab handle, drawn on a sheet but not on a full screen.
  final bool handle;

  /// How often an open sheet asks whether the link was opened.
  static const checkEvery = Duration(seconds: 5);

  @override
  State<EmailLinkSheet> createState() => _EmailLinkSheetState();
}

enum _Step { ask, sending, sent, confirmed }

class _EmailLinkSheetState extends State<EmailLinkSheet>
    with WidgetsBindingObserver {
  late final ApiClient _api = widget.api ?? ApiClient();
  late _Step _step = widget.sendNow ? _Step.sending : _Step.ask;
  bool _busy = false;
  bool _checking = false;

  /// The day's links are spent: Send again stays off.
  bool _spent = false;
  String? _error;
  int _resendIn = 0;
  Timer? _countdown;
  Timer? _watch;

  bool get _gmail => isGmailAddress(widget.email);

  String get _shown {
    final email = widget.email?.trim() ?? '';
    return email.isEmpty ? t('your email') : email;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.sendNow) {
      _send();
    } else {
      // A link sent earlier may have been opened since, here or on a
      // computer: look, and keep looking while this is open.
      _check();
      _startWatching();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _countdown?.cancel();
    _watch?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_step == _Step.confirmed || _step == _Step.sending) return;
    if (state == AppLifecycleState.resumed) {
      // Back from Gmail: the link was likely just opened.
      _check();
      _startWatching();
    } else {
      _watch?.cancel();
    }
  }

  void _startWatching() {
    _watch?.cancel();
    _watch = Timer.periodic(EmailLinkSheet.checkEvery, (_) => _check());
  }

  void _startCountdown(int seconds) {
    _countdown?.cancel();
    setState(() => _resendIn = seconds);
    if (seconds <= 0) return;
    _countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _resendIn--);
      if (_resendIn <= 0) timer.cancel();
    });
  }

  Future<void> _check() async {
    if (_checking || _step == _Step.confirmed || _step == _Step.sending) {
      return;
    }
    _checking = true;
    try {
      final status = VerificationState.fromJson(
        await _api.getVerificationStatus(),
      );
      if (mounted && status.isVerified(VerifyChannel.email)) _confirmed();
    } catch (_) {
      // Offline for a moment: the next check, or coming back, asks again.
    } finally {
      _checking = false;
    }
  }

  void _confirmed() {
    _watch?.cancel();
    _countdown?.cancel();
    setState(() {
      _step = _Step.confirmed;
      _error = null;
    });
  }

  Future<void> _send() async {
    final sentBefore = _step == _Step.sent;
    setState(() {
      _busy = true;
      _error = null;
      if (_step == _Step.ask) _step = _Step.sending;
    });
    try {
      final r = await _api.requestEmailLink();
      if (!mounted) return;
      if (r['sent'] == false) {
        // Already confirmed: nothing to open.
        _confirmed();
        return;
      }
      Touch.sent();
      setState(() => _step = _Step.sent);
      _startCountdown((r['resend_after_seconds'] as num?)?.toInt() ?? 60);
      _startWatching();
    } on ApiException catch (e) {
      if (!mounted) return;
      final wait = (e.details?['retry_after_seconds'] as num?)?.toInt();
      switch (e.code) {
        case 'email_link_cooldown':
          // A link went out a moment ago (at sign-up, say); it still works.
          setState(() => _step = _Step.sent);
          _startCountdown(wait ?? 60);
          _startWatching();
        case 'email_link_daily_limit':
          setState(() {
            _step = _Step.sent;
            _spent = true;
            _error = t(
              'No more links today. Use the newest email, or ask again '
              'tomorrow.',
            );
          });
          _startWatching();
        case 'disposable_email':
          // An account made with a burner address before v1.12.23: it keeps
          // working, but such an inbox earns no trust.
          setState(() {
            _step = sentBefore ? _Step.sent : _Step.ask;
            _error = t(
              "Your email is from a temporary email service, so it can't be "
              'confirmed.',
            );
          });
        default:
          setState(() {
            _step = sentBefore ? _Step.sent : _Step.ask;
            _error = e.message;
          });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _step = sentBefore ? _Step.sent : _Step.ask;
        _error = t('Could not send the email. Check your connection.');
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openInbox() async {
    final opened = await openMailApp(gmail: _gmail);
    if (!opened && mounted) {
      setState(
        () => _error = t(
          'Open your email app and look for the email from RepLiT.',
        ),
      );
    }
  }

  String get _title => switch (_step) {
    _Step.ask => t('CONFIRM YOUR EMAIL'),
    _Step.sending || _Step.sent => t('CHECK YOUR EMAIL'),
    _Step.confirmed => t('EMAIL CONFIRMED'),
  };

  String get _body => switch (_step) {
    _Step.ask => t("We'll email a link to {email}. Open it to confirm.", {
      'email': _shown,
    }),
    _Step.sending => t('Sending a link to {email}…', {'email': _shown}),
    _Step.sent when _gmail => t(
      'We sent a link to {email}. Open it in Gmail and tap Verify my email. '
      'It works for 24 hours.',
      {'email': _shown},
    ),
    _Step.sent => t(
      'We sent a link to {email}. Open the email and tap Verify my email. It '
      'works for 24 hours.',
      {'email': _shown},
    ),
    _Step.confirmed => t('{email} is confirmed.', {'email': _shown}),
  };

  Widget _button() {
    final open = _gmail ? t('Open Gmail') : t('Open your email');
    return switch (_step) {
      _Step.ask => AppButton(
        t('Send the link'),
        run: true,
        busy: _busy,
        busyLabel: t('Sending…'),
        onPressed: _busy ? null : _send,
      ),
      _Step.sending => AppButton(
        open,
        run: true,
        busy: true,
        busyLabel: t('Sending…'),
      ),
      _Step.sent => AppButton(open, run: true, onPressed: _openInbox),
      _Step.confirmed => AppButton(
        t('Continue'),
        run: true,
        onPressed: widget.onContinue ?? () => Navigator.of(context).pop(true),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final canResend = !_busy && !_spent && _resendIn <= 0;
    final confirmed = _step == _Step.confirmed;
    // Figma CIT-24: the mail on a coral plate, the heading and the line
    // under it from the left, then the one thing to do. (27 Nov 2026 asked
    // for a centred block; the updated frame reads from the left.)
    final content = <Widget>[
      Align(
        alignment: Alignment.centerLeft,
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: confirmed
                ? pal.ok.withValues(alpha: 0.16)
                : pal.selectedFill,
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
          child: Icon(
            confirmed ? AppIcons.checkCircle : AppIcons.mail,
            size: 28,
            color: confirmed ? pal.ok : pal.accent,
          ),
        ),
      ),
      const SizedBox(height: 20),
      Semantics(
        header: true,
        child: Text(
          _title,
          style: widget.handle
              ? context.type.screenTitle
              : context.type.heading1,
        ),
      ),
      const SizedBox(height: 10),
      Text(_body, style: context.type.body.copyWith(color: pal.textSoft)),
      if (_error != null) ...[
        const SizedBox(height: 10),
        FeltProblem(
          _error!,
          child: Text(_error!, style: TextStyle(color: pal.live, fontSize: 13)),
        ),
      ],
      const SizedBox(height: 24),
      _button(),
      if (_step == _Step.sent) ...[
        const SizedBox(height: 12),
        Text(
          t('Not in your inbox? Look in Spam or Promotions.'),
          textAlign: TextAlign.center,
          style: context.type.bodySm,
        ),
        const SizedBox(height: 12),
        // Off while it counts down (Figma's 38 %), on again after.
        AppButton.secondary(
          _resendIn > 0
              ? t('Send again in {s} s', {'s': _resendIn})
              : t('Send the link again'),
          run: true,
          onPressed: canResend ? _send : null,
        ),
      ],
      if (!confirmed) ...[
        const SizedBox(height: 8),
        // Confirming is required: no Later, only a way back to fix a
        // mistyped address (the account made with it goes in a day).
        Center(
          child: widget.onStartOver != null
              ? TextLink(
                  t('Wrong email? Start over'),
                  key: const ValueKey('email-start-over'),
                  padding: 12,
                  onTap: widget.onStartOver!,
                )
              : TextLink(
                  t('Later'),
                  color: pal.muted,
                  padding: 12,
                  onTap: () => Navigator.of(context).pop(false),
                ),
        ),
      ],
    ];
    if (widget.handle) {
      return FrozenHandleSheet(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        children: content,
      );
    }
    // Inside a page (the email gate): no drawer to close. The block starts
    // 66 under the status bar, as in the frame, and scrolls when it does not
    // fit (a large font, a short phone).
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 66, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: content,
      ),
    );
  }
}
