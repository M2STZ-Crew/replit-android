import 'package:flutter/material.dart';

import '../models/guide_article.dart';
import '../theme.dart';
import '../widgets/app_nav_bar.dart';
import '../widgets/design.dart';
import 'guide_detail_screen.dart';
import '../widgets/app_icons.dart';
import '../i18n/i18n.dart';
import '../widgets/responsive_frame.dart';

/// "13 Guides" from the REPLIT-OVERHAUL Figma — "Safety guides".
///
/// The design's argument for this screen is that the guide you need is
/// already open when you arrive: nobody browses a list while their kitchen is
/// alight. So the top card is the "Start here" guide — the one for while it
/// is happening — with its first steps on screen, and every other guide is a
/// plain list beneath it. The overhaul drops v2's search and category chips;
/// with this many guides one list is quicker than either.
///
/// The frame's list names guides this knowledge base does not have (CPR,
/// choking, earthquake…). They are not written here from a mock-up: safety
/// and first-aid steps need someone to vouch for them first.
class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  void _open(BuildContext context, GuideArticle article) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => GuideDetailScreen(article: article)),
    );
  }

  @override
  Widget build(BuildContext context) => FullBleed(child: _fullScreen(context));

  /// The screen, filling a tablet (v1.12.43: maps full, the rest
  /// centred).
  Widget _fullScreen(BuildContext context) {
    final featured = kGuideArticles.firstWhere(
      (g) => g.startHere,
      orElse: () => kGuideArticles.first,
    );
    final rest = kGuideArticles.where((g) => g != featured).toList();

    return Scaffold(
      backgroundColor: context.pal.background,
      bottomNavigationBar: const AppNavBar(active: AppTab.guides),
      body: ReadingSafeArea(
        bottom: false,
        // The list fades at whichever edge has more past it (04 · Scroll
        // fade), instead of a gradient that never moves.
        child: ScrollFade(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 26, 24, 48),
            children: [
              // Figma CIT-12: the header on its own, like Hotlines — no
              // avatar (Profile is its own tab), the eyebrow in text/muted.
              ScreenHeader(
                eyebrow: t('Knowledge base'),
                eyebrowColor: context.pal.muted,
                title: t('Safety guides'),
                showBack: false,
              ),
              const SizedBox(height: 26),
              Text(
                t('Short steps to follow while help is on the way.'),
                style: context.type.body.copyWith(color: context.pal.textSoft),
              ),
              const SizedBox(height: 31),
              _FeaturedGuide(
                article: featured,
                onTap: () => _open(context, featured),
              ),
              const SizedBox(height: 49),
              Row(
                children: [
                  Expanded(
                    child: Eyebrow(t('All guides'), color: context.pal.accent),
                  ),
                  Eyebrow(
                    t('{n} lessons', {'n': kGuideArticles.length}),
                    color: context.pal.muted,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              for (final g in rest) ...[
                _GuideRow(article: g, onTap: () => _open(context, g)),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "Start here · 2 min read": the guide open before it is opened (Figma
/// CIT-12, Featured guide) — the incident wash under a coral edge.
class _FeaturedGuide extends StatelessWidget {
  const _FeaturedGuide({required this.article, required this.onTap});

  final GuideArticle article;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final steps = article.firstSteps;
    return Semantics(
      button: true,
      label: t('Start here: {title}. Open the full guide.', {
        'title': t(article.title),
      }),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(17, 17, 17, 19),
        color: pal.incidentTint,
        border: pal.selectedEdge,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: pal.accentPlate,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    AppIcons.description,
                    size: 18,
                    color: pal.isLight ? Colors.white : pal.onBackground,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Eyebrow(
                        t('START HERE · {n} MIN READ', {'n': article.readMins}),
                        color: pal.accent,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        t(article.title).toUpperCase(),
                        style: context.type.headline,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            for (final (i, step) in steps.indexed) ...[
              if (i > 0) const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 13,
                    child: Text(
                      '${i + 1}',
                      style: context.type.labelSm.copyWith(color: pal.accent),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      t(step),
                      style: context.type.detail.copyWith(color: pal.textSoft),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One guide in "All guides" (Figma List item, Value trailing): the title,
/// and how long it takes to read. The whole row opens it.
class _GuideRow extends StatelessWidget {
  const _GuideRow({required this.article, required this.onTap});

  final GuideArticle article;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: t('{title}, {n} minute read', {
        'title': t(article.title),
        'n': article.readMins,
      }),
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Panel(
          radius: AppRadius.card,
          color: context.pal.surface,
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
          onTap: onTap,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  t(article.title),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.listTitle,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                t('{n} min', {'n': article.readMins}),
                style: context.type.rowValue,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
