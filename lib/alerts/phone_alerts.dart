import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../api/push_service.dart';
import '../phone_question.dart';

/// Why a fire would not ring on this phone (v2.0.17).
enum AlertTrouble {
  /// RepLiT's own switch is off: the server sends this phone nothing.
  off,

  /// The phone shows none of RepLiT's notifications, or none of those that
  /// tell this crew of a new incident.
  blocked,

  /// No alert can reach it: an iPhone's copy of RepLiT, or an Android without
  /// Google Play services.
  unreachable,

  /// "Do not disturb" is on, and RepLiT may not ring through it.
  doNotDisturb,

  /// The phone's sound is off, or that of this alert.
  silent,
}

/// Whether this phone would show an alert, and be heard (v2.0.17).
///
/// A crew's list said that incidents arrive with a sound, on a phone whose
/// owner had refused notifications too. It never rang, and nobody knew: not
/// the crew, not their Admin, and not the person who reported the fire, who
/// was told that a station had been alerted.
abstract final class PhoneAlerts {
  /// What is in the way; null when nothing is, or the phone does not say.
  static final ValueNotifier<AlertTrouble?> trouble = ValueNotifier(null);

  static const MethodChannel _device = MethodChannel('replit/device');

  /// The channel that tells this crew of a new incident (AlertChannels.kt).
  /// Android lets a person switch off a single one.
  static String _channel = channelOf(null);

  static String channelOf(String? agency) => switch (agency) {
    'police' => 'alert_police_v2',
    'medical' => 'alert_medical_v2',
    'barangay' => 'alert_barangay_v2',
    _ => 'alert_fire_v2',
  };

  /// Looks again: with every reading of a crew's list, and when RepLiT comes
  /// back to the front, perhaps from the phone's Settings. [agency] is the
  /// crew's.
  static Future<void> look({String? agency}) async {
    if (agency != null) _channel = channelOf(agency);
    final push = PushService.instance;
    if (!await push.isEnabled()) {
      trouble.value = AlertTrouble.off;
      return;
    }
    final (:shown, :quiet) = await _phone();
    unawaited(push.keepRegistered(shown: shown));
    trouble.value = shown == false
        ? AlertTrouble.blocked
        : push.unreachable
        ? AlertTrouble.unreachable
        : switch (quiet) {
            null => null,
            'dnd' => AlertTrouble.doNotDisturb,
            _ => AlertTrouble.silent,
          };
  }

  /// Whether the phone shows RepLiT's alerts at all; null when it does not
  /// say.
  static Future<bool?> shown() async => (await _phone()).shown;

  static String? _quiet;

  static Future<({bool? shown, String? quiet})> _phone() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return (shown: null, quiet: null);
    }
    try {
      final said = await _device.invokeMapMethod<String, Object?>('alerts', {
        'channel': _channel,
      });
      _quiet = said?['quiet'] as String?;
      return (shown: said?['shown'] as bool?, quiet: _quiet);
    } catch (_) {
      return (shown: null, quiet: null);
    }
  }

  /// Does what is needed for [trouble], as far as RepLiT can: its own switch,
  /// Android's question, or the page of the phone's Settings.
  static Future<void> fix() async {
    switch (trouble.value) {
      case AlertTrouble.off:
        await PushService.instance.turnOn();
      case AlertTrouble.blocked:
        await allow();
      case AlertTrouble.doNotDisturb || AlertTrouble.silent:
        await _openSettings(_quiet);
      case AlertTrouble.unreachable || null:
        return;
    }
    await look();
  }

  /// "Allow RepLiT to send you notifications?" Replaced in tests.
  static Future<void> Function() question = _phonesOwn;
  static Future<void> _phonesOwn() =>
      FirebaseMessaging.instance.requestPermission();

  /// Asks to show notifications. The phone's Settings open when there was no
  /// question to answer: after two times "no" Android asks nobody any more.
  static Future<void> allow() async {
    final took = Stopwatch()..start();
    try {
      await PhoneQuestion.ask(question);
    } catch (_) {
      // Then the Settings.
    }
    if (await shown() == true) return;
    if (took.elapsed < const Duration(milliseconds: 400)) {
      await _openSettings(null);
    }
  }

  static Future<void> _openSettings(String? what) async {
    try {
      await _device.invokeMethod<bool>('alertSettings', {
        'what': ?what,
        'channel': _channel,
      });
    } catch (_) {
      // A phone without that page.
    }
  }

  /// Nothing known, for tests.
  @visibleForTesting
  static void reset() {
    trouble.value = null;
    question = _phonesOwn;
    _quiet = null;
    _channel = channelOf(null);
  }
}
