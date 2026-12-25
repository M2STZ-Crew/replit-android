import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../location/home_city.dart';
import '../models/hotline.dart';
import '../theme.dart';
import '../widgets/app_nav_bar.dart';
import '../widgets/design.dart';
import '../i18n/i18n.dart';
import '../widgets/responsive_frame.dart';
import '../widgets/sheet_grip.dart' show FrozenHandleSheet;
import '../widgets/toast.dart';

/// "CIT-11 — Hotlines" from REPLIT (MAIN) — "Call for help".
///
/// Everything here is local. No session, no network, no loading state: the
/// screen has to work when the rest of the app cannot, which is the whole
/// reason it exists.
///
/// The numbers themselves are the team's verified [kHotlines] list; see there
/// for why the frame's extra numbers are not added. "My city" (v1.12.71) is
/// 911 and the person's own city's lines ([kCityHotlines]): the city they
/// chose, else the one their phone was last in ([HomeCity]).
class CallScreen extends StatefulWidget {
  const CallScreen({super.key, this.guest = false});

  /// Opened with no account behind it: from sign-in, or when the account
  /// would not load. A plain screen with Back, and nothing that leads from
  /// here to the parts of the app that need one.
  final bool guest;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  HotlineCategory _filter = HotlineCategory.all;

  /// "My city"'s city, once known.
  MetroCity? _city;

  /// The person picked [_city]: a city found later does not replace it.
  bool _chosen = false;

  bool get _cityView => _filter == HotlineCategory.city;

  List<Hotline> get _visible => switch (_filter) {
    HotlineCategory.all => kHotlines,
    HotlineCategory.city => [
      ...kHotlines.where((h) => h.featured),
      ...cityHotlines(_city),
    ],
    _ =>
      kHotlines
          .where((h) => h.category == _filter || h.featured)
          .toList(growable: false),
  };

  @override
  void initState() {
    super.initState();
    unawaited(_loadCity());
  }

  /// The city kept on the phone at once; then, unless the person chose one,
  /// the city the phone was last in, which may have changed.
  Future<void> _loadCity() async {
    final (kept, chosen) = await HomeCity.kept();
    if (!mounted) return;
    if (kept != null) setState(() => _city = kept);
    if (chosen) {
      _chosen = true;
      return;
    }
    final found = await HomeCity.find();
    if (!mounted || found == null || _chosen) return;
    setState(() => _city = found);
  }

  Future<void> _pickCity() async {
    final picked = await showAppSheet<MetroCity>(
      context: context,
      builder: (_) => _CitySheet(current: _city),
    );
    if (picked == null || !mounted) return;
    _chosen = true;
    setState(() => _city = picked);
    unawaited(HomeCity.choose(picked));
  }

  /// Under "My city"'s lines: where they come from, or why there are none.
  String? get _cityNote {
    if (!_cityView) return null;
    final city = _city;
    if (city == null) {
      return t('Choose your city to see its own lines. 911 works anywhere.');
    }
    if (cityHotlines(city).isEmpty) {
      return t('No verified lines for {city} yet. 911 works anywhere.', {
        'city': city.label,
      });
    }
    return t('From the city government website, checked December 2026.');
  }

  Future<void> _dial(Hotline hotline) async {
    // The dialler opens pre-filled and the user presses call — a mis-tap that
    // places a real emergency call is its own harm.
    final uri = Uri(scheme: 'tel', path: hotline.dialNumber);
    try {
      final ok = await launchUrl(uri);
      if (!ok && mounted) {
        _toast(
          t('Could not open the dialler for {number}.', {
            'number': hotline.displayNumber,
          }),
        );
      }
    } catch (_) {
      if (mounted) {
        _toast(
          t('Could not open the dialler for {number}.', {
            'number': hotline.displayNumber,
          }),
        );
      }
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).toast(message, ToastTone.error);
  }

  @override
  Widget build(BuildContext context) => FullBleed(child: _fullScreen(context));

