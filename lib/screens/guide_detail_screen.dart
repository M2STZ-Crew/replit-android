import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/guide_article.dart';
import '../models/hotline.dart';
import '../theme.dart';
import '../widgets/design.dart';
import '../widgets/app_icons.dart';
import '../i18n/i18n.dart';
import '../widgets/toast.dart';

/// "14 Guide detail" from the REPLIT-OVERHAUL Figma: one guide, as numbered
/// steps, with the right hotline one tap away at the foot.
///
/// Deliberately plain — large type, generous spacing, nothing to load. Someone
/// reading this is following steps one-handed while help is on the way.
///
/// The frame flattens a guide into steps; these guides have sections, so the
/// section names stay as small labels over their steps and the numbering runs
/// on across them. The call button uses the team's verified BFP line for fire
/// guides and 911 otherwise — not the frame's "BFP · 160".
class GuideDetailScreen extends StatelessWidget {
  const GuideDetailScreen({super.key, required this.article});

  final GuideArticle article;

  Hotline get _hotline {
    final fire = article.category == kCatFire;
    return kHotlines.firstWhere(
      (h) => fire ? h.category == HotlineCategory.fire : h.featured,
      orElse: () => kHotlines.firstWhere((h) => h.featured),
    );
  }

  String get _kicker =>
      '${article.category == kCatFire ? t('Fire') : t('Health')} · '
      '${t('{n} min', {'n': article.readMins})}';

  Future<void> _call(BuildContext context) async {
    final h = _hotline;
    try {
      final ok = await launchUrl(Uri(scheme: 'tel', path: h.dialNumber));
      if (!ok && context.mounted) _cannotDial(context, h);
    } catch (_) {
      if (context.mounted) _cannotDial(context, h);
    }
  }

  void _cannotDial(BuildContext context, Hotline h) {
    ScaffoldMessenger.of(context).toast(
      t('Could not open the dialler for {number}.', {
        'number': h.displayNumber,
      }),
      ToastTone.error,
    );
  }

  @override
  Widget build(BuildContext context) {
    final hotline = _hotline;
    var n = 0;
    return Scaffold(
      backgroundColor: context.pal.background,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              // The steps scroll under a fade (04 · Scroll fade); the call
              // stays put below them.
              child: ScrollFade(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
                  children: [
                    Row(
                      children: [
                        const BackWell(),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Eyebrow(_kicker, color: context.pal.accent),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    // Figma CIT-13: the intro sits right under the title, in
                    // text/secondary.
                    Text(
                      t(article.title).toUpperCase(),
                      style: context.type.heading1,
                    ),
                    Text(
                      t(article.intro),
                      style: context.type.body.copyWith(
                        color: context.pal.textSoft,
                      ),
                    ),
                    const SizedBox(height: 20),
                    for (final (i, section) in article.sections.indexed) ...[
                      if (i > 0) const SizedBox(height: 18),
                      Eyebrow(t(section.heading), color: context.pal.muted),
                      const SizedBox(height: 10),
                      for (final (j, point) in section.points.indexed) ...[
                        if (j > 0) const SizedBox(height: 10),
                        _Step(number: ++n, text: t(point)),
                      ],
                    ],
                    const SizedBox(height: 20),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(AppIcons.info, size: 14, color: context.pal.muted),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            t(
                              'General guidance, not medical advice. If '
                              'someone is in danger, send an SOS or call 911 '
                              'first.',
                            ),
                            style: context.type.caption,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            // Figma CIT-13, Footer · pinned: a Large secondary button on the
            // ground, always in reach while following the steps.
            ColoredBox(
              color: context.pal.background,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: AppButton.secondary(
                    hotline.featured
                        ? t('Call {number}', {'number': hotline.displayNumber})
                        : t('Call BFP · {number}', {
                            // The number stays on one line.
                            'number': hotline.displayNumber.replaceAll(
                              ' ',
                              '\u00a0',
                            ),
                          }),
                    icon: AppIcons.call,
                    run: true,
                    onPressed: () => _call(context),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One numbered step card.
class _Step extends StatelessWidget {
  const _Step({required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Panel(
      radius: AppRadius.card,
      color: context.pal.surface,
      // 18 / 16 inside the card's 1 px edge (Figma Step).
      padding: const EdgeInsets.symmetric(horizontal: 19, vertical: 17),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              // Figma CIT-13: the step number on the coral's solid plate.
              color: context.pal.accentPlate,
              borderRadius: BorderRadius.circular(AppRadius.chip),
            ),
            alignment: Alignment.center,
            child: Text(
              '$number',
              style: context.type.action.copyWith(
                color: context.pal.onAccentPlate,
                letterSpacing: 0,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: context.type.bodySm.copyWith(color: context.pal.textSoft),
            ),
          ),
        ],
      ),
    );
  }
}
