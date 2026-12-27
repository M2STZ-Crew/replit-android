import 'dart:async';

import 'package:flutter/foundation.dart';

import '../sound/sound_cues.dart';
import 'buzz.dart';

/// Rings for the alerts that come while the app is open, one after the other
/// (v2.0.12; 27 Dec 2026: "the sound isn't responsive to every cycle").
///
/// Acknowledged, On route and On scene can come within seconds, and each one
/// cut off the recording before it, so only the last was heard. Now an alert
/// waits until the one before has been heard and felt to its end, and its
/// words wait with it.
///
/// With the app closed, AlertService.kt does the same.
class Ringer {
  Ringer({
    Duration Function()? now,
    Future<bool> Function(String sound)? play,
    void Function(Rhythm rhythm)? vibrate,
  }) : _now = now ?? _sinceStart,
       _play = play ?? SoundCues.instance.playAlert,
       _vibrate = vibrate ?? ((rhythm) => unawaited(Buzz.alert(rhythm)));

  /// The app's one ringer. Replaceable in tests.
  static Ringer instance = Ringer();

  /// Between two alerts.
  static const Duration gap = Duration(milliseconds: 400);

  /// An alert that would wait longer than this no longer rings: what is heard
  /// should be what is happening. Its words show at once.
  static const Duration patience = Duration(seconds: 20);

  static final Stopwatch _clock = Stopwatch()..start();
  static Duration _sinceStart() => _clock.elapsed;

  final Duration Function() _now;
  final Future<bool> Function(String sound) _play;
  final void Function(Rhythm rhythm) _vibrate;

  /// When the last alert asked for will be over.
  Duration _freeAt = Duration.zero;

  /// Rings for one alert when its turn has come: its recording and the rhythm
  /// that goes with it, or, with a null [sound], the vibration for news
  /// without one. [onTurn] shows its words.
  Future<void> ring(String? sound, {VoidCallback? onTurn}) async {
    final asked = _now();
    final starts = _freeAt > asked ? _freeAt : asked;
    if (starts - asked > patience) {
      onTurn?.call();
      return;
    }
    final rhythm = Rhythm.of(sound);
    final felt = starts + rhythm.length + gap;
    final heard = starts + SoundCues.lengthOf(sound) + gap;
    final over = heard > felt ? heard : felt;
    _freeAt = over;
    if (starts > asked) await Future<void>.delayed(starts - asked);
    onTurn?.call();
    _vibrate(rhythm);
    if (sound == null) return;
    unawaited(
      _play(sound).then((plays) {
        // Alert sounds are turned off, or it would not play: the next one
        // waits for the vibration only.
        if (!plays && _freeAt == over) _freeAt = felt;
      }),
    );
  }
}