  /// The screen, filling a tablet (v1.12.43: maps full, the rest
  /// centred).
  Widget _fullScreen(BuildContext context) {
    return Scaffold(
      backgroundColor: context.pal.background,
      bottomNavigationBar: widget.guest
          ? null
          : const AppNavBar(active: AppTab.hotlines),
      body: ReadingSafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 0),
              // Before signing in it is a page, not a tab.
              child: widget.guest
                  ? PageHeader(
                      eyebrow: t('Emergency hotlines'),
                      title: t('Call for help'),
                    )
                  : ScreenHeader(
                      eyebrow: t('Emergency hotlines'),
                      title: t('Call for help'),
                      showBack: false,
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 0),
              child: Text(
                t('Tap to dial. No data or sign-in needed.'),
                style: context.type.body.copyWith(color: context.pal.textSoft),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 10, 0, 0),
              child: FilterChips(
                options: [for (final c in HotlineCategory.values) t(c.label)],
                selected: t(_filter.label),
                onSelect: (label) => setState(() {
                  _filter = HotlineCategory.values.firstWhere(
                    (c) => t(c.label) == label,
                  );
                }),
              ),
            ),
            Padding(
              // "Change city" is a 44 px target: the row keeps the list
              // where the other filters put it.
              padding: _cityView
                  ? const EdgeInsets.fromLTRB(24, 0, 20, 14)
                  : const EdgeInsets.fromLTRB(24, 14, 24, 28),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Eyebrow(switch (_filter) {
                      HotlineCategory.all => t('All hotlines'),
                      HotlineCategory.city when _city != null => t(
                        '{category} lines',
                        {'category': _city!.label},
                      ),
                      _ => t('{category} lines', {
                        'category': t(_filter.label),
                      }),
                    }, color: context.pal.accent),
                  ),
                  const SizedBox(width: 12),
                  if (_cityView)
                    TextLink(
                      _city == null ? t('Choose city') : t('Change city'),
                      onTap: _pickCity,
                    )
                  else
                    Eyebrow(
                      t('{n} numbers', {'n': _visible.length}),
                      color: context.pal.muted,
                    ),
                ],
              ),
            ),
            Expanded(
              // The list fades at whichever edge has more past it (04 ·
              // Scroll fade), instead of a gradient that never moves.
              child: ScrollFade(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 48),
                  itemCount: _visible.length + (_cityNote == null ? 0 : 1),
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) => i < _visible.length
                      ? _HotlineRow(
                          hotline: _visible[i],
                          onTap: () => _dial(_visible[i]),
                        )
                      : Padding(
                          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                          child: Text(
                            _cityNote!,
                            style: context.type.bodySm.copyWith(
                              color: context.pal.textSoft,
                            ),
                          ),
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

class _HotlineRow extends StatelessWidget {
  const _HotlineRow({required this.hotline, required this.onTap});

  final Hotline hotline;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // List item with an Agency plate (Icon plate · Accent for 911): a solid
    // card, the plate in the agency's deep tone with a white glyph — the
    // 900 shades on dark, the tile tones on light — and the number large
    // on the right. 911 alone gets the selected edge, so the one number
    // that always works is the one the eye finds first.
    final pal = context.pal;
    final tint = hotline.tint(pal);
    final plate = pal.isLight ? tint : pal.wellFor(tint);
    final summary = hotline.featured
        ? '${t(hotline.summary)} · ${t('Toll-free nationwide')}'
        : t(hotline.summary);

    return Semantics(
      button: true,
      label: t('{name}, {number}. Tap to dial.', {
        'name': t(hotline.name),
        'number': hotline.displayNumber,
      }),
      excludeSemantics: true,
      child: Panel(
        radius: AppRadius.card,
        onTap: onTap,
        color: pal.surface,
        border: hotline.featured ? pal.selectedEdge : pal.line,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: plate,
                  borderRadius: BorderRadius.circular(8),
                  border: hotline.featured
                      ? Border.all(color: AppColors.gradientStart)
                      : null,
                ),
                alignment: Alignment.center,
                child: Icon(hotline.icon, size: 20, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Row title large wraps to two lines; the subtitle
                    // wraps freely (04 · List item).
                    Text(
                      t(hotline.name),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.type.listTitle,
                    ),
                    const SizedBox(height: 2),
                    Text(summary, style: context.type.bodySm),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // Capped and scaled down rather than allowed to push the row
              // wide: a landline like "(02) 8426-0219" at a 1.5x system font
              // scale is half the width of the phone on its own.
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 132),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    hotline.displayNumber,
                    maxLines: 1,
                    style: context.type.numeralSm,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The cities of Metro Manila, for "My city": each with how many of its own
/// lines RepLiT has, so a city without any says so before it is picked.
class _CitySheet extends StatelessWidget {
  const _CitySheet({required this.current});

  final MetroCity? current;

  @override
  Widget build(BuildContext context) {
    return FrozenHandleSheet(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
      children: [
        Text(t('YOUR CITY'), style: context.type.title),
        const SizedBox(height: 8),
        Text(
          t('My city shows its own rescue, fire and police lines.'),
          style: context.type.bodySm.copyWith(color: context.pal.textSoft),
        ),
        const SizedBox(height: 16),
        for (final city in MetroCity.values) ...[
          SettingOption(
            title: city.label,
            meta: switch (cityHotlines(city).length) {
              0 => t('No verified lines yet'),
              1 => t('1 line'),
              final n => t('{n} lines', {'n': n}),
            },
            selected: city == current,
            onTap: () => Navigator.of(context).pop(city),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}
