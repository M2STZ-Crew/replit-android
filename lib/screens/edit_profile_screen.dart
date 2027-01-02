import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/api_client.dart';
import '../models/ph_mobile.dart';
import '../theme.dart';
import '../widgets/design.dart';
import '../widgets/app_icons.dart';
import '../i18n/i18n.dart';
import '../models/person_rules.dart';
import '../widgets/no_emoji.dart';
import '../widgets/toast.dart';

const List<String> _genders = ['Male', 'Female', 'Other', 'Prefer not to say'];

/// Edit the citizen's profile fields (full name / mobile / DOB / gender) →
/// PATCH /auth/me/profile. Pops with `true` on a successful save.
/// 18 and over (12 Nov 2026: "don't accept 17 y/o and below"): the date
/// of birth calendar ends on the last birthday that makes someone 18
/// [today]; the server refuses anything later too (a 400 `underage`).
DateTime latestBirthday(DateTime today) =>
    DateTime(today.year - 18, today.month, today.day);

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({
    super.key,
    this.fullName,
    this.mobile,
    this.dateOfBirth,
    this.gender,
    this.api,
  });

  final String? fullName;
  final String? mobile;
  final String? dateOfBirth; // ISO yyyy-MM-dd
  final String? gender;
  final ApiClient? api;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController _name = TextEditingController(
    text: widget.fullName ?? '',
  );
  // Shown the way it is typed (0917 123 4567), whatever form it was saved in.
  late final TextEditingController _mobile = TextEditingController(
    text: localPhMobile(widget.mobile).isEmpty
        ? (widget.mobile ?? '')
        : localPhMobile(widget.mobile),
  );

  DateTime? _dob;
  String? _gender;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.dateOfBirth != null) {
      _dob = DateTime.tryParse(widget.dateOfBirth!);
    }
    if (widget.gender != null && _genders.contains(widget.gender)) {
      _gender = widget.gender;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _mobile.dispose();
    super.dispose();
  }

  String _two(int n) => n.toString().padLeft(2, '0');
  String _iso(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';
  String _pretty(DateTime d) => '${_two(d.month)}/${_two(d.day)}/${d.year}';

  Future<void> _pickDob() async {
    final latest = latestBirthday(DateTime.now());
    final dob = _dob;
    final picked = await showDatePicker(
      context: context,
      initialDate: dob != null && !dob.isAfter(latest) ? dob : latest,
      firstDate: DateTime(1900),
      lastDate: latest,
      helpText: t('Date of birth · 18 or older'),
    );
    if (picked != null) setState(() => _dob = picked);
  }

  /// The ID was checked for what they have now: another name needs it again
  /// (v2.0.18). Until then anybody could be "verified".
  Future<bool> _sendsIdAgain() async {
    final yes = await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('Send your ID again?')),
        content: Text(
          t(
            'Your National ID was checked for the name and birth date you have '
            'now. If you change them, it has to be checked again.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(t('Keep them')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(t('Change them')),
          ),
        ],
      ),
    );
    return yes == true;
  }

  Future<void> _save({bool checkAgain = false}) async {
    final name = _name.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    // Letters, as on the ID (QA Z-10, v1.12.44; the server checks too).
    if (name.isNotEmpty && !looksLikeName(name)) {
      ScaffoldMessenger.of(context).toast(
        t(
          'Use letters only. Spaces, periods, apostrophes and hyphens are '
          'fine.',
        ),
        ToastTone.error,
      );
      return;
    }
    setState(() => _saving = true);
    final api = widget.api ?? ApiClient();
    try {
      await api.updateProfile(
        fullName: name.isEmpty ? null : name,
        mobile: _mobile.text.trim().isEmpty ? null : _mobile.text.trim(),
        dateOfBirth: _dob == null ? null : _iso(_dob!),
        gender: _gender,
        checkAgain: checkAgain,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).toast(t('Profile updated.'), ToastTone.success);
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == ApiClient.checkedWithId && !checkAgain) {
        setState(() => _saving = false);
        if (await _sendsIdAgain() && mounted) await _save(checkAgain: true);
        return;
      }
      ScaffoldMessenger.of(context).toast(e.message, ToastTone.error);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).toast(t('Could not save. Check your connection.'), ToastTone.error);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.pal.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeader(title: t('Edit profile')),
              const SizedBox(height: 24),
              _field(t('Full name'), _name, t('Your full name')),
              const SizedBox(height: 14),
              _field(
                t('Mobile number'),
                _mobile,
                kPhMobileHint,
                keyboard: TextInputType.phone,
                formatters: const [PhMobileFormatter()],
              ),
              const SizedBox(height: 14),
              LabeledField(label: t('Date of birth'), builder: _dobField),
              const SizedBox(height: 14),
              LabeledField(label: t('Gender'), builder: _genderField),
              const SizedBox(height: 24),
              _saveButton(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController c,
    String hint, {
    TextInputType? keyboard,
    List<TextInputFormatter>? formatters,
  }) => LabeledField(
    label: label,
    builder: (focus) => TextField(
      controller: c,
      focusNode: focus,
      keyboardType: keyboard,
      inputFormatters: [const NoEmojiFormatter(), ...?formatters],
      style: context.type.input,
      decoration: InputDecoration(hintText: hint),
    ),
  );

  /// Looks like the fields above it, and opens the calendar.
  Widget _dobField(FocusNode focus) {
    final dob = _dob;
    return Semantics(
      button: true,
      child: InkWell(
        focusNode: focus,
        borderRadius: BorderRadius.circular(AppRadius.control),
        onTap: _pickDob,
        child: InputDecorator(
          isFocused: focus.hasFocus,
          isEmpty: dob == null,
          // As in a TextField: the hint's line is as high as the date's.
          baseStyle: context.type.input,
          decoration: const InputDecoration(hintText: 'mm/dd/yyyy'),
          child: dob == null
              ? null
              : Text(_pretty(dob), style: context.type.input),
        ),
      ),
    );
  }

  Widget _genderField(FocusNode focus) => InputDecorator(
    isFocused: focus.hasFocus,
    // The list's line is 24 px high, a field's 22: as tall as the others.
    decoration: const InputDecoration(
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        focusNode: focus,
        isDense: true,
        isExpanded: true,
        value: _gender,
        hint: Text(
          t('Select'),
          style: context.type.input.copyWith(color: context.pal.placeholder),
        ),
        focusColor: Colors.transparent,
        dropdownColor: context.pal.surfaceSolid,
        borderRadius: BorderRadius.circular(AppRadius.control),
        icon: AppIcon(
          AppIcons.keyboardArrowDown,
          size: 20,
          color: context.pal.onBackground,
        ),
        style: context.type.input,
        items: _genders
            .map((g) => DropdownMenuItem(value: g, child: Text(t(g))))
            .toList(),
        onChanged: (v) => setState(() => _gender = v),
      ),
    ),
  );

  Widget _saveButton() => AppButton(
    t('Save changes'),
    run: true,
    busy: _saving,
    busyLabel: t('Saving…'),
    onPressed: _saving ? null : _save,
  );
}
