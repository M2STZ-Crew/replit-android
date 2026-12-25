import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../alerts/touch.dart';
import '../theme.dart';
import '../widgets/app_icons.dart';
import '../i18n/i18n.dart';

/// The two contact details the Profile can mask.
enum ContactField { email, mobile }

/// Whether the resident's own email and mobile number show in full.
///
/// Like a wallet app's hidden balance: masked until its eye is tapped, so a
/// glance over a shoulder at the Profile tab does not read either one off the
/// screen. Each has its own eye (Figma CIT-14, contact masking 1-3: the email
/// can show while the mobile number stays masked). The choice is the
/// resident's and stays on this phone, like the theme; nothing about it is
/// sent anywhere.
abstract final class ContactMask {
  /// One choice for both, before each detail had its own eye (v1.12.69 and
  /// older). Read once, as where both start.
  static const String _legacyKey = 'contact_hidden_v1';

  static String _key(ContactField field) => 'contact_${field.name}_hidden_v1';

  /// The dots that stand for what is hidden. Always the same number, so the
  /// mask does not give away how long the hidden part is.
  static const String dots = '••••';

  /// True while the email is masked. Masked is the default.
  static final ValueNotifier<bool> emailHidden = ValueNotifier(true);

  /// True while the mobile number is masked. Masked is the default.
  static final ValueNotifier<bool> mobileHidden = ValueNotifier(true);

  static ValueNotifier<bool> of(ContactField field) => switch (field) {
    ContactField.email => emailHidden,
    ContactField.mobile => mobileHidden,
  };

  /// Read the saved choices. Called once, before the first frame.
  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final legacy = prefs.getBool(_legacyKey) ?? true;
      for (final field in ContactField.values) {
        of(field).value = prefs.getBool(_key(field)) ?? legacy;
      }
    } catch (_) {
      // No storage: they stay masked.
    }
  }

  static Future<void> set(ContactField field, bool value) async {
    of(field).value = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key(field), value);
    } catch (_) {
      // The change still holds for this session.
    }
  }

  static Future<void> toggle(ContactField field) =>
      set(field, !of(field).value);

  /// For tests: back to masked, without touching storage.
  @visibleForTesting
  static void reset() {
    for (final field in ContactField.values) {
      of(field).value = true;
    }
  }

  /// `maria.reyes@gmail.com` → `ma••••@gmail.com`: the first two letters of
  /// the name, the domain in full. Anything without an @ keeps its first two
  /// characters.
  static String email(String raw) {
    final at = raw.indexOf('@');
    final name = at < 0 ? raw : raw.substring(0, at);
    final domain = at < 0 ? '' : raw.substring(at);
    final keep = name.length <= 2
        ? name.characters.take(1)
        : name.characters.take(2);
    return '$keep$dots$domain';
  }

  /// `+639171234567` → `09•• ••• ••67`: the 09 every Philippine mobile number
  /// starts with and its last two digits. A number in another shape keeps its
  /// first two and last two characters.
  static String mobile(String raw) {
    final national = _national(raw);
    if (national != null) {
      return '${national.substring(0, 2)}•• ••• ••${national.substring(9)}';
    }
    final text = raw.trim();
    if (text.length <= 4) return dots;
    return '${text.substring(0, 2)}$dots${text.substring(text.length - 2)}';
  }

  /// `+639171230142` → `•••• ••• 0142`: the last four digits only, for a
  /// number on someone else's screen (04 · Help alert, Contact value
  /// (inline)).
  static String lastFour(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.length <= 4) return '$dots •••';
    return '$dots ••• ${digits.substring(digits.length - 4)}';
  }

  /// `+639171230142` → `0917 123 0142`: a Philippine mobile number as it is
  /// read out; a number in another shape as it came.
  static String spaced(String raw) {
    final national = _national(raw);
    if (national == null) return raw.trim();
    return '${national.substring(0, 4)} ${national.substring(4, 7)} '
        '${national.substring(7)}';
  }

  /// A Philippine mobile number as its 11 national digits (`09…`), or null
  /// for a number in any other shape.
  static String? _national(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    return switch (digits) {
      _ when digits.startsWith('63') && digits.length == 12 =>
        '0${digits.substring(2)}',
      _ when digits.startsWith('09') && digits.length == 11 => digits,
      _ when digits.startsWith('9') && digits.length == 10 => '0$digits',
      _ => null,
    };
  }
}

/// The eye that shows or hides one contact detail, as a wallet app's does for
/// a balance (Figma Contact row: a 48 px target, a 24 px eye). The open eye
/// while it is masked, the slashed eye while it shows.
class ContactMaskToggle extends StatelessWidget {
  const ContactMaskToggle(this.field, {super.key});

  final ContactField field;

  @override
  Widget build(BuildContext context) {
    final email = field == ContactField.email;
    return ValueListenableBuilder<bool>(
      valueListenable: ContactMask.of(field),
      builder: (context, hidden, _) => Semantics(
        // Its own node: the row it sits in reads as one item otherwise.
        container: true,
        button: true,
        label: switch ((email, hidden)) {
          (true, true) => t('Show email'),
          (true, false) => t('Hide email'),
          (false, true) => t('Show mobile number'),
          (false, false) => t('Hide mobile number'),
        },
        excludeSemantics: true,
        onTap: Touch.ticks(() => ContactMask.toggle(field)),
        child: InkResponse(
          key: ValueKey('contact-mask-${field.name}'),
          onTap: Touch.ticks(() => ContactMask.toggle(field)),
          radius: 24,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(
              hidden ? AppIcons.visibility : AppIcons.visibilityOff,
              size: 24,
              color: context.pal.onBackground,
            ),
          ),
        ),
      ),
    );
  }
}
