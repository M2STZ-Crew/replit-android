import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../i18n/i18n.dart';
import '../store_build.dart';
import 'app_icons.dart';
import 'coordinator_kit.dart';
import 'design.dart';
import 'toast.dart';

/// Reviews on Google Play (v2.0.4; 25 Dec 2026: "user reviews and it leads
/// them to google play store review of the app"), from three places: a row in
/// every Profile, and a sheet when a citizen's report has ended and when a
/// crew is done with a fire that is out.
///
/// It opens RepLiT's Play page, which is what Google asks of a button; its
/// in-app review has a quota and may show nothing. By Google's rules nobody
/// is asked first whether they like the app, everyone is asked alike however
/// their report ended, and nothing is offered for a review.
///
/// Only Google Play's copy has it. The sheet rests [rest] after it was shown,
/// and never comes back once the Play page was opened.
abstract final class RateRepLiT {
  static const Duration rest = Duration(days: 90);

  static const String _openedKey = 'rate.opened';
  static const String _askedKey = 'rate.asked_at';

  /// For tests: stands in for opening the Play page.
  @visibleForTesting
  static Future<bool> Function()? openOverride;

  static bool get available => StoreBuild.play;

  /// RepLiT's page on Google Play, where it is rated.
  static Future<void> open(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    var opened = false;
    try {
      opened = await (openOverride ?? StoreBuild.openPlayListing)();
    } catch (_) {
      // Neither the Play Store nor a browser on this phone.
    }
    if (opened) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_openedKey, true);
    } else if (messenger != null && messenger.mounted) {
      messenger.toast(
        t('Couldn\'t reach Google Play. Try again in a little while.'),
        ToastTone.error,
      );
    }
  }

  /// The sheet, unless it is resting. For the end of a report or a fire, when
  /// nothing else waits: callers check that.
  static Future<void> ask(BuildContext context) async {
    if (!available) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_openedKey) ?? false) return;
    final now = DateTime.now();
    final asked = DateTime.tryParse(prefs.getString(_askedKey) ?? '');
    if (asked != null && now.difference(asked).abs() < rest) return;
    if (!context.mounted) return;
    await prefs.setString(_askedKey, now.toIso8601String());
    if (!context.mounted) return;
    final yes = await showFrameSheet<bool>(
      context,
      builder: (context) => SheetFrame(
        children: [
          SheetTitles(
            eyebrow: t('Google Play'),
            title: t('Rate RepLiT'),
            body: t('Your review helps others find it.'),
          ),
          const SizedBox(height: 20),
          AppButton(
            t('Open Google Play'),
            run: true,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 12),
          AppButton.secondary(
            t('Not now'),
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
    if (yes == true && context.mounted) await open(context);
  }
}

/// "Rate RepLiT" in every Profile.
class RateRow extends StatelessWidget {
  const RateRow({super.key});

  @override
  Widget build(BuildContext context) => ListRow(
    leading: const IconPlate(AppIcons.star),
    title: t('Rate RepLiT'),
    subtitle: t('Opens Google Play'),
    chevron: true,
    onTap: () => RateRepLiT.open(context),
  );
}
