import 'dart:async';

import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/push_service.dart';
import '../api/session.dart';
import '../models/person_rules.dart';
import '../models/phone_numbers.dart';
import '../models/ph_mobile.dart';
import '../theme.dart';
import '../widgets/design.dart';
import '../widgets/email_link_sheet.dart';
import '../widgets/phone_code_sheet.dart';
import '../store_build.dart';
import 'role_gate.dart';
import '../widgets/app_icons.dart';
import '../i18n/i18n.dart';
import '../widgets/no_emoji.dart';
import '../widgets/toast.dart';

/// "03 Sign up" from the REPLIT-OVERHAUL Figma.
///
/// First name, last name, email, mobile number, password. The names and the
/// email are required; email first (WHAT'S NEXT, 2.2), as it is how everyone
/// signs in while mobile numbers wait for an SMS provider. Until then the
/// mobile number is optional (7 November): a number given is kept as an
/// unchecked contact number, and no code is texted. The email is checked
/// instead: the moment the account exists, a link is emailed to it, to open
/// in Gmail, and a sheet over this form waits for it ([showEmailLinkSheet]);
/// "Later" is allowed, and Profile asks again. With [PhoneNumbers.open]
/// the number is required again, and proving it is theirs is part of signing
/// up: the moment the account exists, a code is texted to it and a sheet over
/// this form takes it back ([showPhoneCodeSheet]); closing the sheet is
/// allowed, and RoleGate asks again. Birthday and gender stay in
/// Edit Profile. The password field keeps a show/hide eye the frame does not
/// draw: with the confirm field gone, it is the only way to check what you
/// typed.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, this.api});

  final ApiClient? api;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  late final ApiClient _api = widget.api ?? ApiClient();
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _mobile = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  bool _agree = false;
  bool _obscure = true;
  bool _loading = false;

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _mobile.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    String tidy(TextEditingController c) =>
        c.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    final first = tidy(_first);
    final last = tidy(_last);
    final mobile = _mobile.text.trim();
    final email = _email.text.trim();
    final password = _password.text;

    if (first.isEmpty) return _error(t('Please enter your first name.'));
    if (last.isEmpty) return _error(t('Please enter your last name.'));
    // Letters, as on the ID (QA Z-10, v1.12.44; the server checks too).
    if (!looksLikeName(first) || !looksLikeName(last)) {
      return _error(
        t(
          'Use letters for your name. Spaces, periods, apostrophes and '
          'hyphens are fine; numbers and emoji are not.',
        ),
      );
    }
    // Required once SMS is settled; until then optional, but a number given
    // has to be one.
    if ((PhoneNumbers.open || mobile.isNotEmpty) &&
        !looksLikePhMobile(mobile)) {
      return _error(t('Enter your mobile number, like 0917 123 4567.'));
    }
    // A whole address (QA D-02, v1.12.44); the server also asks whether its
    // domain takes mail.
    if (!looksLikeEmail(email)) {
      return _error(t('Please enter a valid email address.'));
    }
    if (password.length < 8) {
      return _error(t('Password must be at least 8 characters.'));
    }
    if (!_agree) {
      return _error(t('Please agree to sharing your location and reports.'));
    }

    setState(() => _loading = true);
    try {
      await _api.signup(
        email: email,
        password: password,
        fullName: '$first $last',
        mobile: mobile.isEmpty ? null : mobile,
      );
      await Session.instance.persist();
      unawaited(PushService.instance.syncForUser());
      if (!mounted) return;
      setState(() => _loading = false);
      // Verified or not, the account exists now; RoleGate decides what next.
      if (PhoneNumbers.open) {
        await showPhoneCodeSheet(context, phone: mobile, api: _api);
      } else {
        // Confirm before use (v1.12.49): no Later. "Wrong email? Start
        // over" signs out, back on this form; the account made with the
        // wrong address goes by itself a day after sign-up.
        final confirmed = await showEmailLinkSheet(
          context,
          email: email,
          api: _api,
          required: true,
        );
        if (!confirmed) {
          try {
            await _api.logout();
          } catch (_) {}
          await Session.instance.clear();
          if (!mounted) return;
          _error(t('Signed out. Sign up again with the right email.'));
          return;
        }
      }
      if (!mounted) return;
      await Navigator.of(
        context,
      ).pushReplacement(MaterialPageRoute(builder: (_) => const RoleGate()));
    } on ApiException catch (e) {
      _error(e.message);
    } catch (_) {
      _error(
        t(
          'No internet connection. Turn on mobile data or Wi-Fi, then try '
          'again. Hotlines work without internet.',
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _error(String message) {
    ScaffoldMessenger.of(context).toast(message, ToastTone.error);
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Scaffold(
      backgroundColor: pal.background,
      body: SafeArea(
        // Figma CIT-03: the form scrolls under a pinned "Create account".
        child: Column(
          children: [
            Expanded(
              child: ScrollFade(
                child: SingleChildScrollView(
                  // Little at the foot: the pinned footer brings its own 16.
                  padding: const EdgeInsets.fromLTRB(24, 26, 24, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _form(context),
                  ),
                ),
              ),
            ),
            ColoredBox(
              color: pal.background,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: AppButton(
                    t('Create account'),
                    run: true,
                    busy: _loading,
                    busyLabel: t('Creating account…'),
                    onPressed: _loading ? null : _submit,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _form(BuildContext context) => [
    const Align(alignment: Alignment.centerLeft, child: BackWell()),
    const SizedBox(height: 28),
    Text(t('CREATE YOUR ACCOUNT'), style: context.type.display),
    const SizedBox(height: 8),
    Text(
      PhoneNumbers.open
          ? t(
              'We will text a code to your mobile number to check it '
              'is yours. You sign in with it from then on.',
            )
          : t(
              'Just the basics for now. Your number and ID can wait — reports '
              'work either way.',
            ),
      style: context.type.body,
    ),
    const SizedBox(height: 48),
    // First and last name (7 November), side by side so the form keeps
    // Figma's three rows: name, email, password.
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: LabeledField(
            label: t('First name'),
            builder: (focus) => TextField(
              inputFormatters: const [NoEmojiFormatter()],
              controller: _first,
              focusNode: focus,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.givenName],
              style: context.type.input,
              decoration: InputDecoration(hintText: t('As on your ID')),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: LabeledField(
            label: t('Last name'),
            builder: (focus) => TextField(
              inputFormatters: const [NoEmojiFormatter()],
              controller: _last,
              focusNode: focus,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.familyName],
              style: context.type.input,
              decoration: InputDecoration(hintText: t('As on your ID')),
            ),
          ),
        ),
      ],
    ),
    const SizedBox(height: 12),
    LabeledField(
      label: t('Email address'),
      builder: (focus) => TextField(
        inputFormatters: const [NoEmojiFormatter()],
        controller: _email,
        focusNode: focus,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.next,
        autocorrect: false,
        autofillHints: const [AutofillHints.email],
        style: context.type.input,
        decoration: InputDecoration(hintText: t('you@email.com')),
      ),
    ),
    // Asked for here once SMS is settled ([PhoneNumbers]), as the way to
    // sign in. Until then Figma CIT-03 leaves the number for later: Edit
    // Profile keeps it as a contact number.
    if (PhoneNumbers.open) ...[
      const SizedBox(height: 12),
      LabeledField(
        label: t('Mobile number'),
        builder: (focus) => TextField(
          controller: _mobile,
          focusNode: focus,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.telephoneNumber],
          inputFormatters: const [NoEmojiFormatter(), PhMobileFormatter()],
          style: context.type.input,
          decoration: const InputDecoration(hintText: kPhMobileHint),
        ),
      ),
    ],
    const SizedBox(height: 12),
    LabeledField(
      label: t('Password'),
      builder: (focus) => TextField(
        inputFormatters: const [NoEmojiFormatter()],
        controller: _password,
        focusNode: focus,
        obscureText: _obscure,
        textInputAction: TextInputAction.done,
        autofillHints: const [AutofillHints.newPassword],
        style: context.type.input,
        decoration: InputDecoration(
          hintText: t('At least 8 characters'),
          suffixIcon: IconButton(
            iconSize: 18,
            color: context.pal.muted,
            tooltip: _obscure ? t('Show password') : t('Hide password'),
            icon: Icon(_obscure ? AppIcons.visibility : AppIcons.visibilityOff),
            onPressed: () => setState(() => _obscure = !_obscure),
          ),
        ),
      ),
    ),
    const SizedBox(height: 4),
    _terms(),
    // The link's 44 px target already leaves room under its text.
    const SizedBox(height: 6),
    Eyebrow(t('Build your credibility score'), color: context.pal.muted),
    const SizedBox(height: 12),
    // The trust weights the server scores (§2.3), shown so the later steps
    // have a reason. Informational, not buttons — there is nothing to verify
    // until the account exists.
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _Weight('+40%', t('Number'), soon: !PhoneNumbers.open)),
        const SizedBox(width: 8),
        Expanded(child: _Weight('+50%', t('National ID'))),
        const SizedBox(width: 8),
        Expanded(child: _Weight('+10%', t('Email'))),
      ],
    ),
  ];

  /// The agreement, and the privacy policy it rests on (v1.12.44).
  Widget _terms() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _agreement(),
        Padding(
          // Under the sentence: the 22 px box and its 12 px gap, less the
          // link's own 4.
          padding: const EdgeInsets.only(left: 30),
          child: TextLink(
            t('Read the privacy policy'),
            onTap: () => unawaited(PolicyLinks.openPrivacy()),
          ),
        ),
      ],
    );
  }

  Widget _agreement() => AppCheckbox(
    value: _agree,
    onChanged: (v) => setState(() => _agree = v),
    label: t(
      'I agree that my location and reports may be shared with responders '
      'and their agencies during an emergency.',
    ),
  );
}

/// One verification weight: "+40%" over "Number" (Figma CIT-03's chips).
class _Weight extends StatelessWidget {
  const _Weight(this.value, this.label, {this.soon = false});

  final String value;
  final String label;

  /// Not open yet: drawn faint ([PhoneNumbers]).
  final bool soon;

  @override
  Widget build(BuildContext context) {
    return Opacity(opacity: soon ? 0.45 : 1, child: _panel(context));
  }

  Widget _panel(BuildContext context) {
    return Panel(
      radius: AppRadius.chip,
      // Figma's 12 × 10, inside the 1 px edge.
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: context.type.cardTitleSm.copyWith(color: context.pal.accent),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: context.type.labelSm.copyWith(
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
              color: context.pal.muted,
            ),
          ),
        ],
      ),
    );
  }
}
