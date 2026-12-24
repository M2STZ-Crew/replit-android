import 'dart:async';

import 'package:flutter/material.dart';

import '../api/account_freeze.dart';
import '../api/api_client.dart';
import '../api/sign_in_limits.dart';
import '../api/push_service.dart';
import '../api/session.dart';
import '../api/web_only.dart';
import '../i18n/i18n.dart';
import '../store_build.dart';
import '../theme.dart';
import '../widgets/app_icons.dart';
import '../widgets/design.dart';
import 'login_screen.dart';
import '../widgets/no_emoji.dart';

/// Profile > Delete my account (v1.12.44, Google Play's rule; v1.12.45: frozen
/// for 30 days first). What happens and when, the password, then the account
/// is frozen (POST /auth/me/delete) and this phone signed out. Within the 30
/// days, signing in offers Restore my account; after them it is deleted for
/// good. The residents' site (reportwhatslit-app.vercel.app/delete-account)
/// does the same without the app.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key, this.api});

  final ApiClient? api;

  static Future<void> open(BuildContext context, {ApiClient? api}) =>
      Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => DeleteAccountScreen(api: api)));

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  late final ApiClient _api = widget.api ?? ApiClient();
  final TextEditingController _password = TextEditingController();
  bool _show = false;
  bool _sure = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_password.text.isEmpty) {
      setState(() => _error = t('Enter your password.'));
      return;
    }
    if (!_sure) {
      setState(
        () => _error = t(
          'Tick the box to confirm. Deleting an account cannot be undone.',
        ),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    DateTime? goes;
    try {
      goes = await _api.deleteAccount(password: _password.text);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = switch (e.code) {
          _ when slowDownMessage(e) != null => slowDownMessage(e)!,
          'wrong_password' => t('The password is not right.'),
          'staff_account' => t(
            "This is a staff account. Your organization's administrator "
            'removes it.',
          ),
          _ => e.message,
        };
      });
      return;
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = t(
          'No internet connection. Turn on mobile data or Wi-Fi, then try '
          'again.',
        );
      });
      return;
    }
    // Frozen: this phone forgets the account until it is restored.
    // Bounded, as signing out is (WebOnly.cleanupFor): a background
    // scheduler that never answers must not keep the person here.
    try {
      await PushService.instance.unregister().timeout(WebOnly.cleanupFor);
    } catch (_) {
      // The server stopped this phone's alerts already.
    }
    await Session.instance.clear();
    final day = AccountFreeze.day(goes?.toUtc().toIso8601String());
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => LoginScreen(
          notice: day == null
              ? t(
                  'Your account is frozen and will be deleted in 30 days. To '
                  'keep it, sign in before then and choose Restore my account.',
                )
              : t(
                  'Your account is frozen and will be deleted on {date}. To '
                  'keep it, sign in before then and choose Restore my account.',
                  {'date': day},
                ),
        ),
      ),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    Widget step(String title, String text) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: context.type.rowTitleLg),
        const SizedBox(height: 3),
        Text(text, style: context.type.bodySm.copyWith(color: pal.textSoft)),
      ],
    );
    // Figma CIT-26: Back, the heading, what happens in one card, then the
    // password, the promise and the red-tinted button.
    return Scaffold(
      backgroundColor: pal.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 32),
          children: [
            const Align(alignment: Alignment.centerLeft, child: BackWell()),
            const SizedBox(height: 20),
            Semantics(
              header: true,
              child: Text(
                t('Delete my account').toUpperCase(),
                style: context.type.heading1,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              t(
                'Your account is frozen for 30 days first, then deleted for '
                'good. You can restore it any time in those 30 days.',
              ),
              style: context.type.body.copyWith(color: pal.textSoft),
            ),
            const SizedBox(height: 24),
            Eyebrow(t('What happens'), color: pal.muted),
            const SizedBox(height: 8),
            Panel(
              radius: AppRadius.card,
              color: pal.surface,
              // Figma's 16, inside the 1 px edge.
              padding: const EdgeInsets.all(17),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  step(
                    t('Right away'),
                    t(
                      'You are signed out on every phone, and RepLiT stops '
                      'sending you alerts.',
                    ),
                  ),
                  const SizedBox(height: 14),
                  step(
                    t('For 30 days'),
                    t(
                      'Your account is kept, frozen. To keep it, sign in and '
                      'choose Restore my account.',
                    ),
                  ),
                  const SizedBox(height: 14),
                  step(
                    t('After 30 days'),
                    t(
                      'Your sign-in and profile (name, email, mobile number, '
                      'birthday, gender, language and last location), your '
                      'alerts and any National ID photos are deleted for good.',
                    ),
                  ),
                  const SizedBox(height: 14),
                  step(
                    t('What stays'),
                    t(
                      'The reports you sent stay in the barangay\'s incident '
                      'records, without your name.',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            LabeledField(
              label: t('Your password'),
              builder: (focus) => TextField(
                inputFormatters: const [NoEmojiFormatter()],
                controller: _password,
                focusNode: focus,
                obscureText: !_show,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _busy ? null : unawaited(_delete()),
                style: context.type.input,
                decoration: InputDecoration(
                  suffixIcon: IconButton(
                    iconSize: 20,
                    color: pal.muted,
                    tooltip: _show ? t('Hide password') : t('Show password'),
                    icon: Icon(
                      _show ? AppIcons.visibilityOff : AppIcons.visibility,
                    ),
                    onPressed: () => setState(() => _show = !_show),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            AppCheckbox(
              key: const ValueKey('delete-account-confirm'),
              value: _sure,
              onChanged: (v) => setState(() => _sure = v),
              alignTop: true,
              label: t(
                'I understand that my account is frozen now and deleted for '
                'good after 30 days unless I restore it.',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                key: const ValueKey('delete-account-error'),
                style: context.type.body.copyWith(color: pal.live),
              ),
            ],
            const SizedBox(height: 24),
            AppButton.danger(
              t('Delete my account'),
              key: const ValueKey('delete-account-button'),
              run: true,
              busy: _busy,
              busyLabel: t('Deleting…'),
              onPressed: _busy ? null : () => unawaited(_delete()),
            ),
            const SizedBox(height: 14),
            Center(
              child: TextLink(
                t('Read the privacy policy'),
                padding: 12,
                onTap: () => unawaited(PolicyLinks.openPrivacy()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
