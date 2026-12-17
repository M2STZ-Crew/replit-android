import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/api_config.dart';
import '../../app_version.dart';
import '../../navigation/voice_guide.dart';
import '../../sound/sound_cues.dart';
import '../../theme.dart';
import '../../updates/app_updates.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/coordinator_kit.dart';
import '../../widgets/design.dart';
import '../../widgets/staff_account_section.dart';
import '../../widgets/staff_shell.dart';
import 'responder_feed.dart';
import 'responder_status.dart';
import '../../i18n/i18n.dart';
import '../../widgets/confirm_log_out.dart';

/// Profile (REPLIT (MAIN) 07 · RES-13): who you are and which unit, the
/// sounds and voice of a run, what you can do, and Affiliate registration
/// (the Admin console's affiliation form, in the browser). Language, theme
/// and password, which Figma leaves out, keep their Account section.
class ResponderProfileTab extends StatefulWidget {
  const ResponderProfileTab({super.key, required this.feed, this.voice});

  final ResponderFeed feed;
  final VoiceGuide? voice;

  @override
  State<ResponderProfileTab> createState() => _ResponderProfileTabState();
}

class _ResponderProfileTabState extends State<ResponderProfileTab> {
  final SoundCues _sound = SoundCues.instance;
  late final VoiceGuide _voice = widget.voice ?? VoiceGuide();
  bool? _alarmOn;

  Map<String, dynamic> get _me => widget.feed.me;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      await _voice.load();
      final on = await _sound.fireAlarmEnabled();
      if (mounted) setState(() => _alarmOn = on);
    } catch (_) {
      // The rows show the defaults.
    }
  }

  Future<void> _setAlarm(bool on) async {
    setState(() => _alarmOn = on);
    await _sound.setFireAlarmEnabled(on);
  }

  void _push(Widget screen) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => screen));

  /// RES-13 "Affiliate registration": the Admin console's public
  /// affiliation form, in the phone's browser.
  Future<void> _registerAffiliate() async {
    final url = Uri.parse(ApiConfig.affiliateRegisterUrl);
    var opened = false;
    try {
      opened = await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {
      // No browser to hand it to: say where it is instead.
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t('Could not open the page. Visit {url}.', {
              'url': '${url.host}${url.path}',
            }),
          ),
        ),
      );
    }
  }

  /// RES-14 — what a responder may do. The server enforces every line.
  /// Verifying without going stays: the server allows it (Figma's list
  /// leaves it out).
  Widget _capabilities() {
    final agency = widget.feed.agency;
    final fire = isFireCrew(agency);
    return CapabilitiesScreen(
      eyebrow: t('Responder — {agencyLabel}', {
        'agencyLabel': agencyLabel(agency),
      }),
      can: [
        (
          t('Go to an incident'),
          t('I am going — acknowledges it if it is still Reported'),
        ),
        (
          t('Verify an incident'),
          t('Without going, while it is still Reported'),
        ),
        (
          t('Switch routes while driving'),
          t('Tap the grey line — no confirmation'),
        ),
        (
          t('Mark arrived or declined'),
          fire
              ? t('Arrived needs the fire type; declined needs a short report')
              : t('Declined needs a short report'),
        ),
        (
          t('Share your position on a run'),
          t('Every 5 seconds, from going to fire out'),
        ),
        if (fire) ...[
          (
            t('Request water, equipment, backup or escalation'),
            t('After the fire type is set — your Admin gets it'),
          ),
          (
            t('Update a hydrant after use'),
            t('In 5% steps; it goes into the CIAR water record'),
          ),
        ],
      ],
      cannot: [
        (t('Reject an incident'), t('Coordinators only')),
        (t('Mark fire out'), t('The Captain on scene')),
        (
          t('File the post-incident report'),
          t('The Captain files for the whole team'),
        ),
        (
          t('Create accounts'),
          t('Your Coordinator creates Responder accounts'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final name =
        (_me['full_name'] as String?) ?? (_me['email'] as String?) ?? t('You');
    final agency = agencyLabel(widget.feed.agency);
    // Figma RES-13 spaces everything 10 px apart.
    const gap = SizedBox(height: 10);
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TabHeader(eyebrow: t('Account'), title: t('Profile')),
          Expanded(
            child: ScrollFade(
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  24,
                  8,
                  24,
                  MediaQuery.paddingOf(context).bottom + kScrollFadeEndPadding,
                ),
                children: [
                  ListRow(
                    leading: AgencyPlate(
                      agency: widget.feed.agency ?? '',
                      icon: AppIcons.person,
                      edge: true,
                    ),
                    title: name,
                    subtitle: t('Responder — {agency}, {unit}', {
                      'agency': agency,
                      'unit': widget.feed.unit,
                    }),
                  ),
                  gap,
                  SectionHeader(t('Settings')),
                  gap,
                  ListRow(
                    leading: const IconPlate(AppIcons.volumeUp),
                    title: t('Incident sounds'),
                    subtitle: t(
                      'A longer alert when an incident asks for your agency',
                    ),
                    trailing: Switch(
                      value: _alarmOn ?? true,
                      onChanged: _alarmOn == null ? null : _setAlarm,
                    ),
                    onTap: _alarmOn == null
                        ? null
                        : () => _setAlarm(!(_alarmOn ?? true)),
                  ),
                  gap,
                  ValueListenableBuilder<bool>(
                    valueListenable: _voice.enabled,
                    builder: (context, on, _) => ListRow(
                      // Figma RES-13 draws Voice directions with the route glyph.
                      leading: const IconPlate(AppIcons.route),
                      title: t('Voice directions'),
                      subtitle: t('Spoken turn-by-turn on runs'),
                      trailing: Switch(
                        value: on,
                        onChanged: (v) => _voice.setEnabled(v),
                      ),
                      onTap: () => _voice.setEnabled(!on),
                    ),
                  ),
                  gap,
                  ListRow(
                    leading: const IconPlate(AppIcons.explore),
                    title: t('Map rotation'),
                    subtitle: t('Heading-up while moving, compass when still'),
                    trailing: RowValue(t('Hybrid'), color: pal.onBackground),
                  ),
                  gap,
                  StaffAccountSection(
                    api: widget.feed.api,
                    me: _me,
                    rowGap: 10,
                  ),
                  gap,
                  SectionHeader(t('More')),
                  gap,
                  ListRow(
                    leading: const IconPlate(AppIcons.info),
                    title: t('What you can do'),
                    subtitle: t('Your actions as a Responder'),
                    chevron: true,
                    onTap: () => _push(_capabilities()),
                  ),
                  gap,
                  ListRow(
                    leading: const IconPlate(AppIcons.openInNew),
                    title: t('Affiliate registration'),
                    subtitle: t(
                      'Register a new organisation — opens in your browser',
                    ),
                    chevron: true,
                    onTap: _registerAffiliate,
                  ),
                  if (AppUpdates.supported) ...[
                    gap,
                    ListRow(
                      leading: const IconPlate(AppIcons.download),
                      title: t('Check for updates'),
                      subtitle: AppVersion.label.isEmpty
                          ? t('Get the newest version of RepLiT')
                          : t('Version {label} installed', {
                              'label': AppVersion.label,
                            }),
                      chevron: true,
                      onTap: () => showUpdateSheet(context),
                    ),
                  ],
                  gap,
                  // Figma's low-emphasis Text button, at the start.
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextLink(
                      t('Sign out'),
                      padding: 12,
                      onTap: () async {
                        final nav = Navigator.of(context);
                        if (!await confirmLogOut(context)) return;
                        await staffSignOut(nav, api: widget.feed.api);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
