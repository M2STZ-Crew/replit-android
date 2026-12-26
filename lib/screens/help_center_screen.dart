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
    'What do the colors on the map mean?',
    'Turn on Risk zones to see the fire risk: red is high, orange is medium, '
        'yellow is low. RepLiT estimates it from how crowded a barangay is '
        'and how far the nearest fire station is. Fire can start anywhere.',
  ),
  _Faq(
    'Why do you need my camera and location?',
    'They show responders the fire is real and where it is. Your photos are '
        'stored privately.',
  ),
];

/// Help center: questions people ask, and a reminder of what to do in a real
/// emergency.
class HelpCenterScreen extends StatelessWidget {
  const HelpCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.pal.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PageHeader(title: t('Help center')),
              const SizedBox(height: 20),
              Semantics(
                header: true,
                child: Eyebrow(t('Frequently asked'), color: context.pal.muted),
              ),
              const SizedBox(height: 10),
              for (final faq in _faqs) ...[
                _FaqTile(faq),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 16),
              _emergencyCard(context),
            ],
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
            style: context.type.bodySm.copyWith(color: context.pal.textSoft),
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

/// A question that opens on its answer: the app's row, its arrow turning as
/// it opens.
class _FaqTile extends StatefulWidget {
  const _FaqTile(this.faq);

  final _Faq faq;

  @override
  State<_FaqTile> createState() => _FaqTileState();
}

class _FaqTileState extends State<_FaqTile> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Panel(
      radius: AppRadius.card,
      padding: EdgeInsets.zero,
      color: pal.surface,
      // A transparent Material of its own, so the tile's ink is drawn on the
      // panel and not hidden behind it.
      child: Material(
        type: MaterialType.transparency,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            onExpansionChanged: (open) => setState(() => _open = open),
            // A ListRow's 14, inside the 1 px edge.
            tilePadding: const EdgeInsets.symmetric(horizontal: 15),
            childrenPadding: const EdgeInsets.fromLTRB(15, 0, 15, 15),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            title: Text(t(widget.faq.question), style: context.type.listTitle),
            trailing: AnimatedRotation(
              turns: _open ? 0.5 : 0,
              duration: Motion.of(context).state,
              child: AppIcon(
                AppIcons.keyboardArrowDown,
                size: 20,
                color: pal.onBackground,
              ),
            ),
            children: [
              Text(
                t(widget.faq.answer),
                style: context.type.bodySm.copyWith(color: pal.textSoft),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
