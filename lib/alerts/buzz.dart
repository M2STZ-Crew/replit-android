import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// How an alert vibrates, so that a crew can tell what it is about with the
/// phone in a pocket (v2.0.9; 25 Dec 2026, answered: "Own rhythm per alert").
///
/// In milliseconds: off, on, off, on … With the app closed the notification
/// channel vibrates (MainActivity.kt); its patterns are these.
enum Rhythm {
  /// Three long ones: a new fire, and all other news, as since v1.12.35.
  alert([0, 600, 250, 600, 250, 600]),

  /// Short, short, long: someone at a fire asks for help. A fire code for
  /// water, more units or a casualty, or a request to BFP for a higher alarm.
  help([0, 120, 90, 120, 90, 480]),

  /// Four quick ones: BFP raised the alarm.
  raised([0, 260, 110, 260, 110, 260, 110, 260]);

  const Rhythm(this.pattern);

  final List<int> pattern;

  /// The rhythm that goes with a recording (SoundCues).
  static Rhythm of(String? sound) => switch (sound) {
    'alarm_request_en' ||
    'alarm_request_tl' ||
    'fire_code_en' ||
    'fire_code_tl' => help,
    'alarm_raised_en' || 'alarm_raised_tl' => raised,
    _ => alert,
  };

  /// How often an iPhone vibrates for it: iOS gives apps no patterns, so
  /// there they count.
  int get times => index + 2;
}

/// Every alert vibrates, on Android and on iPhones (12 November 2026:
/// "vibration when notifying, both Android and iOS (every stage and every
/// notif)").
///
/// With the app closed the notification channel does it (MainActivity.kt;
/// since v1.12.35 every channel vibrates). With the app open this does: on
/// Android, the phone's own vibrator through MainActivity ("vibrate", the
/// alert's [Rhythm]); on an iPhone, the system vibration, two to four times.
/// Either way it follows the phone's own settings.
abstract final class Buzz {
  static const MethodChannel _device = MethodChannel('replit/device');

  /// For tests: how often, and how last, the vibrator was asked.
  @visibleForTesting
  static int buzzes = 0;
  @visibleForTesting
  static Rhythm? last;

  static Future<void> alert([Rhythm rhythm = Rhythm.alert]) async {
    if (kIsWeb) return;
    buzzes++;
    last = rhythm;
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        final done = await _device.invokeMethod<bool>('vibrate', {
          'pattern': rhythm.pattern,
        });
        if (done == true) return;
      } catch (_) {
        // An older Android side, or no vibrator: the haptic below.
      }
      await HapticFeedback.vibrate();
      return;
    }
    // iPhone: kSystemSoundID_Vibrate.
    for (var i = 0; i < rhythm.times; i++) {
      if (i > 0) await Future<void>.delayed(const Duration(milliseconds: 700));
      await HapticFeedback.vibrate();
    }
  }
}
