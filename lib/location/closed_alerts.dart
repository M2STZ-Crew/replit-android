import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../i18n/i18n.dart';
import '../widgets/motion.dart';
import 'location_beacon.dart';

/// Fire alerts with the app closed (back in v1.12.67; 14 Dec 2026: "the
/// corroboration is the main feature of replit").
///
/// "Do you see it too?" goes to the residents within 100 m of a new report,
/// found by the location each phone last sent (LocationBeacon). With RepLiT
/// closed, Android gives it that location only when it is allowed "All the
/// time". Google Play lets a safety app ask for that for its core feature,
/// and RepLiT keeps Play's conditions:
///
/// - the notice ([ask]) comes before Android's question, and Android asks
///   only after "Allow" on it;
/// - it shows in the app's normal use, not only in a settings screen: once
///   on the map, after location is allowed while in use ([offerOnce]), and
///   from Profile whenever the resident wants it;
/// - it says, in the words Play asks for, that RepLiT collects location data
///   even when the app is closed or not in use, and what for.
abstract final class ClosedAlerts {
  /// The map offered the notice once; never again on its own after that.
  static const String offeredKey = 'closed_alerts_offered_v1';

  /// Only Android: iPhones are sideloaded test builds, with the open-app
  /// reports only.
  static bool get available =>
      availableOverride ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  @visibleForTesting
  static bool? availableOverride;

  /// For tests: the permission as Android would answer.
  @visibleForTesting
  static Future<LocationPermission> Function()? checkOverride;
  @visibleForTesting
  static Future<LocationPermission> Function()? requestOverride;

  /// For tests: what [ask] does after Android answers, in place of
  /// scheduling the closed-app reports.
  @visibleForTesting
  static Future<void> Function()? syncOverride;

  static Future<LocationPermission> _check() =>
      (checkOverride ?? Geolocator.checkPermission)();
  static Future<LocationPermission> _request() =>
      (requestOverride ?? Geolocator.requestPermission)();

  /// Whether location is allowed "All the time".
  static Future<bool> isOn() async {
    if (!available) return false;
    try {
      return await _check() == LocationPermission.always;
    } catch (_) {
      return false;
    }
  }

  /// The notice, then Android's question when the resident taps Allow.
  /// True when location ends up allowed "All the time".
  static Future<bool> ask(BuildContext context) async {
    if (!available) return false;
    final go = await showAppDialog<bool>(
      context: context,
      builder: (context) => const ClosedAlertsNotice(),
    );
    if (go != true) return false;
    try {
      var perm = await _check();
      // While in use first; Android asks for "All the time" only after it
      // (from Android 11, on a page in Settings).
      if (perm == LocationPermission.denied) perm = await _request();
      if (perm == LocationPermission.whileInUse) perm = await _request();
      if (perm == LocationPermission.deniedForever) {
        await Geolocator.openAppSettings();
      }
    } catch (_) {
      // Where it stands is read again below.
    }
    final on = await isOn();
    final sync = syncOverride;
    await (sync != null ? sync() : LocationBeacon.syncClosed(alertsOn: true));
    return on;
  }

  /// Once on the map: the notice, when location is allowed while in use but
  /// not "All the time", and the map has not offered it before. "Not now"
  /// is an answer too: after it, Profile is where to turn it on.
  static Future<void> offerOnce(BuildContext context) async {
    // The map looks for the location more than once as it opens: one notice.
    if (!available || _offering) return;
    _offering = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(offeredKey) ?? false) return;
      if (await _check() != LocationPermission.whileInUse) return;
      if (!context.mounted) return;
      // Not over another screen or a sheet: the map is what is in front.
      if (ModalRoute.of(context)?.isCurrent == false) return;
      await prefs.setBool(offeredKey, true);
      if (!context.mounted) return;
      await ask(context);
    } catch (_) {
      // The Profile row still offers it.
    } finally {
      _offering = false;
    }
  }

  static bool _offering = false;
}

/// What RepLiT says before Android asks for location "All the time".
class ClosedAlertsNotice extends StatelessWidget {
  const ClosedAlertsNotice({super.key});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const ValueKey('closed-alerts-notice'),
      title: Text(t('Fire alerts with the app closed')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Google Play's own wording for this notice.
            Text(
              t(
                'RepLiT collects location data to enable fire alerts near '
                'you and "Do you see it too?" checks, even when the app is '
                'closed or not in use.',
              ),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Text(
              t(
                'When someone reports a fire within 100 m of you, RepLiT asks '
                'if you see it too, so responders know the fire is real. Your '
                'phone sends its location to RepLiT about every 15 minutes '
                'while you are signed in with alerts on. It is used only for '
                'these alerts, never for ads.',
              ),
            ),
            const SizedBox(height: 12),
            Text(t('On the next screen, choose "Allow all the time".')),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(t('Not now')),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(t('Allow')),
        ),
      ],
    );
  }
}
