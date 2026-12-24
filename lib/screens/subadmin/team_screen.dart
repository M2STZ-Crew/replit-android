import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/api_client.dart';
import '../../i18n/i18n.dart';
import '../../models/area_view.dart';
import '../../theme.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/coordinator_kit.dart';
import '../../widgets/design.dart';
import '../../widgets/skeleton.dart';
import '../../widgets/toast.dart';
import 'add_responder_screen.dart';

/// One of a coordinator's responder accounts (GET /team/responders).
class TeamMember {
  const TeamMember(this.raw);

  final Map<String, dynamic> raw;

  String get id => '${raw['id']}';
  String get name => _text('full_name') ?? t('Responder');

  /// The @replit.com address they sign in with.
  String get email => '${raw['email']}';

  bool get active => raw['is_active'] != false;
  bool get onARun => raw['responding'] == true;

  /// Never signed in yet. An older server does not say, and theirs count as
  /// signed in.
  bool get waiting => active && !onARun && raw['signed_in'] == false;

  /// The email with the link went to their own address, so "Forgot
  /// password?" can send another.
  bool get hasOwnEmail => _text('personal_email') != null;

  DateTime? get createdAt => parseTime(raw['created_at']);

  /// "Driver · Tanker 1": what they do, and the vehicle of their last run.
  String get does => [?_text('title'), ?_text('last_vehicle')].join(' · ');

  String? _text(String key) {
    final value = (raw[key] as String?)?.trim();
    return value == null || value.isEmpty ? null : value;
  }
}

/// The coordinator's responder accounts (06 · COO-22): where a responder's
/// account comes from (v1.12.4).
///
/// A coordinator makes the Response Team accounts of their own agency and
/// team ([AddResponderScreen]). Each gets an address from the account
/// directory (first initial and surname: `jdelacruz.firres@replit.com`), and
/// a link to set the password goes to their own email, since @replit.com has
/// no mailboxes. An account waits under "Not signed in yet" until its first
/// sign-in. Tapping one gives its address, a new password, and turns it off
/// or on: a deactivated account cannot sign in and keeps its history.
class TeamScreen extends StatefulWidget {
  const TeamScreen({super.key, this.me, this.api});

  final Map<String, dynamic>? me;
  final ApiClient? api;

