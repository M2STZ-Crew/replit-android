import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'report_job.dart';

/// Ends this phone's alerts when the server cannot be told (v2.0.18).
///
/// Somebody who logged out without internet went on getting the alerts of the
/// account they had left, and a crew's phone went on counting as alerted. So
/// the phone gives up its address for alerts, as soon as it is connected and
/// with RepLiT closed too: what the server sends there leads nowhere then, and
/// the server notices.
///
/// Only for who logs out, or switches the alerts off. A sign-in that ended by
/// itself keeps them: a crew has to hear the alarm.
abstract final class AlertsEnd {
  static const String task = 'replit-alerts-end';
  static const String _key = 'alerts_end';

  /// How long Android has to take the job, or to drop it. Without this, one
  /// that never answers would keep the next account from being registered.
  static const Duration _patience = Duration(seconds: 5);

  /// Gives up the address. Replaceable in tests.
  @visibleForTesting
  static Future<void> Function() giveUp = googles;

  @visibleForTesting
  static Future<void> googles() async {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp();
    await FirebaseMessaging.instance.deleteToken();
  }

  /// At once if there is internet, else when there is.
  static Future<void> soon() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, true);
      if (ReportJob.works) {
        await ReportJob.scheduler.schedule(task).timeout(_patience);
      }
    } catch (_) {
      // No WorkManager: the next account on this phone takes it over.
    }
  }

  /// Somebody is signed in here, and wants alerts.
  static Future<void> cancel() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!prefs.containsKey(_key)) return;
      await prefs.remove(_key);
      if (ReportJob.works) {
        await ReportJob.scheduler.cancel(task).timeout(_patience);
      }
    } catch (_) {
      // [run] looks whether it is still wanted.
    }
  }

  /// The job. False: Android tries again, a little later each time.
  static Future<bool> run() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    if (prefs.getBool(_key) != true) return true;
    try {
      await giveUp().timeout(const Duration(seconds: 30));
    } catch (_) {
      return false;
    }
    await prefs.remove(_key);
    return true;
  }
}
