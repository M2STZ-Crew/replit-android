import 'dart:async';

import 'package:flutter/material.dart';

import '../../alerts/touch.dart';
import '../../api/api_client.dart';
import '../../i18n/i18n.dart';
import '../../theme.dart';
import '../../widgets/coordinator_kit.dart';
import '../../widgets/design.dart';
import '../../widgets/no_emoji.dart';
import '../../widgets/toast.dart';

/// A new responder's account (06 · COO-22b): their name, their own email, and
/// what they do on the team.
///
/// Figma asks for a full name and an email to sign in with. The account
/// directory makes the address from the first initial and the surname, so the
/// name is asked in two parts and the address it makes stands under them; the
/// email is their own, where a link confirms it and sets the password (the
/// 6 November list), and where Forgot password? sends later.
///
/// Pops with the server's answer once the account is made.
class AddResponderScreen extends StatefulWidget {
  const AddResponderScreen({
    super.key,
    required this.api,
    required this.organisation,
  });

  final ApiClient api;

  /// Whose team they join, over the title.
  final String organisation;

  @override
  State<AddResponderScreen> createState() => _AddResponderScreenState();
}

enum _Field { first, last, email }

class _AddResponderScreenState extends State<AddResponderScreen> {
  final TextEditingController _first = TextEditingController();
  final TextEditingController _last = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _title = TextEditingController();
  final Map<_Field, FocusNode> _focus = {};
  final ScrollController _scroll = ScrollController();

  Timer? _debounce;

  /// The address their name makes, once the server has said.
  String? _address;
  bool _asking = false;
  bool _busy = false;

  /// What to fix, under its field; checked when they send.
  Map<_Field, String> _wrong = const {};

  /// What the server refused that is no one field's.
  String? _refusal;

