import 'package:flutter/foundation.dart';
import 'package:in_app_update/in_app_update.dart';

import '../store_build.dart';
import 'app_updates.dart';

/// Updates for Google Play's copy, which Play installs (v1.12.44).
///
/// Since v1.12.67 it asks Google Play whether a newer version is ready for
/// this phone (Play's in-app updates), and only then says "There's a new
/// update!"; UPDATE opens Play's own update screen (14 Dec 2026: "if the
/// update occur, it will direct the user in the google play if they press
/// the update button"). A version Google is still reviewing is not offered,
/// because Play offers nothing until it is out.
///
/// Play answers only for a copy it installed: a test install, or a phone
/// without the Play Store, gets [UpdateCheckFailed], and RepLiT's Play page
/// instead of the update screen.
abstract final class PlayUpdates {
  @visibleForTesting
  static Future<UpdateCheck> Function()? checkOverride;

  @visibleForTesting
  static Future<bool> Function()? updateOverride;

  /// Whether Play has a newer version for this phone. Never throws.
  static Future<UpdateCheck> check() async {
    final stand = checkOverride;
    if (stand != null) return stand();
    try {
      final info = await InAppUpdate.checkForUpdate();
      return switch (info.updateAvailability) {
        UpdateAvailability.updateAvailable ||
        UpdateAvailability.developerTriggeredUpdateInProgress =>
          UpdateAvailable(
            AvailableRelease.fromPlay(info.availableVersionCode ?? 0),
          ),
        UpdateAvailability.updateNotAvailable => const UpToDate(),
        UpdateAvailability.unknown => const UpdateCheckFailed('PLAY'),
      };
    } catch (_) {
      return const UpdateCheckFailed('PLAY');
    }
  }

  /// Play's update screen, which downloads and installs the new version and
  /// opens RepLiT again. When Play cannot show it, RepLiT's Play page opens
  /// instead, and this is false. Never throws.
  static Future<bool> update() async {
    final stand = updateOverride;
    if (stand != null) return stand();
    try {
      final info = await InAppUpdate.checkForUpdate();
      final ready =
          info.updateAvailability == UpdateAvailability.updateAvailable ||
          info.updateAvailability ==
              UpdateAvailability.developerTriggeredUpdateInProgress;
      if (ready && info.immediateUpdateAllowed) {
        final result = await InAppUpdate.performImmediateUpdate();
        // Updated, or the person closed Play's screen: either way, done.
        if (result != AppUpdateResult.inAppUpdateFailed) return true;
      }
    } catch (_) {
      // Not installed from Play: its page below.
    }
    try {
      await StoreBuild.openPlayListing();
    } catch (_) {
      // Nothing can open a link on this phone.
    }
    return false;
  }
}