  @override
  State<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends State<TeamScreen> {
  late final ApiClient _api = widget.api ?? ApiClient();

  List<TeamMember>? _team;
  bool _failed = false;

  /// The account a change is being saved for.
  String? _saving;

  /// "Pasay Fire Volunteers": whose accounts these are.
  String get _organisation {
    final name = (widget.me?['organization_name'] as String?)?.trim();
    if (name != null && name.isNotEmpty) return name;
    final agency = widget.me?['agency_type'] as String?;
    return agency == null ? t('Account') : agencyWord(agency);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final raw = await _api.getTeamResponders();
      if (!mounted) return;
      setState(() {
        _team = [
          for (final r in raw.whereType<Map<String, dynamic>>()) TeamMember(r),
        ];
        _failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      if (_team == null) {
        setState(() => _failed = true);
      } else {
        // The list stays; say this refresh did not get through.
        _toast(t("Couldn't load this list"));
      }
    }
  }

  void _toast(String message, [ToastTone tone = ToastTone.error]) =>
      ScaffoldMessenger.of(context).toast(message, tone);

  // ------------------------------------------------------------ actions ---
  Future<void> _add() async {
    final made = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) =>
            AddResponderScreen(api: _api, organisation: _organisation),
      ),
    );
    if (made == null || !mounted) return;
    unawaited(_load());
    final emailed =
        made['invite_email_sent'] != false &&
        made['temporary_password'] == null;
    if (emailed) {
      // COO-22c. The link is on its way to them: nothing to hand over.
      _toast(
        t('Account created for {name}', {'name': _named(made)}),
        ToastTone.success,
      );
    } else {
      await _showSignIn(made, created: true);
    }
  }

  static String _named(Map<String, dynamic> made) => TeamMember(
    (made['responder'] as Map?)?.cast<String, dynamic>() ?? const {},
  ).name;

  Future<void> _open(TeamMember r) async {
    final action = await showFrameSheet<_Action>(
      context,
      builder: (_) => _MemberSheet(member: r),
    );
    if (action == null || !mounted) return;
    final sure = switch (action) {
      _Action.reset => await _confirm(
        title: t('Give {name} a new password?', {'name': r.name}),
        body: t(
          'Their current password stops working. You will see the new one '
          'once, to hand over.',
        ),
        yes: t('New password'),
      ),
      _Action.deactivate => await _confirm(
        title: t('Deactivate {name}?', {'name': r.name}),
        body: r.onARun
            ? t(
                'They are on a response now; it will be released. They '
                'will not be able to sign in. Their history stays.',
              )
            : t(
                'They will not be able to sign in. Their history stays, and '
                'you can reactivate the account later.',
              ),
        yes: t('Deactivate'),
        danger: true,
      ),
      _Action.reactivate => true,
    };
    if (!sure || !mounted) return;
    setState(() => _saving = r.id);
    Map<String, dynamic>? newPassword;
    try {
      switch (action) {
        case _Action.reset:
          newPassword = await _api.resetResponderPassword(r.id);
        case _Action.deactivate:
          await _api.deactivateResponder(r.id);
          if (!mounted) return;
          _toast(
            t('{name} can no longer sign in.', {'name': r.name}),
            ToastTone.success,
          );
        case _Action.reactivate:
          await _api.reactivateResponder(r.id);
          if (!mounted) return;
          _toast(
            t('{name} can sign in again with their last password.', {
              'name': r.name,
            }),
            ToastTone.success,
          );
      }
    } on ApiException catch (e) {
      if (mounted) _toast(e.message);
    } catch (_) {
      if (mounted) _toast(t('Could not reach the server. Try again.'));
    }
    if (!mounted) return;
    setState(() => _saving = null);
    if (newPassword != null) await _showSignIn(newPassword, created: false);
    if (mounted) await _load();
  }

  /// The question before a change, in a sheet as every other decision here.
  Future<bool> _confirm({
    required String title,
    required String body,
    required String yes,
    bool danger = false,
  }) async {
    final sure = await showFrameSheet<bool>(
      context,
      builder: (sheet) => SheetFrame(
        children: [
          SheetTitles(
            eyebrow: t('Responder account'),
            eyebrowColour: danger ? context.pal.live : null,
            title: title,
            body: body,
          ),
          const SizedBox(height: 16),
          if (danger)
            AppButton.danger(
              yes,
              run: true,
              onPressed: () => Navigator.of(sheet).pop(true),
            )
          else
            AppButton(
              yes,
              run: true,
              onPressed: () => Navigator.of(sheet).pop(true),
            ),
          const SizedBox(height: 10),
          AppButton.secondary(
            t('Cancel'),
            onPressed: () => Navigator.of(sheet).pop(false),
          ),
        ],
      ),
    );
    return sure == true;
  }

  /// What the coordinator has to pass on themselves: a temporary password,
  /// shown this once, or why the email with the link did not go.
  Future<void> _showSignIn(
    Map<String, dynamic> made, {
    required bool created,
  }) => showFrameSheet<void>(
    context,
    // Closed with Done, never by a stray tap: the password is not shown again.
    dismissible: false,
    builder: (_) => _SignInSheet(
      name: _named(made),
      email: '${made['email']}',
      password: made['temporary_password'] as String?,
      problem: made['invite_email_sent'] == false
          ? made['detail'] as String?
          : null,
      created: created,
    ),
  );

  // -------------------------------------------------------------- build ---
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.pal.background,
      bottomNavigationBar: ActionBar(
        children: [AppButton(t('Add a Responder'), run: true, onPressed: _add)],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DetailHeader(
              eyebrow: _organisation,
              title: t('Responders'),
              subtitle: t(
                'You create Responder accounts. Your Admin creates '
                'Coordinators.',
              ),
            ),
            Expanded(
              child: ScrollFade(
                child: RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(
                      24,
                      4,
                      24,
                      kScrollFadeEndPadding,
                    ),
                    children: _roster(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _accounts(int n) =>
      n == 1 ? t('1 account') : t('{n} accounts', {'n': n});

  List<Widget> _roster() {
    final team = _team;
    if (team == null) {
      return [
        SectionHeader(t('Active')),
        const SizedBox(height: 16),
        if (_failed)
          ListLoadError(onRetry: _load, gap: 8)
        else
          SkeletonList(label: t('Loading your responders…'), gap: 8),
      ];
    }
    final active = [
      for (final r in team)
        if (r.active && !r.waiting) r,
    ];
    final waiting = [
      for (final r in team)
        if (r.waiting) r,
    ]..sort(_newestFirst);
    final off = [
      for (final r in team)
        if (!r.active) r,
    ];
    return [
      if (active.isNotEmpty || team.isEmpty) ...[
        SectionHeader(t('Active'), meta: _accounts(active.length)),
        const SizedBox(height: 16),
        if (team.isEmpty)
          EmptyState(
            card: true,
            title: t('No accounts yet'),
            body: t('Accounts you create appear here.'),
          ),
        ..._rows(active),
      ],
      if (waiting.isNotEmpty) ...[
        if (active.isNotEmpty) const SizedBox(height: 16),
        SectionHeader(t('Not signed in yet'), meta: _accounts(waiting.length)),
        const SizedBox(height: 16),
        ..._rows(waiting),
      ],
      if (off.isNotEmpty) ...[
        if (active.isNotEmpty || waiting.isNotEmpty) const SizedBox(height: 16),
        SectionHeader(t('Deactivated'), meta: _accounts(off.length)),
        const SizedBox(height: 16),
        ..._rows(off),
      ],
    ];
  }

  static int _newestFirst(TeamMember a, TeamMember b) {
    final x = a.createdAt, y = b.createdAt;
    if (x == null || y == null) return x == null ? (y == null ? 0 : 1) : -1;
    return y.compareTo(x);
  }

  List<Widget> _rows(List<TeamMember> members) => [
    for (final (i, r) in members.indexed) ...[
      if (i > 0) const SizedBox(height: 8),
      ListRow(
        leading: const IconPlate(AppIcons.person),
        title: r.name,
        subtitle: r.waiting
            ? createdText(r.createdAt)
            : (r.does.isEmpty ? r.email : r.does),
        trailing: r.id == _saving
            ? Spinner(label: t('Saving…'))
            : r.waiting
            ? RowValue(t('Waiting'))
            : r.onARun
            ? RowValue(t('On a run'), color: context.pal.accentInk)
            : null,
        chevron: !r.waiting,
        onTap: _saving == null ? () => _open(r) : null,
      ),
    ],
  ];
}

/// "Created just now", "Created 9:12 AM", "Created yesterday 5:40 PM".
String createdText(DateTime? at, {DateTime? now}) {
  if (at == null) return t('Not signed in yet');
  final n = now ?? DateTime.now();
  final today = at.year == n.year && at.month == n.month && at.day == n.day;
  return t('Created {when}', {
    'when': n.difference(at).inMinutes < 1
        ? t('just now')
        : today
        ? clockText(at)
        : whenText(at, now: n),
  });
}

enum _Action { reset, deactivate, reactivate }

/// One account: where it stands, its sign-in address to copy, and what the
/// coordinator can do about it.
class _MemberSheet extends StatelessWidget {
  const _MemberSheet({required this.member});

  final TeamMember member;

  String get _standing {
    if (!member.active) {
      return t('Deactivated. They cannot sign in; their history stays.');
    }
    if (member.onARun) return t('On a run now.');
    if (member.waiting) {
      return [
        if (member.createdAt case final at?)
          t('{created}, and not signed in yet.', {'created': createdText(at)})
        else
          t('Not signed in yet.'),
        if (member.hasOwnEmail)
          t(
            'If they lost the email with their link, “Forgot password?” sends '
            'a new one.',
          )
        else
          t('Reset password makes a new one to hand over.'),
      ].join(' ');
    }
    return t('Can sign in and go to incidents.');
  }

  @override
  Widget build(BuildContext context) {
    void choose(_Action action) => Navigator.of(context).pop(action);
    return SheetFrame(
      children: [
        SheetTitles(
          eyebrow: member.does.isEmpty ? t('Responder account') : member.does,
          title: member.name,
          body: _standing,
        ),
        const SizedBox(height: 16),
        CopyRow(
          icon: AppIcons.alternateEmail,
          label: t('Sign-in address'),
          value: member.email,
        ),
        const SizedBox(height: 16),
        if (member.active) ...[
          AppButton.secondary(
            t('Reset password'),
            icon: AppIcons.key,
            onPressed: () => choose(_Action.reset),
          ),
          const SizedBox(height: 10),
          AppButton.danger(
            t('Deactivate account'),
            icon: AppIcons.block,
            onPressed: () => choose(_Action.deactivate),
          ),
        ] else
          AppButton(
            t('Reactivate account'),
            icon: AppIcons.restartAlt,
            onPressed: () => choose(_Action.reactivate),
          ),
      ],
    );
  }
}

/// The address and, once, the password a coordinator hands over in person;
/// or the address and why the email with the link did not go.
class _SignInSheet extends StatelessWidget {
  const _SignInSheet({
    required this.name,
    required this.email,
    required this.password,
    required this.created,
    this.problem,
  });

  final String name;
  final String email;
  final String? password;
  final bool created;

  /// Why the email to their own address did not go, when it did not.
  final String? problem;

  @override
  Widget build(BuildContext context) {
    final password = this.password;
    return SheetFrame(
      children: [
        SheetTitles(
          eyebrow: password == null
              ? t('Responder account')
              : t('Shown only once'),
          title: created ? t('Account ready') : t('New password'),
          body: password == null
              ? t('{name} signs in with this address.', {'name': name})
              : created
              ? t('Give {name} these to sign in with.', {'name': name})
              : t('Give {name} this password to sign in with.', {'name': name}),
        ),
        const SizedBox(height: 16),
        CopyRow(
          icon: AppIcons.alternateEmail,
          label: t('Sign-in address'),
          value: email,
        ),
        if (password != null) ...[
          const SizedBox(height: 8),
          CopyRow(icon: AppIcons.key, label: t('Password'), value: password),
          const SizedBox(height: 16),
          InlineAlert(
            tone: AlertTone.warning,
            body: t(
              'Hand these over in person. The password is shown only this '
              'once. You can give them a new one from this screen.',
            ),
          ),
        ] else if (problem case final why?) ...[
          const SizedBox(height: 16),
          InlineAlert(
            tone: AlertTone.warning,
            title: t('The email did not go'),
            body: why,
          ),
        ],
        const SizedBox(height: 16),
        AppButton(
          t('Done'),
          run: true,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// A value to copy: a tap puts it on the clipboard and says so in the row, as
/// a message would show under the sheet it is on.
class CopyRow extends StatefulWidget {
  const CopyRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  State<CopyRow> createState() => _CopyRowState();
}

class _CopyRowState extends State<CopyRow> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.value));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      onTapHint: t('Copy {label}', {'label': widget.label}),
      child: ListRow(
        leading: IconPlate(widget.icon),
        title: widget.value,
        subtitle: _copied
            ? t('{label} copied.', {'label': widget.label})
            : widget.label,
        trailing: ExcludeSemantics(
          child: AppIcon(
            _copied ? AppIcons.check : AppIcons.contentCopy,
            size: 20,
            color: context.pal.onBackground,
          ),
        ),
        onTap: () => unawaited(_copy()),
      ),
    );
  }
}