  @override
  void dispose() {
    _debounce?.cancel();
    _first.dispose();
    _last.dispose();
    _email.dispose();
    _title.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// A field they are fixing stops saying it is wrong.
  void _typed(_Field field) {
    if (!_wrong.containsKey(field) && _refusal == null) return;
    setState(() {
      _wrong = {..._wrong}..remove(field);
      _refusal = null;
    });
  }

  /// The address as the name is typed: a moment after the last key.
  void _onName(_Field field) {
    _typed(field);
    _debounce?.cancel();
    if (_first.text.trim().isEmpty || _last.text.trim().isEmpty) {
      setState(() {
        _address = null;
        _asking = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 400), _askAddress);
  }

  Future<void> _askAddress() async {
    final first = _first.text.trim();
    final last = _last.text.trim();
    bool unchanged() =>
        first == _first.text.trim() && last == _last.text.trim();
    setState(() => _asking = true);
    try {
      final address = await widget.api.previewResponderEmail(first, last);
      // Only if the name has not changed while the answer was on its way.
      if (mounted && unchanged()) setState(() => _address = address);
    } on ApiException catch (e) {
      if (mounted && unchanged()) {
        setState(() => _wrong = {..._wrong, _Field.last: e.message});
      }
    } catch (_) {
      // Creating the account works the address out itself; this is a preview.
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  Map<_Field, String> _check() {
    final email = _email.text.trim();
    return {
      if (_first.text.trim().isEmpty)
        _Field.first: t('Enter their first name.'),
      if (_last.text.trim().isEmpty) _Field.last: t('Enter their surname.'),
      if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email))
        _Field.email: t('Enter an email like name@gmail.com.')
      else if (email.toLowerCase().endsWith('@replit.com'))
        _Field.email: t(
          'Use their own email: @replit.com addresses have no mailbox.',
        ),
    };
  }

  /// Say what is wrong and go to the first of them.
  void _show(Map<_Field, String> wrong) {
    setState(() => _wrong = wrong);
    for (final field in _Field.values) {
      if (wrong.containsKey(field)) {
        _focus[field]?.requestFocus();
        return;
      }
    }
  }

  Future<void> _create() async {
    final wrong = _check();
    if (wrong.isNotEmpty) return _show(wrong);
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _refusal = null;
    });
    final title = _title.text.trim();
    try {
      final made = await widget.api.createResponder(
        firstName: _first.text.trim(),
        lastName: _last.text.trim(),
        personalEmail: _email.text.trim(),
        title: title.isEmpty ? null : title,
      );
      if (!mounted) return;
      Touch.sent();
      Navigator.of(context).pop(made);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      if (e.details?['field'] == 'personal_email') {
        _show({_Field.email: e.message});
      } else {
        Touch.problem();
        setState(() => _refusal = e.message);
        // It stands at the top of the form.
        if (_scroll.hasClients) {
          unawaited(
            _scroll.animateTo(
              0,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
            ),
          );
        }
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(
        context,
      ).toast(t('Could not reach the server. Try again.'), ToastTone.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: context.pal.background,
        bottomNavigationBar: ActionBar(
          children: [
            AppButton(
              t('Create account'),
              run: true,
              busy: _busy,
              busyLabel: t('Creating account…'),
              onPressed: _busy ? null : () => unawaited(_create()),
            ),
          ],
        ),
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DetailHeader(
                eyebrow: widget.organisation,
                title: t('Add a Responder'),
                subtitle: t('They join your organisation only'),
                onBack: () {
                  if (!_busy) Navigator.of(context).maybePop();
                },
              ),
              Expanded(
                child: ScrollFade(
                  child: ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(
                      24,
                      4,
                      24,
                      kScrollFadeEndPadding,
                    ),
                    children: _form(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _form() {
    const gap = SizedBox(height: 16);
    final address = _address;
    return [
      if (_refusal case final why?) ...[
        InlineAlert(
          tone: AlertTone.danger,
          title: t('The account was not made'),
          body: why,
        ),
        gap,
      ],
      _field(
        _Field.first,
        _first,
        label: t('First name'),
        hint: t('Juan'),
        words: TextCapitalization.words,
        onChanged: (_) => _onName(_Field.first),
      ),
      gap,
      _field(
        _Field.last,
        _last,
        label: t('Surname'),
        hint: t('Dela Cruz'),
        words: TextCapitalization.words,
        onChanged: (_) => _onName(_Field.last),
        helper: address != null
            ? t('They sign in as {address}.', {'address': address})
            : _asking
            ? t('Working out their sign-in address…')
            : t('Their sign-in address is made from their name.'),
        helperKey: const ValueKey('email-preview'),
      ),
      gap,
      _field(
        _Field.email,
        _email,
        label: t('Their personal email'),
        hint: t('name@gmail.com'),
        keyboard: TextInputType.emailAddress,
        onChanged: (_) => _typed(_Field.email),
        helper: t(
          'We email them a link to set their password. Reset links go there '
          'too.',
        ),
      ),
      gap,
      _field(
        null,
        _title,
        label: t('Position (optional)'),
        hint: t('For example, Driver or Nozzle'),
        words: TextCapitalization.words,
        action: TextInputAction.done,
        maxLength: 80,
      ),
      gap,
      InlineAlert(
        body: t(
          'Responders see the incidents that ask for your agency. They can’t '
          'create accounts.',
        ),
      ),
    ];
  }

  Widget _field(
    _Field? field,
    TextEditingController controller, {
    required String label,
    required String hint,
    ValueChanged<String>? onChanged,
    String? helper,
    Key? helperKey,
    TextInputType? keyboard,
    TextCapitalization words = TextCapitalization.none,
    TextInputAction action = TextInputAction.next,
    int? maxLength,
  }) {
    final wrong = field == null ? null : _wrong[field];
    final note = wrong ?? helper;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LabeledField(
          label: label,
          builder: (focus) {
            if (field != null) _focus[field] = focus;
            return TextField(
              controller: controller,
              focusNode: focus,
              enabled: !_busy,
              inputFormatters: const [NoEmojiFormatter()],
              keyboardType: keyboard,
              autocorrect: false,
              maxLength: maxLength,
              textCapitalization: words,
              textInputAction: action,
              onChanged: onChanged,
              style: context.type.input,
              decoration: InputDecoration(
                hintText: hint,
                counterText: '',
                // The red edge; the sentence is drawn below, with its icon.
                error: wrong == null ? null : const SizedBox.shrink(),
              ),
            );
          },
        ),
        if (note != null) ...[
          const SizedBox(height: 8),
          FieldNote(
            note,
            key: wrong == null ? helperKey : null,
            wrong: wrong != null,
          ),
        ],
      ],
    );
  }
}
