import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/design.dart';
import 'call_screen.dart';
import '../widgets/app_icons.dart';
import '../i18n/i18n.dart';

class _Faq {
  const _Faq(this.question, this.answer);
  final String question;
  final String answer;
}

const List<_Faq> _faqs = [
  _Faq(
    'How do I report an emergency?',
    'Hold the SOS button for 2 seconds, take a photo, choose the help you '
        'need, then tap SEND REPORT.',
  ),
  _Faq(
    'What happens after I report?',
    'Responders check it and go. Tap TRACK IT LIVE to follow them.',
  ),
  _Faq(
    'Can I add more responders later?',
    "Yes. On the live tracking screen, choose them under 'Need more help?' "
        "and tap ADD MORE HELP.",
  ),
  _Faq(
    'What is my Trust Level?',
    'How far responders can trust your reports. Raise it in Profile: email '
        '(+10%), phone (+40%) and National ID (+50%).',
  ),
  _Faq(
    "What are the 'fire near you' alerts?",
    'When someone reports a fire within 100 m of you, RepLiT asks if you see '
        'it too. Turn these alerts on or off in Profile.',
  ),
  _Faq(
    'How do I find a safe area?',
    'Tap a shelter on the map for directions to it.',
  ),
  _Faq(
    'Why do you need my camera and location?',
    'They show responders the fire is real and where it is. Your photos are '
        'stored privately.',
  ),
];

/// Help Center — a static FAQ for citizens plus an emergency reminder.
class HelpCenterScreen extends StatelessWidget {
  const HelpCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.pal.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _topBar(context),
              const SizedBox(height: 20),
              Text(
                t('Frequently asked'),
                style: TextStyle(
                  color: context.pal.muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 12),
              ..._faqs.map((faq) => _faqTile(context, faq)),
              const SizedBox(height: 20),
              _emergencyCard(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topBar(BuildContext context) {
    return Row(
      children: [
        const BackWell(),
        const SizedBox(width: 16),
        // The title takes what the back button leaves and wraps there: at
        // large text, or in Tagalog, it ran off the screen.
        Expanded(
          child: Text(
            t('Help Center').toUpperCase(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.type.screenTitle,
          ),
        ),
      ],
    );
  }

  Widget _faqTile(BuildContext context, _Faq faq) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        padding: EdgeInsets.zero,
        color: context.pal.glassDim,
        // A transparent Material of its own, so the tile's ink is drawn on
        // the panel and not hidden behind it.
        child: Material(
          type: MaterialType.transparency,
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              iconColor: context.pal.accentInk,
              collapsedIconColor: context.pal.muted,
              tilePadding: const EdgeInsets.symmetric(horizontal: 18),
              childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
              title: Text(
                t(faq.question),
                style: TextStyle(
                  fontSize: 13,
                  height: 18 / 13,
                  fontWeight: FontWeight.w700,
                  color: context.pal.onBackground,
                ),
              ),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    t(faq.answer),
                    style: context.type.meta.copyWith(
                      fontSize: 12,
                      height: 18 / 12,
                      color: context.pal.textSoft,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _emergencyCard(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.all(20),
      color: context.pal.accent.withValues(alpha: 0.09),
      border: context.pal.accent.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Eyebrow(t('In a real emergency'), color: context.pal.accent),
          const SizedBox(height: 10),
          Text(
            t(
              'Hold the SOS button, or dial a hotline directly. Do not wait if '
              'lives are at risk.',
            ),
            style: context.type.meta.copyWith(
              fontSize: 13,
              height: 19 / 13,
              color: context.pal.textSoft,
            ),
          ),
          const SizedBox(height: 16),
          AppButton(
            t('View emergency hotlines'),
            height: 48,
            icon: AppIcons.call,
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const CallScreen())),
          ),
        ],
      ),
    );
  }
}
