import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api/api_config.dart';

/// Which copy of RepLiT this is (v1.12.44): Google Play's, or another.
///
/// Google Play's copy is built with `--dart-define=PLAY_STORE=true`
/// (.github/workflows/android-release.yml), so a copy knows by itself what it
/// is, without internet. It registers with the server as "1.12.44 play", and
/// Developer options warn rather than lock it (Google's test phones have them
/// on).
///
/// Any other Android copy is the file of the old download page (12 November
/// 2026 to 2 January 2027), or came from somebody's laptop. Nothing updates
/// those since v2.0.18: [outdated].
abstract final class StoreBuild {
  static const bool _play = bool.fromEnvironment('PLAY_STORE');

  /// For tests: which copy to be, whatever the build.
  @visibleForTesting
  static bool? playOverride;

  /// Whether this is the Google Play copy.
  static bool get play => playOverride ?? _play;

  /// Whether this copy has to say that it is outdated and that Google Play has
  /// the new one (v2.0.18; 2 January 2027: "can you detect if the app is still in
  /// apk?"): any Android copy but Google Play's. A developer's own run (debug)
  /// is not told.
  static bool get outdated =>
      outdatedOverride ??
      (!play &&
          !kDebugMode &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android);

  @visibleForTesting
  static bool? outdatedOverride;

  static const String packageId = 'com.m2stz.replit';

  static final Uri playListing = Uri.parse(
    'https://play.google.com/store/apps/details?id=$packageId',
  );
  static final Uri _market = Uri.parse('market://details?id=$packageId');

  /// RepLiT's page in the Play Store app, or on the web without it. False
  /// when neither opened.
  static Future<bool> openPlayListing() async {
    try {
      if (await launchUrl(_market, mode: LaunchMode.externalApplication)) {
        return true;
      }
    } catch (_) {
      // No Play Store on this phone: the web page instead.
    }
    return launchUrl(playListing, mode: LaunchMode.externalApplication);
  }

  /// The version the server is told ("1.12.44", or "1.12.44 play"), or null
  /// when it is not known yet.
  static String? deviceVersion(String version) {
    if (version.isEmpty) return null;
    return play ? '$version play' : version;
  }
}

/// RepLiT's public pages (Google Play): the privacy policy, and deleting or
/// restoring an account without the app. On the residents' site since
/// v1.12.45, not the Admin console's address.
abstract final class PolicyLinks {
  static Uri get privacy => Uri.parse('${ApiConfig.publicSiteUrl}/privacy');

  /// The Terms (v1.12.63).
  static Uri get terms => Uri.parse('${ApiConfig.publicSiteUrl}/terms');

  static Uri get deleteAccount =>
      Uri.parse('${ApiConfig.publicSiteUrl}/delete-account');

  /// Open the Terms in the browser.
  static Future<void> openTerms() async {
    try {
      await launchUrl(terms, mode: LaunchMode.externalApplication);
    } catch (_) {
      // No browser: nothing else to open it in.
    }
  }

  /// Open the privacy policy in the browser.
  static Future<void> openPrivacy() async {
    try {
      await launchUrl(privacy, mode: LaunchMode.externalApplication);
    } catch (_) {
      // No browser: nothing else to open it in.
    }
  }
}
