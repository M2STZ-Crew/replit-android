import 'package:flutter/material.dart';

import '../alerts/touch.dart';
import '../api/api_client.dart';
import '../api/sign_in_limits.dart';
import '../i18n/i18n.dart';
import '../i18n/language_switch.dart';
import '../screens/change_password_screen.dart';
import '../theme.dart';
import 'app_icons.dart';
import 'coordinator_kit.dart';
import 'design.dart';
import 'theme_picker.dart';
import 'no_emoji.dart';
import 'toast.dart';

/// The account rows of a staff Profile, the same for coordinators and
/// responders: the language the app and their alerts come in, light mode, the
/// password, and — for a sign-in at @replit.com, which has no mailbox — the
/// personal email their password links go to. Residents have the first three
/// on their own Profile (WHAT'S NEXT, 1.2 and 1.3, and the 6 November list).
class StaffAccountSection extends StatefulWidget {
  const StaffAccountSection({
    super.key,
    required this.api,
    this.me,
    this.rowGap = 8,
  });

  final ApiClient api;

  /// Space between the header and its rows: Figma RES-13 spaces a Profile
  /// 10 px throughout.
  final double rowGap;

  /// GET /auth/me: the sign-in, and the personal email if there is one.
  final Map<String, dynamic>? me;

  /// A sign-in at the RepLiT domain: an address with no mailbox behind it.
  static bool hasNoMailbox(Map<String, dynamic>? me) =>
      '${me?['email'] ?? ''}'.trim().toLowerCase().endsWith('@replit.com');

  @override
  State<StaffAccountSection> createState() => _StaffAccountSectionState();
}

class _StaffAccountSectionState extends State<StaffAccountSection> {
  late String? _personal = widget.me?['personal_email'] as String?;
  late final bool _confirmed = widget.me?['personal_email_verified'] == true;

  Future<void> _editPersonal() async {
    final email = await showAppDialog<String>(
      context: context,
      builder: (_) => _PersonalEmailDialog(api: widget.api, initial: _personal),
    );
    if (email == null || !mounted) return;
    final before = _personal;
    final same = before?.toLowerCase() == email.toLowerCase();
    final kept = _confirmed && !same;
    // One that is confirmed stays until the new one is (backend v1.12.74).
    if (!_confirmed) setState(() => _personal = email);
    ScaffoldMessenger.of(context).toast(
      _confirmed && same
          ? t('That email is already confirmed.')
          : kept
          ? t('We sent a link to {email}. Until you open it, {before} stays.', {
              'email': email,
              'before': before,
            })
          : t('We sent a link to {email}. Open it to confirm.', {
              'email': email,
            }),
      ToastTone.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    final gap = SizedBox(height: widget.rowGap);
    final personal = _personal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(t('Account')),
        SizedBox(height: widget.rowGap == 8 ? 12 : widget.rowGap),
        ListRow(
          leading: const IconPlate(AppIcons.menuBook),
          title: t('Language'),
          subtitle: t('Your alerts come in the same language'),
        ),
        gap,
        LanguageSwitch(api: widget.api),
        gap,
        // System, Light or Dark (Figma 14T, with System).
        const ThemeRow(),
        gap,
        ListRow(
          leading: const IconPlate(AppIcons.key),
          title: t('Change password'),
          subtitle: t('Signs you out of your other phones'),
          chevron: true,
          onTap: () => ChangePasswordScreen.open(context, api: widget.api),
        ),
        if (StaffAccountSection.hasNoMailbox(widget.me)) ...[
          gap,
          ListRow(
            leading: const IconPlate(AppIcons.mail),
            title: t('Personal email'),
            subtitle: personal == null
                ? t('Add one, so a forgotten password can be reset')
                : _confirmed
                ? t('{email} · confirmed', {'email': personal})
                : t('{email} · open the link we sent', {'email': personal}),
            chevron: true,
            onTap: _editPersonal,
          ),
        ],
      ],
    );
  }
}

/// The personal email, typed: their own, where password links go. Whoever
/// reads those links has the account, so it takes the password (v2.0.17): a
/// phone left unlocked for a minute is not enough.
class _PersonalEmailDialog extends StatefulWidget {
  const _PersonalEmailDialog({required this.api, this.initial});

  final ApiClient api;
  final String? initial;

  @override
  State<_PersonalEmailDialog> createState() => _PersonalEmailDialogState();
}

class _PersonalEmailDialogState extends State<_PersonalEmailDialog> {
  late final TextEditingController _email = TextEditingController(
    text: widget.initial ?? '',
  );
  final TextEditingController _password = TextEditingController();
  bool _sending = false;

  /// What is wrong with the email, or with the password or the sending.
  String? _error;
  String? _refused;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _say({String? email, String? password}) {
    if (!mounted) return;
    Touch.problem();
    setState(() {
      _sending = false;
      _error = email;
      _refused = password;
    });
  }

  Future<void> _send() async {
    if (_sending) return;
    final email = _email.text.trim();
    final noMailbox = t(
      'Use your own email: @replit.com addresses have no mailbox.',
    );
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      return _say(email: t('Enter an email like name@gmail.com.'));
    }
    if (email.toLowerCase().endsWith('@replit.com')) {
      return _say(email: noMailbox);
    }
    if (_password.text.isEmpty) {
      return _say(password: t('Enter your password.'));
    }
    setState(() {
      _sending = true;
      _error = _refused = null;
    });
    try {
      await widget.api.setPersonalEmail(email, password: _password.text);
      if (mounted) Navigator.of(context).pop(email);
    } on SessionExpiredException catch (e) {
      _say(password: e.message);
    } on ApiException catch (e) {
      switch (e.code) {
        case 'not_personal':
          _say(email: noMailbox);
        // In the app's words already (ApiClient).
        case 'disposable_email':
          _say(email: e.message);
        // Another address within a minute (v2.0.18): "Try again" was no help.
        case 'email_link_cooldown':
          _say(
            email: t(
              'We just sent a link to the email before. Wait {n} seconds, '
              'then try another one.',
              {'n': (e.details?['retry_after_seconds'] as num?)?.toInt() ?? 60},
            ),
          );
        case 'limit_reached':
          _say(password: e.message);
        case 'wrong_password':
          _say(password: t('The password is not right.'));
        default:
          _say(
            password:
                slowDownMessage(e) ??
                t('The email could not be saved. Try again.'),
          );
      }
    } catch (_) {
      _say(password: t('The email could not be saved. Try again.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(t('PERSONAL EMAIL'), style: context.type.screenTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t(
              'If you forget your password, the reset link comes to this '
              'email.',
            ),
            style: context.type.body,
          ),
          const SizedBox(height: 16),
          TextField(
            inputFormatters: const [NoEmojiFormatter()],
            controller: _email,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            textInputAction: TextInputAction.next,
            style: context.type.input,
            decoration: InputDecoration(
              hintText: 'name@gmail.com',
              errorText: _error,
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('personal-email-password'),
            inputFormatters: const [NoEmojiFormatter()],
            controller: _password,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _send(),
            style: context.type.input,
            decoration: InputDecoration(
              hintText: t('Your RepLiT password'),
              errorText: _refused,
              errorMaxLines: 4,
            ),
          ),
        ],
      ),
      scrollable: true,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t('CANCEL'), style: TextStyle(color: context.pal.muted)),
        ),
        TextButton(
          onPressed: _sending ? null : _send,
          child: Text(
            t('SEND LINK'),
            style: TextStyle(
              color: _sending ? context.pal.muted : context.pal.accent,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}
